import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import 'neon.dart';

/// The face of UltraGBT. It blinks when idle, tilts its head to listen, looks
/// up while it thinks, moves its mouth while it talks and beams when it is done.
class RobotFace extends StatefulWidget {
  const RobotFace({
    super.key,
    required this.mood,
    this.size = 240,
    this.loudness,
  });

  final RobotMood mood;
  final double size;

  /// How loud the person is while the robot listens, from 0 to 1.
  final ValueListenable<double>? loudness;

  @override
  State<RobotFace> createState() => _RobotFaceState();
}

class _RobotFaceState extends State<RobotFace>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  late RobotPose _pose = RobotPose.of(widget.mood, 0, 0);
  final _random = math.Random();

  /// Seconds the face has been moving for. It stands still between blinks, so
  /// an idle robot does not use up the battery.
  double _time = 0;
  Duration _lastTick = Duration.zero;
  Timer? _nextBlink;
  double? _blinkStarted;
  double _beamsUntil = 0;
  bool _still = false;

  static const _blinkLength = 0.18;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    _wake();
  }

  @override
  void didUpdateWidget(RobotFace old) {
    super.didUpdateWidget(old);
    if (old.mood == widget.mood) return;
    if (old.mood == RobotMood.talking && widget.mood == RobotMood.idle) {
      _beamsUntil = _time + 1.6;
    }
    _wake();
  }

  void _wake() {
    _nextBlink?.cancel();
    if (_still) {
      _ticker.stop();
      _pose = RobotPose.of(widget.mood, 0, 0);
    } else if (!_ticker.isActive) {
      _lastTick = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    final step = (elapsed - _lastTick).inMicroseconds / 1e6;
    _lastTick = elapsed;
    _time += math.min(step, 0.1);
    final beaming = widget.mood == RobotMood.idle && _time < _beamsUntil;
    final target = beaming
        ? RobotPose.beaming
        : RobotPose.of(widget.mood, _time, widget.loudness?.value ?? 0);
    final ease = 1 - math.exp(-step * 14);
    setState(() => _pose = RobotPose.lerp(_pose, target, ease));

    final blinkStarted = _blinkStarted;
    if (blinkStarted != null && _time - blinkStarted > _blinkLength) {
      _blinkStarted = null;
    }
    final resting =
        widget.mood == RobotMood.idle || widget.mood == RobotMood.sad;
    if (_blinkStarted != null || beaming) return;
    if (resting && _pose.isCloseTo(target)) {
      _ticker.stop();
      _nextBlink = Timer(_untilNextBlink(), () {
        _blinkStarted = _time;
        _wake();
      });
    } else if (!resting && _nextBlink?.isActive != true) {
      _nextBlink = Timer(_untilNextBlink(), () => _blinkStarted = _time);
    }
  }

  Duration _untilNextBlink() =>
      Duration(milliseconds: 2200 + _random.nextInt(3200));

  /// 0 with the eyes shut, 1 with them open.
  double get _blink => switch (_blinkStarted) {
    final started? =>
      (math.cos((_time - started) / _blinkLength * 2 * math.pi) + 1) / 2,
    null => 1,
  };

  @override
  void dispose() {
    _nextBlink?.cancel();
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: 'UltraGBT robot',
    child: RepaintBoundary(
      child: CustomPaint(
        size: Size.square(widget.size),
        painter: RobotPainter(
          pose: _pose,
          blink: _blink,
          time: _time,
          thinking: widget.mood == RobotMood.thinking,
        ),
      ),
    ),
  );
}

/// Everything about the face that moves.
@immutable
class RobotPose {
  const RobotPose({
    this.eyes = 1,
    this.look = Offset.zero,
    this.smile = 0.75,
    this.mouth = 0,
    this.joy = 0,
    this.tilt = 0,
    this.lift = 0,
    this.glow = 0.55,
  });

  /// Pleased with itself, just after an answer.
  static const beaming = RobotPose(smile: 1, joy: 1, tilt: -0.05, glow: 0.8);

  /// The pose for a mood, [time] seconds into it.
  factory RobotPose.of(RobotMood mood, double time, double loudness) {
    double wave(double speed, [double shift = 0]) =>
        math.sin(time * speed + shift);
    return switch (mood) {
      RobotMood.idle => const RobotPose(),
      RobotMood.listening => RobotPose(
        eyes: 1.12 + loudness * 0.12,
        smile: 0.45,
        tilt: 0.07 + wave(1.1) * 0.02,
        glow: 0.65 + loudness * 0.35,
      ),
      RobotMood.thinking => RobotPose(
        eyes: 0.88,
        look: Offset(wave(1.3) * 0.75, -0.75),
        smile: 0.15,
        tilt: -0.05 + wave(0.9) * 0.03,
        glow: 0.7 + wave(3) * 0.12,
      ),
      RobotMood.talking => RobotPose(
        look: Offset(wave(0.8) * 0.25, 0),
        smile: 0.85,
        // Two rhythms that drift apart look like syllables, not a metronome.
        mouth: (0.55 + 0.45 * wave(15.5)) * (0.62 + 0.38 * wave(6.1, 1)),
        tilt: wave(1.6) * 0.035,
        lift: wave(3.4) * 1.8,
        glow: 0.75 + wave(6.1, 1) * 0.15,
      ),
      RobotMood.sad => const RobotPose(
        eyes: 0.72,
        look: Offset(0, 0.5),
        smile: -0.65,
        tilt: 0.05,
        lift: 3,
        glow: 0.35,
      ),
    };
  }

  /// How far the eyes are open: 0 shut, 1 normal.
  final double eyes;

  /// Where the eyes point: -1 to 1 each way.
  final Offset look;

  /// -1 a frown, 1 a broad smile.
  final double smile;

  /// How far the mouth is open: 0 to 1.
  final double mouth;

  /// How far the eyes curve up into a smile of their own: 0 to 1.
  final double joy;

  /// The head's lean, in radians.
  final double tilt;

  /// How far the head has dropped, in 240ths of the robot's size.
  final double lift;

  /// How strongly the light around the head shines.
  final double glow;

  static RobotPose lerp(RobotPose a, RobotPose b, double t) => RobotPose(
    eyes: ui.lerpDouble(a.eyes, b.eyes, t)!,
    look: Offset.lerp(a.look, b.look, t)!,
    smile: ui.lerpDouble(a.smile, b.smile, t)!,
    // The mouth has to keep up with speech.
    mouth: ui.lerpDouble(a.mouth, b.mouth, math.min(1, t * 2))!,
    joy: ui.lerpDouble(a.joy, b.joy, t)!,
    tilt: ui.lerpDouble(a.tilt, b.tilt, t)!,
    lift: ui.lerpDouble(a.lift, b.lift, t)!,
    glow: ui.lerpDouble(a.glow, b.glow, t)!,
  );

  bool isCloseTo(RobotPose other) =>
      (eyes - other.eyes).abs() < 0.01 &&
      (look - other.look).distance < 0.01 &&
      (smile - other.smile).abs() < 0.01 &&
      (mouth - other.mouth).abs() < 0.01 &&
      (joy - other.joy).abs() < 0.01 &&
      (tilt - other.tilt).abs() < 0.002 &&
      (lift - other.lift).abs() < 0.05 &&
      (glow - other.glow).abs() < 0.01;
}

/// Draws the robot in a square of 240 by 240, scaled to the size it is given.
class RobotPainter extends CustomPainter {
  const RobotPainter({
    required this.pose,
    this.blink = 1,
    this.time = 0,
    this.thinking = false,
    this.halo = true,
  });

  final RobotPose pose;
  final double blink;
  final double time;
  final bool thinking;

  /// Whether to draw the light behind the robot. The app icon has its own.
  final bool halo;

  static const _middle = Offset(120, 112);

  @override
  bool shouldRepaint(RobotPainter old) =>
      pose != old.pose ||
      blink != old.blink ||
      thinking != old.thinking ||
      (thinking && time != old.time);

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / 240, size.height / 240);
    if (halo) _paintHalo(canvas);
    _paintShoulders(canvas);
    canvas
      ..translate(120, 178 + pose.lift)
      ..rotate(pose.tilt)
      ..translate(-120, -178);
    _paintHead(canvas);
    _paintFace(canvas);
    _paintHeadphones(canvas);
    canvas.restore();
  }

  void _paintHalo(Canvas canvas) {
    final around = Rect.fromCircle(center: _middle, radius: 118);
    canvas.drawCircle(
      _middle,
      118,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Neon.violet.withValues(alpha: 0.62 * pose.glow),
            Neon.blue.withValues(alpha: 0.38 * pose.glow),
            Neon.blue.withValues(alpha: 0),
          ],
          stops: const [0.35, 0.68, 1],
        ).createShader(around),
    );
    if (!thinking) return;
    // Two lights chase each other round the head while an answer is on its way.
    final path = Rect.fromCircle(center: _middle, radius: 111);
    for (final (start, colour) in const [(0.0, Neon.cyan), (0.5, Neon.pink)]) {
      final turn = (time * 0.45 + start) * 2 * math.pi;
      canvas.drawArc(
        path,
        turn,
        2.2,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..shader = SweepGradient(
            colors: [
              colour.withValues(alpha: 0),
              colour,
              colour,
              colour.withValues(alpha: 0),
            ],
            stops: const [0.02, 0.35, 0.4, 0.5],
            transform: GradientRotation(turn),
          ).createShader(path),
      );
    }
  }

  /// A line that is lit cyan from the left and pink from the right.
  static Paint _rimLight(double width, {double blur = 0, double alpha = 1}) =>
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..maskFilter = blur == 0
            ? null
            : MaskFilter.blur(BlurStyle.normal, blur)
        ..shader = LinearGradient(
          colors: [
            Neon.cyan.withValues(alpha: alpha),
            Neon.violet.withValues(alpha: alpha * 0.55),
            Neon.pink.withValues(alpha: alpha),
          ],
        ).createShader(const Rect.fromLTRB(24, 0, 216, 240));

  void _paintShoulders(Canvas canvas) {
    final top = Path()
      ..moveTo(22, 252)
      ..cubicTo(28, 208, 58, 193, 92, 186)
      ..cubicTo(104, 196, 136, 196, 148, 186)
      ..cubicTo(182, 193, 212, 208, 218, 252);
    const around = Rect.fromLTRB(0, 170, 240, 250);
    canvas
      ..saveLayer(around, Paint())
      ..drawPath(top, _rimLight(5, blur: 6, alpha: 0.8))
      ..drawPath(
        top,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF2F2985), Color(0xFF14114B)],
          ).createShader(const Rect.fromLTRB(26, 186, 214, 240)),
      )
      ..drawPath(top, _rimLight(2.2))
      // The collar, and the seams that run down from it.
      ..drawPath(
        Path()
          ..moveTo(88, 188)
          ..cubicTo(98, 214, 142, 214, 152, 188),
        _rimLight(2, alpha: 0.7),
      )
      ..drawLine(
        const Offset(72, 210),
        const Offset(68, 244),
        _rimLight(1.4, alpha: 0.5),
      )
      ..drawLine(
        const Offset(168, 210),
        const Offset(172, 244),
        _rimLight(1.4, alpha: 0.5),
      )
      ..drawCircle(
        const Offset(120, 220),
        9,
        Paint()
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6)
          ..color = Neon.cyan.withValues(alpha: 0.35 + 0.4 * pose.glow),
      )
      ..drawCircle(const Offset(120, 220), 3.6, Paint()..color = Neon.cyan)
      // Fade into the dark below.
      ..drawRect(
        around.inflate(4),
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.white, Colors.white, Color(0x00FFFFFF)],
            stops: [0, 0.6, 0.875],
          ).createShader(around),
      )
      ..restore();
  }

  static final _head = RRect.fromLTRBXY(44, 40, 196, 176, 66, 62);
  static final _visor = RRect.fromLTRBXY(62, 68, 178, 154, 42, 40);

  void _paintHead(Canvas canvas) {
    // The neck, mostly hidden.
    canvas
      ..drawRRect(
        RRect.fromLTRBR(100, 168, 140, 196, const Radius.circular(10)),
        Paint()..color = const Color(0xFF5B51B8),
      )
      ..drawRRect(_head, _rimLight(9, blur: 9, alpha: 0.5 + 0.5 * pose.glow))
      ..drawRRect(
        _head,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(-0.25, -0.75),
            radius: 1.25,
            colors: [
              Color(0xFFFFFFFF),
              Color(0xFFE4DAFF),
              Color(0xFF9E8CF0),
              Color(0xFF6453CC),
            ],
            stops: [0, 0.42, 0.8, 1],
          ).createShader(_head.outerRect),
      )
      ..drawRRect(_head, _rimLight(2.4))
      // The dark glass its face shines through.
      ..drawRRect(_visor.inflate(3), Paint()..color = const Color(0xFF7F6EE0))
      ..drawRRect(
        _visor,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF05041F), Color(0xFF1A1360)],
          ).createShader(_visor.outerRect),
      )
      ..drawRRect(_visor.deflate(1), _rimLight(1.6, alpha: 0.75));
    // A window's reflection on the glass, and a shine on the forehead.
    canvas
      ..save()
      ..clipRRect(_visor)
      ..drawPath(
        Path()
          ..moveTo(62, 68)
          ..lineTo(116, 68)
          ..quadraticBezierTo(84, 92, 74, 136)
          ..lineTo(62, 136)
          ..close(),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: 0.20),
              Colors.white.withValues(alpha: 0),
            ],
          ).createShader(const Rect.fromLTRB(62, 68, 116, 136)),
      )
      ..restore()
      ..drawPath(
        Path()
          ..moveTo(84, 54)
          ..quadraticBezierTo(108, 45, 136, 49),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2)
          ..color = Colors.white.withValues(alpha: 0.85),
      );
  }

  void _paintFace(Canvas canvas) {
    final look = Offset(pose.look.dx * 9, pose.look.dy * 9);
    final shine = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xFFF4FDFF), Color(0xFF9DEEFF), Color(0xFF52C4FF)],
    ).createShader(const Rect.fromLTRB(80, 86, 160, 152));
    final eyes = _eyes(look);
    final lips = _lips(Offset(120, 133) + look * 0.5);
    canvas
      ..save()
      ..clipRRect(_visor);
    for (final x in const [83.0, 157.0]) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(x, 129) + look * 0.35,
          width: 20,
          height: 10,
        ),
        Paint()
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4)
          ..color = Neon.pink.withValues(alpha: 0.5 + 0.35 * pose.joy),
      );
    }
    canvas
      ..drawPath(
        eyes,
        Paint()
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7)
          ..color = Neon.cyan.withValues(alpha: 0.9),
      )
      ..drawPath(eyes, Paint()..shader = shine)
      ..drawPath(
        lips,
        _stroke(8)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5)
          ..color = Neon.cyan.withValues(alpha: 0.7),
      )
      ..drawPath(lips, Paint()..color = const Color(0xFF8A2BC2))
      ..drawPath(lips, _stroke(4.2)..shader = shine)
      ..restore();
  }

  static Paint _stroke(double width) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  Path _eyes(Offset look) {
    final width = 17 + 9 * pose.joy;
    final height = math.max(3.0, (29 - 5 * pose.joy) * pose.eyes * blink);
    var eyes = Path();
    for (final x in const [95.0, 145.0]) {
      eyes.addRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(x, 105) + look,
            width: width,
            height: height,
          ),
          Radius.circular(width / 2),
        ),
      );
    }
    if (pose.joy > 0.02) {
      // Cheeks that push up from below turn round eyes into smiling arcs.
      final cheeks = Path();
      for (final x in const [95.0, 145.0]) {
        cheeks.addOval(
          Rect.fromCenter(
            center: Offset(x, 105 + height * (1.25 - 0.93 * pose.joy)) + look,
            width: width * 0.62 + 6,
            height: height * 1.25,
          ),
        );
      }
      eyes = Path.combine(PathOperation.difference, eyes, cheeks);
    }
    return eyes;
  }

  Path _lips(Offset middle) {
    final open = pose.mouth.clamp(0.0, 1.0) * 18;
    final width = 16 - open * 0.22;
    // The corners sit above the middle in a smile and below it in a frown.
    final corner = middle.dy - pose.smile * 4;
    final upper = middle.dy + pose.smile * 5 - open * 0.18;
    final lower = upper + open;
    return Path()
      ..moveTo(middle.dx - width, corner)
      ..cubicTo(
        middle.dx - width * 0.5,
        upper,
        middle.dx + width * 0.5,
        upper,
        middle.dx + width,
        corner,
      )
      ..cubicTo(
        middle.dx + width * 0.78,
        lower,
        middle.dx - width * 0.78,
        lower,
        middle.dx - width,
        corner,
      )
      ..close();
  }

  void _paintHeadphones(Canvas canvas) {
    final band = Path()
      ..moveTo(38, 102)
      ..cubicTo(32, 8, 208, 8, 202, 102);
    canvas
      ..drawPath(band, _rimLight(9, blur: 7, alpha: 0.35 + 0.45 * pose.glow))
      ..drawPath(
        band,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8
          ..strokeCap = StrokeCap.round
          ..shader = const LinearGradient(
            colors: [Color(0xFF6A5BE0), Color(0xFFD9CCFF), Color(0xFF9A4FD8)],
          ).createShader(const Rect.fromLTRB(32, 20, 208, 102)),
      )
      ..drawPath(band, _rimLight(1.6, alpha: 0.9));
    for (final (left, colour) in const [
      (26.0, Neon.cyan),
      (190.0, Neon.pink),
    ]) {
      final cup = RRect.fromLTRBR(
        left,
        86,
        left + 24,
        140,
        const Radius.circular(12),
      );
      canvas
        ..drawRRect(
          cup,
          Paint()
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8)
            ..color = colour.withValues(alpha: 0.35 + 0.55 * pose.glow),
        )
        ..drawRRect(
          cup,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFCFC2FF), Color(0xFF5546C4)],
            ).createShader(cup.outerRect),
        )
        ..drawRRect(
          cup.deflate(6),
          Paint()..color = colour.withValues(alpha: 0.95),
        )
        ..drawRRect(cup, _rimLight(1.6));
    }
    // The microphone.
    final arm = Path()
      ..moveTo(38, 138)
      ..cubicTo(40, 164, 60, 172, 82, 168);
    canvas
      ..drawPath(
        arm,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.5
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFF8D7DF0),
      )
      ..drawPath(arm, _rimLight(1.2, alpha: 0.8))
      ..drawRRect(
        RRect.fromLTRBR(78, 161, 98, 173, const Radius.circular(6)),
        Paint()
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5)
          ..color = Neon.cyan.withValues(alpha: 0.7),
      )
      ..drawRRect(
        RRect.fromLTRBR(78, 161, 98, 173, const Radius.circular(6)),
        Paint()..color = const Color(0xFFDFF9FF),
      );
  }
}
