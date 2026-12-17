import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../core/utils/download.dart' as dl;
import '../models/ai_model.dart';
import '../models/chat_message.dart';
import '../models/conversation.dart';
import '../models/uploaded_image.dart';
import '../services/api_client.dart';
import '../services/chat_service.dart';
import 'auth_provider.dart';

final chatServiceProvider = Provider<ChatService>((ref) => ChatService(ref.watch(apiClientProvider)));

class ChatState {
  final List<Conversation> conversations;
  final int? activeConversationId;
  final List<ChatMessage> messages;
  final bool loadingConversations;
  final bool loadingMoreConversations;
  final bool hasMoreConversations;
  final int conversationsPage;
  final bool loadingMessages;
  final bool loadingMoreMessages;
  final bool hasMoreMessages;
  final int messagesPage;
  final bool streaming;
  final String? selectedModel;
  final List<AiModelOption> models;
  final String? error;
  final String searchQuery;

  const ChatState({
    this.conversations = const [],
    this.activeConversationId,
    this.messages = const [],
    this.loadingConversations = false,
    this.loadingMoreConversations = false,
    this.hasMoreConversations = false,
    this.conversationsPage = 1,
    this.loadingMessages = false,
    this.loadingMoreMessages = false,
    this.hasMoreMessages = false,
    this.messagesPage = 1,
    this.streaming = false,
    this.selectedModel,
    this.models = const [],
    this.error,
    this.searchQuery = '',
  });

  List<Conversation> get filteredConversations {
    final q = searchQuery.trim().toLowerCase();
    if (q.isEmpty) return conversations;
    return conversations.where((c) => c.title.toLowerCase().contains(q)).toList();
  }

  ChatState copyWith({
    List<Conversation>? conversations,
    int? activeConversationId,
    bool clearActive = false,
    List<ChatMessage>? messages,
    bool? loadingConversations,
    bool? loadingMoreConversations,
    bool? hasMoreConversations,
    int? conversationsPage,
    bool? loadingMessages,
    bool? loadingMoreMessages,
    bool? hasMoreMessages,
    int? messagesPage,
    bool? streaming,
    String? selectedModel,
    bool clearModel = false,
    List<AiModelOption>? models,
    String? error,
    bool clearError = false,
    String? searchQuery,
  }) =>
      ChatState(
        conversations: conversations ?? this.conversations,
        activeConversationId: clearActive ? null : (activeConversationId ?? this.activeConversationId),
        messages: messages ?? this.messages,
        loadingConversations: loadingConversations ?? this.loadingConversations,
        loadingMoreConversations: loadingMoreConversations ?? this.loadingMoreConversations,
        hasMoreConversations: hasMoreConversations ?? this.hasMoreConversations,
        conversationsPage: conversationsPage ?? this.conversationsPage,
        loadingMessages: loadingMessages ?? this.loadingMessages,
        loadingMoreMessages: loadingMoreMessages ?? this.loadingMoreMessages,
        hasMoreMessages: hasMoreMessages ?? this.hasMoreMessages,
        messagesPage: messagesPage ?? this.messagesPage,
        streaming: streaming ?? this.streaming,
        selectedModel: clearModel ? null : (selectedModel ?? this.selectedModel),
        models: models ?? this.models,
        error: clearError ? null : (error ?? this.error),
        searchQuery: searchQuery ?? this.searchQuery,
      );
}

class ChatNotifier extends StateNotifier<ChatState> {
  final ChatService _chat;
  CancelToken? _cancelToken;
  int _localSeq = 0;
  final FlutterSecureStorage _modelStorage = const FlutterSecureStorage();

  ChatNotifier(this._chat) : super(const ChatState());

  String _localId() => 'local-${DateTime.now().microsecondsSinceEpoch}-${_localSeq++}';

  Future<void> loadConversations() async {
    state = state.copyWith(loadingConversations: true, clearError: true);
    try {
      final result = await _chat.fetchConversations(page: 1);
      state = state.copyWith(
        conversations: result.items,
        loadingConversations: false,
        hasMoreConversations: result.hasMore,
        conversationsPage: 1,
      );
    } catch (e) {
      state = state.copyWith(loadingConversations: false, error: extractErrorMessage(e));
    }
  }

  Future<void> loadMoreConversations() async {
    if (state.loadingConversations || state.loadingMoreConversations || !state.hasMoreConversations) return;
    final nextPage = state.conversationsPage + 1;
    state = state.copyWith(loadingMoreConversations: true, clearError: true);
    try {
      final result = await _chat.fetchConversations(page: nextPage);
      final existing = state.conversations.map((c) => c.id).toSet();
      final merged = [...state.conversations, ...result.items.where((c) => !existing.contains(c.id))];
      state = state.copyWith(
        conversations: merged,
        loadingMoreConversations: false,
        hasMoreConversations: result.hasMore,
        conversationsPage: nextPage,
      );
    } catch (e) {
      state = state.copyWith(loadingMoreConversations: false, error: extractErrorMessage(e));
    }
  }

  Future<void> loadModels() async {
    try {
      final models = await _chat.fetchModels();
      final stored = await _modelStorage.read(key: 'selected_model');
      final storedValid = stored != null && models.any((m) => m.modelId == stored);
      state = state.copyWith(
        models: models,
        selectedModel: storedValid
            ? stored
            : (state.selectedModel ?? (models.isNotEmpty ? models.first.modelId : null)),
      );
    } catch (_) {
      // Model list is optional; default backend model will be used.
    }
  }

  void setSearchQuery(String q) => state = state.copyWith(searchQuery: q);
  void setModel(String? model) {
    state = state.copyWith(selectedModel: model, clearModel: model == null);
    if (model == null) {
      _modelStorage.delete(key: 'selected_model');
    } else {
      _modelStorage.write(key: 'selected_model', value: model);
    }
  }
  void clearError() => state = state.copyWith(clearError: true);

  Future<void> newChat() async {
    stopStreaming();
    state = state.copyWith(
      clearActive: true,
      messages: const [],
      clearError: true,
      hasMoreMessages: false,
      messagesPage: 1,
      loadingMoreMessages: false,
    );
  }

  Future<void> openConversation(int id) async {
    stopStreaming();
    state = state.copyWith(
      activeConversationId: id,
      loadingMessages: true,
      messages: const [],
      clearError: true,
      hasMoreMessages: false,
      messagesPage: 1,
      loadingMoreMessages: false,
    );
    try {
      final result = await _chat.fetchMessages(id, page: 1);
      if (state.activeConversationId == id) {
        state = state.copyWith(
          messages: result.messages,
          loadingMessages: false,
          hasMoreMessages: result.hasMore,
          messagesPage: 1,
        );
      }
    } catch (e) {
      state = state.copyWith(loadingMessages: false, error: extractErrorMessage(e));
    }
  }

  Future<void> loadMoreMessages() async {
    final convId = state.activeConversationId;
    if (convId == null || state.loadingMessages || state.loadingMoreMessages || !state.hasMoreMessages || state.streaming) {
      return;
    }
    final nextPage = state.messagesPage + 1;
    state = state.copyWith(loadingMoreMessages: true, clearError: true);
    try {
      final result = await _chat.fetchMessages(convId, page: nextPage);
      if (state.activeConversationId != convId) return;
      // Prepend older messages, dedupe by serverId/localId.
      final existingIds = state.messages.map((m) => m.serverId ?? -m.localId.hashCode).toSet();
      final older = result.messages.where((m) => !existingIds.contains(m.serverId ?? -m.localId.hashCode)).toList();
      state = state.copyWith(
        messages: [...older, ...state.messages],
        loadingMoreMessages: false,
        hasMoreMessages: result.hasMore,
        messagesPage: nextPage,
      );
    } catch (e) {
      state = state.copyWith(loadingMoreMessages: false, error: extractErrorMessage(e));
    }
  }

  Future<void> renameConversation(int id, String title) async {
    try {
      await _chat.renameConversation(id, title);
      state = state.copyWith(
        conversations: state.conversations.map((c) => c.id == id ? c.copyWith(title: title) : c).toList(),
      );
    } catch (e) {
      state = state.copyWith(error: extractErrorMessage(e));
    }
  }

  Future<void> deleteConversation(int id) async {
    try {
      await _chat.deleteConversation(id);
      final wasActive = state.activeConversationId == id;
      state = state.copyWith(
        conversations: state.conversations.where((c) => c.id != id).toList(),
        clearActive: wasActive,
        messages: wasActive ? const [] : state.messages,
        hasMoreMessages: wasActive ? false : state.hasMoreMessages,
        messagesPage: wasActive ? 1 : state.messagesPage,
      );
    } catch (e) {
      state = state.copyWith(error: extractErrorMessage(e));
    }
  }

  void reset() {
    stopStreaming();
    state = const ChatState();
  }

  void stopStreaming() {
    _cancelToken?.cancel('User stopped generation');
    _cancelToken = null;
  }

  List<ChatMessage> _appendToLocal(String localId, String delta) =>
      state.messages.map((m) => m.localId == localId ? m.copyWith(content: m.content + delta) : m).toList();

  /// Sends [text]; if [editFrom] is given, history from that message onward is
  /// removed locally (backend truncates the same range via edit_from_message_id).
  Future<void> send(String text, {ChatMessage? editFrom}) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || state.streaming) return;

    final int? editServerId = editFrom?.serverId;
    var base = state.messages;
    if (editFrom != null) {
      final idx = base.indexWhere((m) => m.localId == editFrom.localId);
      base = idx >= 0 ? base.sublist(0, idx) : base;
    }
    final userMsg = ChatMessage(localId: _localId(), role: 'user', content: trimmed, createdAt: DateTime.now());
    final assistantMsg = ChatMessage(
      localId: _localId(), role: 'assistant', content: '', createdAt: DateTime.now(), isStreaming: true,
    );
    state = state.copyWith(messages: [...base, userMsg, assistantMsg], streaming: true, clearError: true);

    final token = CancelToken();
    _cancelToken = token;
    try {
      final result = await _chat.streamChat(
        conversationId: state.activeConversationId,
        message: trimmed,
        model: state.selectedModel,
        editFromMessageId: editServerId,
        cancelToken: token,
        onMeta: (convId) {
          if (convId != null && state.activeConversationId != convId) {
            state = state.copyWith(activeConversationId: convId);
            loadConversations();
          }
        },
        onDelta: (delta) {
          state = state.copyWith(messages: _appendToLocal(assistantMsg.localId, delta));
        },
      );
      state = state.copyWith(
        streaming: false,
        activeConversationId: result.conversationId ?? state.activeConversationId,
        messages: state.messages
            .map((m) => m.localId == assistantMsg.localId
                ? m.copyWith(isStreaming: false, serverId: result.assistantMessageId ?? m.serverId)
                : (m.localId == userMsg.localId ? m : m))
            .toList(),
      );
      loadConversations();
    } on DioException catch (e) {
      _finishWithError(assistantMsg.localId, e, token);
    } catch (e) {
      _finishWithError(assistantMsg.localId, e, token);
    } finally {
      if (identical(_cancelToken, token)) _cancelToken = null;
    }
  }

  void _finishWithError(String localId, Object e, CancelToken token) {
    final cancelled = token.isCancelled;
    state = state.copyWith(
      streaming: false,
      messages: state.messages.map((m) {
        if (m.localId != localId) return m;
        if (cancelled) {
          return m.copyWith(isStreaming: false, content: m.content.isEmpty ? '_(generation stopped)_' : '${m.content}\n\n_(generation stopped)_');
        }
        final msg = e.toString().startsWith('Exception: ') ? e.toString().substring(11) : extractErrorMessage(e);
        return m.copyWith(isStreaming: false, content: m.content.isEmpty ? '⚠️ $msg' : '${m.content}\n\n⚠️ $msg');
      }).toList(),
    );
  }

  Future<void> regenerate() async {
    if (state.streaming || state.activeConversationId == null) return;
    final lastUserIdx = state.messages.lastIndexWhere((m) => m.isUser);
    if (lastUserIdx < 0) return;
    final base = state.messages.sublist(0, lastUserIdx + 1);
    final assistantMsg = ChatMessage(
      localId: _localId(), role: 'assistant', content: '', createdAt: DateTime.now(), isStreaming: true,
    );
    state = state.copyWith(messages: [...base, assistantMsg], streaming: true, clearError: true);
    final token = CancelToken();
    _cancelToken = token;
    try {
      final result = await _chat.streamChat(
        conversationId: state.activeConversationId,
        regenerate: true,
        model: state.selectedModel,
        cancelToken: token,
        onDelta: (delta) => state = state.copyWith(messages: _appendToLocal(assistantMsg.localId, delta)),
      );
      state = state.copyWith(
        streaming: false,
        messages: state.messages
            .map((m) => m.localId == assistantMsg.localId
                ? m.copyWith(isStreaming: false, serverId: result.assistantMessageId ?? m.serverId)
                : m)
            .toList(),
      );
    } on DioException catch (e) {
      _finishWithError(assistantMsg.localId, e, token);
    } catch (e) {
      _finishWithError(assistantMsg.localId, e, token);
    } finally {
      if (identical(_cancelToken, token)) _cancelToken = null;
    }
  }

  /// Uploads an image (RAG): backend vision-describes + OCRs it, stores it as
  /// retrievable knowledge, and answers [question] grounded in it.
  Future<void> sendImage({
    required Uint8List bytes,
    required String filename,
    String question = '',
  }) async {
    if (state.streaming) return;
    final q = question.trim();
    final userMsg = ChatMessage(
      localId: _localId(), role: 'user',
      content: q.isEmpty ? 'Describe this image' : q,
      imageBytes: bytes, createdAt: DateTime.now(),
    );
    final assistantMsg = ChatMessage(
      localId: _localId(), role: 'assistant', content: '', createdAt: DateTime.now(), isStreaming: true,
    );
    state = state.copyWith(messages: [...state.messages, userMsg, assistantMsg], streaming: true, clearError: true);
    try {
      final result = await _chat.uploadImage(
        bytes: bytes, filename: filename,
        question: q.isEmpty ? null : q,
        conversationId: state.activeConversationId,
      );
      state = state.copyWith(
        streaming: false,
        activeConversationId: result.conversationId ?? state.activeConversationId,
        messages: state.messages.map((m) {
          if (m.localId == userMsg.localId) {
            return m.copyWith(
              serverId: result.userMessage.serverId,
              imageUrl: result.userMessage.imageUrl,
              content: result.userMessage.content,
            );
          }
          if (m.localId == assistantMsg.localId) {
            return m.copyWith(
              isStreaming: false, serverId: result.assistantMessage.serverId,
              content: result.assistantMessage.content, model: result.assistantMessage.model,
              imageUrl: result.assistantMessage.imageUrl,
            );
          }
          return m;
        }).toList(),
      );
      loadConversations();
    } catch (e) {
      _finishWithError(assistantMsg.localId, e, CancelToken());
    }
  }

  Future<List<UploadedImage>> fetchImages() => _chat.fetchImages();

  Future<void> deleteImage(int imageId) => _chat.deleteImage(imageId);

  Future<ImageChatResult> askAboutImage(int imageId, String question) =>
      _chat.askImage(imageId, question, conversationId: state.activeConversationId);

  Future<String> downloadCode(String content, int? index, String filename) async {
    final bytes = await _chat.downloadCode(content, index);
    return dl.saveBytes(bytes, filename);
  }
}

final chatProvider = StateNotifierProvider<ChatNotifier, ChatState>((ref) {
  return ChatNotifier(ref.watch(chatServiceProvider));
});
