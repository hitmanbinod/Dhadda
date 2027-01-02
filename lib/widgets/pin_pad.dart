import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../theme/app_icons.dart';
import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';

/// Lets the owner of a [PinPad] empty it without owning the digits itself.
class PinPadController {
  _PinPadState? _state;

  /// Forgets the digits typed so far.
  void clear() => _state?._clear();

  /// A wrong or mismatched PIN: the dots turn red, shake once and empty. The
  /// next digit does not have to wait for that.
  void reject() => _state?._reject();
}

/// The one 4-digit keypad: an error line, four dots and a 3x4 pad. The lock
/// screen and the PIN sheet both use it, so entry looks identical everywhere.
/// It owns the typed digits, reports each change through [onChanged] and calls
/// [onComplete] the moment the 4th digit lands.
///
/// A key acts when it is touched, not when the finger lifts, and its whole
/// cell is the key: nothing between two keys is dead, a finger that slides is
/// not ignored, and two thumbs can overlap. Nothing here changes size while a
/// PIN is checked, so no key moves from under a finger.
class PinPad extends StatefulWidget {
  final ValueChanged<String> onComplete;

  /// Called after every digit change, so the owner can drop its error line.
  final ValueChanged<String>? onChanged;

  /// The line over the dots (a live region); null leaves its room empty.
  final String? error;

  /// While true, presses are ignored.
  final bool busy;
  final PinPadController? controller;

  /// Puts a fingerprint key in the bottom left corner.
  final VoidCallback? onFingerprint;

  /// The keys' fill; the card colour unless the pad is on a sheet.
  final Color? keyColor;

  const PinPad({
    super.key,
    required this.onComplete,
    this.onChanged,
    this.error,
    this.busy = false,
    this.controller,
    this.onFingerprint,
    this.keyColor,
  });

  /// Three cells across.
  static const double width = 312;

  /// The least and most a row of keys takes; it follows the screen's height.
  static const double minRow = 56;
  static const double maxRow = 88;

  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> with SingleTickerProviderStateMixin {
  static const _dot = 14.0;
  static const _dotGap = 22.0;

  late final AnimationController _shake =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 360),
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed) _rejected.value = false;
      });

  /// Only the dots listen: typing never builds the keys again.
  final ValueNotifier<String> _pin = ValueNotifier('');
  final ValueNotifier<bool> _rejected = ValueNotifier(false);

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
    _shake.dispose();
    _pin.dispose();
    _rejected.dispose();
    super.dispose();
  }

  void _clear() {
    if (mounted) _pin.value = '';
  }

  void _reject() {
    if (!mounted) return;
    Haptics.reject();
    _pin.value = '';
    _rejected.value = true;
    _shake.forward(from: 0);
  }

  void _press(String digit) {
    if (widget.busy || _pin.value.length >= 4) return;
    Haptics.key();
    _rejected.value = false;
    final pin = _pin.value += digit;
    widget.onChanged?.call(pin);
    if (pin.length == 4) widget.onComplete(pin);
  }

  void _back() {
    if (widget.busy || _pin.value.isEmpty) return;
    Haptics.key();
    _pin.value = _pin.value.substring(0, _pin.value.length - 1);
    widget.onChanged?.call(_pin.value);
  }

  /// A row of keys, as tall as the screen has room for.
  double _rowHeight(BuildContext context) =>
      (MediaQuery.sizeOf(context).height / 10).clamp(
        PinPad.minRow,
        PinPad.maxRow,
      );

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final row = _rowHeight(context);
    final fill = widget.keyColor ?? colors.card;
    Widget digit(String d) => _PinKey(
      key: ValueKey('pin-$d'),
      label: d,
      height: row,
      fill: fill,
      onPress: () => _press(d),
      child: Text(
        d,
        textScaler: TextScaler.noScaling,
        style: AppType.figure.copyWith(color: colors.textPrimary, height: 1),
      ),
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: PinPad.width),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 24),
            child: Semantics(
              liveRegion: true,
              child: Text(
                widget.error ?? '',
                textAlign: TextAlign.center,
                style: AppType.label.copyWith(
                  fontWeight: FontWeight.w500,
                  color: colors.expense,
                ),
              ),
            ),
          ),
          const SizedBox(height: Spacing.md),
          _dots(colors),
          SizedBox(height: row / 2),
          for (final digits in const ['123', '456', '789'])
            Row(
              children: [
                for (final d in digits.split('')) Expanded(child: digit(d)),
              ],
            ),
          Row(
            children: [
              Expanded(
                child: widget.onFingerprint == null
                    ? const SizedBox.shrink()
                    : _PinKey(
                        key: const Key('pin-fingerprint'),
                        label: 'Use fingerprint',
                        height: row,
                        onPress: () {
                          if (!widget.busy) widget.onFingerprint!();
                        },
                        child: Icon(
                          AppIcons.fingerprint,
                          size: 30,
                          color: colors.textSecondary,
                        ),
                      ),
              ),
              Expanded(child: digit('0')),
              Expanded(
                child: _PinKey(
                  key: const Key('pin-backspace'),
                  label: 'Delete',
                  height: row,
                  onPress: _back,
                  child: Icon(
                    AppIcons.backspace,
                    size: 26,
                    color: colors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _dots(AppColors colors) => ListenableBuilder(
    listenable: Listenable.merge([_pin, _rejected]),
    builder: (context, _) {
      final typed = _pin.value.length;
      final red = _rejected.value;
      final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
      return Semantics(
        label: 'PIN, $typed of 4 digits entered',
        excludeSemantics: true,
        child: AnimatedBuilder(
          animation: _shake,
          builder: (context, child) {
            final t = _shake.value;
            final dx = still || !_shake.isAnimating
                ? 0.0
                : math.sin(t * math.pi * 6) * 10 * (1 - t);
            return Transform.translate(offset: Offset(dx, 0), child: child);
          },
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < 4; i++) ...[
                if (i > 0) const SizedBox(width: _dotGap),
                AnimatedScale(
                  scale: i < typed ? 1.15 : 1,
                  duration: Motion.of(context, Motion.fast),
                  curve: Curves.easeOut,
                  child: AnimatedContainer(
                    duration: Motion.of(context, Motion.fast),
                    width: _dot,
                    height: _dot,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: red
                          ? colors.expense
                          : i < typed
                          ? colors.accent
                          : colors.accent.withValues(alpha: 0),
                      border: Border.all(
                        width: 1.5,
                        color: red
                            ? colors.expense
                            : i < typed
                            ? colors.accent
                            : colors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}

/// One cell of the pad. It answers the touch itself ([Listener]): a tap
/// recogniser would wait for the finger to lift, and lose to a sheet or a page
/// that reads the same touch as a drag.
class _PinKey extends StatefulWidget {
  const _PinKey({
    super.key,
    required this.label,
    required this.height,
    required this.onPress,
    required this.child,
    this.fill,
  });

  final String label;
  final double height;
  final VoidCallback onPress;
  final Widget child;

  /// Null for the two corner keys, which show a circle only while pressed.
  final Color? fill;

  @override
  State<_PinKey> createState() => _PinKeyState();
}

class _PinKeyState extends State<_PinKey> with SingleTickerProviderStateMixin {
  /// 1 while pressed. It is there at once and fades on release, so even the
  /// quickest tap is seen.
  late final AnimationController _down = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
  );

  @override
  void dispose() {
    _down.dispose();
    super.dispose();
  }

  void _touch(PointerDownEvent event) {
    if (event.kind == PointerDeviceKind.mouse &&
        event.buttons != kPrimaryButton) {
      return;
    }
    _down.value = 1;
    widget.onPress();
  }

  void _lift() => _down.animateBack(0, curve: Curves.easeOut);

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final rest = widget.fill ?? colors.accent.withValues(alpha: 0);
    final pressed = Color.alphaBlend(
      colors.accent.withValues(alpha: 0.28),
      widget.fill ?? colors.background,
    );
    final circle = widget.height - 14;
    return Semantics(
      button: true,
      label: widget.label,
      excludeSemantics: true,
      onTap: widget.onPress,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _touch,
        onPointerUp: (_) => _lift(),
        onPointerCancel: (_) => _lift(),
        child: SizedBox(
          height: widget.height,
          child: Center(
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: _down,
                builder: (context, child) => Transform.scale(
                  scale: 1 - 0.06 * _down.value,
                  child: Container(
                    width: circle,
                    height: circle,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color.lerp(rest, pressed, _down.value),
                    ),
                    child: child,
                  ),
                ),
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
