import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:speech_to_text/speech_to_text.dart';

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
  final _speech = SpeechToText();
  bool _hasText = false;
  bool _listening = false;
  bool _speechReady = false;
  String _baseText = '';

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onTextChanged);
  }

  void _onTextChanged() {
    final has = widget.controller.text.trim().isNotEmpty;
    if (has != _hasText) setState(() => _hasText = has);
  }

  Future<void> _handleSend() async {
    if (_listening) {
      await _speech.stop();
      if (mounted) setState(() => _listening = false);
    }
    widget.onSend();
  }

  Future<void> _toggleListening() async {
    if (widget.streaming) return;
    if (_listening) {
      await _speech.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    try {
      if (!_speechReady) {
        _speechReady = await _speech.initialize(
          onError: (_) {
            if (mounted) setState(() => _listening = false);
          },
          onStatus: (status) {
            if (mounted && (status == 'done' || status == 'notListening')) {
              setState(() => _listening = false);
            }
          },
        );
        if (!_speechReady) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Voice input is not available on this device.')),
            );
          }
          return;
        }
      }
      _baseText = widget.controller.text;
      final systemLocale = await _speech.systemLocale();
      await _speech.listen(
        listenOptions: SpeechListenOptions(
          localeId: systemLocale?.localeId,
          cancelOnError: true,
        ),
        onResult: (result) {
          final words = result.recognizedWords;
          final text = _baseText.isEmpty ? words : '$_baseText $words';
          widget.controller.value = TextEditingValue(
            text: text,
            selection: TextSelection.collapsed(offset: text.length),
          );
          if (result.finalResult && mounted) setState(() => _listening = false);
        },
      );
      if (mounted) setState(() => _listening = true);
    } on Exception {
      if (mounted) {
        setState(() => _listening = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Microphone permission is required for voice input.')),
        );
      }
    }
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
              title: const Text('Attach image'),
              subtitle: const Text('Upload a photo and ask about it'),
              onTap: () {
                Navigator.pop(ctx);
                _pickImage();
              },
            ),
            ListTile(
              leading: const Icon(Icons.attach_file),
              title: const Text('Attach file'),
              subtitle: const Text('Add a code or text file to your message'),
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
        _handleSend();
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTextChanged);
    _focus.dispose();
    if (_listening) _speech.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final canSend = (_hasText || widget.imagePreview != null) && !widget.streaming;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_listening)
              Padding(
                padding: const EdgeInsets.only(left: 8, bottom: 8),
                child: Row(
                  children: [
                    Icon(Icons.mic, size: 16, color: scheme.error),
                    const SizedBox(width: 8),
                    Text(
                      'Listening… tap mic to stop',
                      style: TextStyle(color: scheme.error, fontSize: 13, fontWeight: FontWeight.w500),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: _toggleListening,
                      child: const Text('Stop'),
                    ),
                  ],
                ),
              ),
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
                        decoration: InputDecoration(
                          hintText: _listening ? 'Listening… speak now' : 'Ask anything',
                          border: InputBorder.none,
                          filled: false,
                          contentPadding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                        onSubmitted: (_) => _handleSend(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  // Microphone icon - ChatGPT style
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4.0),
                    child: InkWell(
                      onTap: widget.streaming ? null : _toggleListening,
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: _listening ? scheme.error : (scheme.surfaceContainerHighest),
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Icon(
                          _listening ? Icons.mic_off_outlined : Icons.mic_outlined,
                          size: 22,
                          color: _listening ? scheme.onSurface : scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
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
                        onPressed: canSend ? _handleSend : null,
                      ),
                    ),
                  const SizedBox(width: 2),
                ],
              ),
            ),
          ],
        ),
    );
  }
}