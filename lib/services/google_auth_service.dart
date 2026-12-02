import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

/// `youtube` (not `youtube.readonly`) is required to create playlists and
/// add liked songs to them.
const String defaultGoogleScopes =
    'openid,email,profile,https://www.googleapis.com/auth/youtube';

class GoogleOAuthConfig {
  GoogleOAuthConfig({
    required this.clientId,
    required this.clientSecret,
    required this.scopes,
  });

  final String clientId;
  final String clientSecret;
  final List<String> scopes;

  String get normalizedClientId => clientId.trim();

  String get normalizedClientSecret {
    final normalized = clientSecret.trim();
    if (normalized.isEmpty || normalized.toLowerCase() == 'null') {
      return '';
    }
    return normalized;
  }

  bool get isConfigured => normalizedClientId.isNotEmpty;

  /// Catches copy/paste mistakes (doubled suffix, stray spaces, placeholder)
  /// before Google answers with an opaque "OAuth client was not found".
  bool get hasValidClientIdFormat =>
      RegExp(r'^\d+-[a-z0-9]+\.apps\.googleusercontent\.com$')
          .hasMatch(normalizedClientId);

  factory GoogleOAuthConfig.fromEnvironment() {
    const rawClientId = String.fromEnvironment('GOOGLE_OAUTH_CLIENT_ID');
    const rawClientSecret = String.fromEnvironment(
      'GOOGLE_OAUTH_CLIENT_SECRET',
    );
    const rawScopes = String.fromEnvironment(
      'GOOGLE_OAUTH_SCOPES',
      defaultValue: defaultGoogleScopes,
    );

    return GoogleOAuthConfig(
      clientId: rawClientId,
      clientSecret: rawClientSecret,
      scopes: rawScopes
          .split(',')
          .map((scope) => scope.trim())
          .where((scope) => scope.isNotEmpty)
          .toList(),
    );
  }
}

class GoogleAuthSession {
  GoogleAuthSession({
    required this.accessToken,
    required this.refreshToken,
    required this.expiry,
    required this.scopes,
  });

  final String accessToken;
  final String? refreshToken;
  final DateTime? expiry;
  final List<String> scopes;

  bool get canRefresh => refreshToken != null && refreshToken!.isNotEmpty;

  /// True when the token is expired or about to expire within [leeway].
  bool isExpired({Duration leeway = const Duration(seconds: 60)}) {
    if (expiry == null) {
      return false;
    }
    return DateTime.now().add(leeway).isAfter(expiry!);
  }

  Map<String, dynamic> toJson() => {
    'accessToken': accessToken,
    'refreshToken': refreshToken,
    'expiry': expiry?.toIso8601String(),
    'scopes': scopes,
  };

  factory GoogleAuthSession.fromJson(Map<String, dynamic> json) {
    return GoogleAuthSession(
      accessToken: json['accessToken'] as String? ?? '',
      refreshToken: json['refreshToken'] as String?,
      expiry: DateTime.tryParse(json['expiry'] as String? ?? ''),
      scopes: (json['scopes'] as List<dynamic>? ?? const [])
          .map((scope) => scope.toString())
          .toList(),
    );
  }
}

class GoogleAuthException implements Exception {
  const GoogleAuthException(this.message, {this.isInvalidGrant = false});

  final String message;

  /// The refresh token was revoked/expired; the user must sign in again.
  final bool isInvalidGrant;

  @override
  String toString() => message;
}

class GoogleAuthService {
  GoogleAuthService(this._config, {http.Client? client, Random? random})
    : _client = client ?? http.Client(),
      _random = random ?? Random.secure();

  static final Uri _tokenEndpoint = Uri.parse(
    'https://oauth2.googleapis.com/token',
  );
  static const String _callbackPath = '/oauth2/callback';

  final GoogleOAuthConfig _config;
  final http.Client _client;
  final Random _random;

  bool get isConfigured => _config.isConfigured;

  String get setupInstructions =>
      'Google OAuth is not configured. Copy oauth.env.example.json to '
      'secrets/oauth.env.json, fill in your Desktop OAuth client, and run with '
      '--dart-define-from-file=secrets/oauth.env.json.';

  static bool get isPlatformSupported =>
      Platform.isWindows || Platform.isLinux || Platform.isMacOS;

  Future<GoogleAuthSession> signInWithDesktopLoopback() async {
    if (!isConfigured) {
      throw GoogleAuthException(setupInstructions);
    }
    if (!_config.hasValidClientIdFormat) {
      throw const GoogleAuthException(
        'GOOGLE_OAUTH_CLIENT_ID doesn\'t look like a Google client ID. It '
        'should be one value like "1234-abc….apps.googleusercontent.com" with '
        'no spaces or repeated suffix. Check secrets/oauth.env.json.',
      );
    }
    if (!isPlatformSupported) {
      throw const GoogleAuthException(
        'Google sign-in currently supports Windows, macOS and Linux.',
      );
    }

    final callbackServer = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    try {
      final redirectUri = Uri.parse(
        'http://127.0.0.1:${callbackServer.port}$_callbackPath',
      );
      final state = randomUrlSafeToken(32);
      final codeVerifier = randomUrlSafeToken(64);

      final authorizationUrl = Uri.https(
        'accounts.google.com',
        '/o/oauth2/v2/auth',
        {
          'client_id': _config.normalizedClientId,
          'redirect_uri': redirectUri.toString(),
          'response_type': 'code',
          'scope': _config.scopes.join(' '),
          'access_type': 'offline',
          'include_granted_scopes': 'true',
          // Needed so Google always returns a refresh token. Sign-in is rare
          // now that sessions are restored and refreshed automatically.
          'prompt': 'consent',
          'state': state,
          'code_challenge': codeChallengeFor(codeVerifier),
          'code_challenge_method': 'S256',
        },
      );

      final launched = await launchUrl(
        authorizationUrl,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        throw const GoogleAuthException(
          'Could not open the browser for Google sign-in.',
        );
      }

      final callbackRequest = await _awaitCallback(callbackServer);
      final params = callbackRequest.uri.queryParameters;

      Future<Never> fail(String message) async {
        await _writeCallbackPage(
          callbackRequest,
          success: false,
          message: message,
        );
        throw GoogleAuthException(message);
      }

      if (params.containsKey('error')) {
        await fail(
          'Google sign-in was cancelled or failed (${params['error']}).',
        );
      }
      if (params['state'] != state) {
        await fail(
          'Sign-in security check failed (state mismatch). Please retry.',
        );
      }
      final code = params['code'];
      if (code == null || code.isEmpty) {
        await fail('Google did not return an authorization code.');
      }

      final Map<String, dynamic> tokenJson;
      try {
        tokenJson = await _postToken({
          'code': code,
          'grant_type': 'authorization_code',
          'redirect_uri': redirectUri.toString(),
          'code_verifier': codeVerifier,
        });
      } on GoogleAuthException catch (error) {
        await _writeCallbackPage(
          callbackRequest,
          success: false,
          message: error.message,
        );
        rethrow;
      }

      await _writeCallbackPage(
        callbackRequest,
        success: true,
        message: 'Signed in to SwipeTunes. You can close this tab.',
      );
      return _sessionFromTokenJson(tokenJson);
    } finally {
      await callbackServer.close(force: true);
    }
  }

  /// Exchanges the refresh token for a new access token.
  Future<GoogleAuthSession> refresh(GoogleAuthSession session) async {
    if (!session.canRefresh) {
      throw const GoogleAuthException(
        'Session expired. Please sign in again.',
        isInvalidGrant: true,
      );
    }
    final tokenJson = await _postToken({
      'grant_type': 'refresh_token',
      'refresh_token': session.refreshToken!,
    });
    return _sessionFromTokenJson(
      tokenJson,
      fallbackRefreshToken: session.refreshToken,
    );
  }

  /// Best-effort token revocation on sign-out.
  Future<void> revoke(GoogleAuthSession session) async {
    final token = session.refreshToken ?? session.accessToken;
    if (token.isEmpty) {
      return;
    }
    try {
      await _client
          .post(
            Uri.https('oauth2.googleapis.com', '/revoke'),
            headers: {'Content-Type': 'application/x-www-form-urlencoded'},
            body: {'token': token},
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      // Signing out locally must never fail because revocation did.
    }
  }

  Future<HttpRequest> _awaitCallback(HttpServer server) async {
    // Browsers may also request /favicon.ico; answer those and keep waiting.
    final completer = Completer<HttpRequest>();
    final subscription = server.listen((request) {
      if (request.uri.path == _callbackPath && !completer.isCompleted) {
        completer.complete(request);
      } else {
        request.response
          ..statusCode = HttpStatus.notFound
          ..close();
      }
    });
    try {
      return await completer.future.timeout(const Duration(minutes: 3));
    } on TimeoutException {
      throw const GoogleAuthException(
        'Google sign-in timed out. Please retry.',
      );
    } finally {
      await subscription.cancel();
    }
  }

  Future<Map<String, dynamic>> _postToken(Map<String, String> fields) async {
    final body = <String, String>{
      'client_id': _config.normalizedClientId,
      ...fields,
    };
    if (_config.normalizedClientSecret.isNotEmpty) {
      body['client_secret'] = _config.normalizedClientSecret;
    }

    final http.Response response;
    try {
      response = await _client
          .post(
            _tokenEndpoint,
            headers: {'Content-Type': 'application/x-www-form-urlencoded'},
            body: body,
          )
          .timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw const GoogleAuthException(
        'Google did not respond. Check your connection.',
      );
    } on SocketException {
      throw const GoogleAuthException('No network connection.');
    }

    Map<String, dynamic> json = {};
    try {
      json = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {}

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return json;
    }

    final errorCode = json['error'] as String? ?? 'unknown_error';
    final description = json['error_description'] as String? ?? '';
    switch (errorCode) {
      case 'invalid_grant':
        throw const GoogleAuthException(
          'Your Google session expired or was revoked. Please sign in again.',
          isInvalidGrant: true,
        );
      case 'invalid_client':
        throw const GoogleAuthException(
          'Google rejected the OAuth client (invalid_client). Make sure '
          'GOOGLE_OAUTH_CLIENT_ID and GOOGLE_OAUTH_CLIENT_SECRET come from the '
          'same Desktop OAuth client.',
        );
      default:
        if (description.contains('client_secret is missing')) {
          throw const GoogleAuthException(
            'Google requires GOOGLE_OAUTH_CLIENT_SECRET for this client. Add it '
            'from your Desktop OAuth JSON.',
          );
        }
        throw GoogleAuthException(
          'Google sign-in failed ($errorCode)${description.isEmpty ? '' : ': $description'}',
        );
    }
  }

  GoogleAuthSession _sessionFromTokenJson(
    Map<String, dynamic> json, {
    String? fallbackRefreshToken,
  }) {
    final accessToken = json['access_token'] as String? ?? '';
    if (accessToken.isEmpty) {
      throw const GoogleAuthException('Google did not return an access token.');
    }
    final expiresIn = (json['expires_in'] as num?)?.toInt();
    final scopeString = json['scope'] as String? ?? _config.scopes.join(' ');

    return GoogleAuthSession(
      accessToken: accessToken,
      refreshToken: json['refresh_token'] as String? ?? fallbackRefreshToken,
      expiry: expiresIn == null
          ? null
          : DateTime.now().add(Duration(seconds: expiresIn)),
      scopes: scopeString
          .split(RegExp(r'\s+'))
          .where((scope) => scope.isNotEmpty)
          .toList(),
    );
  }

  /// Cryptographically random, URL-safe token (no padding).
  String randomUrlSafeToken(int byteLength) {
    final bytes = List<int>.generate(byteLength, (_) => _random.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  static String codeChallengeFor(String verifier) {
    final digest = sha256.convert(utf8.encode(verifier));
    return base64UrlEncode(digest.bytes).replaceAll('=', '');
  }

  Future<void> _writeCallbackPage(
    HttpRequest request, {
    required bool success,
    required String message,
  }) async {
    final title = success ? 'SwipeTunes' : 'SwipeTunes – sign-in problem';
    final color = success ? '#0f7a4a' : '#b3261e';
    const escape = HtmlEscape();

    request.response
      ..statusCode = success ? HttpStatus.ok : HttpStatus.badRequest
      ..headers.contentType = ContentType.html
      ..write(
        '<!doctype html><html><head><meta charset="utf-8"><title>${escape.convert(title)}</title></head>'
        '<body style="font-family:system-ui,sans-serif;margin:32px;">'
        '<h2 style="color:$color;">${escape.convert(title)}</h2>'
        '<p>${escape.convert(message)}</p></body></html>',
      );
    await request.response.close();
  }
}

/// Persists the Google session.
abstract class TokenStore {
  Future<GoogleAuthSession?> load();
  Future<void> save(GoogleAuthSession session);
  Future<void> clear();
}

/// Stores tokens in the OS keychain / credential manager.
class SecureTokenStore implements TokenStore {
  SecureTokenStore({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          // The legacy macOS keychain avoids needing the Keychain Sharing
          // entitlement (and a provisioning profile). No effect elsewhere.
          const FlutterSecureStorage(
            mOptions: MacOsOptions(usesDataProtectionKeychain: false),
          );

  static const String _key = 'google_auth_session_v2';
  static const String _legacyPrefsKey = 'google_auth_session_v1';

  final FlutterSecureStorage _storage;

  @override
  Future<GoogleAuthSession?> load() async {
    var raw = await _storage.read(key: _key);
    raw ??= await _migrateFromSharedPreferences();
    if (raw == null || raw.isEmpty) {
      return null;
    }
    try {
      final session = GoogleAuthSession.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
      return session.accessToken.isEmpty ? null : session;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> save(GoogleAuthSession session) =>
      _storage.write(key: _key, value: jsonEncode(session.toJson()));

  @override
  Future<void> clear() => _storage.delete(key: _key);

  /// v1 stored tokens in plain-text SharedPreferences. Move them once.
  Future<String?> _migrateFromSharedPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    final legacy = prefs.getString(_legacyPrefsKey);
    if (legacy == null) {
      return null;
    }
    await _storage.write(key: _key, value: legacy);
    await prefs.remove(_legacyPrefsKey);
    return legacy;
  }
}

class InMemoryTokenStore implements TokenStore {
  InMemoryTokenStore([this._session]);

  GoogleAuthSession? _session;

  @override
  Future<GoogleAuthSession?> load() async => _session;

  @override
  Future<void> save(GoogleAuthSession session) async => _session = session;

  @override
  Future<void> clear() async => _session = null;
}
