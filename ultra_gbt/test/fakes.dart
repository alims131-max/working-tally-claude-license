import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:ultra_gbt/ai/assistant.dart';
import 'package:ultra_gbt/ai/connection.dart';
import 'package:ultra_gbt/device/attachment_files.dart';
import 'package:ultra_gbt/device/picking.dart';
import 'package:ultra_gbt/device/storage.dart';
import 'package:ultra_gbt/device/voice.dart';
import 'package:ultra_gbt/models.dart';

const goodKey = 'good-key';

/// Stands in for the internet: Google's Gemini API at its real address, and an
/// UltraGBT backend at `https://backend.test`.
class FakeInternet {
  /// What Gemini streams back, chunk by chunk, as the API sends it.
  Stream<Map<String, Object?>> Function(Map<String, Object?> request) gemini = (
    _,
  ) => Stream.value(geminiSays('Hello!'));

  /// Gemini's error for every question, when set.
  ({int status, String body})? geminiError;

  /// The backend's answer to a path and a body.
  (int, Object?) Function(String path, Map<String, Object?> body) backend = (
    _,
    _,
  ) => (404, {'error': 'Not found'});

  bool offline = false;
  final requests = <http.BaseRequest>[];
  final questions = <Map<String, Object?>>[];

  http.Client client() => MockClient.streaming((request, bodyStream) async {
    final body = await bodyStream.bytesToString();
    requests.add(request);
    if (offline) throw http.ClientException('No route to host', request.url);
    if (request.url.host == 'backend.test') {
      final (status, answer) = backend(
        request.url.path,
        jsonDecode(body) as Map<String, Object?>,
      );
      return _response(status, answer is String ? answer : jsonEncode(answer));
    }
    if (request.headers['x-goog-api-key'] != goodKey) {
      return _response(400, badKeyBody);
    }
    if (request.method == 'GET') return _response(200, '{"models": []}');
    if (geminiError case (:final status, :final body)?) {
      return _response(status, body);
    }
    final question = jsonDecode(body) as Map<String, Object?>;
    questions.add(question);
    return http.StreamedResponse(
      gemini(question)
          .map((chunk) => utf8.encode('data: ${jsonEncode(chunk)}\r\n\r\n')),
      200,
      request: request,
    );
  });

  static http.StreamedResponse _response(int status, String body) =>
      http.StreamedResponse(Stream.value(utf8.encode(body)), status);
}

const badKeyBody =
    '{"error": {"code": 400, "message": "API key not valid.", '
    '"details": [{"reason": "API_KEY_INVALID"}]}}';

Map<String, Object?> geminiSays(String text, {String? finishReason}) => {
  'candidates': [
    {
      'content': {
        'parts': [
          {'text': text},
        ],
        'role': 'model',
      },
      'finishReason': ?finishReason,
      'index': 0,
    },
  ],
  'modelVersion': 'gemini-flash-latest',
};

class FakeVoice implements Voice {
  final said = <String>[];
  final _sentence = ValueNotifier<String?>(null);

  @override
  bool robotic = false;

  @override
  ValueListenable<String?> get sentence => _sentence;

  @override
  void say(String sentence) {
    said.add(sentence);
    _sentence.value = sentence;
  }

  void fallSilent() => _sentence.value = null;

  @override
  Future<void> stop() async => fallSilent();
}

class FakeEar implements Ear {
  FakeEar({this.works = true});

  bool works;
  int timesAsked = 0;
  ValueChanged<String>? _onWords;
  ValueChanged<String>? _onDone;

  @override
  final ValueNotifier<bool> listening = ValueNotifier(false);

  @override
  final ValueNotifier<double> level = ValueNotifier(0);

  @override
  Future<bool> listen({
    required ValueChanged<String> onWords,
    required ValueChanged<String> onDone,
  }) async {
    timesAsked++;
    if (!works) return false;
    _onWords = onWords;
    _onDone = onDone;
    listening.value = true;
    return true;
  }

  void hear(String words) => _onWords!(words);

  /// The person has stopped talking.
  void end(String words) {
    listening.value = false;
    _onDone!(words);
  }

  @override
  Future<void> finish() async => end('');

  @override
  Future<void> cancel() async => listening.value = false;
}

class FakePicking implements FilePicking {
  ChosenFile? nextPhoto;
  ChosenFile? nextPdf;
  FileRefused? refusal;

  @override
  bool get hasCamera => true;

  @override
  Future<ChosenFile?> photo({required bool fromCamera}) async =>
      refusal == null ? nextPhoto : throw refusal!;

  @override
  Future<ChosenFile?> pdf() async => refusal == null ? nextPdf : throw refusal!;
}

ChosenFile somePdf([String name = 'report.pdf']) =>
    checkPdf(name, utf8.encode('%PDF-1.7 not much of one'));

final somePhoto = checkPhoto('a.png', onePixel);

/// The smallest PNG there is.
final Uint8List onePixel = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9'
  'awAAAABJRU5ErkJggg==',
);

/// An assistant on a new phone, wired to [internet].
class TestPhone {
  TestPhone({FakeInternet? internet}) : internet = internet ?? FakeInternet() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  }

  final FakeInternet internet;
  final files = AttachmentsInMemory();
  var voice = FakeVoice();
  var ear = FakeEar();
  final picking = FakePicking();

  /// Starts the app, with what earlier starts on this phone have saved.
  Future<Assistant> start({Connection build = const Connection()}) async {
    voice = FakeVoice();
    ear = FakeEar(works: ear.works);
    final assistant = Assistant(
      storage: AppStorage(files: files),
      voice: voice,
      ear: ear,
      build: build,
      newClient: internet.client,
    );
    await assistant.load();
    return assistant;
  }

  /// Starts the app past the welcome screen, with a Gemini key.
  Future<Assistant> startConnected({
    Connection connection = const Connection(geminiKey: goodKey),
  }) async {
    final assistant = await start();
    await assistant.connect(connection);
    await assistant.finishWelcome();
    return assistant;
  }
}
