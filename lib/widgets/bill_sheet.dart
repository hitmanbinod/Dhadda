import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app_dates.dart';
import '../calendar/bs_calendar.dart' as bs;
import '../format.dart';
import '../plan_math.dart';
import '../store.dart';
import '../sync/reminders.dart';
import '../theme/app_icons.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'category_grid.dart';
import 'category_tile.dart';
import 'delete.dart';
import 'exact_alarm_prompt.dart';
import 'form/calculator_keys.dart';
import 'form/form.dart';
import 'keyboard_builder.dart';
import 'payment_tiles.dart';
import 'popup_menu.dart';

/// What a "New bill" sheet can open already filled in (a suggestion).
typedef BillPrefill = ({
  String name,
  double amount,
  String? categoryId,
  String? mode,
  String? accountId,
  DateTime? due,
});

/// The calendar and anchor a due day is stored as: the app calendar's, or
/// Gregorian outside the BS table.
({String cal, String anchor}) billAnchorOf(DateTime day) {
  if (!appCalendar.isBs || !bs.isSupported(day)) {
    return (cal: 'ad', anchor: isoDay(day));
  }
  final d = bs.adToBs(day);
  return (
    cal: 'bs',
    anchor:
        '${d.year}-${'${d.month}'.padLeft(2, '0')}-'
        '${'${d.day}'.padLeft(2, '0')}',
  );
}

/// Set once the notification permission was asked for a bill.
const kBillPermissionAskedKey = 'bill_reminder_permission_asked';

const _repeats = {
  'month': 'Monthly',
  'quarter': 'Every 3 months',
  'year': 'Yearly',
  'week': 'Weekly',
  'once': 'Once',
};

const _reminds = {
  -1: 'Off',
  0: 'On the day',
  1: '1 day before',
  3: '3 days before',
  7: '1 week before',
};

/// The New / Edit bill sheet, including what saving and deleting do. [today]
/// is the default due day of a new bill.
Future<void> showBillSheet(
  BuildContext context,
  ExpenseStore store, {
  Bill? bill,
  BillPrefill? prefill,
  DateTime? today,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final result = await showModalBottomSheet<({Bill? save, bool delete})>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.of(context).surface2,
    barrierColor: SheetStyle.scrimOf(context),
    shape: SheetStyle.shape(context),
    builder: (_) => BillSheet(
      store: store,
      bill: bill,
      prefill: prefill,
      today: today ?? DateTime.now(),
    ),
  );
  if (result == null) return;
  if (result.delete) {
    await deleteBillWithUndo(messenger, store, bill!);
    return;
  }
  final draft = result.save!;
  if (bill == null) {
    await store.addBill(
      name: draft.name,
      amount: draft.amount,
      categoryId: draft.categoryId,
      anchor: draft.anchor,
      mode: draft.mode,
      accountId: draft.accountId,
      repeat: draft.repeat,
      cal: draft.cal,
      remindDays: draft.remindDays,
      remindMinute: draft.remindMinute,
    );
  } else {
    // The stored bill, so a skip made meanwhile (a sync) is kept.
    final i = store.bills.indexWhere((b) => b.id == bill.id);
    if (i < 0) return;
    await store.updateBill(
      store.bills[i].copyWith(
        name: draft.name,
        amount: draft.amount,
        categoryId: draft.categoryId,
        mode: draft.mode,
        accountId: draft.accountId,
        repeat: draft.repeat,
        cal: draft.cal,
        anchor: draft.anchor,
        remindDays: draft.remindDays,
        remindMinute: draft.remindMinute,
      ),
    );
  }
  if (draft.remindDays < 0) return;
  await _askNotificationsOnce(store);
  await promptExactAlarms(messenger);
}

/// The first bill saved with a reminder asks for notification permission.
Future<void> _askNotificationsOnce(ExpenseStore store) async {
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getBool(kBillPermissionAskedKey) ?? false) return;
  await prefs.setBool(kBillPermissionAskedKey, true);
  // Not awaited: the permission dialog must not hold up the caller.
  Reminders.refresh(store);
}

String _nth(int day) {
  final tail = day % 100;
  if (tail >= 11 && tail <= 13) return '${day}th';
  return switch (day % 10) {
    1 => '${day}st',
    2 => '${day}nd',
    3 => '${day}rd',
    _ => '${day}th',
  };
}

class BillSheet extends StatefulWidget {
  const BillSheet({
    super.key,
    required this.store,
    required this.today,
    this.bill,
    this.prefill,
  });

  final ExpenseStore store;
  final DateTime today;
  final Bill? bill;
  final BillPrefill? prefill;

  @override
  State<BillSheet> createState() => _BillSheetState();
}

class _BillSheetState extends State<BillSheet> {
  final _calculator = CalculatorHost();
  late final TextEditingController _name;
  late final TextEditingController _amount;
  late String _categoryId;
  late String _mode;
  late String _accountId;
  late String _repeat;
  late int _remindDays;
  late int _remindMinute;

  /// The due day the owner picked; null keeps the stored calendar and anchor.
  DateTime? _picked;

  ExpenseStore get _store => widget.store;

  @override
  void initState() {
    super.initState();
    final bill = widget.bill;
    final prefill = widget.prefill;
    _name = TextEditingController(text: bill?.name ?? prefill?.name ?? '');
    final amount = bill?.amount ?? prefill?.amount;
    _amount = TextEditingController(
      text: amount == null ? '' : amountInputText(amount),
    );
    final categories = _store.categoriesOf('expense');
    final wanted = bill?.categoryId ?? prefill?.categoryId ?? 'bills';
    _categoryId = categories.any((c) => c.id == wanted)
        ? wanted
        : (categories.isEmpty ? 'other' : categories.first.id);
    final accounts = _store.activeAccounts;
    final cash = accounts.any((a) => a.id == 'acct_cash') || accounts.isEmpty
        ? 'acct_cash'
        : accounts.first.id;
    _accountId = bill?.effectiveAccountId ?? prefill?.accountId ?? cash;
    _mode =
        bill?.mode ??
        prefill?.mode ??
        modeForAccountType(_store.accountOf(_accountId).type);
    _repeat = bill?.repeat ?? 'month';
    _remindDays = bill?.remindDays ?? 1;
    _remindMinute = bill?.remindMinute ?? kBillDefaultRemindMinute;
    if (bill == null) _picked = prefill?.due ?? widget.today;
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _calculator.dispose();
    super.dispose();
  }

  String get _cal =>
      _picked == null ? widget.bill!.cal : billAnchorOf(_picked!).cal;

  /// The stored anchor as a Gregorian day.
  DateTime _anchorDay(Bill bill) {
    final p = bill.anchor.split('-').map(int.tryParse).toList();
    if (p.length != 3 || p.contains(null)) return widget.today;
    return bill.cal == 'bs'
        ? bs.bsToAd(bs.BsDate(p[0]!, p[1]!, p[2]!))
        : DateTime(p[0]!, p[1]!, p[2]!);
  }

  /// What the Due field shows: the pick, else the next open due day.
  DateTime get _due {
    final picked = _picked;
    if (picked != null) return picked;
    final bill = widget.bill!;
    return nextOpenDue(bill, _store.transactions, today: widget.today) ??
        _anchorDay(bill);
  }

  /// The day of the month the bill keeps, in its own calendar.
  int get _day {
    final picked = _picked;
    if (picked == null) {
      return int.tryParse(widget.bill!.anchor.split('-').last) ?? _due.day;
    }
    return _cal == 'bs' ? bs.adToBs(picked).day : picked.day;
  }

  String get _caption {
    final isBs = _cal == 'bs';
    final month = isBs
        ? 'BS month'
        : appCalendar.isBs
        ? 'AD month'
        : 'month';
    final shorter = isBs
        ? 'Months with fewer days use their last day.'
        : 'Shorter months use their last day.';
    final due = _due;
    return switch (_repeat) {
      'week' => 'Every ${_weekdays[due.weekday - 1]}.',
      'once' => 'Once, on ${dayStr(due)}.',
      'year' => 'Every year on ${_yearDay(due, isBs)}. $shorter',
      'quarter' => 'On the ${_nth(_day)}, every 3 ${month}s. $shorter',
      _ => 'On the ${_nth(_day)} of every $month. $shorter',
    };
  }

  static const _weekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  String _yearDay(DateTime due, bool isBs) {
    if (isBs) {
      final d = bs.adToBs(due);
      return '$_day ${bs.bsMonthName(d.month)} (BS)';
    }
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[due.month - 1]} $_day';
  }

  double? get _amountValue {
    final initial = widget.bill?.amount;
    if (initial != null && _amount.text == amountInputText(initial)) {
      return initial;
    }
    return readAmount(_amount.text);
  }

  bool get _valid => _name.text.trim().isNotEmpty && _amountValue != null;

  void _save() {
    if (!_valid) return;
    final bill = widget.bill;
    var cal = bill?.cal ?? 'ad';
    var anchor = bill?.anchor ?? '';
    final picked = _picked;
    if (picked != null) {
      (:cal, :anchor) = billAnchorOf(picked);
    }
    Navigator.of(context).pop((
      save: Bill(
        id: bill?.id ?? '',
        name: _name.text.trim(),
        amount: _amountValue!,
        categoryId: _categoryId,
        mode: _mode,
        accountId: _accountId,
        repeat: _repeat,
        cal: cal,
        anchor: anchor,
        remindDays: _remindDays,
        remindMinute: _remindMinute,
      ),
      delete: false,
    ));
  }

  Future<void> _pickCategory() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.of(context).surface2,
      barrierColor: SheetStyle.scrimOf(context),
      shape: SheetStyle.shape(context),
      builder: (context) => FormSheetShell(
        title: 'Choose category',
        footer: const SizedBox.shrink(),
        children: [
          CategoryGrid(
            store: _store,
            type: 'expense',
            selectedId: _categoryId,
            openOnSelected: true,
            onSelect: (id) => Navigator.of(context).pop(id),
            onRemoved: (id) {
              if (id == _categoryId) _categoryId = 'other';
            },
            onRestored: (_) {},
          ),
        ],
      ),
    );
    if (picked != null && mounted) setState(() => _categoryId = picked);
  }

  Future<void> _pickDue() async {
    final due = _due;
    var first = DateTime(2020);
    var last = DateTime(widget.today.year + 5, 12, 31);
    if (due.isBefore(first)) first = due;
    if (due.isAfter(last)) last = due;
    final picked = await showAppDatePicker(
      context: context,
      initialDate: due,
      firstDate: first,
      lastDate: last,
      helpText: 'Due day',
    );
    // Choosing the day already shown changes nothing.
    if (picked == null || !mounted || DateUtils.isSameDay(picked, due)) return;
    setState(() => _picked = picked);
  }

  Future<T?> _choose<T>(Map<T, String> options, T selected) =>
      showPopupChoice<T>(
        context: context,
        items: [
          for (final e in options.entries)
            PopupItem(
              label: e.value,
              selected: e.key == selected,
              onTap: () => Navigator.of(context).pop(e.key),
            ),
        ],
      );

  Future<void> _pickRepeat() async {
    final picked = await _choose(_repeats, _repeat);
    if (picked != null && mounted) setState(() => _repeat = picked);
  }

  Future<void> _pickRemind() async {
    final picked = await _choose(_reminds, _remindDays);
    if (picked != null && mounted) setState(() => _remindDays = picked);
  }

  TimeOfDay get _time =>
      TimeOfDay(hour: _remindMinute ~/ 60, minute: _remindMinute % 60);

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time);
    if (picked != null && mounted) {
      setState(() => _remindMinute = picked.hour * 60 + picked.minute);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final category = _store.categoryOf(_categoryId);
    final stacked = MediaQuery.textScalerOf(context).scale(10) > 13;
    Widget pair(Widget a, Widget b) => stacked
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              a,
              const SizedBox(height: Spacing.md),
              b,
            ],
          )
        : Row(
            children: [
              Expanded(child: a),
              const SizedBox(width: Spacing.sm),
              Expanded(child: b),
            ],
          );
    return CalculatorScope(
      host: _calculator,
      child: FormSheetShell(
        title: widget.bill == null ? 'New bill' : 'Edit bill',
        onDelete: widget.bill == null
            ? null
            : () => Navigator.of(context).pop((save: null, delete: true)),
        footer: ListenableBuilder(
          listenable: _calculator,
          builder: (context, _) => KeyboardBuilder<bool>(
            select: (height) => height > 0,
            builder: (context, keyboardUp, _) =>
                keyboardUp && _calculator.target != null
                ? CalculatorKeys(host: _calculator)
                : FormSheetFooter(
                    cta: widget.bill == null ? 'Create' : 'Save',
                    enabled: _valid,
                    onSave: _save,
                    saveKey: const Key('bill-save'),
                  ),
          ),
        ),
        children: [
          FormSheetField(
            label: 'Name',
            controller: _name,
            fieldKey: const Key('bill-name'),
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: Spacing.md),
          AmountField(
            controller: _amount,
            symbol: _store.currencySymbol,
            // Fires for typing and for the calculator keys.
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: Spacing.md),
          _PickRow(
            key: const Key('bill-category'),
            label: 'Category',
            value: category.name,
            icon: AppIcons.chevronRight,
            leading: CategoryTile(
              category: category,
              size: AppIconTileSize.small,
              iconSize: AppIconSize.chip,
            ),
            onTap: _pickCategory,
          ),
          const SizedBox(height: Spacing.md),
          PaymentTiles(
            accounts: _store.activeAccounts,
            selectedId: _accountId,
            keyPrefix: 'bill-account-',
            onSelected: (a) => setState(() {
              _accountId = a.id;
              _mode = modeForAccountType(a.type);
            }),
          ),
          const SizedBox(height: Spacing.md),
          pair(
            _PickRow(
              key: const Key('bill-repeat'),
              label: 'Repeats',
              value: _repeats[_repeat] ?? _repeat,
              icon: AppIcons.chevronDown,
              onTap: _pickRepeat,
            ),
            _PickRow(
              key: const Key('bill-due'),
              label: 'Due',
              value: appDayShort(_due),
              icon: AppIcons.calendar,
              onTap: _pickDue,
            ),
          ),
          const SizedBox(height: Spacing.md),
          pair(
            _PickRow(
              key: const Key('bill-remind'),
              label: 'Remind',
              value: _reminds[_remindDays] ?? '$_remindDays days before',
              icon: AppIcons.chevronDown,
              onTap: _pickRemind,
            ),
            _PickRow(
              key: const Key('bill-time'),
              label: 'At',
              value: _time.format(context),
              icon: AppIcons.time,
              onTap: _remindDays < 0 ? null : _pickTime,
            ),
          ),
          const SizedBox(height: Spacing.sm),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Spacing.xs),
            child: Text(
              _caption,
              key: const Key('bill-caption'),
              style: AppType.caption.copyWith(color: colors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

/// A sheet field that opens a picker: the shared field's box, label and value,
/// with an optional [leading] tile. Null [onTap] dims it.
class _PickRow extends StatelessWidget {
  const _PickRow({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.onTap,
    this.leading,
  });

  final String label;
  final String value;
  final IconData icon;
  final Widget? leading;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final ink = onTap == null ? colors.textSecondary : colors.textPrimary;
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: '$label, $value',
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(formFieldRadius),
        child: Container(
          constraints: const BoxConstraints(minHeight: formFieldHeight),
          padding: const EdgeInsets.symmetric(
            horizontal: Spacing.lg,
            vertical: Spacing.xs,
          ),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(formFieldRadius),
          ),
          child: Row(
            children: [
              if (leading != null) ...[
                leading!,
                const SizedBox(width: Spacing.md),
              ],
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: AppType.caption.copyWith(
                        fontSize: 12,
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.body.copyWith(fontSize: 16, color: ink),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Spacing.sm),
              Icon(icon, size: 18, color: colors.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}
