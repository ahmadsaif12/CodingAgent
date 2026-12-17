import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/chat_message.dart';
import '../../providers/auth_provider.dart';
import '../../providers/chat_provider.dart';
import 'widgets/chat_input.dart';
import 'widgets/code_block.dart';
import 'widgets/conversation_sidebar.dart';
import 'widgets/message_bubble.dart';

String greetingText(DateTime now, String? displayName) {
  final salutation =
      now.hour < 12 ? 'Good morning' : now.hour < 18 ? 'Good afternoon' : 'Good evening';
  final parts = displayName?.trim().split(RegExp(r'\s+')) ?? const <String>[];
  final name = parts.isEmpty ? '' : parts.first;
  return name.isEmpty ? salutation : '$salutation, $name';
}

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  bool _wideSidebarPinned = false;
  Uint8List? _pendingImageBytes;
  String? _pendingImageName;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(chatProvider.notifier).loadConversations();
      ref.read(chatProvider.notifier).loadModels();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _send() {
    final text = _controller.text;
    if (_pendingImageBytes != null) {
      final bytes = _pendingImageBytes!;
      final name = _pendingImageName ?? 'image.png';
      setState(() {
        _pendingImageBytes = null;
        _pendingImageName = null;
      });
      _controller.clear();
      ref.read(chatProvider.notifier).sendImage(bytes: bytes, filename: name, question: text);
      _scrollToBottom();
      return;
    }
    if (text.trim().isEmpty) return;
    _controller.clear();
    ref.read(chatProvider.notifier).send(text);
    _scrollToBottom();
  }

  Future<void> _editDialog(ChatMessage message) async {
    final controller = TextEditingController(text: message.content);
    final edited = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit message'),
        content: TextField(controller: controller, maxLines: 6, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, controller.text), child: const Text('Resend')),
        ],
      ),
    );
    if (edited != null && edited.trim().isNotEmpty && mounted) {
      await ref.read(chatProvider.notifier).send(edited, editFrom: message);
      _scrollToBottom();
    }
  }

  Future<void> _downloadCode(CodeSegment segment, int index, String fullContent) async {
    final filename = segment.filename ?? 'snippet_${index + 1}.${segment.language.isEmpty ? 'txt' : segment.language}';
    final base = filename.split('/').last;
    try {
      final msg = await ref.read(chatProvider.notifier).downloadCode(fullContent, index, base);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Download failed: $e')));
    }
  }

  Future<void> _downloadProject(String fullContent) async {
    try {
      final msg = await ref.read(chatProvider.notifier).downloadCode(fullContent, null, 'ai_project.zip');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Download failed: $e')));
    }
  }

  String _shortModel(String? id) {
    if (id == null || id.isEmpty) return 'Default model';
    final slash = id.lastIndexOf('/');
    return slash >= 0 && slash < id.length - 1 ? id.substring(slash + 1) : id;
  }

  Widget _modelSelector(ChatState chat) {
    final scheme = Theme.of(context).colorScheme;
    return PopupMenuButton<String?>(
      tooltip: 'Switch model',
      color: scheme.surfaceContainerHighest,
      initialValue: chat.selectedModel,
      onSelected: (v) => ref.read(chatProvider.notifier).setModel(v),
      itemBuilder: (_) => [
        const PopupMenuItem<String?>(
          enabled: false,
          child: Text('Model', style: TextStyle(fontWeight: FontWeight.w600)),
        ),
        ...chat.models.map((m) => PopupMenuItem<String?>(
              value: m.modelId,
              child: Row(
                children: [
                  SizedBox(
                    width: 24,
                    child: chat.selectedModel == m.modelId
                        ? const Icon(Icons.check, size: 18)
                        : null,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(m.modelId, overflow: TextOverflow.ellipsis),
                        Text(m.provider,
                            style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant)),
                      ],
                    ),
                  ),
                ],
              ),
            )),
        if (chat.models.isEmpty)
          const PopupMenuItem<String?>(value: null, child: Text('Backend default model')),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                _shortModel(chat.selectedModel),
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(width: 2),
            Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }

  Widget _disclaimer() {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Text(
          'AI Coding Agent can make mistakes. Check important code before using it.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.labelSmall
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ),
    );
  }

  Widget _chatInput(ChatState chat) {
    return ChatInput(
      controller: _controller,
      streaming: chat.streaming,
      onSend: _send,
      onStop: () => ref.read(chatProvider.notifier).stopStreaming(),
      imagePreview: _pendingImageBytes,
      imageName: _pendingImageName,
      onImagePicked: (bytes, name) => setState(() {
        _pendingImageBytes = bytes;
        _pendingImageName = name;
      }),
      onRemoveImage: () => setState(() {
        _pendingImageBytes = null;
        _pendingImageName = null;
      }),
    );
  }

  Widget _suggestions() {
    final scheme = Theme.of(context).colorScheme;
    const suggestions = [
      (Icons.code_outlined, 'Write code', 'Write a Python function to '),
      (Icons.bug_report_outlined, 'Debug code', 'Help me debug this code:\n'),
      (Icons.school_outlined, 'Explain', 'Explain this in simple words: '),
      (Icons.swap_horiz_outlined, 'Convert code', 'Convert this code to JavaScript:\n'),
      (Icons.fact_check_outlined, 'Write tests', 'Write unit tests for this code:\n'),
      (Icons.apps_outlined, 'Build an app', 'Create a small app that '),
    ];
    return SizedBox(
      height: 40,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final (icon, label, prompt) in suggestions) ...[
              ActionChip(
                avatar: Icon(icon, size: 16, color: scheme.onSurfaceVariant),
                label: Text(label),
                labelStyle: Theme.of(context).textTheme.labelMedium,
                backgroundColor: scheme.surfaceContainerHighest,
                onPressed: () {
                  _controller.value = TextEditingValue(
                    text: prompt,
                    selection: TextSelection.collapsed(offset: prompt.length),
                  );
                },
              ),
              const SizedBox(width: 8),
            ],
          ],
        ),
      ),
    );
  }

  Widget _emptyState(ChatState chat, String? userName) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, constraints.maxHeight * 0.30, 16, 24),
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 800),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        greetingText(DateTime.now(), userName),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 28,
                          height: 1.15,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'What can I help with?',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 16, height: 1.2, color: scheme.onSurfaceVariant),
                      ),
                      const SizedBox(height: 20),
                      _suggestions(),
                      const SizedBox(height: 16),
                      _chatInput(chat),
                      _disclaimer(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _loadMoreMessages() async {
    final controller = _scrollController;
    double? oldPixels;
    double? oldMax;
    if (controller.hasClients) {
      oldPixels = controller.position.pixels;
      oldMax = controller.position.maxScrollExtent;
    }
    await ref.read(chatProvider.notifier).loadMoreMessages();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !controller.hasClients || oldPixels == null || oldMax == null) return;
      final newMax = controller.position.maxScrollExtent;
      final delta = newMax - oldMax;
      if (delta > 0) {
        controller.jumpTo((oldPixels + delta).clamp(0.0, controller.position.maxScrollExtent));
      }
    });
  }

  Widget _messageList(ChatState chat) {
    final lastAssistantIdx = chat.messages.lastIndexWhere((m) => !m.isUser);
    final hasMore = chat.hasMoreMessages;
    final showHeader = hasMore || chat.loadingMoreMessages || (chat.messages.isNotEmpty && !chat.hasMoreMessages && chat.messagesPage > 1);
    final extra = showHeader ? 1 : 0;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 800),
        child: ListView.builder(
          controller: _scrollController,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          itemCount: chat.messages.length + extra,
          itemBuilder: (context, index) {
            if (showHeader && index == 0) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Center(
                  child: chat.loadingMoreMessages
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : hasMore
                          ? OutlinedButton.icon(
                              onPressed: _loadMoreMessages,
                              icon: const Icon(Icons.expand_less),
                              label: const Text('Load older messages'),
                            )
                          : Text(
                              'No more messages',
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                                  ),
                            ),
                ),
              );
            }
            final i = index - extra;
            final msg = chat.messages[i];
            return MessageBubble(
              key: ValueKey(msg.localId),
              message: msg,
              isLastAssistant: i == lastAssistantIdx,
              onRegenerate: i == lastAssistantIdx
                  ? () => ref.read(chatProvider.notifier).regenerate()
                  : null,
              onEdit: msg.isUser && !chat.streaming ? () => _editDialog(msg) : null,
              onDownloadCode: _downloadCode,
              onDownloadProject: _downloadProject,
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final chat = ref.watch(chatProvider);
    final userName = ref.watch(authProvider.select((s) => s.user?.displayName));
    ref.listen<ChatState>(chatProvider, (prev, next) {
      if (next.error != null && next.error != prev?.error) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(next.error!)));
      }
      if (next.messages.length != prev?.messages.length) {
        final prevLast = prev?.messages.isNotEmpty == true ? prev!.messages.last.localId : null;
        final nextLast = next.messages.isNotEmpty ? next.messages.last.localId : null;
        final wasPrepend = prev != null &&
            prev.messages.isNotEmpty &&
            next.messages.length > prev.messages.length &&
            prevLast == nextLast;
        if (!wasPrepend) {
          _scrollToBottom();
        }
      }
    });

    final isWide = MediaQuery.of(context).size.width >= 900;
    final isEmpty = chat.messages.isEmpty && !chat.loadingMessages;
    final body = Column(
      children: [
        AppBar(
          automaticallyImplyLeading: !isWide,
          leading: isWide
              ? IconButton(
                  tooltip: 'Toggle sidebar',
                  icon: const Icon(Icons.view_sidebar),
                  onPressed: () => setState(() => _wideSidebarPinned = !_wideSidebarPinned),
                )
              : null,
          title: _modelSelector(chat),
          actions: [
            IconButton(
              tooltip: 'New chat',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => ref.read(chatProvider.notifier).newChat(),
            ),
          ],
        ),
        if (chat.streaming) const LinearProgressIndicator(),
        Expanded(
          child: chat.loadingMessages
              ? const Center(child: CircularProgressIndicator())
              : isEmpty
                  ? _emptyState(chat, userName)
                  : _messageList(chat),
        ),
        if (!isEmpty) ...[
          _chatInput(chat),
          _disclaimer(),
        ],
      ],
    );

    if (!isWide) {
      return Scaffold(
        drawer: const Drawer(child: ConversationSidebar()),
        body: body,
      );
    }
    final showSidebar = !_wideSidebarPinned;
    return Scaffold(
      body: Row(
        children: [
          if (showSidebar)
            SizedBox(
              width: 300,
              child: Material(
                color: Theme.of(context).colorScheme.surfaceContainer,
                child: const ConversationSidebar(),
              ),
            ),
          Expanded(child: body),
        ],
      ),
    );
  }
}
