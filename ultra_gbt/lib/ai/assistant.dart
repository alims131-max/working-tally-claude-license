import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../device/storage.dart';
import '../device/voice.dart';
import '../models.dart';
import 'backend.dart';
import 'chat_failure.dart';
import 'chat_model.dart';
import 'connection.dart';
import 'gemini.dart';

/// Everything UltraGBT knows and does, apart from drawing it.
class Assistant extends ChangeNotifier {
  Assistant({
    required this.storage,
    required this.voice,
    required this.ear,
    this.build = Connection.fromBuild,
    this._newClient = http.Client.new,
  }) : _connection = build {
    voice.sentence.addListener(notifyListeners);
    ear.listening.addListener(notifyListeners);
  }

  final AppStorage storage;
  final Voice voice;
  final Ear ear;

  /// What was set with `--dart-define`.
  final Connection build;
  final http.Client Function() _newClient;

  Connection _connection;
  Brain _brain = Brain.gemini;
  bool _readAloud = false;
  bool _robotVoice = true;
  bool _welcomed = false;
  final List<Chat> _chats = [];

  Chat? _chat;
  bool _busy = false;
  bool _searchWeb = false;
  String _partial = '';
  List<WebSource> _sources = const [];
  ChatFailure? _failure;
  StreamSubscription<String>? _reply;
  SpeechFeed? _speech;
  ChatMessage? _spoken;

  /// Goes up whenever an answer starts or is stopped, so that slow work begun
  /// for an earlier one knows to give up.
  int _turn = 0;

  /// True while the voice screen is open: every answer is spoken there.
  bool voiceChat = false;

  Connection get connection => _connection;
  Brain get brain => _brain;
  bool get readAloud => _readAloud;
  bool get robotVoice => _robotVoice;

  /// Whether the welcome screen has been passed.
  bool get welcomed => _welcomed;

  /// Newest first.
  List<Chat> get chats => List.unmodifiable(_chats);

  /// The chat on screen, or null before its first message.
  Chat? get chat => _chat;

  bool get busy => _busy;

  /// The part of the current answer that has arrived.
  String get partial => _partial;

  /// The web pages the current answer is built on.
  List<WebSource> get sources => _sources;

  bool get speaking => voice.sentence.value != null;

  /// Whether [message] is the one being read aloud.
  bool isReading(ChatMessage message) => speaking && message == _spoken;

  /// Why the last answer went wrong, until the next try.
  ChatFailure? get failure => _failure;

  RobotMood get mood {
    if (ear.listening.value) return RobotMood.listening;
    if (speaking || _partial.isNotEmpty) return RobotMood.talking;
    if (_busy) return RobotMood.thinking;
    return _failure == null ? RobotMood.idle : RobotMood.sad;
  }

  Future<void> load() async {
    try {
      final saved = await storage.readSettings();
      _connection = build.or(saved.connection);
      _readAloud = saved.readAloud;
      _robotVoice = saved.robotVoice;
      _welcomed = saved.welcomed;
      _brain = _usable(saved.brain);
      _chats
        ..addAll(await storage.readChats())
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    } on Object catch (error) {
      debugPrint('Could not read saved chats and settings: $error');
    }
    voice.robotic = _robotVoice;
    notifyListeners();
  }

  /// [brain], or the first one that is connected when [brain] is not.
  Brain _usable(Brain brain) => _connection.allows(brain)
      ? brain
      : Brain.values.firstWhere(_connection.allows, orElse: () => brain);

  /// Tries a Gemini key out. Fails with a [ChatFailure] when it is no good.
  Future<void> checkGemini(String key) =>
      GeminiChat(apiKey: key, newClient: _newClient).check();

  /// Tries a backend out. Fails with a [ChatFailure] when it is no good.
  Future<void> checkBackend(String address, String token) =>
      Backend(address: address, token: token, newClient: _newClient).check();

  Future<void> connect(Connection typed) {
    _connection = build.or(typed);
    _brain = _usable(_brain);
    _failure = null;
    return _saveSettings();
  }

  Future<void> finishWelcome() {
    _welcomed = true;
    return _saveSettings();
  }

  Future<void> choose(Brain brain) {
    _brain = _usable(brain);
    return _saveSettings();
  }

  Future<void> setReadAloud(bool value) {
    _readAloud = value;
    if (!value) unawaited(voice.stop());
    return _saveSettings();
  }

  Future<void> setRobotVoice(bool value) {
    voice.robotic = _robotVoice = value;
    return _saveSettings();
  }

  Future<void> _saveSettings() {
    notifyListeners();
    return storage.writeSettings((
      // What the app was built with stays out of the phone's storage.
      connection: _connection.without(build),
      brain: _brain,
      readAloud: _readAloud,
      robotVoice: _robotVoice,
      welcomed: _welcomed,
    ));
  }

  /// Puts a saved chat on screen, or a new one when [chat] is null.
  Future<void> open(Chat? chat) async {
    if (chat != null && chat == _chat) return;
    await stop();
    _chat = chat;
    _failure = null;
    _searchWeb = false;
    notifyListeners();
  }

  Future<void> delete(Chat chat) async {
    if (chat == _chat) await open(null);
    _chats.remove(chat);
    notifyListeners();
    await storage.deleteChat(chat);
  }

  Future<void> send(
    String text, {
    ChosenFile? file,
    bool searchWeb = false,
  }) async {
    final words = text.trim();
    if (_busy || (words.isEmpty && file == null)) return;
    final turn = _begin();
    final question = words.isEmpty ? file!.defaultQuestion : words;
    final chat = _chat ??= _startChat(question);
    Attachment? attachment;
    if (file != null) {
      attachment = Attachment(
        id: _newId(),
        name: file.name,
        mimeType: file.mimeType,
        size: file.bytes.length,
      );
      try {
        await storage.files.write(attachment.id, file.bytes);
      } on Object catch (error) {
        // Most likely a full phone. The question itself is still worth keeping.
        chat.messages.add(ChatMessage(speaker: Speaker.person, text: question));
        if (turn != _turn) return _save(chat);
        return _finish(ChatFailure(ChatProblem.unknown, '$error'));
      }
    }
    chat.messages.add(
      ChatMessage(
        speaker: Speaker.person,
        text: question,
        attachment: attachment,
      ),
    );
    _searchWeb = searchWeb;
    _save(chat);
    if (turn == _turn) await _answer(chat, turn);
  }

  /// Asks the last question again, after an answer that failed.
  Future<void> retry() async {
    final chat = _chat;
    if (_busy || chat == null || chat.messages.isEmpty) return;
    final turn = _begin();
    while (chat.messages.last.speaker == Speaker.robot) {
      chat.messages.removeLast();
    }
    await _answer(chat, turn);
  }

  int _begin() {
    unawaited(voice.stop());
    _busy = true;
    _failure = null;
    _partial = '';
    _sources = const [];
    _speech = _readAloud || voiceChat ? SpeechFeed() : null;
    notifyListeners();
    return ++_turn;
  }

  Future<void> _answer(Chat chat, int turn) async {
    final usesFiles = chat.attachments.isNotEmpty;
    if (usesFiles && !_connection.hasGemini) {
      return _finish(const ChatFailure(ChatProblem.needsGemini));
    }
    if (_searchWeb && _connection.hasBackend) {
      try {
        _sources = await _backend.search(chat.messages.last.text);
      } on ChatFailure catch (failure) {
        if (turn == _turn) _finish(failure);
        return;
      }
      if (turn != _turn) return;
    }
    final model = switch (usesFiles ? Brain.gemini : _brain) {
      Brain.gemini => GeminiChat(
        apiKey: _connection.geminiKey,
        model: _connection.geminiModel,
        newClient: _newClient,
      ),
      Brain.openAi => BackendChat(_backend, provider: 'openai'),
      Brain.openSource => BackendChat(_backend, provider: 'open_source'),
    };
    _reply = model
        .reply(withWebResults(chat.messages, _sources), storage.files.read)
        .listen(
          (text) {
            _partial += text;
            _speech?.take(_partial).forEach(voice.say);
            notifyListeners();
          },
          onError: (Object error) => _finish(
            error is ChatFailure
                ? error
                : ChatFailure(ChatProblem.unknown, '$error'),
          ),
          onDone: _finish,
          cancelOnError: true,
        );
  }

  Backend get _backend => Backend(
    address: _connection.backendAddress,
    token: _connection.backendToken,
    newClient: _newClient,
  );

  void _finish([ChatFailure? failure]) {
    final chat = _chat;
    final answer = _partial.trim();
    if (chat != null && answer.isNotEmpty) {
      _speech?.take(_partial, finished: true).forEach(voice.say);
      _spoken = ChatMessage(
        speaker: Speaker.robot,
        text: answer,
        sources: _sources,
      );
      chat.messages.add(_spoken!);
    }
    _reply = null;
    _speech = null;
    _partial = '';
    _busy = false;
    _failure = failure;
    if (chat != null) _save(chat);
    notifyListeners();
  }

  /// Stops talking and listening. An answer that is still coming in carries on
  /// in writing.
  Future<void> hush() {
    _speech = null;
    return Future.wait([voice.stop(), ear.cancel()]);
  }

  /// Stops everything, the answer too. What has arrived of it stays.
  Future<void> stop() {
    _speech = null;
    if (_busy) {
      _turn++;
      unawaited(_reply?.cancel());
      _finish();
    }
    return hush();
  }

  /// Reads one message aloud from the start.
  Future<void> read(ChatMessage message) async {
    await hush();
    _spoken = message;
    SpeechFeed().take(message.text, finished: true).forEach(voice.say);
  }

  Chat _startChat(String question) {
    final title = question.split('\n').first;
    final chat = Chat(
      id: _newId(),
      title: title.length > 80 ? '${title.substring(0, 80)}…' : title,
      updatedAt: DateTime.now(),
      messages: [],
    );
    _chats.insert(0, chat);
    return chat;
  }

  void _save(Chat chat) {
    chat.updatedAt = DateTime.now();
    _chats
      ..remove(chat)
      ..insert(0, chat);
    unawaited(
      storage.writeChat(chat).onError((error, _) {
        debugPrint('Could not save the chat: $error');
      }),
    );
  }

  static String _newId() =>
      DateTime.now().microsecondsSinceEpoch.toRadixString(36);

  @override
  void dispose() {
    voice.sentence.removeListener(notifyListeners);
    ear.listening.removeListener(notifyListeners);
    unawaited(stop());
    super.dispose();
  }
}
