import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import 'app_filter_chip.dart';
import 'app_snack_bar.dart';
import 'bill_labels.dart';
import 'category_picker_sheet.dart';
import 'category_tile.dart';
import 'delete.dart';
import 'exact_alarm_prompt.dart';
import 'form/calculator_keys.dart';
import 'form/form.dart';
import 'form/sheet_pick_row.dart';
import 'popup_menu.dart';
import 'section_header.dart';
import 'segmented_tabs.dart';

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

/// The detail fields each kind of bill asks for. All optional.
const kBillDetailPresets = {
  'electricity': ['Counter', 'SC No.', 'Customer ID'],
  'water': ['Office', 'Customer number'],
};

const _kindLabels = {
  'electricity': 'Electricity',
  'water': 'Water',
  'other': 'Other',
};

/// The New / Edit bill sheet, including what saving and deleting do. [today]
/// is the default due day of a new bill, [ledgerId] its account (default: the
/// selected one). [promptAlarms] is false where the page itself says that
/// reminders may arrive late.
Future<void> showBillSheet(
  BuildContext context,
  ExpenseStore store, {
  Bill? bill,
  BillPrefill? prefill,
  DateTime? today,
  String? ledgerId,
  bool promptAlarms = true,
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
      ledgerId: ledgerId,
    ),
  );
  if (result == null) return;
  if (result.delete) {
    await deleteBillWithUndo(messenger, store, bill!);
    return;
  }
  final draft = result.save!;
  final bool saved;
  if (bill == null) {
    saved =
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
          ledgerId: draft.ledgerId,
          note: draft.note,
          every: draft.every,
          endDate: draft.endDate,
          endCount: draft.endCount,
          varies: draft.varies,
          kind: draft.kind,
          details: draft.details,
        ) !=
        null;
  } else {
    // The stored bill, so a skip made meanwhile (a sync) is kept.
    final i = store.bills.indexWhere((b) => b.id == bill.id);
    if (i < 0) return;
    saved = await store.updateBill(
      store.bills[i].copyWith(
        ledgerId: draft.ledgerId,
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
        note: draft.note,
        every: draft.every,
        endDate: draft.endDate,
        endCount: draft.endCount,
        varies: draft.varies,
        kind: draft.kind,
        details: draft.details,
      ),
    );
  }
  if (!saved) {
    AppSnackBar.showOn(messenger, "Couldn't save the bill. Try again.");
    return;
  }
  if (draft.remindDays < 0) return;
  await _askNotificationsOnce(store);
  if (promptAlarms) await promptExactAlarms(messenger);
}

/// The first bill saved with a reminder asks for notification permission.
Future<void> _askNotificationsOnce(ExpenseStore store) async {
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getBool(kBillPermissionAskedKey) ?? false) return;
  await prefs.setBool(kBillPermissionAskedKey, true);
  // Not awaited: the permission dialog must not hold up the caller.
  Reminders.refresh(store);
}

/// One label and value row of the owner's own.
class _Custom {
  _Custom([String label = '', String value = ''])
    : label = TextEditingController(text: label),
      value = TextEditingController(text: value);

  final TextEditingController label;
  final TextEditingController value;

  void dispose() {
    label.dispose();
    value.dispose();
  }
}

class BillSheet extends StatefulWidget {
  const BillSheet({
    super.key,
    required this.store,
    required this.today,
    this.bill,
    this.prefill,
    this.ledgerId,
  });

  final ExpenseStore store;
  final DateTime today;
  final Bill? bill;
  final BillPrefill? prefill;

  /// The account of a new bill (default: the selected one).
  final String? ledgerId;

  @override
  State<BillSheet> createState() => _BillSheetState();
}

class _BillSheetState extends State<BillSheet> {
  final _calculator = CalculatorHost();
  late final TextEditingController _name;
  late final TextEditingController _amount;
  late final TextEditingController _note;
  late String _categoryId;
  late String _mode;
  late String _accountId;
  late String _ledgerId;
  late String _repeat;
  late int _every;
  String? _endDate;
  int? _endCount;
  late int _remindDays;
  late int _remindMinute;
  late bool _varies;
  bool _variesTouched = false;
  late String _kind;

  /// Preset fields by label; kept while the kind changes so nothing typed is
  /// lost before Save.
  final Map<String, TextEditingController> _preset = {};
  final List<_Custom> _custom = [];

  /// The bill came with rows its kind does not ask for: they stay visible.
  bool _extras = false;

  /// The due day the owner picked; null keeps the stored calendar and anchor.
  DateTime? _picked;

  ExpenseStore get _store => widget.store;

  TextEditingController _field(String label) =>
      _preset.putIfAbsent(label, TextEditingController.new);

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
    _note = TextEditingController(text: bill?.note ?? '');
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
    _ledgerId = bill?.ledgerId ?? widget.ledgerId ?? _store.currentLedgerId;
    _repeat = bill?.repeat ?? 'month';
    _every = bill?.every ?? 1;
    _endDate = bill?.endDate;
    _endCount = bill?.endCount;
    _remindDays = bill?.remindDays ?? 1;
    _remindMinute = bill?.remindMinute ?? kBillDefaultRemindMinute;
    _varies = bill?.varies ?? false;
    _variesTouched = bill != null;
    _kind = bill?.kind ?? '';
    final presets = kBillDetailPresets[_kind] ?? const <String>[];
    for (final d in bill?.details ?? const <BillDetail>[]) {
      if (presets.contains(d.label) && _field(d.label).text.isEmpty) {
        _field(d.label).text = d.value;
      } else {
        _custom.add(_Custom(d.label, d.value));
      }
    }
    _extras = _custom.isNotEmpty;
    if (_kind == 'other' && _custom.isEmpty) _custom.add(_Custom());
    if (bill == null) _picked = prefill?.due ?? widget.today;
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _note.dispose();
    for (final c in _preset.values) {
      c.dispose();
    }
    for (final c in _custom) {
      c.dispose();
    }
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

  /// The first cycle of the rule being saved: an end date may not be before it.
  DateTime get _firstDue => _picked ?? _anchorDay(widget.bill!);

  /// The day of the month the bill keeps, in its own calendar.
  int get _day {
    final picked = _picked;
    if (picked == null) {
      return int.tryParse(widget.bill!.anchor.split('-').last) ?? _due.day;
    }
    return _cal == 'bs' ? bs.adToBs(picked).day : picked.day;
  }

  bool get _endsTooSoon {
    final end = _endDate;
    return _repeat != 'once' &&
        end != null &&
        end.compareTo(isoDay(_firstDue)) < 0;
  }

  String get _caption {
    if (_endsTooSoon) return 'The end date is before the first due date.';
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
    final weekday = kWeekdayNames[due.weekday - 1];
    return switch (_repeat) {
      'week' =>
        _every > 1 ? 'Every $_every weeks on $weekday.' : 'Every $weekday.',
      'once' => 'Once, on ${dayStr(due)}.',
      'year' => 'Every year on ${_yearDay(due, isBs)}. $shorter',
      'quarter' => 'On the ${nthOf(_day)}, every 3 ${month}s. $shorter',
      _ =>
        _every > 1
            ? 'On the ${nthOf(_day)}, every $_every ${month}s. $shorter'
            : 'On the ${nthOf(_day)} of every $month. $shorter',
    };
  }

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

  bool get _valid =>
      _name.text.trim().isNotEmpty && _amountValue != null && !_endsTooSoon;

  List<BillDetail> get _details {
    final out = <BillDetail>[
      for (final label in kBillDetailPresets[_kind] ?? const <String>[])
        BillDetail(label, _field(label).text),
      if (_kind == 'other' || _extras)
        for (final c in _custom) BillDetail(c.label.text, c.value.text),
    ];
    return normalizedBillDetails(out);
  }

  /// "After N payments" counts from the first due day. Moving that day of an
  /// existing bill must not start the count again, so the cycles already gone
  /// come off it.
  int? _countFor(Bill? bill) {
    final count = _endCount;
    if (count == null) return null;
    if (bill == null || _picked == null || count != bill.endCount) return count;
    final next = nextOpenDue(bill, _store.transactions, today: widget.today);
    if (next == null) return count;
    final gone = billOccurrences(
      bill,
      _anchorDay(bill),
      DateTime(next.year, next.month, next.day - 1),
    ).length;
    return math.max(1, count - gone);
  }

  void _save() {
    if (!_valid) return;
    final bill = widget.bill;
    var cal = bill?.cal ?? 'ad';
    var anchor = bill?.anchor ?? '';
    final picked = _picked;
    if (picked != null) {
      (:cal, :anchor) = billAnchorOf(picked);
    }
    final once = _repeat == 'once';
    Navigator.of(context).pop((
      save: Bill(
        id: bill?.id ?? '',
        ledgerId: _ledgerId,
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
        note: _note.text.trim(),
        every: _repeat == 'week' || _repeat == 'month' ? _every : 1,
        endDate: once ? null : _endDate,
        endCount: once ? null : _countFor(bill),
        varies: _varies,
        kind: _kind,
        details: _details,
      ),
      delete: false,
    ));
  }

  void _setKind(String kind) {
    setState(() {
      _kind = _kind == kind ? '' : kind;
      if (_kind == 'other' && _custom.isEmpty) _custom.add(_Custom());
      final autoNamed =
          _name.text.trim().isEmpty ||
          _name.text == 'Electricity' ||
          _name.text == 'Water';
      final metered = _kind == 'electricity' || _kind == 'water';
      if (widget.bill == null && autoNamed) {
        _name.text = metered ? _kindLabels[_kind]! : '';
      }
      if (!_variesTouched) _varies = metered;
    });
  }

  Future<void> _pickCategory() async {
    final picked = await showCategoryPicker(
      context,
      _store,
      selectedId: _categoryId,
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

  Future<T?> _choose<T>(
    String title,
    Map<T, String> options,
    T selected, {
    Map<T, IconData> icons = const {},
  }) => showPopupChoice<T>(
    context: context,
    title: title,
    items: [
      for (final e in options.entries)
        PopupItem(
          label: e.value,
          icon: icons[e.key],
          selected: e.key == selected,
          onTap: () => Navigator.of(context).pop(e.key),
        ),
    ],
  );

  Future<void> _pickRepeat() async {
    final custom = _every > 1 && (_repeat == 'week' || _repeat == 'month');
    final current = custom ? 'custom' : _repeat;
    final picked = await _choose('Repeats', {
      'once': repeatLabel('once'),
      'week': repeatLabel('week'),
      'month': repeatLabel('month'),
      'quarter': repeatLabel('quarter'),
      'year': repeatLabel('year'),
      'custom': custom
          ? 'Custom: ${repeatLabel(_repeat, _every).toLowerCase()}'
          : 'Custom…',
    }, current);
    if (picked == null || !mounted) return;
    if (picked != 'custom') {
      setState(() {
        _repeat = picked;
        _every = 1;
      });
      return;
    }
    final result = await _sheet<({String repeat, int every})>(
      _CustomRepeatSheet(
        repeat: _repeat == 'week' ? 'week' : 'month',
        every: custom ? _every : 2,
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _repeat = result.repeat;
      _every = result.every;
    });
  }

  Future<T?> _sheet<T>(Widget child) => showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.of(context).surface2,
    barrierColor: SheetStyle.scrimOf(context),
    shape: SheetStyle.shape(context),
    builder: (_) => child,
  );

  Future<void> _pickEnds() async {
    final current = _endDate != null
        ? 'date'
        : _endCount != null
        ? 'count'
        : 'never';
    final picked = await _choose('Ends', const {
      'never': 'Never',
      'date': 'On a date',
      'count': 'After a number of payments',
    }, current);
    if (picked == null || !mounted) return;
    if (picked == 'never') {
      setState(() {
        _endDate = null;
        _endCount = null;
      });
    } else if (picked == 'date') {
      final first = _firstDue;
      var initial = _endDate == null ? null : parseIsoDay(_endDate!);
      initial ??= DateTime(first.year + 1, first.month, first.day);
      if (initial.isBefore(first)) initial = first;
      var last = DateTime(widget.today.year + 10, 12, 31);
      if (initial.isAfter(last)) last = initial;
      final date = await showAppDatePicker(
        context: context,
        initialDate: initial,
        firstDate: first,
        lastDate: last,
        helpText: 'Last day',
      );
      if (date == null || !mounted) return;
      setState(() {
        _endDate = isoDay(date);
        _endCount = null;
      });
    } else {
      final count = await _sheet<int>(_CountSheet(count: _endCount ?? 12));
      if (count == null || !mounted) return;
      setState(() {
        _endCount = count;
        _endDate = null;
      });
    }
  }

  Future<void> _pickRemind() async {
    final picked = await _choose('Remind', kBillRemindLabels, _remindDays);
    if (picked != null && mounted) setState(() => _remindDays = picked);
  }

  Future<void> _pickLedger() async {
    final picked = await _choose('Account', {
      for (final l in _store.ledgers()) l.id: l.name,
    }, _ledgerId);
    if (picked != null && mounted) setState(() => _ledgerId = picked);
  }

  Future<void> _pickPayment() async {
    final accounts = _store.activeAccounts;
    final picked = await _choose(
      'Paid from',
      {for (final a in accounts) a.id: a.name},
      _accountId,
      icons: {for (final a in accounts) a.id: renderPaymentIcon(a.type)},
    );
    if (picked == null || !mounted) return;
    setState(() {
      _accountId = picked;
      _mode = modeForAccountType(_store.accountOf(picked).type);
    });
  }

  TimeOfDay get _time =>
      TimeOfDay(hour: _remindMinute ~/ 60, minute: _remindMinute % 60);

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time);
    if (picked != null && mounted) {
      setState(() => _remindMinute = picked.hour * 60 + picked.minute);
    }
  }

  List<Widget> _detailFields() {
    Widget preset(String label) => FormSheetField(
      label: label,
      controller: _field(label),
      fieldKey: ValueKey('bill-detail-$label'),
      textInputAction: TextInputAction.next,
    );
    const gap = SizedBox(height: Spacing.md);
    return [
      if (_kind == 'electricity') ...[
        preset('Counter'),
        gap,
        SheetPair(preset('SC No.'), preset('Customer ID')),
        gap,
      ],
      if (_kind == 'water') ...[
        preset('Office'),
        gap,
        preset('Customer number'),
        gap,
      ],
      if (_kind == 'other' || _extras) ...[
        for (var i = 0; i < _custom.length; i++) ...[
          SheetPair(
            FormSheetField(
              label: 'Label',
              controller: _custom[i].label,
              fieldKey: ValueKey('bill-custom-label-$i'),
              textInputAction: TextInputAction.next,
              textCapitalization: TextCapitalization.sentences,
            ),
            FormSheetField(
              label: 'Value',
              controller: _custom[i].value,
              fieldKey: ValueKey('bill-custom-value-$i'),
              textInputAction: TextInputAction.next,
            ),
          ),
          gap,
        ],
        if (_kind == 'other')
          Align(
            alignment: Alignment.centerLeft,
            child: SectionHeaderAction(
              'Add a detail',
              onPressed: () => setState(() => _custom.add(_Custom())),
            ),
          ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final category = _store.categoryOf(_categoryId);
    final once = _repeat == 'once';
    const gap = SizedBox(height: Spacing.md);
    return CalculatorScope(
      host: _calculator,
      child: FormSheetShell(
        title: widget.bill == null ? 'New bill' : 'Edit bill',
        onDelete: widget.bill == null
            ? null
            : () => Navigator.of(context).pop((save: null, delete: true)),
        footer: CalculatorFooter(
          host: _calculator,
          child: FormSheetFooter(
            cta: widget.bill == null ? 'Create' : 'Save',
            enabled: _valid,
            onSave: _save,
            saveKey: const Key('bill-save'),
          ),
        ),
        children: [
          Wrap(
            spacing: AppFilterChip.gap,
            children: [
              for (final e in _kindLabels.entries)
                AppFilterChip(
                  key: ValueKey('bill-kind-${e.key}'),
                  label: e.value,
                  active: _kind == e.key,
                  largeTarget: true,
                  onTap: () => _setKind(e.key),
                ),
            ],
          ),
          const SizedBox(height: Spacing.sm),
          FormSheetField(
            label: 'Name',
            controller: _name,
            fieldKey: const Key('bill-name'),
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: Spacing.sm),
          MergeSemantics(
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Amount changes every time',
                    style: AppType.body.copyWith(color: colors.textPrimary),
                  ),
                ),
                const SizedBox(width: Spacing.sm),
                Switch(
                  key: const Key('bill-varies'),
                  value: _varies,
                  onChanged: (v) => setState(() {
                    _varies = v;
                    _variesTouched = true;
                  }),
                ),
              ],
            ),
          ),
          const SizedBox(height: Spacing.sm),
          AmountField(
            controller: _amount,
            symbol: _store.currencySymbol,
            // Fires for typing and for the calculator keys.
            onChanged: (_) => setState(() {}),
          ),
          gap,
          ..._detailFields(),
          SheetPickRow(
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
          gap,
          SheetPair(
            SheetPickRow(
              key: const Key('bill-ledger'),
              label: 'Account',
              value: _store.ledgerOf(_ledgerId).name,
              icon: AppIcons.chevronDown,
              onTap: _pickLedger,
            ),
            SheetPickRow(
              key: const Key('bill-payment'),
              label: 'Paid from',
              value: _store.accountName(_accountId),
              icon: AppIcons.chevronDown,
              onTap: _pickPayment,
            ),
          ),
          gap,
          SheetPair(
            SheetPickRow(
              key: const Key('bill-repeat'),
              label: 'Repeats',
              value: repeatLabel(_repeat, _every),
              icon: AppIcons.chevronDown,
              onTap: _pickRepeat,
            ),
            SheetPickRow(
              key: const Key('bill-due'),
              label: widget.bill == null ? 'First due' : 'Next due',
              value: appDayShort(_due),
              icon: AppIcons.calendar,
              onTap: _pickDue,
            ),
          ),
          gap,
          SheetPickRow(
            key: const Key('bill-ends'),
            label: 'Ends',
            value: once ? 'Never' : billEndsLabel(_endDate, _endCount),
            icon: AppIcons.chevronDown,
            onTap: once ? null : _pickEnds,
          ),
          gap,
          SheetPair(
            SheetPickRow(
              key: const Key('bill-remind'),
              label: 'Remind',
              value:
                  kBillRemindLabels[_remindDays] ?? '$_remindDays days before',
              icon: AppIcons.chevronDown,
              onTap: _pickRemind,
            ),
            SheetPickRow(
              key: const Key('bill-time'),
              label: 'At',
              value: _time.format(context),
              icon: AppIcons.time,
              onTap: _remindDays < 0 ? null : _pickTime,
            ),
          ),
          gap,
          FormSheetField(
            label: 'Note',
            controller: _note,
            hint: 'Optional',
            fieldKey: const Key('bill-note'),
            textCapitalization: TextCapitalization.sentences,
          ),
          const SizedBox(height: Spacing.sm),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Spacing.xs),
            child: Text(
              _caption,
              key: const Key('bill-caption'),
              style: AppType.caption.copyWith(
                color: _endsTooSoon ? colors.expense : colors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A whole number from 1, typed: the shared field with digits only.
class _NumberField extends StatelessWidget {
  const _NumberField({
    required this.label,
    required this.controller,
    required this.maxDigits,
    required this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final int maxDigits;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => FormSheetField(
    label: label,
    controller: controller,
    fieldKey: const Key('bill-number'),
    keyboardType: TextInputType.number,
    inputFormatters: [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(maxDigits),
    ],
    autofocus: true,
    onChanged: (_) => onChanged(),
  );
}

/// "Every N weeks / months".
class _CustomRepeatSheet extends StatefulWidget {
  const _CustomRepeatSheet({required this.repeat, required this.every});

  final String repeat;
  final int every;

  @override
  State<_CustomRepeatSheet> createState() => _CustomRepeatSheetState();
}

class _CustomRepeatSheetState extends State<_CustomRepeatSheet> {
  static const _units = ['week', 'month'];
  late String _repeat = widget.repeat;
  late final _every = TextEditingController(text: '${widget.every}');

  @override
  void dispose() {
    _every.dispose();
    super.dispose();
  }

  int? get _value {
    final n = int.tryParse(_every.text);
    return n == null || n < 1 || n > kBillMaxEvery ? null : n;
  }

  @override
  Widget build(BuildContext context) => FormSheetShell(
    title: 'Custom repeat',
    footer: FormSheetFooter(
      cta: 'Done',
      enabled: _value != null,
      onSave: () =>
          Navigator.of(context).pop((repeat: _repeat, every: _value!)),
      saveKey: const Key('bill-number-done'),
    ),
    children: [
      _NumberField(
        label: 'Every',
        controller: _every,
        maxDigits: 2,
        onChanged: () => setState(() {}),
      ),
      const SizedBox(height: Spacing.md),
      SegmentedTabs(
        labels: const ['Weeks', 'Months'],
        selectedIndex: _units.indexOf(_repeat),
        centerLabels: true,
        onChanged: (i) => setState(() => _repeat = _units[i]),
      ),
    ],
  );
}

/// "After N payments".
class _CountSheet extends StatefulWidget {
  const _CountSheet({required this.count});

  final int count;

  @override
  State<_CountSheet> createState() => _CountSheetState();
}

class _CountSheetState extends State<_CountSheet> {
  late final _count = TextEditingController(text: '${widget.count}');

  @override
  void dispose() {
    _count.dispose();
    super.dispose();
  }

  int? get _value {
    final n = int.tryParse(_count.text);
    return n == null || n < 1 ? null : n;
  }

  @override
  Widget build(BuildContext context) => FormSheetShell(
    title: 'Ends after',
    footer: FormSheetFooter(
      cta: 'Done',
      enabled: _value != null,
      onSave: () => Navigator.of(context).pop(_value),
      saveKey: const Key('bill-number-done'),
    ),
    children: [
      _NumberField(
        label: 'Payments',
        controller: _count,
        maxDigits: 3,
        onChanged: () => setState(() {}),
      ),
    ],
  );
}
