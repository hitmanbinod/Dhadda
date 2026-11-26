// Backup round-trip: account icons/emoji and all profile/avatar fields must
// survive export -> wipe -> import. Old backups get documented defaults.
import 'dart:convert';

import 'package:expense/data/prefs_domain_store.dart';
import 'package:expense/models.dart';
import 'package:expense/store.dart';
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
  test('export / wipe / import preserves account icons and avatar settings',
      () async {
    final source = await _store();
    await source.renameLedger(
      kBusinessLedgerId,
      'Business',
      iconType: kAccountIconTypeIcon,
      iconValue: kAccountIconBusiness,
    );
    await source.addLedger(
      'Dolphin',
      iconType: kAccountIconTypeEmoji,
      iconValue: '🐬',
    );
    await source.saveProfile(
      name: 'Binod',
      style: 'character',
      characterId: 'c6',
      emoji: '🦊',
      photoPath: '',
      ring: 'lilac',
    );

    final json = source.exportJson();
    final decoded = jsonDecode(json) as Map<String, dynamic>;
    expect(decoded['version'], 2);
    expect(decoded['displayName'], 'Binod');
    expect(decoded['ringColor'], 'lilac');

    final wiped = await _store();
    await wiped.saveProfile(
      name: 'Other',
      style: 'emoji',
      characterId: 'c1',
      emoji: '🐼',
      photoPath: '',
      ring: 'gold',
    );
    final message = await wiped.importFilePayload(json);
    expect(message, contains('Imported'));

    final expected = source.ledgers();
    final actual = wiped.ledgers();
    expect(actual.length, expected.length);
    for (var i = 0; i < expected.length; i++) {
      expect(actual[i].id, expected[i].id);
      expect(actual[i].iconType, expected[i].iconType);
      expect(actual[i].effectiveIconValue, expected[i].effectiveIconValue);
      expect(actual[i].sortOrder, expected[i].sortOrder);
    }
    expect(wiped.displayName, 'Binod');
    expect(wiped.avatarStyle, 'character');
    expect(wiped.avatarCharacterId, 'c6');
    expect(wiped.avatarEmoji, '🦊');
    expect(wiped.avatarPhotoPath, '');
    expect(wiped.ringColor, 'lilac');
  });

  test('old backup without avatar fields restores Initial and coral', () async {
    final legacy = jsonDecode((await _store()).exportJson())
        as Map<String, dynamic>;
    legacy['version'] = 1;
    for (final key in [
      'displayName',
      'avatarStyle',
      'avatarCharacterId',
      'avatarEmoji',
      'avatarPhotoPath',
      'ringColor',
    ]) {
      legacy.remove(key);
    }
    for (final ledger in legacy['ledgers'] as List) {
      ledger.remove('iconType');
      ledger.remove('iconValue');
    }

    final target = await _store();
    await target.saveProfile(
      name: 'Someone',
      style: 'emoji',
      characterId: 'c8',
      emoji: '🐬',
      photoPath: '',
      ring: 'gold',
    );
    await target.importFilePayload(jsonEncode(legacy));

    expect(target.avatarStyle, 'initial');
    expect(target.ringColor, 'coral');
    expect(target.avatarCharacterId, 'c1');
    expect(target.ledgerOf(kPersonalLedgerId).effectiveIconValue,
        kAccountIconPersonal);
    expect(target.ledgerOf(kBusinessLedgerId).effectiveIconValue,
        kAccountIconBusiness);
  });
}
