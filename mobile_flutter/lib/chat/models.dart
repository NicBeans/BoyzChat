import 'dart:convert';

class ChatMessage {
  const ChatMessage({
    required this.handle,
    required this.content,
    required this.isMine,
    required this.kind,
    this.id,
    this.createdAt,
    this.mediaUrl,
    this.mimeType,
  });

  final int? id;
  final String handle;
  final String content;
  final DateTime? createdAt;
  final bool isMine;
  final String kind;
  final String? mediaUrl;
  final String? mimeType;

  factory ChatMessage.fromJson(dynamic raw, {required String currentHandle}) {
    final map = raw is Map<String, dynamic>
        ? raw
        : raw is Map
        ? Map<String, dynamic>.from(raw)
        : <String, dynamic>{};
    final handle = (map['handle'] ?? 'unknown').toString();
    final createdAtText = map['created_at']?.toString();
    final rawContent = (map['content'] ?? '').toString();
    String kind = 'text';
    String content = rawContent;
    String? mediaUrl;
    String? mimeType;

    try {
      final decoded = jsonDecode(rawContent);
      if (decoded is Map) {
        final rich = Map<String, dynamic>.from(decoded);
        final decodedKind = rich['kind']?.toString();
        final decodedMediaUrl = rich['media_url']?.toString();
        if (decodedKind != null && decodedMediaUrl != null) {
          kind = decodedKind;
          mediaUrl = decodedMediaUrl;
          mimeType = rich['mime_type']?.toString();
          content = rich['caption']?.toString() ?? '';
        }
      }
    } catch (_) {
      // Plain text message.
    }

    return ChatMessage(
      id: map['id'] is int ? map['id'] as int : int.tryParse('${map['id']}'),
      handle: handle,
      content: content,
      kind: kind,
      mediaUrl: mediaUrl,
      mimeType: mimeType,
      createdAt: createdAtText == null
          ? null
          : DateTime.tryParse(createdAtText),
      isMine: handle == currentHandle,
    );
  }
}

class GifResult {
  const GifResult({
    required this.title,
    required this.mediaUrl,
    required this.previewUrl,
  });

  final String title;
  final String mediaUrl;
  final String previewUrl;

  factory GifResult.fromJson(Map<String, dynamic> json) {
    return GifResult(
      title: json['title']?.toString() ?? 'GIF',
      mediaUrl: json['media_url']?.toString() ?? '',
      previewUrl: json['preview_url']?.toString() ?? '',
    );
  }
}
