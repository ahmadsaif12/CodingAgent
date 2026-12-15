import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/app_theme.dart';
import 'core/update/update_prompt.dart';
import 'features/auth/auth_screen.dart';
import 'features/chat/chat_screen.dart';
import 'providers/auth_provider.dart';
import 'providers/theme_provider.dart';

void main() {
  runApp(const ProviderScope(child: CodingAgentApp()));
}

final navigatorKey = GlobalKey<NavigatorState>();

class CodingAgentApp extends ConsumerWidget {
  const CodingAgentApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final auth = ref.watch(authProvider);
    // Silent one-time check for a CI-published update after startup.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = navigatorKey.currentContext;
      if (ctx != null) autoCheckForUpdateOnce(ctx);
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
