import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:swipetunes/controllers/discover_controller.dart';
import 'package:swipetunes/controllers/library_controller.dart';
import 'package:swipetunes/models/swipe_log_entry.dart';
import 'package:swipetunes/theme.dart';
import 'package:swipetunes/widgets/common.dart';

enum _Filter { all, liked, skipped }

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  _Filter _filter = _Filter.all;

  Future<void> _confirmClear() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear swipe history?'),
        content: const Text(
          'Liked songs are kept. Recommendations will still avoid songs you '
          'have already seen.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await context.read<LibraryController>().clearHistory();
    }
  }

  /// "Today", "Yesterday", "Monday" within a week, else "Nov 24".
  static String _dayLabel(DateTime day, DateTime today) {
    final diff = today.difference(day).inDays;
    if (diff == 0) {
      return 'Today';
    }
    if (diff == 1) {
      return 'Yesterday';
    }
    if (diff < 7) {
      return DateFormat.EEEE().format(day);
    }
    return DateFormat.MMMd().format(day);
  }

  @override
  Widget build(BuildContext context) {
    final history = context.watch<LibraryController>().history;

    if (history.isEmpty) {
      return const EmptyState(
        icon: Icons.history_rounded,
        title: 'No swipes yet',
        message: 'Songs you like or skip will show up here.',
      );
    }

    final filtered = switch (_filter) {
      _Filter.all => history,
      _Filter.liked => history.where((e) => e.isLike).toList(),
      _Filter.skipped => history.where((e) => !e.isLike).toList(),
    };
    final likes = history.where((e) => e.isLike).length;

    // Newest first, split into days.
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final items = <Object>[];
    DateTime? lastDay;
    for (final entry in filtered) {
      final t = entry.timestamp;
      final day = DateTime(t.year, t.month, t.day);
      if (day != lastDay) {
        items.add(_dayLabel(day, today));
        lastDay = day;
      }
      items.add(entry);
    }

    final filter = SegmentedButton<_Filter>(
      showSelectedIcon: false,
      segments: const [
        ButtonSegment(value: _Filter.all, label: Text('All')),
        ButtonSegment(value: _Filter.liked, label: Text('Liked')),
        ButtonSegment(value: _Filter.skipped, label: Text('Skipped')),
      ],
      selected: {_filter},
      onSelectionChanged: (s) => setState(() => _filter = s.first),
    );
    final clear = IconButton(
      tooltip: 'Clear history',
      onPressed: _confirmClear,
      icon: const Icon(Icons.delete_sweep_outlined),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 600;
        final padding = pagePadding(constraints);
        final timeFormat = DateFormat.jm();

        return Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 760 + padding.horizontal),
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: padding.copyWith(bottom: 0),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        PageHeader(
                          title: 'History',
                          meta:
                              '${plural(history.length, 'swipe')} · '
                              '${plural(likes, 'like')}',
                          compact: compact,
                          trailing: compact ? clear : null,
                        ),
                        const SizedBox(height: 18),
                        Row(
                          children: [
                            if (compact) Flexible(child: filter) else filter,
                            if (!compact) ...[const Spacer(), clear],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                if (filtered.isEmpty)
                  SliverPadding(
                    padding: padding.copyWith(top: 32),
                    sliver: SliverToBoxAdapter(
                      child: Text(
                        _filter == _Filter.liked
                            ? 'No likes in your history.'
                            : 'Nothing skipped yet.',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: SwipeColors.of(context).mutedText,
                        ),
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: padding.copyWith(top: 8),
                    sliver: SliverList.builder(
                      itemCount: items.length,
                      itemBuilder: (context, index) => switch (items[index]) {
                        final String day => _DayHeading(label: day),
                        final SwipeLogEntry entry => _HistoryRow(
                          entry: entry,
                          time: timeFormat.format(entry.timestamp),
                        ),
                        _ => const SizedBox.shrink(),
                      },
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _DayHeading extends StatelessWidget {
  const _DayHeading({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = SwipeColors.of(context);
    return Semantics(
      header: true,
      child: Container(
        margin: const EdgeInsets.only(top: 18, bottom: 4),
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.line)),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelLarge
              ?.copyWith(color: colors.mutedText),
        ),
      ),
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.entry, required this.time});

  final SwipeLogEntry entry;
  final String time;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = SwipeColors.of(context);
    final isLiked = entry.action == SwipeAction.liked;

    return InkWell(
      borderRadius: BorderRadius.circular(6),
      hoverColor: colors.surfaceHigh,
      onTap: () =>
          context.read<DiscoverController>().openExternally(entry.track),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
        child: Row(
          children: [
            TrackArtwork(
              url: entry.track.albumArtUrl,
              size: 44,
              borderRadius: 4,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.track.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    '${entry.track.artist} · $time',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.mutedText,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 84,
              child: Row(
                children: [
                  Icon(
                    isLiked ? Icons.favorite_rounded : Icons.close_rounded,
                    size: 17,
                    color: isLiked ? colors.like : colors.nope,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    isLiked ? 'Liked' : 'Skipped',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                      color: isLiked
                          ? theme.colorScheme.onSurface
                          : colors.mutedText,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
