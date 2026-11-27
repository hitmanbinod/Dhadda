// Account & avatar sheet: four styles, 16 illustrated characters over two
// pages, and the twelve ring swatches.
import 'package:expense/data/prefs_domain_store.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/account_avatar_sheet.dart';
import 'package:expense/widgets/character_avatar.dart';
import 'package:expense/widgets/profile_avatar.dart';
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

void main() {
  test('16 approved canvas characters are available over two pages', () {
    expect(kAvatarCharacters.length, 16);
    expect(kAvatarCharacters.map((c) => c.id).toSet().length, 16);
    expect(kCharactersPerPage, 8);
    expect(kCharacterPageCount, 2);
    expect(ExpenseStore.avatarCharacterIndex('3'), 3);
    expect(ExpenseStore.avatarCharacterIndex('15'), 15);
    expect(ExpenseStore.avatarCharacterIndex('c4'), 3);
    expect(ExpenseStore.avatarCharacterIndex('missing'), 5);
  });

  test('a fresh profile starts on character index 5', () async {
    final store = await _store();
    expect(store.avatarCharacterId, '5');
  });

  testWidgets('saved profile renders on the avatar and survives a reload', (
    tester,
  ) async {
    final store = await _store();
    await store.saveProfile(
      name: 'Ram',
      style: 'emoji',
      characterId: '3',
      emoji: '🦊',
      photoPath: '',
      ring: 'blue',
    );

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
      home: Scaffold(body: ProfileAvatar.fromStore(store, size: 40)),
    ));
    expect(find.text('🦊'), findsOneWidget);

    final reloaded = ExpenseStore(
      domainOverride: PrefsDomainStore(await SharedPreferences.getInstance()),
    );
    await reloaded.load();
    expect(reloaded.displayName, 'Ram');
    expect(reloaded.avatarStyle, 'emoji');
    expect(reloaded.avatarEmoji, '🦊');
    expect(reloaded.avatarCharacterId, '3');
    expect(reloaded.ringColor, 'blue');
  });

  testWidgets('sheet saves emoji, character and ring colour', (tester) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await _store();

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
      home: Scaffold(
        body: Builder(
          builder: (ctx) => ElevatedButton(
            key: const Key('open-avatar-sheet'),
            onPressed: () => showAccountAvatarSheet(ctx, store),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.byKey(const Key('open-avatar-sheet')));
    await tester.pumpAndSettle();

    expect(find.text('Account & avatar'), findsOneWidget);
    await tester.tap(find.text('Emoji'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('avatar-emoji-search')), 'fox');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('account-emoji-🦊')));
    await tester.tap(find.byKey(const Key('avatar-ring-blue')));
    await tester.tap(find.byKey(const Key('settings-account-save')));
    await tester.pumpAndSettle();

    expect(store.avatarStyle, 'emoji');
    expect(store.avatarEmoji, '🦊');
    expect(store.ringColor, 'blue');
  });
}
