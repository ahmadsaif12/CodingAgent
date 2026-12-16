import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/features/chat/chat_screen.dart';
import 'package:frontend/features/chat/widgets/message_bubble.dart';
import 'package:frontend/models/chat_message.dart';
import 'package:frontend/models/conversation.dart';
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

class _TestChatNotifier extends ChatNotifier {
  _TestChatNotifier(
    super.chat, {
    List<Conversation> conversations = const [],
    List<ChatMessage> messages = const [],
  }) {
    state = ChatState(conversations: conversations, messages: messages);
  }

  @override
  Future<void> loadConversations() async {}

  @override
  Future<void> loadModels() async {}

  @override
  Future<void> openConversation(int id) async {}
}

Future<void> _pumpChat(
  WidgetTester tester,
  Brightness brightness,
  Size size, {
  List<Conversation> conversations = const [],
  List<ChatMessage> messages = const [],
  double bottomPadding = 0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  tester.view.viewPadding = FakeViewPadding(bottom: bottomPadding);
  tester.view.padding = FakeViewPadding(bottom: bottomPadding);
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        tokenStorageProvider.overrideWithValue(_FakeTokens()),
        chatProvider.overrideWith(
          (ref) => _TestChatNotifier(
            ref.watch(chatServiceProvider),
            conversations: conversations,
            messages: messages,
          ),
        ),
      ],
      child: MaterialApp(
        theme: buildTheme(brightness),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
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
      await _pumpChat(tester, brightness, size);

      final greeting = find.textContaining('Good ');
      final subtitle = find.text('What can I help with?');
      final composer = find.text('Ask anything');

      expect(greeting, findsOneWidget, reason: 'greeting must be in the tree');
      expect(subtitle, findsOneWidget);
      expect(composer, findsOneWidget);

      final greetingRect = tester.getRect(greeting);
      final composerRect = tester.getRect(composer);

      expect(greetingRect.top, greaterThanOrEqualTo(0));
      expect(greetingRect.top, lessThan(size.height * 0.45),
          reason: 'greeting too low/off-screen: $greetingRect');
      expect(greetingRect.bottom, lessThanOrEqualTo(size.height));

      expect(composerRect.top, greaterThan(greetingRect.bottom));
      expect(composerRect.bottom, lessThanOrEqualTo(size.height),
          reason: 'composer below viewport: $composerRect');
    });
  }

  testWidgets('drawer is opaque standard width and closes on selection', (tester) async {
    const size = Size(360, 640);
    await _pumpChat(
      tester,
      Brightness.dark,
      size,
      conversations: const [Conversation(id: 1, title: 'Existing chat')],
    );

    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();

    expect(find.byType(Drawer), findsOneWidget);
    final drawerRect = tester.getRect(find.byType(Drawer));
    expect(drawerRect.width, lessThan(size.width));
    expect(tester.getRect(find.text('Chats')).right, lessThanOrEqualTo(drawerRect.right));

    final materials = tester
        .widgetList<Material>(
          find.ancestor(of: find.text('Chats'), matching: find.byType(Material)),
        )
        .map((m) => m.color);
    expect(materials, contains(const Color(0xFF171717)));

    await tester.tap(find.text('Existing chat'));
    await tester.pumpAndSettle();
    expect(find.text('Chats'), findsNothing);
    expect(find.textContaining('Good '), findsOneWidget);

    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New chat'));
    await tester.pumpAndSettle();
    expect(find.text('Chats'), findsNothing);
  });

  testWidgets('disclaimer stays above the bottom navigation inset', (tester) async {
    const size = Size(360, 640);
    const bottomPadding = 48.0;
    await _pumpChat(
      tester,
      Brightness.dark,
      size,
      bottomPadding: bottomPadding,
      messages: [
        ChatMessage(
          localId: 'u1',
          role: 'user',
          content: 'hi',
          createdAt: DateTime(2026, 1, 1, 10, 0),
        ),
        ChatMessage(
          localId: 'a1',
          role: 'assistant',
          content: 'hello',
          createdAt: DateTime(2026, 1, 1, 10, 1),
        ),
      ],
    );

    final disclaimer = find.textContaining('AI Coding Agent can make mistakes');
    expect(disclaimer, findsOneWidget);
    final rect = tester.getRect(disclaimer);
    expect(rect.bottom, lessThanOrEqualTo(size.height - bottomPadding));
    expect(rect.bottom, greaterThan(size.height - bottomPadding - 64));
  });

  for (final brightness in Brightness.values) {
    testWidgets('assistant markdown text uses onSurface color ($brightness)', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final message = ChatMessage(
        localId: 'a1',
        role: 'assistant',
        content: 'Hello **visible** world',
        createdAt: DateTime(2026, 1, 1, 10, 0),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(brightness),
          darkTheme: buildTheme(Brightness.dark),
          themeMode: brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
          home: Scaffold(
            body: MessageBubble(
              message: message,
              onDownloadCode: (_, _, _) async {},
              onDownloadProject: (_) async {},
            ),
          ),
        ),
      );
      await tester.pump();

      final expected =
          brightness == Brightness.dark ? const Color(0xFFECECEC) : const Color(0xFF0D0D0D);
      final editable = tester.widget<EditableText>(find.byType(EditableText).first);
      expect(editable.style.color, expected);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('suggestion chip fills the composer', (tester) async {
    await _pumpChat(tester, Brightness.dark, const Size(360, 640));

    expect(find.text('Write code'), findsOneWidget);
    expect(find.text('Debug code'), findsOneWidget);

    await tester.tap(find.text('Write code'));
    await tester.pump();

    final field = tester.widget<TextField>(find.byType(TextField).first);
    expect(field.controller?.text, 'Write a Python function to ');
    expect(tester.takeException(), isNull);
  });
}
