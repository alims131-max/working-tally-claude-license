import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../ai/chat_failure.dart';
import '../look/answer_text.dart';
import '../look/chat_scroll.dart';
import '../look/mood_words.dart';
import '../look/neon.dart';
import '../look/robot.dart';
import '../look/waveform.dart';
import '../models.dart';
import 'choosing.dart';
import 'connect_page.dart';
import 'going.dart';
import 'home_page.dart';
import 'scope.dart';
import 'voice_page.dart';

class ChatPage extends StatefulWidget {
  const ChatPage({super.key, this.file, this.typing = false});

  /// A photo or PDF to ask about.
  final ChosenFile? file;

  /// Whether to bring the keyboard up straight away.
  final bool typing;

  /// Opens a saved [chat], or a new one. A new one can start by asking [ask].
  static Future<void> open(
    BuildContext context, {
    Chat? chat,
    String? ask,
    ChosenFile? file,
    bool typing = false,
  }) async {
    final assistant = context.assistant;
    await assistant.open(chat);
    if (!context.mounted) return;
    if (ask != null) unawaited(assistant.send(ask));
    await goTo(context, ChatPage(file: file, typing: typing));
  }

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final _words = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ChatScrollController();
  late ChosenFile? _file = widget.file;
  bool _searchWeb = false;
  bool _wasBusy = false;
  DateTime _idleSince = DateTime.fromMillisecondsSinceEpoch(0);

  /// Every question in a chat sends all its files again.
  static const _maxFilesInChat = 50 * 1024 * 1024;

  @override
  void dispose() {
    _words.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _send([String? words]) {
    final assistant = context.assistant;
    final question = words ?? _words.text;
    if (assistant.busy || (question.trim().isEmpty && _file == null)) return;
    unawaited(assistant.send(question, file: _file, searchWeb: _searchWeb));
    setState(() => _file = null);
    if (words == null) _words.clear();
    _scroll.showNewest();
  }

  Future<void> _attach() async {
    final file = await chooseFile(context);
    if (file == null || !mounted) return;
    final sent = context.assistant.chat?.attachments ?? const [];
    final total = sent.fold(file.bytes.length, (sum, sent) => sum + sent.size);
    if (total > _maxFilesInChat) {
      showNote(
        context,
        'This chat already holds a lot of files. Start a new one for this.',
      );
      return;
    }
    setState(() => _file = file);
    _focus.requestFocus();
  }

  /// The Stop button turns into this one the moment an answer ends, so a press
  /// that comes right after was meant for Stop.
  void _talk() {
    final idle = DateTime.now().difference(_idleSince);
    if (idle < const Duration(milliseconds: 700)) return;
    unawaited(VoicePage.open(context, sameChat: true));
  }

  Future<void> _startNewChat() async {
    await context.assistant.open(null);
    if (!mounted) return;
    setState(() => _file = null);
    _scroll.showNewest();
  }

  @override
  Widget build(BuildContext context) {
    final assistant = context.watchAssistant();
    final chat = assistant.chat;
    if (_wasBusy && !assistant.busy) _idleSince = DateTime.now();
    _wasBusy = assistant.busy;
    return NeonPage(
      child: LayoutBuilder(
        builder: (context, space) => Column(
          children: [
            _Header(
              // With the keyboard up, the words need the room.
              height: switch (space.maxHeight) {
                < 280 => 0,
                < 560 => 78,
                _ => 164,
              },
              onNewChat: chat == null ? null : _startNewChat,
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, space) => Column(
                  children: [
                    Expanded(
                      child: chat == null
                          ? _Ideas(file: _file, onAsk: _send)
                          : _Messages(
                              chat: chat,
                              scroll: _scroll,
                              onContinue: () => _send('Continue'),
                            ),
                    ),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: space.maxHeight),
                      child: SingleChildScrollView(
                        reverse: true,
                        child: _Composer(
                          words: _words,
                          focus: _focus,
                          autofocus: widget.typing,
                          file: _file,
                          searchWeb: _searchWeb,
                          onSend: _send,
                          onTalk: _talk,
                          onAttach: _attach,
                          onDropFile: () => setState(() => _file = null),
                          onSearchWeb: () =>
                              setState(() => _searchWeb = !_searchWeb),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The robot, face to face, with its voice running behind it.
class _Header extends StatelessWidget {
  const _Header({required this.height, required this.onNewChat});

  /// Tall enough for the robot and what it is doing, for the robot alone, or
  /// nothing.
  final double height;
  final VoidCallback? onNewChat;

  @override
  Widget build(BuildContext context) {
    if (height == 0) return const SizedBox.shrink();
    final assistant = context.watchAssistant();
    final mood = assistant.mood;
    final compact = height < 140;
    final robot = compact ? height : height - 26;
    return AnimatedSize(
      duration: const Duration(milliseconds: 180),
      alignment: Alignment.topCenter,
      child: SizedBox(
        width: double.infinity,
        height: height,
        child: Stack(
          alignment: Alignment.topCenter,
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: robot * 0.5 - 28,
              child: Waveform(mood: mood, loudness: assistant.ear.level),
            ),
            Hero(
              tag: 'robot',
              child: RobotFace(
                mood: mood,
                size: robot,
                loudness: assistant.ear.level,
              ),
            ),
            if (!compact) Positioned(bottom: 6, child: MoodWords(mood)),
            Positioned(
              left: 10,
              top: 6,
              child: RoundButton(
                icon: Icons.arrow_back_rounded,
                label: 'Back',
                onPressed: () => goBack(context),
              ),
            ),
            Positioned(
              right: 10,
              top: 6,
              child: Row(
                children: [
                  RoundButton(
                    icon: assistant.readAloud
                        ? Icons.volume_up_rounded
                        : Icons.volume_off_rounded,
                    label: assistant.readAloud
                        ? 'Stop reading answers aloud'
                        : 'Read answers aloud',
                    selected: assistant.readAloud,
                    onPressed: () =>
                        assistant.setReadAloud(!assistant.readAloud),
                  ),
                  RoundButton(
                    icon: Icons.add_comment_rounded,
                    label: 'New chat',
                    onPressed: onNewChat,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What an empty chat shows: things to ask.
class _Ideas extends StatelessWidget {
  const _Ideas({required this.file, required this.onAsk});

  final ChosenFile? file;
  final ValueChanged<String> onAsk;

  @override
  Widget build(BuildContext context) {
    final (heading, ideas) = switch (file) {
      null => (
        'What shall we\ntalk about?',
        const [
          'Write a birthday message for a friend',
          'Teach me a new word in Hindi',
          'Help me fix a bug in my code',
        ],
      ),
      ChosenFile(isPhoto: true) => (
        'What do you want to\nknow about it?',
        const [
          'What is in this photo?',
          'Read the text in this photo',
          'Write a caption for this photo',
        ],
      ),
      _ => (
        'What do you want to\nknow about it?',
        const [
          'Summarise this PDF',
          'List the key points of this PDF',
          'Explain this PDF in simple words',
        ],
      ),
    };
    return LayoutBuilder(
      builder: (context, space) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: space.maxHeight),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                heading,
                textAlign: TextAlign.center,
                style: Neon.heading.copyWith(fontSize: 24),
              ),
              const SizedBox(height: 24),
              for (final idea in ideas)
                PromptRow(
                  icon: Icons.auto_awesome_rounded,
                  words: idea,
                  onTap: () => onAsk(idea),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Messages extends StatelessWidget {
  const _Messages({
    required this.chat,
    required this.scroll,
    required this.onContinue,
  });

  final Chat chat;
  final ChatScrollController scroll;
  final VoidCallback onContinue;

  static const _olderKey = ValueKey('older');

  Widget _message(BuildContext context, ChatMessage message) =>
      message.speaker == Speaker.person
      ? _Question(message)
      : _Answer(text: message.text, message: message);

  @override
  Widget build(BuildContext context) {
    final assistant = context.watchAssistant();
    final messages = chat.messages;
    final question = messages.lastIndexWhere(
      (message) => message.speaker == Speaker.person,
    );
    final failure = assistant.failure;
    final waiting = messages.last.speaker == Speaker.person && !assistant.busy;
    return Stack(
      children: [
        FadedEdges(
          top: 24,
          bottom: 12,
          child: CustomScrollView(
            key: ValueKey(chat.id),
            controller: scroll,
            reverse: true,
            center: _olderKey,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final message in messages.skip(question))
                        _message(context, message),
                      if (assistant.partial.isNotEmpty)
                        _Answer(text: assistant.partial),
                      if (failure != null)
                        _Trouble(failure: failure, onContinue: onContinue)
                      else if (waiting)
                        const _Unanswered(),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                key: _olderKey,
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
                sliver: SliverList.builder(
                  itemCount: question,
                  itemBuilder: (context, index) =>
                      _message(context, messages[question - 1 - index]),
                ),
              ),
            ],
          ),
        ),
        Positioned(
          right: 14,
          bottom: 8,
          child: ListenableBuilder(
            listenable: scroll,
            builder: (context, _) => scroll.atNewest
                ? const SizedBox.shrink()
                : RoundButton(
                    icon: Icons.arrow_downward_rounded,
                    label: 'Show the newest words',
                    bright: true,
                    onPressed: scroll.showNewest,
                  ),
          ),
        ),
      ],
    );
  }
}

class _Question extends StatelessWidget {
  const _Question(this.message);

  final ChatMessage message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 44, top: 14, bottom: 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: 8,
      children: [
        if (message.attachment case final file?)
          file.isPhoto
              ? _SentPhoto(file)
              : _FileChip(name: file.name, size: file.size),
        DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF5A3FD6), Color(0xFF9A2FA8)],
            ),
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(22),
              topRight: Radius.circular(22),
              bottomLeft: Radius.circular(22),
              bottomRight: Radius.circular(6),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 11),
            child: SelectableText(
              message.text,
              style: const TextStyle(fontSize: 16, height: 1.45),
            ),
          ),
        ),
      ],
    ),
  );
}

class _SentPhoto extends StatefulWidget {
  const _SentPhoto(this.file);

  final Attachment file;

  @override
  State<_SentPhoto> createState() => _SentPhotoState();
}

class _SentPhotoState extends State<_SentPhoto> {
  late final Future<Uint8List?> _bytes = context.assistant.storage.files.read(
    widget.file.id,
  );

  @override
  Widget build(BuildContext context) {
    final chip = _FileChip(
      name: widget.file.name,
      size: widget.file.size,
      photo: Uint8List(0),
    );
    return FutureBuilder(
      future: _bytes,
      builder: (context, loaded) => switch (loaded) {
        AsyncSnapshot(:final data?) => ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Image.memory(
            data,
            width: 220,
            height: 220,
            cacheWidth: 660,
            fit: BoxFit.cover,
            semanticLabel: 'The photo you sent',
            errorBuilder: (_, _, _) => chip,
          ),
        ),
        AsyncSnapshot(connectionState: ConnectionState.done) => chip,
        _ => const SizedBox.square(dimension: 220),
      },
    );
  }
}

class _FileChip extends StatelessWidget {
  const _FileChip({
    required this.name,
    required this.size,
    this.photo,
    this.onDrop,
  });

  final String name;
  final int size;

  /// The picture itself when the file is a photo. Shows a plain icon when this
  /// device can't draw it.
  final Uint8List? photo;
  final VoidCallback? onDrop;

  static Widget _icon(IconData icon) =>
      Icon(icon, size: 24, color: Neon.orchid);

  @override
  Widget build(BuildContext context) => Glass(
    radius: 16,
    tint: Glass.warm,
    padding: EdgeInsets.fromLTRB(12, 8, onDrop == null ? 14 : 2, 8),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (photo case final photo?)
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.memory(
              photo,
              width: 44,
              height: 44,
              cacheWidth: 132,
              fit: BoxFit.cover,
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) => _icon(Icons.photo_rounded),
            ),
          )
        else
          _icon(Icons.picture_as_pdf_rounded),
        const SizedBox(width: 10),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              Text(
                readableSize(size),
                style: const TextStyle(fontSize: 12.5, color: Neon.muted),
              ),
            ],
          ),
        ),
        if (onDrop != null)
          IconButton(
            tooltip: 'Remove file',
            onPressed: onDrop,
            icon: const Icon(Icons.close_rounded, size: 20),
          ),
      ],
    ),
  );
}

class _Answer extends StatelessWidget {
  const _Answer({required this.text, this.message});

  final String text;

  /// The finished message, or null while the answer is still coming in.
  final ChatMessage? message;

  @override
  Widget build(BuildContext context) {
    final assistant = context.watchAssistant();
    final message = this.message;
    final reading = message != null && assistant.isReading(message);
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          const ExcludeSemantics(
            child: CustomPaint(
              size: Size.square(34),
              painter: RobotPainter(pose: RobotPose(), halo: false),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 5),
                AnswerText(text, onLink: (link) => openLink(context, link)),
                for (final (index, source)
                    in (message?.sources ?? const <WebSource>[]).indexed)
                  _Source(number: index + 1, source: source),
                if (message != null)
                  Transform.translate(
                    offset: const Offset(-12, 0),
                    child: Row(
                      children: [
                        CopyButton(text: message.text, label: 'Copy answer'),
                        IconButton(
                          tooltip: reading ? 'Stop reading' : 'Read aloud',
                          onPressed: () => reading
                              ? assistant.hush()
                              : assistant.read(message),
                          icon: Icon(
                            reading
                                ? Icons.stop_circle_rounded
                                : Icons.volume_up_rounded,
                            size: 20,
                            color: reading ? Neon.cyan : Neon.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Source extends StatelessWidget {
  const _Source({required this.number, required this.source});

  final int number;
  final WebSource source;

  @override
  Widget build(BuildContext context) {
    final link = Uri.tryParse(source.url);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Glass(
        radius: 14,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        onTap: () => openLink(context, link),
        child: Text.rich(
          TextSpan(
            text: '$number  ${source.title}',
            children: [
              TextSpan(
                text: '  ${link?.host ?? ''}',
                style: const TextStyle(color: Neon.muted),
              ),
            ],
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13.5, height: 1.4),
        ),
      ),
    );
  }
}

/// Says what went wrong and offers the way out.
class _Trouble extends StatelessWidget {
  const _Trouble({required this.failure, required this.onContinue});

  final ChatFailure failure;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final detail = failure.detail;
    void connect() => goTo(context, const ConnectPage());
    final (label, onPressed) = switch (failure.problem) {
      ChatProblem.cutShort => ('Continue', onContinue),
      ChatProblem.needsGemini => ('Add a key', connect),
      ChatProblem.badKey => ('Change the key', connect),
      _ => ('Try again', context.assistant.retry),
    };
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 6),
      child: Glass(
        radius: 20,
        tint: const [Color(0x4DB8307A), Color(0x33FF8FA8)],
        padding: const EdgeInsets.fromLTRB(18, 14, 10, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              failure.problem.message,
              style: const TextStyle(fontSize: 15.5, height: 1.45),
            ),
            if (detail != null && failure.problem.showsDetail) ...[
              const SizedBox(height: 6),
              SelectableText(
                detail,
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  color: Neon.muted,
                ),
              ),
            ],
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                children: [
                  if (failure.problem == ChatProblem.badKey)
                    TextButton(
                      onPressed: context.assistant.retry,
                      child: const Text('Try again'),
                    ),
                  TextButton(onPressed: onPressed, child: Text(label)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shown when a question was stopped before any answer came.
class _Unanswered extends StatelessWidget {
  const _Unanswered();

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerRight,
    child: TextButton.icon(
      onPressed: context.assistant.retry,
      icon: const Icon(Icons.refresh_rounded, size: 18),
      label: const Text('Ask again'),
    ),
  );
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.words,
    required this.focus,
    required this.autofocus,
    required this.file,
    required this.searchWeb,
    required this.onSend,
    required this.onTalk,
    required this.onAttach,
    required this.onDropFile,
    required this.onSearchWeb,
  });

  final TextEditingController words;
  final FocusNode focus;
  final bool autofocus;
  final ChosenFile? file;
  final bool searchWeb;
  final VoidCallback onSend;
  final VoidCallback onTalk;
  final VoidCallback onAttach;
  final VoidCallback onDropFile;
  final VoidCallback onSearchWeb;

  /// On a real keyboard, Enter sends and Shift+Enter starts a new line.
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.enter ||
        HardwareKeyboard.instance.isShiftPressed ||
        words.value.composing.isValid) {
      return KeyEventResult.ignored;
    }
    onSend();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final assistant = context.watchAssistant();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 8, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        spacing: 6,
        children: [
          Expanded(
            child: Glass(
              radius: 28,
              bright: true,
              tint: Glass.dark,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (file case final file?)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                      child: _FileChip(
                        name: file.name,
                        size: file.bytes.length,
                        photo: file.isPhoto ? file.bytes : null,
                        onDrop: onDropFile,
                      ),
                    ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(4),
                        child: IconButton(
                          tooltip: 'Add a photo or PDF',
                          onPressed: onAttach,
                          icon: const Icon(
                            Icons.add_circle_outline_rounded,
                            color: Neon.orchid,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Focus(
                          canRequestFocus: false,
                          onKeyEvent: _onKey,
                          child: TextField(
                            controller: words,
                            focusNode: focus,
                            autofocus: autofocus,
                            minLines: 1,
                            maxLines: 5,
                            textCapitalization: TextCapitalization.sentences,
                            style: const TextStyle(fontSize: 16, height: 1.4),
                            decoration: const InputDecoration(
                              hintText: 'Type a message…',
                              hintStyle: TextStyle(color: Neon.muted),
                              border: InputBorder.none,
                              contentPadding: EdgeInsets.symmetric(
                                vertical: 17,
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (assistant.connection.hasBackend)
                        Padding(
                          padding: const EdgeInsets.all(4),
                          child: IconButton(
                            tooltip: searchWeb
                                ? 'Stop searching the web'
                                : 'Search the web first',
                            isSelected: searchWeb,
                            onPressed: onSearchWeb,
                            icon: Icon(
                              Icons.travel_explore_rounded,
                              color: searchWeb ? Neon.cyan : Neon.muted,
                            ),
                          ),
                        )
                      else
                        const SizedBox(width: 16),
                    ],
                  ),
                ],
              ),
            ),
          ),
          ValueListenableBuilder(
            valueListenable: words,
            builder: (context, typed, _) {
              final (icon, label, onPressed) = assistant.busy
                  ? (Icons.stop_rounded, 'Stop', assistant.stop)
                  : file != null || typed.text.trim().isNotEmpty
                  ? (Icons.arrow_upward_rounded, 'Send', onSend)
                  : (Icons.mic_rounded, 'Talk with the robot', onTalk);
              return RoundButton(
                icon: icon,
                label: label,
                size: 56,
                bright: true,
                onPressed: onPressed,
              );
            },
          ),
        ],
      ),
    );
  }
}
