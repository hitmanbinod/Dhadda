import 'package:expense/format.dart';
import 'package:expense/insight_data.dart';
import 'package:expense/insight_layout.dart';
import 'package:expense/models.dart';
import 'package:expense/widgets/insight_report.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 11, 27, 12);
  final categories = defaultCategories();

  Txn txn(
    String id,
    String type,
    double amount,
    DateTime date, {
    String category = 'food',
    String mode = 'cash',
    String ledger = kPersonalLedgerId,
    String note = '',
  }) {
    return Txn(
      id: id,
      type: type,
      amount: amount,
      categoryId: category,
      date: date.millisecondsSinceEpoch,
      note: note,
      mode: mode,
      ledgerId: ledger,
    );
  }

  InsightData compute(List<Txn> txns, InsightFilters filters) =>
      computeInsightData(
        txns: txns,
        filters: filters,
        now: now,
        categories: categories,
        ledgers: defaultLedgers(),
        ledgerOf: (t) => t.ledgerId.isEmpty ? kPersonalLedgerId : t.ledgerId,
      );

  test('all pill filters are applied in the single pass', () {
    final txns = [
      txn('1', 'expense', 100, DateTime(2026, 11, 3), note: 'momo'),
      txn('2', 'expense', 50, DateTime(2026, 11, 4),
          mode: 'card', category: 'travel'),
      txn('3', 'income', 500, DateTime(2026, 11, 5), mode: 'bank'),
      txn('4', 'expense', 900, DateTime(2026, 11, 6),
          ledger: kBusinessLedgerId),
      txn('5', 'expense', 70, DateTime(2026, 10, 6)),
    ];
    final data = compute(
      txns,
      const InsightFilters(account: kPersonalLedgerId, payment: 'cash'),
    );
    expect(data.spend, 100);
    expect(data.income, 0); // bank income excluded by the Payment pill
    expect(data.byCategory.keys, ['food']);
    expect(data.txnCount, 1);
    expect(data.byPayment.keys, ['cash']);
  });

  test('expenses add up by merchant; entries without one are skipped', () {
    final data = compute(
      [
        txn('1', 'expense', 100, DateTime(2026, 11, 3))
            .copyWith(merchant: 'Bhat-Bhateni'),
        txn('2', 'expense', 50, DateTime(2026, 11, 4))
            .copyWith(merchant: 'Bhat-Bhateni'),
        txn('3', 'expense', 30, DateTime(2026, 11, 5)),
      ],
      const InsightFilters(),
    );
    expect(data.byMerchant, {'Bhat-Bhateni': 150});
    expect(
      normalizeInsightLayout(const [])
          .firstWhere((s) => s.card == InsightCard.topMerchants)
          .visible,
      isTrue,
    );
  });

  test('expense type hides income from net but keeps it in the data', () {
    final data = compute(
      [
        txn('1', 'expense', 100, DateTime(2026, 11, 3)),
        txn('2', 'income', 400, DateTime(2026, 11, 4)),
      ],
      const InsightFilters(type: 'expense'),
    );
    expect(data.spend, 100);
    expect(data.income, 0);
    expect(data.net, -100);
  });

  test('compare modes produce different previous windows', () {
    final txns = [
      txn('1', 'expense', 100, DateTime(2026, 11, 3)),
      txn('2', 'expense', 40, DateTime(2026, 10, 3)),
      txn('3', 'expense', 25, DateTime(2025, 11, 3)),
    ];
    final previous = compute(txns, const InsightFilters());
    final yearAgo = compute(
      txns,
      const InsightFilters(compare: InsightCompare.yearAgo),
    );
    final off = compute(
      txns,
      const InsightFilters(compare: InsightCompare.off),
    );
    expect(previous.previousSpend, 40);
    expect(previous.spendChange, closeTo(1.5, 1e-9));
    expect(yearAgo.previousSpend, 25);
    expect(off.spendChange, isNull);
    expect(off.filters.compare, InsightCompare.off);
  });

  test('single month uses weekly buckets and hides empty ones', () {
    final data = compute(
      [
        txn('1', 'expense', 10, DateTime(2026, 11, 3)),
        txn('2', 'expense', 20, DateTime(2026, 11, 18)),
      ],
      const InsightFilters(),
    );
    expect(data.weeklyBuckets, isTrue);
    expect(data.buckets.length, 2);
    expect(data.buckets.every((b) => b.spend > 0), isTrue);
  });

  test('longer windows use monthly buckets', () {
    final data = compute(
      [
        txn('1', 'expense', 10, DateTime(2026, 9, 3)),
        txn('2', 'expense', 20, DateTime(2026, 11, 18)),
      ],
      const InsightFilters(date: 'last3'),
    );
    expect(data.weeklyBuckets, isFalse);
    expect(data.buckets.length, 2); // October has no entries
  });

  test('custom ranges use weeks only inside one calendar month', () {
    final across = compute(
      [
        txn('1', 'expense', 10, DateTime(2026, 10, 28)),
        txn('2', 'expense', 20, DateTime(2026, 11, 3)),
      ],
      InsightFilters(
        date: 'custom',
        customStart: DateTime(2026, 10, 25),
        customEnd: DateTime(2026, 11, 5),
      ),
    );
    expect(across.weeklyBuckets, isFalse);
    expect(across.buckets.length, 2);

    final within = compute(
      [txn('3', 'expense', 10, DateTime(2026, 11, 3))],
      InsightFilters(
        date: 'custom',
        customStart: DateTime(2026, 11, 1),
        customEnd: DateTime(2026, 11, 30),
      ),
    );
    expect(within.weeklyBuckets, isTrue);
  });

  test('report pagination keeps the summary on page one', () {
    final pages = ReportLayout.paginate([
      InsightCard.largest,
      InsightCard.whereItWent,
      InsightCard.summary,
      InsightCard.cashFlow,
    ]);
    expect(pages.first.first, InsightCard.summary);
    expect(
      pages.expand((p) => p).toSet(),
      {
        InsightCard.summary,
        InsightCard.largest,
        InsightCard.whereItWent,
        InsightCard.cashFlow,
      },
    );
  });

  test('hidden amounts mask every report amount', () {
    final data = compute(
      [txn('1', 'expense', 100, DateTime(2026, 11, 3))],
      const InsightFilters(),
    );
    final info = InsightReportInfo(
      data: data,
      hidden: true,
      accountLabel: 'Personal',
      toReceive: 0,
      toReturn: 0,
      accent: const Color(0xFF009688),
      generatedAt: now,
    );
    expect(info.amount(100), hiddenMoney());
    expect(info.amount(0), hiddenMoney());
  });

  group('recurring spends', () {
    String ledgerOf(Txn t) =>
        t.ledgerId.isEmpty ? kPersonalLedgerId : t.ledgerId;

    List<RecurringSpend> recurring(List<Txn> txns, {String account = 'all'}) =>
        computeRecurringSpends(
          txns: txns,
          now: now,
          ledgerOf: ledgerOf,
          account: account,
        );

    test('three or more distinct months, value is total over months', () {
      final txns = [
        txn('1', 'expense', 1000, DateTime(2026, 11, 2), note: 'Rent '),
        txn('2', 'expense', 1200, DateTime(2026, 10, 2), note: 'rent'),
        txn('3', 'expense', 1400, DateTime(2026, 8, 2), note: 'RENT'),
        // Two entries in one month count as one month.
        txn('4', 'expense', 100, DateTime(2026, 11, 5), note: 'Tea'),
        txn('5', 'expense', 100, DateTime(2026, 11, 6), note: 'tea'),
        txn('6', 'expense', 100, DateTime(2026, 10, 6), note: 'tea'),
      ];
      final result = recurring(txns);
      expect(result.length, 1);
      expect(result.single.name, 'RENT'); // earliest entry's spelling
      expect(result.single.months, 3);
      expect(result.single.window, 6);
      expect(result.single.perMonth, closeTo(1200, 0.001));
    });

    test('merchant wins over note; income, old months and accounts skipped', () {
      final txns = [
        txn('1', 'expense', 300, DateTime(2026, 11, 2), note: 'a')
            .copyWith(merchant: 'Ncell'),
        txn('2', 'expense', 300, DateTime(2026, 10, 2), note: 'b')
            .copyWith(merchant: 'ncell'),
        txn('3', 'expense', 300, DateTime(2026, 9, 2), note: 'c')
            .copyWith(merchant: 'NCELL'),
        // Income and entries before the six-month window never count.
        txn('4', 'income', 900, DateTime(2026, 8, 2), note: 'Ncell'),
        txn('5', 'expense', 50, DateTime(2026, 5, 2), note: 'Gym'),
        txn('6', 'expense', 50, DateTime(2026, 4, 2), note: 'Gym'),
        txn('7', 'expense', 50, DateTime(2026, 3, 2), note: 'Gym'),
        // Business ledger entries are left out by the Account filter.
        txn('8', 'expense', 80, DateTime(2026, 11, 3),
            note: 'Web', ledger: kBusinessLedgerId),
        txn('9', 'expense', 80, DateTime(2026, 10, 3),
            note: 'Web', ledger: kBusinessLedgerId),
        txn('10', 'expense', 80, DateTime(2026, 9, 3),
            note: 'Web', ledger: kBusinessLedgerId),
      ];
      final personal = recurring(txns, account: kPersonalLedgerId);
      expect([for (final r in personal) r.name], ['NCELL']);
      expect(personal.single.perMonth, 300);
      final all = recurring(txns);
      expect([for (final r in all) r.name], ['NCELL', 'Web']);
    });

    test('sorted by value, top five', () {
      final txns = [
        for (var n = 0; n < 7; n++)
          for (var m = 0; m < 3; m++)
            txn('$n-$m', 'expense', 100.0 * (n + 1),
                DateTime(2026, 11 - m, 2), note: 'item $n'),
      ];
      final result = recurring(txns);
      expect(result.length, 5);
      expect(result.first.name, 'item 6');
      expect(result.last.name, 'item 2');
    });
  });
}
