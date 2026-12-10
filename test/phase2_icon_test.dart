import 'package:expense/models.dart';
import 'package:expense/theme/app_icons.dart';
import 'package:expense/theme/category_emoji.dart';
import 'package:expense/widgets/app_icon.dart';
import 'package:expense/widgets/category_icon.dart';
import 'package:expense/widgets/form/form_sections.dart';
import 'package:expense/widgets/form/form_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget shell(Widget child) => MaterialApp(home: Scaffold(body: child));

  Category category(int icon, {String id = 'probe'}) => Category(
        id: id,
        name: 'Probe',
        icon: icon,
        color: kColorChoices[0],
      );

  group('legacy icons render safely at render time only', () {
    for (final legacy in kIconChoices) {
      testWidgets('legacy code point ${legacy.codePoint}', (tester) async {
        final c = category(legacy.codePoint);
        await tester.pumpWidget(shell(CategoryIcon(category: c, size: 20)));
        final icons = tester.widgetList<Icon>(find.byType(Icon)).toList();
        expect(icons, isNotEmpty);
        expect(
          icons.first.icon,
          upgradeLegacyIcon(legacy),
          reason: 'stored code point must render upgraded',
        );
        expect(c.icon, legacy.codePoint, reason: 'stored value was rewritten');
      });
    }

    testWidgets('unknown code point falls back to the current glyph', (
      tester,
    ) async {
      // ignore: non_const_argument_for_const_parameter
      final unknown = IconData(0x123456, fontFamily: 'MaterialIcons');
      expect(renderIcon(unknown), same(unknown));
      await tester.pumpWidget(
        shell(CategoryIcon(category: category(unknown.codePoint), size: 20)),
      );
      expect(tester.takeException(), isNull);
      final icons = tester.widgetList<Icon>(find.byType(Icon)).toList();
      expect(icons.first.icon, upgradeLegacyIcon(Icons.category));
    });

    testWidgets('null-equivalent (zero) icon renders without error', (
      tester,
    ) async {
      await tester.pumpWidget(
        shell(CategoryIcon(category: category(0), size: 20)),
      );
      expect(tester.takeException(), isNull);
      expect(
        tester.widget<Icon>(find.byType(Icon)).icon,
        upgradeLegacyIcon(Icons.category),
      );
    });

    testWidgets('emoji value renders as text inside the tile', (tester) async {
      const id = 'emoji-probe';
      CategoryEmoji.values[id] = '🚀';
      addTearDown(() => CategoryEmoji.values.remove(id));
      await tester.pumpWidget(
        shell(CategoryIcon(category: category(0, id: id), size: 20)),
      );
      expect(find.text('🚀'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('category / event picker uses the new pages', () {
    testWidgets('old filled glyph highlights its upgraded tile', (tester) async {
      final old = kIconChoices.first;
      final upgraded = upgradeLegacyIcon(old);
      await tester.pumpWidget(
        shell(
          FormSheet(
            title: 'Edit category',
            namePlaceholder: 'Category name',
            iconSet: FormIconSet.category,
            cta: 'Save',
            initialName: 'Food',
            initialIconValue: 'code:${old.codePoint}',
            showColorPicker: true,
            initialColorValue: kColorChoices[0],
          ),
        ),
      );
      await tester.pumpAndSettle();
      final tile = find.byKey(Key('form-icon-${upgraded.codePoint}'));
      expect(tile, findsOneWidget);
      final appTile = tester.widget<AppIconTile>(
        find.descendant(of: tile, matching: find.byType(AppIconTile)).first,
      );
      expect(appTile.active, isTrue, reason: 'legacy icon must show selected');
    });

    testWidgets('new selections keep the code-point key format', (tester) async {
      String? picked;
      await tester.pumpWidget(
        shell(
          FormIconGrid(
            choices: const [
              FormIconChoice(key: 'code:1', icon: Icons.category_outlined),
            ],
            selectedKey: '',
            tint: Colors.teal,
            onSelected: (key) => picked = key,
            keyPrefix: 'form-icon',
            keyForWidget: (key) => key.replaceFirst('code:', ''),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('form-icon-1')));
      expect(picked, 'code:1');
    });
  });
}
