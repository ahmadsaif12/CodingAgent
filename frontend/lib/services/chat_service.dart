import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../models/ai_model.dart';
import '../models/chat_message.dart';
import '../models/conversation.dart';
import '../models/uploaded_image.dart';
import 'api_client.dart';

class ImageChatResult {
  final UploadedImage image;
  final int? conversationId;
  final ChatMessage userMessage;
  final ChatMessage assistantMessage;
  const ImageChatResult({
    required this.image,
    required this.conversationId,
    required this.userMessage,
    required this.assistantMessage,
  });

  factory ImageChatResult.fromJson(Map<String, dynamic> json) => ImageChatResult(
        image: UploadedImage.fromJson(json['image'] as Map<String, dynamic>),
        conversationId: ((json['conversation'] as Map?)?['id'] as num?)?.toInt(),
        userMessage: ChatMessage.fromJson(json['user_message'] as Map<String, dynamic>),
        assistantMessage: ChatMessage.fromJson(json['assistant_message'] as Map<String, dynamic>),
      );
}

class StreamResult {
  final int? conversationId;
  final int? assistantMessageId;
  const StreamResult(this.conversationId, this.assistantMessageId);
}

class PaginatedMessages {
  final List<ChatMessage> messages;
  final bool hasMore;
  final int page;
  const PaginatedMessages({required this.messages, required this.hasMore, required this.page});
}

class ChatService {
  final ApiClient api;
  ChatService(this.api);

  Dio get _dio => api.dio;

  Future<({List<Conversation> items, bool hasMore})> fetchConversations({int page = 1}) async {
    final resp = await _dio.get<Map<String, dynamic>>(
      '/api/conversations/',
      queryParameters: {'page': page},
    );
    final data = resp.data ?? const {};
    final results = (data['results'] as List?) ?? [];
    final items = results
        .whereType<Map<String, dynamic>>()
        .map(Conversation.fromJson)
        .toList();
    return (items: items, hasMore: data['next'] != null);
  }

  Future<Conversation> createConversation(String title) async {
    final resp = await _dio.post<Map<String, dynamic>>('/api/conversations/', data: {'title': title});
    return Conversation.fromJson(resp.data!);
  }

  Future<PaginatedMessages> fetchMessages(int conversationId, {int page = 1, int pageSize = 30}) async {
    final resp = await _dio.get<Map<String, dynamic>>(
      '/api/conversations/$conversationId/messages/',
      queryParameters: {'page': page, 'page_size': pageSize, 'order': 'desc'},
    );
    final data = resp.data ?? const {};
    final results = (data['results'] as List?) ?? [];
    final messages = results
        .whereType<Map<String, dynamic>>()
        .map(ChatMessage.fromJson)
        .where((m) => m.role != 'system')
        .toList();
    final next = data['next'];
    return PaginatedMessages(messages: messages, hasMore: next != null, page: page);
  }

  Future<void> renameConversation(int id, String title) async {
    await _dio.patch('/api/conversations/$id/', data: {'title': title});
  }

  Future<void> deleteConversation(int id) async {
    await _dio.delete('/api/conversations/$id/');
  }

  Future<List<AiModelOption>> fetchModels() async {
    final resp = await _dio.get('/api/ai/models/');
    return parseModelOptions(resp.data);
  }

  /// Downloads generated code. [index] null => project ZIP from the backend.
  Future<Uint8List> downloadCode(String content, int? index) async {
    final body = <String, dynamic>{'content': content};
    if (index != null) body['index'] = index;
    final resp = await _dio.post<List<int>>(
      '/api/code/download/',
      data: body,
      options: Options(responseType: ResponseType.bytes),
    );
    return Uint8List.fromList(resp.data ?? const []);
  }

  // --- Image RAG ---

  Future<ImageChatResult> uploadImage({
    required Uint8List bytes,
    required String filename,
    String? question,
    int? conversationId,
  }) async {
    final form = FormData.fromMap({
      'file': MultipartFile.fromBytes(bytes, filename: filename),
      if (question != null && question.isNotEmpty) 'question': question,
      if (conversationId != null) 'conversation_id': conversationId.toString(),
    });
    final resp = await _dio.post<Map<String, dynamic>>(
      '/api/images/',
      data: form,
      options: Options(contentType: 'multipart/form-data', sendTimeout: const Duration(minutes: 3)),
    );
    return ImageChatResult.fromJson(resp.data!);
  }

  Future<ImageChatResult> askImage(int imageId, String question, {int? conversationId}) async {
    final resp = await _dio.post<Map<String, dynamic>>(
      '/api/images/$imageId/ask/',
      data: {
        'question': question,
        'conversation_id': ?conversationId,
      },
    );
    return ImageChatResult.fromJson(resp.data!);
  }

  Future<List<UploadedImage>> fetchImages() async {
    final resp = await _dio.get<Map<String, dynamic>>('/api/images/');
    final results = (resp.data?['results'] as List?) ?? [];
    return results.whereType<Map<String, dynamic>>().map(UploadedImage.fromJson).toList();
  }

  Future<void> deleteImage(int imageId) async {
    await _dio.delete('/api/images/$imageId/');
  }

  /// SSE streaming chat. Events: meta (ids) -> delta(text)* -> done | error.
  Future<StreamResult> streamChat({
    int? conversationId,
    String? message,
    String? model,
    bool regenerate = false,
    int? editFromMessageId,
    List<int>? imageIds,
    required CancelToken cancelToken,
    required void Function(String delta) onDelta,
    void Function(int? conversationId)? onMeta,
  }) async {
    final body = <String, dynamic>{
      'conversation_id': ?conversationId,
      if (message != null && message.isNotEmpty) 'message': message,
      if (model != null && model.isNotEmpty) 'model': model,
      if (regenerate) 'regenerate': true,
      'edit_from_message_id': ?editFromMessageId,
      if (imageIds != null && imageIds.isNotEmpty) 'image_ids': imageIds,
    };
    final response = await _dio.post<ResponseBody>(
      '/api/ai/chat/stream/',
      data: body,
      cancelToken: cancelToken,
      options: Options(responseType: ResponseType.stream),
    );
    int? convId;
    int? assistantId;
    final stream = response.data!.stream
        .cast<List<int>>()
        .transform(utf8.decoder)
        .transform(const LineSplitter());
    await for (final line in stream) {
      if (!line.startsWith('data:')) continue;
      final payload = line.substring(5).trim();
      if (payload.isEmpty) continue;
      Map<String, dynamic> decoded;
      try {
        decoded = jsonDecode(payload) as Map<String, dynamic>;
      } on FormatException {
        continue;
      }
      final eventLine = line; // data only; event type encoded in payload handling below
      if (payload.contains('"detail"') && !payload.contains('"text"')) {
        throw Exception(decoded['detail']?.toString() ?? 'AI provider error.');
      }
      if (decoded.containsKey('conversation_id')) {
        convId = (decoded['conversation_id'] as num?)?.toInt() ?? convId;
        onMeta?.call(convId);
      }
      if (decoded['assistant_message_id'] != null) {
        assistantId = (decoded['assistant_message_id'] as num).toInt();
      }
      final text = decoded['text'];
      if (text is String && text.isNotEmpty && !decoded.containsKey('assistant_message_id')) {
        onDelta(text);
      }
      if (eventLine.isEmpty) break;
    }
    return StreamResult(convId ?? conversationId, assistantId);
  }
}
