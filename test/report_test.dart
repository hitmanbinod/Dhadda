// The shared picture and PDF: what they say, how pages fill, and the files.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:expense/app_dates.dart';
import 'package:expense/format.dart';
import 'package:expense/insight_data.dart';
import 'package:expense/insight_layout.dart';
import 'package:expense/report/event_report.dart';
import 'package:expense/report/group_report.dart';
import 'package:expense/report/insight_report.dart';
import 'package:expense/report/report_page.dart';
import 'package:expense/report/report_pdf.dart';
import 'package:expense/report/report_render.dart';
import 'package:expense/report/share_report_sheet.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'looks_support.dart';

const green = Color(0xFF00AA00);
const red = Color(0xFFAA0000);

/// Writes the files to look at: --dart-define=REPORTS=folder.
const _out = String.fromEnvironment('REPORTS');

void _keep(String name, Uint8List bytes) {
  if (_out.isEmpty) return;
  File('$_out/$name')
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(bytes);
}

void main() {
  setUpAll(loadAppFonts);
  setUp(() => setAppCalendar('ad'));
  tearDownAll(() => setAppCalendar('ad'));

  Future<ExpenseStore> newStore(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    late ExpenseStore store;
    await tester.runAsync(() async {
      store = ExpenseStore();
      await store.load();
      await store.addProject('Pokhara trip', 'Four days by the lake');
    });
    return store;
  }

  Txn txn(
    int i,
    DateTime day,
    double amount,
    String note, {
    String category = 'food',
    String type = 'expense',
    String project = '',
  }) => Txn(
    id: 't$i',
    type: type,
    amount: amount,
    categoryId: category,
    date: day.add(const Duration(hours: 9)).millisecondsSinceEpoch,
    note: note,
    mode: 'cash',
    projectId: project,
  );

  ReportRenderer rendererOf(
    WidgetTester tester,
    ExpenseStore store, [
    ui.Image? logo,
  ]) =>
      ReportRenderer(view: tester.view, theme: reportTheme(store), logo: logo);

  /// Every text in [pages], page by page, drawn for real.
  Future<List<List<String>>> textOf(
    WidgetTester tester,
    ExpenseStore store,
    List<Widget> pages,
  ) async {
    final result = <List<String>>[];
    for (final page in pages) {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: FittedBox(
            child: ReportRenderer.paper(reportTheme(store), page),
          ),
        ),
      );
      // An overflowing page throws here.
      expect(tester.takeException(), isNull);
      result.add([
        for (final t in tester.widgetList<Text>(find.byType(Text))) t.data!,
      ]);
    }
    return result;
  }

  group('pages', () {
    testWidgets('300 entries: none lost, none twice, titles repeat', (
      tester,
    ) async {
      final store = await newStore(tester);
      final event = store.projects.single;
      store.transactions = [
        for (var i = 0; i < 300; i++)
          txn(
            i,
            DateTime(2026, 9, 1 + i ~/ 4),
            100.0 + i,
            // Some names need two lines.
            i % 7 == 0
                ? 'Entry $i. with a long name that runs on to a second line'
                : 'Entry $i.',
            project: event.id,
          ),
      ];
      final report = eventReport(store, event, a4: true, received: green);
      late List<Widget> pages;
      await tester.runAsync(
        () async => pages = await rendererOf(tester, store).pages(report),
      );
      final text = await textOf(tester, store, pages);
      final seen = [
        for (final page in text)
          for (final t in page)
            if (RegExp(r'^Entry (\d+)\.').firstMatch(t) case final m?)
              int.parse(m.group(1)!),
      ];
      expect(seen, [for (var i = 0; i < 300; i++) i]);
      for (final page in text.skip(1)) {
        expect(page, contains('Entries, continued'));
        expect(page, contains('Amount'));
      }
      expect(
        text.last.last,
        endsWith('Page ${pages.length} of ${pages.length}'),
      );
    });

    testWidgets('a section without columns is not split', (tester) async {
      final store = await newStore(tester);
      final report = Report(
        fileName: 'x',
        made: DateTime(2026),
        head: const ReportHead(title: 'x', label: 'x', amount: '1'),
        sections: [
          for (var i = 0; i < 6; i++)
            ReportSection('Part $i', [
              for (var j = 0; j < 9; j++) ReportRow('$i-$j', '1'),
            ]),
        ],
      );
      late List<Widget> pages;
      await tester.runAsync(
        () async => pages = await rendererOf(tester, store).pages(report),
      );
      final text = await textOf(tester, store, pages);
      expect(pages.length, greaterThan(1));
      for (final page in text) {
        expect(page.where((t) => t.endsWith('continued')), isEmpty);
        expect(page.where((t) => RegExp(r'^\d-\d$').hasMatch(t)).length % 9, 0);
      }
    });

    testWidgets('a picture stops at $kPictureRows and says so', (tester) async {
      final store = await newStore(tester);
      final event = store.projects.single;
      store.transactions = [
        for (var i = 0; i < 50; i++)
          txn(i, DateTime(2026, 9, 1), 10, 'Entry $i.', project: event.id),
      ];
      final report = eventReport(store, event, a4: false, received: green);
      final text = await textOf(tester, store, [
        rendererOf(tester, store).picture(report),
      ]);
      expect(
        text.single.where((t) => t.startsWith('Entry ')),
        hasLength(kPictureRows),
      );
      expect(text.single, contains('and 30 more'));
    });

    testWidgets('an empty event and an empty group still make a page', (
      tester,
    ) async {
      final store = await newStore(tester);
      const group = Group(
        id: 'g',
        name: 'Flat',
        createdAt: 0,
        members: [GroupMember(id: kYouMemberId, name: 'You')],
      );
      for (final a4 in [true, false]) {
        for (final report in [
          eventReport(store, store.projects.single, a4: a4, received: green),
          groupReport(
            group,
            youName: 'Asha',
            a4: a4,
            received: green,
            owed: red,
          ),
        ]) {
          late List<Widget> pages;
          final renderer = rendererOf(tester, store);
          await tester.runAsync(
            () async => pages = a4
                ? await renderer.pages(report)
                : [renderer.picture(report)],
          );
          expect(pages, hasLength(1));
          await textOf(tester, store, pages);
        }
      }
    });
  });

  group('group', () {
    int at(int day) => DateTime(2026, 12, day).millisecondsSinceEpoch;
    GroupExpense expense(
      String id,
      double total,
      String by,
      List<String> between,
    ) => GroupExpense(
      id: id,
      title: id,
      total: total,
      paidByMemberId: by,
      splitMethod: kSplitEqual,
      createdAt: at(12),
      shares: [
        for (final s in splitEqually(total, between, by).entries)
          GroupShare(id: '$id${s.key}', memberId: s.key, amount: s.value),
      ],
    );
    const all = [kYouMemberId, 'r', 'm'];
    final trip = Group(
      id: 'g',
      name: 'Trip',
      createdAt: at(1),
      members: const [
        GroupMember(id: kYouMemberId, name: 'You'),
        GroupMember(id: 'r', name: 'Ravi'),
        GroupMember(id: 'm', name: 'Maya'),
      ],
      expenses: [
        expense('Hotel', 9000, kYouMemberId, all),
        expense('Bikes', 1000.01, 'r', const ['r', 'm']),
      ],
      settlements: [
        GroupSettlement(
          id: 'p',
          fromMemberId: 'm',
          toMemberId: kYouMemberId,
          amount: 1000,
          createdAt: at(13),
          note: 'eSewa',
        ),
      ],
    );

    testWidgets('each row adds up to the balance the app shows', (
      tester,
    ) async {
      final store = await newStore(tester);
      final report = groupReport(
        trip,
        youName: 'Asha',
        a4: true,
        received: green,
        owed: red,
      );
      late List<Widget> pages;
      await tester.runAsync(
        () async => pages = await rendererOf(tester, store).pages(report),
      );
      final text = (await textOf(tester, store, pages)).single;
      final net = groupBalances(trip);
      expect(net[kYouMemberId], 5000);
      double value(String s) => s == '–'
          ? 0
          : double.parse(s.replaceAll(RegExp('[^0-9.]'), '')) *
                (s.startsWith('−') ? -1 : 1);
      for (final (id, name) in [
        (kYouMemberId, 'Asha'),
        ('r', 'Ravi'),
        ('m', 'Maya'),
      ]) {
        final i = text.indexWhere((t) => t == name, text.indexOf('Balances'));
        final [paid, share, back, balance] = [
          for (final cell in text.sublist(i + 1, i + 5)) value(cell),
        ];
        expect(roundMoney(paid - share + back), balance, reason: name);
        expect(balance, net[id], reason: name);
      }
      expect(text, contains('Maya pays Asha'));
      expect(text, contains('Ravi, Maya'));
      expect(text, contains('Everyone'));
      expect(text.join(' '), isNot(contains('You')));
    });

    testWidgets('settled: says so, and nobody owes', (tester) async {
      final store = await newStore(tester);
      final done = trip.copyWith(
        expenses: [expense('Tea', 300, kYouMemberId, all)],
        settlements: [
          for (final who in ['r', 'm'])
            GroupSettlement(
              id: who,
              fromMemberId: who,
              toMemberId: kYouMemberId,
              amount: 100,
              createdAt: at(14),
            ),
        ],
      );
      final text = (await textOf(tester, store, [
        rendererOf(tester, store).picture(
          groupReport(
            done,
            youName: 'Asha',
            a4: false,
            received: green,
            owed: red,
          ),
        ),
      ])).single;
      expect(text, contains('All settled up.'));
      expect(text.where((t) => t == 'Settled'), hasLength(3));
      expect(text, isNot(contains('owes')));
    });
  });

  group('Insights', () {
    final now = DateTime(2026, 12, 16, 12);

    InsightReportInfo info(
      ExpenseStore store, {
      bool hidden = false,
      InsightFilters filters = const InsightFilters(),
    }) {
      final event = store.projects.single.id;
      final txns = [
        txn(1, DateTime(2026, 12, 1), 12000, 'Rent', category: 'rent'),
        txn(2, DateTime(2026, 12, 15), 3000, 'Lunch', project: event),
        txn(3, DateTime(2026, 11, 5), 10000, 'Rent', category: 'rent'),
        txn(
          4,
          DateTime(2026, 12, 1),
          50000,
          'Salary',
          category: 'salary',
          type: 'income',
        ),
      ];
      return InsightReportInfo(
        data: computeInsightData(
          txns: txns,
          filters: filters,
          now: now,
          categories: store.categories,
          ledgers: store.ledgers(),
          ledgerOf: (_) => kPersonalLedgerId,
        ),
        hidden: hidden,
        accountLabel: 'All accounts',
        toReceive: 10,
        toReturn: 0,
        generatedAt: now,
        ledgerNames: {for (final l in store.ledgers()) l.id: l.name},
        eventNames: {event: 'Pokhara trip'},
        loanAgeingLine: 'Ravi · Dec 1, 2026',
      );
    }

    Future<List<String>> read(
      WidgetTester tester,
      ExpenseStore store,
      InsightReportInfo info,
    ) async {
      final colors = reportTheme(store).extension<AppColors>()!;
      final report = insightReport(info, InsightCard.values, colors: colors);
      late List<Widget> pages;
      await tester.runAsync(
        () async => pages = await rendererOf(tester, store).pages(report),
      );
      final a4 = await textOf(tester, store, pages);
      await textOf(tester, store, [rendererOf(tester, store).picture(report)]);
      return [for (final page in a4) ...page];
    }

    testWidgets('every section draws; names, never ids', (tester) async {
      final store = await newStore(tester);
      final text = await read(tester, store, info(store));
      expect(text, contains('December 2026'));
      expect(text, contains('Up to Dec 16'));
      expect(text, contains('50% more than November'));
      expect(text, contains(money(15000)));
      expect(text, contains('Pokhara trip'));
      expect(text, contains('Personal'));
      expect(text, isNot(contains(store.projects.single.id)));
      expect(text, isNot(contains(kPersonalLedgerId)));
    });

    testWidgets('hidden amounts show no digits of money', (tester) async {
      final store = await newStore(tester);
      final text = await read(tester, store, info(store, hidden: true));
      expect(text, contains(hiddenMoney()));
      for (final t in text) {
        expect(
          RegExp('${RegExp.escape(displaySymbol())}\\s?\\d').hasMatch(t),
          isFalse,
          reason: t,
        );
      }
    });

    testWidgets('weeks: by their days, empty ones kept, later ones not', (
      tester,
    ) async {
      final store = await newStore(tester);
      final bars = cashFlowBars(info(store).data, now);
      expect([for (final b in bars) b.$1], ['1–6', '7–13', '14–20']);
      expect(bars[1].$2, 0);
      expect(bars[2].$2, 3000);
    });

    testWidgets('a year fits twelve bars on a phone-wide picture', (
      tester,
    ) async {
      final store = await newStore(tester);
      final colors = reportTheme(store).extension<AppColors>()!;
      await textOf(tester, store, [
        ReportSheet(
          a4: false,
          made: now,
          children: [
            ReportBars([for (var i = 0; i < 12; i++) ('Mangsir', 10.0 * i, 5)]),
          ],
        ),
      ]);
      expect(colors, isNotNull);
    });

    testWidgets('Nepali calendar: names and days follow it', (tester) async {
      final store = await newStore(tester);
      setAppCalendar('bs');
      // Poush starts on December 16: the month that holds the entries is the last.
      final report = info(
        store,
        filters: const InsightFilters(date: 'lastMonth'),
      );
      expect(report.title, appMonthStr(report.data.start));
      expect(appCalendar.isBs, isTrue);
      final first = cashFlowBars(report.data, now).first.$1;
      expect(first.split('–').first, '1');
      await read(tester, store, report);
    });
  });

  testWidgets('bar and list take the same colour for a category', (
    tester,
  ) async {
    final store = await newStore(tester);
    // Not in the order the categories are kept in.
    final rows = categoryRows({
      'travel': 10,
      'rent': 70,
      'food': 20,
    }, store.categoryOf);
    final bar = rows.first as ReportParts;
    final list = rows.skip(1).cast<ReportRow>().toList();
    expect(
      [for (final r in list) r.title],
      [
        for (final id in ['rent', 'food', 'travel']) store.categoryOf(id).name,
      ],
    );
    expect([for (final p in bar.parts) p.$2], [for (final r in list) r.dot]);
  });

  test('dates carry the year once', () {
    final a = DateTime(2026, 12, 12), b = DateTime(2026, 12, 15);
    expect(reportDates(a, a), 'Dec 12, 2026');
    expect(reportDates(a, b), 'Dec 12 – 15, 2026');
    expect(reportDates(a, DateTime(2027, 1, 2)), 'Dec 12, 2026 – Jan 2, 2027');
  });

  test('file names keep any script and nothing a file cannot hold', () {
    expect(reportFileName('Pokhara trip!', 'x'), 'pokhara-trip!');
    expect(reportFileName(' पोखरा / यात्रा ', 'x'), 'पोखरा-यात्रा');
    expect(reportFileName('../..\\:*?', 'event'), 'event');
  });

  group('files', () {
    test('pixels survive the PDF; every offset points at its object', () async {
      const w = 5, h = 4;
      final rgba = Uint8List.fromList([
        for (var i = 0; i < w * h; i++) ...[
          i * 11 % 256,
          255 - i,
          i * 97 % 256,
          255,
        ],
      ]);
      final page = await packPage(ByteData.view(rgba.buffer), w, h);
      final rows = ZLibDecoder().convert(page.data);
      // Undo the "up" filter, as a reader does.
      final above = List.filled(w * 3, 0);
      final rgb = <int>[];
      for (var y = 0; y < h; y++) {
        final row = rows.sublist(y * (w * 3 + 1), (y + 1) * (w * 3 + 1));
        expect(row.first, 2);
        for (var x = 0; x < w * 3; x++) {
          above[x] = (above[x] + row[x + 1]) % 256;
          rgb.add(above[x]);
        }
      }
      expect(rgb, [
        for (var i = 0; i < rgba.length; i++)
          if (i % 4 != 3) rgba[i],
      ]);

      final file = writePdf(
        [page, page],
        title: 'यात्रा',
        width: 595,
        height: 842,
      );
      final text = latin1.decode(file);
      expect(text, startsWith('%PDF-1.5'));
      expect(text, endsWith('%%EOF\n'));
      expect('/Type /Page '.allMatches(text), hasLength(2));
      final at = int.parse(
        RegExp(r'startxref\n(\d+)').firstMatch(text)!.group(1)!,
      );
      expect(text.substring(at), startsWith('xref'));
      final offsets = RegExp(r'(\d{10}) 00000 n').allMatches(text).toList();
      expect(offsets, hasLength(3 + 2 * 3));
      for (final (i, m) in offsets.indexed) {
        expect(
          text.substring(int.parse(m.group(1)!)),
          startsWith('${i + 1} 0 obj'),
        );
      }
    });

    testWidgets('a real event: PNG at 3x, PDF with its pages', (tester) async {
      final store = await newStore(tester);
      final event = store.projects.single;
      store.transactions = [
        for (var i = 0; i < 40; i++)
          txn(
            i,
            DateTime(2026, 9, 1 + i),
            120.5 * (i + 1),
            'दाल भात $i',
            category: ['food', 'travel', 'shopping'][i % 3],
            project: event.id,
          ),
      ];
      await tester.runAsync(() async {
        final logo = await ReportPaper.loadLogo();
        expect(logo, isNotNull);
        final renderer = rendererOf(tester, store, logo);
        final clock = Stopwatch()..start();
        final png = await renderer.png(
          eventReport(store, event, a4: false, received: green),
        );
        final pngTime = clock.elapsedMilliseconds;
        final size = ByteData.sublistView(png).getUint32(16);
        expect(size, ReportPaper.pictureWidth * ReportRenderer.pictureScale);
        clock.reset();
        final report = eventReport(store, event, a4: true, received: green);
        final pages = await renderer.pages(report);
        final pdf = await renderer.pdf(report, pages);
        // ignore: avoid_print
        print(
          'png ${png.length ~/ 1024} KB in $pngTime ms; pdf ${pages.length} '
          'pages, ${pdf!.length ~/ 1024} KB in ${clock.elapsedMilliseconds} ms',
        );
        expect(pages.length, greaterThan(1));
        expect(pdf.length, lessThan(pages.length * 700 * 1024));
        _keep('event.png', png);
        _keep('event.pdf', pdf);
      });
    });

    testWidgets('a very tall picture is made smaller, not refused', (
      tester,
    ) async {
      final store = await newStore(tester);
      await tester.runAsync(() async {
        final image = await rendererOf(
          tester,
          store,
        ).paint(const SizedBox(height: 5000), ReportPaper.pictureWidth);
        expect(image.height, lessThanOrEqualTo(8192));
        expect(image.width, greaterThan(600));
        image.dispose();
      });
    });

    testWidgets('a closed card stops the work', (tester) async {
      final store = await newStore(tester);
      await tester.runAsync(() async {
        final renderer = rendererOf(tester, store);
        final report = eventReport(
          store,
          store.projects.single,
          a4: true,
          received: green,
        );
        final pages = await renderer.pages(report);
        expect(await renderer.pdf(report, pages, stopped: () => true), isNull);
      });
    });
  });
}
