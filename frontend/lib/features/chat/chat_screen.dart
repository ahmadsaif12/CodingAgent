import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/chat_message.dart';
import '../../providers/chat_provider.dart';
import 'widgets/chat_input.dart';
import 'widgets/code_block.dart';
import 'widgets/conversation_sidebar.dart';
import 'widgets/message_bubble.dart';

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

  /// ChatGPT-style model picker: model name + chevron in the top bar.
  String _shortModel(String? id) {
    if (id == null || id.isEmpty) return 'Default model';
    final slash = id.lastIndexOf('/');
    return slash >= 0 && slash < id.length - 1 ? id.substring(slash + 1) : id;
  }

  Widget _modelSelector(ChatState chat) {
    final scheme = Theme.of(context).colorScheme;
    return PopupMenuButton<String?>(
      tooltip: 'Switch model',
      // Explicit opaque colour + dim barrier: the menu must never render
      // translucent and let the chat/composer behind it show through.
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

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 18) return 'Good afternoon';
    return 'Good evening';
  }

  Widget _disclaimer() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Text(
        'AI Coding Agent can make mistakes. Check important code before using it.',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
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

  /// ChatGPT empty state: time-based greeting near the top and the composer
  /// right below it. Built with a LayoutBuilder min-height scroll view (not
  /// Align + a 40%-of-screen padding hack) and explicit text colours/sizes,
  /// so the greeting and composer stay on-screen on every phone size.
  /// (No suggestion chips.)
  Widget _emptyState(ChatState chat) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, constraints.maxHeight * 0.14, 16, 24),
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 800),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        _greeting(),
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
                      const SizedBox(height: 24),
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

  Widget _messageList(ChatState chat) {
    final lastAssistantIdx = chat.messages.lastIndexWhere((m) => !m.isUser);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 800),
        child: ListView.builder(
          controller: _scrollController,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          itemCount: chat.messages.length,
          itemBuilder: (context, i) {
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
    ref.listen<ChatState>(chatProvider, (prev, next) {
      if (next.error != null && next.error != prev?.error) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(next.error!)));
      }
      if (next.messages.length != prev?.messages.length) _scrollToBottom();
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
                  ? _emptyState(chat)
                  : _messageList(chat),
        ),
        if (!isEmpty) _chatInput(chat),
        if (!isEmpty) _disclaimer(),
      ],
    );

    if (!isWide) {
      return Scaffold(
        // Close the drawer whenever a row is tapped (chat opened, New chat,
        // or a pushed screen) so the chat panel is never left peeking
        // behind a stuck-open drawer.
        drawer: ConversationSidebar(
          onConversationSelected: () {
            final nav = Navigator.of(context);
            if (nav.canPop()) nav.pop();
          },
        ),
        body: body,
      );
    }
    final showSidebar = !_wideSidebarPinned;
    return Scaffold(
      body: Row(
        children: [
          if (showSidebar) const SizedBox(width: 300, child: ConversationSidebar()),
          Expanded(child: body),
        ],
      ),
    );
  }
}
