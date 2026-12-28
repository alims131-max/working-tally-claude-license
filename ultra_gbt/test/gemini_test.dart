import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ultra_gbt/ai/chat_failure.dart';
import 'package:ultra_gbt/ai/gemini.dart';
import 'package:ultra_gbt/ai/gemini_compat.dart';
import 'package:ultra_gbt/models.dart';

import 'fakes.dart';

const hello = ChatMessage(speaker: Speaker.person, text: 'Hello');

Future<Uint8List?> noFiles(String id) async => null;

Matcher failsWith(ChatProblem problem) => throwsA(
  isA<ChatFailure>().having((failure) => failure.problem, 'problem', problem),
);

void main() {
  late FakeInternet internet;
  setUp(() => internet = FakeInternet());

  GeminiChat gemini([String key = goodKey]) =>
      GeminiChat(apiKey: key, newClient: internet.client);

  Future<String> answer([List<ChatMessage> messages = const [hello]]) =>
      gemini().reply(messages, noFiles).join();

  group('an answer', () {
    test('arrives piece by piece', () async {
      internet.gemini = (_) => Stream.fromIterable([
        geminiSays('Beep '),
        geminiSays('boop. नमस्ते', finishReason: 'STOP'),
      ]);
      expect(await gemini().reply([hello], noFiles).toList(), [
        'Beep ',
        'boop. नमस्ते',
      ]);
    });

    test('survives what the package does not know', () async {
      internet.gemini = (_) => Stream.fromIterable([
        {
          'candidates': [
            {
              'content': {
                'parts': [
                  {'text': 'Let me think.', 'thought': true},
                  {'text': 'Hi!', 'thoughtSignature': 'abc'},
                ],
              },
              'safetyRatings': [
                {'category': 'HARM_CATEGORY_BRAND_NEW', 'probability': 'LOW'},
              ],
            },
          ],
          'usageMetadata': {'somethingNew': []},
        },
        // Newer models end with a chunk that holds no parts at all.
        {
          'candidates': [
            {
              'content': {'role': 'model'},
              'finishReason': 'STOP',
            },
          ],
        },
      ]);
      expect(await answer(), 'Hi!');
    });

    test('is asked for with the key in a header, not the address', () async {
      await answer();
      expect(internet.requests.single.headers['x-goog-api-key'], goodKey);
      expect('${internet.requests.single.url}', isNot(contains(goodKey)));
    });

    test('is based on the whole chat, files included', () async {
      final file = Attachment(
        id: '1',
        name: 'report.pdf',
        mimeType: 'application/pdf',
        size: 3,
      );
      await gemini().reply([
        ChatMessage(
          speaker: Speaker.person,
          text: 'Sum it up',
          attachment: file,
        ),
        const ChatMessage(speaker: Speaker.robot, text: 'It is short.'),
        const ChatMessage(speaker: Speaker.person, text: 'One'),
        const ChatMessage(speaker: Speaker.person, text: 'Two'),
      ], (id) async => Uint8List.fromList([1, 2, 3])).join();
      expect(internet.questions.single['contents'], [
        {
          'role': 'user',
          'parts': [
            {
              'inlineData': {
                'data': base64Encode([1, 2, 3]),
                'mimeType': 'application/pdf',
              },
            },
            {'text': 'Sum it up'},
          ],
        },
        {
          'role': 'model',
          'parts': [
            {'text': 'It is short.'},
          ],
        },
        // A question that was stopped, and the one after it.
        {
          'role': 'user',
          'parts': [
            {'text': 'One'},
            {'text': 'Two'},
          ],
        },
      ]);
    });
  });

  group('a failure says what went wrong:', () {
    test('wrong key', () {
      expect(
        gemini('bad').reply([hello], noFiles).join(),
        failsWith(ChatProblem.badKey),
      );
    });

    for (final (status, problem) in [
      (404, ChatProblem.modelMissing),
      (429, ChatProblem.quota),
      (503, ChatProblem.busy),
    ]) {
      test('status $status', () {
        internet.geminiError = (
          status: status,
          body: '{"error": {"message": "No."}}',
        );
        expect(answer(), failsWith(problem));
      });
    }

    test('an error in the middle of an answer', () {
      internet.gemini = (_) => Stream.fromIterable([
        geminiSays('Well'),
        {
          'error': {'code': 503, 'message': 'Overloaded'},
        },
      ]);
      expect(
        gemini().reply([hello], noFiles),
        emitsInOrder([
          'Well',
          emitsError(
            isA<ChatFailure>().having(
              (failure) => failure.problem,
              'problem',
              ChatProblem.busy,
            ),
          ),
        ]),
      );
    });

    test('no internet', () {
      internet.offline = true;
      expect(answer(), failsWith(ChatProblem.offline));
    });

    test('an answer that got too long', () {
      internet.gemini = (_) =>
          Stream.value(geminiSays('And so', finishReason: 'MAX_TOKENS'));
      expect(answer(), failsWith(ChatProblem.cutShort));
    });

    test('a question Gemini will not answer', () {
      internet.gemini = (_) => Stream.value({
        'promptFeedback': {'blockReason': 'PROHIBITED_CONTENT'},
      });
      expect(answer(), failsWith(ChatProblem.blocked));
    });

    test('no words at all', () {
      internet.gemini = (_) =>
          Stream.value(geminiSays('', finishReason: 'STOP'));
      expect(answer(), failsWith(ChatProblem.empty));
    });
  });

  group('checking a key', () {
    test('accepts a good one', () => gemini().check());

    test('refuses a wrong one', () {
      expect(gemini('bad').check(), failsWith(ChatProblem.badKey));
    });

    test('tells a wrong key from no internet', () {
      internet.offline = true;
      expect(gemini().check(), failsWith(ChatProblem.offline));
    });
  });

  test('a new reason to stop becomes one the package knows', () {
    final adapted = adaptChunk({
      'candidates': [
        {'finishReason': 'BRAND_NEW'},
      ],
    });
    expect(adapted, {
      'candidates': [
        {
          'content': {'role': 'model', 'parts': <Object>[]},
          'finishReason': 'OTHER',
        },
      ],
    });
  });
}
