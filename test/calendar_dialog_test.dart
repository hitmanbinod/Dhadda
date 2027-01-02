import 'package:expense/app_dates.dart';
import 'package:expense/calendar/bs_calendar.dart' as bs;
import 'package:expense/scroll_capture.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/looks.dart';
import 'package:expense/widgets/calendar_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'looks_support.dart';

Object? _result = 'none';

Future<void> _open(
  WidgetTester tester, {
  String calendar = 'ad',
  DateTime? day,
  DateTime? first,
  DateTime? last,
  DateTime? rangeEnd,
  Size size = const Size(393, 851),
  double scale = 1,
}) async {
  _result = 'none';
  setSize(tester, size);
  setAppCalendar(calendar);
  addTearDown(() => setAppCalendar('ad'));
  final from = day ?? DateTime(2026, 12, 20);
  // A card left open by the one before.
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.build(null, Brightness.dark, look: AppLook.ledger),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => _result = rangeEnd == null
              ? await showAppDatePicker(
                  context: context,
                  initialDate: from,
                  firstDate: first ?? DateTime(2000),
                  lastDate: last ?? DateTime(2100),
                )
              : await showRangePickerDialog(
                  context: context,
                  initialStart: from,
                  initialEnd: rangeEnd,
                ),
          child: const Text('open'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Finder _k(String key) => find.byKey(Key('picker-$key'));

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(_k(key));
  await tester.pumpAndSettle();
}

Future<void> _ok(WidgetTester tester) async {
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
}

String _headline(WidgetTester tester) =>
    tester.widget<Text>(_k('headline')).data!;

void main() {
  setUpAll(loadAppFonts);

  testWidgets('one day: pick, OK; Cancel and outside give nothing', (t) async {
    await _open(t);
    await _tap(t, 'day-5');
    expect(_headline(t), startsWith('Dec 5'));
    expect(_result, 'none', reason: 'OK decides');
    await _ok(t);
    expect(_result, DateTime(2026, 12, 5));
    await _open(t);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(_result, isNull);
    await _open(t);
    await t.tapAt(const Offset(5, 5));
    await t.pumpAndSettle();
    expect(_result, isNull);
  });

  testWidgets('BS shows the same day, in this card only', (t) async {
    await _open(t, day: DateTime(2027, 1, 2));
    await _tap(t, 'bs');
    expect(_headline(t), startsWith('18 Poush'));
    expect(find.text('Poush 2083'), findsOneWidget);
    expect(appIsBs, isFalse);
    await _tap(t, 'day-1');
    await _ok(t);
    expect(_result, bs.bsToAd(const bs.BsDate(2083, 9, 1)));
  });

  testWidgets('opens in the calendar from Settings, Sunday first', (t) async {
    await _open(t, calendar: 'bs', day: DateTime(2027, 1, 2));
    expect(_headline(t), startsWith('18 Poush'));
    // 18 Poush 2083 is a Saturday: the last column.
    final row = t.getCenter(_k('day-18'));
    for (var d = 12; d < 18; d++) {
      expect(t.getCenter(_k('day-$d')).dy, row.dy);
      expect(t.getCenter(_k('day-$d')).dx, lessThan(row.dx));
    }
  });

  testWidgets('days and months outside the limits cannot be picked', (t) async {
    for (final calendar in ['ad', 'bs']) {
      await _open(
        t,
        calendar: calendar,
        day: DateTime(2027, 1, 2),
        first: DateTime(2026, 12, 10),
        last: DateTime(2027, 1, 2),
      );
      final later = calendar == 'ad' ? 'day-3' : 'day-19';
      await _tap(t, later);
      await _tap(t, 'next');
      expect(_k(later), findsOneWidget, reason: 'no later month');
      await _ok(t);
      expect(_result, DateTime(2027, 1, 2), reason: calendar);
    }
  });

  testWidgets('a start outside the limits opens on the nearest day', (t) async {
    await _open(
      t,
      day: DateTime(2030),
      first: DateTime(2026),
      last: DateTime(2027, 1, 2),
    );
    await _ok(t);
    expect(_result, DateTime(2027, 1, 2));
  });

  testWidgets('the month name lists months; arrows then move years', (t) async {
    for (final calendar in ['ad', 'bs']) {
      await _open(t, calendar: calendar, day: DateTime(2027, 1, 2));
      await _tap(t, 'month');
      await _tap(t, 'previous');
      expect(find.text(calendar == 'ad' ? '2026' : '2082'), findsOneWidget);
      await _tap(t, 'month-3');
      expect(
        find.text(calendar == 'ad' ? 'March 2026' : 'Asar 2082'),
        findsOneWidget,
      );
      await _tap(t, 'day-7');
      await _ok(t);
      expect(
        _result,
        calendar == 'ad'
            ? DateTime(2026, 3, 7)
            : bs.bsToAd(const bs.BsDate(2082, 3, 7)),
      );
    }
  });

  testWidgets('a range works the same in both calendars', (t) async {
    await _open(
      t,
      calendar: 'bs',
      day: DateTime(2026, 12, 20),
      rangeEnd: DateTime(2027, 1, 2),
    );
    expect(_headline(t), startsWith('5 – 18 Poush'));
    expect(find.text('14 days'), findsOneWidget);
    await _tap(t, 'day-10');
    expect(find.text('1 day'), findsOneWidget);
    await _tap(t, 'day-4');
    expect(
      _headline(t),
      startsWith('4 Poush'),
      reason: 'earlier: starts again',
    );
    await _tap(t, 'day-6');
    await _tap(t, 'ad');
    expect(_headline(t), startsWith('Dec 19 – 21'));
    await _ok(t);
    final range = _result! as DateRangeSelection;
    expect(range.start, bs.bsToAd(const bs.BsDate(2083, 9, 4)));
    expect(range.end, bs.bsToAd(const bs.BsDate(2083, 9, 6)));
  });

  testWidgets('BS stops where its table does, and never throws', (t) async {
    await _open(t, calendar: 'bs', day: DateTime(2013, 4, 14));
    await _tap(t, 'previous');
    expect(find.text('Baisakh 2070'), findsOneWidget);
    await _tap(t, 'ad');
    await _tap(t, 'previous');
    await _tap(t, 'bs');
    expect(find.text('March 2013'), findsOneWidget, reason: 'no BS there');
    await _ok(t);

    await _open(t, calendar: 'bs', day: DateTime(2095));
    expect(find.text('January 2095'), findsOneWidget);
    await _ok(t);
    await _open(
      t,
      day: DateTime(2030, 1, 5),
      rangeEnd: DateTime(2095, 1, 5),
      calendar: 'bs',
    );
    await _ok(t);
  });

  testWidgets('never changes height, and fits small and large text', (t) async {
    await _open(t, day: DateTime(2026, 2, 3));
    double tall() => t
        .getSize(
          find.descendant(
            of: find.byType(Dialog),
            matching: find.byType(SingleChildScrollView),
          ),
        )
        .height;
    final height = tall();
    expect(height, lessThan(851 * 0.52));
    for (var i = 0; i < 12; i++) {
      await _tap(t, 'next');
      expect(tall(), height);
    }
    await _tap(t, 'month');
    expect(tall(), height);
    await _tap(t, 'bs');
    expect(tall(), height);
    for (final calendar in ['ad', 'bs']) {
      await _open(
        t,
        calendar: calendar,
        size: const Size(320, 480),
        scale: 2,
        day: DateTime(2025, 11, 27),
        rangeEnd: DateTime(2026, 9, 30),
      );
      expect(t.takeException(), isNull);
      await _tap(t, 'month');
      expect(t.takeException(), isNull);
    }
  });

  testWidgets('months only: AD or BS, one tap answers, OK keeps the month', (
    tester,
  ) async {
    Future<void> open(DateTime day) async {
      setSize(tester, const Size(393, 851));
      _result = 'none';
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(null, Brightness.dark),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => _result = await showMonthPickerDialog(
                context: context,
                initialDate: day,
                firstDate: DateTime(2020),
                lastDate: DateTime(2027, 12, 31),
                label: 'Jump to month',
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    await open(DateTime(2027, 1, 2));
    expect(_headline(tester), 'January');
    await _tap(tester, 'bs');
    expect(_headline(tester), 'Poush');
    await _ok(tester);
    expect(
      _result,
      (day: DateTime(2027, 1, 2), bikram: true),
      reason: 'the same month as before',
    );

    await open(DateTime(2027, 1, 2));
    await _tap(tester, 'bs');
    await _tap(tester, 'month-7');
    expect(_result, (day: bs.bsToAd(const bs.BsDate(2083, 7, 1)), bikram: true));

    await open(DateTime(2027, 1, 2));
    await _tap(tester, 'previous');
    await _ok(tester);
    expect(_result, (day: DateTime(2026), bikram: false));
  });

  testWidgets('the page behind rests while the calendar is there', (
    tester,
  ) async {
    Object? result = 'none';
    setSize(tester, const Size(393, 851));
    await tester.pumpWidget(
      RepaintBoundary(
        key: kScrollCaptureBoundary,
        child: MaterialApp(
          theme: AppTheme.build(null, Brightness.dark),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => result = await showAppDatePicker(
                context: context,
                initialDate: DateTime(2026, 12, 20),
                firstDate: DateTime(2020),
                lastDate: DateTime(2030),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    final page = find.text('open');
    await tester.tap(page);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(page, findsNothing, reason: 'not drawn while it comes');
    await tester.pumpAndSettle();
    expect(page, findsNothing);

    await tester.tap(find.text('OK'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(page, findsNothing, reason: 'nor while it goes');
    expect(result, 'none', reason: 'the answer waits until it has gone');
    await tester.pumpAndSettle();
    expect(page, findsOneWidget);
    expect(result, DateTime(2026, 12, 20));

    // Beside it, and Back.
    for (final leave in [
      () => tester.tapAt(const Offset(5, 5)),
      tester.binding.handlePopRoute,
    ]) {
      await tester.tap(page);
      await tester.pumpAndSettle();
      await leave();
      await tester.pumpAndSettle();
      expect(result, isNull);
      expect(page, findsOneWidget);
    }

    // The phone is turned: the picture no longer fits.
    await tester.tap(page);
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(851, 393);
    await tester.pumpAndSettle();
    expect(page, findsOneWidget);
    expect(_k('headline'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
