// Android launcher shortcuts: the Dart half of the intent -> screen routing.
// The Kotlin half (AppShortcuts.kt) must use the same quick-action strings.
import 'package:expense/app_shortcuts.dart';
import 'package:expense/screens/lent_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the three entry shortcuts map to their screens', () {
    expect(appShortcutRoute('expense'), AppShortcutRoute.addExpense);
    expect(appShortcutRoute('link_to_pc'), AppShortcutRoute.linkToPc);
    expect(appShortcutRoute('lent_add'), AppShortcutRoute.addLent);
  });

  test('the Widgets and Show QR shortcuts map to their screens', () {
    expect(appShortcutRoute('widgets'), AppShortcutRoute.widgets);
    expect(appShortcutRoute('show_qr'), AppShortcutRoute.showQr);
  });

  test('existing widget actions keep working', () {
    expect(appShortcutRoute('income'), AppShortcutRoute.addIncome);
    expect(appShortcutRoute('lent'), AppShortcutRoute.lentTab);
    expect(appShortcutRoute('insights'), AppShortcutRoute.insights);
  });

  test('unknown or missing actions fall back to Home', () {
    expect(appShortcutRoute(null), AppShortcutRoute.home);
    expect(appShortcutRoute(''), AppShortcutRoute.home);
    expect(appShortcutRoute('something_else'), AppShortcutRoute.home);
  });

  test('a Lent shortcut request is one-shot per open', () {
    final request = LoanAddRequest();
    addTearDown(request.dispose);
    var deliveries = 0;
    request.addListener(() => deliveries++);
    expect(request.tick, 0);
    request.open();
    request.open();
    expect(request.tick, 2);
    expect(deliveries, 2);
    // LentScreen compares the tick with the last one it handled, so two
    // notifications produce exactly one dialog even across rebuilds.
  });
}
