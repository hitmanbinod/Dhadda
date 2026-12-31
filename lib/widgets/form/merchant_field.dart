import 'package:flutter/material.dart';

import '../../theme/app_icons.dart';

import '../../merchants.dart';
import '../../store.dart';
import '../../theme/palette.dart';
import '../../theme/tokens.dart';
import '../../theme/tokens.g.dart';
import '../../theme/typography.dart';

/// Optional merchant section for expenses. The 56dp input row uses the same
/// 16dp padding, 20dp glyph and 12dp gap as the Note row. While it is empty,
/// as many recent merchants as fit wait at the end of the line, so the card
/// keeps its height; suggestions sit below. All data is
/// local and offline; nothing here touches sync or storage keys.
class MerchantField extends StatefulWidget {
  final ExpenseStore store;
  final String? initial;
  final ValueChanged<String> onChanged;

  /// Leading glyph, tinted by the host when a name is confirmed.
  final IconData icon;
  final Color? iconColor;

  /// Confirms a typed/picked name in the merchant store and returns the
  /// canonical spelling (an existing name is reused case-insensitively).
  final Future<String?> Function(String value)? onConfirm;

  final ValueChanged<bool>? onSelectedChanged;

  const MerchantField({
    super.key,
    required this.store,
    required this.onChanged,
    this.icon = AppIcons.merchant,
    this.iconColor,
    this.initial,
    this.onConfirm,
    this.onSelectedChanged,
  });

  @override
  State<MerchantField> createState() => _MerchantFieldState();
}

class _MerchantFieldState extends State<MerchantField> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  late bool _confirmed;

  @override
  void initState() {
    super.initState();
    _controller.text = widget.initial ?? '';
    _confirmed = _controller.text.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _set(String value) {
    _controller
      ..text = value
      ..selection = TextSelection.collapsed(offset: value.length);
    setState(() => _confirmed = false);
    widget.onSelectedChanged?.call(false);
    widget.onChanged(value.trim());
  }

  Future<void> _commit(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      _set('');
      return;
    }
    final resolved = await widget.onConfirm?.call(trimmed);
    final canonical = resolved == null || resolved.isEmpty ? trimmed : resolved;
    if (!mounted) return;
    _focus.unfocus();
    _controller
      ..text = canonical
      ..selection = TextSelection.collapsed(offset: canonical.length);
    setState(() => _confirmed = true);
    widget.onSelectedChanged?.call(true);
    widget.onChanged(canonical);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final query = _controller.text.trim();
    final recents = query.isEmpty
        ? widget.store.recentMerchants
        : const <Merchant>[];
    // Large text leaves no room beside the field: the recents go below it.
    final inline = MediaQuery.textScalerOf(context).scale(1) <= 1.3;
    final matches = !_confirmed && query.isNotEmpty
        ? widget.store.merchantSuggestions(query)
        : const <Merchant>[];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: DesignTokens.formRowHeight,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: DesignTokens.formRowHeight,
                  child: Center(
                    child: Icon(
                      widget.icon,
                      size: DesignTokens.formRowIcon,
                      color: widget.iconColor ?? colors.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: DesignTokens.formRowGap),
                Expanded(
                  child: SizedBox(
                    height: DesignTokens.formRowHeight,
                    child: LayoutBuilder(
                      builder: (context, box) => Row(
                        children: [
                          Expanded(
                            child: TextField(
                              key: const Key('merchant-field'),
                              controller: _controller,
                              focusNode: _focus,
                              onChanged: (value) {
                                setState(() => _confirmed = false);
                                widget.onSelectedChanged?.call(false);
                                widget.onChanged(value.trim());
                              },
                              onSubmitted: _commit,
                              // Fills the 56dp row so the whole row is the target.
                              expands: true,
                              maxLines: null,
                              textAlignVertical: TextAlignVertical.center,
                              textInputAction: TextInputAction.done,
                              textCapitalization: TextCapitalization.words,
                              cursorColor: colors.accent,
                              style: AppType.body.copyWith(
                                fontSize: DesignTokens.formDetailLabelSize,
                              ),
                              decoration: InputDecoration(
                                hintText: 'Merchant',
                                hintStyle: AppType.body.copyWith(
                                  fontSize: DesignTokens.formDetailLabelSize,
                                  color: colors.textSecondary,
                                ),
                                filled: false,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                isDense: true,
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                          ),
                          if (_controller.text.isNotEmpty)
                            IconButton(
                              key: const Key('merchant-clear'),
                              tooltip: 'Clear',
                              onPressed: () => _set(''),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: DesignTokens.formReceiptTap,
                                minHeight: DesignTokens.formReceiptTap,
                              ),
                              icon: Icon(
                                AppIcons.close,
                                size: DesignTokens.formRowIcon - 2,
                                color: colors.textSecondary,
                              ),
                            ),
                          if (inline)
                            for (final m in _fitting(
                              context,
                              recents,
                              box.maxWidth,
                            ))
                              _inlineRecent(colors, m),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (!inline && recents.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(
                top: Spacing.xs,
                bottom: Spacing.xs,
              ),
              child: SizedBox(
                height: DesignTokens.formMerchantPillHeight,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: recents.length,
                  separatorBuilder: (_, _) => const SizedBox(width: Spacing.sm),
                  itemBuilder: (context, i) {
                    final m = recents[i];
                    return _pill(colors, m.name, () => _commit(m.name));
                  },
                ),
              ),
            ),
          if (!_confirmed && query.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: Spacing.xs),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final m in matches) ...[
                    _suggestion(colors, m.name, query, () => _commit(m.name)),
                    Divider(
                      height: DesignTokens.formDividerWidth,
                      thickness: DesignTokens.formDividerWidth,
                      color: colors.hairline,
                    ),
                  ],
                  _addRow(colors, query),
                ],
              ),
            ),
        ],
      ),
    );
  }

  static double _textWidth(
    BuildContext context,
    String text,
    TextStyle style,
    double size,
  ) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: style.inFont(context).copyWith(fontSize: size),
      ),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width.ceilToDouble();
  }

  /// The most recent merchants whose whole names fit beside "Merchant".
  List<Merchant> _fitting(
    BuildContext context,
    List<Merchant> recents,
    double width,
  ) {
    if (recents.isEmpty) return const [];
    var left =
        width -
        _textWidth(
          context,
          'Merchant',
          AppType.body,
          DesignTokens.formDetailLabelSize,
        ) -
        Spacing.md;
    final out = <Merchant>[];
    for (final m in recents) {
      left -=
          Spacing.sm +
          Spacing.md * 2 +
          _textWidth(
            context,
            m.name,
            AppType.caption,
            DesignTokens.formAmountCaptionSize,
          );
      if (left < 0) break;
      out.add(m);
    }
    return out;
  }

  /// A recent merchant on the field's own line: a pill whose tap area is as
  /// tall as the row.
  Widget _inlineRecent(AppColors colors, Merchant m) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    excludeFromSemantics: true,
    onTap: () => _commit(m.name),
    child: SizedBox(
      height: DesignTokens.formRowHeight,
      child: Padding(
        padding: const EdgeInsets.only(left: Spacing.sm),
        child: Center(
          child: SizedBox(
            height: DesignTokens.formMerchantPillHeight,
            child: _pill(colors, m.name, () => _commit(m.name)),
          ),
        ),
      ),
    ),
  );

  Widget _pill(AppColors colors, String label, VoidCallback onTap) {
    return Material(
      color: colors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(
          DesignTokens.formMerchantPillHeight / 2,
        ),
        side: BorderSide(width: 1, color: colors.cardBorder),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(
          DesignTokens.formMerchantPillHeight / 2,
        ),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Spacing.md),
          child: Center(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.caption.copyWith(
                fontSize: DesignTokens.formAmountCaptionSize,
                color: colors.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _suggestion(
    AppColors colors,
    String label,
    String query,
    VoidCallback onTap,
  ) {
    final base = AppType.body
        .inFont(context)
        .copyWith(
          fontSize: DesignTokens.formDetailLabelSize,
          color: colors.textPrimary,
        );
    final lower = label.toLowerCase();
    final at = lower.indexOf(query.toLowerCase());
    final spans = <TextSpan>[];
    if (at < 0) {
      spans.add(TextSpan(text: label, style: base));
    } else {
      if (at > 0)
        spans.add(TextSpan(text: label.substring(0, at), style: base));
      spans.add(
        TextSpan(
          text: label.substring(at, at + query.length),
          style: base.copyWith(fontWeight: FontWeight.w700),
        ),
      );
      if (at + query.length < label.length) {
        spans.add(
          TextSpan(text: label.substring(at + query.length), style: base),
        );
      }
    }
    return SizedBox(
      height: DesignTokens.formMerchantSuggestionHeight,
      child: InkWell(
        onTap: onTap,
        child: Align(
          alignment: Alignment.centerLeft,
          child: RichText(text: TextSpan(children: spans)),
        ),
      ),
    );
  }

  Widget _addRow(AppColors colors, String query) {
    final label = 'Add “$query”';
    return SizedBox(
      height: DesignTokens.formMerchantSuggestionHeight,
      child: InkWell(
        key: const Key('merchant-add'),
        onTap: () => _commit(query),
        child: Row(
          children: [
            Expanded(
              child: RichText(
                text: TextSpan(
                  text: label,
                  style: AppType.body
                      .inFont(context)
                      .copyWith(
                        fontSize: DesignTokens.formDetailLabelSize,
                        color: colors.accent,
                      ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
