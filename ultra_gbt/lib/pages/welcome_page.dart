import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../look/neon.dart';
import '../look/robot.dart';
import '../models.dart';
import 'connect_page.dart';
import 'going.dart';
import 'scope.dart';

class WelcomePage extends StatelessWidget {
  const WelcomePage({super.key});

  Future<void> _start(BuildContext context) async {
    final assistant = context.assistant;
    if (!assistant.connection.isReady) {
      await goTo(context, const ConnectPage());
    }
    if (assistant.connection.isReady) await assistant.finishWelcome();
  }

  @override
  Widget build(BuildContext context) => NeonPage(
    child: LayoutBuilder(
      builder: (context, space) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: space.maxHeight),
          child: IntrinsicHeight(
            child: Column(
              children: [
                const Expanded(child: _Artwork()),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
                  child: Column(
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          'Your own AI robot,\nevery day',
                          textAlign: TextAlign.center,
                          style: Neon.heading.copyWith(
                            fontSize: math.min(32, space.maxWidth * 0.084),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Talk with UltraGBT, show it photos and ask it about '
                        'your PDFs.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 16,
                          height: 1.5,
                          color: Neon.muted,
                        ),
                      ),
                      const SizedBox(height: 32),
                      PillButton(
                        label: 'Get started',
                        onPressed: () => _start(context),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// The robot, with everything it is thinking about lit up above its head.
class _Artwork extends StatelessWidget {
  const _Artwork();

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 220),
    child: CustomMultiChildLayout(
      delegate: _RobotUnderBrain(),
      children: [
        LayoutId(
          id: _Part.brain,
          child: Image.asset(
            'assets/art/brain.webp',
            fit: BoxFit.fill,
            excludeFromSemantics: true,
          ),
        ),
        LayoutId(
          id: _Part.robot,
          child: const Hero(
            tag: 'robot',
            child: RobotFace(mood: RobotMood.idle),
          ),
        ),
      ],
    ),
  );
}

enum _Part { brain, robot }

/// Fits the pair to the space there is, the headphones just under the brain.
class _RobotUnderBrain extends MultiChildLayoutDelegate {
  static const _brainShape = 930 / 1080;

  /// Where the big lobes end, as a part of the picture's height.
  static const _lobesEnd = 0.74;

  /// Where the headphones start, as a part of the robot's height.
  static const _headphonesStart = 0.11;

  @override
  void performLayout(Size size) {
    final width = math.min(size.width, size.height * 0.8);
    final lobes = width * _brainShape * _lobesEnd;
    final robot = math.min(
      width * 0.68,
      (size.height - lobes) / (1 - _headphonesStart),
    );
    final height = lobes + robot * (1 - _headphonesStart);
    final top = (size.height - height) / 2;
    layoutChild(
      _Part.brain,
      BoxConstraints.tight(Size(width, width * _brainShape)),
    );
    layoutChild(_Part.robot, BoxConstraints.tight(Size.square(robot)));
    positionChild(_Part.brain, Offset((size.width - width) / 2, top));
    positionChild(
      _Part.robot,
      Offset((size.width - robot) / 2, top + lobes - robot * _headphonesStart),
    );
  }

  @override
  bool shouldRelayout(_RobotUnderBrain old) => false;
}
