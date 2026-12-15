import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/chat/widgets/code_block.dart';
import 'package:frontend/models/chat_message.dart';

void main() {
  test('parseSegments splits text and code blocks with file names', () {
    const content = 'Here:\n\n```python\n# file: calc.py\nx = 1\n```\n\nDone.';
    final segments = parseSegments(content);
    expect(segments.length, 3);
    expect(segments[1].isCode, isTrue);
    expect(segments[1].language, 'python');
    expect(segments[1].filename, 'calc.py');
  });

  test('ChatMessage parses image_url from API', () {
    final msg = ChatMessage.fromJson({
      'id': 7,
      'role': 'user',
      'content': 'What is in this picture?',
      'image_url': '/media/images/calc.png',
    });
    expect(msg.serverId, 7);
    expect(msg.imageUrl, '/media/images/calc.png');
  });

  test('parseSegments handles JS file comment', () {
    const content = '```javascript\n// file: app.js\nconst a = 1;\n```';
    final segments = parseSegments(content);
    expect(segments.single.filename, 'app.js');
    expect(highlightLanguage('c++'), 'cpp');
  });
}
