import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/chat/chat_screen.dart';

void main() {
  test('greeting follows time of day and includes first name', () {
    expect(greetingText(DateTime(2026, 1, 1, 9), 'Saif Ahmad'), 'Good morning, Saif');
    expect(greetingText(DateTime(2026, 1, 1, 15), 'Saif Ahmad'), 'Good afternoon, Saif');
    expect(greetingText(DateTime(2026, 1, 1, 20), 'Saif Ahmad'), 'Good evening, Saif');
    expect(greetingText(DateTime(2026, 1, 1, 12), 'alice'), 'Good afternoon, alice');
    expect(greetingText(DateTime(2026, 1, 1, 18), 'alice'), 'Good evening, alice');
  });

  test('greeting without a name is just the salutation', () {
    expect(greetingText(DateTime(2026, 1, 1, 9), null), 'Good morning');
    expect(greetingText(DateTime(2026, 1, 1, 9), ''), 'Good morning');
    expect(greetingText(DateTime(2026, 1, 1, 9), '   '), 'Good morning');
  });
}
