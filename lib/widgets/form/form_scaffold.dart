import 'package:flutter/material.dart';
import '../../theme/palette.dart';
import '../../theme/tokens.dart';
import '../../theme/typography.dart';
import '../keyboard_builder.dart';
import '../money_label.dart';
import '../page_top_bar.dart';
import 'calculator_keys.dart';
import 'pinned_save_bar.dart';

/// Shell for full-screen forms: a quiet 56 dp app bar, a scrolling body and
/// a pinned save bar. A hairline fades in under the bar once the body scrolls.
class FormScaffold extends StatefulWidget {
  final String title;

  /// What the form belongs to, such as a group's name.
  final String? subtitle;
  final Widget body;
  final List<Widget>? actions;
  final String saveLabel;
  final VoidCallback? onSave;
  final VoidCallback? onBack;
  final Key? saveBarKey;

  /// Optional caption rendered just above the pinned save button.
  final Widget? saveCaption;

  /// Why Save is greyed out. Shown above it, not above the keyboard.
  final String? saveHint;

  /// Runs on the round check, before it closes the keyboard: a form keeps
  /// what was typed but not added yet.
  final VoidCallback? onKeyboardDone;

  /// Hidden while a modal add/customise sheet is open over the form.
  final bool saveBarVisible;

  const FormScaffold({
    super.key,
    required this.title,
    this.subtitle,
    required this.body,
    required this.saveLabel,
    this.actions,
    this.onSave,
    this.onBack,
    this.saveBarKey,
    this.saveCaption,
    this.saveHint,
    this.onKeyboardDone,
    this.saveBarVisible = true,
  });

  @override
  State<FormScaffold> createState() => _FormScaffoldState();
}

class _FormScaffoldState extends State<FormScaffold> {
  final ScrollController _controller = ScrollController();
  late final CalculatorHost _calculator = CalculatorHost(
    onDone: () => widget.onKeyboardDone?.call(),
  );

  @override
  void dispose() {
    _controller.dispose();
    _calculator.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CalculatorScope(
      host: _calculator,
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageTopBar(
          title: widget.title,
          subtitle: widget.subtitle,
          actions: widget.actions,
          onBack: widget.onBack,
          scrollController: _controller,
        ),
        Expanded(
          child: SingleChildScrollView(
            controller: _controller,
            padding: const EdgeInsets.symmetric(horizontal: Spacing.screen),
            child: widget.body,
          ),
        ),
        if (widget.saveBarVisible)
          // While the keyboard is up the Save pill gives way to a done row:
          // the calculator keys and a round check while an amount box has
          // the focus, the check alone otherwise. The check never saves.
          ListenableBuilder(
            listenable: _calculator,
            builder: (context, _) => KeyboardBuilder<bool>(
              // The view's own inset: a Scaffold above strips it from
              // MediaQuery.
              select: (height) => height > 0,
              builder: (context, keyboardUp, _) => PinnedSaveBar(
                key: widget.saveBarKey,
                label: widget.saveLabel,
                onPressed: widget.onSave,
                caption:
                    widget.saveCaption ??
                    (keyboardUp || widget.saveHint == null
                        ? null
                        : MoneyLabel(
                            widget.saveHint!,
                            style: AppType.caption.copyWith(
                              color: AppColors.of(context).textSecondary,
                            ),
                          )),
                keyboardRow: keyboardUp
                    ? CalculatorKeys(
                        host: _calculator,
                        operators: _calculator.target != null,
                      )
                    : null,
              ),
            ),
          ),
      ],
      ),
    );
  }
}
