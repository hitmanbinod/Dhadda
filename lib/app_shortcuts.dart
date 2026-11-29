/// Android launcher-shortcut route vocabulary.
///
/// `AppShortcuts.kt` maps each static shortcut's unique intent action/extra to
/// one of these strings, then hands it to the existing widget quick-action
/// channel. Home-screen widget taps use the same channel, so their older
/// action strings are handled here as well. Anything unknown stays on Home.
enum AppShortcutRoute {
  addExpense,
  addIncome,
  linkToPc,
  addLent,
  lentTab,
  insights,
  widgets,
  showQr,
  home,
}

const String quickActionExpense = 'expense';
const String quickActionIncome = 'income';
const String quickActionLinkToPc = 'link_to_pc';
const String quickActionAddLent = 'lent_add';
const String quickActionLentTab = 'lent';
const String quickActionInsights = 'insights';
const String quickActionWidgets = 'widgets';
const String quickActionShowQr = 'show_qr';

AppShortcutRoute appShortcutRoute(String? action) {
  if (action == quickActionExpense) return AppShortcutRoute.addExpense;
  if (action == quickActionIncome) return AppShortcutRoute.addIncome;
  if (action == quickActionLinkToPc) return AppShortcutRoute.linkToPc;
  if (action == quickActionAddLent) return AppShortcutRoute.addLent;
  if (action == quickActionLentTab) return AppShortcutRoute.lentTab;
  if (action == quickActionInsights) return AppShortcutRoute.insights;
  if (action == quickActionWidgets) return AppShortcutRoute.widgets;
  if (action == quickActionShowQr) return AppShortcutRoute.showQr;
  return AppShortcutRoute.home;
}
