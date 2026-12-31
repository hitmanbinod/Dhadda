import 'package:flutter/material.dart';

import '../models.dart';
import '../theme/app_icons.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'app_filter_chip.dart';
import 'segmented_tabs.dart';

/// How an entry was paid, in one 48dp line. Add and the bill sheet pick a
/// payment method with this.
///
/// The methods share one [SegmentedTabs] track, each with its glyph and name.
/// Where a name would be cut the glyphs go first, and if that is not enough
/// (many methods, long names, large text) the methods become a row of chips
/// that scrolls sideways.
class PaymentBar extends StatefulWidget {
  const PaymentBar({
    super.key,
    required this.accounts,
    required this.selectedId,
    required this.onSelected,
    this.label = 'Payment method',
    this.keyPrefix = 'add-account-',
    this.onSheet = false,
  });

  final List<Account> accounts;
  final String selectedId;
  final ValueChanged<Account> onSelected;

  /// What a screen reader calls the bar; nothing on screen names it.
  final String label;
  final String keyPrefix;
  final bool onSheet;

  @override
  State<PaymentBar> createState() => _PaymentBarState();
}

class _PaymentBarState extends State<PaymentBar> {
  static const double _glyphRoom =
      SegmentedTabs.iconSize + SegmentedTabs.iconGap;

  /// Least room around a name with its glyph, and around a name alone.
  static const double _roomWithGlyph = 10;
  static const double _roomAlone = 16;

  final _selectedChip = GlobalKey();

  @override
  void initState() {
    super.initState();
    _showSelected();
  }

  @override
  void didUpdateWidget(PaymentBar old) {
    super.didUpdateWidget(old);
    if (old.selectedId != widget.selectedId) _showSelected();
  }

  /// Brings the chosen chip into view, when the methods scroll.
  void _showSelected() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final chip = _selectedChip.currentContext;
      if (!mounted || chip == null) return;
      final row = Scrollable.maybeOf(chip, axis: Axis.horizontal);
      final box = chip.findRenderObject();
      // Only the row itself moves, never the form around it.
      if (row != null && box != null) {
        row.position.ensureVisible(box, alignment: 0.5);
      }
    });
  }

  double _widestName(BuildContext context) {
    var widest = 0.0;
    for (final a in widget.accounts) {
      final painter = TextPainter(
        text: TextSpan(
          text: a.name,
          style: AppType.caption
              .inFont(context)
              .copyWith(
                fontSize: DesignTokens.segmentedLabelSizeDense,
                fontWeight: FontWeight.w600,
              ),
        ),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      if (painter.width > widest) widest = painter.width;
      painter.dispose();
    }
    return widest;
  }

  @override
  Widget build(BuildContext context) {
    final accounts = widget.accounts;
    if (accounts.isEmpty) return const SizedBox.shrink();
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: widget.label,
      child: LayoutBuilder(
        builder: (context, box) {
          final cell =
              (box.maxWidth - DesignTokens.segmentedPadding * 2) /
              accounts.length;
          final name = _widestName(context);
          final glyphs = name + _glyphRoom + _roomWithGlyph <= cell;
          if (accounts.length < 2 || !glyphs && name + _roomAlone > cell) {
            return _chips();
          }
          return SegmentedTabs(
            labels: [for (final a in accounts) a.name],
            icons: glyphs
                ? [for (final a in accounts) renderPaymentIcon(a.type)]
                : null,
            segmentKeys: [
              for (final a in accounts) Key('${widget.keyPrefix}${a.id}'),
            ],
            dense: true,
            selectedIndex: accounts.indexWhere(
              (a) => a.id == widget.selectedId,
            ),
            onChanged: (i) => widget.onSelected(accounts[i]),
          );
        },
      ),
    );
  }

  Widget _chips() => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (final (i, a) in widget.accounts.indexed)
          Padding(
            key: a.id == widget.selectedId ? _selectedChip : null,
            padding: EdgeInsets.only(left: i == 0 ? 0 : AppFilterChip.gap),
            child: AppFilterChip(
              key: Key('${widget.keyPrefix}${a.id}'),
              label: a.name,
              leadingIcon: renderPaymentIcon(a.type),
              active: a.id == widget.selectedId,
              largeTarget: true,
              onCard: widget.onSheet,
              onTap: () => widget.onSelected(a),
            ),
          ),
      ],
    ),
  );
}
