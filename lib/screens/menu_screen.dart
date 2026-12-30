import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../app_dates.dart';
import '../theme/app_icons.dart';
import 'package:flutter/rendering.dart';
import 'package:local_auth/local_auth.dart';
import 'package:provider/provider.dart';

import '../receipts.dart';
import '../security.dart';
import '../store.dart';
import '../sync/sms.dart';
import '../sync/sms_scan.dart';
import '../sync/statement_import.dart';
import '../version.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../widgets/account_avatar_sheet.dart';
import '../widgets/app_card.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/currency_picker.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/settings_row.dart';
import '../widgets/backup_import.dart';
import '../widgets/backup_password.dart';
import '../widgets/pin_pad_sheet.dart';
import '../widgets/sms_consent_sheet.dart';
import '../widgets/sms_senders_sheet.dart';
import '../updates/update_controller.dart';
import '../widgets/update_card.dart';
import '../widgets/whats_new_sheet.dart';
import '../whats_new.dart';
import '../sync/lan_host.dart';
import '../sync/link_sync.dart';
import '../sync/reminders.dart';
import '../sync/backup_crypto.dart';
import '../sync/auto_backup.dart';
import '../sync/backup_receipts.dart';
import '../sync/backup_save.dart';
import '../sync/file_sync.dart';
import 'accounts_screen.dart';
import 'appearance_screen.dart';
import 'category_rules_screen.dart';
import 'edit_home_screen.dart';
import 'edit_insights_screen.dart';
import 'privacy_screen.dart';
import 'use_on_computer_screen.dart';
import 'widget_picker_screen.dart';
import '../widgets/payment_icon.dart';

/// Menu tab: sync entry, appearance, security, currency, data, about.
/// Off the UI thread: photos make this take seconds.
Future<String> _encryptBackup((String, String) input) =>
    BackupCrypto.encrypt(input.$1, input.$2);

class MenuScreen extends StatefulWidget {
  final LinkEngine engine;
  final LanHostController? host;

  /// Shared with the Settings header so its hairline follows the scroll.
  final ScrollController? scrollController;
  const MenuScreen({
    super.key,
    required this.engine,
    this.host,
    this.scrollController,
  });

  @override
  State<MenuScreen> createState() => _MenuScreenState();
}

class _MenuScreenState extends State<MenuScreen> with WidgetsBindingObserver {
  LanHostController get _lanHost => widget.host ?? lanHost;
  PinVault? _vault;
  bool _bioSupported = false;

  /// Created once so store-driven rebuilds (and scrolling back to the row)
  /// never re-open the receipts store just to re-read the same usage.
  Future<({int count, int bytes})> _receiptUsage =
      ReceiptStore.create().then((s) => s.usage());

  void _refreshReceiptUsage() {
    if (!mounted) return;
    setState(() {
      _receiptUsage = ReceiptStore.create().then((s) => s.usage());
    });
  }

  /// SMS access is missing, which matters while Auto is on.
  bool _smsBlocked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    autoBackup.addListener(_onAutoBackup);
    _init();
    _checkSms();
    if (_android) autoBackup.check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    autoBackup.removeListener(_onAutoBackup);
    super.dispose();
  }

  void _onAutoBackup() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // It can be given or taken away in the system settings.
    if (state == AppLifecycleState.resumed) {
      _checkSms();
      if (_android) autoBackup.check();
    }
  }

  Future<void> _checkSms() async {
    if (!_android) return;
    final allowed = await SmsReader.hasPermission();
    if (mounted) setState(() => _smsBlocked = !allowed);
  }

  /// Auto only goes on, and stays usable, with access to the messages.
  Future<void> _useAutoSms(ExpenseStore store) async {
    final allowed = await askForSms(context, auto: true);
    if (mounted) setState(() => _smsBlocked = !allowed);
    if (allowed) await store.setSmsMode('auto');
  }

  Future<void> _init() async {
    final v = await PinVault.open();
    var bio = false;
    if (!kIsWeb) {
      try {
        bio = await LocalAuthentication().isDeviceSupported();
      } catch (_) {}
    }
    if (mounted) {
      setState(() {
        _vault = v;
        _bioSupported = bio;
      });
    }
  }

  void _say(String msg) {
    if (!mounted) return;
    AppSnackBar.show(context, msg);
  }

  /// What an export holds: everything recorded and, while Include receipts is
  /// on, the photos. Null when a photo could not be read (told).
  Future<String?> _backupJson(ExpenseStore store) async {
    final json = store.exportJson();
    if (!store.backupReceipts) return json;
    try {
      return await addReceiptsToBackup(json, {
        for (final t in store.transactions) t.id,
      });
    } catch (_) {
      _say('Could not add the receipts. Switch off Include receipts to '
          'export without them.');
      return null;
    }
  }

  /// Top-level backup export (import is the shared `importBackupFile`).
  Future<void> _exportBackup(BuildContext context, ExpenseStore store) async {
    final json = await _backupJson(store);
    if (json == null || !context.mounted) return;
    await saveBackup(
      context,
      json,
      FileSync.fileNameFor(DateTime.now()),
    );
  }

  /// The first time it goes on, and from the Backup folder row, the user picks
  /// the folder on Android's own screen.
  Future<void> _autoBackupFolder(ExpenseStore store) async {
    try {
      await autoBackup.chooseFolder(store);
    } catch (_) {
      _say('Could not use that folder. Choose another.');
    }
  }

  String _autoBackupStatus(BuildContext context) {
    if (!autoBackup.on) return 'To a folder you choose';
    final at = autoBackup.last;
    if (at == null) return autoBackup.saving ? 'Saving…' : 'No backup yet';
    final day = appDayNear(at, DateTime.now());
    final time = MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(at),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    return 'Last backup '
        '${day == 'Today' || day == 'Yesterday' ? day.toLowerCase() : day}, '
        '$time';
  }

  /// Password-gated encrypted export (additive; plaintext Export untouched).
  Future<void> _exportEncrypted(
    BuildContext context,
    ExpenseStore store,
  ) async {
    final pw = await askBackupPassword(context, confirm: true);
    if (pw == null || !context.mounted) return;
    final json = await _backupJson(store);
    if (json == null || !context.mounted) return;
    try {
      final enc = await compute(_encryptBackup, (json, pw));
      if (!context.mounted) return;
      await saveBackup(
        context,
        enc,
        FileSync.fileNameFor(DateTime.now()).replaceFirst('.json', '.enc.json'),
      );
    } catch (e) {
      _say(e is FormatException ? e.message : 'Could not encrypt the backup.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ExpenseStore>();
    final smsNeedsAccess = store.smsMode == 'auto' && _smsBlocked;
    final vault = _vault;
    final colors = AppColors.of(context);

    return SettingsSwitchTheme(
      child: ListView(
        controller: widget.scrollController,
        padding: const EdgeInsets.fromLTRB(
          Spacing.screen,
          Spacing.sm,
          Spacing.screen,
          Spacing.block,
        ),
        // Paint a screen ahead so flings don't hit a build spike at the edge.
        scrollCacheExtent: const ScrollCacheExtent.pixels(600),
        children: [
          // ---------- profile ----------
          Semantics(
            button: true,
            label: 'Edit profile',
            child: AppCard(
              key: const Key('settings-account-card'),
              padding: const EdgeInsets.symmetric(vertical: Spacing.xs),
              onTap: () => _accountDialog(context, store),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Spacing.lg,
                  vertical: Spacing.sm,
                ),
                child: Row(
                  children: [
                    ProfileAvatar.fromStore(store, size: 56),
                    const SizedBox(width: Spacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            store.userName.isEmpty
                                ? 'Set your name'
                                : store.userName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.title.copyWith(
                              color: colors.textPrimary,
                            ),
                          ),
                          Text(
                            'Name and avatar',
                            style: AppType.caption.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: Spacing.sm),
                    const SettingsChevron(),
                  ],
                ),
              ),
            ),
          ),

          // ---------- general ----------
          const SettingsSectionTitle('General'),
          SettingsCard(
            children: [
              SettingsRow(
                key: const Key('settings-currency'),
                icon: AppIcons.currency,
                title: 'Display currency',
                trailing: _valueWithChevron(colors, store.currency),
                onTap: () => _currencyDialog(context, store),
              ),
              SettingsRow(
                key: const Key('settings-appearance'),
                icon: AppIcons.palette,
                title: 'Appearance',
                trailing: _valueWithChevron(colors, store.look.label),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const AppearanceScreen()),
                ),
              ),
              SettingsRow(
                icon: AppIcons.calendar,
                title: 'Calendar',
                note: store.calendarSystem == 'bs'
                    ? 'Calendar data for 2084 onward is an estimate and may '
                        'be corrected in an update.'
                    : null,
                trailing: PillSegments(
                  compact: true,
                  labels: const ['AD', 'BS'],
                  keys: const [
                    Key('settings-calendar-ad'),
                    Key('settings-calendar-bs'),
                  ],
                  selected: store.calendarSystem == 'bs' ? 1 : 0,
                  onChanged: (i) =>
                      store.setCalendarSystem(i == 0 ? 'ad' : 'bs'),
                ),
              ),
            ],
          ),

          // ---------- home ----------
          const SettingsSectionTitle('Home'),
          SettingsCard(
            children: [
              SettingsRow(
                key: const Key('settings-edit-home'),
                icon: AppIcons.customize,
                title: 'Edit home',
                trailing: const SettingsChevron(),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const EditHomeScreen()),
                ),
              ),
              SettingsRow(
                key: const Key('settings-edit-insights'),
                icon: AppIcons.insightChart,
                title: 'Edit insights',
                trailing: const SettingsChevron(),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const EditInsightsScreen(),
                  ),
                ),
              ),
              if (_android)
                SettingsRow(
                  key: const Key('settings-widgets'),
                  icon: AppIcons.widgets,
                  title: 'Widgets',
                  trailing: const SettingsChevron(),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const WidgetPickerScreen(),
                    ),
                  ),
                ),
              if (_android)
                SettingsSwitchRow(
                  switchKey: const Key('settings-review-notify'),
                  icon: AppIcons.review,
                  title: 'Monthly review',
                  subtitle: 'Reminds you on the 1st at 9:00',
                  value: store.reviewNotify,
                  onChanged: (v) async {
                    await store.setReviewNotify(v);
                    // Asks for notification permission when turned on.
                    if (v) await Reminders.refresh(store, askPermission: true);
                  },
                ),
            ],
          ),

          // ---------- money ----------
          const SettingsSectionTitle('Money'),
          SettingsCard(
            children: [
              SettingsRow(
                key: const Key('settings-accounts'),
                icon: paymentIconForType('wallet'),
                title: 'Payment methods',
                trailing: const SettingsChevron(),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const AccountsScreen()),
                ),
              ),
              SettingsRow(
                key: const Key('settings-auto-category'),
                icon: AppIcons.sparkle,
                title: 'Auto-category rules',
                trailing: const SettingsChevron(),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const CategoryRulesScreen(),
                  ),
                ),
              ),
            ],
          ),

          // ---------- privacy ----------
          const SettingsSectionTitle('Privacy'),
          SettingsCard(
            children: [
              SettingsSwitchRow(
                switchKey: const Key('settings-hide-balance'),
                icon: AppIcons.hidden,
                title: 'Hide amounts',
                value: store.hideBalance,
                onChanged: (v) => store.setHideBalance(v),
              ),
              SettingsSwitchRow(
                switchKey: const Key('settings-pin-lock'),
                icon: AppIcons.lock,
                title: 'PIN lock',
                value: vault?.isEnabled ?? false,
                onChanged: (on) {
                  if (vault == null) return;
                  _pinSheet(
                    vault,
                    on ? PinSheetMode.set : PinSheetMode.disable,
                  );
                },
              ),
              if (vault != null && vault.isEnabled)
                SettingsRow(
                  key: const Key('settings-change-pin'),
                  icon: AppIcons.password,
                  title: 'Change PIN',
                  trailing: const SettingsChevron(),
                  onTap: () => _pinSheet(vault, PinSheetMode.change),
                ),
              if (vault != null && vault.isEnabled && _bioSupported)
                SettingsSwitchRow(
                  switchKey: const Key('settings-fingerprint'),
                  icon: AppIcons.fingerprint,
                  title: 'Fingerprint',
                  value: vault.biometric,
                  onChanged: (v) => _toggleBio(vault, v),
                ),
            ],
          ),

          // ---------- backup ----------
          const SettingsSectionTitle('Backup'),
          SettingsCard(
            children: [
              SettingsRow(
                key: const Key('settings-export'),
                icon: AppIcons.upload,
                title: 'Export backup',
                onTap: () => _exportBackup(context, store),
              ),
              SettingsRow(
                key: const Key('settings-export-encrypted'),
                icon: AppIcons.password,
                title: 'Export encrypted backup',
                subtitle: 'Needs a passphrase',
                onTap: () => _exportEncrypted(context, store),
              ),
              SettingsSwitchRow(
                switchKey: const Key('settings-backup-receipts'),
                icon: AppIcons.gallery,
                title: 'Include receipts',
                subtitle: 'Photos make the backup larger',
                value: store.backupReceipts,
                onChanged: store.setBackupReceipts,
              ),
              if (_android)
                SettingsSwitchRow(
                  switchKey: const Key('settings-auto-backup'),
                  icon: AppIcons.autoBackup,
                  title: 'Auto backup',
                  subtitle: _autoBackupStatus(context),
                  value: autoBackup.on,
                  onChanged: (v) => !v
                      ? autoBackup.turnOff()
                      : autoBackup.folder.isEmpty
                      ? _autoBackupFolder(store)
                      : autoBackup.turnOn(store),
                ),
              if (_android && autoBackup.on)
                SettingsRow(
                  key: const Key('settings-auto-backup-folder'),
                  icon: AppIcons.folder,
                  title: 'Backup folder',
                  subtitle: autoBackup.problem?.text,
                  subtitleColor: colors.expense,
                  trailing: autoBackup.problem == null
                      ? _valueWithChevron(colors, autoBackup.folder)
                      : const SettingsChevron(),
                  onTap: () => _autoBackupFolder(store),
                ),
              SettingsRow(
                key: const Key('settings-import'),
                icon: AppIcons.download,
                title: 'Import backup',
                onTap: () async {
                  await importBackupFile(context, store);
                  _refreshReceiptUsage();
                },
              ),
              SettingsRow(
                key: const Key('settings-import-statement'),
                icon: AppIcons.statement,
                title: 'Import statement',
                subtitle: 'eSewa, or a CSV file from a bank or Dhadda',
                onTap: () => importStatement(context, store),
              ),
              FutureBuilder(
                future: _receiptUsage,
                builder: (context, snapshot) {
                  final usage = snapshot.data;
                  return SettingsRow(
                    key: const Key('settings-receipts'),
                    icon: AppIcons.receipt,
                    title: 'Receipts',
                    trailing: usage == null
                        ? null
                        : _valueWithChevron(
                            colors,
                            '${usage.count} photos · '
                            '${formatBytes(usage.bytes)}',
                            chevron: usage.count > 0,
                          ),
                    onTap: usage == null || usage.count == 0
                        ? null
                        : () => _clearReceipts(context),
                  );
                },
              ),
            ],
          ),

          // ---------- computer ----------
          const SettingsSectionTitle('Computer'),
          SettingsCard(
            children: [
              SettingsRow(
                key: const Key('settings-link-pc'),
                icon: AppIcons.computer,
                title: 'Link to PC',
                trailing: const SettingsChevron(),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => UseOnComputerScreen(host: _lanHost),
                  ),
                ),
              ),
            ],
          ),

          // ---------- SMS (Android only) ----------
          if (_android) ...[
            const SettingsSectionTitle('SMS'),
            SettingsCard(
              children: [
                SettingsRow(
                  icon: AppIcons.sms,
                  title: 'SMS import',
                  subtitle: smsNeedsAccess ? 'Needs permission' : null,
                  subtitleColor: colors.expense,
                  onTap: smsNeedsAccess ? () => _useAutoSms(store) : null,
                  trailing: PillSegments(
                    compact: true,
                    labels: const ['Manual', 'Auto'],
                    keys: const [
                      Key('settings-sms-manual'),
                      Key('settings-sms-auto'),
                    ],
                    selected: store.smsMode == 'auto' ? 1 : 0,
                    onChanged: (i) => i == 0
                        ? store.setSmsMode('manual')
                        : _useAutoSms(store),
                  ),
                ),
                SettingsRow(
                  key: const Key('settings-sms-senders'),
                  icon: AppIcons.block,
                  title: 'Allowed senders',
                  trailing: _valueWithChevron(
                    colors,
                    '${store.smsSenders.length}',
                  ),
                  onTap: () => showSmsSendersSheet(context),
                ),
                SettingsRow(
                  key: const Key('settings-sms-accounts'),
                  icon: AppIcons.wallet,
                  title: 'My accounts',
                  subtitle: 'Moves between these aren’t spending',
                  trailing: _valueWithChevron(
                    colors,
                    '${store.ownAccounts.length}',
                  ),
                  onTap: () => showMyAccountsSheet(context),
                ),
                SettingsRow(
                  key: const Key('settings-sms-scan'),
                  icon: AppIcons.sms,
                  title: 'Scan messages',
                  trailing: store.smsToCheck > 0
                      ? _valueWithChevron(
                          colors,
                          '${store.smsToCheck} to check',
                        )
                      : const SettingsChevron(),
                  onTap: () => _importSms(context, store),
                ),
              ],
            ),
          ],

          // ---------- about ----------
          const SettingsSectionTitle('About'),
          SettingsCard(
            children: [
              SettingsRow(
                key: const Key('settings-version'),
                icon: AppIcons.info,
                title: 'Dhadda $kAppVersion',
                subtitle: _builtOn(),
                trailing: const _UpdateMark(),
                onTap: () => appUpdates.state.value is UpdateNone
                    ? showWhatsNewSheet(
                        context,
                        version: latestWhatsNewVersion,
                        items: whatsNewFor(latestWhatsNewVersion)!,
                      )
                    : showUpdateCard(context),
              ),
              SettingsRow(
                key: const Key('settings-private'),
                icon: AppIcons.shield,
                title: 'Private by design',
                subtitle: 'Your data stays on this phone',
                trailing: const SettingsChevron(),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const PrivacyScreen()),
                ),
              ),
              SettingsRow(
                key: const Key('settings-licences'),
                icon: AppIcons.licences,
                title: 'Licences',
                trailing: const SettingsChevron(),
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: 'Dhadda',
                  applicationVersion: kAppVersion,
                ),
              ),
            ],
          ),

          // ---------- erase ----------
          const SizedBox(height: Spacing.xl),
          SettingsCard(
            children: [
              SettingsRow(
                key: const Key('settings-erase'),
                icon: AppIcons.deleteForever,
                destructive: true,
                title: 'Erase all data',
                trailing: const SettingsChevron(destructive: true),
                onTap: () => _erase(context, store),
              ),
            ],
          ),
        ],
      ),
    );
  }

  bool get _android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// "Dec 16, 2026" from the build stamp (`YYYY-MM-DD (version+build)`).
  String _builtOn() {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final d = DateTime.tryParse(kBuildStamp.substring(0, 10));
    if (d == null) return 'Built $kBuildStamp';
    return 'Built ${months[d.month - 1]} ${d.day}, ${d.year}';
  }

  /// A secondary value ("NPR", "12 photos · 3.4 MB") then the chevron.
  Widget _valueWithChevron(
    AppColors colors,
    String value, {
    bool chevron = true,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 160),
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.caption.copyWith(color: colors.textSecondary),
            ),
          ),
        ),
        if (chevron) ...[
          const SizedBox(width: Spacing.xs),
          const SettingsChevron(),
        ],
      ],
    );
  }

  /// One sheet for the account name and avatar. Tapping the account card,
  /// its avatar or the pencil all land here.
  Future<void> _accountDialog(BuildContext context, ExpenseStore store) =>
      showAccountAvatarSheet(context, store);

  /// Currency picker: the same card and rows as every other menu.
  Future<void> _currencyDialog(BuildContext context, ExpenseStore store) async {
    final picked = await pickCurrency(context, store);
    if (picked == null || !context.mounted) return;
    await store.setCurrency(picked);
    _say('Currency set to $picked.');
  }

  Future<void> _clearReceipts(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear all receipts?'),
        content: const Text(
          'This deletes every receipt photo on this phone. Entries and '
          'amounts are not affected.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Last chance'),
        content: const Text('There is no undo for deleted photos.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete photos'),
          ),
        ],
      ),
    );
    if (sure != true || !context.mounted) return;
    await (await ReceiptStore.create()).clearAll();
    if (!context.mounted) return;
    _refreshReceiptUsage();
    _say('All receipts cleared.');
  }


  // ---------- PIN (4 digits) ----------

  /// Set, change or disable through the one PIN sheet; the sheet does the
  /// vault calls, the checks and the attempt throttle.
  Future<void> _pinSheet(PinVault vault, PinSheetMode mode) async {
    final result = await showPinPadSheet(context, vault: vault, mode: mode);
    if (!mounted || result == null) return;
    setState(() {});
    _say(switch (result) {
      PinSheetResult.enabled => 'PIN lock enabled.',
      PinSheetResult.changed => 'PIN changed.',
      PinSheetResult.disabled => 'PIN lock disabled.',
    });
  }

  Future<void> _toggleBio(PinVault vault, bool on) async {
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
    await vault.setBiometric(on);
    setState(() {});
    _say(on ? 'Fingerprint unlock on.' : 'Fingerprint unlock off.');
  }

  /// Opt-in SMS import: the shared helper is also used by Home's overflow
  /// menu, so both entry points keep the same permission/confirm flow.
  Future<void> _importSms(BuildContext context, ExpenseStore store) async {
    await scanSmsNow(context, store);
    // It may have just been given, or refused.
    await _checkSms();
  }

  Future<void> _erase(BuildContext context, ExpenseStore store) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Erase everything?'),
        content: const Text(
          'Everything on this phone will be deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Erase'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Last chance'),
        content: const Text(
          'There is no undo. This also removes the app lock (PIN/biometric) '
          'and all settings. Really erase?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Erase everything'),
          ),
        ],
      ),
    );
    if (sure != true || !context.mounted) return;
    await store.eraseAll();
    if (context.mounted) {
      AppSnackBar.show(context, 'All data erased.');
    }
  }
}

/// The end of the version row: a dot before the chevron while a newer version
/// is waiting.
class _UpdateMark extends StatelessWidget {
  const _UpdateMark();

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<UpdateState>(
    valueListenable: appUpdates.state,
    builder: (context, state, chevron) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (state is! UpdateNone) ...[
          Semantics(
            label: 'Update available',
            child: Container(
              key: const Key('settings-update-dot'),
              width: DesignTokens.noticeDot,
              height: DesignTokens.noticeDot,
              decoration: BoxDecoration(
                color: AppColors.of(context).accent,
                shape: BoxShape.circle,
              ),
            ),
          ),
          const SizedBox(width: Spacing.xs),
        ],
        chevron!,
      ],
    ),
    child: const SettingsChevron(),
  );
}
