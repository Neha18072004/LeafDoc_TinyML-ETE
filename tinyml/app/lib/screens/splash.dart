// Animated splash: a leaf grows in, its veins draw themselves, "LeafDoc"
// fades in, and then the app opens out of the leaf as an expanding circle.
//
// The real app (child) is already built underneath from the start; the
// splash only controls how much of it is visible (a circular clip centred
// on the leaf). Total ≈ 2.2 s; skipped when the phone's "Reduce Motion"
// setting is on. Tap anywhere to skip.

import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart';

import '../theme.dart';

class SplashReveal extends StatefulWidget {
  const SplashReveal({super.key, required this.child, this.duration = const Duration(milliseconds: 2200)});
  final Widget child;
  final Duration duration;

  @override
  State<SplashReveal> createState() => _SplashRevealState();
}

class _SplashRevealState extends State<SplashReveal> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: widget.duration);
  bool _done = false;
  // Keeps the app's state when it moves out of the splash's Stack at the end.
  final _appKey = GlobalKey();
  Widget get _app => KeyedSubtree(key: _appKey, child: widget.child);

  // Timeline (fractions of the total duration)
  late final _grow = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.00, 0.32, curve: Curves.easeOutBack),
  );
  late final _veins = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.18, 0.52, curve: Curves.easeInOut),
  );
  late final _title = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.30, 0.55, curve: Curves.easeOut),
  );
  late final _reveal = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.62, 1.00, curve: Curves.easeInCubic),
  );

  @override
  void initState() {
    super.initState();
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed) setState(() => _done = true);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (MediaQuery.of(context).disableAnimations) {
        setState(() => _done = true); // accessibility: no animation
      } else {
        _c.forward();
      }
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_done) return _app;
    return LayoutBuilder(
      builder: (context, box) {
        const leafSize = 132.0;
        // Leaf centre, slightly above the middle of the screen.
        final center = Offset(box.maxWidth / 2, box.maxHeight * 0.42);
        // Radius that covers the whole screen from the leaf centre.
        final maxR = math.sqrt(
          math.pow(math.max(center.dx, box.maxWidth - center.dx), 2) +
              math.pow(math.max(center.dy, box.maxHeight - center.dy), 2),
        );

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _done = true), // impatient? tap to skip
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, _) {
              final r = _reveal.value * maxR;
              return Stack(
                children: [
                  // 1. Splash background with the leaf and the title.
                  Positioned.fill(
                    child: Material(
                      color: LeafColors.bg, // also gives the Text a proper default style
                      child: Opacity(
                        opacity: (1 - _reveal.value * 1.4).clamp(0.0, 1.0),
                        child: Stack(
                          children: [
                            Positioned(
                              left: center.dx - leafSize / 2,
                              top: center.dy - leafSize / 2,
                              width: leafSize,
                              height: leafSize,
                              child: Transform.rotate(
                                angle: (1 - _grow.value) * -0.6,
                                child: Transform.scale(
                                  scale: _grow.value * (1 + _reveal.value * 0.6),
                                  child: CustomPaint(painter: _LeafPainter(_veins.value)),
                                ),
                              ),
                            ),
                            Positioned(
                              left: 0,
                              right: 0,
                              top: center.dy + leafSize / 2 + 24,
                              child: Opacity(
                                opacity: _title.value,
                                child: Transform.translate(
                                  offset: Offset(0, 16 * (1 - _title.value)),
                                  child: Column(
                                    children: [
                                      Text(
                                        'LeafDoc',
                                        style: serif.copyWith(fontSize: 40, color: LeafColors.textPrimary),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        'On-device plant doctor',
                                        style: TextStyle(
                                          fontSize: 15,
                                          color: LeafColors.textSecondary,
                                          letterSpacing: 0.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  // 2. The app, visible only inside a circle growing out of the leaf.
                  if (r > 0)
                    Positioned.fill(
                      child: ClipPath(clipper: _CircleClipper(center, r), child: _app),
                    ),
                  // 3. A green ring on the edge of the opening circle.
                  if (r > 0 && _reveal.value < 1)
                    Positioned.fill(
                      child: IgnorePointer(child: CustomPaint(painter: _RingPainter(center, r, 1 - _reveal.value))),
                    ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

/// Draws a leaf: filled blade, then the midrib and side veins appear as
/// `veins` goes from 0 to 1 (drawn along their paths).
class _LeafPainter extends CustomPainter {
  _LeafPainter(this.veins);
  final double veins;

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    // Leaf pointing up-right, stem at the bottom-left.
    canvas.save();
    canvas.translate(w / 2, h / 2);
    canvas.rotate(-math.pi / 4);
    canvas.translate(-w / 2, -h / 2);

    final tip = Offset(w / 2, h * 0.02), base = Offset(w / 2, h * 0.86);
    final blade = Path()
      ..moveTo(base.dx, base.dy)
      ..cubicTo(w * 0.02, h * 0.70, w * 0.08, h * 0.22, tip.dx, tip.dy)
      ..cubicTo(w * 0.92, h * 0.22, w * 0.98, h * 0.70, base.dx, base.dy)
      ..close();

    canvas.drawPath(
      blade,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [LeafColors.leafLight, LeafColors.accent],
        ).createShader(Offset.zero & s),
    );

    // Stem
    canvas.drawLine(
      base,
      Offset(base.dx, h * 1.0),
      Paint()
        ..color = LeafColors.accent
        ..strokeWidth = w * 0.045
        ..strokeCap = StrokeCap.round,
    );

    // Veins, drawn progressively
    final vein = Paint()
      ..color = Colors.white.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final midrib = Path()
      ..moveTo(base.dx, base.dy - h * 0.02)
      ..lineTo(tip.dx, tip.dy + h * 0.10);
    _drawPartial(canvas, midrib, veins, vein..strokeWidth = w * 0.03);

    vein.strokeWidth = w * 0.02;
    for (var i = 0; i < 4; i++) {
      final y = h * (0.70 - i * 0.14);
      final len = w * (0.26 - i * 0.03);
      final start = (veins - 0.15 - i * 0.12) / 0.5; // side veins start one after another
      for (final dir in [-1.0, 1.0]) {
        final side = Path()
          ..moveTo(w / 2, y)
          ..quadraticBezierTo(w / 2 + dir * len * 0.5, y - h * 0.04, w / 2 + dir * len, y - h * 0.12);
        _drawPartial(canvas, side, start.clamp(0.0, 1.0), vein);
      }
    }
    canvas.restore();
  }

  void _drawPartial(Canvas canvas, Path path, double t, Paint paint) {
    if (t <= 0) return;
    for (final PathMetric m in path.computeMetrics()) {
      canvas.drawPath(m.extractPath(0, m.length * t), paint);
    }
  }

  @override
  bool shouldRepaint(_LeafPainter old) => old.veins != veins;
}

class _CircleClipper extends CustomClipper<Path> {
  _CircleClipper(this.center, this.radius);
  final Offset center;
  final double radius;
  @override
  Path getClip(Size size) => Path()..addOval(Rect.fromCircle(center: center, radius: radius));
  @override
  bool shouldReclip(_CircleClipper old) => old.radius != radius || old.center != center;
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.center, this.radius, this.opacity);
  final Offset center;
  final double radius;
  final double opacity;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = LeafColors.accent.withValues(alpha: opacity.clamp(0.0, 1.0))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.radius != radius || old.opacity != opacity;
}
