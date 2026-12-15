import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// ChatGPT-style composer: one big rounded pill, "+" attach on the left,
/// circular arrow send button on the right.
class ChatInput extends StatefulWidget {
  final bool streaming;
  final VoidCallback onSend;
  final VoidCallback onStop;
  final TextEditingController controller;
  final Uint8List? imagePreview;
  final String? imageName;
  final void Function(Uint8List bytes, String name)? onImagePicked;
  final VoidCallback? onRemoveImage;

  const ChatInput({
    super.key,
    required this.controller,
    required this.streaming,
    required this.onSend,
    required this.onStop,
    this.imagePreview,
    this.imageName,
    this.onImagePicked,
    this.onRemoveImage,
  });

  @override
  State<ChatInput> createState() => _ChatInputState();
}

class _ChatInputState extends State<ChatInput> {
  final _focus = FocusNode();
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onTextChanged);
  }

  void _onTextChanged() {
    final has = widget.controller.text.trim().isNotEmpty;
    if (has != _hasText) setState(() => _hasText = has);
  }

  Future<void> _pickImage() async {
    final files = await FilePicker.pickFiles(type: FileType.image);
    if (files.isEmpty) return;
    final file = files.first;
    if ((file.lengthSync() ?? 0) > 10 * 1024 * 1024) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Image too large (max 10 MB).')));
      }
      return;
    }
    final bytes = await file.readAsBytes();
    widget.onImagePicked?.call(bytes, file.name);
  }

  Future<void> _showAttachSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.image_outlined),
              title: const Text('Attach image…'),
              subtitle: const Text('Ask the AI about a picture (RAG)'),
              onTap: () {
                Navigator.pop(ctx);
                _pickImage();
              },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file),
              title: const Text('Attach source file…'),
              subtitle: const Text('Insert code/text into your message'),
              onTap: () {
                Navigator.pop(ctx);
                _attachSource();
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _attachSource() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['txt', 'md', 'py', 'js', 'ts', 'dart', 'java', 'c', 'cpp', 'cs', 'php', 'go', 'rs', 'rb', 'swift', 'kt', 'sql', 'html', 'css', 'json', 'yaml', 'yml', 'log'],
    );
    if (files.isEmpty) return;
    final file = files.first;
    if ((file.lengthSync() ?? 0) > 200 * 1024) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('File too large (max 200 KB).')));
      }
      return;
    }
    final bytes = await file.readAsBytes();
    final text = utf8.decode(bytes, allowMalformed: true);
    final ext = file.extension ?? 'txt';
    final snippet = '\n\n```$ext\n// file: ${file.name}\n$text\n```\n';
    widget.controller.text += snippet;
    widget.controller.selection = TextSelection.collapsed(offset: widget.controller.text.length);
    _focus.requestFocus();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.enter) {
      if (!HardwareKeyboard.instance.isShiftPressed) {
        widget.onSend();
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTextChanged);
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final canSend = (_hasText || widget.imagePreview != null) && !widget.streaming;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.imagePreview != null)
              Padding(
                padding: const EdgeInsets.only(left: 8, bottom: 8),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.memory(widget.imagePreview!, height: 52, width: 72, fit: BoxFit.cover),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Text(widget.imageName ?? 'image', overflow: TextOverflow.ellipsis)),
                    IconButton(
                      tooltip: 'Remove image',
                      icon: const Icon(Icons.close, size: 20),
                      onPressed: widget.streaming ? null : widget.onRemoveImage,
                    ),
                  ],
                ),
              ),
            Container(
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: scheme.outline.withValues(alpha: 0.6)),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  IconButton(
                    tooltip: 'Attach',
                    icon: const Icon(Icons.add_circle_outline, size: 26),
                    color: scheme.onSurfaceVariant,
                    onPressed: widget.streaming ? null : _showAttachSheet,
                  ),
                  Expanded(
                    child: Focus(
                      focusNode: _focus,
                      onKeyEvent: _onKey,
                      child: TextField(
                        controller: widget.controller,
                        minLines: 1,
                        maxLines: 6,
                        decoration: const InputDecoration(
                          hintText: 'Ask anything',
                          border: InputBorder.none,
                          filled: false,
                          contentPadding: EdgeInsets.symmetric(vertical: 10),
                        ),
                        onSubmitted: (_) => widget.onSend(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  if (widget.streaming)
                    Material(
                      shape: const CircleBorder(),
                      color: scheme.onSurface,
                      child: IconButton(
                        tooltip: 'Stop generating',
                        icon: Icon(Icons.stop_rounded, size: 20, color: scheme.surface),
                        onPressed: widget.onStop,
                      ),
                    )
                  else
                    Material(
                      shape: const CircleBorder(),
                      color: canSend ? scheme.onSurface : scheme.outline.withValues(alpha: 0.35),
                      child: IconButton(
                        tooltip: 'Send',
                        icon: Icon(Icons.arrow_upward_rounded, size: 20,
                            color: canSend ? scheme.surface : scheme.onSurfaceVariant.withValues(alpha: 0.6)),
                        onPressed: canSend ? widget.onSend : null,
                      ),
                    ),
                  const SizedBox(width: 2),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
