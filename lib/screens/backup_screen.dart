import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_dates.dart';
import '../receipts.dart';
import '../store.dart';
import '../sync/auto_backup.dart';
import '../sync/backup_crypto.dart';
import '../sync/backup_receipts.dart';
import '../sync/backup_save.dart';
import '../sync/file_sync.dart';
import '../sync/statement_import.dart';
import '../theme/app_icons.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/backup_import.dart';
import '../widgets/backup_password.dart';
import '../widgets/page_top_bar.dart';
import '../widgets/settings_row.dart';

/// Off the UI thread: photos make this take seconds.
Future<String> _encryptBackup((String, String) input) =>
    BackupCrypto.encrypt(input.$1, input.$2);

/// Settings > Backup: files out, auto backup, files in, and the receipt photos.
class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key});

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen>
    with WidgetsBindingObserver {
  final ScrollController _scroll = ScrollController();

  static bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    autoBackup.addListener(_onAutoBackup);
    if (_android) autoBackup.check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    autoBackup.removeListener(_onAutoBackup);
    _scroll.dispose();
    super.dispose();
  }

  void _onAutoBackup() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _android) autoBackup.check();
  }

  void _say(String msg) {
    if (!mounted) return;
    AppSnackBar.show(context, msg);
  }

  /// What an export holds: everything recorded, with its pictures. Null when
  /// one could not be read (told).
  Future<String?> _backupJson(ExpenseStore store) async {
    try {
      return await backupText(store);
    } catch (_) {
      _say(
        store.backupReceipts
            ? 'Could not add the receipts. Switch off Include receipts to '
                  'export without them.'
            : 'Could not add the pictures. Try again.',
      );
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

  /// On while the key is being made from the password, which takes a moment.
  bool _encrypting = false;

  Future<void> _encryptAutoBackups(ExpenseStore store) async {
    final pw = await askBackupPassword(
      context,
      confirm: true,
      title: 'Encrypt auto backups',
      subtitle:
          'You need this password to restore them. If you forget it, nobody '
          'can open them.',
    );
    if (pw == null || !mounted) return;
    setState(() => _encrypting = true);
    try {
      await autoBackup.encrypt(store, pw);
    } catch (_) {
      _say('Could not encrypt the backups. Nothing was changed.');
    }
    if (mounted) setState(() => _encrypting = false);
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


  @override
  Widget build(BuildContext context) {
    final store = context.watch<ExpenseStore>();
    final colors = AppColors.of(context);
    return Scaffold(
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            PageTopBar(
              backKey: const Key('backup-back'),
              title: 'Backup',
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
                    SettingsCard(children: _exportRows(store)),
                    if (_android) ...[
                      const SettingsSectionTitle('Automatic'),
                      SettingsCard(children: _autoRows(store, colors)),
                    ],
                    const SettingsSectionTitle('Import'),
                    SettingsCard(children: _importRows(store)),
                    const SettingsSectionTitle('Storage'),
                    SettingsCard(children: [_receiptsRow()]),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _exportRows(ExpenseStore store) => [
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
  ];

  List<Widget> _autoRows(ExpenseStore store, AppColors colors) => [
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
    if (autoBackup.on)
      SettingsRow(
        key: const Key('settings-auto-backup-folder'),
        icon: AppIcons.folder,
        title: 'Backup folder',
        subtitle: autoBackup.problem?.text,
        subtitleColor: colors.expense,
        trailing: autoBackup.problem == null
            ? SettingsValue(autoBackup.folder)
            : const SettingsChevron(),
        onTap: () => _autoBackupFolder(store),
      ),
    if (autoBackup.on)
      SettingsSwitchRow(
        switchKey: const Key('settings-auto-backup-encrypt'),
        icon: AppIcons.password,
        title: 'Encrypt auto backups',
        subtitle: autoBackup.encrypted || _encrypting
            ? 'Your password opens them'
            : 'Protect them with a password',
        value: autoBackup.encrypted || _encrypting,
        onChanged: (v) => _encrypting
            ? null
            : v
            ? _encryptAutoBackups(store)
            : autoBackup.stopEncrypting(),
      ),
  ];

  List<Widget> _importRows(ExpenseStore store) => [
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
  ];

  Widget _receiptsRow() => FutureBuilder(
    future: _receiptUsage,
    builder: (context, snapshot) {
      final usage = snapshot.data;
      return SettingsRow(
        key: const Key('settings-receipts'),
        icon: AppIcons.receipt,
        title: 'Receipts',
        trailing: usage == null
            ? null
            : SettingsValue(
                '${usage.count} photos · ${formatBytes(usage.bytes)}',
                chevron: usage.count > 0,
              ),
        onTap: usage == null || usage.count == 0
            ? null
            : () => _clearReceipts(context),
      );
    },
  );
}
