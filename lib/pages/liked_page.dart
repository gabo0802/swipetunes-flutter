import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:swipetunes/controllers/discover_controller.dart';
import 'package:swipetunes/controllers/library_controller.dart';
import 'package:swipetunes/controllers/youtube_controller.dart';
import 'package:swipetunes/models/liked_song.dart';
import 'package:swipetunes/theme.dart';
import 'package:swipetunes/widgets/common.dart';

const _tabular = [FontFeature.tabularFigures()];

class LikedPage extends StatelessWidget {
  const LikedPage({super.key});

  @override
  Widget build(BuildContext context) {
    final liked = context.watch<LibraryController>().likedSongs;
    final youtube = context.watch<YouTubeController>();

    if (liked.isEmpty) {
      return const EmptyState(
        icon: Icons.favorite_outline_rounded,
        title: 'No liked songs yet',
        message:
            'Swipe right on songs you love. They\'ll be saved here and '
            'you can add them to a YouTube playlist.',
      );
    }

    final pending = youtube.unsyncedSongs.length;
    final meta = [
      plural(liked.length, 'song'),
      if (pending > 0) '$pending not on YouTube yet',
    ].join(' · ');
    final formatter = DateFormat.MMMd();

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 900;
        final compact = constraints.maxWidth < 600;
        final padding = pagePadding(constraints);

        Widget row(int index) {
          final song = liked[index];
          return _LikedRow(
            key: ValueKey(song.track.id),
            index: index,
            song: song,
            synced: song.isSyncedTo(youtube.syncPlaylistId),
            dateLabel: formatter.format(song.likedAt),
            detailed: !compact,
          );
        }

        final header = PageHeader(title: 'Liked', meta: meta, compact: compact);

        if (!wide) {
          return CustomScrollView(
            slivers: [
              SliverPadding(
                padding: padding.copyWith(bottom: 0),
                sliver: SliverList.list(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(left: 2),
                      child: header,
                    ),
                    const SizedBox(height: 14),
                    _SyncPanel(youtube: youtube),
                    if (!compact) const _TableHeader(),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
              SliverPadding(
                padding: padding.copyWith(top: 0),
                sliver: SliverList.builder(
                  itemCount: liked.length,
                  itemBuilder: (_, i) => row(i),
                ),
              ),
            ],
          );
        }

        return Padding(
          padding: EdgeInsets.only(left: padding.left, right: padding.right),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: EdgeInsets.only(top: padding.top),
                      sliver: SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.only(left: 10),
                          child: header,
                        ),
                      ),
                    ),
                    const SliverToBoxAdapter(child: _TableHeader()),
                    SliverPadding(
                      padding: EdgeInsets.only(top: 6, bottom: padding.bottom),
                      sliver: SliverList.builder(
                        itemCount: liked.length,
                        itemBuilder: (_, i) => row(i),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 40),
              SizedBox(
                width: 300,
                child: SingleChildScrollView(
                  // Lines the panel up with the table header.
                  padding: EdgeInsets.only(top: padding.top + 62),
                  child: _SyncPanel(youtube: youtube),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Column labels for the desktop tracklist. Widths match [_LikedRow].
class _TableHeader extends StatelessWidget {
  const _TableHeader();

  @override
  Widget build(BuildContext context) {
    final colors = SwipeColors.of(context);
    final style = Theme.of(context).textTheme.labelMedium
        ?.copyWith(color: colors.mutedText, fontWeight: FontWeight.w500);
    return ExcludeSemantics(
      child: Container(
        margin: const EdgeInsets.only(top: 18),
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.line)),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 22,
              child: Text('#', style: style, textAlign: TextAlign.center),
            ),
            const SizedBox(width: 12 + 44 + 12),
            Expanded(child: Text('Title', style: style)),
            SizedBox(width: 64, child: Text('Liked', style: style)),
            SizedBox(width: 84, child: Text('YouTube', style: style)),
            const SizedBox(width: 40),
          ],
        ),
      ),
    );
  }
}

class _LikedRow extends StatefulWidget {
  const _LikedRow({
    super.key,
    required this.index,
    required this.song,
    required this.synced,
    required this.dateLabel,
    required this.detailed,
  });

  final int index;
  final LikedSong song;
  final bool synced;
  final String dateLabel;

  /// Desktop tracklist row (number, date, status text, delete on hover)
  /// rather than the compact phone row.
  final bool detailed;

  @override
  State<_LikedRow> createState() => _LikedRowState();
}

class _LikedRowState extends State<_LikedRow> {
  bool _hovered = false;
  bool _focused = false;

  void _remove() {
    final library = context.read<LibraryController>();
    final removed = library.unlike(widget.song.track.id);
    if (removed == null) {
      return;
    }
    final (index, likedSong) = removed;
    showSnack(
      context,
      'Removed "${widget.song.track.name}"',
      action: SnackBarAction(
        label: 'Undo',
        onPressed: () => library.restoreLiked(index, likedSong),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = SwipeColors.of(context);
    final track = widget.song.track;
    final synced = widget.synced;
    final detailed = widget.detailed;
    final showDelete = _hovered || _focused;

    final status = detailed
        ? SizedBox(
            width: 84,
            child: Row(
              children: [
                Icon(
                  synced ? Icons.check_circle_rounded : Icons.schedule_rounded,
                  size: 17,
                  color: synced ? colors.like : colors.mutedText,
                ),
                const SizedBox(width: 5),
                Text(
                  synced ? 'Saved' : 'Not yet',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                    color: synced
                        ? theme.colorScheme.onSurface
                        : colors.mutedText,
                  ),
                ),
              ],
            ),
          )
        : Tooltip(
            message: synced ? 'Saved to YouTube' : 'Not on YouTube yet',
            child: Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Icon(
                synced ? Icons.check_circle_rounded : Icons.schedule_rounded,
                size: 19,
                color: synced ? colors.like : colors.mutedText,
              ),
            ),
          );

    // Play-preview slot (parallel branch): the number cell turns into a play
    // button on hover and level bars while playing; on phones the artwork
    // is the play target.
    final content = Row(
      children: [
        if (detailed) ...[
          SizedBox(
            width: 22,
            child: Text(
              '${widget.index + 1}',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.mutedText,
                fontWeight: FontWeight.w500,
                fontFeatures: _tabular,
              ),
            ),
          ),
          const SizedBox(width: 12),
        ],
        TrackArtwork(url: track.albumArtUrl, size: 44, borderRadius: 4),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                track.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                detailed
                    ? track.artist
                    : '${track.artist} · ${widget.dateLabel}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.mutedText,
                ),
              ),
            ],
          ),
        ),
        if (detailed)
          SizedBox(
            width: 64,
            child: Text(
              widget.dateLabel,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.mutedText,
                fontFeatures: _tabular,
              ),
            ),
          ),
        status,
        if (detailed)
          SizedBox(
            width: 40,
            child: AnimatedOpacity(
              opacity: showDelete ? 1 : 0,
              duration: const Duration(milliseconds: 120),
              child: IconButton(
                tooltip: 'Remove from liked',
                visualDensity: VisualDensity.compact,
                iconSize: 20,
                color: colors.mutedText,
                icon: const Icon(Icons.delete_outline_rounded),
                onPressed: _remove,
              ),
            ),
          ),
      ],
    );

    return Dismissible(
      key: ValueKey('dismiss-${track.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: colors.nopeContainer,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Icon(
          Icons.delete_outline_rounded,
          color: theme.colorScheme.onSurface,
        ),
      ),
      onDismissed: (_) => _remove(),
      child: Semantics(
        // Phones have no delete button; keep removal reachable.
        customSemanticsActions: {
          const CustomSemanticsAction(label: 'Remove from liked'): _remove,
        },
        child: MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onFocusChange: (f) => setState(() => _focused = f),
            child: Material(
              color: _hovered ? colors.surfaceHigh : Colors.transparent,
              borderRadius: BorderRadius.circular(6),
              child: InkWell(
                borderRadius: BorderRadius.circular(6),
                hoverColor: Colors.transparent,
                onTap: () =>
                    context.read<DiscoverController>().openExternally(track),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: detailed ? 10 : 4,
                    vertical: detailed ? 6 : 7,
                  ),
                  child: content,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Sync liked songs to the YouTube playlist, with the quota it will use.
class _SyncPanel extends StatelessWidget {
  const _SyncPanel({required this.youtube});

  final YouTubeController youtube;

  Future<void> _sync(BuildContext context) async {
    final message = await youtube.syncLikedSongs();
    if (context.mounted) {
      showSnack(context, message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = SwipeColors.of(context);
    final pending = youtube.unsyncedSongs.length;
    final target =
        youtube.syncPlaylist?.title ??
        (youtube.syncPlaylistId == null
            ? YouTubeController.defaultSyncPlaylistTitle
            : 'your SwipeTunes playlist');
    final bold = TextStyle(
      color: theme.colorScheme.onSurface,
      fontWeight: FontWeight.w600,
    );

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Save to YouTube Music',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
              fontSize: 17,
            ),
          ),
          const SizedBox(height: 6),
          Text.rich(
            TextSpan(
              children: pending == 0
                  ? [
                      const TextSpan(text: 'Everything you liked is in '),
                      TextSpan(text: target, style: bold),
                      const TextSpan(text: '.'),
                    ]
                  : [
                      TextSpan(
                        text:
                            '${plural(pending, 'song')} '
                            '${pending == 1 ? 'isn\'t' : 'aren\'t'} in ',
                      ),
                      TextSpan(text: target, style: bold),
                      TextSpan(
                        text: youtube.syncPlaylistId == null
                            ? ' yet. It\'s created on your first sync.'
                            : ' yet.',
                      ),
                    ],
            ),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.mutedText,
              height: 1.45,
            ),
          ),
          if (pending > 0 && !youtube.isSyncing)
            _QuotaMeter(thisSync: youtube.estimatedSyncQuota),
          const SizedBox(height: 16),
          if (youtube.isSyncing) ...[
            LinearProgressIndicator(
              value: youtube.syncTotal == 0
                  ? null
                  : youtube.syncDone / youtube.syncTotal,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    youtube.syncTotal == 0
                        ? 'Preparing playlist…'
                        : 'Adding ${youtube.syncDone} of ${youtube.syncTotal}…',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontFeatures: _tabular,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: youtube.cancelSync,
                  child: const Text('Stop'),
                ),
              ],
            ),
          ] else
            FilledButton.icon(
              onPressed: pending == 0 ? null : () => _sync(context),
              icon: const Icon(Icons.sync_rounded, size: 19),
              label: Text(
                pending == 0 ? 'Up to date' : 'Sync ${plural(pending, 'song')}',
              ),
            ),
        ],
      ),
    );
  }
}

/// YouTube's daily API quota and what this sync will take from it.
///
/// [usedToday] is null until quota tracking lands (parallel branch); the bar
/// then shows only this sync's share.
class _QuotaMeter extends StatelessWidget {
  const _QuotaMeter({required this.thisSync});

  static const int dailyLimit = 10000;

  final int thisSync;
  final int? usedToday = null;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = SwipeColors.of(context);
    final number = NumberFormat.decimalPattern();
    final used = usedToday;
    final small = theme.textTheme.labelMedium?.copyWith(
      fontWeight: FontWeight.w500,
      fontFeatures: _tabular,
    );

    double share(int units) => (units / dailyLimit).clamp(0.0, 1.0);

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  used == null ? 'YouTube quota' : 'YouTube quota today',
                  style: small,
                ),
              ),
              Text(
                used == null
                    ? '${number.format(dailyLimit)} a day'
                    : '${number.format(used)} of ${number.format(dailyLimit)} used',
                style: small?.copyWith(color: colors.mutedText),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Semantics(
            label: 'This sync uses about $thisSync of $dailyLimit daily units',
            excludeSemantics: true,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: SizedBox(
                height: 6,
                child: LayoutBuilder(
                  builder: (context, box) {
                    final usedWidth = box.maxWidth * share(used ?? 0);
                    // Keep this sync visible even when it's a sliver.
                    final syncWidth = (box.maxWidth * share(thisSync)).clamp(
                      4.0,
                      box.maxWidth - usedWidth,
                    );
                    return ColoredBox(
                      color: colors.surfaceHigh,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            width: usedWidth,
                            child: ColoredBox(color: colors.mutedText),
                          ),
                          SizedBox(
                            width: syncWidth,
                            child: ColoredBox(
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: 0.45,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
          const SizedBox(height: 7),
          Text(
            'This sync uses about ${number.format(thisSync)} '
            '(~150 per song). If it runs out, sync again tomorrow.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.mutedText,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}
