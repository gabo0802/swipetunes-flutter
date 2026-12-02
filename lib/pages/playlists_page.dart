import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:swipetunes/controllers/discover_controller.dart';
import 'package:swipetunes/controllers/youtube_controller.dart';
import 'package:swipetunes/models/youtube_playlist.dart';
import 'package:swipetunes/utils/errors.dart';
import 'package:swipetunes/widgets/common.dart';

/// Choose which YouTube playlist seeds recommendations.
class PlaylistsPage extends StatelessWidget {
  const PlaylistsPage({super.key, required this.onSeedSelected});

  final VoidCallback onSeedSelected;

  Future<void> _select(BuildContext context, YouTubePlaylist playlist) async {
    final youtube = context.read<YouTubeController>();
    final discover = context.read<DiscoverController>();
    if (playlist.id == youtube.seedPlaylistId) {
      onSeedSelected();
      return;
    }
    await youtube.selectSeedPlaylist(playlist.id);
    onSeedSelected();
    await discover.loadBatch(reset: true);
  }

  @override
  Widget build(BuildContext context) {
    final youtube = context.watch<YouTubeController>();
    final theme = Theme.of(context);

    Widget content;
    if (youtube.isLoadingPlaylists && youtube.playlists.isEmpty) {
      content = const Center(child: CircularProgressIndicator());
    } else if (youtube.playlistsError != null && youtube.playlists.isEmpty) {
      content = EmptyState(
        icon: Icons.cloud_off_rounded,
        isError: true,
        title: 'Couldn\'t load your playlists',
        message: youtube.playlistsError,
        action: FilledButton.icon(
          onPressed: youtube.loadPlaylists,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Try again'),
        ),
      );
    } else if (youtube.playlists.isEmpty) {
      content = EmptyState(
        icon: Icons.queue_music_rounded,
        title: 'No playlists on this account',
        message:
            'Add a few songs you love to a YouTube Music playlist, then '
            'refresh. SwipeTunes uses its artists to find new music.',
        action: FilledButton.icon(
          onPressed: youtube.loadPlaylists,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Refresh'),
        ),
      );
    } else {
      content = ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        itemCount: youtube.playlists.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          final playlist = youtube.playlists[index];
          final isSeed = playlist.id == youtube.seedPlaylistId;
          final isSync = playlist.id == youtube.syncPlaylistId;
          return Card(
            child: ListTile(
              selected: isSeed,
              contentPadding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
              leading: TrackArtwork(
                url: playlist.thumbnailUrl,
                size: 52,
                borderRadius: 8,
              ),
              title: Text(
                playlist.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                [
                  '${playlist.itemCount} songs',
                  if (isSync) 'receives your likes',
                ].join(' · '),
              ),
              trailing: isSeed
                  ? const Chip(
                      avatar: Icon(Icons.check_rounded, size: 18),
                      label: Text('Seed'),
                    )
                  : null,
              onTap: playlist.itemCount == 0
                  ? null
                  : () => _select(context, playlist),
            ),
          );
        },
      );
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Seed playlist',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Pick a playlist that represents your taste. Recommendations '
                    'come from artists similar to the ones in it.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Discovery only'),
                    subtitle: const Text(
                      'Skip artists that are already in the seed playlist.',
                    ),
                    value: context.select<DiscoverController, bool>(
                      (d) => d.discoveryOnly,
                    ),
                    onChanged: (value) => context
                        .read<DiscoverController>()
                        .setDiscoveryOnly(value),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: youtube.isLoadingPlaylists
                            ? null
                            : youtube.loadPlaylists,
                        icon: youtube.isLoadingPlaylists
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.refresh_rounded),
                        label: const Text('Refresh'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => showDialog<void>(
                          context: context,
                          builder: (_) => const _CreatePlaylistDialog(),
                        ),
                        icon: const Icon(Icons.playlist_add_rounded),
                        label: const Text('New playlist'),
                      ),
                    ],
                  ),
                  if (youtube.playlistsError != null &&
                      youtube.playlists.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    NoticeBanner(
                      kind: NoticeKind.error,
                      message: youtube.playlistsError!,
                      actionLabel: 'Retry',
                      onAction: youtube.loadPlaylists,
                    ),
                  ],
                ],
              ),
            ),
            Expanded(child: content),
          ],
        ),
      ),
    );
  }
}

class _CreatePlaylistDialog extends StatefulWidget {
  const _CreatePlaylistDialog();

  @override
  State<_CreatePlaylistDialog> createState() => _CreatePlaylistDialogState();
}

class _CreatePlaylistDialogState extends State<_CreatePlaylistDialog> {
  final _title = TextEditingController();
  final _description = TextEditingController();
  bool _isSaving = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Give the playlist a name.');
      return;
    }
    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      await context.read<YouTubeController>().createPlaylist(
        title: title,
        description: _description.text.trim(),
      );
      if (mounted) {
        Navigator.of(context).pop();
        showSnack(context, 'Created "$title". It\'s private on YouTube.');
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _error = describeError(error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('New YouTube playlist'),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _title,
              autofocus: true,
              enabled: !_isSaving,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _description,
              enabled: !_isSaving,
              onSubmitted: (_) => _submit(),
              decoration: const InputDecoration(
                labelText: 'Description (optional)',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _isSaving ? null : _submit,
          child: _isSaving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Create'),
        ),
      ],
    );
  }
}
