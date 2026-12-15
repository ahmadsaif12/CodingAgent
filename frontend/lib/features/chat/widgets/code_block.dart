import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_highlight/flutter_highlight.dart';
import 'package:flutter_highlight/themes/a11y-dark.dart';

class CodeSegment {
  final bool isCode;
  final String text;
  final String language;
  final String? filename;
  const CodeSegment({required this.isCode, required this.text, this.language = '', this.filename});
}

final _fenceRe = RegExp(r'```([^\n`]*)\n(.*?)```', dotAll: true);
final _fileRe = RegExp(r'''^\s*(?:#|//|--|/\*|<!--)\s*file:\s*([^\s*]+?)(?:\s*(?:-->|\*/))?\s*$''', multiLine: true);

/// Splits markdown into plain-text and fenced-code segments.
List<CodeSegment> parseSegments(String content) {
  final segments = <CodeSegment>[];
  var last = 0;
  for (final match in _fenceRe.allMatches(content)) {
    if (match.start > last) {
      segments.add(CodeSegment(isCode: false, text: content.substring(last, match.start)));
    }
    final info = (match.group(1) ?? '').trim();
    final language = info.isEmpty ? '' : info.split(RegExp(r'\s+')).first.toLowerCase();
    final code = match.group(2) ?? '';
    final fileMatch = _fileRe.firstMatch(code.split('\n').first);
    segments.add(CodeSegment(
      isCode: true,
      text: code,
      language: language,
      filename: fileMatch?.group(1),
    ));
    last = match.end;
  }
  if (last < content.length) {
    segments.add(CodeSegment(isCode: false, text: content.substring(last)));
  }
  return segments;
}

String highlightLanguage(String lang) => switch (lang) {
      'c++' => 'cpp',
      'c#' => 'csharp',
      'js' => 'javascript',
      'ts' => 'typescript',
      'py' => 'python',
      'sh' => 'bash',
      'yml' => 'yaml',
      '' => 'plaintext',
      _ => lang,
    };

class CodeBlockView extends StatelessWidget {
  final CodeSegment segment;
  final Future<void> Function(CodeSegment segment) onDownload;

  const CodeBlockView({super.key, required this.segment, required this.onDownload});

  @override
  Widget build(BuildContext context) {
    final label = (segment.filename != null && segment.filename!.isNotEmpty)
        ? segment.filename!
        : (segment.language.isEmpty ? 'code' : segment.language);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF0D1117),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF30363D)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: const BoxDecoration(
              color: Color(0xFF161B22),
              borderRadius: BorderRadius.only(topLeft: Radius.circular(12), topRight: Radius.circular(12)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Color(0xFFC9D1D9), fontSize: 12, fontFamily: 'monospace'),
                  ),
                ),
                IconButton(
                  tooltip: 'Copy code',
                  iconSize: 18,
                  color: const Color(0xFFC9D1D9),
                  icon: const Icon(Icons.copy),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: segment.text));
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Code copied')));
                    }
                  },
                ),
                IconButton(
                  tooltip: 'Download file',
                  iconSize: 18,
                  color: const Color(0xFFC9D1D9),
                  icon: const Icon(Icons.download),
                  onPressed: () => onDownload(segment),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: HighlightView(
              segment.text,
              language: highlightLanguage(segment.language),
              theme: a11yDarkTheme,
              padding: const EdgeInsets.all(12),
              textStyle: const TextStyle(fontFamily: 'monospace', fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
