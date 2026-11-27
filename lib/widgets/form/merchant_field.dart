import 'package:flutter/material.dart';

import '../../merchants.dart';
import '../../store.dart';
import '../../theme/palette.dart';
import '../../theme/tokens.dart';
import '../../theme/tokens.g.dart';
import '../../theme/typography.dart';

/// Optional merchant row for expenses. Idle: "Add merchant" plus the eight
/// most recently used names as small pills. Typing: up to four prefix-first
/// matches from every known merchant, plus an explicit "add new" row. All
/// data is local and offline; nothing here touches sync or storage keys.
class MerchantField extends StatefulWidget {
  final ExpenseStore store;
  final String? initial;
  final ValueChanged<String> onChanged;

  const MerchantField({
    super.key,
    required this.store,
    required this.onChanged,
    this.initial,
  });

  @override
  State<MerchantField> createState() => _MerchantFieldState();
}

class _MerchantFieldState extends State<MerchantField> {
  final _controller = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _controller.text = widget.initial ?? '';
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
    setState(() {});
    widget.onChanged(value.trim());
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final query = _controller.text.trim();
    final recents = query.isEmpty ? widget.store.recentMerchants : const <Merchant>[];
    final matches = query.isEmpty
        ? const <Merchant>[]
        : widget.store.merchantSuggestions(query);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('merchant-field'),
                controller: _controller,
                focusNode: _focus,
                onChanged: (_) => setState(() {}),
                onSubmitted: (value) => widget.onChanged(value.trim()),
                textCapitalization: TextCapitalization.words,
                cursorColor: colors.accent,
                style: AppType.body.copyWith(
                  fontSize: DesignTokens.formDetailLabelSize,
                ),
                decoration: InputDecoration(
                  hintText: 'Add merchant',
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
                tooltip: 'Clear merchant',
                onPressed: () => _set(''),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(
                  minWidth: DesignTokens.formReceiptTap / 2,
                  minHeight: DesignTokens.formReceiptTap / 2,
                ),
                icon: Icon(
                  Icons.close,
                  size: DesignTokens.formRowIcon - 2,
                  color: colors.textSecondary,
                ),
              ),
          ],
        ),
        if (query.isEmpty && recents.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: Spacing.xs, bottom: Spacing.xs),
            child: SizedBox(
              height: 30,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: recents.length,
                separatorBuilder: (_, _) => const SizedBox(width: Spacing.xs),
                itemBuilder: (context, i) {
                  final m = recents[i];
                  return _pill(colors, m.name, () => _set(m.name));
                },
              ),
            ),
          ),
        if (query.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: Spacing.xs),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final m in matches)
                  _suggestion(colors, m.name, query, () => _set(m.name)),
                _suggestion(
                  colors,
                  '+ Add “$query” as new merchant',
                  null,
                  () => _set(query),
                  accent: true,
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _pill(AppColors colors, String label, VoidCallback onTap) {
    return Material(
      color: colors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
        side: BorderSide(width: 1, color: colors.cardBorder),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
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
    String? query,
    VoidCallback onTap, {
    bool accent = false,
  }) {
    final base = AppType.body.copyWith(
      fontSize: DesignTokens.formDetailLabelSize,
      color: accent ? colors.accent : colors.textPrimary,
    );
    final lower = label.toLowerCase();
    final at = query == null ? -1 : lower.indexOf(query.toLowerCase());
    final spans = <TextSpan>[];
    if (at < 0) {
      spans.add(TextSpan(text: label, style: base));
    } else {
      final q = query!.length;
      if (at > 0) spans.add(TextSpan(text: label.substring(0, at), style: base));
      spans.add(
        TextSpan(
          text: label.substring(at, at + q),
          style: base.copyWith(fontWeight: FontWeight.w700),
        ),
      );
      if (at + q < label.length) {
        spans.add(
          TextSpan(text: label.substring(at + q), style: base),
        );
      }
    }
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Spacing.xs),
        child: RichText(text: TextSpan(children: spans)),
      ),
    );
  }
}
