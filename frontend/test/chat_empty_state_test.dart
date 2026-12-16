import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/features/chat/chat_screen.dart';
import 'package:frontend/providers/auth_provider.dart';
import 'package:frontend/providers/chat_provider.dart';
import 'package:frontend/services/token_storage.dart';

class _FakeTokens extends TokenStorage {
  @override
  Future<String?> readAccess() async => null;
  @override
  Future<String?> readRefresh() async => null;
  @override
  Future<void> save({required String access, required String refresh}) async {}
  @override
  Future<void> saveAccess(String access) async {}
  @override
  Future<void> clear() async {}
}

/// Chat notifier that never touches the network; state stays the empty state.
class _TestChatNotifier extends ChatNotifier {
  _TestChatNotifier(super.chat);

  @override
  Future<void> loadConversations() async {}

  @override
  Future<void> loadModels() async {}
}

Future<void> _pumpEmptyChat(WidgetTester tester, Brightness brightness, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        tokenStorageProvider.overrideWithValue(_FakeTokens()),
        chatProvider.overrideWith(
          (ref) => _TestChatNotifier(ref.watch(chatServiceProvider)),
        ),
      ],
      child: MaterialApp(
        theme: buildTheme(brightness),
        home: const ChatScreen(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('empty-chat greeting+composer visible on small phone ($brightness)',
        (tester) async {
      const size = Size(320, 568);
      await _pumpEmptyChat(tester, brightness, size);

      final greeting = find.textContaining('Good ');
      final subtitle = find.text('What can I help with?');
      final composer = find.text('Ask anything');

      expect(greeting, findsOneWidget, reason: 'greeting must be in the tree');
      expect(subtitle, findsOneWidget);
      expect(composer, findsOneWidget);

      final greetingRect = tester.getRect(greeting);
      final composerRect = tester.getRect(composer);

      // Greeting sits in the upper part of the screen and is fully on-screen.
      expect(greetingRect.top, greaterThanOrEqualTo(0));
      expect(greetingRect.top, lessThan(size.height * 0.45),
          reason: 'greeting too low/off-screen: $greetingRect');
      expect(greetingRect.bottom, lessThanOrEqualTo(size.height));

      // Composer is below the greeting and still inside the viewport
      // (no scrolling needed to reach it on a small phone).
      expect(composerRect.top, greaterThan(greetingRect.bottom));
      expect(composerRect.bottom, lessThanOrEqualTo(size.height),
          reason: 'composer below viewport: $composerRect');
    });
  }
}
