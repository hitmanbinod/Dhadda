import 'package:flutter/material.dart';

import '../theme/app_icons.dart';
import '../theme/palette.dart';
import '../theme/tokens.g.dart';
import '../theme/tokens.dart';
import '../theme/top_bar_tokens.dart';
import '../theme/typography.dart';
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
///   trailing: SettingsAvatarButton(...),
///   controller: scrollController,
/// )
/// ```
///
/// The bar has no state of its own: [t] is derived from the scroll offset on
/// every frame (via the pinned header's [shrinkOffset]). Scrolling up the list
/// spends the first 56dp on the bar; scrolling back down returns the list to
/// its top before the bar grows again. [CollapsingTopBarHost] handles the snap
/// once the native drag/fling has settled.
class CollapsingTopBar extends StatelessWidget {
  const CollapsingTopBar({
    super.key,
    required this.title,
    required this.trailing,
    required this.controller,
    this.header,
    this.restEnd,
    this.end,
    this.titleScaleAtCollapsed = TopBarTokens.titleScaleAtCollapsed,
    this.selection,
  });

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

  /// Home's 3 dots. At rest they take the place of [end], which fades in over
  /// the second half of the collapse.
  final Widget? restEnd;

  /// What [restEnd] turns into: the avatar every other tab ends on.
  final Widget? end;

  /// Per-tab override for the collapsed title scale. Defaults to the shared
  /// token, so other tabs are unchanged.
  final double titleScaleAtCollapsed;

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
        end: end,
        titleScaleAtCollapsed: titleScaleAtCollapsed,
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
    required this.end,
    required this.titleScaleAtCollapsed,
    required this.selection,
  });

  final Widget title;
  final Widget trailing;
  final ScrollController controller;
  final Widget? header;
  final Widget? restEnd;
  final Widget? end;
  final double titleScaleAtCollapsed;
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
      title: title,
      trailing: trailing,
      header: header,
      restEnd: restEnd,
      end: end,
      titleScaleAtCollapsed: titleScaleAtCollapsed,
      selection: selection,
    );
  }
}

class _BarContent extends StatelessWidget {
  const _BarContent({
    required this.t,
    required this.title,
    required this.trailing,
    required this.header,
    required this.restEnd,
    required this.end,
    required this.titleScaleAtCollapsed,
    required this.selection,
  });

  final TopBarSelection? selection;
  final double t;
  final Widget title;
  final Widget trailing;
  final Widget? header;
  final Widget? restEnd;
  final Widget? end;
  final double titleScaleAtCollapsed;

  /// The actions: one row that never moves, so a button stays under the
  /// finger while the title glides up beside it.
  Widget _actions() {
    const inset = TopBarTokens.horizontalPadding - TopBarTokens.actionInset;
    const fadeEnd = DesignTokens.homeHeaderFadeEnd;
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [UpdateAction(besideTitle: header == null), trailing],
    );
    final rest = restEnd;
    if (rest == null) {
      return Padding(
        padding: const EdgeInsets.only(right: inset),
        child: actions,
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Transform.translate(
          offset: Offset(TopBarTokens.restShift * (1 - t), 0),
          child: actions,
        ),
        SizedBox(
          width: TopBarTokens.avatarGap + TopBarTokens.actionTap + inset,
          height: TopBarTokens.headerHeight,
          child: Stack(
            children: [
              Positioned(
                right: inset,
                child: _Fade(
                  opacity: (t - fadeEnd) / (1 - fadeEnd),
                  child: end!,
                ),
              ),
              Positioned(
                right: 0,
                child: _Fade(opacity: 1 - t / fadeEnd, child: rest),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final height = TopBarTokens.expandedHeight - TopBarTokens.collapseRange * t;
    final titleScale = 1 - (1 - titleScaleAtCollapsed) * t;

    // Cap the system font scale for the title only, so very large
    // accessibility fonts can never clip or overflow the bar.
    final cappedScale = MediaQuery.textScalerOf(context)
        .scale(1)
        .clamp(0.0, TopBarTokens.maxTitleFontScale);

    // As the bar collapses it turns into a translucent material over the
    // content scrolling beneath it, instead of drawing a hard divider.
    final content = SizedBox(
        height: height,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            if (header != null)
              Positioned(
                left: TopBarTokens.horizontalPadding,
                right: 0,
                top: TopBarTokens.actionsTop - TopBarTokens.headerRise * t,
                height: TopBarTokens.headerHeight,
                child: _Fade(
                  opacity: 1 - t / DesignTokens.homeHeaderFadeEnd,
                  child: header!,
                ),
              ),
            Positioned(
              left: TopBarTokens.horizontalPadding,
              right: TopBarTokens.horizontalPadding,
              bottom: TopBarTokens.titleBottomPadding,
              height: TopBarTokens.titleLineHeight,
              child: MediaQuery.withClampedTextScaling(
                minScaleFactor: cappedScale,
                maxScaleFactor: cappedScale,
                child: DefaultTextStyle(
                  style: AppType.largeTitle.inFont(context).copyWith(
                    fontSize: TopBarTokens.titleFontSize,
                    fontWeight: TopBarTokens.titleWeight,
                    letterSpacing: TopBarTokens.titleLetterSpacing,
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
              ),
            ),
            Positioned(
              right: 0,
              top: TopBarTokens.actionsTop,
              height: TopBarTokens.headerHeight,
              child: _actions(),
            ),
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
    const edge = TopBarTokens.horizontalPadding - TopBarTokens.actionInset;
    const bottom = TopBarTokens.titleBottomPadding;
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
                  scale: titleScaleAtCollapsed,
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
