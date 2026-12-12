import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../format.dart';
import '../app_card.dart';
import '../../theme/palette.dart';
import '../../theme/tokens.dart';
import '../../theme/tokens.g.dart';
import '../../theme/typography.dart';

export '../../format.dart' show formatAmountInput;

/// The one rule every amount input follows (see [formatAmountInput]); the
/// caret stays at the end.
class AmountInputFormatter extends TextInputFormatter {
  const AmountInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final formatted = formatAmountInput(newValue.text);
    return newValue.copyWith(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

/// Plain amount editor: a quiet card with a caption and a plain, left-aligned
/// Text for the value. The system keyboard feeds a zero-size hidden field, so
/// the visible amount never scrolls horizontally or shows a caret/spacer.
class AmountField extends StatefulWidget {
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
  State<AmountField> createState() => _AmountFieldState();
}

class _AmountFieldState extends State<AmountField> {
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    if (widget.autofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  /// The whole card is the target. Re-requesting focus on an already focused
  /// node does nothing, so after an IME dismiss we explicitly show it again.
  void _openKeyboard() {
    if (_focus.hasFocus) {
      SystemChannels.textInput.invokeMethod<void>('TextInput.show');
    } else {
      _focus.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    // A semantic colour applies from the first frame, zero included. Without
    // one, an empty amount stays muted and typed digits use the text colour.
    final typing = (widget.controller?.text ?? '').isNotEmpty;
    final digits = widget.valueColor ??
        (typing ? colors.textPrimary : colors.textSecondary);
    final inputStyle = AppType.editorAmount.copyWith(
      fontSize: DesignTokens.formAmountInputSize,
      fontWeight: FontWeight.w700,
      color: digits,
      fontFeatures: AppType.tabular,
    );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _openKeyboard,
      child: AppCard(
        padding: const EdgeInsets.symmetric(
          horizontal: DesignTokens.formAmountPadding,
          vertical: 10,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 88),
          child: Column(
            crossAxisAlignment: widget.alignLeft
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
              _AmountEditor(
                controller: widget.controller,
                focusNode: _focus,
                onChanged: widget.onChanged,
                symbol: widget.symbol ?? displaySymbol(),
                textInputAction: widget.textInputAction,
                onSubmitted: widget.onSubmitted,
                inputFormatters: widget.inputFormatters,
                style: inputStyle,
                hintStyle: inputStyle.copyWith(
                  color: widget.valueColor ?? colors.textSecondary,
                ),
                alignLeft: widget.alignLeft,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AmountEditor extends StatefulWidget {
  const _AmountEditor({
    this.controller,
    required this.focusNode,
    this.onChanged,
    required this.symbol,
    this.textInputAction,
    this.onSubmitted,
    this.inputFormatters,
    required this.style,
    required this.hintStyle,
    required this.alignLeft,
  });

  final TextEditingController? controller;
  final FocusNode focusNode;
  final ValueChanged<String>? onChanged;
  final String symbol;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final List<TextInputFormatter>? inputFormatters;
  final TextStyle style;
  final TextStyle hintStyle;
  final bool alignLeft;

  @override
  State<_AmountEditor> createState() => _AmountEditorState();
}

class _AmountEditorState extends State<_AmountEditor> {
  @override
  void initState() {
    super.initState();
    widget.controller?.addListener(_controllerChanged);
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_controllerChanged);
    super.dispose();
  }

  void _controllerChanged() {
    if (mounted) setState(() {});
  }

  void _changed(String value) {
    // The input formatter already wrote the grouped value into the
    // controller; only notify the host here.
    widget.onChanged?.call(formatAmountInput(value));
  }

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
    final raw = widget.controller?.text ?? '';
    final display = raw.isEmpty ? '0' : formatAmountInput(raw);
    final textStyle = raw.isEmpty ? widget.hintStyle : widget.style;

    return LayoutBuilder(
      builder: (context, constraints) {
        final gap = DesignTokens.formAmountSymbolGap;
        var size = DesignTokens.formAmountMaxInputSize;
        while (size > DesignTokens.formAmountMinInputSize &&
            _width(display, textStyle.copyWith(fontSize: size)) >
                constraints.maxWidth -
                    gap -
                    _width(
                      widget.symbol,
                      textStyle.copyWith(
                        fontSize: size * DesignTokens.formAmountSymbolScale,
                      ),
                    )) {
          size -= 1;
        }
        final symbolStyle = textStyle.copyWith(
          fontSize: size * DesignTokens.formAmountSymbolScale,
          fontWeight: FontWeight.w500,
        );
        final visible = Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(widget.symbol, style: symbolStyle),
            SizedBox(width: gap),
            Text(
              display,
              key: const Key('amount-value'),
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.visible,
              textAlign: TextAlign.left,
              style: textStyle.copyWith(fontSize: size),
            ),
          ],
        );
        return Stack(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: widget.alignLeft
                  ? Alignment.centerLeft
                  : Alignment.center,
              child: visible,
            ),
            // Offscreen field: keeps the system keyboard without ever
            // showing a scrolling editor or spacer next to the value.
            Positioned(
              left: -10000,
              top: 0,
              child: SizedBox(
                width: 120,
                height: 48,
                child: TextField(
                  key: const Key('amount-input'),
                  controller: widget.controller,
                  focusNode: widget.focusNode,
                  maxLines: 1,
                  onChanged: _changed,
                  textInputAction: widget.textInputAction,
                  onSubmitted: widget.onSubmitted,
                  inputFormatters: [
                    ...?widget.inputFormatters,
                    const AmountInputFormatter(),
                  ],
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  autocorrect: false,
                  enableSuggestions: false,
                  scrollPadding: EdgeInsets.zero,
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                  style: const TextStyle(fontSize: 1),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
