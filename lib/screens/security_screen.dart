import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import 'package:provider/provider.dart';

import '../security.dart';
import '../shake.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import '../widget_bridge.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/page_top_bar.dart';
import '../widgets/pin_pad_sheet.dart';
import '../widgets/popup_menu.dart';
import '../widgets/settings_row.dart';

/// "Immediately", "30 seconds", "1 minute".
String lockAfterLabel(Duration v) {
  if (v == Duration.zero) return 'Immediately';
  if (v.inSeconds < 60) return '${v.inSeconds} seconds';
  return v.inMinutes == 1 ? '1 minute' : '${v.inMinutes} minutes';
}

/// The app lock, and everything that hides amounts.
class SecurityScreen extends StatefulWidget {
  const SecurityScreen({super.key, required this.vault});

  final PinVault vault;

  @override
  State<SecurityScreen> createState() => _SecurityScreenState();
}

class _SecurityScreenState extends State<SecurityScreen> {
  final ScrollController _scroll = ScrollController();
  bool _bioSupported = false;
  bool _canShake = false;

  PinVault get _vault => widget.vault;

  @override
  void initState() {
    super.initState();
    _ask();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// What this phone has; neither question waits for the other.
  void _ask() {
    if (kIsWeb) return;
    unawaited(_askFingerprint());
    unawaited(
      Shake.supported().then((can) {
        if (mounted && can) setState(() => _canShake = true);
      }),
    );
  }

  Future<void> _askFingerprint() async {
    try {
      final can = await LocalAuthentication().isDeviceSupported();
      if (mounted && can) setState(() => _bioSupported = true);
    } catch (_) {
      // Then there is no row for it.
    }
  }

  void _say(String message) {
    if (mounted) AppSnackBar.show(context, message);
  }

  /// Set, change or turn off through the one PIN sheet; the sheet does the
  /// vault calls, the checks and the attempt throttle.
  Future<void> _pinSheet(PinSheetMode mode) async {
    final result = await showPinPadSheet(context, vault: _vault, mode: mode);
    if (!mounted || result == null) return;
    setState(() {});
    // They hide amounts while the lock is on.
    unawaited(WidgetBridge.refresh());
    _say(switch (result) {
      PinSheetResult.enabled => 'PIN lock enabled.',
      PinSheetResult.changed => 'PIN changed.',
      PinSheetResult.disabled => 'PIN lock disabled.',
    });
  }

  Future<void> _setFingerprint(bool on) async {
    if (on) {
      try {
        final ok = await LocalAuthentication().authenticate(
          localizedReason: 'Enable fingerprint unlock',
          biometricOnly: true,
        );
        if (!ok) return;
      } catch (_) {
        _say('Fingerprint unavailable. Enrol one first.');
        return;
      }
    }
    await _vault.setBiometric(on);
    if (!mounted) return;
    setState(() {});
    _say(on ? 'Fingerprint unlock on.' : 'Fingerprint unlock off.');
  }

  Future<void> _pickLockAfter() async {
    final now = _vault.lockAfter;
    final picked = await showPopupChoice<Duration>(
      context: context,
      title: 'Lock after',
      subtitle: 'How long you can be away before Dhadda asks again.',
      items: [
        for (final v in PinVault.lockAfterChoices)
          PopupItem(
            itemKey: Key('lock-after-${v.inSeconds}'),
            label: lockAfterLabel(v),
            selected: v == now,
            onTap: () => Navigator.of(context, rootNavigator: true).pop(v),
          ),
      ],
    );
    if (picked == null) return;
    await _vault.setLockAfter(picked);
    if (mounted) setState(() {});
  }

  Future<void> _setWidgets(bool on) async {
    Haptics.selection();
    await _vault.setWidgetsHidden(on);
    if (mounted) setState(() {});
    unawaited(WidgetBridge.refresh());
  }

  Future<void> _setShake(bool on) async {
    Haptics.selection();
    await _vault.setShake(on);
    Shake.enabled.value = on;
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final hidden = context.select<ExpenseStore, bool>((s) => s.hideBalance);
    final locked = _vault.isEnabled;
    return Scaffold(
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            PageTopBar(
              backKey: const Key('security-back'),
              title: 'Security',
              scrollController: _scroll,
            ),
            Expanded(
              child: SettingsSwitchTheme(
                child: ListView(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(
                    Spacing.screen,
                    Spacing.sm,
                    Spacing.screen,
                    Spacing.block,
                  ),
                  children: [
                    Text(
                      'Keep your money private when someone else has your '
                      'phone.',
                      style: AppType.label.copyWith(
                        color: AppColors.of(context).textSecondary,
                      ),
                    ),
                    const SettingsSectionTitle('App lock'),
                    SettingsCard(
                      children: [
                        SettingsSwitchRow(
                          switchKey: const Key('settings-pin-lock'),
                          icon: AppIcons.lock,
                          title: 'PIN lock',
                          subtitle: 'Asks for your PIN to open Dhadda',
                          value: locked,
                          onChanged: (on) => _pinSheet(
                            on ? PinSheetMode.set : PinSheetMode.disable,
                          ),
                        ),
                        if (locked && _bioSupported)
                          SettingsSwitchRow(
                            switchKey: const Key('settings-fingerprint'),
                            icon: AppIcons.fingerprint,
                            title: 'Fingerprint',
                            subtitle: 'Opens without typing the PIN',
                            value: _vault.biometric,
                            onChanged: _setFingerprint,
                          ),
                        if (locked) ...[
                          SettingsRow(
                            key: const Key('security-lock-after'),
                            icon: AppIcons.time,
                            title: 'Lock after',
                            trailing: SettingsValue(
                              lockAfterLabel(_vault.lockAfter),
                            ),
                            onTap: _pickLockAfter,
                          ),
                          SettingsRow(
                            key: const Key('settings-change-pin'),
                            icon: AppIcons.password,
                            title: 'Change PIN',
                            trailing: const SettingsChevron(),
                            onTap: () => _pinSheet(PinSheetMode.change),
                          ),
                        ],
                      ],
                    ),
                    const SettingsSectionTitle('Amounts'),
                    SettingsCard(
                      children: [
                        SettingsSwitchRow(
                          switchKey: const Key('settings-hide-balance'),
                          icon: AppIcons.hidden,
                          title: 'Hide amounts',
                          subtitle: 'Shows •••• on every screen',
                          value: hidden,
                          onChanged: context
                              .read<ExpenseStore>()
                              .setHideBalance,
                        ),
                        if (locked)
                          SettingsSwitchRow(
                            switchKey: const Key('security-widgets'),
                            icon: AppIcons.widgets,
                            title: 'Hide in widgets',
                            subtitle: 'Home screen widgets show ••••',
                            value: _vault.widgetsHidden,
                            onChanged: _setWidgets,
                          ),
                        if (_canShake)
                          SettingsSwitchRow(
                            switchKey: const Key('security-shake'),
                            icon: AppIcons.phone,
                            title: 'Shake to hide',
                            subtitle: 'Shake to hide or show amounts',
                            value: _vault.shake,
                            onChanged: _setShake,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
