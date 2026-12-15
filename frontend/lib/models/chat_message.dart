import 'dart:typed_data';

class ChatMessage {
  final String localId;
  final int? serverId;
  final String role; // user | assistant | system
  final String content;
  final String model;
  final DateTime? createdAt;
  final bool isStreaming;
  final String? imageUrl;
  final Uint8List? imageBytes; // local preview before upload completes

  const ChatMessage({
    required this.localId,
    this.serverId,
    required this.role,
    required this.content,
    this.model = '',
    this.createdAt,
    this.isStreaming = false,
    this.imageUrl,
    this.imageBytes,
  });

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
        localId: 'srv-${json['id']}',
        serverId: (json['id'] as num?)?.toInt(),
        role: json['role']?.toString() ?? 'user',
        content: json['content']?.toString() ?? '',
        model: json['model']?.toString() ?? '',
        createdAt: DateTime.tryParse(json['created_at']?.toString() ?? ''),
        imageUrl: json['image_url']?.toString(),
      );

  ChatMessage copyWith({
    String? content,
    bool? isStreaming,
    int? serverId,
    String? model,
    String? imageUrl,
    Uint8List? imageBytes,
  }) =>
      ChatMessage(
        localId: localId,
        serverId: serverId ?? this.serverId,
        role: role,
        content: content ?? this.content,
        model: model ?? this.model,
        createdAt: createdAt,
        isStreaming: isStreaming ?? this.isStreaming,
        imageUrl: imageUrl ?? this.imageUrl,
        imageBytes: imageBytes ?? this.imageBytes,
      );

  bool get isUser => role == 'user';
}
