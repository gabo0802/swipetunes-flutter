import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:swipetunes/controllers/auth_controller.dart';
import 'package:swipetunes/pages/home_shell.dart';
import 'package:swipetunes/pages/login_page.dart';
import 'package:swipetunes/theme.dart';

class SwipeTunesApp extends StatelessWidget {
  const SwipeTunesApp({super.key});

  @override
  Widget build(BuildContext context) {
    final status = context.select<AuthController, AuthStatus>((a) => a.status);

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'SwipeTunes',
      theme: SwipeTunesTheme.light(),
      darkTheme: SwipeTunesTheme.dark(),
      home: switch (status) {
        AuthStatus.restoring => const _Splash(),
        AuthStatus.signedIn => const HomeShell(),
        AuthStatus.signedOut || AuthStatus.signingIn => const LoginPage(),
      },
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}
