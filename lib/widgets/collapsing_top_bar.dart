import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_icons.dart';
import '../theme/palette.dart';
import '../theme/tokens.g.dart';
import '../theme/tokens.dart';
import '../theme/top_bar_tokens.dart';
import '../theme/typography.dart';
import '../updates/update_controller.dart';
import 'scroll_activity.dart';
import 'top_bar_action.dart';
import 'update_action.dart';

/// The bar's selecting mode: close, "N selected" and Select all take the
/// place of the title and actions. On while [count] is above zero.
class TopBarSelection {
  const TopBarSelection({
    required this.changes,
    required this.count,
    required this.allSelected,
    required this.onClose,
    required this.onSelectAll,
  });

  /// Fires when [count] or [allSelected] may have changed.
  final Listenable changes;
  final int Function() count;
  final bool Function() allSelected;
  final VoidCallback onClose;
  final VoidCallback onSelectAll;
}

/// The one shared top bar for every top-level tab.
///
/// Usage (inside a [CustomScrollView] or a [NestedScrollView] header):
///
/// ```dart
/// CollapsingTopBar(
///   title: const TopBarTitle('History'),
///   trailing: AccountAvatarButton(...),
///   controller: scrollController,
/// )
/// ```
///
/// The bar has no state of its own: [t] is derived from the scroll offset on
/// every frame (via the pinned header's [shrinkOffset]). At rest the large
/// title stands low in the bar with the actions beside it; on Home they stand
/// beside the greeting, a row above the month. The first
/// [TopBarTokens.collapseRange] of scrolling go to the bar: title and actions
/// glide up together and the title gets smaller. [CollapsingTopBarHost] handles the snap once the native
/// drag/fling has settled.
class CollapsingTopBar extends StatelessWidget {
  const CollapsingTopBar({
    super.key,
    required this.title,
    required this.trailing,
    required this.controller,
    this.header,
    this.restEnd,
    this.scrolledEnd,
    this.smallTitle = false,
    this.selection,
  }) : assert((restEnd == null) == (scrolledEnd == null));

  /// Set by a tab whose list can be selected from.
  final TopBarSelection? selection;

  /// The title text content. Kept as a widget so a tab can supply its own
  /// tappable/rich label (Home's month picker) without a second API.
  final Widget title;

  /// The tab's existing trailing widget(s), unchanged.
  final Widget trailing;

  /// The scroll source that drives this bar.
  final ScrollController controller;

  /// Optional content in the space above the title, left of the actions. It
  /// rises and fades out by 50% collapse.
  final Widget? header;

  /// Home's last action at rest, the 3 dots. It is gone by 50% collapse, and
  /// [scrolledEnd] fades in over the second half, in the same place.
  final Widget? restEnd;

  /// The avatar [restEnd] turns into, as every other tab's bar ends on it.
  final Widget? scrolledEnd;

  /// Home's month: 28sp at rest instead of 38sp. Both end at 20sp.
  final bool smallTitle;

  /// The bar's surface, for tests and goldens.
  static const surfaceKey = ValueKey('collapsing-top-bar-surface');

  @override
  Widget build(BuildContext context) {
    return SliverPersistentHeader(
      pinned: true,
      floating: false,
      delegate: _CollapsingTopBarDelegate(
        title: title,
        trailing: trailing,
        controller: controller,
        header: header,
        restEnd: restEnd,
        scrolledEnd: scrolledEnd,
        smallTitle: smallTitle,
        selection: selection,
      ),
    );
  }
}

class _CollapsingTopBarDelegate extends SliverPersistentHeaderDelegate {
  _CollapsingTopBarDelegate({
    required this.title,
    required this.trailing,
    required this.controller,
    required this.header,
    required this.restEnd,
    required this.scrolledEnd,
    required this.smallTitle,
    required this.selection,
  });

  final Widget title;
  final Widget trailing;
  final ScrollController controller;
  final Widget? header;
  final Widget? restEnd;
  final Widget? scrolledEnd;
  final bool smallTitle;
  final TopBarSelection? selection;

  @override
  double get minExtent => TopBarTokens.collapsedHeight;

  @override
  double get maxExtent => TopBarTokens.expandedHeight;

  @override
  bool shouldRebuild(covariant _CollapsingTopBarDelegate oldDelegate) => true;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    // The only input is the tab's scroll offset. The pinned header reports the
    // same value as shrinkOffset; prefer the scroll source when it is attached
    // so the bar can never drift from the list it belongs to.
    final scrollOffset = controller.hasClients
        ? controller.offset
        : shrinkOffset;
    final t = (scrollOffset / TopBarTokens.collapseRange).clamp(0.0, 1.0);
    return _BarContent(
      t: t,
      // The sliver's own sum, not one from t: a rounding error less than the
      // room the list keeps for the bar is a layout error.
      height: math.max(minExtent, maxExtent - shrinkOffset),
      title: title,
      trailing: trailing,
      header: header,
      restEnd: restEnd,
      scrolledEnd: scrolledEnd,
      smallTitle: smallTitle,
      selection: selection,
    );
  }
}

class _BarContent extends StatelessWidget {
  const _BarContent({
    required this.t,
    required this.height,
    required this.title,
    required this.trailing,
    required this.header,
    required this.restEnd,
    required this.scrolledEnd,
    required this.smallTitle,
    required this.selection,
  });

  final TopBarSelection? selection;
  final double t;
  final double height;
  final Widget title;
  final Widget trailing;
  final Widget? header;
  final Widget? restEnd;
  final Widget? scrolledEnd;
  final bool smallTitle;

  double get _titleSize =>
      smallTitle ? TopBarTokens.smallTitleFontSize : TopBarTokens.titleFontSize;

  double get _titleScaleAtCollapsed =>
      TopBarTokens.titleFontSizeCollapsed / _titleSize;

  static double _lerp(double rest, double scrolled, double t) =>
      rest + (scrolled - rest) * t;

  /// The title row's distance from the bar's edge.
  double get _titleBottom => _lerp(
    TopBarTokens.titleBottomPadding,
    TopBarTokens.titleBottomPaddingCollapsed,
    t,
  );

  /// The actions, one row that ends on the 20dp card edge.
  Widget _actions() => Padding(
    padding: const EdgeInsets.only(
      right: TopBarTokens.horizontalPadding - TopBarTokens.actionInset,
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // The dots end on the 20dp edge themselves, with no room before them.
        // The others stand 48dp from them at rest and glide to their place
        // beside the avatar as it comes.
        Transform.translate(
          offset: Offset(
            restEnd == null
                ? 0
                : _lerp(
                    TopBarTokens.avatarGap + TopBarTokens.restEndShift,
                    0,
                    t,
                  ),
            0,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              UpdateAction(besideTitle: header == null),
              trailing,
            ],
          ),
        ),
        if (restEnd != null) _swappingEnd(),
      ],
    ),
  );

  /// Both ends keep one place in the row while the scroll swaps them.
  Widget _swappingEnd() {
    const fadeEnd = DesignTokens.homeHeaderFadeEnd;
    return Stack(
      alignment: Alignment.centerRight,
      children: [
        _Fade(opacity: (t - fadeEnd) / (1 - fadeEnd), child: scrolledEnd!),
        Padding(
          // The room the avatar keeps before it.
          padding: const EdgeInsets.only(left: TopBarTokens.avatarGap),
          child: Transform.translate(
            offset: const Offset(TopBarTokens.restEndShift, 0),
            child: _Fade(opacity: 1 - t / fadeEnd, child: restEnd!),
          ),
        ),
      ],
    );
  }

  /// Home's title comes to stand beside the actions as the bar collapses. A
  /// long month on a narrow phone shrinks to the room they leave.
  Widget _besideActions(Widget titleLine, double titleScale) =>
      ValueListenableBuilder(
        valueListenable: appUpdates.state,
        builder: (context, update, _) => LayoutBuilder(
          builder: (context, box) {
            final actions = TopBarTokens.homeActionsWidth(
              withUpdate: UpdateAction.shownFor(update),
            );
            final room = box.maxWidth - actions * t;
            return Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                // The title is laid out at full size and drawn smaller.
                constraints: BoxConstraints(
                  maxWidth: math.min(box.maxWidth, room / titleScale),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  // At rest it is never shrunk: the month keeps its 48dp to
                  // tap, and ends in an ellipsis if it must.
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: box.maxWidth),
                    child: titleLine,
                  ),
                ),
              ),
            );
          },
        ),
      );

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final titleScale = _lerp(1, _titleScaleAtCollapsed, t);

    // Cap the system font scale for the title only, so very large
    // accessibility fonts can never clip or overflow the bar.
    final cappedScale = MediaQuery.textScalerOf(context)
        .scale(1)
        .clamp(0.0, TopBarTokens.maxTitleFontScale);

    final titleLine = MediaQuery.withClampedTextScaling(
      minScaleFactor: cappedScale,
      maxScaleFactor: cappedScale,
      child: DefaultTextStyle(
        style: AppType.largeTitle.inFont(context).copyWith(
          fontSize: _titleSize,
          fontWeight: TopBarTokens.titleWeight,
          letterSpacing: smallTitle
              ? TopBarTokens.smallTitleLetterSpacing
              : TopBarTokens.titleLetterSpacing,
          height: TopBarTokens.titleLineHeightFactor,
          // Letters sit on the row's centre line in every font.
          leadingDistribution: TextLeadingDistribution.even,
          color: colors.textPrimary,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        child: Transform.scale(
          scale: titleScale,
          alignment: Alignment.centerLeft,
          child: Align(
            alignment: Alignment.centerLeft,
            widthFactor: 1,
            child: title,
          ),
        ),
      ),
    );

    final headerTop = _lerp(
      TopBarTokens.headerTop,
      TopBarTokens.headerTopCollapsed,
      t,
    );

    final content = SizedBox(
        height: height,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            if (header == null)
              // Title and actions share the row, so they glide as one.
              Positioned(
                left: TopBarTokens.horizontalPadding,
                right: 0,
                bottom: _titleBottom,
                height: TopBarTokens.titleLineHeight,
                child: Row(
                  children: [
                    // Beside the buttons a very large font shrinks to fit.
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Transform.translate(
                          offset: Offset(
                            _lerp(-TopBarTokens.titleOutdent, 0, t),
                            _lerp(TopBarTokens.titleDrop, 0, t),
                          ),
                          child: titleLine,
                        ),
                      ),
                    ),
                    _actions(),
                  ],
                ),
              )
            else ...[
              Positioned(
                left: TopBarTokens.horizontalPadding,
                right: 0,
                top: headerTop,
                height: TopBarTokens.headerHeight,
                child: _Fade(
                  opacity: 1 - t / DesignTokens.homeHeaderFadeEnd,
                  child: header!,
                ),
              ),
              Positioned(
                left: TopBarTokens.horizontalPadding,
                right: TopBarTokens.horizontalPadding,
                bottom: _titleBottom,
                height: TopBarTokens.titleLineHeight,
                child: _besideActions(titleLine, titleScale),
              ),
              Positioned(
                right: 0,
                top: headerTop,
                height: TopBarTokens.headerHeight,
                child: _actions(),
              ),
            ],
          ],
        ),
    );
    // Solid background at rest and while scrolling: nothing shows through,
    // no blur. Only the bottom navigation capsule is glass.
    return ClipRect(
      clipBehavior: t == 0 ? Clip.none : Clip.hardEdge,
      child: Stack(
        fit: StackFit.passthrough,
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: ColoredBox(
              key: CollapsingTopBar.surfaceKey,
              color: colors.background,
            ),
          ),
          // On its own layer: once collapsed it stands still, and the list
          // scrolling under it does not redraw it.
          RepaintBoundary(
            child: selection == null
                ? content
                : ListenableBuilder(
                    listenable: selection!.changes,
                    builder: (context, _) => selection!.count() == 0
                        ? content
                        : _selecting(context, selection!, height),
                  ),
          ),
        ],
      ),
    );
  }

  /// The selecting mode, on the title's row at the collapsed title size
  /// whether the bar is open or collapsed, so nothing moves under it.
  Widget _selecting(
    BuildContext context,
    TopBarSelection mode,
    double height,
  ) {
    final colors = AppColors.of(context);
    final count = mode.count();
    final all = mode.allSelected();
    final cappedScale = MediaQuery.textScalerOf(context)
        .scale(1)
        .clamp(0.0, TopBarTokens.maxTitleFontScale);
    // The close glyph ends on the 20dp edge, Select all mirrors it.
    const edge = TopBarTokens.iconEdge;
    final bottom = _titleBottom;
    return SizedBox(
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            // 16dp after the close glyph.
            left: edge + TopBarTokens.actionTap + Spacing.xs,
            right: edge + TopBarTokens.actionTap,
            bottom: bottom,
            height: TopBarTokens.titleLineHeight,
            child: MediaQuery.withClampedTextScaling(
              minScaleFactor: cappedScale,
              maxScaleFactor: cappedScale,
              child: Semantics(
                header: true,
                liveRegion: true,
                child: Transform.scale(
                  scale: _titleScaleAtCollapsed,
                  alignment: Alignment.centerLeft,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '$count selected',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.largeTitle.copyWith(
                        fontSize: TopBarTokens.titleFontSize,
                        fontWeight: TopBarTokens.titleWeight,
                        letterSpacing: TopBarTokens.titleLetterSpacing,
                        height: TopBarTokens.titleLineHeightFactor,
                        leadingDistribution: TextLeadingDistribution.even,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: edge,
            bottom: bottom,
            height: TopBarTokens.titleLineHeight,
            child: Center(
              child: TopBarAction(
                icon: AppIcons.close,
                tooltip: 'Close',
                onPressed: mode.onClose,
              ),
            ),
          ),
          Positioned(
            right: edge,
            bottom: bottom,
            height: TopBarTokens.titleLineHeight,
            child: Center(
              child: TopBarAction(
                icon: AppIcons.selectAll,
                tooltip: all ? 'Unselect all' : 'Select all',
                onPressed: mode.onSelectAll,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// [child] at [opacity], out of reach (but still laid out) once it is gone.
class _Fade extends StatelessWidget {
  const _Fade({required this.opacity, required this.child});

  final double opacity;
  final Widget child;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: opacity.clamp(0.0, 1.0),
    child: IgnorePointer(ignoring: opacity <= 0, child: child),
  );
}

/// Plain title text for tabs that do not need a custom label widget.
/// Styling comes entirely from [CollapsingTopBar].
class TopBarTitle extends StatelessWidget {
  const TopBarTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, maxLines: 1, overflow: TextOverflow.ellipsis);
}

/// Wraps a tab's scroll view so the shared bar snaps when scrolling settles.
///
/// Snap is native [ScrollController.animateTo] (or an instant jump for reduced
/// motion): the bar follows the scroll offset, so there is no second source of
/// truth. Starting a new drag cancels the animation through Flutter's normal
/// scroll-activity hand-off.
class CollapsingTopBarHost extends StatefulWidget {
  const CollapsingTopBarHost({
    super.key,
    required this.controller,
    required this.child,
  });

  final ScrollController controller;
  final Widget child;

  @override
  State<CollapsingTopBarHost> createState() => _CollapsingTopBarHostState();
}

class _CollapsingTopBarHostState extends State<CollapsingTopBarHost> {
  bool _snapScheduled = false;

  /// Where a collapse snap ends: the full collapse range, or the end of the
  /// list when the content is too short to collapse the bar fully. Snapping
  /// past the end would stop at the end, report another scroll end there and
  /// snap again every frame; the list then counts as scrolling forever and
  /// swallows every tap (seen on Ledger with one loan expanded).
  double get _collapsedOffset => widget.controller.position.maxScrollExtent
      .clamp(0.0, TopBarTokens.collapseRange);

  /// True when [offset] sits strictly inside the snap range.
  bool _between(double offset) =>
      offset > _tolerance && offset < _collapsedOffset - _tolerance;

  static const double _tolerance = 0.5;

  void _settle(BuildContext context) {
    if (!widget.controller.hasClients) return;
    if (!_between(widget.controller.offset)) return;
    if (_snapScheduled) return;
    _snapScheduled = true;
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    // ScrollEndNotification is dispatched from ScrollPosition.beginActivity,
    // before it installs the new (idle) activity. Animating in that callback
    // would be overwritten when beginActivity finishes, so defer to the next
    // frame. A new touch before then leaves scrolling active and cancels snap.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _snapScheduled = false;
      if (!mounted || !widget.controller.hasClients) return;
      // If the user touched again before this frame, a new scroll activity is
      // already running: drop the snap and let the finger win.
      if (widget.controller.position.isScrollingNotifier.value) return;
      final offset = widget.controller.offset;
      if (!_between(offset)) return;
      final target = offset >= TopBarTokens.snapThreshold
          ? _collapsedOffset
          : 0.0;
      if (reduceMotion) {
        widget.controller.jumpTo(target);
      } else {
        widget.controller.animateTo(
          target,
          duration: TopBarTokens.snapDuration,
          curve: TopBarTokens.snapCurve,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // The scope tells this tab's bar (and, through bubbling, the shell's nav
    // capsule) when the list is moving, so they can drop the blur.
    return ScrollActivityScope(
      child: NotificationListener<ScrollEndNotification>(
        onNotification: (_) {
          _settle(context);
          return false;
        },
        child: widget.child,
      ),
    );
  }
}
