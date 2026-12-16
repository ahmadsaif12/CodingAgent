import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

import '../../../core/utils/media_url.dart';
import '../../../models/chat_message.dart';
import 'code_block.dart';

String _formatTime(DateTime? dt) {
  if (dt == null) return '';
  final h = dt.hour.toString().padLeft(2, '0');
  final m = dt.minute.toString().padLeft(2, '0');
  return '$h:$m';
}

class MessageBubble extends StatelessWidget {
  final ChatMessage message;
  final bool isLastAssistant;
  final VoidCallback? onRegenerate;
  final VoidCallback? onEdit;
  final Future<void> Function(CodeSegment segment, int codeIndex, String fullContent) onDownloadCode;
  final Future<void> Function(String fullContent) onDownloadProject;

  const MessageBubble({
    super.key,
    required this.message,
    this.isLastAssistant = false,
    this.onRegenerate,
    this.onEdit,
    required this.onDownloadCode,
    required this.onDownloadProject,
  });

  MarkdownStyleSheet _markdownStyleSheet(ThemeData theme) {
    final scheme = theme.colorScheme;
    final body = theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurface);
    TextStyle? heading(TextStyle? style) => style?.copyWith(color: scheme.onSurface);
    return MarkdownStyleSheet(
      p: body,
      a: body?.copyWith(color: scheme.secondary),
      code: body?.copyWith(
        fontFamily: 'monospace',
        backgroundColor: scheme.surfaceContainerHighest,
      ),
      h1: heading(theme.textTheme.headlineSmall),
      h2: heading(theme.textTheme.titleLarge),
      h3: heading(theme.textTheme.titleMedium),
      h4: heading(theme.textTheme.bodyLarge),
      h5: heading(theme.textTheme.bodyLarge),
      h6: heading(theme.textTheme.bodyLarge),
      blockquote: body,
      listBullet: body,
      tableHead: heading(theme.textTheme.titleSmall),
      tableBody: body,
      blockquoteDecoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(3),
        border: Border(left: BorderSide(color: scheme.primary, width: 3)),
      ),
      codeblockDecoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(2),
      ),
      horizontalRuleDecoration: BoxDecoration(
        border: Border(top: BorderSide(color: scheme.outline)),
      ),
    );
  }

  List<Widget> _segmentWidgets(List<CodeSegment> segments, BuildContext context) {
    final styleSheet = _markdownStyleSheet(Theme.of(context));
    final widgets = <Widget>[];
    var codeIndex = 0;
    for (final seg in segments) {
      if (!seg.isCode) {
        if (seg.text.trim().isNotEmpty) {
          widgets.add(MarkdownBody(data: seg.text, selectable: true, styleSheet: styleSheet));
        }
      } else {
        final idx = codeIndex++;
        widgets.add(CodeBlockView(
          segment: seg,
          onDownload: (s) => onDownloadCode(s, idx, message.content),
        ));
      }
    }
    return widgets;
  }

  Widget _userImage() {
    if (message.imageBytes != null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Image.memory(message.imageBytes!, height: 210, width: 280, fit: BoxFit.cover),
        ),
      );
    }
    if (message.imageUrl != null && message.imageUrl!.isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Image.network(
            resolveMediaUrl(message.imageUrl),
            height: 210,
            width: 280,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined),
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    if (message.isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 10),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                _userImage(),
                if (message.content.trim().isNotEmpty)
                  SelectableText(message.content, style: theme.textTheme.bodyMedium),
                const SizedBox(height: 4),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_formatTime(message.createdAt),
                        style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
                    if (onEdit != null)
                      IconButton(
                        tooltip: 'Edit and resend',
                        iconSize: 16,
                        padding: const EdgeInsets.only(left: 8),
                        constraints: const BoxConstraints(),
                        color: scheme.onSurfaceVariant,
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: onEdit,
                      ),
                    IconButton(
                      tooltip: 'Copy',
                      iconSize: 16,
                      padding: const EdgeInsets.only(left: 8),
                      constraints: const BoxConstraints(),
                      color: scheme.onSurfaceVariant,
                      icon: const Icon(Icons.copy_outlined),
                      onPressed: () => Clipboard.setData(ClipboardData(text: message.content)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }

    final segments = parseSegments(message.content);
    final codeSegments = segments.where((s) => s.isCode).toList();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (message.content.isEmpty && message.isStreaming)
            const Text('Thinking…')
          else
            ..._segmentWidgets(segments, context),
          if (message.isStreaming)
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else if (message.content.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Copy response',
                    iconSize: 17,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                    color: scheme.onSurfaceVariant,
                    icon: const Icon(Icons.copy_outlined),
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: message.content));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context)
                            .showSnackBar(const SnackBar(content: Text('Response copied')));
                      }
                    },
                  ),
                  if (codeSegments.length >= 2)
                    IconButton(
                      tooltip: 'Download project (.zip)',
                      iconSize: 18,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                      color: scheme.onSurfaceVariant,
                      icon: const Icon(Icons.folder_zip_outlined),
                      onPressed: () => onDownloadProject(message.content),
                    ),
                  if (isLastAssistant && onRegenerate != null)
                    IconButton(
                      tooltip: 'Regenerate response',
                      iconSize: 18,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                      color: scheme.onSurfaceVariant,
                      icon: const Icon(Icons.refresh),
                      onPressed: onRegenerate,
                    ),
                  const SizedBox(width: 6),
                  Text(_formatTime(message.createdAt),
                      style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
                  if (message.model.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Text(message.model,
                          style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
