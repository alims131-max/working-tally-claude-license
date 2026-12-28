import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../pages/going.dart';

/// The look of the app: night-blue glass lit in cyan, violet and pink.
abstract final class Neon {
  static const night = Color(0xFF060524);
  static const deep = Color(0xFF100E45);
  static const blue = Color(0xFF2B2BE0);
  static const magenta = Color(0xFFB0169C);
  static const cyan = Color(0xFF35E0FF);
  static const violet = Color(0xFF8B5CFF);
  static const pink = Color(0xFFFF5FD2);
  static const orchid = Color(0xFFE7A6F2);
  static const ink = Color(0xFFF3F1FF);
  static const muted = Color(0xFFB9B4E2);
  static const danger = Color(0xFFFF8FA8);

  static const beam = LinearGradient(colors: [cyan, violet, pink]);

  static const heading = TextStyle(
    fontFamily: 'Noto Serif',
    fontWeight: FontWeight.w500,
    fontSize: 28,
    height: 1.28,
    color: ink,
  );

  /// Widely spaced capitals, for what the robot is doing.
  static const status = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w700,
    letterSpacing: 2.6,
    color: ink,
  );

  static ThemeData get theme {
    const colours = ColorScheme.dark(
      primary: orchid,
      onPrimary: night,
      secondary: cyan,
      onSecondary: night,
      surface: deep,
      onSurface: ink,
      onSurfaceVariant: muted,
      error: danger,
      onError: night,
    );
    return ThemeData(
      colorScheme: colours,
      fontFamily: 'Mulish',
      scaffoldBackgroundColor: night,
      dialogTheme: DialogThemeData(
        backgroundColor: deep,
        titleTextStyle: heading.copyWith(fontSize: 21),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: deep,
        modalBarrierColor: Color(0xB3030214),
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Color(0xFF342C86),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(18)),
        ),
        contentTextStyle: TextStyle(fontFamily: 'Mulish', color: ink),
      ),
      tooltipTheme: const TooltipThemeData(
        decoration: BoxDecoration(
          color: Color(0xFF342C86),
          borderRadius: BorderRadius.all(Radius.circular(10)),
        ),
        padding: EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        textStyle: TextStyle(fontFamily: 'Mulish', fontSize: 13, color: ink),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? night : muted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? orchid : Colors.white10,
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.white24),
      ),
    );
  }
}

/// A screen: the glowing backdrop, with content no wider than a big phone.
class NeonPage extends StatelessWidget {
  const NeonPage({super.key, required this.child});

  final Widget child;

  /// Light icons in the phone's own bars, over the backdrop.
  static const _phoneBars = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.light,
    systemNavigationBarContrastEnforced: false,
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    body: AnnotatedRegion(
      value: _phoneBars,
      child: Stack(
        children: [
          const Positioned.fill(
            child: RepaintBoundary(child: CustomPaint(painter: _Backdrop())),
          ),
          SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: child,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Soft lights in the dark, with circuit lines running in from both sides.
class _Backdrop extends CustomPainter {
  const _Backdrop();

  @override
  bool shouldRepaint(_Backdrop old) => false;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0A0A3C), Neon.night, Color(0xFF0B0530)],
        ).createShader(Offset.zero & size),
    );
    void glow(Offset at, double radius, Color colour, double strength) {
      final circle = Rect.fromCircle(center: at, radius: radius);
      canvas.drawRect(
        circle,
        Paint()
          ..shader = RadialGradient(
            colors: [
              colour.withValues(alpha: strength),
              colour.withValues(alpha: strength * 0.35),
              colour.withValues(alpha: 0),
            ],
            stops: const [0, 0.45, 1],
          ).createShader(circle),
      );
    }

    final reach = math.min(size.width, 700).toDouble();
    glow(
      Offset(size.width * 0.02, size.height * 0.06),
      reach * 0.95,
      Neon.blue,
      0.42,
    );
    glow(
      Offset(size.width * 1.02, size.height * 0.40),
      reach * 0.85,
      Neon.magenta,
      0.40,
    );
    glow(
      Offset(size.width * 0.10, size.height * 1.02),
      reach * 0.80,
      Neon.violet,
      0.24,
    );
    _paintCircuits(canvas, size);
  }

  void _paintCircuits(Canvas canvas, Size size) {
    final random = math.Random(11);
    for (var i = 0; i < 18; i++) {
      final fromLeft = i.isEven;
      final into = fromLeft ? 1.0 : -1.0;
      final colour = fromLeft ? Neon.cyan : Neon.pink;
      var at = Offset(
        fromLeft ? 0 : size.width,
        size.height * (0.05 + 0.92 * random.nextDouble()),
      );
      final line = Path()..moveTo(at.dx, at.dy);
      final run = 4 + 14 * random.nextDouble();
      final bend =
          (5 + 11 * random.nextDouble()) * (random.nextBool() ? 1 : -1);
      for (final step in [
        Offset(run * into, 0),
        Offset(bend.abs() * into, bend),
        Offset((3 + 9 * random.nextDouble()) * into, 0),
      ]) {
        at += step;
        line.lineTo(at.dx, at.dy);
      }
      final strength = 0.10 + 0.12 * random.nextDouble();
      canvas
        ..drawPath(
          line,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = colour.withValues(alpha: strength),
        )
        ..drawCircle(
          at,
          5,
          Paint()
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4)
            ..color = colour.withValues(alpha: strength * 1.6),
        )
        ..drawCircle(
          at,
          1.6,
          Paint()..color = colour.withValues(alpha: strength * 3),
        );
    }
    for (var i = 0; i < 34; i++) {
      canvas.drawCircle(
        Offset(
          size.width * random.nextDouble(),
          size.height * random.nextDouble(),
        ),
        0.5 + random.nextDouble(),
        Paint()
          ..color = [
            Neon.cyan,
            Neon.violet,
            Neon.pink,
          ][i % 3].withValues(alpha: 0.12 + 0.3 * random.nextDouble()),
      );
    }
  }
}

/// A pane of tinted glass. With [onTap] it is a button.
class Glass extends StatelessWidget {
  const Glass({
    super.key,
    required this.child,
    this.onTap,
    this.radius = 24,
    this.padding = EdgeInsets.zero,
    this.tint = const [Color(0x2E8B7BFF), Color(0x24B08BFF)],
    this.bright = false,
  });

  /// Warmer glass, lit by the pink light.
  static const warm = [Color(0x40B8409F), Color(0x33C678D0)];

  /// Nearly black glass, for things to press or type in.
  static const dark = [Color(0xCC0C0A3A), Color(0xB32A1250)];

  final Widget child;
  final VoidCallback? onTap;
  final double radius;
  final EdgeInsetsGeometry padding;
  final List<Color> tint;

  /// Whether light runs along the edge.
  final bool bright;

  @override
  Widget build(BuildContext context) {
    final corners = BorderRadius.circular(radius);
    return CustomPaint(
      foregroundPainter: _Edge(radius: radius, bright: bright),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: corners,
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: tint,
            ),
          ),
          child: InkWell(
            onTap: onTap,
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

class _Edge extends CustomPainter {
  const _Edge({required this.radius, required this.bright});

  final double radius;
  final bool bright;

  @override
  bool shouldRepaint(_Edge old) => radius != old.radius || bright != old.bright;

  @override
  void paint(Canvas canvas, Size size) {
    final edge = (Offset.zero & size).deflate(0.6);
    canvas.drawRRect(
      RRect.fromRectAndRadius(edge, Radius.circular(radius)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = bright ? 1.3 : 1
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: bright
              ? const [Color(0xFFDDEBFF), Color(0x998B5CFF), Color(0xFFF3B8F5)]
              : const [Color(0x40CFC6FF), Color(0x14CFC6FF), Color(0x33F0A8F0)],
        ).createShader(edge),
    );
  }
}

/// The app's main kind of button: a glowing pill.
class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.busy = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  /// Shows that the press is being worked on.
  final bool busy;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onPressed != null && !busy,
    child: Glass(
      radius: 29,
      bright: true,
      tint: const [Color(0xE60D0B40), Color(0xCC5A1A72)],
      onTap: busy ? null : onPressed,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Center(
          child: busy
              ? const SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.4),
                )
              : Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 10,
                    children: [
                      if (icon != null)
                        Icon(icon, size: 20, color: Neon.orchid),
                      Flexible(
                        child: Text(
                          label,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: Neon.orchid,
                          ),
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

/// A round glass button with an icon.
class RoundButton extends StatelessWidget {
  const RoundButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.size = 44,
    this.bright = false,
    this.selected = false,
  });

  final IconData icon;

  /// What the button does, for the tooltip and for screen readers.
  final String label;
  final VoidCallback? onPressed;
  final double size;
  final bool bright;
  final bool selected;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    excludeFromSemantics: true,
    child: Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onPressed,
      child: SizedBox.square(
        dimension: math.max(size, 48),
        child: Center(
          child: SizedBox.square(
            dimension: size,
            child: Glass(
              radius: size / 2,
              bright: bright,
              tint: bright
                  ? const [Color(0xCC2A1A78), Color(0xCC8A1F8C)]
                  : selected
                  ? const [Color(0x99E7A6F2), Color(0x99B08BFF)]
                  : const [Color(0x388B7BFF), Color(0x33B08BFF)],
              onTap: onPressed,
              child: Icon(
                icon,
                size: size * 0.46,
                color: onPressed == null ? Neon.muted : Neon.ink,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// The row at the top of a screen, with a way back.
class TopBar extends StatelessWidget {
  const TopBar({super.key, required this.title, this.actions = const []});

  final String title;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
    child: Row(
      spacing: 6,
      children: [
        RoundButton(
          icon: Icons.arrow_back_rounded,
          label: 'Back',
          onPressed: () => goBack(context),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
        ),
        ...actions,
      ],
    ),
  );
}

/// Lets a list melt into the dark at its ends instead of being cut off.
class FadedEdges extends StatelessWidget {
  const FadedEdges({
    super.key,
    this.top = 0,
    this.bottom = 26,
    required this.child,
  });

  final double top;
  final double bottom;
  final Widget child;

  @override
  Widget build(BuildContext context) => ShaderMask(
    blendMode: BlendMode.dstIn,
    shaderCallback: (area) => LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        if (top > 0) const Color(0x00FFFFFF),
        Colors.white,
        Colors.white,
        const Color(0x00FFFFFF),
      ],
      stops: [if (top > 0) 0, top / area.height, 1 - bottom / area.height, 1],
    ).createShader(area),
    child: child,
  );
}

/// Shows a short note above the place where people type.
void showNote(BuildContext context, String words) {
  final side = math.max(16.0, (MediaQuery.widthOf(context) - 560) / 2);
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(words),
        margin: EdgeInsets.fromLTRB(side, 0, side, 88),
      ),
    );
}
