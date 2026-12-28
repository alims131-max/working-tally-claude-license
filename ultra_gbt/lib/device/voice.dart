import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Speaks sentences aloud, one after another.
abstract interface class Voice {
  /// What is being said right now, or null in silence.
  ValueListenable<String?> get sentence;

  /// Whether to sound like a small robot instead of a person.
  set robotic(bool value);

  void say(String sentence);

  Future<void> stop();
}

class DeviceVoice implements Voice {
  DeviceVoice() {
    _tts
      ..setCompletionHandler(_sentenceEnded)
      ..setErrorHandler((_) => _sentenceEnded());
  }

  final _tts = FlutterTts();
  final _queue = Queue<String>();
  final _sentence = ValueNotifier<String?>(null);

  /// Moves on when the speech engine never reports back, which happens on
  /// phones that have none installed. Without it the robot would talk forever.
  Timer? _watchdog;

  /// Goes up on every [stop], so work begun before it knows to give up.
  int _run = 0;
  String? _language;
  double _pitch = 1;

  @override
  ValueListenable<String?> get sentence => _sentence;

  @override
  set robotic(bool value) => _pitch = value ? 1.35 : 1;

  @override
  void say(String sentence) {
    _queue.add(sentence);
    if (_sentence.value == null) unawaited(_next());
  }

  void _sentenceEnded() {
    if (_sentence.value != null) unawaited(_next());
  }

  Future<void> _next() async {
    _watchdog?.cancel();
    if (_queue.isEmpty) {
      _sentence.value = null;
      return;
    }
    final run = _run;
    final sentence = _sentence.value = _queue.removeFirst();
    _watchdog = Timer(Duration(seconds: 8 + sentence.length ~/ 5), _next);
    try {
      await _speakLanguageOf(sentence);
      await _tts.setPitch(_pitch);
      if (run != _run) return;
      await _tts.speak(sentence);
    } on Object catch (error) {
      debugPrint('Could not speak: $error');
      if (run == _run) await stop();
    }
  }

  Future<void> _speakLanguageOf(String sentence) async {
    final language =
        languageOf(sentence) ??
        PlatformDispatcher.instance.locale.toLanguageTag();
    if (language == _language) return;
    if (await _tts.isLanguageAvailable(language) == true) {
      await _tts.setLanguage(language);
    }
    _language = language;
  }

  @override
  Future<void> stop() async {
    _run++;
    _queue.clear();
    _watchdog?.cancel();
    if (_sentence.value == null) return;
    _sentence.value = null;
    try {
      await _tts.stop();
    } on Object catch (error) {
      debugPrint('Could not stop speaking: $error');
    }
    // A browser needs a moment before it takes the next sentence.
    if (kIsWeb) await Future<void>.delayed(const Duration(milliseconds: 150));
  }
}

/// The speech language for text in a script that belongs to one, or null for
/// scripts such as Latin that many languages share.
String? languageOf(String text) {
  for (final letter in text.runes) {
    switch (letter) {
      case >= 0x0900 && <= 0x097F:
        return 'hi-IN';
      case >= 0x0980 && <= 0x09FF:
        return 'bn-IN';
      case >= 0x0A00 && <= 0x0A7F:
        return 'pa-IN';
      case >= 0x0A80 && <= 0x0AFF:
        return 'gu-IN';
      case >= 0x0B80 && <= 0x0BFF:
        return 'ta-IN';
      case >= 0x0C00 && <= 0x0C7F:
        return 'te-IN';
      case >= 0x0C80 && <= 0x0CFF:
        return 'kn-IN';
      case >= 0x0D00 && <= 0x0D7F:
        return 'ml-IN';
    }
  }
  return null;
}

/// Turns an answer that is still arriving into sentences to read aloud.
class SpeechFeed {
  int _taken = 0;
  bool _inCode = false;

  static final _end = RegExp(r'[.!?।]["”’)]*\s+|[。！？]+[”’）]*|\n+');
  static final _listNumber = RegExp(r'^\s*\d+[.)]\s+$');
  static final _emoji = RegExp(
    r'[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{2B00}-\u{2BFF}\u{FE0F}]+',
    unicode: true,
  );

  /// The sentences completed since the last call. [answer] is everything that
  /// has arrived so far; pass [finished] once nothing more will come.
  List<String> take(String answer, {bool finished = false}) {
    final sentences = <String>[];
    void add(int end) {
      final piece = answer.substring(_taken, end);
      _taken = end;
      if (piece.trimLeft().startsWith('```')) {
        _inCode = !_inCode;
      } else if (!_inCode) {
        final words = _withoutMarkdown(piece);
        if (words.contains(RegExp(r'[\p{L}\p{N}]', unicode: true))) {
          sentences.add(words);
        }
      }
    }

    for (final match in _end.allMatches(answer, _taken)) {
      // The number of a list item goes with the words after it.
      final piece = answer.substring(_taken, match.end);
      if (!_listNumber.hasMatch(piece)) add(match.end);
    }
    if (finished && _taken < answer.length) add(answer.length);
    return sentences;
  }

  static String _withoutMarkdown(String text) => text
      .replaceAllMapped(RegExp(r'!?\[([^\]]*)\]\([^)]*\)'), (m) => m[1]!)
      // Of a web address, only the site is worth hearing.
      .replaceAllMapped(
        RegExp(r'https?://(?:www\.)?([^\s/>)]+)[^\s>)]*'),
        (m) => m[1]!,
      )
      .replaceAll(RegExp(r'^\s*(?:[-*+]|#{1,6}|>)\s+'), '')
      // Table cells.
      .replaceAll(RegExp(r'^\s*\||\|\s*$'), '')
      .replaceAll(RegExp(r'\s*\|\s*'), ', ')
      .replaceAll(RegExp(r'[*`~]+'), '')
      .replaceAll(_emoji, '')
      .replaceAll(RegExp(r'[\s_]+'), ' ')
      .trim();
}

/// Turns what the person says into text.
abstract interface class Ear {
  ValueListenable<bool> get listening;

  /// How loud the person is right now, from 0 to 1.
  ValueListenable<double> get level;

  /// Starts listening. [onWords] gets everything heard so far, again and again;
  /// [onDone] gets the final words once, empty when nothing was heard.
  ///
  /// Returns false when this device can't listen or the person said no to the
  /// microphone.
  Future<bool> listen({
    required ValueChanged<String> onWords,
    required ValueChanged<String> onDone,
  });

  /// Stops listening and hands over what was heard.
  Future<void> finish();

  /// Stops listening and forgets what was heard.
  Future<void> cancel();
}

class DeviceEar implements Ear {
  final _speech = SpeechToText();
  final _listening = ValueNotifier(false);
  final _level = ValueNotifier(0.0);
  ValueChanged<String>? _onDone;
  String _heard = '';
  double _quietest = 0;
  double _loudest = 1;

  @override
  ValueListenable<bool> get listening => _listening;

  @override
  ValueListenable<double> get level => _level;

  @override
  Future<bool> listen({
    required ValueChanged<String> onWords,
    required ValueChanged<String> onDone,
  }) async {
    try {
      final ready = await _speech.initialize(
        onError: (_) => _done(),
        onStatus: (status) {
          if (status == SpeechToText.doneStatus) _done();
        },
        options: [
          // Without this, Android asks to use Bluetooth as well.
          SpeechToText.androidNoBluetooth,
          // Chrome on Android would hear every word twice.
          if (defaultTargetPlatform == TargetPlatform.android)
            SpeechToText.webDoNotAggregate,
        ],
      );
      if (!ready) return false;
      _heard = '';
      _onDone = onDone;
      _listening.value = true;
      await _speech.listen(
        onResult: (result) {
          if (_onDone == null) return;
          _heard = result.recognizedWords;
          onWords(_heard);
          if (result.finalResult) _done();
        },
        onSoundLevelChange: _hearLevel,
        listenOptions: SpeechListenOptions(
          cancelOnError: true,
          listenMode: ListenMode.dictation,
          listenFor: const Duration(minutes: 1),
          pauseFor: const Duration(seconds: 3),
        ),
      );
      return true;
    } on Object catch (error) {
      debugPrint('Could not listen: $error');
      _reset();
      return false;
    }
  }

  /// Phones report loudness on different scales, so this measures it against
  /// the quietest and loudest moments heard so far.
  void _hearLevel(double loudness) {
    if (loudness < _quietest) _quietest = loudness;
    if (loudness > _loudest) _loudest = loudness;
    _level.value = (loudness - _quietest) / (_loudest - _quietest);
  }

  void _done() {
    final onDone = _onDone;
    _reset();
    onDone?.call(_heard.trim());
  }

  void _reset() {
    _onDone = null;
    _level.value = 0;
    _listening.value = false;
  }

  @override
  Future<void> finish() => _speech.stop();

  @override
  Future<void> cancel() async {
    if (!_listening.value) return;
    _reset();
    await _speech.cancel();
  }
}
