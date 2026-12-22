import 'package:flutter/material.dart';

import '../app_dates.dart';
import '../format.dart';
import '../plan_math.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/app_spacing.dart';
import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'account_icon.dart' show singleAccountEmoji;
import 'app_snack_bar.dart';
import 'delete.dart';
import 'emoji_picker.dart';
import 'form/calculator_keys.dart';
import 'form/form.dart';
import 'form/sheet_pick_row.dart';
import 'goal_card.dart';
import 'money_label.dart';
import 'popup_menu.dart';

Future<T?> _sheet<T>(BuildContext context, Widget child) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.of(context).surface2,
      barrierColor: SheetStyle.scrimOf(context),
      shape: SheetStyle.shape(context),
      builder: (_) => child,
    );

/// The New / Edit goal sheet, including what saving and deleting do.
/// [ledgerId] is a new goal's account (default: the selected one).
Future<void> showGoalSheet(
  BuildContext context,
  ExpenseStore store, {
  Goal? goal,
  required DateTime today,
  String? ledgerId,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final result = await _sheet<({Goal? save, bool delete})>(
    context,
    _GoalSheet(
      store: store,
      goal: goal,
      today: today,
      ledgerId: goal?.ledgerId ?? ledgerId ?? store.currentLedgerId,
    ),
  );
  if (result == null) return;
  if (result.delete) {
    await deleteGoalWithUndo(messenger, store, goal!);
    return;
  }
  final draft = result.save!;
  final bool saved;
  if (goal == null) {
    saved =
        await store.addGoal(
          name: draft.name,
          target: draft.target,
          ledgerId: draft.ledgerId,
          iconType: draft.iconType,
          iconValue: draft.iconValue,
          color: draft.color,
          targetDate: draft.targetDate,
        ) !=
        null;
  } else {
    // The stored goal, so a change made meanwhile (a sync) is kept.
    final i = store.goals.indexWhere((g) => g.id == goal.id);
    if (i < 0) return;
    saved = await store.updateGoal(
      store.goals[i].copyWith(
        ledgerId: draft.ledgerId,
        name: draft.name,
        target: draft.target,
        iconType: draft.iconType,
        iconValue: draft.iconValue,
        color: draft.color,
        targetDate: draft.targetDate,
      ),
    );
  }
  if (!saved) {
    AppSnackBar.showOn(messenger, "Couldn't save the goal. Try again.");
  }
}

/// Add money, or with [takeOut] take some back out. Money is written only on
/// the button; reaching the target is confirmed once.
Future<void> showGoalMoveSheet(
  BuildContext context,
  ExpenseStore store, {
  required Goal goal,
  required bool takeOut,
  required DateTime today,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final result = await _sheet<({double amount, DateTime date, String note})>(
    context,
    _GoalMoveSheet(
      store: store,
      goal: goal,
      takeOut: takeOut,
      today: today,
    ),
  );
  if (result == null) return;
  final before = store.goalSavedOf(goal.id);
  final id = await store.addGoalMove(
    goal.id,
    takeOut ? -result.amount : result.amount,
    date: result.date,
    note: result.note,
  );
  if (id == null) {
    AppSnackBar.showOn(messenger, "Couldn't save that. Try again.");
    return;
  }
  if (!goalReached(before, goal.target) &&
      goalReached(store.goalSavedOf(goal.id), goal.target)) {
    Haptics.confirm();
  }
}

class _GoalSheet extends StatefulWidget {
  const _GoalSheet({
    required this.store,
    required this.today,
    required this.ledgerId,
    this.goal,
  });

  final ExpenseStore store;
  final Goal? goal;
  final DateTime today;
  final String ledgerId;

  @override
  State<_GoalSheet> createState() => _GoalSheetState();
}

class _GoalSheetState extends State<_GoalSheet> {
  final _calculator = CalculatorHost();
  late final TextEditingController _name;
  late final TextEditingController _target;
  late String _ledgerId;
  late String _type;
  late String _icon;
  late String _emoji;
  late int _color;
  DateTime? _date;

  bool get _isEmoji => _type == kAccountIconTypeEmoji;

  @override
  void initState() {
    super.initState();
    final goal = widget.goal;
    _name = TextEditingController(text: goal?.name ?? '');
    _target = TextEditingController(
      text: goal == null ? '' : amountInputText(goal.target),
    );
    _ledgerId = widget.ledgerId;
    _type = goal?.iconType ?? kAccountIconTypeIcon;
    _emoji = _isEmoji ? singleAccountEmoji(goal!.iconValue) : '';
    _icon = goal == null || _isEmoji || goal.iconValue.isEmpty
        ? kGoalDefaultIcon
        : goal.iconValue;
    _color = goal?.color ?? kColorChoices[5];
    final date = goal?.targetDate;
    _date = date == null ? null : parseIsoDay(date);
  }

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    _calculator.dispose();
    super.dispose();
  }

  /// Left as it opened, the stored value is kept exactly.
  double? get _value {
    final initial = widget.goal?.target;
    if (initial != null && _target.text == amountInputText(initial)) {
      return initial;
    }
    return readAmount(_target.text);
  }

  bool get _valid =>
      _name.text.trim().isNotEmpty &&
      _value != null &&
      (!_isEmoji || _emoji.isNotEmpty);

  void _save() {
    if (!_valid) return;
    Navigator.of(context).pop((
      save: Goal(
        id: widget.goal?.id ?? '',
        ledgerId: _ledgerId,
        name: _name.text.trim(),
        iconType: _type,
        iconValue: _isEmoji ? _emoji : _icon,
        color: _color,
        target: _value!,
        targetDate: _date == null ? null : isoDay(_date!),
      ),
      delete: false,
    ));
  }

  Future<T?> _choose<T>(String title, Map<T, String> options, T selected) =>
      showPopupChoice<T>(
        context: context,
        title: title,
        items: [
          for (final e in options.entries)
            PopupItem(
              label: e.value,
              selected: e.key == selected,
              onTap: () => Navigator.of(context).pop(e.key),
            ),
        ],
      );

  Future<void> _pickLedger() async {
    final picked = await _choose('Account', {
      for (final l in widget.store.ledgers()) l.id: l.name,
    }, _ledgerId);
    if (picked != null && mounted) setState(() => _ledgerId = picked);
  }

  Future<void> _pickDate() async {
    final picked = await _choose('Target date', const {
      'none': 'No date',
      'date': 'On a date',
    }, _date == null ? 'none' : 'date');
    if (picked == null || !mounted) return;
    if (picked == 'none') {
      setState(() => _date = null);
      return;
    }
    final today = widget.today;
    var first = DateTime(today.year, today.month, today.day);
    final initial = _date ?? DateTime(today.year, today.month + 6, today.day);
    // A date already passed stays pickable.
    if (initial.isBefore(first)) first = initial;
    var last = DateTime(today.year + 20, 12, 31);
    if (initial.isAfter(last)) last = initial;
    final date = await showAppDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
      helpText: 'Target date',
    );
    if (date != null && mounted) setState(() => _date = date);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final tint = goalTint(_color, colors);
    final editing = widget.goal != null;
    final label = AppType.caption.copyWith(color: colors.textSecondary);
    final showEmoji = _isEmoji && _emoji.isNotEmpty;
    const gap = SizedBox(height: Spacing.md);
    return CalculatorScope(
      host: _calculator,
      child: FormSheetShell(
        title: editing ? 'Edit goal' : 'New goal',
        onDelete: editing
            ? () => Navigator.of(context).pop((save: null, delete: true))
            : null,
        footer: CalculatorFooter(
          host: _calculator,
          child: FormSheetFooter(
            cta: editing ? 'Save' : 'Create',
            enabled: _valid,
            onSave: _save,
            saveKey: const Key('goal-save'),
          ),
        ),
        children: [
          Row(
            children: [
              FormPreviewTile(
                icon: formIconFor(_icon),
                tint: tint,
                accountKeyValue: showEmoji ? _emoji : null,
                iconType: showEmoji
                    ? kAccountIconTypeEmoji
                    : kAccountIconTypeIcon,
              ),
              const SizedBox(width: Spacing.md),
              Expanded(
                child: FormSheetField(
                  label: 'Name',
                  controller: _name,
                  hint: 'Goal name',
                  fieldKey: const Key('goal-name'),
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.next,
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ],
          ),
          gap,
          Text('Target', style: label),
          const SizedBox(height: Spacing.xs),
          AmountField(
            controller: _target,
            symbol: widget.store.currencySymbol,
            // Fires for typing and for the calculator keys.
            onChanged: (_) => setState(() {}),
          ),
          gap,
          SheetPair(
            SheetPickRow(
              key: const Key('goal-account'),
              label: 'Account',
              value: widget.store.ledgerOf(_ledgerId).name,
              icon: AppIcons.chevronDown,
              onTap: _pickLedger,
            ),
            SheetPickRow(
              key: const Key('goal-date'),
              label: 'Target date',
              value: _date == null ? 'No date' : dayStr(_date!),
              icon: AppIcons.calendar,
              onTap: _pickDate,
            ),
          ),
          gap,
          FormSegmented(
            labels: const ['Icons', 'Emoji'],
            selectedIndex: _isEmoji ? 1 : 0,
            selectedColor: colors.accent,
            onChanged: (i) => setState(
              () => _type = i == 1
                  ? kAccountIconTypeEmoji
                  : kAccountIconTypeIcon,
            ),
          ),
          const SizedBox(height: AppSpacing.page),
          if (_isEmoji)
            EmojiPicker(
              selected: _emoji,
              onSelected: (emoji) => setState(() => _emoji = emoji),
            )
          else
            SheetIconGrid(
              selected: _icon,
              initialValue: widget.goal == null ? null : _icon,
              tint: tint,
              onSelected: (key) => setState(() => _icon = key),
            ),
          gap,
          Semantics(header: true, child: Text('Colour', style: label)),
          const SizedBox(height: Spacing.xs),
          FormColourSwatches(
            selected: _color,
            onSelected: (value) => setState(() => _color = value),
            keyPrefix: 'goal-color',
          ),
        ],
      ),
    );
  }
}

class _GoalMoveSheet extends StatefulWidget {
  const _GoalMoveSheet({
    required this.store,
    required this.goal,
    required this.takeOut,
    required this.today,
  });

  final ExpenseStore store;
  final Goal goal;
  final bool takeOut;
  final DateTime today;

  @override
  State<_GoalMoveSheet> createState() => _GoalMoveSheetState();
}

class _GoalMoveSheetState extends State<_GoalMoveSheet> {
  final _calculator = CalculatorHost();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  late DateTime _date = widget.today;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    _calculator.dispose();
    super.dispose();
  }

  double get _saved => widget.store.goalSavedOf(widget.goal.id);

  double? get _value => readAmount(_amount.text);

  bool get _tooMuch {
    final value = _value;
    return widget.takeOut &&
        value != null &&
        moneyCents(value) > moneyCents(_saved);
  }

  bool get _valid => _value != null && !_tooMuch;

  void _save() {
    if (!_valid) return;
    Navigator.of(
      context,
    ).pop((amount: _value!, date: _date, note: _note.text.trim()));
  }

  Future<void> _pickDate() async {
    final today = widget.today;
    final picked = await showAppDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: today,
      helpText: 'Date',
    );
    if (picked == null || !mounted) return;
    // The time of day keeps moves of one day in the order they were made.
    setState(
      () => _date = DateTime(
        picked.year,
        picked.month,
        picked.day,
        today.hour,
        today.minute,
        today.second,
        today.millisecond,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    const gap = SizedBox(height: Spacing.md);
    return CalculatorScope(
      host: _calculator,
      child: FormSheetShell(
        title: widget.takeOut
            ? 'Take out of ${widget.goal.name}'
            : 'Add to ${widget.goal.name}',
        footer: CalculatorFooter(
          host: _calculator,
          child: FormSheetFooter(
            cta: widget.takeOut ? 'Take out' : 'Add',
            enabled: _valid,
            onSave: _save,
            saveKey: const Key('goal-move-save'),
          ),
        ),
        children: [
          AmountField(
            controller: _amount,
            symbol: widget.store.currencySymbol,
            autofocus: true,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _save(),
            onChanged: (_) => setState(() {}),
          ),
          gap,
          SheetPickRow(
            key: const Key('goal-move-date'),
            label: 'Date',
            value: dayStr(_date),
            icon: AppIcons.calendar,
            onTap: _pickDate,
          ),
          gap,
          FormSheetField(
            label: 'Note',
            controller: _note,
            hint: 'Optional',
            fieldKey: const Key('goal-move-note'),
            textCapitalization: TextCapitalization.sentences,
          ),
          const SizedBox(height: Spacing.sm),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Spacing.xs),
            child: MoneyLabel(
              _tooMuch
                  ? 'Only ${moneyOrHidden(_saved, widget.store.hideBalance)} '
                        'is saved.'
                  : 'Set aside, not spent: budgets and Spent stay the same.',
              key: const Key('goal-move-caption'),
              style: AppType.caption.copyWith(
                color: _tooMuch ? colors.expense : colors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
