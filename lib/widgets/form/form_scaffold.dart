import 'package:flutter/material.dart';
import '../../theme/app_icons.dart';

import '../../theme/palette.dart';
import '../../theme/tokens.dart';
import '../../theme/tokens.g.dart';
import '../../theme/top_bar_tokens.dart';
import '../../theme/typography.dart';
import '../keyboard_builder.dart';
import 'calculator_keys.dart';
import 'pinned_save_bar.dart';

/// Shell for full-screen forms: a quiet 56 dp app bar, a scrolling body and
/// a pinned save bar. A hairline fades in under the bar once the body scrolls.
class FormScaffold extends StatefulWidget {
  final String title;
  final Widget body;
  final List<Widget>? actions;
  final String saveLabel;
  final VoidCallback? onSave;
  final VoidCallback? onBack;
  final Key? saveBarKey;

  /// Optional caption rendered just above the pinned save button.
  final Widget? saveCaption;

  /// Hidden while a modal add/customise sheet is open over the form.
  final bool saveBarVisible;

  const FormScaffold({
    super.key,
    required this.title,
    required this.body,
    required this.saveLabel,
    this.actions,
    this.onSave,
    this.onBack,
    this.saveBarKey,
    this.saveCaption,
    this.saveBarVisible = true,
  });

  @override
  State<FormScaffold> createState() => _FormScaffoldState();
}

class _FormScaffoldState extends State<FormScaffold> {
  final ScrollController _controller = ScrollController();
  final CalculatorHost _calculator = CalculatorHost();
  bool _scrolled = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onScroll);
  }

  @override
  void dispose() {
    _controller.removeListener(_onScroll);
    _controller.dispose();
    _calculator.dispose();
    super.dispose();
  }

  void _onScroll() {
    final scrolled = _controller.offset > 0;
    if (scrolled != _scrolled) setState(() => _scrolled = scrolled);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return CalculatorScope(
      host: _calculator,
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Keep the back button and title clear of the status bar / cutout.
        Padding(
          padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
          child: SizedBox(
            height: DesignTokens.formAppBarHeight,
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Back',
                  onPressed: widget.onBack ?? () => Navigator.of(context).pop(),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: DesignTokens.formBackTap,
                    minHeight: DesignTokens.formBackTap,
                  ),
                  icon: Icon(
                    AppIcons.back,
                    size: DesignTokens.navIcon,
                    color: colors.textPrimary,
                  ),
                ),
                Expanded(
                  child: Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.title.copyWith(
                      fontSize: DesignTokens.formTitleSize,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
                if (widget.actions != null) ...[
                  ...widget.actions!,
                  // The last action's circle ends on the 20dp page edge,
                  // like the tabs' headers.
                  const SizedBox(
                    width: Spacing.screen - TopBarTokens.actionInset,
                  ),
                ],
              ],
            ),
          ),
        ),
        AnimatedOpacity(
          opacity: _scrolled ? 1 : 0,
          duration: Motion.of(context, Motion.fast),
          child: Container(height: 1, color: colors.hairline),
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
                caption: widget.saveCaption,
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
