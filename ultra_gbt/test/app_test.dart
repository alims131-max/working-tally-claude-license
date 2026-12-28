import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ultra_gbt/ai/assistant.dart';
import 'package:ultra_gbt/ai/connection.dart';
import 'package:ultra_gbt/device/picking.dart';
import 'package:ultra_gbt/look/robot.dart';
import 'package:ultra_gbt/main.dart';

import 'fakes.dart';

extension on WidgetTester {
  Future<void> open(TestPhone phone, Assistant assistant) async {
    if (view.physicalSize.width > 2000) {
      view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(390, 844);
      addTearDown(view.reset);
    }
    await pumpWidget(UltraGbtApp(assistant: assistant, picking: phone.picking));
    await wait();
  }

  /// Lets a second go by. The robot moves all the time, so `pumpAndSettle`
  /// would wait for ever.
  Future<void> wait() async {
    for (var i = 0; i < 20; i++) {
      await pump(const Duration(milliseconds: 50));
      expect(takeException(), isNull);
    }
  }

  Future<void> tapOn(Object what) async {
    await tap(switch (what) {
      final Finder finder => finder,
      _ => find.text('$what'),
    });
    await wait();
  }
}

Finder button(String label) => find.byWidgetPredicate(
  (widget) => widget is Tooltip && widget.message == label,
  description: 'button "$label"',
);

void main() {
  late TestPhone phone;
  setUp(() => phone = TestPhone());

  testWidgets('the first start leads from the welcome to a first answer', (
    tester,
  ) async {
    await tester.open(phone, await phone.start());
    await tester.tapOn('Get started');
    await tester.tapOn('Save');
    expect(find.text('Paste your key here first.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'wrong');
    await tester.tapOn('Save');
    expect(find.text('The Gemini API key was not accepted.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), ' $goodKey ');
    await tester.tapOn('Save');
    await tester.tapOn('Tell me an amazing robot fact');
    expect(find.text('Hello!'), findsOneWidget);

    await tester.tapOn(button('Back'));
    expect(find.text('Recent chats'), findsOneWidget);
    expect(find.text('Tell me an amazing robot fact'), findsOneWidget);
  });

  testWidgets('a typed question is answered, and Stop ends the answer', (
    tester,
  ) async {
    final words = StreamController<Map<String, Object?>>();
    phone.internet.gemini = (_) => words.stream;
    await tester.open(phone, await phone.startConnected());
    await tester.tapOn('Chat');
    await tester.enterText(find.byType(TextField), 'Tell me a story');
    await tester.pump();
    await tester.tapOn(button('Send'));
    expect(find.text('PROCESSING ...'), findsOneWidget);

    words.add(geminiSays('Once upon'));
    await tester.wait();
    expect(find.text('TALKING ...'), findsOneWidget);

    await tester.tapOn(button('Stop'));
    expect(find.text('Once upon'), findsOneWidget);
    expect(find.text('READY'), findsOneWidget);
  });

  testWidgets('a double tap on Back leaves only one screen', (tester) async {
    await tester.open(phone, await phone.startConnected());
    await tester.tapOn(button('Settings'));
    await tester.tapOn('Keys and backend');
    await tester.tap(button('Back'));
    await tester.tap(button('Back'), warnIfMissed: false);
    await tester.wait();
    expect(find.text('Who answers'), findsOneWidget);
  });

  group('a PDF', () {
    testWidgets('comes with things to ask about it', (tester) async {
      phone.picking.nextPdf = somePdf();
      await tester.open(phone, await phone.startConnected());
      await tester.tapOn('PDF');
      expect(find.text('report.pdf'), findsOneWidget);
      await tester.tapOn('Summarise this PDF');
      expect(find.text('Hello!'), findsOneWidget);
      expect('${phone.internet.questions.single}', contains('application/pdf'));
    });

    testWidgets('that is none is turned away', (tester) async {
      phone.picking.refusal = const FileRefused('That file is not a PDF.');
      await tester.open(phone, await phone.startConnected());
      await tester.tapOn('PDF');
      expect(find.text('That file is not a PDF.'), findsOneWidget);
      expect(find.text('Hi! How can I\nassist you?'), findsOneWidget);
    });
  });

  group('the voice chat', () {
    testWidgets('listens, answers aloud and listens again', (tester) async {
      await tester.open(phone, await phone.startConnected());
      await tester.tapOn(find.byType(RobotFace));
      expect(find.text('LISTENING ...'), findsOneWidget);

      phone.ear.hear('Are you');
      await tester.pump();
      expect(find.text('Are you'), findsOneWidget);

      phone.ear.end('Are you a robot?');
      await tester.wait();
      expect(phone.voice.said, ['Hello!']);
      expect(find.text('TALKING ...'), findsOneWidget);
      expect(phone.ear.timesAsked, 1);

      phone.voice.fallSilent();
      await tester.wait();
      expect(phone.ear.timesAsked, 2);
      expect(find.text('LISTENING ...'), findsOneWidget);

      await tester.tapOn(button('Show the chat'));
      expect(find.text('Are you a robot?'), findsOneWidget);
      expect(phone.ear.listening.value, isFalse);
    });

    testWidgets('says so when it may not use the microphone', (tester) async {
      phone.ear.works = false;
      await tester.open(phone, await phone.startConnected());
      await tester.tapOn(find.byType(RobotFace));
      expect(find.textContaining('use the microphone'), findsOneWidget);
    });
  });

  group('everything fits', () {
    setUpAll(() async {
      for (final (family, files) in [
        ('Mulish', ['Mulish-Regular', 'Mulish-SemiBold', 'Mulish-Bold']),
        ('Noto Serif', ['NotoSerif-Medium']),
      ]) {
        final font = FontLoader(family);
        for (final file in files) {
          final bytes = File('assets/fonts/$file.ttf').readAsBytesSync();
          font.addFont(Future.value(ByteData.sublistView(bytes)));
        }
        await font.load();
      }
    });

    for (final (name, size) in const [
      ('a small phone', Size(320, 568)),
      ('a phone', Size(360, 740)),
      ('a big phone', Size(430, 932)),
      ('a phone on its side', Size(740, 360)),
      ('a tablet', Size(800, 1280)),
    ]) {
      for (final textSize in [1.0, 2.0]) {
        testWidgets('$name, text at $textSize', (tester) async {
          tester.view
            ..devicePixelRatio = 1
            ..physicalSize = size
            ..padding = const FakeViewPadding(top: 24, bottom: 24)
            ..viewPadding = const FakeViewPadding(top: 24, bottom: 24);
          tester.platformDispatcher.textScaleFactorTestValue = textSize;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearAllTestValues);

          Future<void> show(Finder finder) async {
            await tester.scrollUntilVisible(
              finder,
              120,
              scrollable: find.byType(Scrollable).first,
            );
            await tester.wait();
          }

          final assistant = await phone.start();
          await tester.open(phone, assistant);
          await show(find.text('Get started'));
          await tester.tapOn('Get started');
          await show(find.text('My own backend'));
          await tester.tapOn('My own backend');
          await assistant.connect(
            const Connection(
              geminiKey: goodKey,
              backendAddress: 'https://backend.test',
            ),
          );
          await tester.tapOn(button('Back'));
          expect(find.text('UltraGBT'), findsOneWidget);

          // Voice, with a long answer.
          phone.internet.gemini = (_) =>
              Stream.value(geminiSays('${'Robots are fun ' * 30}.'));
          await tester.tapOn(button('Talk with the robot'));
          phone.ear.end('Tell me everything about robots, please');
          await tester.wait();
          phone.ear.works = false;
          await tester.tapOn(button('Talk'));
          await tester.tapOn(button('End voice chat'));

          // A chat with a photo, a table, code and web pages.
          phone.internet
            ..gemini = ((_) => Stream.value(
              geminiSays(
                '| Robot | What it does all day long |\n|---|---|\n'
                '| Rover | Explores |\n\n```dart\nprint("${'long ' * 30}");\n```',
              ),
            ))
            ..backend = (_, _) => (
              200,
              {
                'results': [
                  {'title': 'Robots ' * 12, 'url': 'https://robots.test'},
                ],
              },
            );
          await assistant.open(null);
          phone.picking.nextPhoto = somePhoto;
          await show(find.text('Photo'));
          await tester.tapOn('Photo');
          await tester.tapOn('Choose a photo');
          await tester.tapOn(button('Search the web first'));
          // The keyboard comes up.
          tester.view.viewInsets = FakeViewPadding(bottom: size.height * 0.45);
          await tester.enterText(find.byType(TextField), 'What is this? ' * 12);
          await tester.wait();
          await tester.tapOn(button('Send'));
          tester.view.viewInsets = FakeViewPadding.zero;
          await tester.wait();
          phone.internet.geminiError = (status: 429, body: '');
          await assistant.send('And now?');
          await tester.wait();
          await tester.tapOn(button('Back'));

          // Four chats bring up "See all".
          phone.internet.geminiError = null;
          for (var i = 0; i < 3; i++) {
            await assistant.open(null);
            await assistant.send('A question with quite a few words in it $i');
            await tester.wait();
          }
          await show(find.text('See all'));
          await tester.tapOn('See all');
          await tester.tapOn(button('Delete chat').first);
          await tester.tapOn('Delete');
          await tester.tapOn(button('Back'));

          await tester.tapOn(button('Settings'));
          await show(find.text('Licences'));
          await tester.pumpWidget(const SizedBox());
        });
      }
    }
  });
}
