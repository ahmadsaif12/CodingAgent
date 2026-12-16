import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/features/chat/widgets/chat_input.dart';

void main() {
  testWidgets('composer shows attach, mic and send controls', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: ChatInput(
            controller: controller,
            streaming: false,
            onSend: () {},
            onStop: () {},
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byIcon(Icons.add_circle_outline), findsOneWidget);
    expect(find.byIcon(Icons.mic_outlined), findsOneWidget);
    expect(find.text('Ask anything'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
