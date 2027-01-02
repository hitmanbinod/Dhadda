import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';

import '../security.dart';
import '../theme/app_icons.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import '../widgets/pin_pad.dart';

/// Fingerprint or face instead of typing the PIN. False leaves the PIN pad:
/// refused, cancelled or none enrolled.
Future<bool> unlockWithBiometrics(PinVault vault) async {
  try {
    final ok = await LocalAuthentication().authenticate(
      localizedReason: 'Unlock Expense',
      biometricOnly: true,
    );
    // Biometric success proves the user: reset PIN-failure delays too.
    if (ok) await PinThrottle(vault.prefs).recordSuccess();
    return ok;
  } catch (_) {
    return false;
  }
}

/// The whole page while locked, here and over another app.
class LockedScreen extends StatelessWidget {
  const LockedScreen({super.key, required this.vault, required this.onUnlock});

  final PinVault vault;
  final VoidCallback onUnlock;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Dhadda - Locked')),
    body: LockScreen(vault: vault, onUnlock: onUnlock),
  );
}

/// 4-digit PIN gate. Auto-verifies the moment the 4th digit lands -
/// no Unlock button to hunt for. Failed attempts progressively delay the
/// next try ([PinThrottle]); the delay survives app restart. The keypad is
/// the shared [PinPad], the same one the PIN sheet in Settings uses.
class LockScreen extends StatefulWidget {
  final PinVault vault;
  final VoidCallback onUnlock;

  /// Injected for tests (fake clock). Defaults to a prefs-backed instance.
  final PinThrottle? throttle;
  const LockScreen({
    super.key,
    required this.vault,
    required this.onUnlock,
    this.throttle,
  });

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final PinPadController _pad = PinPadController();
  String? _error;
  bool _checking = false;

  String _waitText(Duration wait) {
    final s = (wait.inMilliseconds + 999) ~/ 1000;
    return 'Try again in ${s}s';
  }

  Future<void> _tryUnlock(String pin) async {
    setState(() => _checking = true);
    // Let the 4th dot paint before verifying.
    await Future<void>.delayed(const Duration(milliseconds: 150));
    // The payment sheet's engine may have counted failures since this one read.
    await widget.vault.prefs.reload();
    final t = widget.throttle ?? PinThrottle(widget.vault.prefs);
    final wait = t.delayRemaining();
    if (!mounted) return;
    if (wait > Duration.zero) {
      _pad.clear();
      _pad.shake();
      setState(() {
        _checking = false;
        _error = _waitText(wait);
      });
      return;
    }
    final ok = widget.vault.verify(pin);
    if (!mounted) return;
    if (ok) {
      await t.recordSuccess();
      if (!mounted) return;
      widget.onUnlock();
      return;
    }
    await t.recordFailure();
    if (!mounted) return;
    final next = t.delayRemaining();
    _pad.clear();
    _pad.shake();
    setState(() {
      _checking = false;
      _error = next > Duration.zero
          ? 'Wrong PIN. ${_waitText(next)}'
          : 'Wrong PIN. Try again.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 300),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 34,
              backgroundColor: colors.accent.withValues(alpha: 0.14),
              child: Icon(
                renderIcon(AppIcons.lock),
                size: AppIconLiterals.lockHeroIcon,
                color: colors.accent,
              ),
            ),
            const SizedBox(height: Spacing.lg),
            Text(
              'PIN',
              style: AppType.title.copyWith(color: colors.textPrimary),
            ),
            const SizedBox(height: 20),
            PinPad(
              controller: _pad,
              busy: _checking,
              error: _error,
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              onComplete: _tryUnlock,
            ),
          ],
        ),
      ),
    );
  }
}
