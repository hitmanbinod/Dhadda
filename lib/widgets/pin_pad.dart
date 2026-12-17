import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_icons.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';

/// Lets the owner of a [PinPad] clear the entered digits and shake the dots
/// (a wrong or mismatched PIN) without owning the digits itself.
class PinPadController {
  _PinPadState? _state;

  /// Forgets the digits typed so far.
  void clear() => _state?._clear();

  /// Shakes the dots once. Reduced motion: no shake.
  void shake() => _state?._shake();
}

/// The one 4-digit keypad: four dots, a live error line and a 3x4 pad. The
/// lock screen and the PIN sheet both use it, so entry looks identical
/// everywhere. It owns the typed digits, reports each change through
/// [onChanged] and calls [onComplete] the moment the 4th digit lands.
class PinPad extends StatefulWidget {
  final ValueChanged<String> onComplete;

  /// Called after every digit change, so the owner can drop its error line.
  final ValueChanged<String>? onChanged;

  /// The error line under the dots (a live region); null shows nothing.
  final String? error;

  /// While true the keys are disabled and a small spinner shows.
  final bool busy;
  final PinPadController? controller;

  const PinPad({
    super.key,
    required this.onComplete,
    this.onChanged,
    this.error,
    this.busy = false,
    this.controller,
  });

  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> with SingleTickerProviderStateMixin {
  static const _keyWidth = 72.0;
  static const _keyHeight = 64.0;
  static const _dot = 18.0;

  late final AnimationController _shakeCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );
  String _pin = '';

  @override
  void initState() {
    super.initState();
    widget.controller?._state = this;
  }

  @override
  void didUpdateWidget(PinPad old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      if (old.controller?._state == this) old.controller?._state = null;
      widget.controller?._state = this;
    }
  }

  @override
  void dispose() {
    if (widget.controller?._state == this) widget.controller?._state = null;
    _shakeCtrl.dispose();
    super.dispose();
  }

  void _clear() {
    if (!mounted) return;
    setState(() => _pin = '');
  }

  void _shake() {
    if (!mounted) return;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return;
    _shakeCtrl.forward(from: 0);
  }

  void _press(String d) {
    if (widget.busy || _pin.length >= 4) return;
    setState(() => _pin += d);
    widget.onChanged?.call(_pin);
    if (_pin.length == 4) widget.onComplete(_pin);
  }

  void _back() {
    if (widget.busy || _pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
    widget.onChanged?.call(_pin);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final error = widget.error;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 300),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            label: 'PIN, ${_pin.length} of 4 digits entered',
            excludeSemantics: true,
            child: AnimatedBuilder(
              animation: _shakeCtrl,
              builder: (context, child) {
                final dx = math.sin(_shakeCtrl.value * math.pi * 4) *
                    10 *
                    (1 - _shakeCtrl.value);
                return Transform.translate(offset: Offset(dx, 0), child: child);
              },
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < 4; i++)
                    AnimatedContainer(
                      duration: Motion.of(context, Motion.fast),
                      margin: const EdgeInsets.symmetric(horizontal: 10),
                      width: _dot,
                      height: _dot,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i < _pin.length ? colors.accent : colors.field,
                        border: Border.all(color: colors.accent, width: 1.5),
                      ),
                    ),
                ],
              ),
            ),
          ),
          SizedBox(
            height: 32,
            child: Semantics(
              liveRegion: true,
              child: error == null
                  ? null
                  : Center(
                      child: Text(
                        error,
                        textAlign: TextAlign.center,
                        style: AppType.body.copyWith(
                          fontWeight: FontWeight.w600,
                          color: colors.expense,
                        ),
                      ),
                    ),
            ),
          ),
          for (final row in const [
            ['1', '2', '3'],
            ['4', '5', '6'],
            ['7', '8', '9'],
          ])
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [for (final d in row) _key(colors, d)],
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                const SizedBox(width: _keyWidth),
                _key(colors, '0'),
                SizedBox(
                  width: _keyWidth,
                  child: IconButton(
                    key: const Key('pin-backspace'),
                    tooltip: 'Delete',
                    onPressed: widget.busy ? null : _back,
                    icon: Icon(AppIcons.backspace, color: colors.textPrimary),
                  ),
                ),
              ],
            ),
          ),
          if (widget.busy)
            const Padding(
              padding: EdgeInsets.only(top: Spacing.sm),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
        ],
      ),
    );
  }

  Widget _key(AppColors colors, String d) {
    return SizedBox(
      width: _keyWidth,
      height: _keyHeight,
      child: OutlinedButton(
        onPressed: widget.busy ? null : () => _press(d),
        style: OutlinedButton.styleFrom(
          shape: const CircleBorder(),
          padding: EdgeInsets.zero,
          side: BorderSide(color: colors.cardBorder),
          foregroundColor: colors.textPrimary,
        ),
        child: Text(
          d,
          style: AppType.title.copyWith(
            fontSize: 24,
            fontWeight: FontWeight.w500,
            color: colors.textPrimary,
          ),
        ),
      ),
    );
  }
}
