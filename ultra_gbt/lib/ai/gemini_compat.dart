import 'dart:convert';

import 'package:http/http.dart' as http;

import 'chat_failure.dart';

/// Lets the `google_generative_ai` package read replies from current models.
///
/// Google stopped updating that package in April 2025. It throws, and loses the
/// whole answer, on anything added to the Gemini API since: a final chunk with
/// no `parts`, a new `finishReason` or `blockReason`, a new safety category.
/// This client sits between the package and the network and trims every chunk to
/// the text and the few reasons the package knows. It also turns HTTP errors
/// into a [ChatFailure], because the package drops the status code.
class GeminiCompatClient extends http.BaseClient {
  GeminiCompatClient(this._inner);

  final http.Client _inner;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final response = await _inner.send(request);
    if (response.statusCode != 200) {
      throw ChatFailure.fromGemini(
        response.statusCode,
        await response.stream.bytesToString(),
      );
    }
    final lines = response.stream
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .map((line) => utf8.encode('${_adaptLine(line)}\n'));
    return http.StreamedResponse(lines, 200, request: request);
  }

  @override
  void close() => _inner.close();

  static const _prefix = 'data: ';

  static String _adaptLine(String line) {
    if (!line.startsWith(_prefix)) return line;
    final chunk = jsonDecode(line.substring(_prefix.length));
    return '$_prefix${jsonEncode(adaptChunk(chunk as Map<String, Object?>))}';
  }
}

/// Reduces one streamed chunk to what `google_generative_ai` 0.4.7 can parse.
Map<String, Object?> adaptChunk(Map<String, Object?> chunk) {
  if (chunk case {'error': final Map<String, Object?> error}) {
    final code = error['code'];
    throw ChatFailure.fromGemini(code is int ? code : 500, jsonEncode(chunk));
  }
  return {
    if (chunk case {'candidates': [final Map<String, Object?> first, ...]})
      'candidates': [_adaptCandidate(first)],
    if (chunk case {'promptFeedback': {'blockReason': final String reason}})
      'promptFeedback': {
        'blockReason': reason == 'SAFETY' ? reason : 'OTHER',
        'safetyRatings': const <Object?>[],
      },
  };
}

Map<String, Object?> _adaptCandidate(Map<String, Object?> candidate) => {
  'content': {
    'role': 'model',
    'parts': [
      if (candidate case {'content': {'parts': final List<Object?> parts}})
        for (final part in parts)
          // Parts marked `thought` are the model's private notes.
          if (part case {'text': final String text}
              when (part as Map)['thought'] != true)
            {'text': text},
    ],
  },
  if (candidate case {'finishReason': final String reason})
    'finishReason': switch (reason) {
      'STOP' || 'MAX_TOKENS' || 'SAFETY' || 'RECITATION' => reason,
      'BLOCKLIST' || 'PROHIBITED_CONTENT' || 'SPII' => 'SAFETY',
      _ => 'OTHER',
    },
};
