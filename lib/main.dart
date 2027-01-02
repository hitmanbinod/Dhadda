import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'theme/app_icons.dart';

import 'package:flutter/services.dart'
    show LogicalKeyboardKey, SystemUiOverlayStyle;
import 'package:provider/provider.dart';

import 'app_paths.dart';
import 'app_shortcuts.dart';
import 'data/db_recovery.dart' show hasDatabaseAside;
import 'insight_data.dart';
import 'widgets/hold_to_add.dart';
import 'widgets/bill_sheet.dart';
import 'screens/split_bill_screen.dart';
import 'screens/quick_split_screen.dart';
import 'screens/new_group_screen.dart';
import 'screens/add_loan_screen.dart';
import 'screens/add_screen.dart';
import 'history_selection.dart';
import 'screens/database_problem_screen.dart';
import 'screens/history_bulk_actions.dart';
import 'screens/history_screen.dart';
import 'screens/home_screen.dart';
import 'screens/insights_screen.dart';
import 'screens/lent_screen.dart';
import 'plan_math.dart' show parseIsoDay;
import 'qr_cards.dart';
import 'screens/lock_screen.dart';
import 'screens/qr_card_viewer_screen.dart';
import 'screens/qr_cards_screen.dart';
import 'screens/review_screen.dart';
import 'screens/plan_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/use_on_computer_screen.dart';
import 'screens/welcome_screen.dart';
import 'screens/widget_picker_screen.dart';

import 'whats_new.dart';
import 'updates/update_controller.dart';
import 'widgets/update_card.dart';
import 'widgets/whats_new_sheet.dart';
import 'receipts.dart';
import 'scroll_capture.dart';
import 'security.dart';
import 'gestures.dart';
import 'phone_motion.dart';
import 'store.dart';
import 'sync/ask_alerts.dart';
import 'sync/ask_worker.dart';
import 'sync/auto_backup.dart';
import 'sync/lan_host.dart';
import 'sync/link_sync.dart';
import 'sync/payment_ask.dart';
import 'sync/reminders.dart';
import 'sync/sms_scan.dart';
import 'theme/app_theme.dart';
import 'theme/font_licenses.dart';
import 'theme/drop_route.dart';
import 'theme/looks.dart';
import 'theme/shape.dart';
import 'theme/palette.dart';
import 'theme/tokens.dart';
import 'theme/tokens.g.dart';
import 'theme/typography.dart';
import 'renderer_policy.dart';
import 'version.dart';
import 'widgets/app_snack_bar.dart';
import 'widgets/backup_import.dart' show restoreUnreadableDatabase;
import 'widgets/floating_bottom_bar.dart';
import 'widgets/keyboard_builder.dart';
import 'widgets/scroll_activity.dart';
import 'widgets/tab_carry.dart';
import 'widgets/profile_avatar.dart';
import 'startup_timing.dart';
import 'widget_bridge.dart';

// The entry points of the other engines: exported so that they are built in.
export 'ask_sheet.dart' show askSheetMain;
export 'sync/ask_worker.dart' show askWorkerMain;

void main([List<String> args = const []]) {
  startupBegin();
  // MainActivity hands over the documents folder (see app_paths.dart).
  readLaunchArgs(args);
  WidgetsFlutterBinding.ensureInitialized();
  startupWatchFirstFrame();
  // Keep Android's launch screen up until the first frame can show real
  // content (see releaseFirstFrame in RootShell.build), not an empty screen.
  holdFirstFrame();
  registerFontLicenses();
  // Android long screenshots drive Flutter's scrollable through a MethodChannel.
  scrollCapture.install();
  miuiLongScreenshot.install();
  // A headless engine is still saving a payment (AskWorker.kt): nothing may
  // read what it writes until it is gone.
  if (args.contains('--dhadda-wait')) {
    askAlerts.idle().whenComplete(_runApp);
  } else {
    _runApp();
  }
}

void _runApp() {
  runApp(
    NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        miuiLongScreenshot.onScroll(notification.metrics);
        return false;
      },
      child: RepaintBoundary(
        key: kScrollCaptureBoundary,
        child: const ExpenseApp(),
      ),
    ),
  );
  // Times real frames to pick Impeller or Skia for this device's GPU.
  RendererPolicy.start();
}

/// Navigator key for the app's root navigator.
///
/// The lock gate replaces `home`, but screens like SyncScreen and AddScreen
/// are pushed onto this navigator, where they sit *above* the locked home and
/// stay mounted, visible and interactive. Holding the key lets the shell pop
/// those routes away when it re-locks, so a backgrounded app can never come
/// back to a live pairing screen showing the PIN and link secret.
final GlobalKey<NavigatorState> kRootNavigatorKey = GlobalKey<NavigatorState>();

class ExpenseApp extends StatelessWidget {
  const ExpenseApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => ExpenseStore()..load(),
      // Rebuild the app (and its theme) only when a theme setting changes,
      // not on every data change; screens watch the store themselves.
      child: Selector<ExpenseStore, _Appearance>(
        selector: (_, store) => (
          seed: store.accentSeed,
          themeMode: store.themeMode,
          look: store.look,
          pureBlack: store.pureBlack,
          font: store.font,
        ),
        builder: (_, appearance, _) => _ThemedApp(appearance),
      ),
    );
  }
}

/// Everything the user can choose in Settings > Appearance.
typedef _Appearance = ({
  int? seed,
  String themeMode,
  AppLook look,
  bool pureBlack,
  AppFont font,
});

/// The MaterialApp. Only the theme in use is built for the first frame shown;
/// the other is built right after it, so switching modes still has both ready.
/// The theme saved in settings arrives while the launch screen still holds the
/// first frame; it is applied at once, not animated from the default.
class _ThemedApp extends StatefulWidget {
  final _Appearance appearance;
  const _ThemedApp(this.appearance);

  @override
  State<_ThemedApp> createState() => _ThemedAppState();
}

class _ThemedAppState extends State<_ThemedApp> {
  bool _bothThemes = false;

  /// True once a frame has reached the screen; theme changes before that are
  /// the launch's own (the saved accent and mode replacing the defaults).
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    _afterFirstShownFrame();
  }

  /// Frames built while [holdFirstFrame] keeps the launch screen up are never
  /// drawn, so wait for one that is before building the second theme.
  void _afterFirstShownFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!WidgetsBinding.instance.sendFramesToEngine) {
        _afterFirstShownFrame();
        return;
      }
      _shown = true;
      setState(() => _bothThemes = true);
    });
  }

  ThemeData _theme(Brightness brightness) {
    final a = widget.appearance;
    final seed = a.seed;
    return AppTheme.build(
      seed == null ? null : Color(seed),
      brightness,
      look: a.look,
      pureBlack: a.pureBlack,
      font: a.font,
    );
  }

  @override
  Widget build(BuildContext context) {
    final mode = switch (widget.appearance.themeMode) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    final dark = switch (mode) {
      ThemeMode.dark => true,
      ThemeMode.light => false,
      ThemeMode.system =>
        View.of(context).platformDispatcher.platformBrightness ==
            Brightness.dark,
    };
    return MaterialApp(
      title: 'Dhadda',
      debugShowCheckedModeBanner: false,
      navigatorKey: kRootNavigatorKey,
      // The renderer policy times only frames of scrolling and route motion.
      navigatorObservers: [RendererPolicy.routeObserver, _homeReturn],
      builder: (context, child) => NotificationListener<ScrollNotification>(
        onNotification: RendererPolicy.onScroll,
        child: child ?? const SizedBox.shrink(),
      ),
      theme: !dark || _bothThemes
          ? _theme(Brightness.light)
          : null,
      darkTheme: dark || _bothThemes
          ? _theme(Brightness.dark)
          : null,
      themeMode: mode,
      themeAnimationStyle: _shown ? null : AnimationStyle.noAnimation,
      home: const RootShell(),
    );
  }
}

/// Tells the shell that the page over it was closed.
class _HomeReturn extends NavigatorObserver {
  VoidCallback? onHome;

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute?.isFirst ?? false) onHome?.call();
  }
}

final _homeReturn = _HomeReturn();

class RootShell extends StatefulWidget {
  const RootShell({super.key});

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> with WidgetsBindingObserver {
  int _tab = 0;

  /// The entries selected in History; leaving the tab unselects them.
  final HistorySelection _selection = HistorySelection();

  int get _index => _tab;
  set _index(int i) {
    if (i != 1) _selection.clear();
    _tab = i;
    _cameFrom = null;
  }

  /// The tab whose tap opened this one; Back returns there. Any other change
  /// of tab forgets it.
  int? _cameFrom;
  final GlobalKey<TabCarryState> _carry = GlobalKey<TabCarryState>();
  String? _quickAction;
  late final LinkEngine _link;
  final LanHostController _lanHost = lanHost;
  final HistoryDayRequest _historyDay = HistoryDayRequest();
  final HistorySearchRequest _historySearch = HistorySearchRequest();

  /// One-shot request from the Lent launcher shortcut: open the loan form
  /// with "lent" (money to receive) preselected.
  final LoanAddRequest _loanAdd = LoanAddRequest();
  final HomeMonthRequest _homeMonth = HomeMonthRequest();

  final TextEditingController _topSearch = TextEditingController();
  bool _smsBootDone = false;
  bool _receiptsCleaned = false;
  bool _remindersBooted = false;
  bool _smsBusy = false;
  bool _lockChecked = false;
  bool _locked = false;
  PinVault? _vault;

  /// When the app was left unlocked, while "Lock after" runs.
  DateTime? _leftAt;
  Timer? _lockTimer;

  /// Set when it locks: coming back asks for the fingerprint once. Closing that
  /// question also resumes the app, which must not ask it again.
  bool _bioDue = false;
  bool _bioAsking = false;

  static const _railLabels = ['Home', 'History', 'Insights', 'Ledger'];

  @override
  void initState() {
    super.initState();
    final store = context.read<ExpenseStore>();
    _link = LinkEngine(store);
    _link.start();
    store.onLoansChanged = () => Reminders.refresh(store);
    store.onBillsChanged = () => Reminders.refresh(store);
    Reminders.openBill.addListener(_onOpenBill);
    Reminders.openReview.addListener(_onOpenReview);
    // Off the first frame: reminders are not visible and refresh does I/O.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      store.addListener(_maybeBootReminders);
      _maybeBootReminders();
      Reminders.checkLaunch();
    });
    store.addListener(_maybeAutoSms);
    store.addListener(_maybeCleanReceipts);
    _loanAdd.addListener(_onLedgerChanged);
    LoanAddRequest.current = _loanAdd;
    _maybeCleanReceipts();
    appUpdates.state.addListener(_onUpdateState);
    store.saveFailures.addListener(_onSaveFailed);
    Gestures.shake.addListener(_followMotion);
    Gestures.faceDown.addListener(_followMotion);
    _homeReturn.onHome = _onHome;
    WidgetsBinding.instance.addObserver(this);
    _initWidgets();
    _checkLock();
  }

  void _initWidgets() {
    WidgetBridge.listen(_onQuickAction);
    WidgetBridge.takeQuickAction().then(_onQuickAction);
  }

  void _onQuickAction(String? action) {
    if (action == null || !mounted) return;
    setState(() => _quickAction = action);
    WidgetsBinding.instance.addPostFrameCallback((_) => _applyQuickAction());
  }

  /// A widget tap or launcher shortcut never bypasses the PIN gate: it waits
  /// until unlock. Unknown routes are ignored so the app stays on Home.
  void _applyQuickAction() {
    _onOpenBill();
    _onOpenReview();
    final action = _quickAction;
    if (action == null || !mounted || _locked) return;
    _quickAction = null;
    final route = appShortcutRoute(action);
    switch (route) {
      case AppShortcutRoute.addExpense:
      case AppShortcutRoute.addIncome:
        kRootNavigatorKey.currentState?.push(
          MaterialPageRoute(
            builder: (_) => AddScreen(
              initialIsExpense: route == AppShortcutRoute.addExpense,
              onSaved: () => kRootNavigatorKey.currentState?.pop(),
            ),
          ),
        );
        break;
      case AppShortcutRoute.linkToPc:
        // Shows the QR/pairing flow; a computer is only connected after the
        // user scans and approves it. Never auto-connects.
        _openSync(autoStart: true);
        break;
      case AppShortcutRoute.addLent:
        setState(() => _index = 3);
        _loanAdd.open();
        break;
      case AppShortcutRoute.lentTab:
        setState(() => _index = 3);
        break;
      case AppShortcutRoute.insights:
        setState(() => _index = 2);
        break;
      case AppShortcutRoute.widgets:
        _openWidgetPicker();
        break;
      case AppShortcutRoute.showQr:
        _openPinnedQr();
        break;
      case AppShortcutRoute.home:
        break;
    }
  }

  /// A tapped bill reminder waits behind the PIN gate like a shortcut does.
  void _onOpenBill() {
    final billId = Reminders.openBill.value;
    if (billId == null || !mounted || !_lockChecked || _locked) return;
    Reminders.openBill.value = null;
    _openBill(billId);
  }

  /// The review reminder waits behind the PIN gate too.
  void _onOpenReview() {
    final day = Reminders.openReview.value;
    if (day == null || !mounted || !_lockChecked || _locked) return;
    Reminders.openReview.value = null;
    final monthStart = parseIsoDay(day);
    if (monthStart != null && monthStart != ReviewScreen.showing) {
      _openReview(null, monthStart);
    }
  }

  /// One finished month's review; a null [account] follows the selected one.
  /// Its biggest day leads to History, unless it opened over another page:
  /// going there would mean closing that page and anything typed in it.
  void _openReview(String? account, DateTime monthStart) {
    final nav = kRootNavigatorKey.currentState;
    if (nav == null) return;
    nav.push(
      ReviewScreen.route(
        monthStart: monthStart,
        account: account,
        onOpenDay: nav.canPop() ? null : _openReviewDay,
      ),
    );
  }

  /// Plan > Bills with that bill shown; an open Plan page is reused.
  void _openBill(String billId) {
    if (PlanScreen.showBill(billId)) return;
    kRootNavigatorKey.currentState?.push(
      PlanScreen.route(segment: PlanSegment.bills, billId: billId),
    );
  }

  /// First store load done: schedule reminders from the loaded data.
  void _maybeBootReminders() {
    if (_remindersBooted) return;
    final store = context.read<ExpenseStore>();
    if (!store.loaded) return;
    _remindersBooted = true;
    store.removeListener(_maybeBootReminders);
    Reminders.refresh(store, askPermission: true);
  }

  /// Runs the orphan-receipt cleanup once, after the store has loaded. Before
  /// that, [ExpenseStore.transactions] is empty and every entry would look
  /// deleted. Never runs while the database could not be opened.
  void _maybeCleanReceipts() {
    if (_receiptsCleaned) return;
    final store = context.read<ExpenseStore>();
    if (!store.loaded || store.databaseProblem.isNotEmpty) return;
    _receiptsCleaned = true;
    store.removeListener(_maybeCleanReceipts);
    _cleanReceipts(store);
  }

  Future<void> _cleanReceipts(ExpenseStore store) async {
    try {
      // They may belong to entries in a database that was set aside.
      if (await hasDatabaseAside()) return;
      final receipts = await ReceiptStore.create();
      await receipts.cleanOrphans({for (final t in store.transactions) t.id});
    } catch (_) {}
  }

  /// First store load done: run one SMS auto-import if enabled.
  void _maybeAutoSms() {
    if (_smsBootDone) return;
    final store = context.read<ExpenseStore>();
    if (!store.loaded || store.databaseProblem.isNotEmpty) return;
    _smsBootDone = true;
    handleAskJobs(store);
    askAlerts.cancelSaved();
    _autoSms(store);
  }

  /// Auto mode adds what it may from new SMS; Manual never reads the inbox.
  /// Both count the app payments that wait. Single-flight: boot and resume can
  /// both fire this. Later calls while one is in flight are dropped (the next
  /// lifecycle event retries).
  Future<void> _autoSms(ExpenseStore store) async {
    if (_smsBusy) return;
    _smsBusy = true;
    try {
      await _runAutoSms(store);
    } finally {
      _smsBusy = false;
    }
  }

  Future<void> _runAutoSms(ExpenseStore store) async {
    try {
      final ids = await captureOnOpen(store);
      if (ids.isEmpty || !mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      final check = store.smsToCheck;
      AppSnackBar.undo(
        messenger,
        'Added ${ids.length} from SMS'
        '${check > 0 ? ' · $check to check' : ''}',
        icon: AppIcons.sms,
        onUndo: () async {
          if (!await store.undoCaptured(ids)) {
            AppSnackBar.showOn(messenger, 'Could not undo.');
          }
        },
      );
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    appUpdates.state.removeListener(_onUpdateState);
    Gestures.shake.removeListener(_followMotion);
    Gestures.faceDown.removeListener(_followMotion);
    PhoneMotion.listen();
    if (_homeReturn.onHome == _onHome) _homeReturn.onHome = null;
    _lockTimer?.cancel();
    _link.stop();
    _historyDay.dispose();
    _historySearch.dispose();
    _selection.dispose();
    _homeMonth.dispose();
    _loanAdd.removeListener(_onLedgerChanged);
    if (LoanAddRequest.current == _loanAdd) LoanAddRequest.current = null;
    _loanAdd.dispose();
    _topSearch.dispose();
    Reminders.openBill.removeListener(_onOpenBill);
    Reminders.openReview.removeListener(_onOpenReview);
    try {
      final store = context.read<ExpenseStore>();
      store.removeListener(_maybeAutoSms);
      store.removeListener(_maybeCleanReceipts);
      store.removeListener(_maybeBootReminders);
      store.saveFailures.removeListener(_onSaveFailed);
    } catch (_) {}
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.resumed) {
      // Recents must not keep a picture of amounts shown while held.
      context.read<ExpenseStore>().peek(false);
      // Inactive comes first on the way back, before anything is drawn.
      _lockIfAway();
    }
    if (state == AppLifecycleState.resumed) {
      if (_locked || !_built.contains(false)) {
        WidgetBridge.refresh();
      } else {
        _refreshWidgetsOnceOpen = true;
      }
      _link.syncNow();
      final store = context.read<ExpenseStore>();
      Reminders.refresh(store);
      // Before captures run: opening the app drops what their Undo needs.
      askAlerts.cancelSaved();
      _autoSms(store);
      if (_locked) {
        _updatesDue = true;
        _askFingerprintOnce();
      } else if (!_updatesDue) {
        _runUpdates();
      }
    } else if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      if (state == AppLifecycleState.hidden) {
        autoBackup.save(context.read<ExpenseStore>());
        cancelDecidedAsks(context.read<ExpenseStore>());
      }
      // Re-lock when the app leaves the foreground, or once it was left for as
      // long as "Lock after" allows. Without this, the lock only guarded process death: background -> recents -> return
      // skipped the PIN/biometric entirely. Any lock screen showing a
      // moment later (e.g. lock-only-on-boot behavior in tests) is the
      // same contract: lock state re-derives from the vault.
      final vault = _vault;
      if (vault != null && vault.isEnabled) {
        if (_locked || vault.lockAfter == Duration.zero) {
          _lock();
        } else if (_leftAt == null) {
          _leftAt = DateTime.now();
          // Android may hold the timer back; coming back looks at the clock.
          _lockTimer = Timer(vault.lockAfter, _lock);
        }
      }
    }
    _followMotion();
  }

  void _lock() {
    _endAway();
    if (!mounted) return;
    // Drop every pushed route before locking. The lock gate only replaces
    // `home`; anything pushed onto the root navigator (SyncScreen with its
    // pairing PIN and link secret, AddScreen) would otherwise stay mounted
    // and interactive above it, so returning from the background would
    // show the pairing screen instead of the PIN pad.
    _popToRoot();
    _selection.clear();
    if (!_bioAsking) _bioDue = true;
    setState(() {
      _locked = true;
      _cameFrom = null;
    });
    _followMotion();
  }

  /// Back after "Lock after" ran out: locks before the page is drawn again.
  void _lockIfAway() {
    final left = _leftAt;
    final vault = _vault;
    if (left == null || vault == null) return;
    if (vault.isEnabled && vault.locksAfter(DateTime.now().difference(left))) {
      _lock();
    } else {
      _endAway();
    }
  }

  void _endAway() {
    _leftAt = null;
    _lockTimer?.cancel();
    _lockTimer = null;
  }

  void _unlock() {
    setState(() => _locked = false);
    _followMotion();
    WidgetsBinding.instance.addPostFrameCallback((_) => _applyQuickAction());
  }

  void _askFingerprintOnce() {
    if (!_bioDue || !(_vault?.biometric ?? false)) return;
    _bioDue = false;
    _tryBiometric();
  }

  /// The sensor runs only while an unlocked Dhadda is in front, and only for
  /// what is switched on.
  void _followMotion() {
    final open =
        _lockChecked &&
        !_locked &&
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    PhoneMotion.listen(
      onShake: open && Gestures.shake.value ? _onShake : null,
      onFaceDown: open && Gestures.faceDown.value ? _onFaceDown : null,
    );
  }

  void _onShake() {
    final store = context.read<ExpenseStore>();
    if (!mounted || _locked || !store.loaded) return;
    final hide = !store.hidesAmounts;
    store.setHideBalance(hide);
    PhoneMotion.buzz();
    if (Gestures.takeShakeHint()) {
      AppSnackBar.showOn(
        ScaffoldMessenger.maybeOf(context),
        hide
            ? 'Amounts are hidden. Shake again to show them.'
            : 'Amounts are shown. Shake again to hide them.',
      );
    }
  }

  /// Laid face down: locks at once, whatever "Lock after" says. Without a PIN
  /// it hides the amounts, and laying it down again never shows them.
  void _onFaceDown() {
    final store = context.read<ExpenseStore>();
    if (!mounted || _locked || !store.loaded) return;
    if (_vault?.isEnabled ?? false) {
      _lock();
    } else if (!store.hidesAmounts) {
      store.setHideBalance(true);
    } else {
      return;
    }
    PhoneMotion.buzz();
  }

  /// Pops every route above the first one. Safe to call when nothing is pushed
  /// and when the navigator is not mounted yet.
  void _popToRoot() {
    final nav = kRootNavigatorKey.currentState;
    if (nav == null) return;
    nav.popUntil((route) => route.isFirst);
  }

  Future<void> _checkLock() async {
    final v = await PinVault.open();
    startupMark('lock');
    if (!mounted) return;
    setState(() {
      _vault = v;
      _locked = v.isEnabled;
      _lockChecked = true;
    });
    Gestures.load(v.prefs);
    // A cold-start shortcut was held while the PIN state was unknown. Now
    // that it is known, re-run it: it stays held when the vault is enabled.
    if (_quickAction != null ||
        Reminders.openBill.value != null ||
        Reminders.openReview.value != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _applyQuickAction());
    }
    // Biometric fast-path: fingerprint/face instead of typing the PIN.
    if (v.isEnabled && v.biometric && !kIsWeb) {
      await _tryBiometric();
    }
  }

  Future<void> _tryBiometric() async {
    final v = _vault;
    if (v == null || _bioAsking) return;
    _bioAsking = true;
    final ok = await unlockWithBiometrics(v);
    _bioAsking = false;
    if (ok && mounted) _unlock();
  }

  void _go(int i) {
    _carry.currentState?.cancel();
    setState(() => _index = i);
  }

  /// A tap inside one tab that leads to another: [open] prepares it, then the
  /// page is carried there and Back leads home again. [target] is the part of
  /// History the tap set.
  void _lead(int to, VoidCallback open, {CarryTo? target}) {
    final carry = _carry.currentState;
    if (carry?.leaving ?? false) return;
    final from = _index;
    if (from != to) carry?.begin(target: target);
    open();
    setState(() {
      _index = to;
      if (from != to) _cameFrom = from;
    });
  }

  /// Back after [_lead]: the same glide, the other way. The page is as it was
  /// left, with nothing on it pointed out.
  /// Hold + has its drops out: the page under them rests as one picture, since
  /// drawing it again takes longer than a frame on a budget phone.
  late final ValueNotifier<bool> _dropsOut = ValueNotifier(false)
    ..addListener(() => _pageRest.allowSnapshotting = _dropsOut.value);
  final SnapshotController _pageRest = SnapshotController();

  void _returnFromLead() {
    final to = _cameFrom;
    final carry = _carry.currentState;
    if (to == null || (carry?.leaving ?? false)) return;
    carry?.begin();
    setState(() => _index = to);
  }

  static const _tabCount = 4;
  final List<bool> _built = [true, false, false, false];
  bool _warmPending = false;

  /// Repainting the home-screen widgets runs on the thread that is opening the
  /// app, so at launch it waits for the last tab.
  bool _refreshWidgetsOnceOpen = false;

  /// Frames the hidden tabs still wait for Home's entrance, at the most: about
  /// a second, should something else be moving without an end.
  int _warmWait = 120;

  /// The page widgets are created once and reused. The same instance lets
  /// Flutter skip a hidden tab when the shell rebuilds (a tab hop, a store
  /// change): every page watches the store itself, so none needs the shell
  /// to rebuild it.
  final List<Widget?> _pageCache = List<Widget?>.filled(_tabCount, null);

  Widget _page(int i) => _pageCache[i] ??= switch (i) {
    0 => HomeScreen(
      onAdd: _openAdd,
      onSync: () => _link.syncNow(),
      onOpenQrCards: _openQrCards,
      onOpenSettings: _openSettings,
      onLinkToPc: () => _openSync(autoStart: true),
      onSeeAll: () => _lead(1, () {}),
      onOpenDay: _openHistoryDay,
      onOpenMonth: _openHistoryMonth,
      onOpenOwed: () => _lead(3, _loanAdd.openOwed),
      onOpenLedger: () => _lead(3, () {}),
      monthRequest: _homeMonth,
      onOpenReview: _openReview,
    ),
    1 => HistoryScreen(
      onAdd: _openAdd,
      onOpenSettings: _openSettings,
      dayRequest: _historyDay,
      searchRequest: _historySearch,
      selection: _selection,
    ),
    2 => InsightsScreen(
      onAdd: _openAdd,
      onOpenSettings: _openSettings,
      onOpenLent: () => _lead(3, () {}),
      onOpenAccount: _openHistoryAccount,
      onOpenCategory: _openHistoryCategory,
      onOpenPayment: _openHistoryPayment,
      onOpenLargest: _openHistoryLargest,
      onOpenDay: _openHistorySpendingDay,
      onOpenReview: _openReview,
    ),
    _ => LentScreen(
      onOpenSettings: _openSettings,
      addRequest: _loanAdd,
      onOpenQrCards: _openQrCards,
    ),
  };

  /// Builds the next hidden tab, one per frame, so the first frame lays out
  /// one tab instead of four. Home's entrance goes first: a tab takes longer
  /// than a frame to build, and would make it stutter.
  void _warmNextTab() {
    if (!mounted) return;
    if (_warmWait > 0 && SchedulerBinding.instance.transientCallbackCount > 0) {
      _warmWait--;
      // The animation may stop without one more frame.
      WidgetsBinding.instance
        ..addPostFrameCallback((_) => _warmNextTab())
        ..scheduleFrame();
      return;
    }
    _warmPending = false;
    final next = _built.indexOf(false);
    if (next < 0) return;
    setState(() => _built[next] = true);
    if (_refreshWidgetsOnceOpen && !_built.contains(false)) {
      _refreshWidgetsOnceOpen = false;
      WidgetBridge.refresh();
    }
  }

  /// The Ledger segment decides whether the shared + button is available.
  void _onLedgerChanged() {
    if (!mounted) return;
    // A loan opened from Entry details, or Home's Lent out: show the tab.
    setState(() {
      if (_loanAdd.pendingLoanId != null || _loanAdd.pendingOwed) _index = 3;
    });
  }

  /// Home's rhythm strip: filter History to that day, then switch tabs.
  void _openHistoryDay(DateTime day) {
    _lead(1, () => _historyDay.open(day), target: CarryTo.date);
  }

  /// Home's Spent or Income: that type in the month Home shows.
  void _openHistoryMonth(String type, DateTime start, DateTime end) {
    _lead(
      1,
      () => _historyDay.openMonth(type, start, end),
      target: CarryTo.type,
    );
  }

  /// Insights "How you pay": filter History to that account, then switch.
  void _openHistoryAccount(String accountId) {
    _lead(
      1,
      () => _historyDay.openAccount(accountId),
      target: CarryTo.account,
    );
  }

  /// Insights "Where it went": filter History to that category, then switch.
  void _openHistoryCategory(String categoryId) {
    _lead(
      1,
      () => _historyDay.openCategory(categoryId),
      target: CarryTo.category,
    );
  }

  /// Insights "How you pay": filter History to that payment mode, then switch.
  void _openHistoryPayment(String mode) {
    _lead(1, () => _historyDay.openPayment(mode), target: CarryTo.payment);
  }

  /// Insights calendar: that day in History, with the same pills.
  void _openHistorySpendingDay(InsightFilters filters, DateTime day) {
    _lead(
      1,
      () => _historyDay.openSpendingDay(filters, day),
      target: CarryTo.date,
    );
  }

  /// The review's biggest day. The review is still closing over the tabs, so
  /// History is simply there under it, with its date filter in view.
  void _openReviewDay(String account, DateTime day) {
    final from = _index;
    _carry.currentState?.cancel();
    _historyDay.openSpendingDay(InsightFilters(account: account), day);
    setState(() {
      _index = 1;
      if (from != 1) _cameFrom = from;
    });
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _carry.currentState?.reveal(CarryTo.date),
    );
  }

  /// Insights "See all": same filters and range, sorted by highest amount.
  void _openHistoryLargest(InsightData data) {
    _lead(1, () => _historyDay.openLargest(data), target: CarryTo.sort);
  }

  /// What a drop of hold + leads to: a page opens out of the drop, anything
  /// else once the drops are on their way back.
  void _openDrop(DropPick pick) {
    final store = context.read<ExpenseStore>();
    void page(Widget Function(BuildContext context) builder) {
      Navigator.of(context).push<Object?>(
        DropRoute(origin: pick.origin, onShown: pick.hide, builder: builder),
      );
    }

    switch (pick.drop) {
      case QuickAdd.expense || QuickAdd.income:
        page(
          (route) => AddScreen(
            initialIsExpense: pick.drop == QuickAdd.expense,
            onSaved: () => Navigator.of(route).pop(),
          ),
        );
      case QuickAdd.loan:
        page((_) => AddLoanScreen(store: store));
      case QuickAdd.split:
        page((_) => QuickSplitScreen(store: store));
      case QuickAdd.groupExpense:
        // It needs a group: the first one is made here.
        page(
          (_) => store.groups.isEmpty
              ? NewGroupScreen(store: store)
              : SplitBillScreen(store: store),
        );
      case QuickAdd.qr:
        pick.close();
        _openPinnedQr();
      case QuickAdd.bill:
        pick.close();
        showBillSheet(context, store);
      case QuickAdd.messages:
        pick.close();
        scanSmsNow(context, store);
      case QuickAdd.search:
        pick.close();
        _go(1);
        _historySearch.focus();
    }
  }

  void _openAdd() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AddScreen(onSaved: () => Navigator.of(context).pop()),
      ),
    );
  }

  void _openSync({bool autoStart = false}) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => UseOnComputerScreen(
          host: _lanHost,
          autoStart: autoStart,
        ),
      ),
    );
  }

  void _openWidgetPicker() {
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const WidgetPickerScreen()));
  }

  /// Ledger three-dots → QR cards.
  void _openQrCards() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => QrCardsScreen(store: context.read<ExpenseStore>()),
      ),
    );
  }

  /// "Show QR" shortcut: the pinned cards full screen, or the cards screen's
  /// empty state when none exists yet. Wait for the first store load on a
  /// cold start, and never run before the PIN gate has been checked.
  Future<void> _openPinnedQr() async {
    final store = context.read<ExpenseStore>();
    if (!store.loaded && store.databaseProblem.isEmpty) {
      final ready = Completer<void>();
      void onChanged() {
        if (store.loaded && !ready.isCompleted) ready.complete();
      }

      store.addListener(onChanged);
      try {
        await ready.future.timeout(const Duration(seconds: 10));
      } catch (_) {
      } finally {
        store.removeListener(onChanged);
      }
    }
    if (!mounted) return;
    final cards = qrCardsInOrder(store.qrCards);
    final pinned = cards.where((c) => c.isPinned).toList();
    final shown = pinned.isEmpty ? cards.take(1).toList() : pinned;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => shown.isEmpty
            ? QrCardsScreen(store: store)
            : QrCardViewerScreen(cards: shown),
      ),
    );
  }

  void _openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SettingsScreen(engine: _link, host: _lanHost),
      ),
    );
  }

  /// Desktop sidebar brand block: logo + name + quiet tagline.
  Widget _sidebarBrand(BuildContext context) {
    final colors = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Spacing.sm,
        Spacing.sm,
        Spacing.sm,
        Spacing.lg,
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: colors.accent,
              borderRadius: AppShape.of(context).cornerRadius(Radii.card),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(Radii.icon),
              child: Image.asset(
                'assets/icon/app_icon.png',
                width: 32,
                height: 32,
                fit: BoxFit.cover,
              ),
            ),
          ),
          const SizedBox(width: Spacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Dhadda',
                  style: AppType.title.copyWith(color: colors.textPrimary),
                ),
                Text(
                  'a quiet ledger',
                  style: AppType.caption.copyWith(color: colors.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sidebarFooter(BuildContext context) {
    final colors = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: Spacing.sm),
      child: Text(
        'Dhadda $kAppVersion · offline',
        textAlign: TextAlign.center,
        style: AppType.caption.copyWith(color: colors.textSecondary),
      ),
    );
  }

  /// Desktop top bar: page title, search, theme toggle, Add, avatar.
  Widget _topBar(BuildContext context, ExpenseStore store, AppColors colors) {
    final titles = ['Home', 'History', 'Insights', 'Ledger'];
    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.hairline)),
      ),
      child: Row(
        children: [
          Text(
            titles[_index],
            style: AppType.title.copyWith(color: colors.textPrimary),
          ),
          const Spacer(),
          SizedBox(
            width: 220,
            child: TextField(
              key: const Key('web-topbar-search'),
              controller: _topSearch,
              onChanged: (value) {
                _historySearch.setQuery(value);
                _go(1);
              },
              decoration: InputDecoration(
                isDense: true,
                prefixIcon: const Icon(AppIcons.search, size: 18),
                hintText: 'Search entries',
                filled: true,
                fillColor: colors.surface2,
                border: OutlineInputBorder(
                  borderRadius: AppShape.of(context).cornerRadius(Radii.input),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          const SizedBox(width: Spacing.sm),
          IconButton(
            key: const Key('web-theme-toggle'),
            tooltip: 'Toggle theme',
            icon: const Icon(AppIcons.theme, size: 20),
            onPressed: () => store.setThemeMode(
              store.themeMode == 'light'
                  ? 'dark'
                  : store.themeMode == 'dark'
                  ? 'system'
                  : 'light',
            ),
          ),
          const SizedBox(width: Spacing.xs),
          FilledButton.icon(
            key: const Key('web-topbar-add'),
            onPressed: _openAdd,
            icon: const Icon(AppIcons.add, size: 18),
            label: const Text('Add'),
          ),
          const SizedBox(width: Spacing.sm),
          SettingsAvatarButton.fromStore(store, onTap: _openSettings),
        ],
      ),
    );
  }

  /// Set until the updater has run for this opening; waits out the PIN.
  bool _updatesDue = true;
  UpdateState _updateWas = const UpdateNone();

  /// Looks for a newer version and, unless something else is open or it was
  /// put off, brings up the update card. Carries on an install that waited
  /// for Android's permission.
  Future<void> _runUpdates() async {
    await appUpdates.start();
    if (await appUpdates.resumeInstall()) return;
    await appUpdates.check();
    await _offerUpdate();
  }

  /// Something was open when a newer version was found.
  bool _offerDue = false;

  Future<void> _onHome() async {
    if (!_offerDue) return;
    // The page that was closed slides away first.
    await Future<void>.delayed(const Duration(milliseconds: 400));
    await _offerUpdate();
  }

  Future<void> _offerUpdate() async {
    _offerDue = false;
    if (!await appUpdates.shouldOffer() || !mounted || _locked) return;
    if (updateCardOpen) return;
    // Read without subscribing: the shell must not rebuild with the keyboard.
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
        (kRootNavigatorKey.currentState?.canPop() ?? true) ||
        View.of(context).viewInsets.bottom > 0) {
      _offerDue = true;
      return;
    }
    await showUpdateCard(context);
  }

  /// Every change that could not be saved is told, whoever made it. A screen
  /// with more to say puts its own message in place of this one.
  void _onSaveFailed() {
    if (!mounted) return;
    AppSnackBar.showOn(
      ScaffoldMessenger.maybeOf(context),
      'Could not save. Nothing was changed.',
    );
  }

  /// The download finished while the app was being used.
  void _onUpdateState() {
    final was = _updateWas;
    final now = _updateWas = appUpdates.state.value;
    if (was is! UpdateDownloading || now is! UpdateReady) return;
    if (!mounted || _locked || updateCardOpen) return;
    AppSnackBar.action(
      ScaffoldMessenger.maybeOf(context),
      'Update ready',
      icon: AppIcons.download,
      actionLabel: 'Install',
      onAction: () {
        final root = kRootNavigatorKey.currentContext;
        if (root != null) installUpdate(root);
      },
    );
  }

  bool _whatsNewChecked = false;

  /// Once, on the first launch after an update (never on a fresh install:
  /// Start records the current version). A version with no notes is marked
  /// seen without a sheet. Any dismissal records it.
  void _maybeShowWhatsNew(ExpenseStore store) {
    if (_whatsNewChecked || !store.loaded || !store.onboarded) return;
    if (!versionIsBefore(store.lastSeenVersion, currentAppVersion)) return;
    _whatsNewChecked = true;
    final items = whatsNewFor(currentAppVersion);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (items != null) {
        await showWhatsNewSheet(context, version: currentAppVersion, items: items);
      }
      await store.markVersionSeen();
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ExpenseStore>();
    final colors = AppColors.of(context);
    // Never fall through to the app when the database would not open: an
    // empty tracker is indistinguishable from deleted data.
    if (store.databaseProblem.isNotEmpty) {
      releaseFirstFrame();
      return DatabaseProblemScreen(
        message: store.lastQuarantinedDb.isEmpty
            ? store.databaseProblem
            : '${store.databaseProblem} A copy was kept as '
                  '${store.lastQuarantinedDb}.',
        onRetry: () => store.retryAfterDatabaseProblem(),
        onRestore: (context) => restoreUnreadableDatabase(context, store),
        onStartEmpty: () => store.startEmptyAfterDatabaseProblem(),
      );
    }
    if (!_lockChecked) {
      // Normally instant: the plain screen background, no spinner. Never
      // drawn on a cold start: the first frame is held until below.
      return const Scaffold(body: SizedBox.expand());
    }
    // Android has not made the window yet. Laying Home out for it would be
    // thrown away, and hold the window up: both use the same thread.
    if (MediaQuery.sizeOf(context).isEmpty) return const SizedBox.shrink();
    // Lock state known: the lock screen, Welcome or Home (with data, or its
    // placeholder after the load gate's delay) can be drawn now.
    if (store.loaded || _locked) releaseFirstFrame();
    final vault = _vault;
    if (_locked && vault != null) {
      return LockedScreen(
        vault: vault,
        onUnlock: _unlock,
      );
    }

    // First run: Welcome, after the lock screen and before the tabs.
    if (store.needsWelcome) {
      return const WelcomeScreen();
    }
    _maybeShowWhatsNew(store);
    if (_updatesDue && store.loaded) {
      _updatesDue = false;
      WidgetsBinding.instance.addPostFrameCallback((_) => _runUpdates());
    }

    // Only the open tab is built on the first frame; the others follow one per
    // frame (see _warmNextTab) and then stay built. A tab opened before its
    // turn is built at once.
    _built[_index] = true;
    if (_built.contains(false) && !_warmPending) {
      _warmPending = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _warmNextTab());
    }
    final pages = [
      for (var i = 0; i < _tabCount; i++)
        // A tab that is not showing runs no animations (the money bar glide
        // waits for its tab to be selected).
        TickerMode(
          enabled: i == _index,
          child: _built[i] ? _page(i) : const SizedBox.shrink(),
        ),
    ];
    final wide = MediaQuery.widthOf(context) > 900;
    final height = MediaQuery.heightOf(context);
    final theme = Theme.of(context);
    // The nav capsule's top edge, from the bottom of the screen.
    final navTop =
        MediaQuery.viewPaddingOf(context).bottom +
        DesignTokens.navBottomMargin +
        DesignTokens.navHeight;
    // Every tab draws its own large title now (Settings is a pushed route),
    // so the shell only owns the navigation chrome.

    // Back returns to the tap that led here before it leaves the app.
    return PopScope(
      canPop: _cameFrom == null,
      onPopInvokedWithResult: (didPop, _) {
        // History leaves selecting first (its own scope).
        if (!didPop && !_selection.active) _returnFromLead();
      },
      child: CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        SingleActivator(LogicalKeyboardKey.keyN): () => _shortcut(() {
          _openAdd();
        }),
        SingleActivator(LogicalKeyboardKey.slash): () => _shortcut(() {
          _go(1);
          _historySearch.focus();
        }),
        SingleActivator(LogicalKeyboardKey.bracketLeft): () => _shortcut(() {
          _go(0);
          _homeMonth.page(-1);
        }),
        SingleActivator(LogicalKeyboardKey.bracketRight): () => _shortcut(() {
          _go(0);
          _homeMonth.page(1);
        }),
        SingleActivator(LogicalKeyboardKey.digit1): () =>
            _shortcut(() => _go(0)),
        SingleActivator(LogicalKeyboardKey.digit2): () =>
            _shortcut(() => _go(1)),
        SingleActivator(LogicalKeyboardKey.digit3): () =>
            _shortcut(() => _go(2)),
        SingleActivator(LogicalKeyboardKey.digit4): () =>
            _shortcut(() => _go(3)),
        SingleActivator(LogicalKeyboardKey.escape): () {
          final nav = kRootNavigatorKey.currentState;
          if (nav != null && nav.canPop()) {
            nav.pop();
          } else {
            _selection.clear();
          }
        },
      },
      child: Focus(
        autofocus: true,
        // One shared backdrop for the frosted top bar and nav capsule, so
        // both blurs read the screen once instead of twice per frame.
        child: BackdropGroup(
          // The open tab's scrolling reaches here too, so the nav capsule
          // drops its blur while a list moves, like that tab's top bar.
          child: ScrollActivityScope(
            child: SnapshotWidget(
            controller: _pageRest,
            child: Stack(
            children: [
              // The scaffold shrinks for the keyboard so prompts stay above it.
              // The tabs keep the full height: resizing them would lay all
              // four out again on every frame of the keyboard's movement.
              KeyboardBuilder<bool>(
                select: (height) => height > 0,
                // Prompts float above the nav capsule, which is drawn over
                // the scaffold and would otherwise hide them.
                // A wide window has a bottom bar only while selecting.
                builder: (context, typing, child) => ListenableBuilder(
                  listenable: _selection,
                  child: child,
                  builder: (context, child) => SnackBarInset(
                    bottom: typing || (wide && !_selection.active)
                        ? Spacing.lg
                        : DesignTokens.navBottomMargin +
                              DesignTokens.navHeight +
                              Spacing.sm,
                    child: child!,
                  ),
                ),
                child: Scaffold(
                  // The inset above changes the theme when typing starts
                  // and ends; the tabs keep the unchanged one, so that does
                  // not rebuild them.
                  body: Theme(
                    data: theme,
                    child: OverflowBox(
                      alignment: Alignment.topCenter,
                      minHeight: height,
                      maxHeight: height,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          AnnotatedRegion<SystemUiOverlayStyle>(
                            value:
                                (Theme.of(context).brightness == Brightness.dark
                                        ? SystemUiOverlayStyle.light
                                        : SystemUiOverlayStyle.dark)
                                    .copyWith(
                                      statusBarColor: Colors.transparent,
                                      systemNavigationBarColor: AppColors.of(
                                        context,
                                      ).background,
                                    ),
                            child: SafeArea(
                              top: true,
                              bottom: false,
                              child: Row(
                                children: [
                                  if (wide)
                                    SizedBox(
                                      width: _railWidth,
                                      child: NavigationRail(
                                        extended: true,
                                        selectedIndex: _index,
                                        onDestinationSelected: _go,
                                        leading: _sidebarBrand(context),
                                        trailing: _sidebarFooter(context),
                                        destinations: [
                                          for (
                                            var i = 0;
                                            i < AppIcons.tabs.length;
                                            i++
                                          )
                                            NavigationRailDestination(
                                              icon: Icon(
                                                AppIcons.tabs[i].rest,
                                                size: Sizes.navIcon,
                                                color: colors.textSecondary,
                                              ),
                                              selectedIcon: Icon(
                                                AppIcons.tabs[i].open,
                                                size: Sizes.navIcon,
                                                color: colors.accent,
                                              ),
                                              label: Text(_railLabels[i]),
                                            ),
                                        ],
                                      ),
                                    ),
                                  Expanded(
                                    child: Column(
                                      children: [
                                        if (wide)
                                          _topBar(context, store, colors),
                                        Expanded(
                                          child: TabCarry(
                                            key: _carry,
                                            index: _index,
                                            children: pages,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          // Inside the scaffold, so the fade stays under
                          // prompts.
                          if (!wide) FloatingBottomBar.scrim(colors),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                // A wide window's bar is centred clear of the rail.
                left: wide ? _railWidth : DesignTokens.navSideMargin,
                right: wide ? 0 : DesignTokens.navSideMargin,
                bottom: navTop - DesignTokens.navHeight,
                // Once the keyboard hides it completely, stop drawing it:
                // its blur is the costliest thing on screen while typing.
                child: KeyboardBuilder<bool>(
                  select: (keyboard) => keyboard >= navTop,
                  builder: (context, covered, child) =>
                      Offstage(offstage: covered, child: child),
                  child: _bottomBar(context, wide),
                ),
              ),
            ],
            ),
            ),
          ),
        ),
      ),
    ),
    );
  }

  static const double _railWidth = 224;

  /// The floating tab bar, or History's selecting bar while entries are
  /// selected; the two fade into each other. A wide window has only the second.
  Widget _bottomBar(BuildContext context, bool wide) {
    return ListenableBuilder(
      listenable: _selection,
      builder: (context, _) {
        final Widget bar;
        if (_selection.active) {
          // One tree for both widths, so turning the device keeps its state.
          bar = Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: wide ? 480 : double.infinity,
              ),
              child: HistorySelectionBar(selection: _selection),
            ),
          );
        } else {
          bar = wide
              ? const SizedBox.shrink()
              : ListenableBuilder(
                  listenable: Listenable.merge([
                    Gestures.holdAdd,
                    Gestures.drops,
                  ]),
                  builder: (context, _) => FloatingBottomBar(
                  drops: Gestures.holdAdd.value
                      ? Gestures.drops.value
                      : const [],
                  onDrop: _openDrop,
                  page: () => _carry.currentState?.picture(),
                  rest: _dropsOut,
                  selectedIndex: _index,
                  onDestinationSelected: _go,
                  onAdd: () {
                    if (_index == 3) {
                      _loanAdd.requestAdd();
                    } else {
                      _openAdd();
                    }
                  },
                  showAdd: true,
                ),
                );
        }
        return AnimatedSwitcher(
          duration: Motion.of(context, Motion.fast),
          // The bar fading out takes no taps and is not read.
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: AnimatedBuilder(
              animation: animation,
              child: child,
              builder: (context, child) {
                final leaving = animation.status == AnimationStatus.reverse;
                return IgnorePointer(
                  ignoring: leaving,
                  child: ExcludeSemantics(excluding: leaving, child: child),
                );
              },
            ),
          ),
          child: KeyedSubtree(key: ValueKey(_selection.active), child: bar),
        );
      },
    );
  }

  /// Keyboard shortcuts must not fire while the user is typing in a field.
  void _shortcut(VoidCallback action) {
    final focus = FocusManager.instance.primaryFocus;
    if (focus?.context?.widget is EditableText) return;
    action();
  }
}
