class Conversation {
  final int id;
  final String title;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final int messageCount;

  const Conversation({
    required this.id,
    required this.title,
    this.createdAt,
    this.updatedAt,
    this.messageCount = 0,
  });

  factory Conversation.fromJson(Map<String, dynamic> json) => Conversation(
        id: (json['id'] as num).toInt(),
        title: json['title']?.toString() ?? 'New Chat',
        createdAt: DateTime.tryParse(json['created_at']?.toString() ?? ''),
        updatedAt: DateTime.tryParse(json['updated_at']?.toString() ?? ''),
        messageCount: (json['message_count'] as num?)?.toInt() ?? 0,
      );

  Conversation copyWith({String? title}) => Conversation(
        id: id,
        title: title ?? this.title,
        createdAt: createdAt,
        updatedAt: updatedAt,
        messageCount: messageCount,
      );
}
