// Gates for EVERY segmented control in docs/segmented-audit.md: the selected
// segment has a different fill from its neighbours, the selected label is
// w600 and the others w400, every label is fully opaque, segments are equal
// and centred, tap targets are >=44dp, and only the pill background animates
// (150-200ms) in BOTH light and dark themes. Menu rows stay pill-free.
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/palette.dart';
import 'package:expense/widgets/segmented_tabs.dart';
import 'package:expense/widgets/settings_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

enum _Kind { tabs, pillSegments }

class _Control {
  final String name;
  final List<String> labels;
  final _Kind kind;
  final Widget Function(int selected) build;

  const _Control(this.name, this.labels, this.kind, this.build);
}

const _kSeed = Color(0xFF009688);
const _kPillAnimation = Duration(milliseconds: 180);

final List<_Control> _controls = [
  _Control(
    'avatar',
    const ['Initial', 'Character', 'Emoji', 'Photo'],
    _Kind.tabs,
    (s) => SegmentedTabs(
      labels: const ['Initial', 'Character', 'Emoji', 'Photo'],
      selectedIndex: s,
      onChanged: (_) {},
    ),
  ),
  _Control(
    'edit_account',
    const ['Icons', 'Emoji'],
    _Kind.tabs,
    (s) => SegmentedTabs(
      labels: const ['Icons', 'Emoji'],
      selectedIndex: s,
      onChanged: (_) {},
    ),
  ),
  _Control(
    'add_form',
    const ['Expense', 'Income'],
    _Kind.tabs,
    (s) => SegmentedTabs(
      labels: const ['Expense', 'Income'],
      selectedIndex: s,
      onChanged: (_) {},
    ),
  ),
  _Control(
    'add_loan',
    const ['Lent', 'Borrowed'],
    _Kind.tabs,
    (s) => SegmentedTabs(
      labels: const ['Lent', 'Borrowed'],
      selectedIndex: s,
      onChanged: (_) {},
    ),
  ),
  _Control(
    'lent_tab',
    const ['Lent', 'Borrowed'],
    _Kind.tabs,
    (s) => SegmentedTabs(
      labels: const ['Lent', 'Borrowed'],
      selectedIndex: s,
      onChanged: (_) {},
    ),
  ),
  _Control(
    'settings_theme',
    const ['Light', 'Auto', 'Dark'],
    _Kind.pillSegments,
    (s) => PillSegments(
      labels: const ['Light', 'Auto', 'Dark'],
      selected: s,
      fullWidth: true,
      onChanged: (_) {},
    ),
  ),
  _Control(
    'settings_calendar',
    const ['AD', 'BS'],
    _Kind.pillSegments,
    (s) => PillSegments(
      labels: const ['AD', 'BS'],
      selected: s,
      compact: true,
      onChanged: (_) {},
    ),
  ),
  _Control(
    'settings_sms',
    const ['Manual', 'Auto'],
    _Kind.pillSegments,
    (s) => PillSegments(
      labels: const ['Manual', 'Auto'],
      selected: s,
      compact: true,
      onChanged: (_) {},
    ),
  ),
];

Finder _controlFinder(_Control control) => switch (control.kind) {
      _Kind.tabs => find.byType(SegmentedTabs),
      _Kind.pillSegments => find.byType(PillSegments),
    };

Future<void> _pump(
  WidgetTester tester,
  Brightness brightness,
  Widget child,
) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.build(_kSeed, brightness),
      home: Scaffold(
        body: Center(child: SizedBox(width: 360, child: child)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final brightness in Brightness.values) {
    // AppTheme resolves the accent from the seed, so mirror that for the
    // selected-label colour assertion.
    final colors = AppColors.resolve(seed: _kSeed, brightness: brightness);

    for (final control in _controls) {
      for (var selected = 0; selected < control.labels.length; selected++) {
        testWidgets(
          '${control.name}: ${control.labels[selected]} selected '
          '(${brightness.name})',
          (tester) async {
            await _pump(tester, brightness, control.build(selected));
            final controlFinder = _controlFinder(control);

            // Rounded surface track with a small inner padding.
            final tracks = find.descendant(
              of: controlFinder,
              matching: find.byWidgetPredicate((w) {
                if (w is! Container || w.decoration is! BoxDecoration) {
                  return false;
                }
                final box = w.decoration! as BoxDecoration;
                return box.color == colors.surface2 &&
                    w.padding == const EdgeInsets.all(3.0);
              }),
            );
            expect(tracks, findsOneWidget, reason: 'missing surface track');

            // Exactly one filled pill; every other segment is transparent.
            final filled = find.descendant(
              of: controlFinder,
              matching: find.byWidgetPredicate((w) {
                if (w is! AnimatedContainer) return false;
                final box = w.decoration;
                return box is BoxDecoration && box.color == colors.selectedFill;
              }),
            );
            final empty = find.descendant(
              of: controlFinder,
              matching: find.byWidgetPredicate((w) {
                if (w is! AnimatedContainer) return false;
                final box = w.decoration;
                return box is BoxDecoration &&
                    box.color == Colors.transparent;
              }),
            );
            expect(filled, findsOneWidget, reason: 'selected pill missing');
            expect(empty, findsNWidgets(control.labels.length - 1));
            for (final element in find
                .descendant(
                  of: controlFinder,
                  matching: find.byType(AnimatedContainer),
                )
                .evaluate()) {
              final animated = element.widget as AnimatedContainer;
              expect(animated.duration, _kPillAnimation);
              expect(animated.curve, Curves.easeOutCubic);
            }

            // Label weights, opacity, order and instant (non-animated) text.
            final labels = find
                .descendant(of: controlFinder, matching: find.byType(Text))
                .evaluate()
                .map((e) => e.widget as Text)
                .toList();
            expect(labels.map((t) => t.data), control.labels);
            for (var i = 0; i < labels.length; i++) {
              expect(
                labels[i].style?.fontWeight,
                i == selected ? FontWeight.w600 : FontWeight.w400,
                reason: 'weight: ${labels[i].data}',
              );
              expect(labels[i].style?.color?.alpha, 255,
                  reason: 'faded label: ${labels[i].data}');
              expect(labels[i].style?.color,
                  i == selected ? colors.accent : colors.textSecondary);
            }
            expect(
              find.descendant(
                of: controlFinder,
                matching: find.byType(AnimatedDefaultTextStyle),
              ),
              findsNothing,
              reason: 'label weight/colour must not animate',
            );

            // Equal, centred, >=44dp tap targets.
            final segments = find
                .descendant(of: controlFinder, matching: find.byType(InkWell))
                .evaluate()
                .map((e) => e.renderObject! as RenderBox)
                .toList();
            expect(segments.length, control.labels.length);
            for (final box in segments) {
              expect(box.size.height, greaterThanOrEqualTo(44));
            }
            for (final box in segments) {
              expect((box.size.width - segments.first.size.width).abs(),
                  lessThan(1.0));
            }
            final textBoxes = find
                .descendant(of: controlFinder, matching: find.byType(Text))
                .evaluate()
                .map((e) => e.renderObject! as RenderBox)
                .toList();
            for (var i = 0; i < segments.length; i++) {
              final segmentCenter = segments[i].localToGlobal(
                    segments[i].size.center(Offset.zero),
                  );
              final textCenter = textBoxes[i].localToGlobal(
                    textBoxes[i].size.center(Offset.zero),
                  );
              expect((segmentCenter - textCenter).distance, lessThan(1.5),
                  reason: 'label not centred: ${labels[i].data}');
            }
          },
        );
      }

      testWidgets(
        '${control.name}: tapping another segment moves the pill '
        '(${brightness.name})',
        (tester) async {
          var current = 0;
          final picked = <int>[];
          await _pumpStateful(tester, brightness, control, (i) {
            picked.add(i);
            current = i;
          }, () => current);
          expect(picked, isEmpty);

          final target = 1 % control.labels.length;
          await tester.tap(find.text(control.labels[target]));
          await tester.pumpAndSettle();
          expect(picked, [target]);
          final after = find
              .descendant(
                of: _controlFinder(control),
                matching: find.byType(Text),
              )
              .evaluate()
              .toList();
          for (var i = 0; i < after.length; i++) {
            expect(
              (after[i].widget as Text).style?.fontWeight,
              i == target ? FontWeight.w600 : FontWeight.w400,
            );
          }
        },
      );
    }
  }
}

/// Pumps a stateful host so the pill really moves after a tap.
Future<void> _pumpStateful(
  WidgetTester tester,
  Brightness brightness,
  _Control control,
  ValueChanged<int> onChanged,
  int Function() selected,
) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.build(_kSeed, brightness),
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) => Center(
            child: SizedBox(
              width: 360,
              child: switch (control.kind) {
                _Kind.tabs => SegmentedTabs(
                    labels: control.labels,
                    selectedIndex: selected(),
                    onChanged: (i) {
                      onChanged(i);
                      setState(() {});
                    },
                  ),
                _Kind.pillSegments => PillSegments(
                    labels: control.labels,
                    selected: selected(),
                    compact: control.name.contains('calendar') ||
                        control.name.contains('sms'),
                    fullWidth: control.name == 'settings_theme',
                    onChanged: (i) {
                      onChanged(i);
                      setState(() {});
                    },
                  ),
              },
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}
