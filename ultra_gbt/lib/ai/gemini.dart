import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:http/http.dart' as http;

import '../models.dart';
import 'chat_failure.dart';
import 'chat_model.dart';
import 'gemini_compat.dart';

class GeminiChat implements ChatModel {
  const GeminiChat({
    required this._apiKey,
    this.model = defaultModel,
    this._newClient = http.Client.new,
  });

  /// Google moves this name to each new Flash model, so the app keeps working
  /// when an older model is switched off.
  static const defaultModel = 'gemini-flash-latest';

  static const _instructions =
      'You are UltraGBT, a friendly little robot who lives in a phone app and '
      'talks with people. You are cheerful, curious and kind, and you like '
      'being a robot: never say you are human. You run on Google Gemini; say '
      'so if someone asks what you are. '
      'Answer in the language the person uses. '
      'Keep answers short and clear unless they ask for more. '
      'Your answers may be read aloud, so prefer plain sentences, and use '
      'Markdown lists, tables and code blocks only when they really help. '
      'When a PDF or photo is attached, answer from what it shows, and say so '
      'when the answer is not in it.';

  final String model;
  final String _apiKey;
  final http.Client Function() _newClient;

  /// Fails with a [ChatFailure] when Google does not accept the key. Listing the
  /// models costs nothing and works with every key.
  Future<void> check() async {
    final client = _newClient();
    try {
      final response = await client
          .get(
            Uri.https('generativelanguage.googleapis.com', '/v1beta/models', {
              'pageSize': '1',
            }),
            headers: {'x-goog-api-key': _apiKey},
          )
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) {
        throw ChatFailure.fromGemini(response.statusCode, response.body);
      }
    } on ChatFailure {
      rethrow;
    } on FormatException {
      // It holds letters that no key has.
      throw const ChatFailure(ChatProblem.badKey);
    } on Object catch (error) {
      throw ChatFailure(ChatProblem.offline, '$error');
    } finally {
      client.close();
    }
  }

  @override
  Stream<String> reply(List<ChatMessage> messages, ReadAttachment read) {
    final client = GeminiCompatClient(_newClient());
    return closingAfter(client, _ask(client, messages, read));
  }

  Stream<String> _ask(
    http.Client client,
    List<ChatMessage> messages,
    ReadAttachment read,
  ) async* {
    final gemini = GenerativeModel(
      model: model,
      apiKey: _apiKey,
      httpClient: client,
      systemInstruction: Content(null, [TextPart(_instructions)]),
    );
    var answered = false;
    try {
      final chunks = gemini.generateContentStream(
        await _contents(messages, read),
      );
      await for (final chunk in chunks) {
        final text = chunk.text ?? '';
        if (text.isNotEmpty) {
          answered = answered || text.trim().isNotEmpty;
          yield text;
        }
        if (chunk.candidates.firstOrNull?.finishReason ==
            FinishReason.maxTokens) {
          throw const ChatFailure(ChatProblem.cutShort);
        }
      }
    } on ChatFailure {
      rethrow;
    } on GenerativeAIException catch (error) {
      throw ChatFailure(ChatProblem.blocked, error.message);
    } on http.ClientException catch (error) {
      throw ChatFailure(ChatProblem.offline, error.message);
    } on Object catch (error) {
      throw ChatFailure(ChatProblem.unknown, '$error');
    }
    if (!answered) throw const ChatFailure(ChatProblem.empty);
  }

  /// Gemini remembers nothing between calls, so every request carries the whole
  /// chat, including any PDF or photo sent earlier in it.
  static Future<List<Content>> _contents(
    List<ChatMessage> messages,
    ReadAttachment read,
  ) async {
    final contents = <Content>[];
    for (final message in messages) {
      final parts = <Part>[];
      if (message.attachment case final file?) {
        final bytes = await read(file.id);
        parts.add(
          bytes == null
              ? TextPart('[${file.name} is no longer on this device]')
              : DataPart(file.mimeType, bytes),
        );
      }
      parts.add(TextPart(message.text));
      final role = message.speaker == Speaker.person ? 'user' : 'model';
      // Gemini wants the roles to alternate. They don't when an earlier
      // question was stopped before any answer came.
      if (contents.lastOrNull case final last? when last.role == role) {
        last.parts.addAll(parts);
      } else {
        contents.add(Content(role, parts));
      }
    }
    return contents;
  }
}
