import 'package:flutter/material.dart';

import '../../calculator.dart';
import '../../theme/haptics.dart';
import '../../theme/palette.dart';
import '../../theme/tokens.dart';
import '../../theme/tokens.g.dart';
import '../press_scale.dart';

/// What the calculator keys edit: the amount box that has the focus.
class CalculatorTarget {
  const CalculatorTarget(this.controller, this.onChanged);

  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
}

/// Which amount box the calculator keys act on right now (null: none, so the
/// keys are not shown). A form screen owns one; the box that has the focus
/// attaches itself and lets go when it loses the focus.
class CalculatorHost extends ChangeNotifier {
  CalculatorTarget? _target;
  CalculatorTarget? get target => _target;

  void attach(CalculatorTarget target) {
    if (identical(_target, target)) return;
    _target = target;
    notifyListeners();
  }

  void detach(CalculatorTarget target) {
    if (!identical(_target, target)) return;
    _target = null;
    notifyListeners();
  }

  /// Adds [op] to the sum (an operator on an empty box does nothing).
  void press(String op) {
    final t = _target;
    if (t == null) return;
    _write(t, formatAmountExpression('${t.controller.text}$op'));
  }

  /// "=": the sum becomes its answer when it has a valid one.
  void equals() {
    final t = _target;
    if (t == null) return;
    final answer = answerText(t.controller.text);
    if (answer != null) _write(t, answer);
  }

  void _write(CalculatorTarget t, String text) {
    if (text == t.controller.text) return;
    t.controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    t.onChanged?.call(text);
  }
}

/// Hands the screen's [CalculatorHost] to the amount boxes below it.
class CalculatorScope extends InheritedWidget {
  const CalculatorScope({super.key, required this.host, required super.child});

  final CalculatorHost host;

  static CalculatorHost? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<CalculatorScope>()
      ?.host;

  @override
  bool updateShouldNotify(CalculatorScope old) => host != old.host;
}

/// + − × ÷ = : five equal keys above the pinned Save button. Tapping a key
/// never moves the focus, so the keyboard stays up.
class CalculatorKeys extends StatelessWidget {
  const CalculatorKeys({super.key, required this.host});

  final CalculatorHost host;

  static const _keys = <(String, String, String)>[
    (kOpPlus, 'Plus', 'calc-plus'),
    (kOpMinus, 'Minus', 'calc-minus'),
    (kOpTimes, 'Times', 'calc-times'),
    (kOpDivide, 'Divide', 'calc-divide'),
    ('=', 'Equals', 'calc-equals'),
  ];

  @override
  Widget build(BuildContext context) {
    return Row(
      key: const Key('calculator-keys'),
      children: [
        for (var i = 0; i < _keys.length; i++) ...[
          if (i > 0) const SizedBox(width: DesignTokens.formCalcKeyGap),
          Expanded(
            child: _Key(
              glyph: _keys[i].$1,
              label: _keys[i].$2,
              keyName: _keys[i].$3,
              equals: i == _keys.length - 1,
              onTap: () {
                Haptics.selection();
                if (i == _keys.length - 1) {
                  host.equals();
                } else {
                  host.press(_keys[i].$1);
                }
              },
            ),
          ),
        ],
      ],
    );
  }
}

class _Key extends StatelessWidget {
  const _Key({
    required this.glyph,
    required this.label,
    required this.keyName,
    required this.equals,
    required this.onTap,
  });

  final String glyph;
  final String label;
  final String keyName;
  final bool equals;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: PressScale(
        child: GestureDetector(
          key: Key(keyName),
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: onTap,
          child: Container(
            height: DesignTokens.formCalcKeyHeight,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.card,
              borderRadius: Radii.cardRadius,
              border: Border.all(color: colors.hairline),
            ),
            child: Text(
              glyph,
              style: TextStyle(
                fontSize: 22,
                height: 1,
                fontWeight: FontWeight.w600,
                color: equals ? colors.accent : colors.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
