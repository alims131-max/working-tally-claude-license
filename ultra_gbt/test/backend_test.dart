import 'package:flutter_test/flutter_test.dart';
import 'package:ultra_gbt/ai/backend.dart';
import 'package:ultra_gbt/ai/chat_failure.dart';
import 'package:ultra_gbt/models.dart';

import 'fakes.dart';

Matcher failsSaying(String words) => throwsA(
  isA<ChatFailure>().having((failure) => failure.detail, 'detail', words),
);

void main() {
  late FakeInternet internet;
  late Backend backend;
  setUp(() {
    internet = FakeInternet();
    backend = Backend(
      address: 'https://backend.test/',
      token: 'secret',
      newClient: internet.client,
    );
  });

  test('every request carries the token', () async {
    internet.backend = (path, body) => (200, {'results': <Object>[]});
    await backend.search('robots');
    expect('${internet.requests.single.url}', 'https://backend.test/search');
    expect(internet.requests.single.headers['Authorization'], 'Bearer secret');
  });

  group('checking the address', () {
    test('accepts a backend that wants a question', () async {
      internet.backend = (path, body) => (400, {'error': 'query required'});
      await backend.check();
    });

    test('passes on what the backend says', () {
      internet.backend = (path, body) => (401, {'error': 'Wrong app token'});
      expect(backend.check(), failsSaying('Wrong app token'));
    });

    test('knows a page that is no backend', () {
      internet.backend = (path, body) => (404, '<html>Not found</html>');
      expect(
        backend.check(),
        failsSaying('https://backend.test answered with status 404.'),
      );
    });
  });

  test('search results become plain text, and only web pages stay', () async {
    internet.backend = (path, body) => (
      200,
      {
        'results': [
          {
            'title': 'Robots &amp; <strong>you</strong>',
            'url': 'https://robots.test/',
            'description': 'It&#x27;s <b>fun</b>',
          },
          {'title': 'Trap', 'url': 'javascript:alert(1)'},
        ],
      },
    );
    final result = (await backend.search('robots')).single;
    expect(result.title, 'Robots & you');
    expect(result.description, "It's fun");
  });

  group('a chat', () {
    Future<String> ask(List<ChatMessage> messages) => BackendChat(
      backend,
      provider: 'openai',
    ).reply(messages, (_) async => null).join();

    test('sends who said what, and hands on every word', () async {
      late Map<String, Object?> sent;
      const reply = 'नमस्ते!\n\nI am  a robot.\n';
      internet.backend = (path, body) {
        sent = body;
        return (200, {'reply': reply});
      };
      expect(
        await ask(const [
          ChatMessage(speaker: Speaker.person, text: 'Hi'),
          ChatMessage(speaker: Speaker.robot, text: 'Hello'),
          ChatMessage(speaker: Speaker.person, text: 'Who are you?'),
        ]),
        reply,
      );
      expect(sent, {
        'provider': 'openai',
        'messages': [
          {'role': 'user', 'content': 'Hi'},
          {'role': 'assistant', 'content': 'Hello'},
          {'role': 'user', 'content': 'Who are you?'},
        ],
      });
    });

    test('that has grown long loses its start, not its end', () async {
      late List<Object?> sent;
      internet.backend = (path, body) {
        sent = body['messages']! as List<Object?>;
        return (200, {'reply': 'OK'});
      };
      await ask([
        for (var i = 0; i < 100; i++)
          ChatMessage(speaker: Speaker.person, text: '$i ${'x' * 10000}'),
      ]);
      expect(sent, hasLength(11));
      expect((sent.last! as Map)['content'], startsWith('99 '));
    });
  });
}
