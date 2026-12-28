import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ultra_gbt/device/voice.dart';

void main() {
  group('reading aloud', () {
    List<String> spoken(String answer) =>
        SpeechFeed().take(answer, finished: true);

    test('goes sentence by sentence while the answer arrives', () {
      final feed = SpeechFeed();
      expect(feed.take('I am a ro'), isEmpty);
      expect(feed.take('I am a robot. Are y'), ['I am a robot.']);
      expect(feed.take('I am a robot. Are you? Ye'), ['Are you?']);
      expect(feed.take('I am a robot. Are you? Yes', finished: true), ['Yes']);
      expect(feed.take('I am a robot. Are you? Yes', finished: true), isEmpty);
    });

    test('leaves out signs that are only for the eye', () {
      expect(spoken('## **Robots** 🤖\n\n- They _never_ get `bored` 😀'), [
        'Robots',
        'They never get bored',
      ]);
      expect(
        spoken('See [NASA](https://nasa.gov/x) or https://www.esa.int/a?b.'),
        ['See NASA or esa.int'],
      );
      expect(spoken('C# costs 3.5 rupees.'), ['C# costs 3.5 rupees.']);
    });

    test('keeps the number of a list item with its words', () {
      final feed = SpeechFeed();
      expect(feed.take('Three:\n\n1. '), ['Three:']);
      expect(feed.take('Three:\n\n1. **They** explore.\n2. They '), [
        '1. They explore.',
      ]);
    });

    test('reads tables row by row', () {
      expect(spoken('| Robot | Job |\n|---|:-:|\n| Rover | Exploring |\n'), [
        'Robot, Job',
        'Rover, Exploring',
      ]);
    });

    test('skips code', () {
      expect(spoken('Try this:\n```python\nprint("x"). Go\n```\nDone.'), [
        'Try this:',
        'Done.',
      ]);
    });

    test('knows where Hindi sentences end', () {
      expect(spoken('मैं रोबोट हूँ। आप कैसे हैं?'), [
        'मैं रोबोट हूँ।',
        'आप कैसे हैं?',
      ]);
    });
  });

  test('picks the language by its script', () {
    expect(languageOf('मैं a robot'), 'hi-IN');
    expect(languageOf('வணக்கம்'), 'ta-IN');
    expect(languageOf('Hello'), isNull);
  });

  group('the phone’s voice', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('flutter_tts');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late List<String> spoken;
    late List<String> languages;
    late int stops;

    /// Tells the app something, as the phone's speech engine does.
    Future<void> phoneSays(String event) => messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(MethodCall(event)),
      (_) {},
    );

    setUp(() {
      spoken = [];
      languages = [];
      stops = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'speak':
            spoken.add(call.arguments as String);
          case 'setLanguage':
            languages.add(call.arguments as String);
          case 'stop':
            stops++;
        }
        return call.method == 'isLanguageAvailable' ? true : 1;
      });
    });
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    test('says one sentence after another, then falls silent', () async {
      final voice = DeviceVoice()
        ..say('One.')
        ..say('दो।');
      await pumpEventQueue();
      expect(spoken, ['One.']);
      expect(voice.sentence.value, 'One.');
      await phoneSays('speak.onComplete');
      await pumpEventQueue();
      expect(spoken, ['One.', 'दो।']);
      expect(languages.last, 'hi-IN');
      await phoneSays('speak.onComplete');
      expect(voice.sentence.value, isNull);
    });

    test('stops at once and forgets the rest', () async {
      final voice = DeviceVoice()
        ..say('One.')
        ..say('Two.');
      await pumpEventQueue();
      await voice.stop();
      expect(stops, 1);
      expect(voice.sentence.value, isNull);
      voice.say('Three.');
      await pumpEventQueue();
      expect(spoken, ['One.', 'Three.']);
      await voice.stop();
    });

    test('gives up quietly on a device that cannot speak', () async {
      messenger.setMockMethodCallHandler(channel, null);
      final voice = DeviceVoice()..say('One.');
      await pumpEventQueue();
      expect(voice.sentence.value, isNull);
    });
  });
}
