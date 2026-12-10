import 'package:material_ui/material_ui.dart';
import 'package:swipetunes/theme.dart';

/// Network artwork with a placeholder while loading and on failure.
class TrackArtwork extends StatelessWidget {
  const TrackArtwork({
    super.key,
    required this.url,
    this.size,
    this.borderRadius = 12,
    this.semanticLabel,
  });

  final String url;

  /// Square size; null fills the parent.
  final double? size;
  final double borderRadius;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final placeholder = ColoredBox(
      color: SwipeColors.of(context).surfaceHigh,
      child: Center(
        child: Icon(
          Icons.music_note_rounded,
          size: size == null ? 72 : size! * 0.45,
          color: scheme.onSurfaceVariant,
        ),
      ),
    );

    // Decode at display size instead of full resolution.
    final cacheSize = size == null
        ? null
        : (size! * MediaQuery.devicePixelRatioOf(context)).round();

    final image = url.isEmpty
        ? placeholder
        : Image.network(
            url,
            fit: BoxFit.cover,
            cacheWidth: cacheSize,
            semanticLabel: semanticLabel,
            frameBuilder: (context, child, frame, wasSyncLoaded) {
              if (wasSyncLoaded || frame != null) {
                return child;
              }
              return placeholder;
            },
            errorBuilder: (context, error, stackTrace) => placeholder,
          );

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(width: size, height: size, child: image),
    );
  }
}

enum NoticeKind { info, error }

/// Inline message with optional action, used for errors and hints.
class NoticeBanner extends StatelessWidget {
  const NoticeBanner({
    super.key,
    required this.message,
    this.kind = NoticeKind.info,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final NoticeKind kind;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = SwipeColors.of(context);
    final theme = Theme.of(context);
    final isError = kind == NoticeKind.error;

    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
        decoration: BoxDecoration(
          color: isError ? colors.nopeContainer : colors.surfaceHigh,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(
              isError
                  ? Icons.error_outline_rounded
                  : Icons.info_outline_rounded,
              size: 20,
              color: theme.colorScheme.onSurface,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(message, style: theme.textTheme.bodyMedium)),
            if (actionLabel != null && onAction != null)
              TextButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ),
      ),
    );
  }
}

/// Centered message for empty / error / loading states.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
    this.isError = false,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = SwipeColors.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 36,
                color: isError ? colors.nope : colors.mutedText,
              ),
              const SizedBox(height: 14),
              Text(
                title,
                textAlign: TextAlign.center,
                style: SwipeType.display(30),
              ),
              if (message != null) ...[
                const SizedBox(height: 8),
                Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.mutedText,
                    height: 1.45,
                  ),
                ),
              ],
              if (action != null) ...[const SizedBox(height: 20), action!],
            ],
          ),
        ),
      ),
    );
  }
}

/// Page padding for the tabs: roomy on desktop, tight on phones.
EdgeInsets pagePadding(BoxConstraints constraints) => constraints.maxWidth < 600
    ? const EdgeInsets.fromLTRB(16, 8, 16, 24)
    : const EdgeInsets.fromLTRB(44, 36, 44, 32);

/// Big condensed page title with a quiet count or note after it.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.meta,
    this.trailing,
    this.compact = false,
  });

  final String title;
  final String? meta;
  final Widget? trailing;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = SwipeColors.of(context);
    final heading = Wrap(
      crossAxisAlignment: WrapCrossAlignment.end,
      spacing: 12,
      runSpacing: 2,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: SwipeType.display(compact ? 36 : 46)),
        ),
        if (meta != null)
          Padding(
            padding: EdgeInsets.only(bottom: compact ? 4 : 6),
            child: Text(
              meta!,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: colors.mutedText,
                fontWeight: FontWeight.w500,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
      ],
    );
    if (trailing == null) {
      return heading;
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(child: heading),
        const SizedBox(width: 12),
        trailing!,
      ],
    );
  }
}

/// "1 song" / "3 songs".
String plural(int count, String noun) => '$count $noun${count == 1 ? '' : 's'}';

void showSnack(BuildContext context, String message, {SnackBarAction? action}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), action: action));
}
