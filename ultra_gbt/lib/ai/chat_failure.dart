import 'dart:convert';

enum ChatProblem {
  badKey('The Gemini API key was not accepted.'),
  quota(
    'This API key has reached its limit for now. '
    'Wait a little and try again.',
  ),
  busy('Gemini is busy right now. Try again in a moment.'),
  offline('I can’t get online. Check your internet connection and try again.'),
  modelMissing('This Gemini model is not available any more.'),
  country('Gemini is not available in your country or region.'),
  blocked('I can’t answer that one. Try asking in a different way.'),
  cutShort('That answer reached its length limit. Ask me to continue.'),
  empty('No answer came back. Try again.'),
  rejected('That message could not be used.'),
  backend('Your UltraGBT backend could not answer.'),
  needsGemini(
    'Photos and PDFs need a Gemini API key. Add one to ask about them.',
  ),
  unknown('Something went wrong.');

  const ChatProblem(this.message);

  /// What to tell the person.
  final String message;

  /// Whether the service's own words help the person too.
  bool get showsDetail => switch (this) {
    rejected || backend || modelMissing || quota || unknown => true,
    _ => false,
  };
}

class ChatFailure implements Exception {
  const ChatFailure(this.problem, [this.detail]);

  /// Reads the error body the Gemini API sends with a non-200 status.
  factory ChatFailure.fromGemini(int status, String body) {
    String? message;
    String? reason;
    try {
      if (jsonDecode(body) case {'error': final Map<String, Object?> error}) {
        if (error['message'] case final String text) message = text;
        if (error['details'] case final List<Object?> details) {
          for (final detail in details) {
            if (detail case {'reason': final String text}) reason ??= text;
          }
        }
      }
    } on FormatException {
      // A proxy or gateway answered with something other than JSON.
    }
    final problem = switch (status) {
      _ when reason == 'API_KEY_INVALID' => ChatProblem.badKey,
      400 when message?.contains('location is not supported') ?? false =>
        ChatProblem.country,
      401 || 403 => ChatProblem.badKey,
      404 => ChatProblem.modelMissing,
      429 => ChatProblem.quota,
      >= 500 => ChatProblem.busy,
      _ => ChatProblem.rejected,
    };
    return ChatFailure(problem, message);
  }

  final ChatProblem problem;

  /// The service's own words, when it gave any.
  final String? detail;

  @override
  String toString() => 'ChatFailure(${problem.name}, $detail)';
}
