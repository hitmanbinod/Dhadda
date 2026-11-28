import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../format.dart';
import '../app_card.dart';
import '../../theme/palette.dart';
import '../../theme/tokens.dart';
import '../../theme/tokens.g.dart';
import '../../theme/typography.dart';

/// Plain amount editor: a quiet card with a centred caption, the active
/// currency symbol hanging to the left of the digits and a large tabular
/// input. No accent or focus glow.
class AmountField extends StatelessWidget {
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;
  final String? symbol;
  final bool autofocus;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final List<TextInputFormatter>? inputFormatters;

  /// Semantic expense/income colour used by the digits while typing.
  final Color? valueColor;

  /// Add screens left-align the label and the hanging-symbol value; details
  /// screens keep the optically centred digits.
  final bool alignLeft;

  const AmountField({
    super.key,
    this.controller,
    this.onChanged,
    this.symbol,
    this.autofocus = false,
    this.textInputAction,
    this.onSubmitted,
    this.inputFormatters,
    this.valueColor,
    this.alignLeft = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final typing = (controller?.text ?? '').isNotEmpty;
    final digits = typing
        ? (valueColor ?? colors.textPrimary)
        : colors.textSecondary;
    final inputStyle = AppType.editorAmount.copyWith(
      fontSize: DesignTokens.formAmountInputSize,
      fontWeight: FontWeight.w700,
      color: digits,
      fontFeatures: AppType.tabular,
    );

    return AppCard(
      // A slightly shorter card; the vertical inset is local so the shared
      // design tokens stay untouched.
      padding: const EdgeInsets.symmetric(
        horizontal: DesignTokens.formAmountPadding,
        vertical: 10,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 88),
        child: Column(
          crossAxisAlignment: alignLeft
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.center,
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
            AmountDigits(
              symbol: symbol ?? displaySymbol(),
              controller: controller,
              onChanged: onChanged,
              autofocus: autofocus,
              textInputAction: textInputAction,
              onSubmitted: onSubmitted,
              inputFormatters: inputFormatters,
              style: inputStyle,
              hint: '0',
              hintStyle: inputStyle.copyWith(color: colors.textSecondary),
              alignLeft: alignLeft,
            ),
          ],
        ),
      ),
    );
  }
}

/// Centres the digits on screen: a visible symbol hangs to the left and an
/// invisible symbol of the same width reserves space on the right, so the
/// number itself stays optically centred. Never decodes or holds a bitmap.
class AmountDigits extends StatelessWidget {
  final String symbol;
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;
  final bool autofocus;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final List<TextInputFormatter>? inputFormatters;
  final TextStyle style;
  final String hint;
  final TextStyle? hintStyle;

  /// Read-only value (details screens). When null the editable field is used.
  final String? value;

  /// Left-aligned on Add; details keep the centred digits.
  final bool alignLeft;

  const AmountDigits({
    super.key,
    required this.symbol,
    this.controller,
    this.onChanged,
    this.autofocus = false,
    this.textInputAction,
    this.onSubmitted,
    this.inputFormatters,
    required this.style,
    this.hint = '',
    this.hintStyle,
    this.value,
    this.alignLeft = false,
  });

  static double _width(String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    return painter.width;
  }

  @override
  Widget build(BuildContext context) {
    final symbolStyle = style.copyWith(
      fontSize: (style.fontSize ?? 16) * DesignTokens.formAmountSymbolScale,
      fontWeight: FontWeight.w500,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = Spacing.xs;
        final symbolWidth = _width(symbol, symbolStyle);
        final digits = value ?? controller?.text ?? '';
        final textStyle = digits.isEmpty ? (hintStyle ?? style) : style;
        final natural = _width(digits.isEmpty ? hint : digits, textStyle) + 4;
        final fieldWidth = natural.clamp(
          24.0,
          (constraints.maxWidth - 2 * (symbolWidth + gap)).clamp(24.0, 9999.0),
        );
        final digitsRow = Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(symbol, style: symbolStyle),
            const SizedBox(width: gap),
            SizedBox(
              width: fieldWidth,
              child: value != null
                  ? Text(
                      value!,
                      maxLines: 1,
                      textAlign:
                          alignLeft ? TextAlign.left : TextAlign.center,
                      style: style.copyWith(fontFeatures: AppType.tabular),
                    )
                  : TextField(
                      controller: controller,
                      onChanged: onChanged,
                      autofocus: autofocus,
                      textInputAction: textInputAction,
                      onSubmitted: onSubmitted,
                      inputFormatters: inputFormatters,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      textAlign:
                          alignLeft ? TextAlign.left : TextAlign.center,
                      style: style,
                      decoration: InputDecoration(
                        hintText: hint,
                        hintStyle: hintStyle ?? style,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                      ),
                    ),
            ),
            if (!alignLeft) ...[
              const SizedBox(width: gap),
              Opacity(opacity: 0, child: Text(symbol, style: symbolStyle)),
            ],
          ],
        );
        return alignLeft
            ? Align(alignment: Alignment.centerLeft, child: digitsRow)
            : Center(child: digitsRow);
      },
    );
  }
}
