import 'package:flutter/material.dart';

import '../utils/theme.dart';

/// Night Owl logo (assets/images/owl_logo.png), optionally with the app name.
class OwlLogo extends StatelessWidget {
  final double size;
  final bool showTitle;
  const OwlLogo({super.key, this.size = 72, this.showTitle = false});

  @override
  Widget build(BuildContext context) {
    final mark = Image.asset(
      'assets/images/owl_logo.png',
      width: size,
      height: size,
      semanticLabel: 'Night Owl logo',
    );
    if (!showTitle) return mark;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      mark,
      const SizedBox(height: 16),
      Text('Night Owl',
          style: Theme.of(context)
              .textTheme
              .headlineMedium
              ?.copyWith(fontWeight: FontWeight.w800, letterSpacing: 0.5)),
      const SizedBox(height: 4),
      Text('No one walks home alone', style: TextStyle(color: AppColors.muted)),
    ]);
  }
}
