import 'package:flutter/material.dart';

import '../app_dates.dart';
import '../format.dart';
import '../store.dart';
import '../sync/capture_sort.dart';
import '../sync/sms.dart';
import '../sync/sms_scan.dart';
import '../theme/app_icons.dart';
import '../theme/haptics.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'app_card.dart';
import 'app_list_row.dart';
import 'app_snack_bar.dart';
import 'check_circle.dart';
import 'choice_grid.dart';
import 'form/form_sheet.dart';
import 'form/sheet_style.dart';
import 'settings_row.dart';
import 'tonal_pill_button.dart';

/// Left out messages listed before "and N more".
const _leftOutShown = 20;

/// What a scan found, to look over before anything is added.
Future<void> showSmsReviewSheet(
  BuildContext context, {
  required ExpenseStore store,
  required CaptureSorter sorter,
  required ScaffoldMessengerState messenger,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: AppColors.of(context).surface2,
  barrierColor: SheetStyle.scrimOf(context),
  shape: SheetStyle.shape(context),
  builder: (_) =>
      SmsReviewSheet(store: store, sorter: sorter, messenger: messenger),
);

class SmsReviewSheet extends StatefulWidget {
  const SmsReviewSheet({
    super.key,
    required this.store,
    required this.sorter,
    required this.messenger,
  });

  final ExpenseStore store;
  final CaptureSorter sorter;

  /// The screen's, for the message after the sheet has closed.
  final ScaffoldMessengerState messenger;

  @override
  State<SmsReviewSheet> createState() => _SmsReviewSheetState();
}

class _SmsReviewSheetState extends State<SmsReviewSheet> {
  late CaptureSorted _sorted = widget.sorter();

  /// Ticks the owner set, by record id. A row without one is ticked when it
  /// is ready, so sorting again keeps what was chosen.
  final _choice = <String, bool>{};

  /// "Is this yours?" for messages that name no number worth remembering.
  final _answers = <String, bool>{};
  bool _saving = false;
  bool _failed = false;

  ExpenseStore get _store => widget.store;

  bool _ticked(String id, {bool ready = false}) => _choice[id] ?? ready;

  void _toggle(String id, bool ticked) {
    if (_saving) return;
    Haptics.selection();
    setState(() {
      _choice[id] = !ticked;
      _failed = false;
    });
  }

  Future<void> _answer(CaptureRow row, bool mine) async {
    if (_saving) return;
    Haptics.selection();
    final number = row.candidate.other;
    if (number.isNotEmpty && sameNumber(number, number)) {
      await _store.rememberAccount(number, mine: mine);
    } else {
      _answers[row.record.id] = mine;
    }
    if (!mounted) return;
    setState(() {
      _sorted = widget.sorter(_answers);
      _failed = false;
    });
  }

  /// The rows ticked for adding.
  int get _count =>
      _sorted.ready.where((r) => _ticked(r.record.id, ready: true)).length +
      _sorted.check
          .where((r) => !r.askOwner && _ticked(r.record.id))
          .length +
      _sorted.moved.where((m) => _ticked(m.records.first.id)).length;

  Future<void> _finish() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _failed = false;
    });
    final picks = <CaptureRow>[];
    final others = <CaptureRecord>[];
    // The second side of a ticked move, linked to the entry of the first, so
    // Undo brings both back together.
    final sides = <String, List<CaptureRecord>>{};
    for (final (rows, ready) in [(_sorted.ready, true), (_sorted.check, false)]) {
      for (final row in rows) {
        if (row.askOwner) continue;
        if (_ticked(row.record.id, ready: ready)) {
          picks.add(row);
        } else {
          others.add(row.record.copyWith(status: 'skipped'));
        }
      }
    }
    for (final move in _sorted.moved) {
      final first = move.records.first;
      if (_ticked(first.id)) {
        picks.add(
          CaptureRow(
            candidate: (move.moneyOut ?? move.moneyIn)!,
            record: first,
          ),
        );
        sides[first.id] = move.records.sublist(1);
      } else {
        others.addAll(move.records.map((r) => r.copyWith(status: 'moved')));
      }
    }
    final waiting = _sorted.check.where((r) => r.askOwner).length;
    final built = buildCaptured(_store, picks);
    for (final record in built.records) {
      for (final other in sides[record.id] ?? const <CaptureRecord>[]) {
        others.add(other.copyWith(status: 'moved', txnId: record.txnId));
      }
    }
    final saved = await _store.saveCaptured(
      entries: built.entries,
      records: [...built.records, ...others],
    );
    if (!saved) {
      if (mounted) {
        setState(() {
          _saving = false;
          _failed = true;
        });
      }
      return;
    }
    _store.smsToCheck = waiting;
    final have = {for (final t in _store.transactions) t.id};
    final added = [
      for (final t in built.entries)
        if (have.contains(t.id)) t.id,
    ];
    final store = _store;
    final messenger = widget.messenger;
    if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
      Navigator.of(context).pop();
    }
    if (added.isEmpty || !messenger.mounted) return;
    AppSnackBar.undo(
      messenger,
      'Added ${added.length} from SMS',
      icon: AppIcons.sms,
      onUndo: () async {
        if (!await store.undoCaptured(added)) {
          AppSnackBar.showOn(messenger, 'Could not undo.');
        }
      },
    );
  }

  String _money(double amount, bool income) =>
      '${income ? '+' : ''}${moneyOrHidden(amount, _store.hideBalance)}';

  static String _number(String printed) => printed.replaceAll('*', '•');

  static String _title(SmsCandidate c) {
    if (c.merchant.isNotEmpty) {
      return c.isIncome ? 'From ${c.merchant}' : c.merchant;
    }
    return c.note.isNotEmpty ? c.note : c.sender;
  }

  static String _askTitle(SmsCandidate c) {
    final side = c.isIncome ? 'From' : 'To';
    if (c.other.isNotEmpty) return '$side ${_number(c.other)}';
    if (c.otherName.isNotEmpty) return '$side ${c.otherName}';
    return c.kind == MoneyKind.load ? 'Wallet load' : _title(c);
  }

  static String _place(SmsCandidate c) {
    if (c.mode != 'ewallet') return 'Bank';
    final sender = c.sender.toLowerCase();
    if (sender.contains('esewa')) return 'eSewa';
    if (sender.contains('khalti')) return 'Khalti';
    if (sender.contains('ime')) return 'IME Pay';
    return 'Wallet';
  }

  static String _moveTitle(MovedRow move) {
    final out = move.moneyOut, into = move.moneyIn;
    final c = (out ?? into)!;
    if (c.kind == MoneyKind.cash) return 'Cash from ATM';
    if (out != null && into != null) {
      return '${_place(out)} to ${_place(into)}';
    }
    if (c.otherName.isNotEmpty) {
      return c.isIncome
          ? '${c.otherName} to ${_place(c)}'
          : '${_place(c)} to ${c.otherName}';
    }
    if (c.other.isEmpty && c.kind == MoneyKind.load && c.isIncome) {
      return 'Bank to ${_place(c)}';
    }
    return _askTitle(c);
  }

  static String _why(Doubt doubt) => switch (doubt) {
    Doubt.duplicate => 'Looks already added',
    Doubt.refund => 'Refund',
    Doubt.unclear => 'Check the amount',
  };

  static String _reason(LeftOut reason) => switch (reason) {
    LeftOut.code => 'One-time code',
    LeftOut.failed => 'Payment failed',
    LeftOut.offer => 'Offer',
    LeftOut.request => 'Payment request',
    LeftOut.otherCurrency => 'Other currency',
  };

  static String _mode(String mode) => switch (mode) {
    'ewallet' => 'E-wallet',
    'cash' => 'Cash',
    _ => 'Bank',
  };

  bool get _largeText => MediaQuery.textScalerOf(context).scale(10) > 15;

  static const double _tileInset =
      DesignTokens.listPaddingH +
      AppIconTileSize.medium +
      DesignTokens.listGap;

  /// A tickable row, read by TalkBack as one checkable item.
  Widget _row({
    required String id,
    required Category category,
    Widget? leading,
    required String title,
    required String subtitle,
    required double amount,
    required bool income,
    required bool ticked,
  }) => MergeSemantics(
    child: AppListRow(
      key: Key('sms-row-$id'),
      category: category,
      leading: leading,
      title: title,
      subtitle: subtitle,
      subtitleMaxLines: 2,
      amount: _money(amount, income),
      amountColor: income ? AppColors.of(context).income : null,
      amountBelow: _largeText,
      trailing: Padding(
        padding: const EdgeInsets.only(left: Spacing.sm),
        child: CheckCircle(checked: ticked),
      ),
      onTap: () => _toggle(id, ticked),
    ),
  );

  Widget _captureRow(CaptureRow row, {required bool ready}) {
    final c = row.candidate;
    final category = _store.categoryOf(captureCategory(_store, row));
    final title = row.isCharge ? kBankCharge : _title(c);
    final date = appDayShort(c.date);
    final doubt = row.doubt;
    final last = c.note.isNotEmpty && c.note != title ? c.note : _mode(c.mode);
    return _row(
      id: row.record.id,
      category: category,
      title: title,
      subtitle: doubt != null
          ? '${_why(doubt)} · $date'
          : '${category.name} · $date · $last',
      amount: c.amount,
      income: c.isIncome,
      ticked: _ticked(row.record.id, ready: ready),
    );
  }

  Widget _askRow(CaptureRow row) {
    final c = row.candidate;
    final id = row.record.id;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        MergeSemantics(
          child: AppListRow(
            key: Key('sms-row-$id'),
            category: _store.categoryOf(captureCategory(_store, row)),
            leading: const SettingsIconBadge(AppIcons.wallet),
            title: _askTitle(c),
            subtitle: 'Is this account yours? · ${appDayShort(c.date)}',
            subtitleMaxLines: 3,
            amount: _money(c.amount, c.isIncome),
            amountColor: c.isIncome ? AppColors.of(context).income : null,
            amountBelow: _largeText,
          ),
        ),
        Padding(
          // Under the row's text; large text needs the tile's width too.
          padding: EdgeInsets.only(
            left: _largeText ? DesignTokens.listPaddingH : _tileInset,
            right: DesignTokens.listPaddingH,
            bottom: Spacing.xs,
          ),
          child: Wrap(
            spacing: Spacing.sm,
            children: [
              TonalPillButton(
                key: Key('sms-mine-$id'),
                label: 'Mine',
                compact: true,
                onPressed: () => _answer(row, true),
              ),
              TonalPillButton(
                key: Key('sms-notmine-$id'),
                label: 'Someone else’s',
                compact: true,
                neutral: true,
                onPressed: () => _answer(row, false),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _moveRow(MovedRow move) {
    final c = (move.moneyOut ?? move.moneyIn)!;
    final id = move.records.first.id;
    return _row(
      id: id,
      category: _store.categoryOf('other'),
      leading: SettingsIconBadge(
        c.kind == MoneyKind.cash ? AppIcons.cashMachine : AppIcons.movedMoney,
      ),
      title: _moveTitle(move),
      subtitle: '${appDayShort(c.date)} · Not counted',
      amount: c.amount,
      income: false,
      ticked: _ticked(id),
    );
  }

  Widget _leftOutRow(LeftOutRow row) {
    var line = row.body.replaceAll(RegExp(r'\s+'), ' ').trim();
    // A one-time code is never shown, hidden amounts or not.
    if (_store.hideBalance || row.reason == LeftOut.code) {
      line = line.replaceAll(RegExp(r'\p{Nd}[\p{Nd},.]*', unicode: true), '••••');
    }
    return MergeSemantics(
      child: AppListRow(
        category: _store.categoryOf('other'),
        showTile: false,
        title: _reason(row.reason),
        subtitle: line,
        subtitleMaxLines: _largeText ? 2 : 1,
        amount: '',
      ),
    );
  }

  /// [rows] newest first; a charge stays under its own message.
  static List<T> _newestFirst<T>(List<T> rows, DateTime Function(T) date) {
    final order = [for (var i = 0; i < rows.length; i++) i]
      ..sort((a, b) {
        final byDate = date(rows[b]).compareTo(date(rows[a]));
        return byDate != 0 ? byDate : a.compareTo(b);
      });
    return [for (final i in order) rows[i]];
  }

  /// The body as a list of builders, so a long one is built as it scrolls.
  List<WidgetBuilder> _body() {
    final ready = _newestFirst(_sorted.ready, (r) => r.candidate.date);
    final check = _newestFirst(_sorted.check, (r) => r.candidate.date);
    final moved = _newestFirst(
      _sorted.moved,
      (m) => (m.moneyOut ?? m.moneyIn)!.date,
    );
    final items = <WidgetBuilder>[];
    void section(
      String title,
      int count,
      Widget Function(int) row, {
      double indent = _tileInset,
    }) {
      if (count == 0) return;
      final top = items.isEmpty ? 0.0 : Spacing.xl;
      items.add(
        (_) => Padding(
          padding: EdgeInsets.only(top: top, bottom: Spacing.md),
          child: FormSectionTitle(title, maxLines: 2),
        ),
      );
      for (var i = 0; i < count; i++) {
        items.add(
          (_) => AppCardSegment(
            first: i == 0,
            last: i == count - 1,
            dividerIndent: indent,
            child: row(i),
          ),
        );
      }
    }

    section(
      'Ready',
      ready.length,
      (i) => _captureRow(ready[i], ready: true),
    );
    section('Check first', check.length, (i) {
      final row = check[i];
      return row.askOwner ? _askRow(row) : _captureRow(row, ready: false);
    });
    section(
      'Moved between your accounts',
      moved.length,
      (i) => _moveRow(moved[i]),
    );
    // Sorted oldest first; the newest are the ones worth a look.
    final left = _sorted.leftOut.reversed.take(_leftOutShown).toList();
    section(
      'Left out',
      left.length,
      (i) => _leftOutRow(left[i]),
      indent: DesignTokens.listPaddingH,
    );
    final more = _sorted.leftOut.length - left.length;
    if (more > 0) {
      items.add(
        (context) => Padding(
          padding: const EdgeInsets.only(top: Spacing.sm),
          child: Text(
            'and $more more',
            style: AppType.caption.copyWith(
              color: AppColors.of(context).textSecondary,
            ),
          ),
        ),
      );
    }
    return items;
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final items = _body();
    final count = _count;
    final summary = [
      if (_sorted.ready.isNotEmpty) '${_sorted.ready.length} ready',
      if (_sorted.check.isNotEmpty) '${_sorted.check.length} to check',
    ].join(' · ');
    return FormSheetShell(
      title: 'From SMS',
      subtitle: summary.isEmpty ? 'Nothing new to add' : summary,
      itemCount: items.length,
      itemBuilder: (context, i) => items[i](context),
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_failed)
            Padding(
              padding: const EdgeInsets.only(bottom: Spacing.sm),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  'Could not save. Nothing was added.',
                  style: AppType.caption.copyWith(color: colors.expense),
                ),
              ),
            ),
          FormSheetFooter(
            cta: count == 0 ? 'Done' : 'Add $count',
            enabled: !_saving,
            saveKey: const Key('sms-review-save'),
            leftAction: (
              key: const Key('form-sheet-cancel'),
              label: 'Cancel',
              onPressed: () {
                if (!_saving) Navigator.of(context).pop();
              },
            ),
            onSave: _finish,
          ),
        ],
      ),
      children: const [],
    );
  }
}
