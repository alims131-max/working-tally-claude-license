import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ultra_gbt/ai/chat_failure.dart';
import 'package:ultra_gbt/ai/connection.dart';
import 'package:ultra_gbt/models.dart';

import 'fakes.dart';

void main() {
  late TestPhone phone;
  setUp(() => phone = TestPhone());

  group('a question', () {
    test('is answered, and both are kept for next time', () async {
      final assistant = await phone.startConnected();
      await assistant.send('  Hi robot  ');
      expect(assistant.busy, isTrue);
      expect(assistant.mood, RobotMood.thinking);
      await pumpEventQueue();
      expect(assistant.busy, isFalse);
      expect(assistant.mood, RobotMood.idle);

      final later = await phone.start();
      final chat = later.chats.single;
      expect(chat.title, 'Hi robot');
      expect(
        [for (final message in chat.messages) message.text],
        ['Hi robot', 'Hello!'],
      );
    });

    test('that is stopped keeps the words that had arrived', () async {
      final assistant = await phone.startConnected();
      final words = StreamController<Map<String, Object?>>();
      phone.internet.gemini = (_) => words.stream;
      await assistant.send('Tell me a story');
      await pumpEventQueue();
      words.add(geminiSays('Once upon'));
      await pumpEventQueue();
      expect(assistant.mood, RobotMood.talking);
      expect(assistant.partial, 'Once upon');
      await assistant.stop();
      words.add(geminiSays(' a time'));
      await pumpEventQueue();
      expect(assistant.busy, isFalse);
      expect(assistant.chat!.messages.last.text, 'Once upon');
    });

    test('that failed can be asked again', () async {
      final assistant = await phone.startConnected();
      phone.internet.geminiError = (status: 503, body: '');
      await assistant.send('Hi');
      await pumpEventQueue();
      expect(assistant.failure?.problem, ChatProblem.busy);
      expect(assistant.mood, RobotMood.sad);

      phone.internet.geminiError = null;
      await assistant.retry();
      await pumpEventQueue();
      expect(assistant.failure, isNull);
      expect(
        [for (final message in assistant.chat!.messages) message.text],
        ['Hi', 'Hello!'],
      );
    });

    test('goes to the chosen brain, and files always to Gemini', () async {
      final asked = <String>[];
      phone.internet.backend = (path, body) {
        asked.add('${body['provider']}');
        return (200, {'reply': 'From your backend'});
      };
      final assistant = await phone.startConnected(
        connection: const Connection(
          geminiKey: goodKey,
          backendAddress: 'https://backend.test',
        ),
      );
      await assistant.choose(Brain.openSource);
      await assistant.send('Hi');
      await pumpEventQueue(times: 60);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(asked, ['open_source']);
      expect(assistant.chat!.messages.last.text, 'From your backend');

      await assistant.send('And this?', file: somePdf());
      await pumpEventQueue();
      expect(asked, hasLength(1));
      expect(assistant.chat!.messages.last.text, 'Hello!');
    });

    test('about a file needs a Gemini key', () async {
      final assistant = await phone.startConnected(
        connection: const Connection(backendAddress: 'https://backend.test'),
      );
      await assistant.send('', file: somePdf());
      expect(assistant.failure?.problem, ChatProblem.needsGemini);
      expect(assistant.chat!.messages.single.text, 'Summarise this PDF.');
    });

    test('can be looked up on the web first', () async {
      phone.internet.backend = (path, body) => (
        200,
        {
          'results': [
            {
              'title': 'Robot news',
              'url': 'https://robots.test',
              'description': 'They dance now.',
            },
          ],
        },
      );
      final assistant = await phone.startConnected(
        connection: const Connection(
          geminiKey: goodKey,
          backendAddress: 'https://backend.test',
        ),
      );
      await assistant.send('What is new?', searchWeb: true);
      await pumpEventQueue();
      final [question, answer] = assistant.chat!.messages;
      expect(question.text, 'What is new?');
      expect(answer.sources.single.title, 'Robot news');
      expect('${phone.internet.questions.single}', contains('They dance now.'));
    });
  });

  group('the robot speaks', () {
    test('only when asked to', () async {
      final assistant = await phone.startConnected();
      await assistant.send('Hi');
      await pumpEventQueue();
      expect(phone.voice.said, isEmpty);

      await assistant.setReadAloud(true);
      phone.internet.gemini = (_) => Stream.fromIterable([
        geminiSays('I am a robot. I'),
        geminiSays(' like you.'),
      ]);
      await assistant.send('Who are you?');
      await pumpEventQueue();
      expect(phone.voice.said, ['I am a robot.', 'I like you.']);
      expect(assistant.mood, RobotMood.talking);
      phone.voice.fallSilent();
      expect(assistant.mood, RobotMood.idle);
    });

    test('one message on request', () async {
      final assistant = await phone.startConnected();
      await assistant.send('Hi');
      await pumpEventQueue();
      final answer = assistant.chat!.messages.last;
      await assistant.read(answer);
      expect(phone.voice.said, ['Hello!']);
      expect(assistant.isReading(answer), isTrue);
      await assistant.hush();
      expect(assistant.isReading(answer), isFalse);
    });
  });

  test('a deleted chat takes its files along', () async {
    final assistant = await phone.startConnected();
    await assistant.send('Read this', file: somePdf());
    await pumpEventQueue();
    final chat = assistant.chat!;
    final file = chat.attachments.single;
    expect(await phone.files.read(file.id), isNotNull);

    await assistant.delete(chat);
    expect(assistant.chat, isNull);
    expect(await phone.files.read(file.id), isNull);
    expect((await phone.start()).chats, isEmpty);
  });

  group('keys', () {
    test('typed into the app are there next time', () async {
      await phone.startConnected();
      final assistant = await phone.start();
      expect(assistant.connection.geminiKey, goodKey);
      expect(assistant.welcomed, isTrue);
    });

    test('given to flutter run win, and are not stored', () async {
      const build = Connection(geminiKey: 'from-the-build');
      final assistant = await phone.start(build: build);
      expect(assistant.connection.geminiKey, 'from-the-build');
      await assistant.finishWelcome();
      expect((await phone.start()).connection.hasGemini, isFalse);
    });
  });

  test('another brain steps in when the chosen one is disconnected', () async {
    final assistant = await phone.startConnected(
      connection: const Connection(
        geminiKey: goodKey,
        backendAddress: 'https://backend.test',
      ),
    );
    await assistant.choose(Brain.openAi);
    expect(assistant.brain, Brain.openAi);
    await assistant.connect(const Connection(geminiKey: goodKey));
    expect(assistant.brain, Brain.gemini);
  });
}
