import 'package:flutter/material.dart';

import '../../theme/app_icons.dart';

import '../../merchants.dart';
import '../../store.dart';
import '../../theme/palette.dart';
import '../../theme/tokens.dart';
import '../../theme/tokens.g.dart';
import '../../theme/typography.dart';

/// Optional merchant section for expenses. The 56dp input row uses the same
/// 16dp padding, 20dp glyph and 12dp gap as the Note row. The line
/// holds only the field; tapping it while empty lists the recent merchants
/// below, in the same rows as the suggestions for typed text. All data is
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
    // The recents show only while the field is being used.
    _focus.addListener(() => setState(() {}));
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
    final typing = !_confirmed && query.isNotEmpty;
    final names = typing
        ? widget.store.merchantSuggestions(query)
        : query.isEmpty && _focus.hasFocus
        ? widget.store.recentMerchants.take(_maxRecents).toList()
        : const <Merchant>[];
    final rows = names.length + (typing ? 1 : 0);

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
                    child: Row(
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
                            // Keeps the list below clear of the keyboard.
                            scrollPadding: EdgeInsets.fromLTRB(
                              20,
                              20,
                              20,
                              32 +
                                  rows *
                                      (DesignTokens
                                              .formMerchantSuggestionHeight +
                                          DesignTokens.formDividerWidth),
                            ),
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
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (rows > 0)
            Padding(
              padding: const EdgeInsets.only(top: Spacing.xs),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, m) in names.indexed) ...[
                    if (i > 0) _divider(colors),
                    _suggestion(colors, m.name, query, () => _commit(m.name)),
                  ],
                  if (typing) ...[
                    if (names.isNotEmpty) _divider(colors),
                    _addRow(colors, query),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  static const int _maxRecents = 4;

  Widget _divider(AppColors colors) => Divider(
    height: DesignTokens.formDividerWidth,
    thickness: DesignTokens.formDividerWidth,
    color: colors.hairline,
  );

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
      if (at > 0) {
        spans.add(TextSpan(text: label.substring(0, at), style: base));
      }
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
