import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:swipetunes/controllers/discover_controller.dart';
import 'package:swipetunes/controllers/youtube_controller.dart';
import 'package:swipetunes/models/youtube_playlist.dart';
import 'package:swipetunes/theme.dart';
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
      content = ListView.builder(
        padding: const EdgeInsets.only(bottom: 24),
        itemCount: youtube.playlists.length,
        itemBuilder: (context, index) {
          final playlist = youtube.playlists[index];
          return _PlaylistRow(
            playlist: playlist,
            isSeed: playlist.id == youtube.seedPlaylistId,
            isSync: playlist.id == youtube.syncPlaylistId,
            onTap: playlist.itemCount == 0
                ? null
                : () => _select(context, playlist),
          );
        },
      );
    }

    final colors = SwipeColors.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 600;
        final padding = pagePadding(constraints);
        return Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 760 + padding.horizontal),
            child: Padding(
              padding: padding.copyWith(bottom: 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PageHeader(
                    title: 'Seed playlist',
                    meta: youtube.playlists.isEmpty
                        ? null
                        : plural(youtube.playlists.length, 'playlist'),
                    compact: compact,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Pick a playlist that represents your taste. Recommendations '
                    'come from its artists and ones that sound like them.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.mutedText,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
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
                            : const Icon(Icons.refresh_rounded, size: 19),
                        label: const Text('Refresh'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => showDialog<void>(
                          context: context,
                          builder: (_) => const _CreatePlaylistDialog(),
                        ),
                        icon: const Icon(Icons.playlist_add_rounded, size: 19),
                        label: const Text('New playlist'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  SwitchListTile(
                    contentPadding: const EdgeInsets.only(left: 2),
                    title: const Text('Discovery only'),
                    subtitle: Text(
                      'Skip artists that are already in the seed playlist.',
                      style: TextStyle(color: colors.mutedText),
                    ),
                    value: context.select<DiscoverController, bool>(
                      (d) => d.discoveryOnly,
                    ),
                    onChanged: (value) => context
                        .read<DiscoverController>()
                        .setDiscoveryOnly(value),
                  ),
                  if (youtube.playlistsError != null &&
                      youtube.playlists.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    NoticeBanner(
                      kind: NoticeKind.error,
                      message: youtube.playlistsError!,
                      actionLabel: 'Retry',
                      onAction: youtube.loadPlaylists,
                    ),
                  ],
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Divider(height: 1, color: colors.line),
                  ),
                  const SizedBox(height: 6),
                  Expanded(child: content),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _PlaylistRow extends StatelessWidget {
  const _PlaylistRow({
    required this.playlist,
    required this.isSeed,
    required this.isSync,
    required this.onTap,
  });

  final YouTubePlaylist playlist;
  final bool isSeed;
  final bool isSync;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = SwipeColors.of(context);
    final empty = playlist.itemCount == 0;

    return Semantics(
      selected: isSeed,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: Material(
          color: isSeed ? colors.surfaceHigh : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(8),
            hoverColor: colors.surfaceHigh,
            child: Opacity(
              opacity: empty ? 0.55 : 1,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Row(
                  children: [
                    TrackArtwork(
                      url: playlist.thumbnailUrl,
                      size: 52,
                      borderRadius: 4,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            playlist.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            [
                              empty
                                  ? 'Empty'
                                  : plural(playlist.itemCount, 'song'),
                              if (isSync) 'receives your likes',
                            ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.mutedText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isSeed) ...[
                      const SizedBox(width: 12),
                      Icon(
                        Icons.check_rounded,
                        size: 18,
                        color: theme.colorScheme.onSurface,
                      ),
                      const SizedBox(width: 4),
                      Text('Seed', style: theme.textTheme.labelLarge),
                      const SizedBox(width: 6),
                    ],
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
