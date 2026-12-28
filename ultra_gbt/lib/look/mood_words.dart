import 'package:material_ui/material_ui.dart';

import '../models.dart';
import 'neon.dart';

/// Says in widely spaced capitals what the robot is doing.
class MoodWords extends StatelessWidget {
  const MoodWords(this.mood, {super.key});

  final RobotMood mood;

  @override
  Widget build(BuildContext context) {
    final (shown, spoken) = switch (mood) {
      RobotMood.idle => ('READY', 'Ready'),
      RobotMood.listening => ('LISTENING ...', 'Listening'),
      RobotMood.thinking => ('PROCESSING ...', 'Thinking'),
      RobotMood.talking => ('TALKING ...', 'Talking'),
      RobotMood.sad => ('SOMETHING WENT WRONG', 'Something went wrong'),
    };
    return Semantics(
      liveRegion: true,
      child: Text(shown, semanticsLabel: spoken, style: Neon.status),
    );
  }
}
