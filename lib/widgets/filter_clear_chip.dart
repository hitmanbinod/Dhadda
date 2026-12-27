import 'package:flutter/material.dart';

import '../theme/app_icons.dart';
import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/typography.dart';
import 'app_filter_chip.dart';
import 'pill_track.dart';
import 'tab_carry.dart';

/// The first item of History's and Insights' filter pill row: a dark
/// "Clear · N" chip that resets every pill that differs from its default.
///
/// It is hidden while [count] is 0. It grows from zero width and fades in
/// (and the reverse) on the pill glide's 300 ms strong ease-in-out, so the
/// pills to its right glide with it; reduced motion skips the animation.
/// The trailing gap is part of the slot, so a hidden chip leaves no space.
class FilterClearChip extends StatefulWidget {
  const FilterClearChip({
    super.key,
    required this.count,
    required this.onClear,
  });

  /// Number of pills whose value differs from the default. 0 hides the chip.
  final int count;
  final VoidCallback onClear;

  @override
  State<FilterClearChip> createState() => _FilterClearChipState();
}

class _FilterClearChipState extends State<FilterClearChip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: PillTrack.slide,
    value: widget.count > 0 ? 1 : 0,
  );

  /// Last non-zero count, so the chip keeps its label while it leaves.
  late int _shown = widget.count;

  @override
  void didUpdateWidget(FilterClearChip old) {
    super.didUpdateWidget(old);
    if (widget.count > 0) _shown = widget.count;
    if ((widget.count > 0) != (old.count > 0)) {
      // Settled at once while History is prepared out of sight, so the pills
      // stand where a carried name will land.
      final reduce =
          TabCarry.arriving(context) ||
          (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
      final target = widget.count > 0 ? 1.0 : 0.0;
      if (reduce) {
        _ctrl.value = target;
      } else {
        _ctrl.animateTo(target, curve: PillTrack.curve);
      }
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final n = _shown;
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, child) {
        final t = _ctrl.value;
        if (t == 0) return const SizedBox.shrink();
        return ClipRect(
          child: Align(
            alignment: Alignment.centerLeft,
            widthFactor: t,
            heightFactor: 1,
            child: Opacity(opacity: t.clamp(0.0, 1.0), child: child),
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.only(right: AppFilterChip.gap),
        child: Semantics(
          button: true,
          label: 'Clear $n filters',
          excludeSemantics: true,
          onTap: widget.onClear,
          child: SizedBox(
            height: AppFilterChip.height,
            child: Material(
              color: colors.textPrimary,
              borderRadius: BorderRadius.circular(AppFilterChip.radius),
              child: InkWell(
                key: const Key('filter-clear-chip'),
                borderRadius: BorderRadius.circular(AppFilterChip.radius),
                onTap: () {
                  Haptics.selection();
                  widget.onClear();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppFilterChip.paddingX,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        AppIcons.close,
                        size: AppFilterChip.iconSize,
                        color: colors.background,
                      ),
                      const SizedBox(width: AppFilterChip.iconGap),
                      Text(
                        'Clear · $n',
                        maxLines: 1,
                        style: AppType.caption.copyWith(
                          fontSize: AppFilterChip.labelSize,
                          fontWeight: AppFilterChip.activeWeight,
                          color: colors.background,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
