import 'package:flutter/foundation.dart' hide Category;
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
  bool _movedOpen = false;
  bool _leftOpen = false;

  /// How many questions this sheet started with, for "1 of 4".
  late final int _asked = _sorted.check.where((r) => r.askOwner).length;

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
      _sorted.moved.where((m) => _ticked(m.records.first.id)).length +
      _sorted.skipped.where((r) => _ticked(r.record.id)).length;

  Future<void> _finish() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _failed = false;
    });
    final watch = Stopwatch()..start();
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
    // One left unticked keeps the record it already has.
    picks.addAll(_sorted.skipped.where((r) => _ticked(r.record.id)));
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
    // Times and a count only, never content.
    if (kDebugMode) {
      debugPrint(
        'SMS save: ${watch.elapsedMilliseconds} ms, '
        '${built.entries.length} entries',
      );
    }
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

  /// Signed and coloured as History has it; no [income] for moved money,
  /// which is neither.
  String _money(double amount, bool? income) =>
      '${income == null
          ? ''
          : income
          ? '+'
          : '\u2212'}'
      '${moneyOrHidden(amount, _store.hideBalance)}';

  Color? _moneyColor(bool? income) => income == null
      ? null
      : income
      ? AppColors.of(context).income
      : AppColors.of(context).expense;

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

  /// A tickable row, read by TalkBack as one checkable item. All are one
  /// height: a line each, and the date under the amount.
  Widget _row({
    required String id,
    required Category category,
    Widget? leading,
    required String title,
    required String subtitle,
    required double amount,
    required DateTime date,
    required bool? income,
    required bool ticked,
  }) => MergeSemantics(
    child: AppListRow(
      key: Key('sms-row-$id'),
      category: category,
      leading: leading,
      title: title,
      subtitle: subtitle,
      amount: _money(amount, income),
      amountColor: _moneyColor(income),
      amountCaption: appDayShort(date),
      amountBelow: _largeText,
      trailing: Padding(
        padding: const EdgeInsets.only(left: Spacing.sm),
        child: CheckCircle(checked: ticked),
      ),
      onTap: () => _toggle(id, ticked),
    ),
  );

  Widget _captureRow(
    CaptureRow row, {
    required bool ready,
    bool skipped = false,
  }) {
    final c = row.candidate;
    final category = _store.categoryOf(captureCategory(_store, row));
    final title = captureTitle(row);
    final doubt = row.doubt;
    final remark = c.note.isNotEmpty && c.note != title ? c.note : '';
    return _row(
      id: row.record.id,
      category: category,
      title: title,
      subtitle: doubt != null
          ? _why(doubt)
          : skipped
          ? 'You left this out'
          : [category.name, if (remark.isNotEmpty) remark].join(' · '),
      amount: c.amount,
      date: c.date,
      income: c.isIncome,
      ticked: _ticked(row.record.id, ready: ready),
    );
  }

  /// The one question on show.
  Widget _askCard(CaptureRow row) {
    final c = row.candidate;
    final id = row.record.id;
    final mine = TonalPillButton(
      key: Key('sms-mine-$id'),
      label: 'Mine',
      compact: true,
      maxLines: 2,
      onPressed: () => _answer(row, true),
    );
    final other = TonalPillButton(
      key: Key('sms-notmine-$id'),
      label: 'Someone else’s',
      compact: true,
      neutral: true,
      maxLines: 2,
      onPressed: () => _answer(row, false),
    );
    return AppCardSegment(
      first: true,
      last: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          MergeSemantics(
            child: AppListRow(
              key: Key('sms-row-$id'),
              category: _store.categoryOf(captureCategory(_store, row)),
              leading: const SettingsIconBadge(AppIcons.wallet),
              title: askTitle(c),
              subtitle: c.other.isEmpty
                  ? 'No account number given'
                  : c.note.isNotEmpty
                  ? c.note
                  : _mode(c.mode),
              amount: _money(c.amount, c.isIncome),
              amountColor: _moneyColor(c.isIncome),
              amountCaption: appDayShort(c.date),
              amountBelow: _largeText,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              DesignTokens.listPaddingH,
              0,
              DesignTokens.listPaddingH,
              Spacing.sm,
            ),
            // Large text needs the card's width for each.
            child: _largeText
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [mine, other],
                  )
                : Row(
                    children: [
                      Expanded(child: mine),
                      const SizedBox(width: Spacing.sm),
                      Expanded(child: other),
                    ],
                  ),
          ),
        ],
      ),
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
      title: moveTitle(move),
      subtitle: 'Not counted',
      amount: c.amount,
      date: c.date,
      income: null,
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
    final asks = [
      for (final r in check)
        if (r.askOwner) r,
    ];
    final doubts = [
      for (final r in check)
        if (!r.askOwner) r,
    ];
    final items = <WidgetBuilder>[];
    void heading(String title, String? count) {
      final top = items.isEmpty ? 0.0 : Spacing.xl;
      items.add(
        (_) => Padding(
          padding: EdgeInsets.only(top: top, bottom: Spacing.md),
          child: FormSectionTitle(title, maxLines: 3, trailing: count),
        ),
      );
    }

    void section(String title, List<CaptureRow> rows, {required bool ready}) {
      if (rows.isEmpty) return;
      heading(title, '${rows.length}');
      for (var i = 0; i < rows.length; i++) {
        items.add(
          (_) => AppCardSegment(
            first: i == 0,
            last: i == rows.length - 1,
            dividerIndent: _tileInset,
            child: _captureRow(rows[i], ready: ready),
          ),
        );
      }
    }

    if (asks.isNotEmpty) {
      heading(
        'Is this account yours?',
        _asked > 1 ? '${(_asked - asks.length + 1).clamp(1, _asked)} of $_asked' : null,
      );
      items.add((_) => _askCard(asks.first));
    }
    section('Check first', doubts, ready: false);
    section('Ready', ready, ready: true);
    return items..addAll(_folds(spaced: items.isNotEmpty));
  }

  /// One card: what moved and what was left out, a line each until opened.
  List<WidgetBuilder> _folds({required bool spaced}) {
    final moved = _newestFirst(
      _sorted.moved,
      (m) => (m.moneyOut ?? m.moneyIn)!.date,
    );
    final skipped = _newestFirst(_sorted.skipped, (r) => r.candidate.date);
    // Sorted oldest first; the newest are the ones worth a look.
    final left = _sorted.leftOut.reversed.take(_leftOutShown).toList();
    final leftCount = skipped.length + _sorted.leftOut.length;

    // Each part with where the line under a row of its kind starts.
    final parts = <({bool header, double indent, WidgetBuilder build})>[];
    void row(double indent, WidgetBuilder build) =>
        parts.add((header: false, indent: indent, build: build));
    void fold(String title, int count, bool open, VoidCallback onTap) =>
        parts.add((
          header: true,
          indent: DesignTokens.listPaddingH,
          build: (_) =>
              _FoldRow(title: title, count: count, open: open, onTap: onTap),
        ));

    if (moved.isNotEmpty) {
      fold(
        'Moved between your accounts',
        moved.length,
        _movedOpen,
        () => setState(() => _movedOpen = !_movedOpen),
      );
      if (_movedOpen) {
        for (final move in moved) {
          row(_tileInset, (_) => _moveRow(move));
        }
      }
    }
    if (leftCount > 0) {
      fold(
        'Left out',
        leftCount,
        _leftOpen,
        () => setState(() => _leftOpen = !_leftOpen),
      );
      if (_leftOpen) {
        for (final r in skipped) {
          row(_tileInset, (_) => _captureRow(r, ready: false, skipped: true));
        }
        for (final r in left) {
          row(DesignTokens.listPaddingH, (_) => _leftOutRow(r));
        }
      }
    }

    final items = <WidgetBuilder>[
      for (var i = 0; i < parts.length; i++)
        (context) {
          final card = AppCardSegment(
            first: i == 0,
            last: i == parts.length - 1,
            dividerIndent: i + 1 < parts.length && parts[i + 1].header
                ? DesignTokens.listPaddingH
                : parts[i].indent,
            child: parts[i].build(context),
          );
          return i == 0 && spaced
              ? Padding(
                  padding: const EdgeInsets.only(top: Spacing.lg),
                  child: card,
                )
              : card;
        },
    ];
    final more = _sorted.leftOut.length - left.length;
    if (_leftOpen && more > 0) {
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

/// A part of the card that starts closed: the whole line opens it.
class _FoldRow extends StatelessWidget {
  const _FoldRow({
    required this.title,
    required this.count,
    required this.open,
    required this.onTap,
  });

  final String title;
  final int count;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return MergeSemantics(
      child: Semantics(
        button: true,
        expanded: open,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: Sizes.minTap),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: DesignTokens.listPaddingH,
                vertical: DesignTokens.listPaddingV,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.body.copyWith(
                        fontSize: DesignTokens.listTitleSize,
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: Spacing.sm),
                  Text(
                    '$count',
                    style: AppType.caption.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                  const SizedBox(width: Spacing.xs),
                  Icon(
                    open ? AppIcons.chevronUp : AppIcons.chevronDown,
                    size: 20,
                    color: colors.textSecondary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
