import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../format.dart';
import '../app_card.dart';
import '../../theme/palette.dart';
import '../../theme/tokens.dart';
import '../../theme/tokens.g.dart';
import '../../theme/typography.dart';

/// Plain amount editor: a quiet card with a caption, the active currency
/// symbol and a large tabular input. No accent or focus glow.
class AmountField extends StatelessWidget {
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;
  final String? symbol;
  final bool autofocus;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final List<TextInputFormatter>? inputFormatters;

  const AmountField({
    super.key,
    this.controller,
    this.onChanged,
    this.symbol,
    this.autofocus = false,
    this.textInputAction,
    this.onSubmitted,
    this.inputFormatters,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final inputStyle = AppType.editorAmount.copyWith(
      fontSize: DesignTokens.formAmountInputSize,
      fontWeight: FontWeight.w700,
      color: colors.textPrimary,
      fontFeatures: AppType.tabular,
    );

    return AppCard(
      padding: const EdgeInsets.all(DesignTokens.formAmountPadding),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: DesignTokens.formAmountMinHeight,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Amount',
              style: AppType.caption.copyWith(
                fontSize: DesignTokens.formAmountCaptionSize,
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: Spacing.sm),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  symbol ?? displaySymbol(),
                  style: inputStyle.copyWith(
                    fontSize:
                        DesignTokens.formAmountInputSize *
                        DesignTokens.formAmountSymbolScale,
                    color: colors.textSecondary,
                  ),
                ),
                const SizedBox(width: Spacing.xs),
                Expanded(
                  child: TextField(
                    controller: controller,
                    onChanged: onChanged,
                    autofocus: autofocus,
                    textInputAction: textInputAction,
                    onSubmitted: onSubmitted,
                    inputFormatters: inputFormatters,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    style: inputStyle,
                    decoration: InputDecoration(
                      hintText: '0',
                      hintStyle: inputStyle.copyWith(
                        color: colors.textSecondary,
                      ),
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
