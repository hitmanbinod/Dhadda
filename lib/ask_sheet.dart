import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'format.dart';
import 'screens/lock_screen.dart';
import 'security.dart';
import 'theme/app_icons.dart';
import 'theme/app_theme.dart';
import 'theme/category_emoji.dart';
import 'theme/looks.dart';
import 'theme/palette.dart';
import 'theme/tokens.dart';
import 'widgets/category_grid.dart';
import 'widgets/category_picker_sheet.dart';
import 'widgets/form/form.dart';
import 'widgets/settings_row.dart';

const _channel = MethodChannel('expense/ask_sheet');

/// "What was this for?" over whatever is on screen (AskActivity.kt). This
/// engine has no store: it shows what the one that has says, and hands the
/// answer back as a job.
@pragma('vm:entry-point')
void askSheetMain() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AskSheetApp());
}

class AskSheetApp extends StatefulWidget {
  const AskSheetApp({super.key});

  @override
  State<AskSheetApp> createState() => _AskSheetAppState();
}

class _AskSheetAppState extends State<AskSheetApp> {
  /// What "describe" answered; null until it has.
  Map<Object?, Object?>? _payment;
  PinVault? _vault;
  bool _locked = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final vault = await PinVault.open();
    final payment = await _channel.invokeMethod<Map<Object?, Object?>>(
      'payment',
    );
    // Gone: answered in the app, or the message was deleted.
    if (payment == null) return _close();
    CategoryEmoji.values.addAll(
      (payment['emoji'] as Map<Object?, Object?>).cast<String, String>(),
    );
    setDisplaySymbol(payment['symbol'] as String);
    if (!mounted) return;
    setState(() {
      _payment = payment;
      _vault = vault;
      _locked = vault.isEnabled;
    });
    if (vault.isEnabled && vault.biometric) {
      if (await unlockWithBiometrics(vault) && mounted) {
        setState(() => _locked = false);
      }
    }
  }

  Future<void> _close() => _channel.invokeMethod<void>('close');

  @override
  Widget build(BuildContext context) {
    final payment = _payment;
    final theme =
        (payment?['theme'] as Map<Object?, Object?>?) ?? const {};
    final seed = theme['seed'] as int?;
    ThemeData build(Brightness brightness) => AppTheme.build(
      seed == null ? null : Color(seed),
      brightness,
      look: AppLook.fromId(theme['look']),
      pureBlack: theme['pureBlack'] == true,
      font: AppFont.fromId(theme['font']),
    );
    return MaterialApp(
      title: 'Dhadda',
      debugShowCheckedModeBanner: false,
      color: Colors.transparent,
      theme: build(Brightness.light),
      darkTheme: build(Brightness.dark),
      themeMode: switch (theme['mode']) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      },
      themeAnimationStyle: AnimationStyle.noAnimation,
      home: payment == null
          ? const SizedBox.shrink()
          : _locked
          ? LockedScreen(
              vault: _vault!,
              onUnlock: () => setState(() => _locked = false),
            )
          : AskSheetHost(payment: payment),
    );
  }
}

/// Opens the sheet over a clear page, sends what was chosen and closes.
class AskSheetHost extends StatefulWidget {
  const AskSheetHost({super.key, required this.payment});

  final Map<Object?, Object?> payment;

  @override
  State<AskSheetHost> createState() => _AskSheetHostState();
}

class _AskSheetHostState extends State<AskSheetHost> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

  Future<void> _open() async {
    if (!mounted) return;
    final chosen = await showModalBottomSheet<Map<String, Object?>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.of(context).surface2,
      barrierColor: SheetStyle.scrimOf(context),
      shape: SheetStyle.shape(context),
      builder: (_) => AskSheet(payment: widget.payment),
    );
    if (chosen != null) {
      // Not waited for: the job is queued on the phone's side.
      unawaited(
        _channel.invokeMethod<void>(
          'job',
          jsonEncode({
            'key': widget.payment['key'],
            'date': widget.payment['date'],
            ...chosen,
          }),
        ),
      );
    }
    await _channel.invokeMethod<void>('close');
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

/// The sheet itself. Pops the job for the choice, without its payment.
class AskSheet extends StatelessWidget {
  const AskSheet({super.key, required this.payment});

  final Map<Object?, Object?> payment;

  Future<void> _new(BuildContext context, List<Category> categories) async {
    final choice = await askCategory(context, categories.map((c) => c.name));
    if (choice == null || choice.name.isEmpty || !context.mounted) return;
    Navigator.of(context).pop(<String, Object?>{
      'do': 'newCategory',
      'name': choice.name,
      'icon': choice.emoji == null ? choice.iconCodePoint : null,
      'color': choice.colorValue,
      'emoji': choice.emoji,
    });
  }

  @override
  Widget build(BuildContext context) {
    final categories = [
      for (final map in payment['categories'] as List<Object?>)
        Category.fromJson((map as Map<Object?, Object?>).cast()),
    ];
    void pop(Map<String, Object?> job) => Navigator.of(context).pop(job);
    return FormSheetShell(
      title: 'What was this for?',
      subtitle: payment['subtitle'] as String,
      footer: null,
      children: [
        CategoryTiles(
          categories: categories,
          selectedId: payment['selected'] as String?,
          onPick: (id) => pop({'do': 'answer', 'cat': id}),
          onNew: () => _new(context, categories),
        ),
        const SizedBox(height: Spacing.lg),
        SettingsCard(
          children: [
            SettingsRow(
              key: const Key('ask-moved'),
              icon: AppIcons.movedMoney,
              title: 'Moved between my accounts',
              titleMaxLines: 2,
              onTap: () => pop({'do': 'moved'}),
            ),
            SettingsRow(
              key: const Key('ask-skip'),
              icon: AppIcons.block,
              title: payment['income'] == true
                  ? 'Not an income'
                  : 'Not an expense',
              titleMaxLines: 2,
              onTap: () => pop({'do': 'skip'}),
            ),
          ],
        ),
      ],
    );
  }
}
