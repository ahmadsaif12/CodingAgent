import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/app_theme.dart';
import 'core/update/update_prompt.dart';
import 'features/auth/auth_screen.dart';
import 'features/chat/chat_screen.dart';
import 'providers/auth_provider.dart';
import 'providers/chat_provider.dart';
import 'providers/theme_provider.dart';

void main() {
  runApp(const ProviderScope(child: CodingAgentApp()));
}

final navigatorKey = GlobalKey<NavigatorState>();

class CodingAgentApp extends ConsumerStatefulWidget {
  const CodingAgentApp({super.key});

  @override
  ConsumerState<CodingAgentApp> createState() => _CodingAgentAppState();
}

class _CodingAgentAppState extends ConsumerState<CodingAgentApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeCheckForUpdate());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _maybeCheckForUpdate();
  }

  void _maybeCheckForUpdate() {
    if (ref.read(authProvider).status == AuthStatus.unknown) return;
    final ctx = navigatorKey.currentContext;
    if (ctx != null) maybePromptForUpdate(ctx);
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final auth = ref.watch(authProvider);

    ref.listen<AuthState>(authProvider, (prev, next) {
      if (prev?.status != next.status && next.status == AuthStatus.unauthenticated) {
        ref.read(chatProvider.notifier).reset();
        // Ensure we drop any authenticated routes from the stack.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final nav = navigatorKey.currentState;
          if (nav != null) {
            nav.popUntil((r) => r.isFirst);
          }
        });
      }
    });

    return MaterialApp(
      navigatorKey: navigatorKey,
      title: 'AI Coding Agent',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: themeMode,
      home: switch (auth.status) {
        AuthStatus.unknown => const _Splash(),
        AuthStatus.authenticated => const ChatScreen(),
        AuthStatus.unauthenticated => const AuthScreen(),
      },
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.code, size: 56),
            SizedBox(height: 16),
            CircularProgressIndicator(),
          ],
        ),
      ),
    );
  }
}
