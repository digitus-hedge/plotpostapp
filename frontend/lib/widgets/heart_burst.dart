import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The heart that bursts out where a post is double-tapped to like it.
///
/// It pops in with a bounce and a slight tilt, a ring and small hearts fly
/// outward, then it floats up and fades away. It plays once and then calls
/// [onDone], so the card can remove it. Several can play at once (quick
/// double-taps).
class HeartBurst extends StatefulWidget {
  const HeartBurst({super.key, required this.onDone, this.size = 96});

  final VoidCallback onDone;

  /// The big heart's size. The burst spreads to about twice this.
  final double size;

  /// How much room the burst needs around its centre.
  static double extent(double size) => size * 2.6;

  @override
  State<HeartBurst> createState() => _HeartBurstState();
}

class _HeartBurstState extends State<HeartBurst>
    with SingleTickerProviderStateMixin {
  static const _red = Color(0xFFEF4444);
  static const _gradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFF7A93), Color(0xFFEF4444), Color(0xFFC81D4A)],
  );

  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  );

  // Each burst tilts and scatters a little differently.
  final math.Random _random = math.Random();
  late final double _tilt = (_random.nextDouble() - 0.5) * 0.5;
  late final List<_Particle> _particles = List.generate(9, (i) {
    final angle = (i / 9) * 2 * math.pi + _random.nextDouble() * 0.5;
    return _Particle(
      angle: angle,
      distance: 0.75 + _random.nextDouble() * 0.45,
      size: 0.14 + _random.nextDouble() * 0.1,
      heart: i.isEven,
      color: i % 3 == 0 ? Colors.white : _red,
    );
  });

  // The heart: pops in past full size, settles, then floats up and fades.
  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(begin: 0.0, end: 1.2)
          .chain(CurveTween(curve: Curves.easeOutBack)),
      weight: 30,
    ),
    TweenSequenceItem(
      tween: Tween(begin: 1.2, end: 0.95)
          .chain(CurveTween(curve: Curves.easeInOut)),
      weight: 12,
    ),
    TweenSequenceItem(
      tween: Tween(begin: 0.95, end: 1.0)
          .chain(CurveTween(curve: Curves.easeOut)),
      weight: 18,
    ),
    TweenSequenceItem(
      tween: Tween(begin: 1.0, end: 0.8)
          .chain(CurveTween(curve: Curves.easeIn)),
      weight: 40,
    ),
  ]).animate(_c);

  late final Animation<double> _rotate = Tween(begin: -0.35, end: _tilt)
      .chain(CurveTween(curve: const Interval(0, 0.4, curve: Curves.elasticOut)))
      .animate(_c);

  late final Animation<double> _rise = CurveTween(
    curve: const Interval(0.6, 1, curve: Curves.easeIn),
  ).animate(_c);

  late final Animation<double> _fade = Tween(begin: 1.0, end: 0.0)
      .chain(CurveTween(curve: const Interval(0.7, 1, curve: Curves.easeIn)))
      .animate(_c);

  // The ring and the small hearts.
  late final Animation<double> _spread = CurveTween(
    curve: const Interval(0.05, 0.6, curve: Curves.easeOutCubic),
  ).animate(_c);

  @override
  void initState() {
    super.initState();
    _c.forward().whenComplete(() {
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final extent = HeartBurst.extent(size);
    return IgnorePointer(
      child: SizedBox.square(
        dimension: extent,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final spread = _spread.value;
            final burstFade = (1 - spread).clamp(0.0, 1.0);
            return Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                // Ring spreading out.
                if (burstFade > 0)
                  CustomPaint(
                    size: Size.square(extent),
                    painter: _RingPainter(
                      radius: size * (0.35 + 0.75 * spread),
                      width: size * 0.12 * burstFade,
                      color: Colors.white.withValues(alpha: 0.75 * burstFade),
                    ),
                  ),
                // Small hearts and dots flying out.
                for (final p in _particles)
                  if (burstFade > 0)
                    Transform.translate(
                      offset: Offset(
                        math.cos(p.angle) * size * p.distance * spread,
                        math.sin(p.angle) * size * p.distance * spread,
                      ),
                      child: Opacity(
                        opacity: burstFade,
                        child: p.heart
                            ? Icon(
                                Icons.favorite_rounded,
                                size: size * p.size,
                                color: p.color,
                              )
                            : Container(
                                width: size * p.size * 0.6,
                                height: size * p.size * 0.6,
                                decoration: BoxDecoration(
                                  color: p.color,
                                  shape: BoxShape.circle,
                                ),
                              ),
                      ),
                    ),
                // The big heart.
                Transform.translate(
                  offset: Offset(0, -size * 0.55 * _rise.value),
                  child: Opacity(
                    opacity: _fade.value,
                    child: Transform.rotate(
                      angle: _rotate.value,
                      child: Transform.scale(
                        scale: _scale.value,
                        child: _heart(size),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  // A red heart with a soft glow and shadow, so it shows on any photo.
  Widget _heart(double size) => Stack(
    alignment: Alignment.center,
    children: [
      Icon(
        Icons.favorite_rounded,
        size: size,
        color: Colors.black.withValues(alpha: 0.001),
        shadows: [
          Shadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: size * 0.18,
            offset: Offset(0, size * 0.04),
          ),
          Shadow(
            color: _red.withValues(alpha: 0.6),
            blurRadius: size * 0.3,
          ),
        ],
      ),
      ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (bounds) => _gradient.createShader(bounds),
        child: Icon(Icons.favorite_rounded, size: size, color: Colors.white),
      ),
    ],
  );
}

class _Particle {
  const _Particle({
    required this.angle,
    required this.distance,
    required this.size,
    required this.heart,
    required this.color,
  });

  final double angle;
  final double distance; // how far it flies, times the heart's size
  final double size; // times the heart's size
  final bool heart; // a little heart, or a dot
  final Color color;
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.radius,
    required this.width,
    required this.color,
  });

  final double radius;
  final double width;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (width <= 0.2) return;
    canvas.drawCircle(
      size.center(Offset.zero),
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.radius != radius || old.width != width || old.color != color;
}
