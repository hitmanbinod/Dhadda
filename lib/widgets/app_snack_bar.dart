import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/app_icons.dart';
import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';

/// App snackbars, including the one delete-with-Undo prompt. Plain message
/// styling lives in the theme.
abstract final class AppSnackBar {
  /// How long Undo stays on offer.
  static const Duration undoWindow = Duration(seconds: 5);

  /// A message answering the last tap. It takes the place of whatever is
  /// showing, an Undo prompt included, so it never waits in a queue.
  static void show(
    BuildContext context,
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
    Duration? duration,
  }) => showOn(
    ScaffoldMessenger.maybeOf(context),
    message,
    actionLabel: actionLabel,
    onAction: onAction,
    duration: duration,
  );

  /// [show] for a messenger captured before an await.
  static void showOn(
    ScaffoldMessengerState? messenger,
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
    Duration? duration,
  }) {
    messenger
      ?..removeCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: duration ?? const Duration(seconds: 4),
          action: actionLabel == null
              ? null
              : SnackBarAction(label: actionLabel, onPressed: onAction ?? () {}),
        ),
      );
  }

  /// "Message" + Undo. Leaves after [undoWindow], or when swiped sideways or
  /// down. [onExpire] runs once it is gone without Undo, which is when any
  /// files belonging to the deleted record can go.
  ///
  /// Returns a callback that withdraws the prompt if it is still showing, for
  /// a screen whose Undo stops meaning anything when it closes.
  static VoidCallback undo(
    ScaffoldMessengerState messenger,
    String message, {
    required FutureOr<void> Function() onUndo,
    VoidCallback? onExpire,
    IconData icon = AppIcons.delete,
  }) {
    // The newest delete takes the place of the last one.
    messenger.removeCurrentSnackBar();
    var undone = false;
    var open = true;
    final swipeKey = UniqueKey();
    final controller = messenger.showSnackBar(
      SnackBar(
        // The card draws itself, so it can also slide away sideways.
        backgroundColor: Colors.transparent,
        elevation: 0,
        shape: const RoundedRectangleBorder(),
        padding: EdgeInsets.zero,
        duration: undoWindow,
        dismissDirection: DismissDirection.down,
        content: Dismissible(
          key: swipeKey,
          onDismissed: (_) => messenger.removeCurrentSnackBar(),
          child: _UndoCard(
            message: message,
            icon: icon,
            onUndo: () {
              if (undone) return;
              undone = true;
              Haptics.selection();
              messenger.hideCurrentSnackBar(
                reason: SnackBarClosedReason.action,
              );
              onUndo();
            },
          ),
        ),
      ),
    );
    controller.closed.whenComplete(() {
      open = false;
      if (!undone) onExpire?.call();
    });
    return () {
      if (open) messenger.removeCurrentSnackBar();
    };
  }
}

class _UndoCard extends StatelessWidget {
  final String message;
  final IconData icon;
  final VoidCallback onUndo;

  const _UndoCard({
    required this.message,
    required this.icon,
    required this.onUndo,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      key: const Key('undo-toast'),
      constraints: const BoxConstraints(minHeight: Sizes.minTap),
      padding: const EdgeInsets.only(left: Spacing.md, right: Spacing.xs),
      decoration: BoxDecoration(
        color: colors.surface2,
        borderRadius: BorderRadius.circular(Radii.field),
        border: Border.all(color: colors.cardBorder),
      ),
      child: Row(
        children: [
          Icon(
            icon,
            size: DesignTokens.formRowIcon,
            color: colors.textSecondary,
          ),
          const SizedBox(width: Spacing.sm),
          Expanded(
            child: Text(
              message,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.body.copyWith(
                fontSize: DesignTokens.formDetailLabelSize,
                color: colors.textPrimary,
              ),
            ),
          ),
          TextButton(
            key: const Key('undo-action'),
            onPressed: onUndo,
            style: TextButton.styleFrom(
              foregroundColor: colors.accent,
              minimumSize: const Size(Sizes.minTap, Sizes.minTap),
              textStyle: AppType.body.copyWith(fontWeight: FontWeight.w600),
            ),
            child: const Text('Undo'),
          ),
        ],
      ),
    );
  }
}

/// Lifts snackbars above chrome that sits over the bottom of a screen (the
/// floating nav bar, a pinned button). Wrap the screen's [Scaffold] in it.
class SnackBarInset extends StatelessWidget {
  /// Gap from the system inset to the bottom of the snackbar.
  final double bottom;
  final Widget child;

  const SnackBarInset({super.key, required this.bottom, required this.child});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        snackBarTheme: theme.snackBarTheme.copyWith(
          insetPadding:
              EdgeInsets.fromLTRB(Spacing.lg, 0, Spacing.lg, bottom),
        ),
      ),
      child: child,
    );
  }
}
