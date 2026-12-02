import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:swipetunes/controllers/discover_controller.dart';
import 'package:swipetunes/controllers/library_controller.dart';
import 'package:swipetunes/controllers/youtube_controller.dart';
import 'package:swipetunes/models/song_track.dart';
import 'package:swipetunes/models/swipe_log_entry.dart';
import 'package:swipetunes/theme.dart';
import 'package:swipetunes/widgets/common.dart';
import 'package:swipetunes/widgets/swipeable_card.dart';

class DiscoverPage extends StatefulWidget {
  const DiscoverPage({
    super.key,
    required this.isActive,
    required this.onPickSeed,
  });

  /// Whether this tab is visible (keyboard shortcuts only apply then).
  final bool isActive;
  final VoidCallback onPickSeed;

  @override
  State<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends State<DiscoverPage> {
  final _cardKey = GlobalKey<SwipeableCardState>();
  final _focusNode = FocusNode(debugLabel: 'discover');
  final Set<String> _precached = {};

  @override
  void didUpdateWidget(DiscoverPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive) {
      _focusNode.requestFocus();
    }
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  void _swipe(SwipeAction action) {
    final card = _cardKey.currentState;
    if (card != null) {
      card.swipe(action);
    } else {
      context.read<DiscoverController>().swipe(action);
    }
  }

  Future<void> _openExternally() async {
    final opened = await context.read<DiscoverController>().openExternally();
    if (!opened && mounted) {
      showSnack(context, 'Couldn\'t open YouTube Music.');
    }
  }

  void _precacheUpcoming(DiscoverController controller) {
    final upcoming = controller
        .upcoming(3)
        .where((t) => t.albumArtUrl.isNotEmpty && _precached.add(t.id))
        .toList();
    if (upcoming.isEmpty) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      for (final track in upcoming) {
        precacheImage(
          NetworkImage(track.albumArtUrl),
          context,
          onError: (_, _) {},
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<DiscoverController>();
    final seed = context.watch<YouTubeController>().seedPlaylist;
    final track = controller.currentTrack;

    if (track == null) {
      return _buildEmptyState(controller, seedTitle: seed?.title);
    }

    _precacheUpcoming(controller);
    final next = controller.upcoming(1).firstOrNull;
    final isWide = MediaQuery.sizeOf(context).width >= 760;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            _swipe(SwipeAction.liked),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            _swipe(SwipeAction.dismissed),
        const SingleActivator(LogicalKeyboardKey.space):
            controller.togglePlayback,
        const SingleActivator(LogicalKeyboardKey.keyZ, control: true):
            controller.undo,
        const SingleActivator(LogicalKeyboardKey.keyZ, meta: true):
            controller.undo,
        const SingleActivator(LogicalKeyboardKey.backspace): controller.undo,
        const SingleActivator(LogicalKeyboardKey.enter): _openExternally,
      },
      child: Focus(
        focusNode: _focusNode,
        autofocus: true,
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Shrink the card on short windows so the controls stay visible
            // without scrolling (~290px is needed below/around the artwork).
            final cardWidth = (constraints.maxHeight - 290)
                .clamp(220.0, 440.0)
                .clamp(0.0, constraints.maxWidth - 32);
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    children: [
                      SizedBox(
                        width: cardWidth,
                        child: Stack(
                          children: [
                            if (next != null)
                              Positioned.fill(
                                child: IgnorePointer(
                                  child: Transform.translate(
                                    offset: const Offset(0, 12),
                                    child: Transform.scale(
                                      scale: 0.95,
                                      child: Opacity(
                                        opacity: 0.55,
                                        child: _TrackCard(
                                          track: next,
                                          isBackground: true,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            SwipeableCard(
                              key: _cardKey,
                              cardId: track.id,
                              onSwiped: controller.swipe,
                              child: _TrackCard(track: track),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      _Controls(
                        controller: controller,
                        track: track,
                        onSwipe: _swipe,
                        onOpenExternally: _openExternally,
                      ),
                      const SizedBox(height: 14),
                      Text(
                        isWide
                            ? 'Drag the card, or use ← →  ·  Space to play  ·  Ctrl+Z to undo  ·  Enter to open'
                            : 'Swipe right to like, left to skip',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildEmptyState(DiscoverController controller, {String? seedTitle}) {
    final needsSeed =
        controller.status == DiscoverStatus.needsSeed ||
        (controller.status == DiscoverStatus.idle &&
            context.read<YouTubeController>().seedPlaylistId == null);
    switch (needsSeed ? DiscoverStatus.needsSeed : controller.status) {
      case DiscoverStatus.needsSeed:
        return EmptyState(
          icon: Icons.queue_music_rounded,
          title: 'Pick a seed playlist',
          message:
              'SwipeTunes looks at the artists in one of your YouTube '
              'playlists and finds similar music for you to swipe through.',
          action: FilledButton.icon(
            onPressed: widget.onPickSeed,
            icon: const Icon(Icons.playlist_play_rounded),
            label: const Text('Choose a playlist'),
          ),
        );
      case DiscoverStatus.error:
        return EmptyState(
          icon: Icons.cloud_off_rounded,
          isError: true,
          title: 'Couldn\'t load recommendations',
          message: controller.errorMessage,
          action: Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: () => controller.loadBatch(),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Try again'),
              ),
              OutlinedButton(
                onPressed: widget.onPickSeed,
                child: const Text('Change playlist'),
              ),
            ],
          ),
        );
      case DiscoverStatus.exhausted:
        final liked = context.read<LibraryController>().likedSongs.length;
        return EmptyState(
          icon: Icons.check_circle_outline_rounded,
          title: 'That\'s everything for now',
          message:
              'No new songs left for this playlist. You have $liked liked '
              'songs. Try another seed playlist or check back later.',
          action: Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: () => controller.loadBatch(),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Look again'),
              ),
              OutlinedButton(
                onPressed: widget.onPickSeed,
                child: const Text('Change playlist'),
              ),
            ],
          ),
        );
      case DiscoverStatus.idle:
      case DiscoverStatus.loading:
      case DiscoverStatus.ready:
        return Center(
          child: Semantics(
            liveRegion: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 16),
                Text(
                  seedTitle == null
                      ? 'Finding songs for you…'
                      : 'Finding songs like "$seedTitle"…',
                  style: Theme.of(context).textTheme.titleMedium,
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        );
    }
  }
}

class _TrackCard extends StatelessWidget {
  const _TrackCard({required this.track, this.isBackground = false});

  final SongTrack track;
  final bool isBackground;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final controller = context.read<DiscoverController>();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            AspectRatio(
              aspectRatio: 1,
              child: TrackArtwork(
                url: track.albumArtUrl,
                borderRadius: 14,
                semanticLabel: 'Cover art for ${track.name}',
              ),
            ),
            const SizedBox(height: 10),
            if (!isBackground && track.hasPreview)
              StreamBuilder<Duration>(
                stream: controller.positionStream,
                builder: (context, snapshot) {
                  final total = controller.previewDuration.inMilliseconds;
                  final position = snapshot.data?.inMilliseconds ?? 0;
                  return ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: total == 0
                          ? 0
                          : (position / total).clamp(0.0, 1.0),
                      minHeight: 4,
                      semanticsLabel: 'Preview progress',
                    ),
                  );
                },
              )
            else
              const SizedBox(height: 4),
            const SizedBox(height: 12),
            Text(
              track.name,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              track.artist,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({
    required this.controller,
    required this.track,
    required this.onSwipe,
    required this.onOpenExternally,
  });

  final DiscoverController controller;
  final SongTrack track;
  final ValueChanged<SwipeAction> onSwipe;
  final VoidCallback onOpenExternally;

  @override
  Widget build(BuildContext context) {
    final colors = SwipeColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final canPlay = track.hasPreview;

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _RoundButton(
              tooltip: 'Undo last swipe (Ctrl+Z)',
              icon: Icons.undo_rounded,
              size: 48,
              background: scheme.surface,
              foreground: scheme.onSurface,
              border: scheme.outline,
              onPressed: controller.canUndo ? controller.undo : null,
            ),
            const SizedBox(width: 12),
            _RoundButton(
              tooltip: 'Skip (←)',
              icon: Icons.close_rounded,
              size: 68,
              background: colors.nope,
              foreground: colors.onNope,
              onPressed: () => onSwipe(SwipeAction.dismissed),
            ),
            const SizedBox(width: 12),
            _RoundButton(
              tooltip: !canPlay
                  ? 'No preview available'
                  : controller.isPlaying
                  ? 'Pause preview (Space)'
                  : 'Play preview (Space)',
              icon: controller.isPlaying
                  ? Icons.pause_rounded
                  : Icons.play_arrow_rounded,
              size: 60,
              background: scheme.primary,
              foreground: scheme.onPrimary,
              isLoading: controller.isPreviewLoading,
              onPressed: canPlay ? controller.togglePlayback : null,
            ),
            const SizedBox(width: 12),
            _RoundButton(
              tooltip: 'Like (→)',
              icon: Icons.favorite_rounded,
              size: 68,
              background: colors.like,
              foreground: colors.onLike,
              onPressed: () => onSwipe(SwipeAction.liked),
            ),
            const SizedBox(width: 12),
            _RoundButton(
              tooltip: 'Open full song on YouTube Music (Enter)',
              icon: Icons.open_in_new_rounded,
              size: 48,
              background: scheme.surface,
              foreground: scheme.onSurface,
              border: scheme.outline,
              onPressed: onOpenExternally,
            ),
          ],
        ),
        if (controller.previewError != null || !canPlay) ...[
          const SizedBox(height: 10),
          Text(
            controller.previewError ??
                'No preview for this song. Open it on YouTube Music to listen.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ],
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.tooltip,
    required this.icon,
    required this.size,
    required this.background,
    required this.foreground,
    required this.onPressed,
    this.border,
    this.isLoading = false,
  });

  final String tooltip;
  final IconData icon;
  final double size;
  final Color background;
  final Color foreground;
  final Color? border;
  final VoidCallback? onPressed;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: tooltip,
        excludeSemantics: true,
        child: Opacity(
          opacity: enabled ? 1 : 0.4,
          child: Material(
            color: background,
            shape: CircleBorder(
              side: border == null
                  ? BorderSide.none
                  : BorderSide(color: border!),
            ),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onPressed,
              child: SizedBox(
                width: size,
                height: size,
                child: Center(
                  child: isLoading
                      ? SizedBox(
                          width: size * 0.4,
                          height: size * 0.4,
                          child: CircularProgressIndicator(
                            strokeWidth: 3,
                            color: foreground,
                          ),
                        )
                      : Icon(icon, size: size * 0.5, color: foreground),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
