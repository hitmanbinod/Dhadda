import 'dart:math' as math;

import 'package:flutter/foundation.dart' hide Category;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:intl/intl.dart';

import '../app_dates.dart';
import '../format.dart';
import '../store.dart';
import '../sync/capture_sort.dart';
import '../sync/pay_apps.dart';
import '../sync/sms.dart';
import '../sync/sms_banks.dart';
import '../sync/sms_parse.dart';
import '../sync/sms_scan.dart';
import '../theme/app_icons.dart';
import '../theme/haptics.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/shape.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'app_card.dart';
import 'app_list_row.dart';
import 'app_snack_bar.dart';
import 'category_picker_sheet.dart';
import 'check_circle.dart';
import 'choice_grid.dart';
import 'form/form_sheet.dart';
import 'form/sheet_style.dart';
import 'settings_row.dart';
import 'tonal_pill_button.dart';

/// Left out messages listed before "and N more".
const _leftOutShown = 20;

/// Where the rows under review came from.
class ReviewSource {
  const ReviewSource(this.from, {required this.icon, required this.file});

  /// "SMS", "eSewa": as in "From eSewa" and "Added 3 from eSewa".
  final String from;
  final IconData icon;

  /// A statement: it counts what is already added and asks no SMS questions.
  final bool file;

  static const sms = ReviewSource('SMS', icon: AppIcons.sms, file: false);
}

/// A statement whose dates read both ways. [sorter] reads it as answered.
class DateQuestion {
  const DateQuestion({
    required this.sample,
    required this.dayFirst,
    required this.monthFirst,
    required this.sorter,
  });

  final String sample;
  final DateTime dayFirst;
  final DateTime monthFirst;
  final CaptureSorter Function(bool dayFirst) sorter;
}

/// What a scan or a statement found, to look over before anything is added.
Future<void> showSmsReviewSheet(
  BuildContext context, {
  required ExpenseStore store,
  required CaptureSorter sorter,
  required ScaffoldMessengerState messenger,
  ReviewSource source = ReviewSource.sms,
  DateQuestion? dates,
  List<String> notices = const [],
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: AppColors.of(context).surface2,
  barrierColor: SheetStyle.scrimOf(context),
  shape: SheetStyle.shape(context),
  builder: (_) => SmsReviewSheet(
    store: store,
    sorter: sorter,
    messenger: messenger,
    source: source,
    dates: dates,
    notices: notices,
  ),
);

class SmsReviewSheet extends StatefulWidget {
  const SmsReviewSheet({
    super.key,
    required this.store,
    required this.sorter,
    required this.messenger,
    this.source = ReviewSource.sms,
    this.dates,
    this.notices = const [],
  });

  /// The kept notifications this was made from: all but those still waiting
  /// for an answer are dropped once it is finished.
  final List<String> notices;

  final ExpenseStore store;
  final CaptureSorter sorter;
  final ReviewSource source;
  final DateQuestion? dates;

  /// The screen's, for the message after the sheet has closed.
  final ScaffoldMessengerState messenger;

  @override
  State<SmsReviewSheet> createState() => _SmsReviewSheetState();
}

class _SmsReviewSheetState extends State<SmsReviewSheet> {
  late CaptureSorter _sorter = widget.sorter;
  late CaptureSorted _sorted;

  /// Ticks the owner set, by record id. A row without one is ticked when it
  /// is ready, so sorting again keeps what was chosen.
  final _choice = <String, bool>{};

  /// "Is this yours?" for messages that name no number worth remembering;
  /// null is "Not sure".
  final _answers = <String, bool?>{};

  /// "Spent or received?" by record id: true is received, null "Not sure".
  final _ways = <String, bool?>{};

  /// Rows left out as "Not sure" that were tapped, and are asked where they are.
  final _askAgain = <String>{};

  /// Categories picked from a row's icon, by record id.
  final _categories = <String, String>{};
  bool _saving = false;
  bool _failed = false;
  bool _movedOpen = false;
  bool _leftOpen = false;
  bool _dated = false;

  /// How many questions this sheet started with, for "1 of 4".
  late int _asked;
  late int _askedWays;

  // Put in order once per sort, not on every build.
  late List<CaptureRow> _ready, _doubts, _skipped, _wayQuestions;
  late List<List<CaptureRow>> _questions;
  late List<MovedRow> _moved;

  ExpenseStore get _store => widget.store;
  bool get _file => widget.source.file;

  @override
  void initState() {
    super.initState();
    _show(_sorter());
    _asked = _questions.length;
    _askedWays = _wayQuestions.length;
  }

  void _show(CaptureSorted sorted) {
    _sorted = sorted;
    _ready = _newestFirst(sorted.ready, (r) => r.candidate.date);
    final check = _newestFirst(sorted.check, (r) => r.candidate.date);
    _wayQuestions = [
      for (final r in check)
        if (r.askWay) r,
    ];
    _doubts = [
      for (final r in check)
        if (!r.askOwner && !r.askWay) r,
    ];
    // A bank a statement only names is one question for all its rows.
    final questions = <String, List<CaptureRow>>{};
    for (final r in check) {
      if (!r.askOwner) continue;
      final bank = r.candidate.otherBank.toLowerCase();
      (questions[bank.isEmpty ? r.record.id : 'bank:$bank'] ??= []).add(r);
    }
    _questions = [...questions.values];
    _moved = _newestFirst(
      sorted.moved,
      (m) => (m.moneyOut ?? m.moneyIn)!.date,
    );
    _skipped = _newestFirst(sorted.skipped, (r) => r.candidate.date);
  }

  bool _ticked(String id, {bool ready = false}) => _choice[id] ?? ready;

  void _toggle(String id, bool ticked) {
    if (_saving) return;
    Haptics.selection();
    setState(() {
      _choice[id] = !ticked;
      _failed = false;
    });
  }

  /// Ticks every Ready row, or none when all are ticked.
  void _selectAll(bool ticked) {
    if (_saving) return;
    Haptics.selection();
    setState(() {
      for (final r in _ready) {
        _choice[r.record.id] = !ticked;
      }
      _failed = false;
    });
  }

  Future<void> _answer(List<CaptureRow> rows, bool? mine) async {
    if (_saving) return;
    Haptics.selection();
    final c = rows.first.candidate;
    final number = c.other;
    if (mine != null && c.otherBank.isNotEmpty) {
      await _store.rememberBank(c.otherBank, mine: mine);
    } else if (mine != null &&
        number.isNotEmpty &&
        sameNumber(number, number)) {
      await _store.rememberAccount(number, mine: mine);
    } else {
      for (final row in rows) {
        _answers[row.record.id] = mine;
      }
    }
    if (!mounted) return;
    setState(() {
      _resort();
      _failed = false;
    });
  }

  void _resort() {
    _show(_sorter(_answers, _ways));
    // An answer can raise the next kind of question.
    _asked = math.max(_asked, _questions.length);
  }

  void _answerWay(CaptureRow row, bool? received) {
    if (_saving) return;
    Haptics.selection();
    final id = row.record.id;
    setState(() {
      _ways[id] = received;
      // One asked again was tapped to be added.
      if (_askAgain.remove(id) && received != null) _choice[id] = true;
      _resort();
      _failed = false;
    });
  }

  Future<void> _pickCategory(CaptureRow row) async {
    if (_saving) return;
    final id = row.record.id;
    final picked = await showCategoryPicker(
      context,
      _store,
      type: row.candidate.isIncome ? 'income' : 'expense',
      selectedId: _categories[id] ?? captureCategory(_store, row),
    );
    if (picked == null || !mounted) return;
    setState(() => _categories[id] = picked);
  }

  void _answerDate(bool dayFirst) {
    if (_saving) return;
    Haptics.selection();
    setState(() {
      _dated = true;
      _failed = false;
      _sorter = widget.dates!.sorter(dayFirst);
      // Another reading of the dates is other rows.
      _choice.clear();
      _answers.clear();
      _ways.clear();
      _askAgain.clear();
      _categories.clear();
      _show(_sorter());
      _asked = _questions.length;
      _askedWays = _wayQuestions.length;
    });
  }

  /// The rows ticked for adding.
  int get _count =>
      _sorted.ready.where((r) => _ticked(r.record.id, ready: true)).length +
      _sorted.check
          .where((r) => !r.askOwner && !r.askWay && _ticked(r.record.id))
          .length +
      _sorted.moved.where((m) => _ticked(m.records.first.id)).length +
      _sorted.skipped
          .where((r) => !r.askWay && _ticked(r.record.id))
          .length;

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
        if (row.askOwner || row.askWay) continue;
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
    // One left unticked keeps the record it already has; "Not sure" has none
    // yet, and gets one so it is not asked again.
    for (final row in _sorted.skipped) {
      final id = row.record.id;
      if (!row.askWay && _ticked(id)) {
        picks.add(row);
      } else if (_answers.containsKey(id) && _answers[id] == null ||
          _ways.containsKey(id) && _ways[id] == null) {
        others.add(row.record.copyWith(status: 'skipped'));
      }
    }
    final unanswered = [
      for (final r in _sorted.check)
        if (r.askOwner || r.askWay) r,
    ];
    final waiting = unanswered.length;
    final built = buildCaptured(_store, picks, categories: _categories);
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
        '${widget.source.from} save: ${watch.elapsedMilliseconds} ms, '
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
    final dropped = {...widget.notices}
      ..removeAll([for (final r in unanswered) r.candidate.id]);
    // A statement's questions are asked again when it is imported again.
    if (!_file) _store.smsToCheck = waiting;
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
    if (added.isEmpty || !messenger.mounted) {
      await payApps.drop(dropped);
      return;
    }
    // Undo needs their words again, so they go only once it is off offer.
    payApps.held.addAll(dropped);
    AppSnackBar.undo(
      messenger,
      _file
          ? 'Added ${added.length} from ${widget.source.from}'
          : 'Added ${added.length} '
                '${added.length == 1 ? 'payment' : 'payments'}',
      icon: widget.source.icon,
      onExpire: () {
        payApps.held.removeAll(dropped);
        payApps.drop(dropped);
      },
      onUndo: () async {
        payApps.held.removeAll(dropped);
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
      ? AppColors.of(context).moneyIn
      : AppColors.of(context).textPrimary;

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
    LeftOut.notCompleted => 'Not completed',
  };

  static String _mode(String mode) => switch (mode) {
    'ewallet' => 'E-wallet',
    'cash' => 'Cash',
    'card' => 'Card',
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
    VoidCallback? onIconTap,
    VoidCallback? onTap,
  }) {
    final row = AppListRow(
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
      onTap: onTap ?? () => _toggle(id, ticked),
      onIconTap: onIconTap,
      iconTapKey: Key('sms-category-$id'),
    );
    return MergeSemantics(
      child: onIconTap == null
          ? row
          : Semantics(
              customSemanticsActions: {
                const CustomSemanticsAction(label: 'Choose category'):
                    onIconTap,
              },
              child: row,
            ),
    );
  }

  Widget _captureRow(
    CaptureRow row, {
    required bool ready,
    bool skipped = false,
  }) {
    final c = row.candidate;
    final category = _store.categoryOf(
      _categories[row.record.id] ?? captureCategory(_store, row),
    );
    // Dhadda's own file may hold an entry with a category and nothing else.
    final title = c.category.isNotEmpty && c.note.isEmpty
        ? category.name
        : captureTitle(row);
    final doubt = row.doubt;
    final remark = c.note.isNotEmpty && c.note != title
        ? c.note
        // An app payment says where it came from, or that it named nobody.
        : c.source.isNotEmpty && !row.isCharge
        ? (!c.isIncome && title == '${c.source} payment'
              ? 'no shop named'
              : c.source)
        : !_file
        ? ''
        : c.account.isNotEmpty
        ? c.account
        : _mode(c.mode);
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
      income: row.askWay ? null : c.isIncome,
      ticked: !row.askWay && _ticked(row.record.id, ready: ready),
      onIconTap: row.askWay ? null : () => _pickCategory(row),
      // Which way it went has to be known before it can be added.
      onTap: row.askWay && !_saving
          ? () => setState(() => _askAgain.add(row.record.id))
          : null,
    );
  }

  /// Digits are masked as the amounts are.
  String _masked(String line, {bool always = false}) =>
      always || _store.hideBalance
      ? line.replaceAll(RegExp(r'\p{Nd}[\p{Nd},.]*', unicode: true), '••••')
      : line;

  /// The bank's own words about a transfer, to tell which one it was.
  String _quote(SmsCandidate c) {
    final narration = bankNarration(c.sender, c.body);
    return _masked(
      (narration.isEmpty ? c.body : narration)
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim(),
    );
  }

  Widget _answerRow(List<Widget> buttons) => Padding(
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
            children: buttons,
          )
        : Row(
            children: [
              for (final (i, button) in buttons.indexed) ...[
                if (i > 0) const SizedBox(width: Spacing.sm),
                Expanded(child: button),
              ],
            ],
          ),
  );

  Widget _answerButton(
    String key,
    String label,
    VoidCallback onPressed, {
    bool neutral = true,
  }) => TonalPillButton(
    key: Key(key),
    label: label,
    compact: true,
    neutral: neutral,
    maxLines: 2,
    onPressed: onPressed,
  );

  String _weekdayAndTime(DateTime date) {
    final time = MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(date),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    return '${DateFormat.EEEE().format(date)}, $time';
  }

  /// The message's own words, three lines at most.
  Widget _quoteBox(Key key, String quote) => Padding(
    padding: const EdgeInsets.fromLTRB(
      DesignTokens.listPaddingH,
      0,
      DesignTokens.listPaddingH,
      Spacing.sm,
    ),
    child: Container(
      key: key,
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.md,
        vertical: Spacing.sm,
      ),
      decoration: BoxDecoration(
        color: AppColors.of(context).field,
        borderRadius: AppShape.of(context).cornerRadius(Radii.field),
      ),
      child: Text(
        '“$quote”',
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        style: AppType.caption.copyWith(
          color: AppColors.of(context).textPrimary,
        ),
      ),
    ),
  );

  /// A notification's words; any long number that is not the sum is masked.
  String _noticeQuote(SmsCandidate c) => _masked(
    c.body
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
        .replaceAllMapped(
          RegExp(r'\p{Nd}{4,}', unicode: true),
          (m) => double.tryParse(m[0]!) == c.amount ? m[0]! : '••••',
        ),
  );

  /// "Spent or received?" about one app payment.
  Widget _wayCard(CaptureRow row) {
    final c = row.candidate;
    final id = row.record.id;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        MergeSemantics(
          child: AppListRow(
            key: Key('sms-row-$id'),
            category: _store.categoryOf('other'),
            leading: const SettingsIconBadge(AppIcons.question),
            title: c.source.isEmpty ? senderTitle(c.sender) : c.source,
            subtitle: _weekdayAndTime(c.date),
            subtitleMaxLines: _largeText ? 2 : 1,
            amount: _money(c.amount, null),
            amountCaption: appDayShort(c.date),
            amountBelow: _largeText,
          ),
        ),
        _quoteBox(Key('way-quote-$id'), _noticeQuote(c)),
        _answerRow([
          _answerButton(
            'way-spent-$id',
            'Spent',
            () => _answerWay(row, false),
            neutral: false,
          ),
          _answerButton(
            'way-received-$id',
            'Received',
            () => _answerWay(row, true),
          ),
          _answerButton(
            'way-unsure-$id',
            'Not sure',
            () => _answerWay(row, null),
          ),
        ]),
      ],
    );
  }

  /// The one question on show.
  Widget _askCard(List<CaptureRow> rows) {
    final row = rows.first;
    final c = row.candidate;
    final id = row.record.id;
    final bank = c.otherBank;
    var total = 0.0;
    for (final r in rows) {
      total += r.candidate.amount;
    }
    // An app's words are quoted only when asking which way the money went.
    final quote = _file || c.source.isNotEmpty ? '' : _quote(c);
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
              title: bank.isEmpty
                  ? askTitle(c)
                  : '${rows.any((r) => r.candidate.isIncome) ? 'From' : 'To'}'
                        ' $bank',
              subtitle: bank.isEmpty
                  ? _weekdayAndTime(c.date)
                  : rows.length == 1
                  ? 'Once in this statement'
                  : '${rows.length} times in this statement',
              subtitleMaxLines: _largeText ? 2 : 1,
              amount: bank.isEmpty
                  ? _money(c.amount, c.isIncome)
                  : _money(total, null),
              amountColor: _moneyColor(bank.isEmpty ? c.isIncome : null),
              amountCaption: bank.isEmpty ? appDayShort(c.date) : 'in total',
              amountBelow: _largeText,
            ),
          ),
          if (quote.isNotEmpty)
            _quoteBox(const Key('sms-ask-quote'), quote),
          _answerRow([
            _answerButton(
              'sms-mine-$id',
              'Yes',
              () => _answer(rows, true),
              neutral: false,
            ),
            _answerButton('sms-notmine-$id', 'No', () => _answer(rows, false)),
            _answerButton(
              'sms-unsure-$id',
              'Not sure',
              () => _answer(rows, null),
            ),
          ]),
        ],
      ),
    );
  }

  Widget _dateCard(DateQuestion dates) {
    final format = DateFormat('d MMMM');
    return AppCardSegment(
      first: true,
      last: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          MergeSemantics(
            child: AppListRow(
              category: _store.categoryOf('other'),
              leading: const SettingsIconBadge(AppIcons.calendar),
              title: 'The file doesn’t say',
              subtitle: 'Used for every row',
              subtitleMaxLines: _largeText ? 2 : 1,
              amount: '',
            ),
          ),
          _answerRow([
            _answerButton(
              'statement-date-day',
              format.format(dates.dayFirst),
              () => _answerDate(true),
              neutral: false,
            ),
            _answerButton(
              'statement-date-month',
              format.format(dates.monthFirst),
              () => _answerDate(false),
            ),
          ]),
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
    // A one-time code is never shown, hidden amounts or not.
    final line = _masked(
      row.body.replaceAll(RegExp(r'\s+'), ' ').trim(),
      always: row.reason == LeftOut.code,
    );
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

  /// The Ready heading ends in Select all. Its 48dp target reaches into the
  /// space around the heading, so the heading is no taller than the others.
  Widget _readyHeading(double top) {
    final painter = TextPainter(
      text: TextSpan(text: 'Ready', style: FormSectionTitle.styleOf(context)),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final line = painter.height;
    painter.dispose();
    final extra = math.max(0.0, (Sizes.minTap - line) / 2);
    final all = _ready.every((r) => _ticked(r.record.id, ready: true));
    return Padding(
      padding: EdgeInsets.only(
        top: math.max(0, top - extra),
        bottom: math.max(0, Spacing.md - extra),
      ),
      child: SizedBox(
        height: math.max(Sizes.minTap, line),
        child: Stack(
          children: [
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.only(right: 24 + Spacing.md),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FormSectionTitle(
                    'Ready',
                    maxLines: 3,
                    trailing: '${_ready.length}',
                  ),
                ),
              ),
            ),
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              width: Sizes.minTap,
              child: IconButton(
                key: const Key('sms-select-all'),
                tooltip: all ? 'Unselect all' : 'Select all',
                onPressed: () => _selectAll(all),
                // The glyph ends on the sheet's right edge.
                padding: EdgeInsets.zero,
                alignment: Alignment.centerRight,
                icon: Icon(
                  AppIcons.selectAll,
                  size: 24,
                  color: AppColors.of(context).accent,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The body as a list of builders, so a long one is built as it scrolls.
  List<WidgetBuilder> _body() {
    final items = <WidgetBuilder>[];
    double top() => items.isEmpty ? 0.0 : Spacing.xl;
    void heading(String title, String? count) {
      final gap = top();
      items.add(
        (_) => Padding(
          padding: EdgeInsets.only(top: gap, bottom: Spacing.md),
          child: FormSectionTitle(title, maxLines: 3, trailing: count),
        ),
      );
    }

    void section(List<CaptureRow> rows, {required bool ready}) {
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

    final dates = widget.dates;
    if (dates != null && !_dated) {
      heading('Which date is ${dates.sample}?', null);
      items.add((_) => _dateCard(dates));
    }
    if (_wayQuestions.isNotEmpty) {
      final of = math.max(_askedWays, _wayQuestions.length);
      heading(
        'Spent or received?',
        of > 1 ? '${of - _wayQuestions.length + 1} of $of' : null,
      );
      items.add(
        (_) => AppCardSegment(
          first: true,
          last: true,
          child: _wayCard(_wayQuestions.first),
        ),
      );
    }
    if (_questions.isNotEmpty) {
      heading(
        'Between your own accounts?',
        _asked > 1
            ? '${(_asked - _questions.length + 1).clamp(1, _asked)} of $_asked'
            : null,
      );
      items.add((_) => _askCard(_questions.first));
    }
    if (_doubts.isNotEmpty) {
      heading('Check first', '${_doubts.length}');
      section(_doubts, ready: false);
    }
    if (_ready.isNotEmpty) {
      final gap = top();
      items.add((_) => _readyHeading(gap));
      section(_ready, ready: true);
    }
    return items..addAll(_folds(spaced: items.isNotEmpty));
  }

  /// One card: what moved and what was left out, a line each until opened.
  List<WidgetBuilder> _folds({required bool spaced}) {
    final moved = _moved;
    final skipped = _skipped;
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
          row(
            _tileInset,
            (_) => _askAgain.contains(r.record.id)
                ? _wayCard(r)
                : _captureRow(r, ready: false, skipped: true),
          );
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
    final toCheck =
        _wayQuestions.length + _questions.length + _doubts.length;
    final found = [
      if (_ready.isNotEmpty) '${_ready.length} ready',
      if (toCheck > 0) '$toCheck to check',
    ];
    final summary = [
      if (found.isEmpty) 'Nothing new to add' else ...found,
      if (_sorted.already > 0) '${_sorted.already} already added',
    ].join(' · ');
    return FormSheetShell(
      title: _file ? 'From ${widget.source.from}' : 'New payments',
      subtitle: summary,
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
            enabled: !_saving && (widget.dates == null || _dated),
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
