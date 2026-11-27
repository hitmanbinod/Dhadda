// The account sheet keeps Save pinned and tappable on a small phone, with or
// without the keyboard open.
import 'package:expense/data/prefs_domain_store.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/account_avatar_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ExpenseStore> _store() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final store = ExpenseStore(domainOverride: PrefsDomainStore(prefs));
  await store.load();
  return store;
}

Widget _app(
  ExpenseStore store,
  EdgeInsets viewInsets, {
  Size size = const Size(360, 640),
}) => MaterialApp(
      theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
      home: Scaffold(
        body: Builder(
          builder: (ctx) => MediaQuery(
            data: MediaQuery.of(ctx).copyWith(
                  size: size,
                  viewInsets: viewInsets,
                ),
            child: ElevatedButton(
              key: const Key('open-avatar-sheet'),
              onPressed: () => showAccountAvatarSheet(ctx, store),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

void main() {
  testWidgets('Save stays visible and tappable at 360x640', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = await _store();

    await tester.pumpWidget(_app(store, EdgeInsets.zero));
    await tester.tap(find.byKey(const Key('open-avatar-sheet')));
    await tester.pumpAndSettle();

    final save = find.byKey(const Key('settings-account-save'));
    expect(save, findsOneWidget);
    final rect = tester.getRect(save);
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.bottom, lessThanOrEqualTo(640));
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Save stays visible with the keyboard open', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = await _store();

    tester.view.viewInsets = FakeViewPadding(bottom: 280);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpWidget(_app(store, EdgeInsets.zero));
    await tester.tap(find.byKey(const Key('open-avatar-sheet')));
    await tester.pumpAndSettle();

    final save = find.byKey(const Key('settings-account-save'));
    expect(save, findsOneWidget);
    final rect = tester.getRect(save);
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.bottom, lessThan(640 - 280));
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Photo tab offers the source menu without a Remove action', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = await _store();

    await tester.pumpWidget(
      _app(store, EdgeInsets.zero, size: const Size(420, 800)),
    );
    await tester.tap(find.byKey(const Key('open-avatar-sheet')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Photo'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'photo tab opened');

    expect(find.byKey(const Key('avatar-photo-menu')), findsOneWidget);
    final roundTap = find.descendant(
      of: find.byKey(const Key('avatar-photo-menu')),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is InkWell &&
            widget.borderRadius == BorderRadius.circular(20),
      ),
    );
    expect(
      roundTap,
      findsOneWidget,
      reason: 'the tap highlight must follow the round button, not a square',
    );
    expect(find.text('Change photo'), findsNothing);
    await tester.tap(find.byKey(const Key('avatar-photo-menu')));
    await tester.pumpAndSettle();
    expect(find.text('Take photo'), findsOneWidget);
    expect(find.text('Gallery'), findsOneWidget);
    expect(find.text('Remove photo'), findsNothing);
  });

  testWidgets('Sheet hugs its content and grows for the Photo tab', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = await _store();

    await tester.pumpWidget(
      _app(store, EdgeInsets.zero, size: const Size(420, 800)),
    );
    await tester.tap(find.byKey(const Key('open-avatar-sheet')));
    await tester.pumpAndSettle();

    final title = find.text('Account & avatar');
    final initialTop = tester.getTopLeft(title).dy;
    final swatchesBottom = tester.getBottomLeft(find.text('Ring colour')).dy;
    final saveTop = tester.getTopLeft(
      find.byKey(const Key('settings-account-save')),
    ).dy;
    expect(
      saveTop - swatchesBottom,
      lessThan(160),
      reason: 'short tabs must not leave an empty gap above the footer',
    );

    await tester.tap(find.text('Photo'));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(title).dy,
      lessThan(initialTop),
      reason: 'the taller Photo tab grows the sheet',
    );
  });
}
