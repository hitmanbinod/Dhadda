import 'package:flutter/material.dart';

import '../theme/app_spacing.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';

/// Shared paged-grid body used by the account icon and emoji pickers.
/// The only state is the visible page; every page keeps its 5-column grid.
class PickerPager extends StatefulWidget {
  const PickerPager({
    super.key,
    required this.pages,
    this.initialPage = 0,
    this.semanticLabel = 'Picker pages',
    this.cellSize = AppSpacing.pickerTile,
  });

  final List<Widget> pages;
  final int initialPage;
  final String semanticLabel;

  /// Cell side used to size the viewport. The form icon grid uses 48dp cells;
  /// every existing caller keeps the original 56dp viewport.
  final double cellSize;

  @override
  State<PickerPager> createState() => _PickerPagerState();
}

class _PickerPagerState extends State<PickerPager> {
  late final PageController _controller;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _page = widget.initialPage;
    _controller = PageController(initialPage: widget.initialPage);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final height =
        widget.cellSize * 2 + AppSpacing.pickerGap + AppSpacing.pageDotsHeight;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: height,
          child: Semantics(
            label:
                '${widget.semanticLabel}, page ${_page + 1} of '
                '${widget.pages.length}',
            child: PageView(
              controller: _controller,
              onPageChanged: (page) => setState(() => _page = page),
              children: widget.pages,
            ),
          ),
        ),
        SizedBox(height: AppSpacing.labelToValue),
        SizedBox(
          height: AppSpacing.labelToValue,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < widget.pages.length; i++)
                AnimatedContainer(
                  duration: Motion.of(context, Motion.base),
                  margin: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.labelToValue / 2,
                  ),
                  width: i == _page
                      ? AppSpacing.popupEdge
                      : AppSpacing.labelToValue,
                  height: AppSpacing.labelToValue,
                  decoration: BoxDecoration(
                    color: i == _page
                        ? colors.accent
                        : colors.textSecondary.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(
                      AppSpacing.labelToValue / 2,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
