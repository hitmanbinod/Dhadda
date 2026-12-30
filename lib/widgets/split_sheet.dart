import 'package:flutter/material.dart';

import '../format.dart';
import '../split_math.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'app_filter_chip.dart';
import 'form/form.dart';
import 'profile_avatar.dart';

/// Names offered as chips: people already in Ledger loans, then bill-group
/// members (never "You"), newest first, each name once.
List<String> splitNameChoices(ExpenseStore store) {
  final seen = <String>{};
  final out = <String>[];
  void add(String raw) {
    final name = raw.trim();
    if (name.isEmpty || !seen.add(name.toLowerCase())) return;
    out.add(name);
  }

  for (final l in store.loans.reversed) {
    add(l.person);
  }
  for (final g in store.groups) {
    for (final m in g.members) {
      if (m.id != kYouMemberId) add(m.name);
    }
  }
  return out;
}

/// Opens the Split sheet for an expense. [existing] prefills it when editing a
/// split. Resolves with one part per person, or null when cancelled.
Future<List<SplitPart>?> showSplitSheet(
  BuildContext context,
  ExpenseStore store,
  Txn txn, {
  List<Loan> existing = const [],
}) {
  return showModalBottomSheet<List<SplitPart>>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.of(context).surface2,
    barrierColor: SheetStyle.scrimOf(context),
    shape: SheetStyle.shape(context),
    builder: (_) => SplitSheet(
      total: txn.amount,
      symbol: store.currencySymbol,
      choices: splitNameChoices(store),
      existing: existing,
    ),
  );
}

/// "Split रू 900": pick who shared the bill, split it equally or by amount;
/// whatever is left is your part. Each other person becomes a lent-out loan.
class SplitSheet extends StatefulWidget {
  const SplitSheet({
    super.key,
    required this.total,
    required this.choices,
    this.symbol,
    this.existing = const [],
  });

  final double total;
  final String? symbol;

  /// Names offered as chips (see [splitNameChoices]).
  final List<String> choices;

  /// The loans of the split being edited (empty for a new split).
  final List<Loan> existing;

  @override
  State<SplitSheet> createState() => _SplitSheetState();
}

class _SplitSheetState extends State<SplitSheet> {
  /// Chosen people in the order they were picked.
  final List<String> _people = [];

  /// Names typed with "+ Person" that are not in [SplitSheet.choices].
  final List<String> _typed = [];
  final Map<String, TextEditingController> _amounts = {};
  final TextEditingController _newName = TextEditingController();
  bool _adding = false;
  bool _byAmount = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing.isEmpty) return;
    for (final l in existing) {
      _people.add(l.person);
      if (!_inChoices(l.person)) _typed.add(l.person);
    }
    final equal = equalSplit(widget.total, _people.length).people;
    final same = [
      for (var i = 0; i < existing.length; i++)
        sameMoney(existing[i].lent, equal[i]),
    ].every((b) => b);
    _byAmount = !same;
    for (final l in existing) {
      _controller(l.person).text = amountInputText(l.lent);
    }
  }

  @override
  void dispose() {
    _newName.dispose();
    for (final c in _amounts.values) {
      c.dispose();
    }
    super.dispose();
  }

  bool _inChoices(String name) => widget.choices.any(
    (c) => c.toLowerCase() == name.trim().toLowerCase(),
  );

  bool _picked(String name) =>
      _people.any((p) => p.toLowerCase() == name.toLowerCase());

  TextEditingController _controller(String name) =>
      _amounts.putIfAbsent(name.toLowerCase(), () => TextEditingController());

  void _toggle(String name) {
    setState(() {
      if (_picked(name)) {
        _people.removeWhere((p) => p.toLowerCase() == name.toLowerCase());
        _typed.removeWhere((p) => p.toLowerCase() == name.toLowerCase());
      } else {
        _people.add(name);
      }
    });
  }

  void _addTyped() {
    final name = _newName.text.trim();
    if (name.isEmpty) return;
    setState(() {
      if (!_picked(name)) {
        _people.add(name);
        if (!_inChoices(name) &&
            !_typed.any((t) => t.toLowerCase() == name.toLowerCase())) {
          _typed.add(name);
        }
      }
      _newName.clear();
      _adding = false;
    });
  }

  void _setMode(int index) {
    final byAmount = index == 1;
    if (byAmount == _byAmount) return;
    setState(() {
      if (byAmount) {
        // Start from the equal shares, so each field has a sensible value.
        final equal = equalSplit(widget.total, _people.length).people;
        for (var i = 0; i < _people.length; i++) {
          final c = _controller(_people[i]);
          if (c.text.isEmpty) c.text = amountInputText(equal[i]);
        }
      }
      _byAmount = byAmount;
    });
  }

  /// One amount per chosen person, in order. Null where a typed value is
  /// missing or not an amount.
  List<double?> get _values {
    if (!_byAmount) {
      return equalSplit(widget.total, _people.length).people;
    }
    return [for (final p in _people) parseAmount(_controller(p).text)];
  }

  double get _yourPart {
    if (!_byAmount) return equalSplit(widget.total, _people.length).you;
    return yourPart(widget.total, _values.whereType<double>());
  }

  bool get _over => _byAmount && moneyCents(_yourPart) < 0;

  bool get _valid {
    if (_people.isEmpty) return false;
    final values = _values;
    if (values.any((v) => v == null)) return false;
    return splitIsValid(widget.total, values.cast<double>());
  }

  void _submit() {
    if (!_valid) return;
    final values = _values.cast<double>();
    Navigator.of(context).pop([
      for (var i = 0; i < _people.length; i++)
        SplitPart(_people[i], values[i]),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final symbol = widget.symbol;
    final names = [
      ...widget.choices,
      ..._typed.where((t) => !_inChoices(t)),
    ];
    return FormSheetShell(
      title: 'Split ${money(widget.total, symbol)}',
      subtitle: 'Each part is added to Ledger as lent out',
      footer: FormSheetFooter(
        cta: 'Split',
        enabled: _valid,
        onSave: _submit,
        saveKey: const Key('split-cta'),
      ),
      children: [
        Semantics(
          header: true,
          child: Text(
            'With',
            style: AppType.caption.copyWith(color: colors.textSecondary),
          ),
        ),
        const SizedBox(height: Spacing.xs),
        Wrap(
          spacing: AppFilterChip.gap,
          runSpacing: AppFilterChip.gap,
          children: [
            for (final name in names)
              AppFilterChip(
                key: Key('split-chip-$name'),
                label: name,
                active: _picked(name),
                onCard: true,
                onTap: () => _toggle(name),
              ),
            AppFilterChip(
              key: const Key('split-add-person'),
              label: 'Person',
              leadingIcon: AppIcons.add,
              active: _adding,
              onCard: true,
              onTap: () => setState(() => _adding = !_adding),
            ),
          ],
        ),
        if (_adding) ...[
          const SizedBox(height: Spacing.md),
          FormSheetField(
            label: 'Name',
            controller: _newName,
            fieldKey: const Key('split-person-name'),
            textCapitalization: TextCapitalization.words,
            onSubmitted: (_) => _addTyped(),
            trailingIcon: AppIcons.check,
            trailingIconColor: colors.accent,
          ),
        ],
        const SizedBox(height: Spacing.md),
        FormSegmented(
          labels: const ['Equal', 'By amount'],
          selectedIndex: _byAmount ? 1 : 0,
          selectedColor: colors.accent,
          onChanged: _setMode,
        ),
        const SizedBox(height: Spacing.md),
        for (final person in _people) _personRow(person, colors),
        _yourPartRow(colors),
        if (_over) ...[
          const SizedBox(height: Spacing.xs),
          Text(
            'More than ${money(widget.total, symbol)}',
            key: const Key('split-error'),
            style: AppType.caption.copyWith(color: colors.expense),
          ),
        ],
      ],
    );
  }

  Widget _personRow(String person, AppColors colors) {
    final index = _people.indexOf(person);
    final value = _values[index];
    return Padding(
      padding: const EdgeInsets.only(bottom: Spacing.sm),
      child: Row(
        key: Key('split-row-$person'),
        children: [
          ProfileAvatar(
            name: person,
            size: DesignTokens.lentAvatar,
            style: 'initial',
          ),
          const SizedBox(width: Spacing.md),
          Expanded(
            child: Text(
              person,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.title.copyWith(color: colors.textPrimary),
            ),
          ),
          const SizedBox(width: Spacing.md),
          if (_byAmount)
            SizedBox(
              width: 150,
              child: FormSheetField(
                label: 'Amount',
                controller: _controller(person),
                fieldKey: Key('split-amount-$person'),
                prefixText: '${displaySymbol(widget.symbol)} ',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: const [AmountInputFormatter()],
                onChanged: (_) => setState(() {}),
              ),
            )
          else
            Text(
              money(value ?? 0, widget.symbol),
              key: Key('split-equal-$person'),
              style: AppType.amount.copyWith(color: colors.textPrimary),
            ),
        ],
      ),
    );
  }

  Widget _yourPartRow(AppColors colors) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Spacing.sm),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Your part',
              style: AppType.body.copyWith(color: colors.textSecondary),
            ),
          ),
          Text(
            money(_yourPart, widget.symbol),
            key: const Key('split-your-part'),
            style: AppType.amount.copyWith(
              color: _over ? colors.expense : colors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
