import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';

import '../security.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import '../widgets/pin_pad.dart';

/// Fingerprint or face instead of typing the PIN. False leaves the PIN pad:
/// refused, cancelled or none enrolled.
Future<bool> unlockWithBiometrics(PinVault vault) async {
  try {
    final ok = await LocalAuthentication().authenticate(
      localizedReason: 'Unlock Dhadda',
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
    body: SafeArea(
      child: LockScreen(vault: vault, onUnlock: onUnlock),
    ),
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
    // The payment sheet's engine may have counted failures since this one read.
    await widget.vault.prefs.reload();
    final t = widget.throttle ?? PinThrottle(widget.vault.prefs);
    final wait = t.delayRemaining();
    if (!mounted) return;
    if (wait > Duration.zero) {
      _pad.reject();
      setState(() {
        _checking = false;
        _error = _waitText(wait);
      });
      return;
    }
    final ok = await widget.vault.verifyAside(pin);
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
    _pad.reject();
    setState(() {
      _checking = false;
      _error = next > Duration.zero
          ? 'Wrong PIN. ${_waitText(next)}'
          : 'Wrong PIN. Try again.';
    });
  }

  /// The fingerprint key: asks again after the first question was closed.
  Future<void> _useFingerprint() async {
    if (await unlockWithBiometrics(widget.vault) && mounted) widget.onUnlock();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final short = MediaQuery.sizeOf(context).height < 640;
    // It scrolls only where the page is too low for the pad (a phone on its
    // side, very large text); the keys work all the same.
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: Spacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!short) ...[
              ExcludeSemantics(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(Radii.card),
                  child: Image.asset(
                    'assets/icon/app_icon.png',
                    width: 64,
                    height: 64,
                    cacheWidth: (64 * MediaQuery.devicePixelRatioOf(context))
                        .round(),
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              const SizedBox(height: Spacing.lg),
            ],
            Semantics(
              header: true,
              child: Text(
                'Enter your PIN',
                style: AppType.sectionTitle.copyWith(color: colors.textPrimary),
              ),
            ),
            const SizedBox(height: Spacing.xs),
            PinPad(
              controller: _pad,
              busy: _checking,
              error: _error,
              onFingerprint: widget.vault.biometric ? _useFingerprint : null,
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
