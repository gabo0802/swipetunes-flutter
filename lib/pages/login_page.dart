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
    final isSigningIn = auth.status == AuthStatus.signingIn;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                children: [
                  Text(
                    'swipetunes',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.displayMedium?.copyWith(
                      color: colors.brand,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1.4,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Find new music by swiping. Hear a preview, swipe right to '
                    'keep it, left to skip.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 28),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const _Step(
                            icon: Icons.queue_music_rounded,
                            text: 'Pick one of your YouTube Music playlists',
                          ),
                          const _Step(
                            icon: Icons.headphones_rounded,
                            text: 'Hear 30-second previews of similar artists',
                          ),
                          const _Step(
                            icon: Icons.favorite_rounded,
                            text:
                                'Save the ones you like back to YouTube Music',
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 16,
                                ),
                              ),
                              onPressed: (!auth.isConfigured || isSigningIn)
                                  ? null
                                  : auth.signIn,
                              icon: isSigningIn
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.login_rounded),
                              label: Text(
                                isSigningIn
                                    ? 'Finish signing in in your browser…'
                                    : 'Continue with Google',
                              ),
                            ),
                          ),
                          if (isSigningIn) ...[
                            const SizedBox(height: 8),
                            Text(
                              'A browser tab opened for Google sign-in. Come back '
                              'here when you\'re done.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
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
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = SwipeColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: colors.like,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 20, color: colors.onLike),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.bodyLarge),
          ),
        ],
      ),
    );
  }
}
