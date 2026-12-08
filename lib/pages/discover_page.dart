import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:swipetunes/controllers/discover_controller.dart';
import 'package:swipetunes/controllers/library_controller.dart';
import 'package:swipetunes/controllers/youtube_controller.dart';
import 'package:swipetunes/models/song_track.dart';
import 'package:swipetunes/models/swipe_log_entry.dart';
import 'package:swipetunes/theme.dart';
import 'package:swipetunes/utils/cover_color.dart';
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

  /// Warms the image cache and the cover-color cache for the next cards, so
  /// the artwork and the theme tint are ready when they come up.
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
        ).then((_) => CoverColors.of(track.albumArtUrl));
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
            final wide =
                constraints.maxWidth >= 860 && constraints.maxHeight >= 460;
            return wide
                ? _buildWide(constraints, controller, track, next)
                : _buildStacked(constraints, controller, track, next);
          },
        ),
      ),
    );
  }

  /// Desktop: cover on the left, details and controls on the right. Only the
  /// cover is draggable.
  Widget _buildWide(
    BoxConstraints constraints,
    DiscoverController controller,
    SongTrack track,
    SongTrack? next,
  ) {
    const detailsWidth = 360.0;
    const gap = 64.0;
    final coverSize = math
        .min(
          constraints.maxHeight - 120,
          constraints.maxWidth - detailsWidth - gap - 64,
        )
        .clamp(240.0, 440.0);

    final cover = SizedBox(
      width: coverSize,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Deck(
            cardKey: _cardKey,
            track: track,
            next: next,
            onSwiped: controller.swipe,
            child: _Cover(track: track),
          ),
          const SizedBox(height: 14),
          _PreviewProgress(controller: controller, track: track),
        ],
      ),
    );
    final details = SizedBox(
      width: detailsWidth,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          _TrackHeading(track: track, size: 48),
          const SizedBox(height: 30),
          _Controls(
            controller: controller,
            track: track,
            onSwipe: _swipe,
            onOpenExternally: _openExternally,
            compact: false,
          ),
          if (next != null) _UpNext(track: next),
        ],
      ),
    );

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        // Laid out right-to-left so the cover is painted last: a dragged
        // card slides over the details instead of under them. The cover
        // still sits on the left.
        child: Row(
          mainAxisSize: MainAxisSize.min,
          textDirection: TextDirection.rtl,
          children: [
            details,
            const SizedBox(width: gap),
            cover,
          ],
        ),
      ),
    );
  }

  /// Phones and narrow windows: one column. The cover, progress and title
  /// move together as the card.
  Widget _buildStacked(
    BoxConstraints constraints,
    DiscoverController controller,
    SongTrack track,
    SongTrack? next,
  ) {
    // Leave ~300px for the title, progress and controls below the cover.
    final width = math
        .min(constraints.maxWidth - 40, constraints.maxHeight - 300)
        .clamp(200.0, 440.0);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: SizedBox(
          width: width,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Deck(
                cardKey: _cardKey,
                track: track,
                next: next,
                onSwiped: controller.swipe,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Cover(track: track),
                    const SizedBox(height: 12),
                    _PreviewProgress(controller: controller, track: track),
                    const SizedBox(height: 14),
                    _TrackHeading(track: track, size: 34),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              _Controls(
                controller: controller,
                track: track,
                onSwipe: _swipe,
                onOpenExternally: _openExternally,
                compact: true,
              ),
            ],
          ),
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

/// The draggable card with the next cover waiting underneath it, so a swipe
/// reveals what's coming instead of an empty gap.
class _Deck extends StatelessWidget {
  const _Deck({
    required this.cardKey,
    required this.track,
    required this.next,
    required this.onSwiped,
    required this.child,
  });

  final GlobalKey<SwipeableCardState> cardKey;
  final SongTrack track;
  final SongTrack? next;
  final ValueChanged<SwipeAction> onSwiped;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        if (next != null)
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: _Cover(track: next!, elevated: false),
              ),
            ),
          ),
        SwipeableCard(
          key: cardKey,
          cardId: track.id,
          onSwiped: onSwiped,
          child: child,
        ),
      ],
    );
  }
}

class _Cover extends StatelessWidget {
  const _Cover({required this.track, this.elevated = true});

  final SongTrack track;

  /// False for the cover waiting underneath, so its shadow can't peek out.
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AspectRatio(
      aspectRatio: 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          boxShadow: [
            if (elevated)
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.5 : 0.22),
                blurRadius: 40,
                spreadRadius: -16,
                offset: const Offset(0, 18),
              ),
          ],
        ),
        position: DecorationPosition.background,
        child: DecoratedBox(
          // Hairline so dark covers don't melt into a dark page.
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: (isDark ? Colors.white : Colors.black).withValues(
                alpha: 0.08,
              ),
            ),
          ),
          position: DecorationPosition.foreground,
          child: TrackArtwork(
            url: track.albumArtUrl,
            borderRadius: 6,
            semanticLabel: 'Cover art for ${track.name}',
          ),
        ),
      ),
    );
  }
}

/// Thin progress bar with elapsed / total time. Not draggable: previews
/// can't be scrubbed, so it doesn't pretend to be a slider.
class _PreviewProgress extends StatelessWidget {
  const _PreviewProgress({required this.controller, required this.track});

  final DiscoverController controller;
  final SongTrack track;

  static String _format(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final colors = SwipeColors.of(context);
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: colors.mutedText,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final total = controller.previewDuration;

    return StreamBuilder<Duration>(
      stream: track.hasPreview ? controller.positionStream : null,
      builder: (context, snapshot) {
        final position = snapshot.data ?? Duration.zero;
        final fraction = total.inMilliseconds == 0
            ? 0.0
            : (position.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            LinearProgressIndicator(
              value: fraction,
              minHeight: 3,
              color: Theme.of(context).colorScheme.onSurface,
              backgroundColor: colors.line,
              semanticsLabel: 'Preview progress',
            ),
            const SizedBox(height: 7),
            Row(
              children: [
                Text(
                  track.hasPreview ? _format(position) : 'No preview',
                  style: style,
                ),
                const Spacer(),
                if (track.hasPreview) Text(_format(total), style: style),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _TrackHeading extends StatelessWidget {
  const _TrackHeading({required this.track, required this.size});

  final SongTrack track;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Long titles step down a size rather than wrapping to four lines.
    final titleSize = track.name.length > 32 ? size * 0.78 : size;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          track.name,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: SwipeType.display(titleSize),
        ),
        SizedBox(height: size * 0.2),
        Text(
          track.artist,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleLarge?.copyWith(
            fontSize: size > 40 ? 20 : 17,
            fontWeight: FontWeight.w500,
          ),
        ),
        // The "why this song?" line (added on a parallel branch) goes here,
        // as plain muted body text under the artist.
      ],
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({
    required this.controller,
    required this.track,
    required this.onSwipe,
    required this.onOpenExternally,
    required this.compact,
  });

  final DiscoverController controller;
  final SongTrack track;
  final ValueChanged<SwipeAction> onSwipe;
  final VoidCallback onOpenExternally;

  /// Icon-only row with undo / open inline (phones).
  final bool compact;

  static const _undoTip = 'Undo last swipe (Ctrl+Z)';
  static const _openTip = 'Open full song on YouTube Music (Enter)';

  @override
  Widget build(BuildContext context) {
    final colors = SwipeColors.of(context);
    final canPlay = track.hasPreview;
    final undo = controller.canUndo ? controller.undo : null;

    final skip = _SwipeButton(
      tooltip: 'Skip (←)',
      icon: Icons.close_rounded,
      iconColor: colors.nope,
      label: compact ? null : 'Skip',
      keyHint: '←',
      onPressed: () => onSwipe(SwipeAction.dismissed),
    );
    final like = _SwipeButton(
      tooltip: 'Like (→)',
      icon: Icons.favorite_rounded,
      iconColor: colors.like,
      label: compact ? null : 'Like',
      keyHint: '→',
      onPressed: () => onSwipe(SwipeAction.liked),
    );
    final play = _PlayButton(controller: controller, canPlay: canPlay);

    final message =
        controller.previewError ??
        (canPlay
            ? null
            : 'No preview for this song. Open it on YouTube Music to listen.');
    final messageText = message == null
        ? null
        : Text(
            message,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: colors.mutedText),
          );

    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              _SquareIconButton(
                tooltip: _undoTip,
                icon: Icons.undo_rounded,
                onPressed: undo,
              ),
              const SizedBox(width: 8),
              Expanded(child: skip),
              const SizedBox(width: 8),
              play,
              const SizedBox(width: 8),
              Expanded(child: like),
              const SizedBox(width: 8),
              _SquareIconButton(
                tooltip: _openTip,
                icon: Icons.open_in_new_rounded,
                onPressed: onOpenExternally,
              ),
            ],
          ),
          if (messageText != null) ...[const SizedBox(height: 10), messageText],
        ],
      );
    }

    final quiet = TextButton.styleFrom(
      foregroundColor: colors.mutedText,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      minimumSize: const Size(0, 36),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(child: skip),
            const SizedBox(width: 10),
            play,
            const SizedBox(width: 10),
            Expanded(child: like),
          ],
        ),
        const SizedBox(height: 10),
        Transform.translate(
          offset: const Offset(-8, 0),
          child: Wrap(
            spacing: 6,
            children: [
              Tooltip(
                message: _undoTip,
                child: TextButton.icon(
                  style: quiet,
                  onPressed: undo,
                  icon: const Icon(Icons.undo_rounded, size: 18),
                  label: const Text('Undo'),
                ),
              ),
              Tooltip(
                message: _openTip,
                child: TextButton.icon(
                  style: quiet,
                  onPressed: onOpenExternally,
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: const Text('Open in YouTube Music'),
                ),
              ),
            ],
          ),
        ),
        if (messageText != null) ...[const SizedBox(height: 6), messageText],
      ],
    );
  }
}

/// Skip / Like: a flat bordered button with a colored icon, an optional
/// label and the arrow key that does the same thing.
class _SwipeButton extends StatelessWidget {
  const _SwipeButton({
    required this.tooltip,
    required this.icon,
    required this.iconColor,
    required this.keyHint,
    required this.onPressed,
    this.label,
  });

  final String tooltip;
  final IconData icon;
  final Color iconColor;
  final String keyHint;
  final String? label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = SwipeColors.of(context);
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        excludeSemantics: true,
        child: Material(
          color: theme.colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: colors.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: SizedBox(
              height: 52,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 24, color: iconColor),
                  if (label != null) ...[
                    const SizedBox(width: 8),
                    Text(
                      label!,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      keyHint,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.mutedText,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.controller, required this.canPlay});

  final DiscoverController controller;
  final bool canPlay;

  @override
  Widget build(BuildContext context) {
    final colors = SwipeColors.of(context);
    final tooltip = !canPlay
        ? 'No preview available'
        : controller.isPlaying
        ? 'Pause preview (Space)'
        : 'Play preview (Space)';
    const size = 60.0;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        enabled: canPlay,
        label: tooltip,
        excludeSemantics: true,
        child: Opacity(
          opacity: canPlay ? 1 : 0.4,
          child: Material(
            color: colors.accent,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: canPlay ? controller.togglePlayback : null,
              child: SizedBox.square(
                dimension: size,
                child: Center(
                  child: controller.isPreviewLoading
                      ? SizedBox.square(
                          dimension: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: colors.onAccent,
                          ),
                        )
                      : Icon(
                          controller.isPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          size: 34,
                          color: colors.onAccent,
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SquareIconButton extends StatelessWidget {
  const _SquareIconButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = SwipeColors.of(context);
    final enabled = onPressed != null;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: tooltip,
        excludeSemantics: true,
        child: Material(
          color: theme.colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: colors.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: SizedBox.square(
              dimension: 46,
              child: Icon(
                icon,
                size: 22,
                color: enabled
                    ? theme.colorScheme.onSurface
                    : colors.mutedText.withValues(alpha: 0.5),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Up next" with the next cover thumbnail: real information instead of a
/// decorative stack of cards.
class _UpNext extends StatelessWidget {
  const _UpNext({required this.track});

  final SongTrack track;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = SwipeColors.of(context);
    return Container(
      margin: const EdgeInsets.only(top: 28),
      padding: const EdgeInsets.only(top: 16),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.line)),
      ),
      child: Row(
        children: [
          TrackArtwork(url: track.albumArtUrl, size: 40, borderRadius: 4),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Up next',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.mutedText,
                  ),
                ),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: track.name,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      TextSpan(
                        text: ' · ${track.artist}',
                        style: TextStyle(color: colors.mutedText),
                      ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
