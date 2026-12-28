import 'package:material_ui/material_ui.dart';

import '../look/neon.dart';
import '../look/robot.dart';
import '../models.dart';
import 'chat_page.dart';
import 'chats_page.dart';
import 'choosing.dart';
import 'going.dart';
import 'scope.dart';
import 'settings_page.dart';
import 'voice_page.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  static const _ideas = [
    'Tell me an amazing robot fact',
    'Plan a healthy week of meals',
    'Explain how the internet works',
  ];

  Future<void> _askAbout(BuildContext context, List<FileChoice> among) async {
    final file = await chooseFile(context, among: among);
    if (file != null && context.mounted) {
      await ChatPage.open(context, file: file);
    }
  }

  @override
  Widget build(BuildContext context) {
    final assistant = context.watchAssistant();
    final chats = assistant.chats;
    return NeonPage(
      child: Column(
        children: [
          const _TopRow(),
          Expanded(
            child: FadedEdges(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 26),
                children: [
                  _TalkingRobot(mood: assistant.mood),
                  const SizedBox(height: 14),
                  Semantics(
                    header: true,
                    child: const Text(
                      'Hi! How can I\nassist you?',
                      textAlign: TextAlign.center,
                      style: Neon.heading,
                    ),
                  ),
                  const SizedBox(height: 22),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _Tile(
                        icon: Icons.chat_bubble_rounded,
                        label: 'Chat',
                        colours: const [Color(0xFF1C9FD6), Color(0xFF2B4BE0)],
                        onTap: () => ChatPage.open(context, typing: true),
                      ),
                      _Tile(
                        icon: Icons.graphic_eq_rounded,
                        label: 'Voice',
                        colours: const [Color(0xFF6B5CFF), Color(0xFF9A3FE0)],
                        onTap: () => VoicePage.open(context),
                      ),
                      _Tile(
                        icon: Icons.photo_camera_rounded,
                        label: 'Photo',
                        colours: const [Color(0xFFB04BE8), Color(0xFFD13BB4)],
                        onTap: () => _askAbout(context, const [
                          FileChoice.camera,
                          FileChoice.gallery,
                        ]),
                      ),
                      _Tile(
                        icon: Icons.picture_as_pdf_rounded,
                        label: 'PDF',
                        colours: const [Color(0xFFE056C4), Color(0xFFB3246F)],
                        onTap: () => _askAbout(context, const [FileChoice.pdf]),
                      ),
                    ],
                  ),
                  const SizedBox(height: 26),
                  _RowHeading(
                    words: chats.isEmpty ? 'Try asking' : 'Recent chats',
                    onSeeAll: chats.length > 3
                        ? () => goTo(context, const ChatsPage())
                        : null,
                  ),
                  if (chats.isEmpty)
                    for (final idea in _ideas)
                      PromptRow(
                        icon: Icons.auto_awesome_rounded,
                        words: idea,
                        onTap: () => ChatPage.open(context, ask: idea),
                      )
                  else
                    for (final chat in chats.take(3))
                      PromptRow.chat(
                        chat,
                        onTap: () => ChatPage.open(context, chat: chat),
                      ),
                ],
              ),
            ),
          ),
          const _AskBar(),
        ],
      ),
    );
  }
}

class _TopRow extends StatelessWidget {
  const _TopRow();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 12, 0),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        const Glass(
          radius: 21,
          bright: true,
          tint: Glass.dark,
          padding: EdgeInsets.fromLTRB(8, 5, 18, 5),
          child: Row(
            spacing: 8,
            children: [
              ExcludeSemantics(
                child: CustomPaint(
                  size: Size.square(32),
                  painter: RobotPainter(pose: RobotPose(), halo: false),
                ),
              ),
              Text(
                'UltraGBT',
                style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
        RoundButton(
          icon: Icons.tune_rounded,
          label: 'Settings',
          onPressed: () => goTo(context, const SettingsPage()),
        ),
      ],
    ),
  );
}

class _TalkingRobot extends StatelessWidget {
  const _TalkingRobot({required this.mood});

  final RobotMood mood;

  @override
  Widget build(BuildContext context) => Center(
    child: Semantics(
      button: true,
      label: 'Talk with the robot',
      excludeSemantics: true,
      onTap: () => VoicePage.open(context),
      child: GestureDetector(
        onTap: () => VoicePage.open(context),
        child: Column(
          children: [
            Hero(
              tag: 'robot',
              child: RobotFace(mood: mood, size: 216),
            ),
            const Glass(
              radius: 17,
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 7),
              child: Text(
                'Tap me to talk',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Neon.orchid,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.label,
    required this.colours,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final List<Color> colours;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      // The label can be pressed too, not only the icon.
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          spacing: 8,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(19),
                boxShadow: [
                  BoxShadow(
                    color: colours.first.withValues(alpha: 0.45),
                    blurRadius: 18,
                  ),
                ],
              ),
              child: SizedBox.square(
                dimension: 62,
                child: Glass(
                  radius: 19,
                  tint: colours,
                  onTap: onTap,
                  child: Icon(icon, size: 28, color: Colors.white),
                ),
              ),
            ),
            Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    ),
  );
}

class _RowHeading extends StatelessWidget {
  const _RowHeading({required this.words, this.onSeeAll});

  final String words;
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 48),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              words,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
          ),
        ),
        if (onSeeAll != null)
          TextButton(onPressed: onSeeAll, child: const Text('See all')),
      ],
    ),
  );
}

/// A line to press that starts or reopens a chat.
class PromptRow extends StatelessWidget {
  const PromptRow({
    super.key,
    required this.icon,
    required this.words,
    required this.onTap,
    this.detail,
    this.onDelete,
  });

  PromptRow.chat(
    Chat chat, {
    super.key,
    required this.onTap,
    this.detail,
    this.onDelete,
  }) : icon = switch (chat.attachments.firstOrNull) {
         null => Icons.chat_bubble_rounded,
         Attachment(isPhoto: true) => Icons.photo_rounded,
         _ => Icons.picture_as_pdf_rounded,
       },
       words = chat.title;

  final IconData icon;
  final String words;
  final String? detail;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Glass(
      radius: 26,
      onTap: onTap,
      padding: EdgeInsets.fromLTRB(12, 11, onDelete == null ? 18 : 6, 11),
      child: Row(
        children: [
          DecoratedBox(
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFE79BF0), Color(0xFFB72FC0)],
              ),
            ),
            child: SizedBox.square(
              dimension: 40,
              child: Icon(icon, size: 20, color: Colors.white),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(
                  words,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 15, height: 1.35),
                ),
                if (detail case final detail?)
                  Text(
                    detail,
                    style: const TextStyle(fontSize: 13, color: Neon.muted),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (onDelete == null)
            const Icon(
              Icons.north_east_rounded,
              size: 20,
              color: Color(0xFFE36BE0),
            )
          else
            IconButton(
              tooltip: 'Delete chat',
              onPressed: onDelete,
              icon: const Icon(
                Icons.delete_outline_rounded,
                size: 22,
                color: Neon.muted,
              ),
            ),
        ],
      ),
    ),
  );
}

/// Looks like the place to type, and opens a chat with the keyboard up.
class _AskBar extends StatelessWidget {
  const _AskBar();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 6, 12, 14),
    child: Row(
      spacing: 8,
      children: [
        Expanded(
          child: Semantics(
            button: true,
            child: Glass(
              radius: 28,
              bright: true,
              tint: Glass.dark,
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 17),
              onTap: () => ChatPage.open(context, typing: true),
              child: const Text(
                'Type a message…',
                style: TextStyle(fontSize: 16, color: Neon.muted),
              ),
            ),
          ),
        ),
        RoundButton(
          icon: Icons.mic_rounded,
          label: 'Talk with the robot',
          size: 58,
          bright: true,
          onPressed: () => VoicePage.open(context),
        ),
      ],
    ),
  );
}
