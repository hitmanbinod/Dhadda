import 'package:flutter/material.dart';

import '../theme/app_icons.dart';
import '../theme/tokens.dart';

/// Cross-fades a tile glyph into a check mark in the same place: same size,
/// same ink, no scale. Used for the "saved" moment on the Add screen.
class SavedCheckSwap extends StatelessWidget {
  const SavedCheckSwap({
    super.key,
    required this.checked,
    required this.size,
    required this.ink,
    required this.child,
  });

  final bool checked;
  final double size;
  final Color ink;

  /// The normal glyph.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final fade = Motion.of(context, Motion.fast);
    return Stack(
      alignment: Alignment.center,
      children: [
        AnimatedOpacity(
          opacity: checked ? 0 : 1,
          duration: fade,
          curve: Motion.ease,
          child: child,
        ),
        Positioned.fill(
          child: Center(
            child: AnimatedOpacity(
              opacity: checked ? 1 : 0,
              duration: fade,
              curve: Motion.ease,
              child: Icon(AppIcons.check, size: size, color: ink),
            ),
          ),
        ),
      ],
    );
  }
}
