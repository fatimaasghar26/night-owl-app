import 'package:flutter/material.dart';

/// Small reusable animations used across the app.
///
/// All of them respect the phone's "Remove animations" accessibility setting
/// (MediaQuery.disableAnimations): when it is on, content simply appears.

bool _animationsOff(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// Fades and slides its child up into place the first time it is shown.
/// [index] staggers a list: item 0 appears first, item 1 a moment later, etc.
class FadeSlideIn extends StatefulWidget {
  final Widget child;
  final int index;
  const FadeSlideIn({super.key, required this.child, this.index = 0});

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn>
    with SingleTickerProviderStateMixin, AutomaticKeepAliveClientMixin {
  // Stay alive when scrolled off-screen in a list, so the entrance animation
  // plays only once instead of again every time the item scrolls back in.
  @override
  bool get wantKeepAlive => true;

  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
  late final Animation<double> _curve = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);

  @override
  void initState() {
    super.initState();
    // Cap the delay so long lists don't keep the user waiting.
    final delay = Duration(milliseconds: 70 * widget.index.clamp(0, 8));
    Future.delayed(delay, () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_animationsOff(context)) return widget.child;
    return AnimatedBuilder(
      animation: _curve,
      child: widget.child,
      builder: (context, child) => Opacity(
        opacity: _curve.value,
        child: Transform.translate(offset: Offset(0, 24 * (1 - _curve.value)), child: child),
      ),
    );
  }
}

/// Wraps each widget of a list in [FadeSlideIn] with an increasing delay.
/// Widgets that have a key keep it on the wrapper, so an item keeps its own
/// animation state when items are added or removed above it.
List<Widget> staggered(List<Widget> children) => [
      for (var i = 0; i < children.length; i++)
        FadeSlideIn(key: children[i].key, index: i, child: children[i]),
    ];

/// A number that counts up from 0 to [value] (and animates to any new value).
class CountUpText extends StatelessWidget {
  final int value;
  final TextStyle? style;
  const CountUpText(this.value, {super.key, this.style});

  @override
  Widget build(BuildContext context) {
    if (_animationsOff(context)) return Text('$value', style: style);
    return TweenAnimationBuilder<int>(
      tween: IntTween(begin: 0, end: value),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => Text('$v', style: style),
    );
  }
}

/// Splash: the child gently fades in and grows to full size.
class SplashIn extends StatelessWidget {
  final Widget child;
  const SplashIn({super.key, required this.child});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutBack,
        child: child,
        builder: (context, t, child) => Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.scale(scale: 0.8 + 0.2 * t, child: child),
        ),
      );
}

/// Covers the screen with [color] and fades it away whenever [trigger]
/// changes. Used to soften the switch between light and dark themes.
class ThemeFade extends StatelessWidget {
  final Object trigger;
  final Color color;
  final Widget child;
  const ThemeFade({super.key, required this.trigger, required this.color, required this.child});

  @override
  Widget build(BuildContext context) => Stack(children: [
        child,
        if (!_animationsOff(context))
          Positioned.fill(
            child: IgnorePointer(
              child: TweenAnimationBuilder<double>(
                key: ValueKey(trigger),
                tween: Tween(begin: 1, end: 0),
                duration: const Duration(milliseconds: 450),
                curve: Curves.easeOut,
                builder: (context, v, _) =>
                    v == 0 ? const SizedBox.shrink() : ColoredBox(color: color.withValues(alpha: v)),
              ),
            ),
          ),
      ]);
}

/// "Radar" shown while looking for walking companions: rings ripple out from
/// a moon icon in the centre.
class RadarSearching extends StatefulWidget {
  final double size;
  final Color color;
  const RadarSearching({super.key, required this.color, this.size = 140});

  @override
  State<RadarSearching> createState() => _RadarSearchingState();
}

class _RadarSearchingState extends State<RadarSearching> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_animationsOff(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: widget.size,
        height: widget.size,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) => CustomPaint(
            painter: _RadarPainter(progress: _c.value, color: widget.color),
            child: Center(
              child: Container(
                width: widget.size * 0.34,
                height: widget.size * 0.34,
                decoration: BoxDecoration(shape: BoxShape.circle, color: widget.color),
                child: Icon(Icons.nights_stay, color: Colors.white, size: widget.size * 0.18),
              ),
            ),
          ),
        ),
      );
}

class _RadarPainter extends CustomPainter {
  final double progress;
  final Color color;
  _RadarPainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final maxR = size.shortestSide / 2;
    final minR = maxR * 0.17;
    // Three rings, evenly spaced in time, each growing and fading out.
    for (var i = 0; i < 3; i++) {
      final t = (progress + i / 3) % 1;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = color.withValues(alpha: (1 - t) * 0.6);
      canvas.drawCircle(centre, minR + (maxR - minR) * t, paint);
    }
  }

  @override
  bool shouldRepaint(_RadarPainter old) => old.progress != progress || old.color != color;
}

/// Shows a full-screen animated green tick with [title] and [message], then
/// closes itself after a couple of seconds (or when tapped).
Future<void> showSuccessCheck(BuildContext context,
    {required String title, required String message, required Color color}) {
  final navigator = Navigator.of(context);
  var closed = false;
  Future.delayed(const Duration(milliseconds: 2600), () {
    if (!closed && navigator.mounted) navigator.pop();
  });
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 250),
    pageBuilder: (context, _, _) => Center(
      child: Material(
        color: Colors.transparent,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          _AnimatedCheck(color: color),
          const SizedBox(height: 20),
          Text(title,
              style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 40),
            child: Text(message,
                textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 14)),
          ),
        ]),
      ),
    ),
    transitionBuilder: (context, a, _, child) => FadeTransition(opacity: a, child: child),
  ).whenComplete(() => closed = true);
}

class _AnimatedCheck extends StatelessWidget {
  final Color color;
  const _AnimatedCheck({required this.color});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Duration(milliseconds: _animationsOff(context) ? 1 : 900),
        builder: (context, t, _) {
          // First 40%: the circle pops in. Remaining 60%: the tick is drawn.
          final pop = Curves.elasticOut.transform((t / 0.4).clamp(0.0, 1.0));
          final draw = Curves.easeOut.transform(((t - 0.4) / 0.6).clamp(0.0, 1.0));
          return Transform.scale(
            scale: pop,
            child: Container(
              width: 110,
              height: 110,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color,
                boxShadow: [BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 24, spreadRadius: 4)],
              ),
              child: CustomPaint(painter: _CheckPainter(draw)),
            ),
          );
        },
      );
}

class _CheckPainter extends CustomPainter {
  final double progress;
  _CheckPainter(this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final path = Path()
      ..moveTo(size.width * 0.28, size.height * 0.52)
      ..lineTo(size.width * 0.44, size.height * 0.67)
      ..lineTo(size.width * 0.73, size.height * 0.37);
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    // Draw only the first [progress] part of the tick's length.
    for (final metric in path.computeMetrics()) {
      canvas.drawPath(metric.extractPath(0, metric.length * progress), paint);
    }
  }

  @override
  bool shouldRepaint(_CheckPainter old) => old.progress != progress;
}
