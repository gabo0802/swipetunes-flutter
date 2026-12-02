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
    final formatter = DateFormat('MMM d · h:mm a');
    final colors = SwipeColors.of(context);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
              child: Row(
                children: [
                  Expanded(
                    child: SegmentedButton<_Filter>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: _Filter.all, label: Text('All')),
                        ButtonSegment(
                          value: _Filter.liked,
                          label: Text('Liked'),
                        ),
                        ButtonSegment(
                          value: _Filter.skipped,
                          label: Text('Skipped'),
                        ),
                      ],
                      selected: {_filter},
                      onSelectionChanged: (s) =>
                          setState(() => _filter = s.first),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Clear history',
                    onPressed: _confirmClear,
                    icon: const Icon(Icons.delete_sweep_rounded),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                itemCount: filtered.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final entry = filtered[index];
                  final isLiked = entry.action == SwipeAction.liked;
                  return Card(
                    child: ListTile(
                      leading: TrackArtwork(
                        url: entry.track.albumArtUrl,
                        size: 48,
                        borderRadius: 8,
                      ),
                      title: Text(
                        entry.track.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${entry.track.artist} · ${formatter.format(entry.timestamp)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => context
                          .read<DiscoverController>()
                          .openExternally(entry.track),
                      trailing: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: isLiked
                              ? colors.likeContainer
                              : colors.nopeContainer,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isLiked
                                  ? Icons.favorite_rounded
                                  : Icons.close_rounded,
                              size: 16,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              isLiked ? 'Liked' : 'Skipped',
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
