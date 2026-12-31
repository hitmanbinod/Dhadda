import 'package:expense/models.dart';
import 'package:expense/theme/app_icons.dart';
import 'package:expense/widgets/app_icon.dart';
import 'package:expense/widgets/form/form_sections.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // A code point that is not part of any picker set, so a fallback is
  // unambiguous.
  const marker = IconData(0x10FFFF, fontFamily: 'MaterialIcons');

  final pickerGlyphs = <IconData>{
    ...kIconChoices,
    ...kAccountIconChoices.map((choice) => choice.value),
    ...kCategoryIconPages.expand((page) => page),
    ...legacyUpgradeTargets,
  };

  group('resolveStoredIcon covers every persisted picker glyph', () {
    for (final glyph in pickerGlyphs) {
      test('code point ${glyph.codePoint}', () {
        final code = glyph.codePoint;
        expect(resolveStoredIcon(code, fallback: marker).codePoint, code);

        final category = Category(
          id: 'probe',
          name: 'Probe',
          icon: code,
          color: kColorChoices.first,
        );
        final project = Project(id: 'p', name: 'P', created: 0, icon: code);
        final ledger = Ledger(
          id: 'ledger',
          name: 'Ledger',
          icon: code,
          iconValue: 'unknown-key',
        );

        expect(category.iconData.codePoint, code);
        expect(project.iconData.codePoint, code);
        expect(ledger.iconData.codePoint, code);

        // Resolution is pure: the stored values are untouched.
        expect(category.icon, code);
        expect(project.icon, code);
        expect(ledger.icon, code);
      });
    }
  });

  group('legacy stored glyphs still resolve and render', () {
    for (final legacy in kIconChoices) {
      test('code point ${legacy.codePoint}', () {
        final category = Category(
          id: 'probe',
          name: 'Probe',
          icon: legacy.codePoint,
          color: kColorChoices.first,
        );
        final project = Project(
          id: 'p',
          name: 'P',
          created: 0,
          icon: legacy.codePoint,
        );
        expect(upgradeLegacyIcon(category.iconData), upgradeLegacyIcon(legacy));
        expect(renderIcon(category.iconData), renderIcon(legacy));
        expect(renderIcon(project.iconData), renderIcon(legacy));
        expect(category.icon, legacy.codePoint);
        expect(project.icon, legacy.codePoint);
      });
    }
  });

  test('zero and unknown code points use the concept fallback', () {
    expect(resolveStoredIcon(0, fallback: marker), marker);
    expect(resolveStoredIcon(0x123456, fallback: marker), marker);

    expect(
      Category(id: 'probe', name: 'Probe', icon: 0, color: 0).iconData,
      Icons.category_outlined,
    );
    expect(
      Project(id: 'p', name: 'P', created: 0, icon: 0).iconData,
      Icons.calendar_month_outlined,
    );
    expect(
      Project(id: 'p', name: 'P', created: 0, icon: 0x123456).iconData,
      Icons.calendar_month_outlined,
    );
    expect(
      Ledger(
        id: kBusinessLedgerId,
        name: 'Business',
        icon: 0,
        iconValue: 'unknown-key',
      ).iconData,
      Icons.work_outline_rounded,
    );
    expect(
      Ledger(
        id: 'custom',
        name: 'Custom',
        icon: 0,
        iconValue: 'unknown-key',
      ).iconData,
      Icons.person_outline_rounded,
    );
  });

  testWidgets('a new-page selection stays highlighted in the picker', (
    tester,
  ) async {
    final glyph = kCategoryIconPages[1][3];
    final key = 'code:${glyph.codePoint}';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FormIconGrid(
            choices: [FormIconChoice(key: key, icon: glyph)],
            selectedKey: key,
            tint: Colors.teal,
            onSelected: (_) {},
            keyPrefix: 'form-icon',
            keyForWidget: (value) => value.replaceFirst('code:', ''),
          ),
        ),
      ),
    );
    final tile = tester.widget<AppIconTile>(
      find
          .descendant(
            of: find.byKey(Key('form-icon-${glyph.codePoint}')),
            matching: find.byType(AppIconTile),
          )
          .first,
    );
    expect(tile.active, isTrue);
  });
}
