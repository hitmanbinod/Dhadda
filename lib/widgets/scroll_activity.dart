import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../theme/tokens.dart';
import '../theme/tokens.g.dart';

/// Whether a list under a [ScrollActivityScope] is moving.
///
/// [moving] turns true the moment any vertical scrollable starts and turns
/// false only after every one has ended and the short grace period has
/// passed, so a chain of flings reads as one continuous scroll.
class ScrollMotion {
  final ValueNotifier<bool> moving = ValueNotifier<bool>(false);

  /// Set by the scope: holds the bars flat for a content animation that is
  /// not a scroll (Insights' period switch), then lets them settle as after a
  /// scroll. The blur re-renders every frame content moves under it, which is
  /// most of a frame's raster time on slower GPUs.
  void Function(Duration)? _hold;

  void hold(Duration duration) => _hold?.call(duration);
}

/// Tells the frosted bars (nav capsule, collapsing top bar) when their screen
/// is scrolling, so [GlassSurface] can swap the blur for a flat fill while
/// content moves under it.
///
/// Scoping: the scope listens to the scroll notifications that bubble up from
/// its subtree, so a scope around a tab reports that tab, and the shell's
/// scope (around the pages and the nav capsule) reports whichever tab is
/// open. A bar reads the nearest scope. No scope means the glass never swaps.
///
/// Counting: scrollables are tracked as a set, so nested vertical lists
/// (History's NestedScrollView) keep the state active until all have ended.
/// Horizontal scrollables (chip rows) are ignored: they sit inside the page
/// and would make the bars flicker without ever moving content under them.
class ScrollActivityScope extends StatefulWidget {
  const ScrollActivityScope({super.key, required this.child});

  final Widget child;

  /// The nearest scope's activity, or null outside any scope. Does not
  /// subscribe to [ScrollMotion.moving]; listen to that yourself.
  static ScrollMotion? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_ScrollActivityInherited>()
      ?.activity;

  /// How long after the last scroll ends before [ScrollMotion.moving]
  /// falls: zero under reduced motion.
  static Duration grace(BuildContext context) => Motion.of(
    context,
    Duration(milliseconds: DesignTokens.motionGlassGrace.round()),
  );

  @override
  State<ScrollActivityScope> createState() => _ScrollActivityScopeState();
}

/// Stands in for a scrollable that reports no context.
final Object _unknownScrollable = Object();

class _ScrollActivityScopeState extends State<ScrollActivityScope> {
  final ScrollMotion _activity = ScrollMotion();
  final Set<Object> _active = <Object>{};
  Timer? _graceTimer;
  Duration _grace = Duration.zero;
  bool _wanted = false;

  @override
  void initState() {
    super.initState();
    _activity._hold = _holdFor;
  }

  /// A content animation counts as one more active scrollable for
  /// [duration], so a real scroll during it keeps the bars flat too.
  void _holdFor(Duration duration) {
    final token = Object();
    _active.add(token);
    _graceTimer?.cancel();
    _graceTimer = null;
    _publish(true);
    Timer(duration, () {
      if (!mounted) return;
      _active.remove(token);
      if (_active.isEmpty) _scheduleSettle();
    });
  }

  void _scheduleSettle() {
    if (!_wanted || _graceTimer != null) return;
    if (_grace == Duration.zero) {
      _publish(false);
      return;
    }
    _graceTimer = Timer(_grace, () {
      _graceTimer = null;
      if (_active.isEmpty) _publish(false);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _grace = ScrollActivityScope.grace(context);
  }

  @override
  void dispose() {
    _graceTimer?.cancel();
    _activity.moving.dispose();
    super.dispose();
  }

  bool _onNotification(ScrollNotification n) {
    if (n.metrics.axis == Axis.horizontal) return false;
    final id = n.context ?? _unknownScrollable;
    if (n is ScrollStartNotification) {
      _active.add(id);
    } else if (n is ScrollEndNotification) {
      _active.remove(id);
    } else {
      return false;
    }
    // A scrollable removed mid-scroll never reports its end.
    _active.removeWhere((c) => c is BuildContext && !c.mounted);
    if (_active.isNotEmpty) {
      _graceTimer?.cancel();
      _graceTimer = null;
      _publish(true);
    } else {
      _scheduleSettle();
    }
    return false;
  }

  /// Notifications can arrive during layout (a scroll position settling after
  /// a size change); listeners must not rebuild then, so wait for the frame.
  void _publish(bool moving) {
    _wanted = moving;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) _activity.moving.value = _wanted;
      });
    } else {
      _activity.moving.value = moving;
    }
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: _onNotification,
      child: _ScrollActivityInherited(
        activity: _activity,
        child: widget.child,
      ),
    );
  }
}

class _ScrollActivityInherited extends InheritedWidget {
  const _ScrollActivityInherited({
    required this.activity,
    required super.child,
  });

  final ScrollMotion activity;

  @override
  bool updateShouldNotify(_ScrollActivityInherited old) =>
      activity != old.activity;
}
