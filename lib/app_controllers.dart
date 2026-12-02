import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
import 'package:swipetunes/controllers/auth_controller.dart';
import 'package:swipetunes/controllers/discover_controller.dart';
import 'package:swipetunes/controllers/library_controller.dart';
import 'package:swipetunes/controllers/youtube_controller.dart';
import 'package:swipetunes/services/deezer_service.dart';
import 'package:swipetunes/services/google_auth_service.dart';
import 'package:swipetunes/services/library_storage.dart';
import 'package:swipetunes/services/preview_player.dart';
import 'package:swipetunes/services/recommendation_engine.dart';
import 'package:swipetunes/services/youtube_data_service.dart';
import 'package:swipetunes/swipetunes_app.dart';

/// Every app-level controller, built once and shared via Provider.
class AppControllers {
  AppControllers({
    required GoogleAuthService authService,
    required TokenStore tokenStore,
    required YouTubeDataService youtubeService,
    required MusicCatalog catalog,
    required PreviewPlayer player,
    required LibraryStorage storage,
  }) {
    auth = AuthController(authService, tokenStore);
    library = LibraryController(storage);
    youtube = YouTubeController(auth, youtubeService, library, storage);
    discover = DiscoverController(
      auth: auth,
      youtube: youtube,
      library: library,
      engine: RecommendationEngine(catalog),
      player: player,
      storage: storage,
    );
  }

  factory AppControllers.production() => AppControllers(
    authService: GoogleAuthService(GoogleOAuthConfig.fromEnvironment()),
    tokenStore: SecureTokenStore(),
    youtubeService: YouTubeDataService(),
    catalog: DeezerService(),
    player: JustAudioPreviewPlayer(),
    storage: LibraryStorage(),
  );

  late final AuthController auth;
  late final LibraryController library;
  late final YouTubeController youtube;
  late final DiscoverController discover;

  Future<void> bootstrap() async {
    await Future.wait([library.load(), youtube.init(), discover.init()]);
    await auth.restore();
  }

  void dispose() {
    discover.dispose();
    youtube.dispose();
    library.dispose();
    auth.dispose();
  }
}

class SwipeTunesRoot extends StatefulWidget {
  const SwipeTunesRoot({super.key, required this.controllers, this.child});

  final AppControllers controllers;

  /// Overrides the app widget (used by tests).
  final Widget? child;

  @override
  State<SwipeTunesRoot> createState() => _SwipeTunesRootState();
}

class _SwipeTunesRootState extends State<SwipeTunesRoot> {
  @override
  void initState() {
    super.initState();
    widget.controllers.bootstrap();
  }

  @override
  void dispose() {
    widget.controllers.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controllers;
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: c.auth),
        ChangeNotifierProvider.value(value: c.library),
        ChangeNotifierProvider.value(value: c.youtube),
        ChangeNotifierProvider.value(value: c.discover),
      ],
      child: widget.child ?? const SwipeTunesApp(),
    );
  }
}
