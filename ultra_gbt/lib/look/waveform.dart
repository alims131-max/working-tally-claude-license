import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import 'neon.dart';

/// A line of bars that dances while the robot listens, thinks or talks.
class Waveform extends StatefulWidget {
  const Waveform({
    super.key,
    required this.mood,
    this.loudness,
    this.height = 56,
  });

  final RobotMood mood;

  /// How loud the person is while the robot listens, from 0 to 1.
  final ValueListenable<double>? loudness;
  final double height;

  @override
  State<Waveform> createState() => _WaveformState();
}

class _WaveformState extends State<Waveform>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  double _time = 0;
  double _energy = 0;
  Duration _lastTick = Duration.zero;
  bool _still = false;

  bool get _active => switch (widget.mood) {
    RobotMood.idle || RobotMood.sad => false,
    RobotMood.listening || RobotMood.thinking || RobotMood.talking => true,
  };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    _wake();
  }

  @override
  void didUpdateWidget(Waveform old) {
    super.didUpdateWidget(old);
    if (old.mood != widget.mood) _wake();
  }

  void _wake() {
    if (_still) {
      _ticker.stop();
      _energy = _active ? 0.7 : 0;
    } else if (!_ticker.isActive && (_active || _energy > 0)) {
      _lastTick = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    final step = math.min((elapsed - _lastTick).inMicroseconds / 1e6, 0.1);
    _lastTick = elapsed;
    final target = switch (widget.mood) {
      RobotMood.idle || RobotMood.sad => 0.0,
      RobotMood.listening => 0.18 + 0.82 * (widget.loudness?.value ?? 0),
      RobotMood.thinking => 0.42,
      RobotMood.talking => 1.0,
    };
    setState(() {
      _time += step;
      _energy += (target - _energy) * (1 - math.exp(-step * 9));
    });
    if (!_active && _energy < 0.01) {
      _energy = 0;
      _ticker.stop();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: CustomPaint(
        size: Size(double.infinity, widget.height),
        painter: _Bars(time: _time, energy: _energy),
      ),
    ),
  );
}

class _Bars extends CustomPainter {
  const _Bars({required this.time, required this.energy});

  final double time;
  final double energy;

  @override
  bool shouldRepaint(_Bars old) => time != old.time || energy != old.energy;

  @override
  void paint(Canvas canvas, Size size) {
    const gap = 5.0;
    final count = size.width ~/ gap;
    final middle = size.height / 2;
    final bars = Path();
    for (var i = 0; i < count; i++) {
      final across = (i + 0.5) / count;
      // Tall in the middle, fading out to both sides.
      final shape = math.pow(math.sin(across * math.pi), 1.4);
      final ripple =
          (math.sin(i * 0.55 + time * 7.3) +
                  math.sin(i * 1.31 - time * 5.1) +
                  math.sin(i * 0.23 + time * 3.7))
              .abs() /
          3;
      final rough = 0.5 + 0.5 * math.sin(i * 12.9898).abs();
      final height =
          2 + (size.height - 2) * shape * (0.05 + energy * ripple) * rough;
      bars.addRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset((i + 0.5) * gap, middle),
            width: 2.2,
            height: height,
          ),
          const Radius.circular(1.1),
        ),
      );
    }
    final light = const LinearGradient(
      colors: [
        Color(0x0035E0FF),
        Neon.cyan,
        Neon.violet,
        Neon.pink,
        Color(0x00FF5FD2),
      ],
      stops: [0, 0.16, 0.5, 0.84, 1],
    ).createShader(Offset.zero & size);
    if (energy > 0.05) {
      canvas.drawPath(
        bars,
        Paint()
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5)
          ..shader = light,
      );
    }
    canvas.drawPath(bars, Paint()..shader = light);
  }
}
