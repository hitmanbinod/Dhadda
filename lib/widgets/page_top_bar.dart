import 'package:flutter/material.dart';

import '../theme/app_icons.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/top_bar_tokens.dart';
import '../theme/typography.dart';
import 'top_bar_action.dart';

/// The one header of every pushed page: status-bar padding, a 56dp bar, a
/// back button, a 20dp title (one line, optional 13dp subtitle), then
/// [actions]. Back and the last action are the same `TopBarAction`, and each
/// icon ends on the 20dp page edge, so the two sides mirror. A hairline fades in under the bar
/// once [scrollController] leaves 0. [FormScaffold] and every pushed page
/// (Settings, Group detail, QR cards, ...) use this widget, never a copy.
class PageTopBar extends StatefulWidget {
  final String title;
  final String? subtitle;
  final bool round;
  final Widget? _action;
  final List<Widget>? actions;
  final VoidCallback? onBack;
  final Key? backKey;

  /// Body scroll controller; the hairline shows while it is past 0.
  final ScrollController? scrollController;

  const PageTopBar({
    super.key,
    required this.title,
    this.subtitle,
    this.actions,
    this.onBack,
    this.backKey,
    this.scrollController,
  }) : round = false,
       _action = null;

  /// For a page that carries its own large title: back and the one [action]
  /// as matching 40dp circles, each ending on the 20dp page edge.
  const PageTopBar.round({
    super.key,
    Widget? action,
    this.onBack,
    this.backKey,
    this.scrollController,
  }) : title = '',
       subtitle = null,
       actions = null,
       _action = action,
       round = true;

  @override
  State<PageTopBar> createState() => _PageTopBarState();
}

class _PageTopBarState extends State<PageTopBar> {
  bool _scrolled = false;

  @override
  void initState() {
    super.initState();
    widget.scrollController?.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(PageTopBar old) {
    super.didUpdateWidget(old);
    if (old.scrollController != widget.scrollController) {
      old.scrollController?.removeListener(_onScroll);
      widget.scrollController?.addListener(_onScroll);
    }
  }

  @override
  void dispose() {
    widget.scrollController?.removeListener(_onScroll);
    super.dispose();
  }

  void _onScroll() {
    final c = widget.scrollController;
    final scrolled = c != null && c.hasClients && c.offset > 0;
    if (scrolled != _scrolled) setState(() => _scrolled = scrolled);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final subtitle = widget.subtitle;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Keep the back button and title clear of the status bar / cutout.
        Padding(
          padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
          child: SizedBox(
            height: DesignTokens.formAppBarHeight,
            child: Row(
              children: [
                if (widget.round) ...[
                  const SizedBox(
                    width: Spacing.screen - TopBarTokens.actionInset,
                  ),
                  TopBarAction(
                    key: widget.backKey,
                    icon: AppIcons.back,
                    tooltip: 'Back',
                    raised: true,
                    onPressed:
                        widget.onBack ?? () => Navigator.of(context).maybePop(),
                  ),
                  const Spacer(),
                  ?widget._action,
                  const SizedBox(
                    width: Spacing.screen - TopBarTokens.actionInset,
                  ),
                ] else ...[
                const SizedBox(width: TopBarTokens.iconEdge),
                TopBarAction(
                  key: widget.backKey,
                  icon: AppIcons.back,
                  tooltip: 'Back',
                  onPressed:
                      widget.onBack ?? () => Navigator.of(context).maybePop(),
                ),
                Expanded(
                  // The bar is a fixed 56dp: its text stops growing at 1.5x
                  // (1.2x with a subtitle) so the two lines always fit.
                  child: MediaQuery.withClampedTextScaling(
                    maxScaleFactor: subtitle == null ? 1.5 : 1.2,
                    child: Semantics(
                      header: true,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.title.copyWith(
                              fontSize: DesignTokens.formTitleSize,
                              color: colors.textPrimary,
                            ),
                          ),
                          if (subtitle != null)
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppType.caption.copyWith(
                                color: colors.textSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (widget.actions != null && widget.actions!.isNotEmpty) ...[
                  ...widget.actions!,
                  const SizedBox(width: TopBarTokens.iconEdge),
                ] else
                  const SizedBox(width: Spacing.screen),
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
      ],
    );
  }
}
