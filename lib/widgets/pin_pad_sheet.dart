import 'package:flutter/material.dart';

import '../security.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'form/form_sheet.dart';
import 'form/sheet_style.dart';
import 'pin_pad.dart';

/// What the PIN sheet is for.
enum PinSheetMode { set, change, disable }

/// The result of a finished flow, so the caller can say what happened.
enum PinSheetResult { enabled, changed, disabled }

/// One sheet for every PIN change: the lock screen's keypad under a step
/// title. Set: "Set PIN", "Repeat PIN". Change: "Current PIN", then the same
/// two. Disable: "Current PIN". Same vault calls, checks and attempt
/// throttle as before. Resolves to the finished [PinSheetResult], or null
/// when dismissed.
Future<PinSheetResult?> showPinPadSheet(
  BuildContext context, {
  required PinVault vault,
  required PinSheetMode mode,
  PinThrottle? throttle,
}) {
  return showModalBottomSheet<PinSheetResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.of(context).surface2,
    barrierColor: SheetStyle.scrimOf(context),
    shape: SheetStyle.shape(context),
    builder: (_) => PinPadSheet(vault: vault, mode: mode, throttle: throttle),
  );
}

enum _Step { current, first, repeat }

class PinPadSheet extends StatefulWidget {
  final PinVault vault;
  final PinSheetMode mode;
  final PinThrottle? throttle;

  const PinPadSheet({
    super.key,
    required this.vault,
    required this.mode,
    this.throttle,
  });

  @override
  State<PinPadSheet> createState() => _PinPadSheetState();
}

class _PinPadSheetState extends State<PinPadSheet> {
  final PinPadController _pad = PinPadController();
  late _Step _step = widget.mode == PinSheetMode.set
      ? _Step.first
      : _Step.current;
  String _first = '';
  String? _error;
  bool _busy = false;

  PinThrottle get _throttle =>
      widget.throttle ?? PinThrottle(widget.vault.prefs);

  String get _title => switch (_step) {
    _Step.current => 'Current PIN',
    _Step.first => 'Set PIN',
    _Step.repeat => 'Repeat PIN',
  };

  String get _hint => switch (_step) {
    _Step.current => 'Enter the PIN you use now.',
    _Step.first => 'Choose 4 digits you will remember.',
    _Step.repeat => 'Enter the same 4 digits again.',
  };

  void _reject(String message, {_Step? backTo}) {
    _pad.reject();
    setState(() {
      _error = message;
      _busy = false;
      if (backTo != null) _step = backTo;
    });
  }

  Future<void> _onComplete(String pin) async {
    switch (_step) {
      case _Step.current:
        await _checkCurrent(pin);
      case _Step.first:
        _pad.clear();
        setState(() {
          _first = pin;
          _step = _Step.repeat;
          _error = null;
        });
      case _Step.repeat:
        if (pin != _first) {
          _first = '';
          _reject('PINs do not match.', backTo: _Step.first);
          return;
        }
        setState(() => _busy = true);
        final changing = widget.mode == PinSheetMode.change;
        await widget.vault.setPinAside(pin);
        if (!mounted) return;
        Navigator.of(context).pop(
          changing ? PinSheetResult.changed : PinSheetResult.enabled,
        );
    }
  }

  Future<void> _checkCurrent(String pin) async {
    final throttle = _throttle;
    final wait = throttle.delayRemaining();
    if (wait > Duration.zero) {
      final s = (wait.inMilliseconds + 999) ~/ 1000;
      _reject('Too many attempts. Try again in ${s}s.');
      return;
    }
    setState(() => _busy = true);
    final ok = await widget.vault.verifyAside(pin);
    if (!mounted) return;
    if (!ok) {
      await throttle.recordFailure();
      if (!mounted) return;
      _reject('Wrong PIN.');
      return;
    }
    if (widget.mode == PinSheetMode.disable) {
      await widget.vault.clear();
      await widget.vault.setBiometric(false);
      if (!mounted) return;
      Navigator.of(context).pop(PinSheetResult.disabled);
      return;
    }
    _pad.clear();
    setState(() {
      _step = _Step.first;
      _error = null;
      _busy = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return FormSheetShell(
      title: _title,
      subtitle: _hint,
      footer: Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          key: const Key('pin-sheet-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(
            foregroundColor: colors.accent,
            minimumSize: const Size(Sizes.minTap, Sizes.minTap),
            padding: const EdgeInsets.symmetric(horizontal: Spacing.xs),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Text(
            'Cancel',
            style: AppType.button.copyWith(color: colors.accent),
          ),
        ),
      ),

      children: [
        Center(
          child: PinPad(
            controller: _pad,
            keyColor: colors.track,
            busy: _busy,
            error: _error,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onComplete: _onComplete,
          ),
        ),
      ],
    );
  }
}
