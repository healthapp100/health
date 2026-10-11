import 'package:flutter/material.dart';

import 'theme/app_theme.dart';

/// One place for the product name, so renaming the app is a single edit here (plus the store
/// listings and the web title). "Healthcare Platform" is a working title.
const appName = 'Healthcare Platform';

/// The wordmark: serif name with a small turmeric stop, used on sign-in and the desktop sidebar.
class Wordmark extends StatelessWidget {
  final double size;
  const Wordmark({super.key, this.size = 22});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Semantics(
      header: true,
      label: appName,
      child: ExcludeSemantics(
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(text: appName.split(' ').first),
              TextSpan(text: '.', style: TextStyle(color: p.turmeric)),
            ],
          ),
          style: Theme.of(context).textTheme.titleLarge?.copyWith(fontSize: size, letterSpacing: -0.4),
        ),
      ),
    );
  }
}
