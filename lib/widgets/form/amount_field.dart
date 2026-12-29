import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../calculator.dart';
import '../../format.dart';
import '../../theme/palette.dart';
import '../../theme/shape.dart';
import '../../theme/tokens.dart';
import '../../theme/tokens.g.dart';
import '../../theme/typography.dart';
import 'calculator_keys.dart';

export '../../calculator.dart' show readAmount;
export '../../format.dart' show formatAmountInput;

/// The rule every plain amount input follows (see [formatAmountInput]); the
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

/// The amount box's rule: one number, or a sum of numbers (see
/// [formatAmountExpression]). Backspace over a trailing operator removes it in
/// one step.
class AmountExpressionFormatter extends TextInputFormatter {
  const AmountExpressionFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var formatted = formatAmountExpression(newValue.text);
    // Exactly one character less: a backspace, not the same sum pasted again.
    if (newValue.text.length == oldValue.text.length - 1 &&
        formatted == oldValue.text &&
        formatted.isNotEmpty) {
      // A deletion that changed nothing (it only took a space): drop the
      // operator or character it was aimed at.
      formatted = dropLastOfExpression(oldValue.text);
    }
    return newValue.copyWith(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

/// The amount box: one 60dp line in the card style, symbol and number from
/// the left in one size, weight and colour. A sum ("250 + 120 + 85") is typed
/// into the same line; its live answer sits at the right. The system keyboard
/// feeds a zero-size hidden field, so the visible text never scrolls or shows
/// a caret. Long text shrinks from 28 to 20dp, then keeps its end in view
/// under a soft fade at the left.
///
/// While it has the focus it hands itself to the screen's [CalculatorHost],
/// which shows the + − × ÷ = keys above Save.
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
  });

  @override
  State<AmountField> createState() => _AmountFieldState();
}

class _AmountFieldState extends State<AmountField> {
  final FocusNode _focus = FocusNode();
  TextEditingController? _own;
  CalculatorHost? _host;
  CalculatorTarget? _target;

  TextEditingController get _controller =>
      widget.controller ?? (_own ??= TextEditingController());

  @override
  void initState() {
    super.initState();
    _focus.addListener(_focusChanged);
    _controller.addListener(_textChanged);
    if (widget.autofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final host = CalculatorScope.maybeOf(context);
    if (!identical(host, _host)) {
      _detach();
      _host = host;
      if (_focus.hasFocus) _attach();
    }
  }

  @override
  void didUpdateWidget(AmountField old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      (old.controller ?? _own)?.removeListener(_textChanged);
      _controller.addListener(_textChanged);
      _detach();
      if (_focus.hasFocus) _attach();
    }
  }

  @override
  void dispose() {
    _detach();
    _controller.removeListener(_textChanged);
    _own?.dispose();
    _focus.removeListener(_focusChanged);
    _focus.dispose();
    super.dispose();
  }

  void _attach() {
    final host = _host;
    if (host == null) return;
    _target = CalculatorTarget(_controller, (text) {
      widget.onChanged?.call(text);
    });
    host.attach(_target!);
  }

  void _detach() {
    final target = _target;
    if (target != null) _host?.detach(target);
    _target = null;
  }

  void _focusChanged() {
    if (_focus.hasFocus) {
      _attach();
    } else {
      _detach();
    }
    if (mounted) setState(() {});
  }

  void _textChanged() {
    if (mounted) setState(() {});
  }

  /// The whole box is the target. Re-requesting focus on an already focused
  /// node does nothing, so after an IME dismiss we explicitly show it again.
  void _openKeyboard() {
    if (_focus.hasFocus) {
      SystemChannels.textInput.invokeMethod<void>('TextInput.show');
    } else {
      _focus.requestFocus();
    }
  }

  void _changed(String value) {
    // The formatter already wrote the formatted text into the controller;
    // only notify the host here.
    widget.onChanged?.call(formatAmountExpression(value));
  }

  static double _width(String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final w = painter.width;
    painter.dispose();
    return w;
  }

  /// The live answer at the right: null when the box holds one number.
  ({String text, Color color, bool ok})? _answer(AppColors colors) {
    final text = _controller.text;
    if (!hasOperator(text)) return null;
    final result = evaluateAmount(text);
    if (result.ok) {
      return (
        text: '= ${money(result.amount!, widget.symbol)}',
        color: colors.accent,
        ok: true,
      );
    }
    switch (result.issue!) {
      case CalcIssue.divideByZero:
        return (text: "Can't divide by 0", color: colors.expense, ok: false);
      case CalcIssue.notPositive:
        return (text: 'Must be above 0', color: colors.expense, ok: false);
      case CalcIssue.tooLarge:
        return (text: 'Too large', color: colors.expense, ok: false);
      case CalcIssue.empty:
      case CalcIssue.unfinished:
        return (text: 'Finish the sum', color: colors.textSecondary, ok: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final raw = _controller.text;
    final empty = raw.isEmpty;
    final digits =
        widget.valueColor ??
        (empty ? colors.textSecondary : colors.textPrimary);
    final style = AppType.editorAmount.inFont(context).copyWith(
      fontSize: DesignTokens.formAmountInputSize,
      fontWeight: FontWeight.w700,
      color: digits,
      fontFeatures: AppType.tabular,
    );
    final symbol = widget.symbol ?? displaySymbol();
    final display = empty ? '0' : raw;
    final answer = _answer(colors);
    final focused = _focus.hasFocus;

    final box = Container(
      key: const Key('amount-box'),
      height: DesignTokens.formAmountBoxHeight,
      padding: const EdgeInsets.symmetric(
        horizontal: DesignTokens.formAmountPadding,
      ),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: AppShape.of(context).panelRadius,
        border: Border.all(color: focused ? colors.accent : colors.cardBorder),
      ),
      child: LayoutBuilder(
        builder: (context, inner) => Row(
          children: [
            Expanded(
              child: ExcludeSemantics(
                child: LayoutBuilder(
                  builder: (context, constraints) => _value(
                    constraints.maxWidth,
                    symbol,
                    display,
                    style,
                    colors,
                  ),
                ),
              ),
            ),
            if (answer != null) ...[
              const SizedBox(width: Spacing.sm),
              // Its own width, so it ends on the box's right edge and the sum
              // gets all the rest of the line.
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: inner.maxWidth * 0.45),
                child: Semantics(
                  liveRegion: true,
                  label: answer.text,
                  child: ExcludeSemantics(
                    child: Text(
                      answer.text,
                      key: const Key('amount-answer'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.body.copyWith(
                        fontSize: DesignTokens.formAmountAnswerSize,
                        fontWeight: FontWeight.w600,
                        color: answer.color,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );

    return Semantics(
      container: true,
      label: 'Enter amount',
      onTap: _openKeyboard,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: _openKeyboard,
        child: Stack(
          children: [
            box,
            // Offscreen field: keeps the system keyboard without ever
            // showing a scrolling editor or spacer next to the value.
            Positioned(
              left: -10000,
              top: 0,
              child: SizedBox(
                width: 120,
                height: 48,
                child: Semantics(
                  label: 'Amount',
                  child: TextField(
                    key: const Key('amount-input'),
                    controller: _controller,
                    focusNode: _focus,
                    maxLines: 1,
                    onChanged: _changed,
                    textInputAction: widget.textInputAction,
                    onSubmitted: widget.onSubmitted,
                    inputFormatters: [
                      ...?widget.inputFormatters,
                      const AmountExpressionFormatter(),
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
            ),
          ],
        ),
      ),
    );
  }

  /// Symbol and number on one line from the left; the number shrinks, then
  /// keeps its end in view.
  Widget _value(
    double maxWidth,
    String symbol,
    String display,
    TextStyle style,
    AppColors colors,
  ) {
    // One normal space in the number's style, as MoneyText draws it.
    double gapAt(double s) {
      final sized = style.copyWith(fontSize: s);
      return _width('0 0', sized) - _width('00', sized);
    }

    var size = DesignTokens.formAmountInputSize;
    double symbolWidth(double s) => _width(symbol, style.copyWith(fontSize: s));
    double textWidth(double s) => _width(display, style.copyWith(fontSize: s));
    while (size > DesignTokens.formAmountMinInputSize &&
        symbolWidth(size) + gapAt(size) + textWidth(size) > maxWidth) {
      size -= 1;
    }
    final sized = style.copyWith(fontSize: size);
    final gap = gapAt(size);
    final room = maxWidth - symbolWidth(size) - gap;
    final overflow = textWidth(size) > room;
    final text = Text(
      display,
      key: const Key('amount-value'),
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.visible,
      textAlign: TextAlign.left,
      style: sized,
    );
    return Row(
      children: [
        Text(symbol, maxLines: 1, style: sized),
        SizedBox(width: gap),
        Expanded(
          child: overflow
              ? CustomPaint(
                  foregroundPainter: _LeftFade(colors.card),
                  child: ClipRect(
                    child: OverflowBox(
                      alignment: Alignment.centerRight,
                      minWidth: 0,
                      maxWidth: double.infinity,
                      child: text,
                    ),
                  ),
                )
              : Align(alignment: Alignment.centerLeft, child: text),
        ),
      ],
    );
  }
}

/// Soft fade over the start of text that has scrolled out of view: a gradient
/// of the card colour, no shader mask and no layer.
class _LeftFade extends CustomPainter {
  const _LeftFade(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const fade = DesignTokens.formAmountFade;
    final rect = Rect.fromLTWH(0, 0, fade, size.height);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(colors: [color, color.withValues(alpha: 0)])
            .createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_LeftFade old) => old.color != color;
}
