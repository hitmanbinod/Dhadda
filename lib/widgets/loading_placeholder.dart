import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/app_spacing.dart';
import '../theme/palette.dart';
import '../theme/shape.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/top_bar_tokens.dart';

/// One quiet block of a loading placeholder, in the palette's track role.
class LoadingBlock extends StatelessWidget {
  const LoadingBlock({
    super.key,
    this.width,
    required this.height,
    this.radius = Radii.card,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: AppColors.of(context).track,
        borderRadius: AppShape.of(context).cornerRadius(radius),
      ),
    );
  }
}

/// The quiet frame of a tab's loading placeholder (History, Insights): the
/// header row and the large title as blocks, then [children], on the same
/// 20dp edges as the real screen.
class LoadingScreenFrame extends StatelessWidget {
  const LoadingScreenFrame({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        Spacing.screen,
        top +
            AppSpacing.headerTop +
            AppSpacing.header +
            AppSpacing.headerToTitle,
        Spacing.screen,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [const LoadingTitle(width: 128, avatar: true), ...children],
      ),
    );
  }
}

/// The large title's row as a block, as tall as in the open bar, so what
/// follows it does not move when the page arrives.
class LoadingTitle extends StatelessWidget {
  const LoadingTitle({super.key, required this.width, this.avatar = false});

  final double width;

  /// The avatar at the row's end, where every tab but Home has it.
  final bool avatar;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: TopBarTokens.titleBottomPadding),
    child: SizedBox(
      height: TopBarTokens.titleLineHeight,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          LoadingBlock(width: width, height: 32, radius: Radii.icon),
          if (avatar)
            const LoadingBlock(
              width: DesignTokens.homeAvatar,
              height: DesignTokens.homeAvatar,
              radius: Radii.chip,
            ),
        ],
      ),
    ),
  );
}

/// Pulses [child]'s opacity 1 to the low value and back (ease-in-out, one
/// beat per pulse duration). Static under reduced motion.
class LoadingPulse extends StatefulWidget {
  const LoadingPulse({super.key, required this.child});

  final Widget child;

  @override
  State<LoadingPulse> createState() => _LoadingPulseState();
}

class _LoadingPulseState extends State<LoadingPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: DesignTokens.motionLoadPulse.round()),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final low = DesignTokens.motionLoadPulseLow;
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        final t = _c.value;
        final wave = Curves.easeInOut.transform(t < 0.5 ? t * 2 : 2 - t * 2);
        return Opacity(opacity: 1 - (1 - low) * wave, child: child);
      },
    );
  }
}

/// Shows [placeholder] only if loading lasts past the delay (200 ms), shows
/// [builder]'s content as soon as loading ends, and fades that content in
/// (150 ms) only when the placeholder was actually on screen. If it never
/// appeared there is no fade: the content just shows. Reduced motion: no
/// pulse inside the placeholder and no fade.
///
/// The content stays in the same place in the tree, so its state survives.
class LoadingGate extends StatefulWidget {
  const LoadingGate({
    super.key,
    required this.loading,
    required this.placeholder,
    required this.builder,
  });

  final bool loading;
  final WidgetBuilder placeholder;
  final WidgetBuilder builder;

  @override
  State<LoadingGate> createState() => _LoadingGateState();
}

class _LoadingGateState extends State<LoadingGate>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fade = AnimationController(
    vsync: this,
    value: 1,
    duration: Duration(milliseconds: DesignTokens.motionLoadFade.round()),
  );
  Timer? _delay;
  bool _showing = false;

  @override
  void initState() {
    super.initState();
    if (widget.loading) _armDelay();
  }

  void _armDelay() {
    _delay?.cancel();
    _delay = Timer(
      Duration(milliseconds: DesignTokens.motionLoadDelay.round()),
      () {
        if (mounted && widget.loading) setState(() => _showing = true);
      },
    );
  }

  @override
  void didUpdateWidget(LoadingGate old) {
    super.didUpdateWidget(old);
    if (!old.loading && widget.loading) {
      _showing = false;
      _armDelay();
    } else if (old.loading && !widget.loading) {
      _delay?.cancel();
      final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
      if (_showing && !reduce) _fade.forward(from: 0);
      _showing = false;
    }
  }

  @override
  void dispose() {
    _delay?.cancel();
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.loading) {
      return _showing
          ? LoadingPulse(child: widget.placeholder(context))
          : const SizedBox.expand();
    }
    return FadeTransition(opacity: _fade, child: widget.builder(context));
  }
}
