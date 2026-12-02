import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:swipetunes/controllers/discover_controller.dart';
import 'package:swipetunes/controllers/library_controller.dart';
import 'package:swipetunes/controllers/youtube_controller.dart';
import 'package:swipetunes/models/liked_song.dart';
import 'package:swipetunes/theme.dart';
import 'package:swipetunes/widgets/common.dart';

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

    final formatter = DateFormat.MMMd();
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              sliver: SliverToBoxAdapter(child: _SyncCard(youtube: youtube)),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              sliver: SliverList.separated(
                itemCount: liked.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final song = liked[index];
                  return _LikedTile(
                    key: ValueKey(song.track.id),
                    song: song,
                    synced: song.isSyncedTo(youtube.syncPlaylistId),
                    dateLabel: formatter.format(song.likedAt),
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

class _LikedTile extends StatelessWidget {
  const _LikedTile({
    super.key,
    required this.song,
    required this.synced,
    required this.dateLabel,
  });

  final LikedSong song;
  final bool synced;
  final String dateLabel;

  void _remove(BuildContext context) {
    final library = context.read<LibraryController>();
    final removed = library.unlike(song.track.id);
    if (removed == null) {
      return;
    }
    final (index, likedSong) = removed;
    showSnack(
      context,
      'Removed "${song.track.name}"',
      action: SnackBarAction(
        label: 'Undo',
        onPressed: () => library.restoreLiked(index, likedSong),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Dismissible(
      key: ValueKey('dismiss-${song.track.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        decoration: BoxDecoration(
          color: SwipeColors.of(context).nopeContainer,
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Icon(Icons.delete_outline_rounded),
      ),
      onDismissed: (_) => _remove(context),
      child: Card(
        child: ListTile(
          contentPadding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
          leading: TrackArtwork(
            url: song.track.albumArtUrl,
            size: 52,
            borderRadius: 8,
          ),
          title: Text(
            song.track.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            '${song.track.artist} · $dateLabel',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          onTap: () =>
              context.read<DiscoverController>().openExternally(song.track),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Tooltip(
                message: synced ? 'In your YouTube playlist' : 'Not synced yet',
                child: Icon(
                  synced ? Icons.cloud_done_rounded : Icons.cloud_queue_rounded,
                  color: synced ? scheme.primary : scheme.onSurfaceVariant,
                  size: 20,
                ),
              ),
              IconButton(
                tooltip: 'Remove from liked',
                icon: const Icon(Icons.delete_outline_rounded),
                onPressed: () => _remove(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SyncCard extends StatelessWidget {
  const _SyncCard({required this.youtube});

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
    final pending = youtube.unsyncedSongs.length;
    final target =
        youtube.syncPlaylist?.title ??
        (youtube.syncPlaylistId == null
            ? '${YouTubeController.defaultSyncPlaylistTitle} (created on first sync)'
            : 'your SwipeTunes playlist');
    final quota = youtube.estimatedSyncQuota;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.cloud_upload_outlined,
                  color: SwipeColors.of(context).brand,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Save to YouTube Music',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              pending == 0
                  ? 'All liked songs are in "$target".'
                  : '$pending song${pending == 1 ? '' : 's'} not yet in "$target".',
              style: theme.textTheme.bodyMedium,
            ),
            if (pending > 0) ...[
              const SizedBox(height: 4),
              Text(
                'Uses about $quota of YouTube\'s 10,000 daily API units '
                '(~150 per song). If the quota runs out, sync again tomorrow.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 12),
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
                icon: const Icon(Icons.sync_rounded),
                label: Text(
                  pending == 0 ? 'Up to date' : 'Sync $pending to YouTube',
                ),
              ),
          ],
        ),
      ),
    );
  }
}
