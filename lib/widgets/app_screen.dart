import 'package:flutter/material.dart';

import '../theme/palette.dart';
import '../theme/top_bar_tokens.dart';
import 'collapsing_top_bar.dart';
import 'keyboard_builder.dart';
import 'page.dart' show tabScrollBottomPadding;

/// One scroll scaffold for the four main tabs (Home, History, Insights, Lent).
///
/// It owns the pinned [CollapsingTopBar], the clamping scroll physics, the
/// solid background and the bottom clearance for the floating nav/FAB. The
/// shell already supplies the safe area and the single floating bar; this
/// widget only reserves room for them, so the scroll extent is exactly the
/// height of the content the tab supplies — no invisible slack.
class AppScreen extends StatelessWidget {
  const AppScreen({
    super.key,
    required this.controller,
    required this.title,
    required this.trailing,
    this.header,
    required this.slivers,
    this.onRefresh,
    this.bottomPadding = true,
    this.titleScaleAtCollapsed,
    this.selection,
    this.settles = true,
  }) : body = null;

  /// Variant for tabs whose inner lists need [NestedScrollView] (History).
  const AppScreen.nested({
    super.key,
    required this.controller,
    required this.title,
    required this.trailing,
    this.header,
    required this.body,
  }) : slivers = null,
       onRefresh = null,
       bottomPadding = false,
       titleScaleAtCollapsed = null,
       selection = null,
       settles = true;

  final ScrollController controller;
  final Widget title;
  final Widget trailing;
  final Widget? header;
  final List<Widget>? slivers;
  final Widget? body;
  final Future<void> Function()? onRefresh;

  /// Set false when the last supplied sliver is a
  /// `SliverFillRemaining(hasScrollBody: false)`: it already ends at the
  /// viewport bottom, so adding clearance would create scroll space.
  final bool bottomPadding;

  /// Optional per-tab collapsed title scale (null keeps the shared token).
  final double? titleScaleAtCollapsed;

  /// The bar's selecting mode, for a tab whose list can be selected from.
  final TopBarSelection? selection;

  /// False for a tab whose first control settles by itself over the scroll
  /// that shrinks the title (`TuckSnap`), so the two never pull at once.
  final bool settles;

  /// Content can never be dragged out of view. Short tabs get no scroll
  /// extent at all; long tabs stop at their last item.
  static const ScrollPhysics physics = ClampingScrollPhysics();

  /// Bottom gap for the nav capsule, its margin, the gesture inset and a
  /// little breathing room above the last row. Shared by nested bodies that
  /// pad their own inner lists.
  static double bottomInset(BuildContext context) =>
      tabScrollBottomPadding(context);

  static Widget bottomSliver(BuildContext context) =>
      SliverToBoxAdapter(child: SizedBox(height: bottomInset(context)));

  Widget _bar() => CollapsingTopBar(
    title: title,
    trailing: trailing,
    header: header,
    controller: controller,
    selection: selection,
    titleScaleAtCollapsed:
        titleScaleAtCollapsed ?? TopBarTokens.titleScaleAtCollapsed,
  );

  @override
  Widget build(BuildContext context) {
    assert((slivers == null) != (body == null));

    late Widget view;
    if (slivers != null) {
      final scroll = CustomScrollView(
        controller: controller,
        physics: physics,
        slivers: [
          _bar(),
          ...slivers!,
          if (bottomPadding) bottomSliver(context),
          // The tabs do not resize for the keyboard, so the end of the list
          // gets the room the keyboard covers.
          if (bottomPadding)
            SliverToBoxAdapter(
              child: KeyboardSpacer(covered: bottomInset(context)),
            ),
        ],
      );
      view = onRefresh == null
          ? scroll
          : RefreshIndicator(onRefresh: onRefresh!, child: scroll);
    } else {
      view = NestedScrollView(
        controller: controller,
        physics: physics,
        headerSliverBuilder: (context, _) => [_bar()],
        body: body!,
      );
    }

    return ColoredBox(
      color: AppColors.of(context).background,
      child: CollapsingTopBarHost(
        controller: controller,
        range: settles
            ? CollapsingTopBarHost.rangeOf(hasHeader: header != null)
            : 0,
        child: view,
      ),
    );
  }
}
