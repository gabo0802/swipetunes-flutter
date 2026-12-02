import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:swipetunes/controllers/auth_controller.dart';
import 'package:swipetunes/controllers/discover_controller.dart';
import 'package:swipetunes/controllers/library_controller.dart';
import 'package:swipetunes/controllers/youtube_controller.dart';
import 'package:swipetunes/pages/discover_page.dart';
import 'package:swipetunes/pages/history_page.dart';
import 'package:swipetunes/pages/liked_page.dart';
import 'package:swipetunes/pages/playlists_page.dart';
import 'package:swipetunes/theme.dart';

enum HomeTab { discover, liked, history, playlists }

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  HomeTab _tab = HomeTab.discover;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final youtube = context.read<YouTubeController>();
      youtube.loadPlaylists();
      if (youtube.seedPlaylistId == null) {
        setState(() => _tab = HomeTab.playlists);
      } else {
        context.read<DiscoverController>().ensureLoaded();
      }
    });
  }

  void _select(HomeTab tab) => setState(() => _tab = tab);

  Future<void> _confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
          'Your liked songs and history stay on this device. You\'ll need to '
          'pick a seed playlist again after signing back in.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await context.read<AuthController>().signOut();
    }
  }

  @override
  Widget build(BuildContext context) {
    final discover = context.watch<DiscoverController>();
    final seed = context.watch<YouTubeController>().seedPlaylist;
    final likedCount = context.select<LibraryController, int>(
      (l) => l.likedSongs.length,
    );
    final colors = SwipeColors.of(context);
    final isWide = MediaQuery.sizeOf(context).width >= 760;

    final destinations = [
      (
        HomeTab.discover,
        Icons.explore_outlined,
        Icons.explore_rounded,
        'Discover',
      ),
      (
        HomeTab.liked,
        Icons.favorite_outline_rounded,
        Icons.favorite_rounded,
        'Liked',
      ),
      (
        HomeTab.history,
        Icons.history_outlined,
        Icons.history_rounded,
        'History',
      ),
      (
        HomeTab.playlists,
        Icons.queue_music_outlined,
        Icons.queue_music_rounded,
        'Seed playlist',
      ),
    ];

    Widget iconFor(HomeTab tab, IconData icon) {
      if (tab == HomeTab.liked && likedCount > 0) {
        return Badge.count(count: likedCount, child: Icon(icon));
      }
      return Icon(icon);
    }

    final pages = [
      DiscoverPage(
        isActive: _tab == HomeTab.discover,
        onPickSeed: () => _select(HomeTab.playlists),
      ),
      const LikedPage(),
      const HistoryPage(),
      PlaylistsPage(onSeedSelected: () => _select(HomeTab.discover)),
    ];
    final body = IndexedStack(
      index: _tab.index,
      children: [
        // Hidden tabs keep their state but stop animating.
        for (final (i, page) in pages.indexed)
          TickerMode(enabled: i == _tab.index, child: page),
      ],
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'swipetunes',
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
            color: colors.brand,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.8,
          ),
        ),
        actions: [
          if (seed != null && MediaQuery.sizeOf(context).width >= 520)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: ActionChip(
                avatar: const Icon(Icons.queue_music_rounded, size: 18),
                label: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 180),
                  child: Text(seed.title, overflow: TextOverflow.ellipsis),
                ),
                tooltip: 'Seed playlist – tap to change',
                onPressed: () => _select(HomeTab.playlists),
              ),
            ),
          IconButton(
            tooltip: discover.autoplay
                ? 'Autoplay previews: on'
                : 'Autoplay previews: off',
            isSelected: discover.autoplay,
            icon: const Icon(Icons.volume_off_rounded),
            selectedIcon: const Icon(Icons.volume_up_rounded),
            onPressed: () => discover.setAutoplay(!discover.autoplay),
          ),
          IconButton(
            tooltip: 'Sign out',
            onPressed: _confirmSignOut,
            icon: const Icon(Icons.logout_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: isWide
          ? Row(
              children: [
                NavigationRail(
                  selectedIndex: _tab.index,
                  onDestinationSelected: (i) => _select(HomeTab.values[i]),
                  labelType: NavigationRailLabelType.all,
                  destinations: [
                    for (final (tab, icon, selectedIcon, label) in destinations)
                      NavigationRailDestination(
                        icon: iconFor(tab, icon),
                        selectedIcon: iconFor(tab, selectedIcon),
                        label: Text(label),
                      ),
                  ],
                ),
                Expanded(child: body),
              ],
            )
          : body,
      bottomNavigationBar: isWide
          ? null
          : NavigationBar(
              selectedIndex: _tab.index,
              onDestinationSelected: (i) => _select(HomeTab.values[i]),
              destinations: [
                for (final (tab, icon, selectedIcon, label) in destinations)
                  NavigationDestination(
                    icon: iconFor(tab, icon),
                    selectedIcon: iconFor(tab, selectedIcon),
                    label: label == 'Seed playlist' ? 'Seed' : label,
                  ),
              ],
            ),
    );
  }
}
