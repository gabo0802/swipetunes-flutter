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
import 'package:swipetunes/widgets/common.dart';

enum HomeTab { discover, liked, history, playlists }

typedef _Destination = (HomeTab, IconData, IconData, String);

const List<_Destination> _destinations = [
  (HomeTab.discover, Icons.explore_outlined, Icons.explore_rounded, 'Discover'),
  (
    HomeTab.liked,
    Icons.favorite_outline_rounded,
    Icons.favorite_rounded,
    'Liked',
  ),
  (HomeTab.history, Icons.history_outlined, Icons.history_rounded, 'History'),
  (
    HomeTab.playlists,
    Icons.queue_music_outlined,
    Icons.queue_music_rounded,
    'Seed playlist',
  ),
];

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
    final isWide = MediaQuery.sizeOf(context).width >= 760;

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

    if (isWide) {
      return Scaffold(
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            HomeSidebar(
              selected: _tab,
              onSelect: _select,
              onSignOut: _confirmSignOut,
            ),
            Expanded(child: body),
          ],
        ),
      );
    }

    final discover = context.watch<DiscoverController>();
    return Scaffold(
      appBar: AppBar(
        title: Text('swipetunes', style: SwipeType.wordmark(22)),
        actions: [
          IconButton(
            tooltip: discover.autoplay
                ? 'Autoplay previews: on'
                : 'Autoplay previews: off',
            isSelected: discover.autoplay,
            icon: const Icon(Icons.volume_off_rounded),
            selectedIcon: const Icon(Icons.volume_up_rounded),
            onPressed: () => discover.setAutoplay(!discover.autoplay),
          ),
          PopupMenuButton<VoidCallback>(
            tooltip: 'More',
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (action) => action(),
            itemBuilder: (context) => [
              PopupMenuItem(
                value: () => _select(HomeTab.playlists),
                child: const Text('Change seed playlist'),
              ),
              PopupMenuItem(
                value: _confirmSignOut,
                child: const Text('Sign out'),
              ),
            ],
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab.index,
        onDestinationSelected: (i) => _select(HomeTab.values[i]),
        destinations: [
          for (final (tab, icon, selectedIcon, label) in _destinations)
            NavigationDestination(
              key: ValueKey('nav-${tab.name}'),
              icon: Icon(icon),
              selectedIcon: Icon(selectedIcon),
              label: label == 'Seed playlist' ? 'Seed' : label,
            ),
        ],
      ),
    );
  }
}

/// Desktop navigation: wordmark, tabs, and the seed playlist / autoplay /
/// sign-out controls pinned to the bottom. Stays neutral (not cover-tinted).
class HomeSidebar extends StatelessWidget {
  const HomeSidebar({
    super.key,
    required this.selected,
    required this.onSelect,
    required this.onSignOut,
  });

  static const double width = 224;

  final HomeTab selected;
  final ValueChanged<HomeTab> onSelect;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final colors = SwipeColors.of(context);
    final likedCount = context.select<LibraryController, int>(
      (l) => l.likedSongs.length,
    );

    return Container(
      width: width,
      decoration: BoxDecoration(
        color: colors.sidebar,
        border: Border(right: BorderSide(color: colors.line)),
      ),
      child: SafeArea(
        right: false,
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(14, 28, 14, 20),
              sliver: SliverFillRemaining(
                hasScrollBody: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 30),
                      child: Semantics(
                        header: true,
                        child: Text(
                          'swipetunes',
                          style: SwipeType.wordmark(25),
                        ),
                      ),
                    ),
                    for (final (tab, icon, selectedIcon, label)
                        in _destinations)
                      _NavItem(
                        key: ValueKey('nav-${tab.name}'),
                        icon: tab == selected ? selectedIcon : icon,
                        label: label,
                        selected: tab == selected,
                        count: tab == HomeTab.liked && likedCount > 0
                            ? likedCount
                            : null,
                        onTap: () => onSelect(tab),
                      ),
                    const Spacer(),
                    const SizedBox(height: 24),
                    _SeedBlock(onChange: () => onSelect(HomeTab.playlists)),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Divider(height: 1, color: colors.line),
                    ),
                    const _AutoplayRow(),
                    _SidebarRow(
                      onTap: onSignOut,
                      child: Text(
                        'Sign out',
                        style: TextStyle(color: colors.mutedText),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.count,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final int? count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = SwipeColors.of(context);
    final ink = Theme.of(context).colorScheme.onSurface;
    final fg = selected ? ink : colors.mutedText;

    return Semantics(
      selected: selected,
      button: true,
      label: count == null ? label : '$label, $count',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: Material(
          color: selected ? colors.surfaceHigh : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 40,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    Icon(icon, size: 21, color: fg),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: SwipeType.family,
                          fontSize: 15,
                          color: fg,
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                    if (count != null)
                      Text(
                        '$count',
                        style: TextStyle(
                          fontFamily: SwipeType.family,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: colors.mutedText,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The current seed playlist, with a way to change it.
class _SeedBlock extends StatelessWidget {
  const _SeedBlock({required this.onChange});

  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = SwipeColors.of(context);
    final seed = context.select<YouTubeController, (String, String, int)?>((y) {
      final p = y.seedPlaylist;
      return p == null ? null : (p.title, p.thumbnailUrl, p.itemCount);
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 12, bottom: 4),
          child: Text(
            'Seed playlist',
            style: theme.textTheme.labelMedium?.copyWith(
              color: colors.mutedText,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        Semantics(
          button: true,
          label: seed == null
              ? 'No seed playlist. Choose one'
              : 'Seed playlist ${seed.$1}, ${plural(seed.$3, 'song')}. Change',
          excludeSemantics: true,
          child: InkWell(
            onTap: onChange,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                children: [
                  TrackArtwork(url: seed?.$2 ?? '', size: 40, borderRadius: 4),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          seed?.$1 ?? 'None yet',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text.rich(
                          TextSpan(
                            children: [
                              if (seed != null)
                                TextSpan(text: '${plural(seed.$3, 'song')} · '),
                              TextSpan(
                                text: seed == null ? 'Choose' : 'Change',
                                style: TextStyle(
                                  color: theme.colorScheme.onSurface,
                                  fontWeight: FontWeight.w600,
                                  decoration: TextDecoration.underline,
                                  decorationColor: colors.line,
                                ),
                              ),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.mutedText,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _AutoplayRow extends StatelessWidget {
  const _AutoplayRow();

  @override
  Widget build(BuildContext context) {
    final autoplay = context.select<DiscoverController, bool>(
      (d) => d.autoplay,
    );
    void toggle() => context.read<DiscoverController>().setAutoplay(!autoplay);

    return MergeSemantics(
      child: _SidebarRow(
        onTap: toggle,
        child: Row(
          children: [
            const Expanded(
              child: Text(
                'Autoplay previews',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            // Compact switch: the full-size one crowds the 224 px sidebar.
            SizedBox(
              width: 40,
              height: 24,
              child: FittedBox(
                child: Switch(
                  value: autoplay,
                  onChanged: (_) => toggle(),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SidebarRow extends StatelessWidget {
  const _SidebarRow({required this.child, required this.onTap});

  final Widget child;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.centerLeft,
        child: DefaultTextStyle.merge(
          style: TextStyle(
            fontFamily: SwipeType.family,
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: Theme.of(context).colorScheme.onSurface,
          ),
          child: child,
        ),
      ),
    );
  }
}
