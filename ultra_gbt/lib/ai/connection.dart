import 'package:flutter/foundation.dart';

import 'gemini.dart';

/// Which AI answers.
enum Brain {
  gemini('Gemini', 'Chat, photos and PDFs with your own key'),
  openAi('OpenAI', 'Text chat through your backend'),
  openSource('Open-source model', 'Text chat through your backend');

  const Brain(this.label, this.description);

  final String label;
  final String description;

  bool get needsBackend => this != gemini;
}

/// How the app reaches its AI services. Values given to `flutter run` with
/// `--dart-define` win over what was typed into the app.
@immutable
class Connection {
  const Connection({
    this.geminiKey = '',
    this.geminiModel = GeminiChat.defaultModel,
    this.backendAddress = '',
    this.backendToken = '',
  });

  static const fromBuild = Connection(
    geminiKey: String.fromEnvironment('GEMINI_API_KEY'),
    geminiModel: String.fromEnvironment(
      'GEMINI_MODEL',
      defaultValue: GeminiChat.defaultModel,
    ),
    backendAddress: String.fromEnvironment('ULTRAGBT_BACKEND'),
    backendToken: String.fromEnvironment('ULTRAGBT_BACKEND_TOKEN'),
  );

  final String geminiKey;
  final String geminiModel;
  final String backendAddress;
  final String backendToken;

  bool get hasGemini => geminiKey.isNotEmpty;
  bool get hasBackend => backendAddress.isNotEmpty;
  bool get isReady => hasGemini || hasBackend;

  bool allows(Brain brain) => brain.needsBackend ? hasBackend : hasGemini;

  /// What this connection holds beyond [build].
  Connection without(Connection build) => Connection(
    geminiKey: build.hasGemini ? '' : geminiKey,
    backendAddress: build.hasBackend ? '' : backendAddress,
    backendToken: build.hasBackend ? '' : backendToken,
  );

  /// This connection, with [typed] filling the gaps.
  Connection or(Connection typed) => Connection(
    geminiKey: hasGemini ? geminiKey : typed.geminiKey,
    geminiModel: geminiModel,
    backendAddress: hasBackend ? backendAddress : typed.backendAddress,
    backendToken: hasBackend ? backendToken : typed.backendToken,
  );
}
