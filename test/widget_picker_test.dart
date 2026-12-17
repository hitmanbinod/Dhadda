// Widgets shortcut: the in-app picker lists Android's providers and asks the
// launcher to pin the tapped one. The native half is mocked here.
import 'package:expense/screens/widget_picker_screen.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widget_picker_bridge.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <MethodCall>[];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() {
    calls.clear();
    messenger.setMockMethodCallHandler(WidgetPickerBridge.channel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'list':
          return <Map<String, Object>>[
            {
              'component': 'com.dhadda.expense.TodayWidget',
              'label': 'Dhadda · Today',
              'description': "Today's spending at a glance.",
              'width': 108,
              'height': 108,
            },
          ];
        case 'supported':
          return true;
        case 'pin':
          return true;
        default:
          return null;
      }
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(WidgetPickerBridge.channel, null);
  });

  testWidgets('lists providers and pins the tapped widget', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
        home: const WidgetPickerScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Widgets'), findsOneWidget);
    expect(find.text('Dhadda · Today'), findsOneWidget);
    expect(find.text('2×2'), findsOneWidget);
    expect(
      find.text('Tap one to place it on your home screen.'),
      findsOneWidget,
    );
    expect(find.textContaining('does not support'), findsNothing);

    await tester.tap(find.text('Dhadda · Today'));
    await tester.pumpAndSettle();

    final pins = calls.where((c) => c.method == 'pin').toList();
    expect(pins, hasLength(1));
    expect(
      pins.single.arguments['component'],
      'com.dhadda.expense.TodayWidget',
    );
    expect(find.textContaining('Approve placing'), findsOneWidget);
  });
}
