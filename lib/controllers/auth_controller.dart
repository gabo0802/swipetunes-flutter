import 'package:flutter/foundation.dart';
import 'package:swipetunes/services/google_auth_service.dart';
import 'package:swipetunes/services/youtube_data_service.dart';
import 'package:swipetunes/utils/errors.dart';

enum AuthStatus { restoring, signedOut, signingIn, signedIn }

/// Owns the Google session: restore on launch, refresh, sign in / out.
class AuthController extends ChangeNotifier {
  AuthController(this._service, this._store);

  final GoogleAuthService _service;
  final TokenStore _store;

  AuthStatus _status = AuthStatus.restoring;
  String? _errorMessage;
  GoogleAuthSession? _session;
  Future<GoogleAuthSession>? _refreshInFlight;

  AuthStatus get status => _status;
  String? get errorMessage => _errorMessage;
  bool get isSignedIn => _status == AuthStatus.signedIn;
  bool get isConfigured => _service.isConfigured;
  String get setupInstructions => _service.setupInstructions;

  /// Restores the saved session on launch, refreshing it when needed, so
  /// returning users skip the login screen.
  Future<void> restore() async {
    final saved = await _store.load();
    if (saved == null) {
      _setStatus(AuthStatus.signedOut);
      return;
    }

    _session = saved;
    if (saved.isExpired()) {
      try {
        await _refresh();
      } on GoogleAuthException catch (error) {
        if (error.isInvalidGrant) {
          await _clearLocalSession();
          _errorMessage = error.message;
          _setStatus(AuthStatus.signedOut);
          return;
        }
        // Offline or Google unavailable: keep the session; requests will
        // retry the refresh later.
      }
    }
    _setStatus(AuthStatus.signedIn);
  }

  Future<void> signIn() async {
    if (_status == AuthStatus.signingIn) {
      return;
    }
    _errorMessage = null;
    _setStatus(AuthStatus.signingIn);

    try {
      final session = await _service.signInWithDesktopLoopback();
      _session = session;
      await _store.save(session);
      _setStatus(AuthStatus.signedIn);
    } catch (error) {
      _errorMessage = describeError(error);
      _setStatus(AuthStatus.signedOut);
    }
  }

  Future<void> signOut({String? reason}) async {
    final session = _session;
    await _clearLocalSession();
    _errorMessage = reason;
    _setStatus(AuthStatus.signedOut);
    if (session != null) {
      await _service.revoke(session);
    }
  }

  void clearError() {
    if (_errorMessage != null) {
      _errorMessage = null;
      notifyListeners();
    }
  }

  /// A valid access token, refreshed if it is about to expire.
  Future<String> accessToken({bool forceRefresh = false}) async {
    final session = _session;
    if (session == null) {
      throw const GoogleAuthException('You are signed out.');
    }
    if (forceRefresh || session.isExpired()) {
      return (await _refresh()).accessToken;
    }
    return session.accessToken;
  }

  /// Runs a YouTube call with a fresh token, retrying once on 401 and
  /// signing out if the refresh token was revoked.
  Future<T> withToken<T>(Future<T> Function(String token) action) async {
    try {
      try {
        return await action(await accessToken());
      } on YouTubeApiException catch (error) {
        if (!error.isUnauthorized) {
          rethrow;
        }
        return await action(await accessToken(forceRefresh: true));
      }
    } on GoogleAuthException catch (error) {
      if (error.isInvalidGrant) {
        await signOut(reason: error.message);
      }
      rethrow;
    }
  }

  Future<GoogleAuthSession> _refresh() {
    // Single-flight: concurrent callers share one refresh request.
    return _refreshInFlight ??= () async {
      try {
        final refreshed = await _service.refresh(_session!);
        _session = refreshed;
        await _store.save(refreshed);
        return refreshed;
      } finally {
        _refreshInFlight = null;
      }
    }();
  }

  Future<void> _clearLocalSession() async {
    _session = null;
    await _store.clear();
  }

  void _setStatus(AuthStatus status) {
    _status = status;
    notifyListeners();
  }
}
