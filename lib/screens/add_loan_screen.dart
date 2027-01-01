import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/app_icons.dart';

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
import '../widgets/app_filter_chip.dart';
import '../widgets/choice_grid.dart';
import '../widgets/form/form.dart';
import '../widgets/group_widgets.dart';
import '../widgets/popup_menu.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/segmented_tabs.dart';

/// The form for money lent or borrowed: a new loan, or with [AddLoanScreen.loan]
/// a correction of one.
class AddLoanScreen extends StatefulWidget {
  const AddLoanScreen({
    super.key,
    required this.store,
    this.initialBorrowed = false,
    this.loan,
  });

  final ExpenseStore store;
  final bool initialBorrowed;

  /// The loan to edit. Its repayments, top-ups and reminder are not part of
  /// this form; the Ledger changes them.
  final Loan? loan;

  @override
  State<AddLoanScreen> createState() => _AddLoanScreenState();
}

class _AddLoanScreenState extends State<AddLoanScreen> {
  static const _maxPeopleChips = 6;

  final TextEditingController _person = TextEditingController();
  final TextEditingController _amount = TextEditingController();
  final TextEditingController _note = TextEditingController();
  final TextEditingController _remindDateCtrl = TextEditingController();
  final TextEditingController _remindTimeCtrl = TextEditingController();
  TextEditingController? _personField;

  /// The amount as first filled in: left alone, the loan keeps it exactly.
  String? _initialAmountText;

  late bool _borrowed;
  late String _ledgerId;
  DateTime _date = DateTime.now();
  bool _remind = false;
  DateTime _remindDate = DateTime.now().add(const Duration(days: 1));
  TimeOfDay _remindTime = const TimeOfDay(hour: 9, minute: 0);
  bool _exactAlarmsOk = true;

  @override
  void initState() {
    super.initState();
    final loan = widget.loan;
    _borrowed = loan?.isBorrowed ?? widget.initialBorrowed;
    _ledgerId = loan?.ledgerId ?? widget.store.currentLedgerId;
    if (loan != null) {
      _person.text = loan.person;
      _amount.text = _initialAmountText = amountInputText(loan.lent);
      _note.text = loan.note;
      _date = DateTime.fromMillisecondsSinceEpoch(loan.dateLent);
    }
    _checkAlarms();
  }

  @override
  void dispose() {
    _person.dispose();
    _amount.dispose();
    _note.dispose();
    _remindDateCtrl.dispose();
    _remindTimeCtrl.dispose();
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

  /// Why Save is off, with a full stop; null when the form can be saved.
  String? get _problem {
    if (_name.isEmpty) return 'Add the person\'s name.';
    final value = _value;
    if (value == null) return 'Enter an amount above 0.';
    return widget.loan == null ? null : _editProblem(widget.loan!, value);
  }

  double? get _value =>
      widget.loan != null && _amount.text == _initialAmountText
      ? widget.loan!.lent
      : readAmount(_amount.text);

  /// What a correction may not do: go below what has come back already, or
  /// break the split of an expense the loan belongs to.
  String? _editProblem(Loan loan, double value) {
    final store = widget.store;
    String shown(num cents) => money(cents / 100);
    final least = moneyCents(loan.returned) - moneyCents(loan.extraLent);
    if (moneyCents(value) < least) {
      return '${shown(least)} is already repaid. Enter at least that.';
    }
    final of = loan.splitOf;
    if (of == null) return null;
    final others = store.splitsOf(of).where((l) => l.id != loan.id);
    if (others.any(
      (l) => l.person.trim().toLowerCase() == _name.toLowerCase(),
    )) {
      return '$_name is already in this split.';
    }
    final expense = store.transactions.where((t) => t.id == of).firstOrNull;
    if (expense == null) return null;
    final most = others.fold(
      moneyCents(expense.amount),
      (left, l) => left - moneyCents(l.lent),
    );
    return moneyCents(value) > most
        ? 'This split has ${shown(most)} left. Enter at most that.'
        : null;
  }

  Future<void> _save() async {
    final value = _value;
    if (_problem != null || value == null) return;

    final store = widget.store;
    final loan = widget.loan;
    if (loan != null) {
      final saved = await store.updateLoan(
        loan.id,
        person: _name,
        amount: value,
        date: _date,
        note: _note.text.trim(),
        borrowed: _borrowed,
        ledgerId: _ledgerId,
      );
      if (saved && mounted) Navigator.of(context).pop();
      return;
    }
    final before = store.loans.map((l) => l.id).toSet();
    final bool saved;
    if (_borrowed) {
      saved = await store.addBorrow(
        person: _name,
        amount: value,
        date: _date,
        note: _note.text.trim(),
        ledgerId: _ledgerId,
      );
    } else {
      saved = await store.addLoan(
        person: _name,
        amount: value,
        date: _date,
        note: _note.text.trim(),
        ledgerId: _ledgerId,
      );
    }
    // The form stays as it is, to try again. The shell says it failed.
    if (!saved) return;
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
        // Not awaited: Android's question must not hold up the form.
        unawaited(Reminders.refresh(store, askPermission: true));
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
      firstDate: _date.isBefore(DateTime(2020)) ? _date : DateTime(2020),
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
        title: widget.loan != null
            ? 'Edit loan'
            : _borrowed
            ? 'Borrow money'
            : 'Lend money',
        saveLabel: 'Save',
        onSave: _problem == null ? _save : null,
        saveCaption: _problem == null
            ? null
            : Text(
                _problem!,
                style: AppType.caption.copyWith(
                  fontSize: DesignTokens.formAmountCaptionSize,
                  color: colors.expense,
                ),
              ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: Spacing.md),
            // A share of an expense is always money lent.
            if (widget.loan?.splitOf == null) ...[
              SegmentedTabs(
                labels: const ['Lend', 'Borrow'],
                selectedIndex: _borrowed ? 1 : 0,
                onChanged: (index) => setState(() => _borrowed = index == 1),
              ),
              const SizedBox(height: Spacing.lg),
            ],
            AmountField(
              controller: _amount,
              symbol: store.currencySymbol,
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => FocusScope.of(context).nextFocus(),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: Spacing.xl),
            const FormSectionTitle('Person'),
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
    return AppCard(
      child: SizedBox(
        height: DesignTokens.formRowHeight,
        child: Row(
          children: [
            // The avatar the loan row will show for this person.
            ProfileAvatar(
              name: _name.isEmpty ? '?' : _name,
              size: DesignTokens.lentAvatar,
              style: 'initial',
              showRing: false,
            ),
            const SizedBox(width: DesignTokens.formRowGap),
            Expanded(
              child: Autocomplete<String>(
                initialValue: TextEditingValue(text: _person.text),
                optionsBuilder: (value) {
                  final names = _people;
                  final query = value.text.trim().toLowerCase();
                  if (query.isEmpty) return names;
                  return names.where((n) => n.toLowerCase().contains(query));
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
                      // 13dp above and below the line make the field itself a 48dp
                      // target; the row stays 56dp.
                      contentPadding: EdgeInsets.symmetric(vertical: 13),
                    ),
                  );
                },
                optionsViewBuilder: (ctx, onSelected, options) => Align(
                  alignment: Alignment.topLeft,
                  child: MenuSurface(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final option in options)
                          PopupMenuRow(
                            label: option,
                            reserveIconSlot: false,
                            onTap: () => onSelected(option),
                          ),
                      ],
                    ),
                  ),
                ),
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
            if (i > 0) const SizedBox(width: AppFilterChip.gap),
            AppFilterChip(
              label: people[i],
              largeTarget: true,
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
          key: const Key('add-loan-date-row'),
          icon: AppIcons.calendar,
          onTap: _pickDate,
          child: GroupField(label: 'Date', value: dayStr(_date)),
        ),
        FormRow(
          key: const Key('add-loan-account-row'),
          icon: renderPaymentIcon('bank'),
          onTap: _pickAccount,
          child: GroupField(
            label: 'Account',
            value: widget.store.ledgerOf(_ledgerId).name,
          ),
        ),
        if (widget.loan == null)
          FormRow(
            icon: AppIcons.reminder,
            // One node: "Remind me, switch, off" with its caption.
            child: MergeSemantics(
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
                            fontWeight: FontWeight.w500,
                            color: colors.textPrimary,
                          ),
                        ),
                      ),
                      Switch(
                        key: const Key('add-loan-remind'),
                        value: _remind,
                        onChanged: (value) => setState(() => _remind = value),
                      ),
                    ],
                  ),
                  Text(
                    (_borrowed ? 'To return to $_name' : 'To ask $_name')
                        .trim(),
                    style: AppType.caption.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (_remind) _remindDateTimeRow(colors),
        if (_remind && !_exactAlarmsOk) _alarmGuidance(colors),
        FormRow(
          icon: AppIcons.note,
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
              hintText: 'Note',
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

  /// Date and Time side by side, the same fields the Ledger sheets use.
  Widget _remindDateTimeRow(AppColors colors) {
    _remindDateCtrl.text = dayStr(_remindDate);
    _remindTimeCtrl.text = _remindTime.format(context);
    Widget field(
      Key key,
      String label,
      IconData icon,
      TextEditingController c,
      VoidCallback onTap,
    ) {
      return Expanded(
        child: InkWell(
          key: key,
          onTap: onTap,
          child: IgnorePointer(
            child: FormSheetField(
              label: label,
              controller: c,
              trailingIcon: icon,
              trailingIconColor: colors.textSecondary,
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.lg,
        vertical: Spacing.sm,
      ),
      child: Row(
        children: [
          field(
            const Key('add-loan-remind-date'),
            'Date',
            AppIcons.calendar,
            _remindDateCtrl,
            _pickRemindDate,
          ),
          const SizedBox(width: Spacing.sm),
          field(
            const Key('add-loan-remind-time'),
            'Time',
            AppIcons.time,
            _remindTimeCtrl,
            _pickRemindTime,
          ),
        ],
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
            'Allow reminders',
            style: AppType.caption.copyWith(
              fontSize: DesignTokens.chipLabelSize,
              color: colors.textSecondary,
            ),
          ),
          TextButton(
            onPressed: () => unawaited(Reminders.requestExactAlarmAccess()),
            child: const Text('Open settings'),
          ),
        ],
      ),
    );
  }
}
