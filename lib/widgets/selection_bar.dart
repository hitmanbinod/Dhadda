import 'package:flutter/material.dart';

import '../theme/palette.dart';
import '../theme/tokens.g.dart';
import 'app_snack_bar.dart';
import 'floating_bottom_bar.dart';

/// One action of the [SelectionBar].
class SelectionBarAction {
  const SelectionBarAction({
    required this.key,
    required this.label,
    required this.icon,
    required this.onTap,
    this.color,
    this.disabledReason,
  });

  final Key key;
  final String label;

  /// The glyph at [DesignTokens.navIcon], in the given colour.
  final Widget Function(Color color) icon;
  final VoidCallback onTap;

  /// Primary text unless set.
  final Color? color;

  /// Set when the action cannot apply to what is selected: it is dimmed, and
  /// a tap says why.
  final String? disabledReason;
}

/// The floating bar while selecting: the tab bar's capsule with equal actions
/// in place of the tabs and the Add button.
class SelectionBar extends StatelessWidget {
  const SelectionBar({super.key, required this.actions});

  final List<SelectionBarAction> actions;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    Widget item(SelectionBarAction action) {
      final reason = action.disabledReason;
      return FloatingBarItem(
        inkKey: action.key,
        label: action.label,
        icon: action.icon,
        color: reason == null
            ? action.color ?? colors.textPrimary
            : colors.textPrimary.withValues(alpha: 0.35),
        enabled: reason == null,
        hint: reason,
        onTap: reason == null
            ? action.onTap
            : () => AppSnackBar.show(context, reason),
      );
    }

    return FloatingBarFrame(
      child: FloatingBarCapsule(
        child: Row(
          children: [
            for (final action in actions) Expanded(child: item(action)),
          ],
        ),
      ),
    );
  }
}
