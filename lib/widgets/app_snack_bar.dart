import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/app_icons.dart';
import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/shape.dart';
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

  /// A message with an icon and one thing to do about it.
  static void action(
    ScaffoldMessengerState? messenger,
    String message, {
    required IconData icon,
    required String actionLabel,
    required VoidCallback onAction,
  }) {
    if (messenger == null) return;
    messenger.removeCurrentSnackBar();
    _showCard(
      messenger,
      message,
      icon: icon,
      actionLabel: actionLabel,
      onAction: onAction,
      toastKey: const Key('action-toast'),
      actionKey: const Key('toast-action'),
      // Said in full: there is nothing else to read it from.
      maxLines: 3,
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
    int maxLines = 1,
  }) {
    // The newest delete takes the place of the last one.
    messenger.removeCurrentSnackBar();
    var undone = false;
    var open = true;
    final controller = _showCard(
      messenger,
      message,
      icon: icon,
      actionLabel: 'Undo',
      onAction: () {
        undone = true;
        onUndo();
      },
      toastKey: const Key('undo-toast'),
      actionKey: const Key('undo-action'),
      maxLines: maxLines,
    );
    controller.closed.whenComplete(() {
      open = false;
      if (!undone) onExpire?.call();
    });
    return () {
      if (open) messenger.removeCurrentSnackBar();
    };
  }

  static ScaffoldFeatureController<SnackBar, SnackBarClosedReason> _showCard(
    ScaffoldMessengerState messenger,
    String message, {
    required IconData icon,
    required String actionLabel,
    required VoidCallback onAction,
    required Key toastKey,
    required Key actionKey,
    int maxLines = 1,
  }) {
    var used = false;
    final swipeKey = UniqueKey();
    return messenger.showSnackBar(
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
          child: _ActionCard(
            key: toastKey,
            message: message,
            icon: icon,
            actionLabel: actionLabel,
            actionKey: actionKey,
            maxLines: maxLines,
            onAction: () {
              if (used) return;
              used = true;
              Haptics.selection();
              messenger.hideCurrentSnackBar(
                reason: SnackBarClosedReason.action,
              );
              onAction();
            },
          ),
        ),
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  final String message;
  final IconData icon;
  final String actionLabel;
  final Key actionKey;
  final int maxLines;
  final VoidCallback onAction;

  const _ActionCard({
    super.key,
    required this.message,
    required this.icon,
    required this.actionLabel,
    required this.actionKey,
    required this.maxLines,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: Sizes.minTap),
      padding: const EdgeInsets.only(left: Spacing.md, right: Spacing.xs),
      decoration: BoxDecoration(
        color: colors.surface2,
        borderRadius: AppShape.of(context).cornerRadius(Radii.field),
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
              maxLines: maxLines,
              overflow: TextOverflow.ellipsis,
              style: AppType.body.copyWith(
                fontSize: DesignTokens.formDetailLabelSize,
                color: colors.textPrimary,
              ),
            ),
          ),
          TextButton(
            key: actionKey,
            onPressed: onAction,
            style: TextButton.styleFrom(
              foregroundColor: colors.accent,
              minimumSize: const Size(Sizes.minTap, Sizes.minTap),
              textStyle: AppType.body.inFont(context).copyWith(fontWeight: FontWeight.w600),
            ),
            child: Text(actionLabel),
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
