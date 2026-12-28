import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../ai/assistant.dart';
import '../look/mood_words.dart';
import '../look/neon.dart';
import '../look/robot.dart';
import '../look/waveform.dart';
import '../models.dart';
import 'chat_page.dart';
import 'going.dart';
import 'scope.dart';

/// Talking with the robot, face to face. It listens, answers aloud and then
/// listens again.
class VoicePage extends StatefulWidget {
  const VoicePage({super.key, required this.fromChat});

  /// Whether the chat this belongs to is the screen underneath.
  final bool fromChat;

  /// Opens the voice screen with a new chat, or with the one on screen.
  static Future<void> open(
    BuildContext context, {
    bool sameChat = false,
  }) async {
    final assistant = context.assistant;
    await (sameChat ? assistant.hush() : assistant.open(null));
    if (context.mounted) await goTo(context, VoicePage(fromChat: sameChat));
  }

  @override
  State<VoicePage> createState() => _VoicePageState();
}

class _VoicePageState extends State<VoicePage> {
  late final Assistant _assistant = context.assistant;

  /// What the person is saying.
  String _heard = '';

  /// What the robot said last, so its words stay up when it falls silent.
  String _said = '';
  String? _trouble;

  /// True from the moment a question is sent until its answer has been spoken.
  bool _answering = false;
  Timer? _listenAgain;

  @override
  void initState() {
    super.initState();
    _assistant
      ..voiceChat = true
      ..addListener(_follow);
    WidgetsBinding.instance.addPostFrameCallback((_) => _listen());
  }

  @override
  void dispose() {
    _listenAgain?.cancel();
    _assistant
      ..removeListener(_follow)
      ..voiceChat = false;
    // Once this screen is gone, as falling silent redraws the one below it.
    scheduleMicrotask(_assistant.hush);
    super.dispose();
  }

  void _follow() {
    final sentence = _assistant.voice.sentence.value;
    if (sentence != null) _said = sentence;
    if (!_answering || _assistant.busy || _assistant.speaking) return;
    _answering = false;
    if (_assistant.failure != null) return;
    // A short breath, so it doesn't hear the end of its own voice.
    _listenAgain = Timer(const Duration(milliseconds: 400), _listen);
  }

  Future<void> _listen() async {
    if (!mounted) return;
    _listenAgain?.cancel();
    _answering = false;
    setState(() {
      _heard = _said = '';
      _trouble = null;
    });
    await _assistant.stop();
    final listening = await _assistant.ear.listen(
      onWords: (words) {
        if (mounted) setState(() => _heard = words);
      },
      onDone: _send,
    );
    if (!mounted) {
      await _assistant.ear.cancel();
    } else if (!listening) {
      setState(
        () => _trouble =
            'I can’t use the microphone here. Allow it in your phone’s '
            'settings, or type to me instead.',
      );
    }
  }

  void _send(String words) {
    if (!mounted) return;
    if (words.isEmpty) {
      setState(() => _trouble = 'I didn’t hear anything. Tap the microphone.');
      return;
    }
    setState(() => _heard = words);
    _answering = true;
    unawaited(_assistant.send(words));
  }

  void _pressMicrophone(RobotMood mood) => mood == RobotMood.listening
      ? unawaited(_assistant.ear.finish())
      : unawaited(_listen());

  void _openChat() {
    if (widget.fromChat) {
      goBack(context);
    } else {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => ChatPage(typing: _assistant.chat == null),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final assistant = context.watchAssistant();
    final mood = assistant.mood;
    final failure = assistant.failure;
    final words = switch (mood) {
      RobotMood.listening => _heard,
      RobotMood.thinking => _heard,
      RobotMood.talking => _said,
      RobotMood.sad => failure?.problem.message ?? '',
      RobotMood.idle => _trouble ?? _said,
    };
    final loudness = assistant.ear.level;
    final spoken = _Words(
      words.isEmpty && mood == RobotMood.listening ? 'I’m listening…' : words,
      faint: words.isEmpty,
    );
    final buttons = Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          RoundButton(
            icon: Icons.chat_bubble_outline_rounded,
            label: 'Show the chat',
            size: 52,
            onPressed: _openChat,
          ),
          RoundButton(
            icon: mood == RobotMood.listening
                ? Icons.check_rounded
                : Icons.mic_rounded,
            label: mood == RobotMood.listening ? 'I’m done talking' : 'Talk',
            size: 88,
            bright: true,
            onPressed: () => _pressMicrophone(mood),
          ),
          RoundButton(
            icon: Icons.close_rounded,
            label: 'End voice chat',
            size: 52,
            onPressed: () => goBack(context),
          ),
        ],
      ),
    );
    return NeonPage(
      child: LayoutBuilder(
        builder: (context, space) {
          final lyingDown = space.maxHeight < 480;
          final robot = _TalkingRobot(
            mood: mood,
            loudness: loudness,
            size: lyingDown
                ? math.min(space.maxWidth * 0.4, space.maxHeight - 156)
                : math.min(space.maxWidth * 0.82, space.maxHeight - 340),
          );
          return Column(
            children: [
              const TopBar(title: 'Voice chat'),
              if (lyingDown)
                Expanded(
                  child: Row(
                    children: [
                      Expanded(child: robot),
                      Expanded(
                        child: Column(
                          children: [
                            Expanded(child: spoken),
                            buttons,
                          ],
                        ),
                      ),
                    ],
                  ),
                )
              else ...[
                robot,
                Expanded(child: spoken),
                buttons,
              ],
            ],
          );
        },
      ),
    );
  }
}

/// The robot's face over its voice, with what it is doing underneath.
class _TalkingRobot extends StatelessWidget {
  const _TalkingRobot({
    required this.mood,
    required this.loudness,
    required this.size,
  });

  final RobotMood mood;
  final ValueListenable<double> loudness;
  final double size;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Hero(
        tag: 'robot',
        child: RobotFace(mood: mood, size: size, loudness: loudness),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 6, 24, 10),
        child: Waveform(
          mood: mood,
          loudness: loudness,
          height: math.min(64, size * 0.2),
        ),
      ),
      MoodWords(mood),
    ],
  );
}

/// Large centred words that fade out towards the bottom.
class _Words extends StatelessWidget {
  const _Words(this.words, {required this.faint});

  final String words;
  final bool faint;

  @override
  Widget build(BuildContext context) => FadedEdges(
    bottom: 60,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(30, 20, 30, 40),
      child: SizedBox(
        width: double.infinity,
        child: Text(
          words,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 20,
            height: 1.5,
            color: faint ? Neon.muted : Neon.ink,
          ),
        ),
      ),
    ),
  );
}
