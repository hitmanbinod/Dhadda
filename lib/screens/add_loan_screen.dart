import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_dates.dart';
import '../format.dart';
import '../store.dart';
import '../sync/reminders.dart';
import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../widgets/account_switcher_sheet.dart';
import '../widgets/app_card.dart';
import '../widgets/app_chip.dart';
import '../widgets/form/form.dart';
import '../widgets/segmented_tabs.dart';

/// Full-screen replacement for the old new-loan dialog. Uses the existing
/// loan store methods and validation only; all other loan dialogs are intact.
class AddLoanScreen extends StatefulWidget {
  const AddLoanScreen({
    super.key,
    required this.store,
    this.initialBorrowed = false,
  });

  final ExpenseStore store;
  final bool initialBorrowed;

  @override
  State<AddLoanScreen> createState() => _AddLoanScreenState();
}

class _AddLoanScreenState extends State<AddLoanScreen> {
  static const _maxPeopleChips = 6;

  final TextEditingController _person = TextEditingController();
  final TextEditingController _amount = TextEditingController();
  final TextEditingController _note = TextEditingController();
  TextEditingController? _personField;

  late bool _borrowed;
  late String _ledgerId;
  DateTime _date = DateTime.now();
  bool _remind = false;
  DateTime _remindDate = DateTime.now().add(const Duration(days: 1));
  TimeOfDay _remindTime = const TimeOfDay(hour: 9, minute: 0);
  bool _exactAlarmsOk = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _borrowed = widget.initialBorrowed;
    _ledgerId = widget.store.currentLedgerId;
    _checkAlarms();
  }

  @override
  void dispose() {
    _person.dispose();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _checkAlarms() async {
    final ok = await Reminders.canUseExactAlarms();
    if (mounted) setState(() => _exactAlarmsOk = ok);
  }

  List<String> get _people {
    final sorted = [...widget.store.loans]
      ..sort((a, b) => b.dateLent.compareTo(a.dateLent));
    final seen = <String>{};
    final names = <String>[];
    for (final loan in sorted) {
      final name = loan.person.trim();
      if (name.isEmpty || !seen.add(name)) continue;
      names.add(name);
      if (names.length == _maxPeopleChips) break;
    }
    return names;
  }

  String get _name => _person.text.trim();

  Future<void> _save() async {
    final value = parseAmount(_amount.text);
    if (_name.isEmpty || value == null) {
      setState(() => _error = 'Need a name and a valid amount');
      return;
    }
    setState(() => _error = null);

    final store = widget.store;
    final before = store.loans.map((l) => l.id).toSet();
    if (_borrowed) {
      await store.addBorrow(
        person: _name,
        amount: value,
        date: _date,
        note: _note.text.trim(),
        ledgerId: _ledgerId,
      );
    } else {
      await store.addLoan(
        person: _name,
        amount: value,
        date: _date,
        note: _note.text.trim(),
        ledgerId: _ledgerId,
      );
    }
    if (_remind) {
      final created = store.loans.where((l) => !before.contains(l.id));
      if (created.isNotEmpty) {
        await store.setReminderAt(
          created.last.id,
          DateTime(
            _remindDate.year,
            _remindDate.month,
            _remindDate.day,
            _remindTime.hour,
            _remindTime.minute,
          ),
        );
      }
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _pickAccount() async {
    final picked = await AccountSwitcherSheet.pick(
      context,
      widget.store,
      _ledgerId,
    );
    if (picked != null && mounted) setState(() => _ledgerId = picked);
  }

  Future<void> _pickDate() async {
    final picked = await showAppDatePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDate: _date,
    );
    if (picked != null && mounted) setState(() => _date = picked);
  }

  Future<void> _pickRemindDate() async {
    final picked = await showAppDatePicker(
      context: context,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDate: _remindDate,
    );
    if (picked != null && mounted) setState(() => _remindDate = picked);
  }

  Future<void> _pickRemindTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _remindTime,
    );
    if (picked != null && mounted) setState(() => _remindTime = picked);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final store = widget.store;
    return Scaffold(
      backgroundColor: colors.background,
      body: FormScaffold(
        title: _borrowed ? 'Borrow money' : 'Lend money',
        saveLabel: 'Save loan',
        onSave: _save,
        saveCaption: _error == null
            ? null
            : Text(
                _error!,
                style: AppType.caption.copyWith(
                  fontSize: DesignTokens.formAmountCaptionSize,
                  color: colors.expense,
                ),
              ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: Spacing.md),
            SegmentedTabs(
              labels: const ['Lent', 'Borrowed'],
              selectedIndex: _borrowed ? 1 : 0,
              onChanged: (index) => setState(() => _borrowed = index == 1),
            ),
            const SizedBox(height: Spacing.lg),
            AmountField(
              controller: _amount,
              symbol: store.currencySymbol,
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => FocusScope.of(context).nextFocus(),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
            ),
            const SizedBox(height: Spacing.xl),
            Semantics(
              header: true,
              child: Text(
                'Person',
                style: AppType.title.copyWith(
                  fontSize: DesignTokens.formTitleSize,
                  color: colors.textPrimary,
                ),
              ),
            ),
            const SizedBox(height: Spacing.md),
            _personCard(colors),
            if (_people.isNotEmpty) ...[
              const SizedBox(height: Spacing.md),
              _peopleChips(),
            ],
            const SizedBox(height: Spacing.xl),
            _detailsCard(colors),
            const SizedBox(height: Spacing.xl),
          ],
        ),
      ),
    );
  }

  Widget _personCard(AppColors colors) {
    final name = _name;
    final initials = name
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .map((part) => part[0].toUpperCase())
        .take(2)
        .join();
    return AppCard(
      child: SizedBox(
        height: DesignTokens.formRowHeight,
        child: Row(
          children: [
            Container(
              width: DesignTokens.lentSummaryTile,
              height: DesignTokens.lentSummaryTile,
              decoration: BoxDecoration(
                color: colors.accent.withValues(
                  alpha: DesignTokens.lentTileFillAlpha,
                ),
                shape: BoxShape.circle,
              ),
              child: Center(
                child: initials.isEmpty
                    ? Icon(
                        Icons.person_rounded,
                        size: DesignTokens.lentSummaryIcon,
                        color: colors.accent,
                      )
                    : Text(
                        initials,
                        style: AppType.body.copyWith(
                          fontSize: DesignTokens.formDetailLabelSize,
                          fontWeight: FontWeight.w600,
                          color: colors.accent,
                        ),
                      ),
              ),
            ),
            const SizedBox(width: DesignTokens.formRowGap),
            Expanded(
              child: Autocomplete<String>(
                optionsBuilder: (value) {
                  final names = _people;
                  final query = value.text.trim().toLowerCase();
                  if (query.isEmpty) return names;
                  return names
                      .where((n) => n.toLowerCase().contains(query));
                },
                displayStringForOption: (option) => option,
                onSelected: (option) {
                  _person.text = option;
                  setState(() {});
                },
                fieldViewBuilder: (ctx, controller, focus, onSubmit) {
                  _personField = controller;
                  return TextField(
                    controller: controller,
                    focusNode: focus,
                    textCapitalization: TextCapitalization.words,
                    onSubmitted: (_) => onSubmit(),
                    onChanged: (value) {
                      _person.text = value;
                      setState(() {});
                    },
                    cursorColor: colors.accent,
                    style: AppType.body.copyWith(
                      fontSize: DesignTokens.formDetailLabelSize,
                      color: colors.textPrimary,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Person name',
                      hintStyle: AppType.body.copyWith(
                        fontSize: DesignTokens.formDetailLabelSize,
                        color: colors.textSecondary,
                      ),
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                  );
                },
                optionsViewBuilder: (ctx, onSelected, options) {
                  return Align(
                    alignment: Alignment.topLeft,
                    child: Material(
                      type: MaterialType.transparency,
                      child: Container(
                        padding: const EdgeInsets.all(DesignTokens.menuPadding),
                        decoration: BoxDecoration(
                          color: colors.surface2,
                          borderRadius: BorderRadius.circular(
                            DesignTokens.menuRadius,
                          ),
                          border: Border.all(color: colors.cardBorder),
                          boxShadow: [
                            BoxShadow(
                              color: colors.shadow.withValues(
                                alpha: DesignTokens.menuShadowAlpha,
                              ),
                              blurRadius: DesignTokens.menuShadowBlur,
                              offset: Offset(0, DesignTokens.menuShadowY),
                            ),
                          ],
                        ),
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: options.length,
                          itemBuilder: (context, index) {
                            final option = options.elementAt(index);
                            return InkWell(
                              onTap: () => onSelected(option),
                              child: SizedBox(
                                height: DesignTokens.menuItemHeight,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal:
                                        DesignTokens.menuItemPaddingX,
                                  ),
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      option,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppType.body.copyWith(
                                        fontSize: DesignTokens.menuLabelSize,
                                        color: colors.textPrimary,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _peopleChips() {
    final people = _people;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < people.length; i++) ...[
            if (i > 0) const SizedBox(width: AppChip.gap),
            AppChip(
              label: people[i],
              onTap: () {
                Haptics.selection();
                _personField?.text = people[i];
                _person.text = people[i];
                setState(() {});
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _detailsCard(AppColors colors) {
    return FormGroupCard(
      children: [
        FormRow(
          icon: Icons.calendar_today_outlined,
          child: InkWell(
            onTap: _pickDate,
            child: SizedBox(
              height: DesignTokens.formRowHeight,
              child: Row(
                children: [
                  Text(
                    _borrowed ? 'Borrowed on' : 'Lent on',
                    style: AppType.body.copyWith(
                      fontSize: DesignTokens.formDetailLabelSize,
                      color: colors.textSecondary,
                    ),
                  ),
                  const SizedBox(width: DesignTokens.formRowGap),
                  Expanded(
                    child: Text(
                      dayStr(_date),
                      textAlign: TextAlign.end,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.body.copyWith(
                        fontSize: DesignTokens.formDetailLabelSize,
                        fontWeight: FontWeight.w500,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        FormRow(
          icon: Icons.account_balance_outlined,
          child: InkWell(
            key: const Key('add-loan-account-row'),
            onTap: _pickAccount,
            child: Row(
              children: [
                Text(
                  'Account',
                  style: AppType.body.copyWith(
                    fontSize: DesignTokens.formDetailLabelSize,
                    fontWeight: FontWeight.w500,
                    color: colors.textPrimary,
                  ),
                ),
                const Spacer(),
                Flexible(
                  child: Text(
                    widget.store.ledgerOf(_ledgerId).name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: AppType.body.copyWith(
                      fontSize: DesignTokens.formDetailLabelSize,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: Spacing.xs),
                Icon(
                  Icons.keyboard_arrow_down,
                  size: DesignTokens.formRowIcon,
                  color: colors.textSecondary,
                ),
              ],
            ),
          ),
        ),
        FormRow(
          icon: Icons.notifications_none_outlined,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Remind me',
                      style: AppType.body.copyWith(
                        fontSize: DesignTokens.formDetailLabelSize,
                        fontWeight: FontWeight.w500,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                  Switch(
                    value: _remind,
                    onChanged: (value) => setState(() => _remind = value),
                  ),
                ],
              ),
              Text(
                (_borrowed ? 'To return to $_name' : 'To ask $_name').trim(),
                style: AppType.caption.copyWith(
                  fontSize: DesignTokens.chipLabelSize,
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        if (_remind)
          _remindDateTimeRow(colors),
        if (_remind && !_exactAlarmsOk)
          _alarmGuidance(colors),
        FormRow(
          icon: Icons.notes_outlined,
          child: TextField(
            controller: _note,
            minLines: 1,
            maxLines: 4,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _save(),
            cursorColor: colors.accent,
            style: AppType.body.copyWith(
              fontSize: DesignTokens.formNoteSize,
              color: colors.textPrimary,
            ),
            decoration: InputDecoration(
              hintText: 'Note (optional)',
              hintStyle: AppType.body.copyWith(
                fontSize: DesignTokens.formNoteSize,
                color: colors.textSecondary,
              ),
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              isDense: false,
              contentPadding: const EdgeInsets.symmetric(
                vertical: DesignTokens.formNotePadV,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _remindDateTimeRow(AppColors colors) {
    return SizedBox(
      height: DesignTokens.formRowHeight,
      child: Row(
        children: [
          Expanded(
            child: _half(
              colors,
              Icons.calendar_today_outlined,
              dayStr(_remindDate),
              _pickRemindDate,
            ),
          ),
          Container(
            width: DesignTokens.formDividerWidth,
            height: DesignTokens.formDetailDividerHeight,
            color: colors.hairline,
          ),
          Expanded(
            child: _half(
              colors,
              Icons.schedule,
              _remindTime.format(context),
              _pickRemindTime,
            ),
          ),
        ],
      ),
    );
  }

  Widget _half(
    AppColors colors,
    IconData icon,
    String label,
    VoidCallback onTap,
  ) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.lg,
          vertical: Spacing.xs,
        ),
        child: Row(
          children: [
            Icon(icon, size: DesignTokens.formRowIcon, color: colors.textSecondary),
            const SizedBox(width: DesignTokens.formRowGap),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.body.copyWith(
                  fontSize: DesignTokens.formDetailLabelSize,
                  color: colors.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _alarmGuidance(AppColors colors) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Spacing.lg,
        Spacing.md,
        Spacing.lg,
        Spacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'For on-time reminders, allow “Alarms & reminders” for Dhadda in '
            'system settings. Without it, reminders may arrive late.',
            style: AppType.caption.copyWith(
              fontSize: DesignTokens.chipLabelSize,
              color: colors.textSecondary,
            ),
          ),
          TextButton(
            onPressed: () =>
                unawaited(Reminders.requestExactAlarmAccess()),
            child: const Text('Open settings'),
          ),
        ],
      ),
    );
  }
}
