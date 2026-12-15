class UploadedImage {
  final int id;
  final int? conversationId;
  final String imageUrl;
  final String originalName;
  final String description;
  final String ocrText;
  final DateTime? createdAt;

  const UploadedImage({
    required this.id,
    this.conversationId,
    required this.imageUrl,
    this.originalName = '',
    this.description = '',
    this.ocrText = '',
    this.createdAt,
  });

  factory UploadedImage.fromJson(Map<String, dynamic> json) => UploadedImage(
        id: (json['id'] as num?)?.toInt() ?? 0,
        conversationId: (json['conversation'] as num?)?.toInt(),
        imageUrl: json['image_url']?.toString() ?? '',
        originalName: json['original_name']?.toString() ?? '',
        description: json['description']?.toString() ?? '',
        ocrText: json['ocr_text']?.toString() ?? '',
        createdAt: DateTime.tryParse(json['created_at']?.toString() ?? ''),
      );
}
