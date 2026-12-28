import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models.dart';
import 'chat_failure.dart';
import 'chat_model.dart';

/// The UltraGBT server in `backend/server.mjs`. It holds the OpenAI,
/// open-source and Brave Search keys, so they never reach the phone.
class Backend {
  Backend({
    required String address,
    this.token = '',
    this.newClient = http.Client.new,
  }) : address = address.replaceFirst(RegExp(r'/+$'), '');

  final String address;
  final String token;
  final http.Client Function() newClient;

  Future<Map<String, Object?>> post(
    http.Client client,
    String path,
    Map<String, Object?> body,
  ) async {
    final http.Response response;
    try {
      response = await client.post(
        Uri.parse('$address/$path'),
        headers: {
          'Content-Type': 'application/json',
          if (token.isNotEmpty) 'Authorization': 'Bearer $token',
        },
        body: jsonEncode(body),
      );
    } on http.ClientException catch (error) {
      throw ChatFailure(ChatProblem.offline, error.message);
    } on Object catch (error) {
      // A certificate this device does not trust, for one.
      throw ChatFailure(ChatProblem.backend, '$error');
    }
    Object? answer;
    try {
      answer = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      // Not our backend, or a gateway in front of it that is failing.
    }
    if (response.statusCode == 200 && answer is Map<String, Object?>) {
      return answer;
    }
    throw ChatFailure(ChatProblem.backend, switch (answer) {
      {'error': final String error} => error,
      _ => '$address answered with status ${response.statusCode}.',
    });
  }

  /// Fails with a [ChatFailure] when the address or the token is wrong.
  ///
  /// A search without a question costs nothing: a backend that lets this app in
  /// answers that the question is missing.
  Future<void> check() async {
    final client = newClient();
    try {
      // A free host that has gone to sleep can take most of a minute to wake.
      await post(client, 'search', const {}).timeout(
        const Duration(seconds: 75),
        onTimeout: () => throw const ChatFailure(ChatProblem.offline),
      );
    } on ChatFailure catch (failure) {
      if (failure.detail != 'query required') rethrow;
    } finally {
      client.close();
    }
  }

  Future<List<WebSource>> search(String question) async {
    final client = newClient();
    try {
      final answer = await post(client, 'search', {'query': question});
      return [
        for (final result in answer['results'] as List<Object?>? ?? const [])
          if (result case {'title': final String title, 'url': final String url}
              when url.startsWith(RegExp('https?://')))
            WebSource(
              title: _plainText(title),
              url: url,
              description: switch (result) {
                {'description': final String text} => _plainText(text),
                _ => '',
              },
            ),
      ];
    } finally {
      client.close();
    }
  }

  /// Brave marks the matching words with HTML.
  static String _plainText(String html) => html
      .replaceAll(RegExp('<[^>]*>'), '')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll(RegExp('&#(?:x27|39);'), "'")
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&');
}

class BackendChat implements ChatModel {
  const BackendChat(this.backend, {required this.provider});

  final Backend backend;

  /// The name the backend knows the provider by: `openai` or `open_source`.
  final String provider;

  @override
  Stream<String> reply(List<ChatMessage> messages, ReadAttachment read) {
    final client = backend.newClient();
    return closingAfter(client, _ask(client, messages));
  }

  Stream<String> _ask(http.Client client, List<ChatMessage> messages) async* {
    final answer = await backend.post(client, 'chat', {
      'provider': provider,
      'messages': [
        for (final message in _newest(messages))
          {
            'role': message.speaker == Speaker.person ? 'user' : 'assistant',
            'content': message.text,
          },
      ],
    });
    final reply = answer['reply'];
    if (reply is! String || reply.trim().isEmpty) {
      throw const ChatFailure(ChatProblem.empty);
    }
    // This backend sends its answer in one go. Handing it on a few words at a
    // time lets the robot talk it through; even a long one takes 6 seconds.
    final words = RegExp(r'\S*\s*')
        .allMatches(reply)
        .map((m) => m[0]!)
        .toList();
    final step = (words.length / 240).ceil();
    for (var i = 0; i < words.length; i += step) {
      yield words.skip(i).take(step).join();
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
  }

  /// As much of the end of the chat as the backend takes. It turns down requests
  /// over 200,000 letters, and quotes and line breaks each count twice there.
  static List<ChatMessage> _newest(List<ChatMessage> messages) {
    var letters = messages.last.text.length;
    var first = messages.length - 1;
    while (first > 0 && messages.length - first < 30) {
      letters += messages[first - 1].text.length;
      if (letters > 120000) break;
      first--;
    }
    return messages.sublist(first);
  }
}
