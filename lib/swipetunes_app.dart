import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:swipetunes/controllers/auth_controller.dart';
import 'package:swipetunes/controllers/discover_controller.dart';
import 'package:swipetunes/pages/home_shell.dart';
import 'package:swipetunes/pages/login_page.dart';
import 'package:swipetunes/theme.dart';
import 'package:swipetunes/utils/cover_color.dart';

class SwipeTunesApp extends StatefulWidget {
  const SwipeTunesApp({super.key});

  @override
  State<SwipeTunesApp> createState() => _SwipeTunesAppState();
}

class _SwipeTunesAppState extends State<SwipeTunesApp> {
  Color _cover = SwipeTunesTheme.defaultCover;
  String? _coverUrl;
  (Color, ThemeData, ThemeData)? _themes;

  /// Re-tints the theme from the current card's artwork. Keeps the previous
  /// tint while the next color is computed or when there is no artwork.
  void _followCover(String? url) {
    if (url == _coverUrl) {
      return;
    }
    _coverUrl = url;
    if (url == null || url.isEmpty) {
      return;
    }
    final cached = CoverColors.cached(url);
    if (cached != null) {
      _cover = cached;
      return;
    }
    CoverColors.of(url).then((color) {
      if (mounted && color != null && _coverUrl == url) {
        setState(() => _cover = color);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final status = context.select<AuthController, AuthStatus>((a) => a.status);
    _followCover(
      context.select<DiscoverController, String?>(
        (d) => d.currentTrack?.albumArtUrl,
      ),
    );
    final themes = _themes?.$1 == _cover
        ? _themes!
        : _themes = (
            _cover,
            SwipeTunesTheme.light(cover: _cover),
            SwipeTunesTheme.dark(cover: _cover),
          );
    final reduceMotion = WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations;

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'SwipeTunes',
      theme: themes.$2,
      darkTheme: themes.$3,
      // The tint cross-fades as cards change.
      themeAnimationStyle: reduceMotion
          ? AnimationStyle.noAnimation
          : const AnimationStyle(
              duration: Duration(milliseconds: 450),
              curve: Curves.easeOut,
            ),
      home: switch (status) {
        AuthStatus.restoring => const _Splash(),
        AuthStatus.signedIn => const HomeShell(),
        AuthStatus.signedOut || AuthStatus.signingIn => const LoginPage(),
      },
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}
