import 'dart:typed_data';

enum Speaker { person, robot }

/// What the robot is doing, which decides the look on its face.
enum RobotMood { idle, listening, thinking, talking, sad }

/// A photo or PDF that was sent with a message. Its bytes are kept apart from
/// the chat, in `AttachmentFiles`, under [id].
class Attachment {
  const Attachment({
    required this.id,
    required this.name,
    required this.mimeType,
    required this.size,
  });

  Attachment.fromJson(Map<String, Object?> json)
    : id = json['id']! as String,
      name = json['name']! as String,
      mimeType = json['mimeType']! as String,
      size = json['size']! as int;

  final String id;
  final String name;
  final String mimeType;
  final int size;

  bool get isPhoto => mimeType.startsWith('image/');

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'mimeType': mimeType,
    'size': size,
  };
}

/// A photo or PDF the person has chosen but not sent yet.
class ChosenFile {
  const ChosenFile({
    required this.name,
    required this.mimeType,
    required this.bytes,
  });

  final String name;
  final String mimeType;
  final Uint8List bytes;

  bool get isPhoto => mimeType.startsWith('image/');

  /// What to ask when the person sends the file without typing anything.
  String get defaultQuestion =>
      isPhoto ? 'What is in this photo?' : 'Summarise this PDF.';
}

/// A web page that was looked up to answer a question.
class WebSource {
  const WebSource({
    required this.title,
    required this.url,
    this.description = '',
  });

  WebSource.fromJson(Map<String, Object?> json)
    : title = json['title']! as String,
      url = json['url']! as String,
      description = '';

  final String title;
  final String url;

  /// Only needed while answering, so it is not saved with the chat.
  final String description;

  Map<String, Object?> toJson() => {'title': title, 'url': url};
}

class ChatMessage {
  const ChatMessage({
    required this.speaker,
    required this.text,
    this.attachment,
    this.sources = const [],
  });

  ChatMessage.fromJson(Map<String, Object?> json)
    : speaker = Speaker.values.byName(json['speaker']! as String),
      text = json['text']! as String,
      attachment = switch (json['attachment']) {
        final Map<String, Object?> file => Attachment.fromJson(file),
        _ => null,
      },
      sources = [
        for (final source in json['sources'] as List<Object?>? ?? const [])
          WebSource.fromJson(source! as Map<String, Object?>),
      ];

  final Speaker speaker;
  final String text;
  final Attachment? attachment;
  final List<WebSource> sources;

  Map<String, Object?> toJson() => {
    'speaker': speaker.name,
    'text': text,
    'attachment': ?attachment?.toJson(),
    if (sources.isNotEmpty)
      'sources': [for (final source in sources) source.toJson()],
  };
}

class Chat {
  Chat({
    required this.id,
    required this.title,
    required this.updatedAt,
    required this.messages,
  });

  Chat.fromJson(Map<String, Object?> json)
    : id = json['id']! as String,
      title = json['title']! as String,
      updatedAt = DateTime.parse(json['updatedAt']! as String),
      messages = [
        for (final message in json['messages']! as List<Object?>)
          ChatMessage.fromJson(message! as Map<String, Object?>),
      ];

  final String id;
  final String title;
  DateTime updatedAt;
  final List<ChatMessage> messages;

  Iterable<Attachment> get attachments =>
      messages.map((message) => message.attachment).nonNulls;

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'updatedAt': updatedAt.toIso8601String(),
    'messages': [for (final message in messages) message.toJson()],
  };
}

String readableSize(int bytes) => bytes < 1024 * 1024
    ? '${(bytes / 1024).ceil()} KB'
    : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
