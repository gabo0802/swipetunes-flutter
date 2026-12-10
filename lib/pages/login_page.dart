import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:swipetunes/controllers/auth_controller.dart';
import 'package:swipetunes/theme.dart';
import 'package:swipetunes/widgets/common.dart';

class LoginPage extends StatelessWidget {
  const LoginPage({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final theme = Theme.of(context);
    final colors = SwipeColors.of(context);

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 600;
            return SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 24 : 48,
                vertical: compact ? 28 : 48,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight - (compact ? 56 : 96),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            'swipetunes',
                            style: SwipeType.wordmark(compact ? 30 : 34),
                          ),
                        ),
                        SizedBox(height: compact ? 40 : 56),
                        Text(
                          'New music,\none swipe at a time.',
                          style: SwipeType.display(compact ? 44 : 56),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Hear a 30-second preview. Swipe right to keep it, '
                          'left to skip.',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w400,
                            color: colors.mutedText,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 32),
                        const _Step(
                          number: 1,
                          text: 'Pick one of your YouTube Music playlists.',
                        ),
                        const _Step(
                          number: 2,
                          text:
                              'Swipe through songs from its artists and '
                              'ones that sound like them.',
                        ),
                        const _Step(
                          number: 3,
                          text: 'Save the ones you like back to YouTube Music.',
                        ),
                        const SizedBox(height: 32),
                        const _SignIn(),
                        if (!auth.isConfigured) ...[
                          const SizedBox(height: 16),
                          NoticeBanner(
                            kind: NoticeKind.error,
                            message: auth.setupInstructions,
                          ),
                        ],
                        if (auth.errorMessage != null) ...[
                          const SizedBox(height: 16),
                          NoticeBanner(
                            kind: NoticeKind.error,
                            message: auth.errorMessage!,
                            actionLabel: 'Dismiss',
                            onAction: auth.clearError,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// The sign-in button and what happens while it's in progress. Kept apart
/// so platform-specific sign-in (e.g. native Google sign-in on mobile) can
/// change this without touching the page layout.
class _SignIn extends StatelessWidget {
  const _SignIn();

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    final colors = SwipeColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final isSigningIn = auth.status == AuthStatus.signingIn;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: (!auth.isConfigured || isSigningIn) ? null : auth.signIn,
          icon: isSigningIn
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: scheme.onSurface,
                  ),
                )
              : const Icon(Icons.login_rounded, size: 20),
          label: Text(
            isSigningIn
                ? 'Finish signing in in your browser…'
                : 'Continue with Google',
          ),
        ),
        const SizedBox(height: 10),
        Text(
          isSigningIn
              ? 'A browser tab opened for Google sign-in. Come back here when '
                    'you\'re done.'
              : 'Uses your YouTube account to read playlists and save likes.',
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: colors.mutedText, height: 1.4),
        ),
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.number, required this.text});

  final int number;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = SwipeColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.line)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 28,
            child: Text(
              '$number',
              style: theme.textTheme.bodyLarge?.copyWith(
                color: colors.mutedText,
                fontWeight: FontWeight.w500,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodyLarge?.copyWith(height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}
