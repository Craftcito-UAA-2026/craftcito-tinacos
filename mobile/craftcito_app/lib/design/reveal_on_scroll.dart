import 'package:flutter/material.dart';
import 'reduced_motion.dart';

/// Animated widgets are constructed lazily by the catalog SliverList/SliverGrid.
/// Their first appearance occurs as they enter the visible viewport.
class RevealOnScroll extends StatelessWidget {
  const RevealOnScroll({
    super.key, required this.child, this.distance = 16,
    this.delay = Duration.zero,
  });
  final Widget child;
  final double distance;
  final Duration delay;

  @override
  Widget build(BuildContext context) {
    if (reduceCraftMotion(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
      builder: (context, progress, body) => Opacity(
        opacity: progress,
        child: Transform.translate(
          offset: Offset(0, (1 - progress) * distance),
          child: body,
        ),
      ),
      child: child,
    );
  }
}
