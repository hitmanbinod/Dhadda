import 'dart:async';
import 'dart:collection' show UnmodifiableMapView;
import 'dart:convert';

import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/foundation.dart' hide Category;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'app_dates.dart';
import 'category_rules.dart';
import 'entry_batch.dart';
import 'format.dart';
import 'analytics.dart';
import 'calendar/period.dart';
import 'home_layout.dart';
import 'insight_layout.dart';
import 'insights.dart';
import 'merchants.dart';
import 'plan_math.dart';
import 'receipts.dart';
import 'data/db_recovery.dart';
import 'data/domain_store.dart';
import 'data/tracked_map.dart';
import 'data/drift_domain_store.dart';
import 'data/prefs_domain_store.dart';
import 'data/test_env.dart';
import 'sync/ask_alerts.dart';
import 'sync/pay_apps.dart';
import 'sync/auto_backup.dart';
import 'sync/capture_sort.dart' show CaptureRecord, mergeCaptures;
import 'sync/sync_v2.dart';
import 'theme/category_emoji.dart';
import 'theme/looks.dart';
import 'startup_timing.dart';
import 'version.dart';
import 'widget_bridge.dart';
import 'widgets/account_icon.dart' show singleAccountEmoji;

/// Default accent for a fresh install, a missing setting and "Erase all":
/// "Ocean", the colour Match wallpaper resolves to on the owner's phone
/// (system_accent1_600). A saved accent is never replaced by this.
const int kDefaultAccent = 0xFF28638A;

/// A copy Dhadda kept by itself: a database [file], or a backup's [json].
typedef KeptCopy = ({DateTime when, String file, String json});

/// The parts of a backup file that never sync.
typedef _PhoneOnly = ({
  List<Group> groups,
  List<GroupKind> kinds,
  List<QrCard> cards,
});

/// Local-first store. No backend, no account, no cost.
///
/// Domain data (transactions, categories, loans, projects) persists in SQLite
/// via Drift on Android/desktop and in SharedPreferences JSON on Web; small
/// settings stay in SharedPreferences everywhere (see docs/PERSISTENCE.md).
class ExpenseStore extends ChangeNotifier {
  int _revision = 0;

  /// Bumps on every change that notifies listeners (entries, categories,
  /// accounts, events, settings). Lets screens cache work derived from the
  /// store and drop it exactly when the data could have changed.
  int get revision => _revision;

  @override
  void notifyListeners() {
    _revision++;
    super.notifyListeners();
  }

  static const _kCats = 'expense_cats_v1';
  static const _kTxns = 'expense_txns_v1';
  static const _kLoans = 'expense_loans_v1';
  static const _kProjects = 'expense_projects_v1';
  static const _kMeta = 'expense_meta_v1';
  static const _kBackups = 'expense_backups_v1';

  /// Case-insensitive merchant usage (normalised name, lastUsedAt, useCount).
  /// Merchant spellings themselves live on each expense in [transactions].
  static const _kMerchants = 'expense_merchants_v1';

  /// The payment method last used for each type on this phone: a new entry
  /// opens on it. Never in a backup or on the computer.
  static const _kLastPayment = 'expense_last_payment_v1';

  /// Set to 1 once the legacy prefs domain data has been verified inside
  /// SQLite. Absent/0 keeps the legacy keys authoritative. Never deleted.
  static const _kDbMigrated = 'expense_db_migrated_v1';

  /// Set to 1 once per-record sync revisions are initialized. Revisions
  /// default to 0, so initialization writes nothing but this marker.
  static const _kSyncV2 = 'expense_sync_v2_v1';

  /// Set to 1 once ledgers are seeded and every entry/loan carries a ledger
  /// id. Together with AppDb.dbSchemaVersion 4 this makes the split a
  /// one-time, resumable migration on both SQLite and prefs/web backends.
  static const _kLedgerMigrated = 'expense_ledgers_migrated_v1';
  static const _kDefaultCats = 'expense_default_categories_v2';

  /// Set to 1 once ledger icons exist and legacy category budgets have been
  /// copied into the Personal book. Also one-time and resumable.
  static const _kLedgerAccountsMigrated = 'expense_ledger_accounts_migrated_v1';

  /// Set to 1 once ledgers carry the named `iconType`/`iconValue` fields.
  /// Old code points are translated, never dropped (see [migrateLedgerIcon]).
  static const _kLedgerIconFieldsMigrated =
      'expense_ledger_icon_fields_migrated_v1';
  static const _uuid = Uuid();

  /// Cloud change hook. Set by the sync client; called once per mutated
  /// record after a successful domain write (or settings change). Never
  /// called while applying remote rows, so sync never echoes itself.
  Future<void> Function(String table, String id, Object data, {bool deleted})?
  cloudChangeHook;

  /// True while pulled cloud rows are being applied. Suppresses the hook.
  bool cloudApplying = false;

  DomainStore? _domain;
  bool _ownsDomain = false;

  /// Per-record sync revisions, keyed "type/id" (see sync_v2 types).
  /// Absent entries mean rev 0 (pre-v2 baseline). Backed by a journalling map
  /// so the LAN host can ask which records changed without scanning them all.
  final TrackedMap<RecordMeta> _revsMap = TrackedMap<RecordMeta>();
  Map<String, RecordMeta> get _revs => _revsMap;
  set _revs(Map<String, RecordMeta> v) => _revsMap.replace(v);

  /// Deletion records, keyed "type/id". Never garbage-collected in Phase 4.
  final TrackedMap<TombEntry> _tombsMap = TrackedMap<TombEntry>();
  Map<String, TombEntry> get _tombs => _tombsMap;
  set _tombs(Map<String, TombEntry> v) => _tombsMap.replace(v);

  /// Starts or stops journalling record changes for [drainChangedRecordKeys].
  void trackRecordChanges(bool on) {
    _revsMap.tracking = on;
    _tombsMap.tracking = on;
  }

  /// 'type/id' keys written or removed (revisions or tombstones) since the
  /// last call, or null when unknown (wholesale replace, journal overflow):
  /// the caller must then look at every record.
  Set<String>? drainChangedRecordKeys() {
    final a = _revsMap.drainChanged();
    final b = _tombsMap.drainChanged();
    if (a == null || b == null) return null;
    return a..addAll(b);
  }

  bool _v2ready = false;

  /// Counts for privacy-safe diagnostics (no content exposed).
  int get tombstoneCount => _tombs.length;
  int get revisionCount => _revs.length;

  /// Test-only backend injection (unit tests have no native database).
  /// When set, [load] uses it instead of opening SQLite.
  final DomainStore? _domainOverride;

  ExpenseStore({this._domainOverride});

  List<Category> categories = [];
  List<Account> accounts = defaultAccounts();
  List<Ledger> _ledgers = defaultLedgers();
  List<Txn> transactions = [];
  List<Loan> loans = [];
  List<Project> projects = [];

  /// Expected payments, every book. See [ledgerBills].
  List<Bill> bills = [];

  /// Savings goals and the money moved into and out of them, every book.
  List<Goal> goals = [];
  List<GoalMove> goalMoves = [];

  /// Phone-local bill groups. Never part of sync or expense analytics.
  List<Group> groups = [];

  /// Empty until the owner changes the built-in types.
  List<GroupKind> _groupKinds = [];
  List<GroupKind> get groupKinds =>
      _groupKinds.isEmpty ? kDefaultGroupKinds : _groupKinds;

  /// Phone-local QR cards. Never part of expense analytics.
  List<QrCard> qrCards = [];

  /// Bank messages already dealt with, as codes. Phone-local, in backups.
  List<CaptureRecord> captures = [];

  /// Merchant suggestion data, most recently used first.
  List<Merchant> merchants = const [];

  /// Persisted setting (default Personal). Only ids present in [ledgers]
  /// are accepted; a stale id falls back to Personal on load.
  ///
  /// This is always a real ledger id — never a sentinel for "All accounts".
  String currentLedgerId = kPersonalLedgerId;

  /// True when the combined Personal + Business + custom view is active.
  /// Stored next to [currentLedgerId], which keeps naming the individual book
  /// used as the default for new entries and as the return destination.
  bool _allAccounts = false;
  bool get allAccounts => _allAccounts;

  /// Typed view of the persisted selection. No second selection is stored.
  AccountSelection get accountSelection => _allAccounts
      ? AccountSelection.all
      : AccountSelection.ledger(currentLedgerId);

  /// Name used in greetings and labels for the active view.
  String get activeAccountName =>
      _allAccounts ? 'All Accounts' : currentLedger.name;

  /// Scope component for aggregate cache keys.
  String get _scopeKey => _allAccounts ? 'all' : currentLedgerId;

  String deviceId = '';
  String deviceName = kIsWeb ? 'Browser' : 'Device';
  String relayOrigin = '';
  String currency = 'NPR';
  String themeMode = 'system'; // system | light | dark
  int accent = kDefaultAccent;

  /// True until the user picks an accent: the one that comes with [look] is
  /// used, and [accent] is only what older versions and the computer page read.
  bool accentFromTheme = true;
  AppLook look = AppLook.ledger;

  /// Black page and near-black cards in dark mode.
  bool pureBlack = false;
  AppFont font = AppFont.google;
  bool materialYou = false; // wallpaper colours (Android 12+)
  String userName = '';

  /// The display name is stored as [userName] for backwards compatibility
  /// with older backups; both names refer to the same value.
  String get displayName => userName;

  /// 'initial' | 'character' | 'emoji' | 'photo'. Legacy values ('minimal',
  /// 'classic') are mapped on load and on write.
  String avatarStyle = 'initial';

  /// Index into `kAvatarCharacters` (when style == 'character'), stored as a
  /// decimal string 0..15. Legacy ids `c1`..`c8` map to the same 0..7 indices.
  String avatarCharacterId = '$defaultAvatarCharacterIndex';

  /// New profiles start on the approved guy character (index 5).
  static const defaultAvatarCharacterIndex = 5;

  /// Number of approved canvas characters (kept here so storage has no
  /// dependency on the widget layer).
  static const avatarCharacterCount = 16;

  /// Normalises a persisted character id to a decimal index string.
  static String normalizeAvatarCharacter(String value) =>
      avatarCharacterIndex(value).toString();

  /// Resolves a decimal index, a legacy `c1`..`c8` id, or the default index.
  static int avatarCharacterIndex(String value) {
    final raw = value.trim();
    final direct = int.tryParse(raw);
    if (direct != null) {
      return direct.clamp(0, avatarCharacterCount - 1);
    }
    final legacy = int.tryParse(raw.replaceFirst(RegExp(r'^c'), ''));
    if (legacy != null) {
      return (legacy.clamp(1, avatarCharacterCount) - 1);
    }
    return defaultAvatarCharacterIndex;
  }

  /// Last non-photo style, restored when the photo is removed.
  String avatarPreviousStyle = 'initial';

  /// Single emoji (when style == 'emoji').
  String avatarEmoji = '';

  /// Rendered 512x512 PNG path (when style == 'photo').
  String avatarPhotoPath = '';

  /// Original gallery image and its framing, kept so the crop can be re-edited
  /// and so both survive a backup/import round trip.
  String avatarPhotoOriginalPath = '';
  double avatarPhotoScale = 1;
  double avatarPhotoOffsetX = 0;
  double avatarPhotoOffsetY = 0;

  /// Key into [avatarRingColors], applied to the Home header avatar ring.
  String ringColor = 'coral';

  static const avatarStyles = ['initial', 'character', 'emoji', 'photo'];

  static String normalizeAvatarStyle(String value) => switch (value) {
    'minimal' => 'initial',
    'classic' => 'character',
    _ => avatarStyles.contains(value) ? value : 'initial',
  };

  /// The twelve swatch colours offered in Account & avatar, in canvas order.
  static const avatarRingColors = <String, int>{
    'coral': 0xFFF4A091,
    'green': 0xFF8FD1A6,
    'blue': 0xFF9DB8F2,
    'gold': 0xFFE8C76A,
    'lilac': 0xFFC9A6EE,
    'teal': 0xFF7FD0D0,
    'orange': 0xFFF0B27A,
    'pink': 0xFFE88FB4,
    'grey': 0xFFA3A8B5,
    'lime': 0xFFB6D96B,
    'sky': 0xFF6FA8DC,
    'white': 0xFFFFFFFF,
  };

  /// Most-recently-used account icon keys and emoji, at most ten each.
  List<String> recentAccountIcons = [];
  List<String> recentAccountEmoji = [];

  /// Category id -> chosen emoji. Categories only store an icon code point,
  /// so the emoji lives in settings like the account icon recents.
  Map<String, String> categoryEmoji = {};

  /// Moves a chosen icon/emoji to the front of its recents list.
  void rememberAccountChoice(String type, String value) {
    if (value.isEmpty) return;
    final list = type == kAccountIconTypeEmoji
        ? recentAccountEmoji
        : recentAccountIcons;
    list.remove(value);
    list.insert(0, value);
    if (list.length > 10) list.removeRange(10, list.length);
    _saveAll();
    notifyListeners();
  }

  /// The saved choice: amounts are hidden. What leaves the screen
  /// (notifications, reminders) follows this one.
  bool get hidesAmounts => _hidesAmounts;
  bool _hidesAmounts = false;

  /// An eye is being held, see [peek].
  bool get peeking => _peeking;
  bool _peeking = false;

  /// What a page draws: dots instead of amounts.
  bool get hideBalance => _hidesAmounts && !_peeking;

  /// Exported backup files carry the receipt photos. This phone only.
  bool backupReceipts = true;

  /// First-run state. Per device: it never enters snapshots or sync. A device
  /// that already holds entries when 1.8.0 first loads is marked onboarded
  /// without seeing Welcome (see [_settleFirstRun]).
  bool onboarded = false;

  /// The app version whose "What's new" the user last saw; empty when never.
  String lastSeenVersion = '';

  /// Widget tests pump the app with an empty store and expect Home, so by
  /// default the first-run gate treats a test run as already onboarded. The
  /// first-run tests switch this on.
  @visibleForTesting
  static bool firstRunInTests = false;

  /// True on a brand-new install: nothing recorded, no entries yet.
  bool get needsWelcome => loaded && !onboarded && transactions.isEmpty;

  /// Welcome is done (Start, or a restore): never shown again, and the
  /// current version's notes count as seen.
  Future<void> completeOnboarding() async {
    if (onboarded && lastSeenVersion == currentAppVersion) return;
    onboarded = true;
    lastSeenVersion = currentAppVersion;
    await _saveAll();
    notifyListeners();
  }

  /// Records that the notes for [version] were shown or dismissed.
  Future<void> markVersionSeen([String? version]) async {
    final v = version ?? currentAppVersion;
    if (lastSeenVersion == v) return;
    lastSeenVersion = v;
    await _saveAll();
  }

  void _settleFirstRun() {
    if (onboarded) return;
    if (transactions.isNotEmpty) {
      // An existing install: upgrade silently, but What's new may still show.
      onboarded = true;
      _saveAll();
    } else if (isFlutterTest && !firstRunInTests) {
      onboarded = true;
      lastSeenVersion = currentAppVersion;
    }
  }

  List<HomeSectionSetting> homeLayout = defaultHomeLayout();

  /// Home's "By category" card draws a half ring; false draws the bar.
  bool homeRing = true;

  /// Card widths (12-column grid) chosen in the computer page's Edit Home,
  /// by web card id. The phone has no card widths; it only keeps them so the
  /// choice survives an app restart. Empty means every card is at its default.
  Map<String, int> homeSpans = {};

  /// Stores the web card widths. Unknown ids and non-positive widths are
  /// dropped, so a bad row from the web can never corrupt the saved value.
  Future<void> setHomeSpans(Map<String, int> spans) async {
    final next = {
      for (final e in spans.entries)
        if (e.key.isNotEmpty && e.value > 0) e.key: e.value,
    };
    if (mapEquals(next, homeSpans)) return;
    homeSpans = next;
    _saveAll();
  }

  /// Insights card order and visibility, persisted per device like Home's.
  List<InsightCardSetting> insightLayout = defaultInsightLayout();

  /// Card ids included in exported reports (Summary is always included).
  List<String> insightReportSections = [
    for (final card in defaultInsightLayout())
      if (card.visible &&
          card.card != InsightCard.summary &&
          card.card != InsightCard.calendar)
        card.card.id,
  ];
  String calendarSystem = 'ad'; // ad | bs - display/grouping only
  List<CategoryRule> categoryRules = [];
  String smsMode = 'manual'; // manual | auto
  List<String> smsSenders = [];

  /// When Auto was last switched on (ms); 0 = never. Auto adds nothing older.
  int smsAutoSince = 0;

  /// Numbers the owner said are, and are not, their own: digits and '*'. A
  /// bank a statement names without a number is kept by its name.
  List<String> ownAccounts = [];
  List<String> notOwnAccounts = [];

  /// Messages waiting for review after the last Auto run. Not saved.
  int get smsToCheck => _smsToCheck;
  int _smsToCheck = 0;
  set smsToCheck(int value) {
    if (value == _smsToCheck) return;
    _smsToCheck = value;
    notifyListeners();
  }

  /// Wallpaper seed (ARGB) when Material You is on and available.
  int? dynamicSeedArgb;
  // Persistent link (pair once, stay synced). Empty id = not linked.
  String linkId = '';
  String linkPin = '';
  String linkPeer = '';

  /// High-entropy link secret for the live pairing (Phase 5 closure).
  /// Empty means a legacy PIN-only pairing. Persisted with the other link
  /// fields (app-private sandbox), cleared on unpair/erase.
  String linkSecret = '';
  bool get linked => linkId.isNotEmpty && linkPin.isNotEmpty;
  // Runtime only: human-readable link state for the UI.
  String linkStatus = '';

  static const currencySymbols = {
    'NPR': 'रू',
    'INR': '₹',
    'USD': '\$',
    'EUR': '€',
    'GBP': '£',
    'AUD': 'A\$',
    'CAD': 'C\$',
    'AED': 'AED',
    'JPY': '¥',
    'CNY': '¥',
  };
  static const currencyNames = {
    'NPR': 'Nepali Rupee',
    'INR': 'Indian Rupee',
    'USD': 'US Dollar',
    'EUR': 'Euro',
    'GBP': 'British Pound',
    'AUD': 'Australian Dollar',
    'CAD': 'Canadian Dollar',
    'AED': 'UAE Dirham',
    'JPY': 'Japanese Yen',
    'CNY': 'Chinese Yuan',
  };

  String get currencySymbol => currencySymbols[currency] ?? 'रू';
  String updatedAt = DateTime.fromMillisecondsSinceEpoch(
    0,
    isUtc: true,
  ).toIso8601String();
  String lastSynced = 'never';
  bool loaded = false;

  /// Non-empty when the database file would not open. The shell gates on this
  /// and offers recovery; [loaded] stays false so no empty state is rendered
  /// as if it were the user's real data. Cleared by
  /// [retryAfterDatabaseProblem].
  String databaseProblem = '';

  /// File name of the unreadable database the user chose to set aside, empty
  /// when nothing was moved. Surfaced by the recovery screen so the copy is
  /// not a mystery on the device.
  String lastQuarantinedDb = '';

  SharedPreferences? _prefs;

  /// Test-only: opens the database file, which tests otherwise never do.
  @visibleForTesting
  Future<DriftDomainStore> Function()? debugOpenDomain;

  /// Test-only: lets go of the database file, as closing the app does.
  @visibleForTesting
  Future<void> debugCloseDomain() async => _domain?.close();

  Future<void> load() async {
    // Reopening (eraseAll, tests): close only backends we opened ourselves.
    // Injected test backends stay open across loads.
    if (_ownsDomain) {
      try {
        await _domain?.close();
      } catch (_) {}
    }
    _domain = null;
    _ownsDomain = false;
    // Cold start: open the database while settings load. Opening only takes
    // the one-time file safety copies and creates a lazy connection; nothing
    // reads or migrates data until _loadDomainFromStore, which still runs
    // after the prefs safety snapshot below.
    final open =
        debugOpenDomain ??
        (!kIsWeb && !isFlutterTest ? DriftDomainStore.open : null);
    final earlyDb = _domainOverride == null && open != null
        ? open().then<DomainStore?>(
            (d) => d,
            onError: (Object e) {
              debugPrint(
                'Dhadda: SQLite unavailable (${e.runtimeType}); '
                'prefs backend for now.',
              );
              return null;
            },
          )
        : null;
    _prefs ??= await SharedPreferences.getInstance();
    startupMark('prefs');
    final p = _prefs!;
    _readMeta(p);
    merchants = MerchantStore.decode(p.getString(_kMerchants));
    _lastPayment = {
      for (final e in _decodeMap(p.getString(_kLastPayment)).entries)
        if (e.value is String) e.key: e.value as String,
    };
    dynamicSeedArgb = null;
    if (materialYou) {
      await _refreshDynamicSeed();
      startupMark('seed');
    }
    // Safety net before either migration touches data: snapshot the legacy
    // prefs state with the app's normal backup producer. On SQLite the DB
    // file is additionally copied before the schema upgrade (db_recovery).
    if (p.getInt(_kLedgerMigrated) != 1) {
      await _backupBeforeLedgerMigration(p);
    }
    _domain =
        _domainOverride ??
        (earlyDb == null ? await _openDomain(p) : await earlyDb) ??
        PrefsDomainStore(p);
    startupMark('dbOpen');
    _ownsDomain = _domainOverride == null && _domain is DriftDomainStore;
    if (_domain is! PrefsDomainStore && p.getInt(_kDbMigrated) == 1) {
      if (!await _loadDomainFromStore()) {
        // The database exists but will not open (corrupt file, unreadable
        // page). Do not fall through to an empty UI: quarantine the file and
        // park the user on a recoverable screen. See _recoverUnreadableDb.
        return;
      }
    } else {
      _readLegacyDomain(p);
      if (_domain is! PrefsDomainStore &&
          _legacyDomainReadable(p) &&
          _domainIdsUnique()) {
        await _migrateLegacyToDb(p);
      } else if (_domain is! PrefsDomainStore) {
        // Unreadable legacy bytes: refuse to authorize an empty database.
        // Legacy keys stay untouched so a later launch can retry; this
        // session runs on the same lenient legacy state as before Phase 2.
        debugPrint(
          'Dhadda: legacy domain unreadable or has duplicate '
          'IDs; migration deferred.',
        );
        _domain = PrefsDomainStore(p);
      }
    }
    startupMark('data');
    await _loadSyncMeta();
    startupMark('syncMeta');
    await _ensureLedgers(p);
    await _ensureAccountFields(p);
    await _ensureAccountIconFields(p);
    await _ensureV2Init(p);
    await _ensureDefaultCategories(p);
    startupMark('ensure');
    _sortTxns();
    _reconcileMerchants();
    _settleFirstRun();
    startupMark('loaded');
    loaded = true;
    notifyListeners();
  }

  /// Opens SQLite, falling back to the prefs backend when unavailable (unit
  /// tests, broken native lib). The fallback never sets the marker, so a
  /// later launch retries the real database. Unit/widget tests always use
  /// prefs: drift's async machinery does not complete inside testWidgets'
  /// fake-async zone, so attempting a real open there hangs forever.
  Future<DomainStore> _openDomain(SharedPreferences p) async {
    if (!kIsWeb && !isFlutterTest) {
      try {
        return await DriftDomainStore.open();
      } catch (e) {
        debugPrint(
          'Dhadda: SQLite unavailable (${e.runtimeType}); prefs backend for now.',
        );
      }
    }
    return PrefsDomainStore(p);
  }

  /// Loads domain rows from the active backend. Returns false when the backend
  /// would not open, having already recorded the problem for the UI.
  Future<bool> _loadDomainFromStore() async {
    try {
      final d = await _domain!.loadDomain();
      categories = d.categories;
      accounts = d.accounts.isEmpty ? defaultAccounts() : d.accounts;
      _ledgers = normalizeLedgers(
        d.ledgers.isEmpty ? defaultLedgers() : d.ledgers,
      );
      transactions = d.transactions;
      loans = d.loans;
      projects = d.projects;
      bills = d.bills;
      goals = d.goals;
      goalMoves = d.goalMoves;
      groups = d.groups;
      qrCards = d.qrCards;
      captures = d.captures;
      return true;
    } catch (e) {
      await _recordDatabaseProblem(e);
      return false;
    }
  }

  /// Records that the backend would not open, so the shell can offer recovery
  /// instead of showing an empty expense tracker that is indistinguishable from
  /// deleted data. The file is deliberately left in place: retrying is the
  /// honest first try, and it is only moved aside if the user chooses to start
  /// empty.
  Future<void> _recordDatabaseProblem(Object error) async {
    debugPrint('Dhadda: database would not open (${error.runtimeType}).');
    try {
      await _domain?.close();
    } catch (_) {}
    _domain = null;
    _ownsDomain = false;
    // A failed load must never look like a successful empty load.
    loaded = false;
    databaseProblem =
        "Dhadda couldn't open the file holding your transactions.";
    notifyListeners();
  }

  /// Retries the load against the same file, for transient failures.
  Future<void> retryAfterDatabaseProblem() async {
    databaseProblem = '';
    await load();
  }

  /// Moves the unreadable file aside and starts fresh. The file is renamed,
  /// never deleted, so anything still recoverable stays on the device.
  Future<void> startEmptyAfterDatabaseProblem() async {
    databaseProblem = '';
    try {
      lastQuarantinedDb = await quarantineDatabaseFile();
    } catch (e) {
      debugPrint('Dhadda: quarantine failed (${e.runtimeType})');
    }
    await load();
  }

  /// The copies Dhadda kept on this phone by itself, newest first: database
  /// files from before an app update, and backups from before an import.
  Future<List<KeptCopy>> keptCopies() async {
    final out = <KeptCopy>[
      for (final c in await databaseCopies())
        (when: c.when, file: c.name, json: ''),
    ];
    for (final raw in backups) {
      try {
        final s = Snapshot.decode(raw);
        if (s.transactions.isEmpty && s.loans.isEmpty && s.groups.isEmpty) {
          continue;
        }
        out.add((when: s.updatedAtTime.toLocal(), file: '', json: raw));
      } catch (_) {
        // Unreadable: not offered.
      }
    }
    return out..sort((a, b) => b.when.compareTo(a.when));
  }

  /// Restores a database copy ([file], from [keptCopies]) or a backup's text
  /// ([json]) after the database would not open. The unreadable file is set
  /// aside, never deleted. If anything fails it goes back in its place and
  /// the problem stays on screen: false.
  ///
  /// [databaseProblem] is only cleared at the very end, so nothing reads,
  /// cleans up after or backs up a tracker that is half restored.
  Future<bool> restoreAfterDatabaseProblem({
    String file = '',
    String json = '',
  }) async {
    final problem = databaseProblem;
    if (problem.isEmpty) return false;
    if (file.isEmpty && !_readableBackup(json)) return false;
    final kept = backups;
    final aside = await quarantineDatabaseFile();
    var ok = false;
    try {
      if (file.isEmpty || await useDatabaseCopy(file)) {
        await load();
        // Without SQLite the store runs on settings storage, which the next
        // start does not read: what is restored there would be gone.
        ok =
            loaded &&
            _domain is! PrefsDomainStore &&
            (file.isNotEmpty || await _restoreAll(json));
      }
    } catch (e) {
      debugPrint('Dhadda: restore failed (${e.runtimeType})');
      ok = false;
    }
    // The restore put the empty tracker it filled among these.
    await _prefs?.setStringList(_kBackups, kept);
    if (ok) {
      lastQuarantinedDb = aside;
      databaseProblem = '';
    } else {
      try {
        await _domain?.close();
      } catch (_) {}
      _domain = null;
      _ownsDomain = false;
      loaded = false;
      await putDatabaseBack(aside);
      databaseProblem = problem;
    }
    notifyListeners();
    return ok;
  }

  static bool _readableBackup(String raw) {
    try {
      return switch (V2Snapshot.detectFormat(raw)) {
        1 => Snapshot.decode(raw).categories.isNotEmpty,
        2 => V2Snapshot.tryDecode(raw) != null,
        _ => false,
      };
    } catch (_) {
      return false;
    }
  }

  /// Everything in a backup, into an empty tracker.
  Future<bool> _restoreAll(String raw) async {
    final failures = saveFailures.value;
    if (V2Snapshot.detectFormat(raw) == 2) {
      await _importV2File(raw);
    } else {
      await importSnapshotString(raw, force: true);
      if (lastPersistError != null) return false;
      await _adoptCaptures(Snapshot.decode(raw).captures);
    }
    return saveFailures.value == failures;
  }

  /// Loads revision + tombstone maps from the active backend. Missing
  /// entries mean rev 0 (pre-v2 baseline) — no backfill writes needed.
  Future<void> _loadSyncMeta() async {
    final d = _domain;
    if (d == null) {
      _revs = {};
      _tombs = {};
      _v2ready = false;
      return;
    }
    try {
      _revs = await d.loadRecordMeta();
      final tombs = await d.loadTombstones();
      _tombs = {for (final t in tombs) t.key: t};
    } catch (e) {
      debugPrint(
        'Dhadda: sync metadata unreadable (${e.runtimeType}); baseline.',
      );
      _revs = {};
      _tombs = {};
    }
    _v2ready = false;
  }

  /// One-time revision initialization: deterministic (rev 0 baseline for
  /// everything pre-v2) and stable (marker-gated, never regenerated).
  Future<void> _ensureV2Init(SharedPreferences p) async {
    if (p.getInt(_kSyncV2) == 1) {
      _v2ready = true;
      return;
    }
    try {
      await p.setInt(_kSyncV2, 1);
      _v2ready = true;
    } catch (e) {
      debugPrint('Dhadda: v2 marker unwritable (${e.runtimeType}).');
      _v2ready = false;
    }
  }

  /// Once per install, for older data: Food and Bills get their longer names if
  /// they still have their first, and Education and Groceries join the list
  /// unless one of that name is there. Icons, colours, budgets and entries stay
  /// as they are, and a category deleted later does not come back.
  Future<void> _ensureDefaultCategories(SharedPreferences p) async {
    final done = p.getInt(_kDefaultCats) ?? 0;
    if (done >= 2) return;
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    final next = [...categories];
    final changed = <String>[];
    bool named(String name) =>
        next.any((c) => c.name.trim().toLowerCase() == name.toLowerCase());
    // Only a name nobody changed.
    void rename(String id, String from, String to) {
      final i = next.indexWhere((c) => c.id == id && c.name.trim() == from);
      if (i < 0 || named(to)) return;
      final c = next[i];
      next[i] = Category(
        id: c.id,
        name: to,
        icon: c.icon,
        color: c.color,
        budget: c.budget,
        type: c.type,
      );
      changed.add(c.id);
    }

    // False when it was deleted here, or there is one like it.
    bool add(Category seed, {int? at}) {
      if (_tombs.containsKey(_mkey(SyncType.cat, seed.id)) ||
          next.any((c) => c.id == seed.id) ||
          named(seed.name)) {
        return false;
      }
      final other = next.indexWhere((c) => c.id == 'other');
      next.insert(at ?? (other < 0 ? next.length : other), seed);
      changed.add(seed.id);
      return true;
    }

    if (done < 1) rename('food', 'Food', 'Food & Drinks');
    rename('bills', 'Bills', 'Bills & Utilities');
    var funGone = false;
    if (next.isNotEmpty) {
      if (done < 1) add(educationDefault());
      // Groceries takes the place of Fun. A Fun that was used or changed stays,
      // with Groceries behind it.
      final fun = next.indexWhere((c) => c.id == 'fun');
      if (add(groceriesDefault(), at: fun < 0 ? null : fun + 1) &&
          fun >= 0 &&
          _untouchedFun(next[fun])) {
        next.removeAt(fun);
        funGone = true;
      }
    }
    if (changed.isNotEmpty) {
      categories = next;
      _touch();
      final saved = await _persistDomain(before, prevUpdated, (d) async {
        // First, as in deleteCategory.
        if (funGone) await d.saveTombstone(_makeTomb(SyncType.cat, 'fun'));
        await d.saveCategories(categories);
        for (final id in changed) {
          final rm = _bumpRev(SyncType.cat, id);
          await d.saveRecordMeta(SyncType.cat, id, rm.rev, rm.by);
        }
      });
      if (!saved) return;
    }
    await p.setInt(_kDefaultCats, 2);
  }

  /// The Fun of 1.17.0 as it came, and nothing filed under it.
  bool _untouchedFun(Category c) {
    final seed = funDefault();
    return c.name == seed.name &&
        c.icon == seed.icon &&
        c.color == seed.color &&
        c.budget == 0 &&
        !_ledgers.any((l) => (l.budgets[c.id] ?? 0) > 0) &&
        !categoryEmoji.containsKey(c.id) &&
        !transactions.any((t) => t.categoryId == c.id) &&
        !bills.any((b) => b.categoryId == c.id) &&
        !categoryRules.any((r) => r.categoryId == c.id);
  }

  static String _mkey(String type, String id) => '$type/$id';

  RecordMeta _metaFor(String type, String id) =>
      _revs[_mkey(type, id)] ?? const RecordMeta(rev: 0, by: '');

  /// Bumps a record's revision for a local edit. Returns the value to
  /// persist alongside the row (same-statement atomicity on native).
  RecordMeta _bumpRev(String type, String id) {
    final cur = _metaFor(type, id);
    final next = RecordMeta(rev: cur.rev + 1, by: deviceId);
    _revs[_mkey(type, id)] = next;
    return next;
  }

  /// Records a deletion. The tombstone (not the row) is what converges.
  TombEntry _makeTomb(String type, String id) {
    final cur = _metaFor(type, id);
    final tomb = TombEntry(type: type, id: id, rev: cur.rev + 1, by: deviceId);
    _tombs[tomb.key] = tomb;
    _revs.remove(_mkey(type, id));
    return tomb;
  }

  /// Revision for a recreated id (undo-delete): outranks its tombstone,
  /// which is dropped. Falls back to a normal bump when no tombstone exists.
  RecordMeta _reviveRev(String type, String id) {
    final tomb = _tombs.remove(_mkey(type, id));
    final cur = _metaFor(type, id);
    final base = cur.rev > (tomb?.rev ?? -1) ? cur.rev : (tomb?.rev ?? -1);
    final next = RecordMeta(rev: base + 1, by: deviceId);
    _revs[_mkey(type, id)] = next;
    return next;
  }

  /// True when a legacy domain key is absent/empty (clean empty) or holds a
  /// JSON list (decodable; item-level leniency is the parser's own contract).
  /// Malformed JSON or a wrong top-level type is NOT safely migratable.
  bool _legacyKeyReadable(String? raw) {
    if (raw == null || raw.isEmpty) return true;
    try {
      return jsonDecode(raw) is List;
    } catch (_) {
      return false;
    }
  }

  bool _legacyDomainReadable(SharedPreferences p) =>
      _legacyKeyReadable(p.getString(_kCats)) &&
      _legacyKeyReadable(p.getString(_kTxns)) &&
      _legacyKeyReadable(p.getString(_kLoans)) &&
      _legacyKeyReadable(p.getString(_kProjects)) &&
      _legacyKeyReadable(p.getString(PrefsDomainStore.kBills)) &&
      _legacyKeyReadable(p.getString(PrefsDomainStore.kGoals)) &&
      _legacyKeyReadable(p.getString(PrefsDomainStore.kGoalMoves));

  /// Duplicate IDs decode into lists without complaint, but PRIMARY KEYs
  /// cannot store them without silently dropping records — so they refuse
  /// migration exactly like corrupt input. (UUID collisions are
  /// practically impossible; duplicates imply a hand-edited file.)
  bool _domainIdsUnique() {
    bool uniqueIds(Iterable<String> ids) {
      final seen = <String>{};
      for (final id in ids) {
        if (!seen.add(id)) return false;
      }
      return true;
    }

    if (!uniqueIds([for (final c in categories) c.id])) return false;
    if (!uniqueIds([for (final t in transactions) t.id])) return false;
    if (!uniqueIds([for (final l in loans) l.id])) return false;
    if (!uniqueIds([for (final p in projects) p.id])) return false;
    if (!uniqueIds([for (final b in bills) b.id])) return false;
    if (!uniqueIds([for (final g in goals) g.id])) return false;
    if (!uniqueIds([for (final m in goalMoves) m.id])) return false;
    final topupIds = <String>[];
    final repaymentIds = <String>[];
    for (final l in loans) {
      topupIds.addAll([for (final t in l.topups) t.id]);
      repaymentIds.addAll([for (final r in l.repayments) r.id]);
    }
    return uniqueIds(topupIds) && uniqueIds(repaymentIds);
  }

  /// One-time legacy -> SQLite migration. The source is the in-memory state
  /// built by [_readLegacyDomain] (first-run seeds and the fuel upgrade
  /// included), written in a single transaction and verified by summary
  /// before the marker is set. Legacy prefs keys are never deleted here. Any
  /// failure keeps this launch on the prefs backend; the intact legacy keys
  /// make the next launch retry safely.
  Future<void> _migrateLegacyToDb(SharedPreferences p) async {
    final source = DomainData(
      categories: List.of(categories),
      accounts: List.of(accounts),
      ledgers: ledgers(),
      transactions: List.of(transactions),
      loans: List.of(loans),
      projects: List.of(projects),
      bills: List.of(bills),
      goals: List.of(goals),
      goalMoves: List.of(goalMoves),
      qrCards: List.of(qrCards),
      captures: List.of(captures),
    );
    try {
      await _domain!.replaceAll(source);
      final wrote = await _domain!.loadDomain();
      if (!source.summarize().matches(wrote.summarize())) {
        throw StateError('migration verification mismatch');
      }
      await p.setInt(_kDbMigrated, 1);
    } catch (e) {
      debugPrint(
        'Dhadda: DB migration failed, staying on prefs (${e.runtimeType})',
      );
      _domain = PrefsDomainStore(p);
    }
  }

  /// Pre-migration safety snapshot taken from the legacy prefs keys, before
  /// SQLite is even opened. Uses the same producer as user-visible backups.
  Future<void> _backupBeforeLedgerMigration(SharedPreferences p) async {
    final legacy = decodeLegacyDomain(
      cats: p.getString(_kCats),
      accts: p.getString('expense_accounts_v1'),
      ledgers: p.getString(PrefsDomainStore.kLedgers),
      txns: p.getString(_kTxns),
      loans: p.getString(_kLoans),
      projects: p.getString(_kProjects),
    );
    if (legacy.categories.isEmpty &&
        legacy.transactions.isEmpty &&
        legacy.loans.isEmpty &&
        legacy.projects.isEmpty) {
      return; // first run: nothing to back up
    }
    _pushBackup(
      Snapshot(
        version: kSnapshotVersion,
        updatedAt: updatedAt,
        deviceId: deviceId,
        deviceName: deviceName,
        userName: userName,
        categories: legacy.categories,
        accounts: legacy.accounts,
        ledgers: legacy.ledgers,
        transactions: legacy.transactions,
        loans: legacy.loans,
        projects: legacy.projects,
        currentLedgerId: kPersonalLedgerId,
      ).encode(),
    );
  }

  /// One-time ledger seed + backfill for both backends. The SQLite schema
  /// upgrade does the same in SQL; this pass covers prefs/web, the legacy
  /// prefs -> DB migration and any interrupted earlier attempt. Guarded by a
  /// prefs marker, idempotent, and never drops a row.
  Future<void> _ensureLedgers(SharedPreferences p) async {
    const personal = kPersonalLedgerId;
    if (p.getInt(_kLedgerMigrated) != 1) {
      _ledgers = List<Ledger>.of(defaultLedgers());
      // Every existing entry and loan belongs to Personal after migration.
      transactions = [
        for (final t in transactions) t.copyWith(ledgerId: personal),
      ];
      loans = [for (final l in loans) l.copyWith(ledgerId: personal)];
      currentLedgerId = personal;
      final d = _domain;
      if (d != null) {
        try {
          await d.saveLedgers(_ledgers);
          // When the legacy -> SQLite migration was refused (corrupt or
          // duplicate ids), the raw prefs keys must stay byte-identical so a
          // later launch can retry. The in-memory rows already decode with
          // Personal via Txn/Loan lenient defaults; only seed the books.
          final preserveLegacyBytes =
              d is PrefsDomainStore && p.getInt(_kDbMigrated) != 1;
          if (!preserveLegacyBytes) {
            await d.saveTransactions(transactions);
            for (final l in loans) {
              await d.upsertLoan(l);
            }
          }
        } catch (e) {
          // Leave the marker unset so the next launch retries.
          debugPrint(
            'Dhadda: ledger migration persist failed (${e.runtimeType})',
          );
          return;
        }
      }
      await p.setInt(_kLedgerMigrated, 1);
      _touch();
      return;
    }
    _ledgers = normalizeLedgers(_ledgers);
    transactions = [
      for (final t in transactions)
        t.ledgerId.isEmpty ? t.copyWith(ledgerId: personal) : t,
    ];
    loans = [
      for (final l in loans)
        l.ledgerId.isEmpty ? l.copyWith(ledgerId: personal) : l,
    ];
    if (!_ledgers.any((l) => l.id == currentLedgerId)) {
      currentLedgerId = personal;
    }
  }

  /// Adds account icons and moves legacy category budgets into the Personal
  /// book once. Existing per-account choices are never overwritten.
  Future<void> _ensureAccountFields(SharedPreferences p) async {
    int defaultIcon(String id) {
      for (final builtIn in defaultLedgers()) {
        if (builtIn.id == id) return builtIn.icon;
      }
      return defaultLedgers().first.icon;
    }

    if (p.getInt(_kLedgerAccountsMigrated) != 1) {
      final legacyBudgets = <String, double>{
        for (final c in categories)
          if (c.budget > 0) c.id: c.budget,
      };
      _ledgers = [
        for (final l in _ledgers)
          l.copyWith(
            icon: l.icon == 0 ? defaultIcon(l.id) : l.icon,
            budgets: l.id == kPersonalLedgerId && l.budgets.isEmpty
                ? legacyBudgets
                : l.budgets,
          ),
      ];
      try {
        await _domain?.saveLedgers(_ledgers);
      } catch (_) {
        return; // leave the marker unset so the next launch retries
      }
      await p.setInt(_kLedgerAccountsMigrated, 1);
      _touch();
      return;
    }
    _ledgers = [
      for (final l in _ledgers)
        l.icon == 0 ? l.copyWith(icon: defaultIcon(l.id)) : l,
    ];
  }

  /// One-time backfill of `iconType` / `iconValue` on ledgers written by
  /// older builds. Built-ins get their new glyphs; custom code points and
  /// emoji choices are preserved. Resumable if persistence fails.
  Future<void> _ensureAccountIconFields(SharedPreferences p) async {
    if (p.getInt(_kLedgerIconFieldsMigrated) == 1) return;
    final next = [for (final l in _ledgers) migrateLedgerIcon(l)];
    if (_isSameList(next, _ledgers)) {
      await p.setInt(_kLedgerIconFieldsMigrated, 1);
      return;
    }
    _ledgers = next;
    try {
      await _domain?.saveLedgers(_ledgers);
    } catch (_) {
      return; // leave the marker unset so the next launch retries
    }
    await p.setInt(_kLedgerIconFieldsMigrated, 1);
    _touch();
  }

  bool _isSameList(List<Ledger> a, List<Ledger> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  Future<void> _markLedgersMigrated() async {
    await _prefs?.setInt(_kLedgerMigrated, 1);
  }

  /// Last domain-write failure, if any (null when the last write
  /// succeeded or none was attempted). Surfaced for tests/diagnostics; the
  /// import path additionally reports through its message string.
  String? lastPersistError;

  /// Goes up by one for every change that could not be saved and was taken
  /// back. The shell listens and says so, whoever asked for the change.
  final ValueNotifier<int> saveFailures = ValueNotifier(0);

  void _saveFailed(Object error) {
    lastPersistError = '$error';
    saveFailures.value++;
  }

  /// Runs every write of one change together: all of them are kept or none.
  Future<void> _atomic(DomainStore d, Future<void> Function() writes) =>
      d is DriftDomainStore ? d.atomic(writes) : writes();

  DomainData _snapshotDomain() => DomainData(
    categories: List.of(categories),
    accounts: List.of(accounts),
    ledgers: List.of(_ledgers),
    transactions: List.of(transactions),
    loans: List.of(loans),
    projects: List.of(projects),
    bills: List.of(bills),
    goals: List.of(goals),
    goalMoves: List.of(goalMoves),
    groups: List.of(groups),
    qrCards: List.of(qrCards),
    captures: List.of(captures),
  );

  void _restoreDomain(DomainData snap, String prevUpdatedAt) {
    categories = snap.categories;
    accounts = snap.accounts.isEmpty ? defaultAccounts() : snap.accounts;
    _ledgers = normalizeLedgers(
      snap.ledgers.isEmpty ? defaultLedgers() : snap.ledgers,
    );
    transactions = snap.transactions;
    loans = snap.loans;
    projects = snap.projects;
    bills = snap.bills;
    goals = snap.goals;
    goalMoves = snap.goalMoves;
    groups = snap.groups;
    qrCards = snap.qrCards;
    captures = snap.captures;
    updatedAt = prevUpdatedAt;
    _saveAll(); // re-save the restored stamp so prefs meta matches memory
  }

  /// Set when a merge replaces the in-memory lists from a wholesale apply,
  /// so the next write knows the copy it is looking at is not the one it was
  /// built against. Consumed by [_persistDomain].
  bool _mergeOverwroteMemory = false;

  /// Re-reads domain state after a merge raced a queued write. Best effort:
  /// the write itself already succeeded, so a failure here must not be
  /// reported as a failed save.
  Future<void> _rereadFromBackend(DomainStore d) async {
    try {
      final fresh = await d.loadDomain();
      categories = fresh.categories;
      _ledgers = normalizeLedgers(
        fresh.ledgers.isEmpty ? defaultLedgers() : fresh.ledgers,
      );
      transactions = fresh.transactions;
      loans = fresh.loans;
      projects = fresh.projects;
      bills = fresh.bills;
      goals = fresh.goals;
      goalMoves = fresh.goalMoves;
      groups = fresh.groups;
      qrCards = fresh.qrCards;
      captures = fresh.captures;
      _sortTxns();
      _revs = await d.loadRecordMeta();
      _tombs = {for (final t in await d.loadTombstones()) t.key: t};
      notifyListeners();
    } catch (e) {
      debugPrint('Dhadda: post-merge reread failed (${e.runtimeType})');
    }
  }

  /// Tail of the domain-write chain. Every write goes through [_serialized],
  /// so at most one writer touches the backend at a time.
  Future<void> _writeTail = Future<void>.value();

  /// Runs [op] with exclusive access to the domain backend.
  ///
  /// This exists because [_mergeAndApply] computes its merge from in-memory
  /// state and then replaces all seven tables wholesale. Dart yields at every
  /// await, so without a lock a mutator could commit a row after the merge
  /// computed but before it wrote -- and the wholesale replace, built from the
  /// older state, would delete a just-saved entry with no error anywhere.
  ///
  /// Memory mutations deliberately stay outside the lock: every mutator edits
  /// the in-memory lists *before* calling [_persistDomain], so a merge that
  /// reads memory after a write has completed also observes that mutation.
  /// Serializing compute-and-write is therefore sufficient.
  Future<T> _serialized<T>(Future<T> Function() op) async {
    final previous = _writeTail;
    final gate = Completer<void>();
    _writeTail = gate.future;
    await previous;
    try {
      return await op();
    } finally {
      gate.complete();
    }
  }

  /// Awaited write-through with revert. [before]/[prevUpdatedAt] must be
  /// captured by the caller BEFORE mutating memory. Revision/tombstone maps
  /// are snapshotted here (mutations bump them before calling). On database
  /// failure everything rolls back, the error is recorded, and listeners are
  /// notified — the UI never shows phantom-saved state. Failures are never
  /// thrown into the UI and never only logged. Returns false when the
  /// operation failed and was reverted, true on success (or when no
  /// database backend exists).
  /// Queues one cloud row per record whose JSON changed, plus tombstones for
  /// removals. Called only on the success path of a domain write.
  Future<void> _queueCloudDiff(DomainData before) async {
    final hook = cloudChangeHook;
    if (hook == null || cloudApplying) return;
    Future<void> diff<T>(
      String table,
      List<T> oldList,
      List<T> newList,
      String Function(T) idOf,
      Map<String, dynamic> Function(T) jsonOf,
    ) async {
      final oldById = {for (final x in oldList) idOf(x): x};
      final newById = {for (final x in newList) idOf(x): x};
      for (final id in newById.keys) {
        final old = oldById[id];
        final next = jsonOf(newById[id] as T);
        if (old == null || _jsonOfT(old, jsonOf) != next) {
          await hook(table, id, next);
        }
      }
      for (final id in oldById.keys) {
        if (!newById.containsKey(id)) await hook(table, id, {}, deleted: true);
      }
    }

    await diff(
      'categories',
      before.categories,
      categories,
      (x) => x.id,
      (x) => x.toJson(),
    );
    await diff(
      'accounts',
      before.accounts,
      accounts,
      (x) => x.id,
      (x) => x.toJson(),
    );
    await diff(
      'ledgers',
      before.ledgers,
      _ledgers,
      (x) => x.id,
      (x) => x.toJson(),
    );
    await diff(
      'entries',
      before.transactions,
      transactions,
      (x) => x.id,
      (x) => x.toJson(),
    );
    await diff('people', before.loans, loans, (x) => x.id, (x) => x.toJson());
    await diff(
      'events',
      before.projects,
      projects,
      (x) => x.id,
      (x) => x.toJson(),
    );
  }

  Map<String, dynamic> _jsonOfT<T>(
    T value,
    Map<String, dynamic> Function(T) jsonOf,
  ) => jsonOf(value);

  Future<bool> _persistDomain(
    DomainData before,
    String prevUpdatedAt,
    Future<void> Function(DomainStore) op,
  ) async {
    final d = _domain;
    if (d == null) return true;
    final prevRevs = Map.of(_revs);
    final prevTombs = Map.of(_tombs);
    try {
      await _serialized(() async {
        await _atomic(d, () => op(d));
        // A merge that applied while this mutator waited for the lock has
        // already replaced the in-memory lists with its own (older) copy.
        // This write is the later one, so re-read rather than trust it --
        // otherwise the entry just saved stays missing from the UI until the
        // next cold start.
        if (_mergeOverwroteMemory) {
          _mergeOverwroteMemory = false;
          await _rereadFromBackend(d);
        }
      });
      lastPersistError = null;
      await _queueCloudDiff(before);
      return true;
    } catch (e) {
      _restoreDomain(before, prevUpdatedAt);
      _revs
        ..clear()
        ..addAll(prevRevs);
      _tombs
        ..clear()
        ..addAll(prevTombs);
      _saveFailed(e);
      debugPrint('Dhadda: domain persist failed, reverted (${e.runtimeType})');
      notifyListeners();
      return false;
    }
  }

  void _readMeta(SharedPreferences p) {
    final meta = _decodeMap(p.getString(_kMeta));
    deviceId = '${meta['deviceId'] ?? ''}';
    if (deviceId.isEmpty) deviceId = _uuid.v4();
    final savedName = '${meta['deviceName'] ?? ''}';
    if (savedName.isNotEmpty) deviceName = savedName;
    relayOrigin = '${meta['relayOrigin'] ?? ''}';
    linkId = '${meta['linkId'] ?? ''}';
    linkPin = '${meta['linkPin'] ?? ''}';
    linkPeer = '${meta['linkPeer'] ?? ''}';
    linkSecret = '${meta['linkSecret'] ?? ''}';
    final cur = '${meta['currency'] ?? 'NPR'}';
    currency = currencySymbols.containsKey(cur) ? cur : 'NPR';
    setDisplaySymbol(currencySymbol);
    final tm = '${meta['themeMode'] ?? 'system'}';
    themeMode = (tm == 'light' || tm == 'dark') ? tm : 'system';
    final ac = meta['accent'];
    accent = ac is int ? ac : kDefaultAccent;
    // Older versions always saved an accent, picked or not. Any but their
    // default was picked; the default itself cannot be told from untouched,
    // so it follows the theme.
    accentFromTheme = switch (meta['accentSource']) {
      'theme' => true,
      'own' => false,
      _ => accent == kDefaultAccent,
    };
    look = AppLook.fromId(meta['look']);
    pureBlack = meta['pureBlack'] == true;
    font = AppFont.fromId(meta['font']);
    materialYou = meta['materialYou'] == true;
    userName = '${meta['userName'] ?? ''}';
    avatarStyle = normalizeAvatarStyle('${meta['avatar_style_v1'] ?? ''}');
    avatarPreviousStyle = normalizeAvatarStyle(
      '${meta['avatar_previous_style_v1'] ?? 'initial'}',
    );
    avatarCharacterId = normalizeAvatarCharacter(
      '${meta['avatar_character_v1'] ?? defaultAvatarCharacterIndex}',
    );
    avatarEmoji = '${meta['avatar_emoji_v1'] ?? ''}';
    avatarPhotoPath = '${meta['avatar_photo_v1'] ?? ''}';
    avatarPhotoOriginalPath = '${meta['avatar_photo_original_v1'] ?? ''}';
    avatarPhotoScale = meta['avatar_photo_scale_v1'] is num
        ? (meta['avatar_photo_scale_v1'] as num).toDouble()
        : 1;
    avatarPhotoOffsetX = meta['avatar_photo_x_v1'] is num
        ? (meta['avatar_photo_x_v1'] as num).toDouble()
        : 0;
    avatarPhotoOffsetY = meta['avatar_photo_y_v1'] is num
        ? (meta['avatar_photo_y_v1'] as num).toDouble()
        : 0;
    final ring = '${meta['avatar_ring_v1'] ?? 'coral'}';
    ringColor = avatarRingColors.containsKey(ring) ? ring : 'coral';
    recentAccountIcons = _decodeStringList(meta['account_recent_icons_v1']);
    recentAccountEmoji = _decodeStringList(meta['account_recent_emoji_v1']);
    _hidesAmounts = meta['hideBalance'] == true;
    backupReceipts = meta['backup_receipts_v1'] != false;
    onboarded = meta['onboarded'] == true;
    lastSeenVersion = '${meta['lastSeenVersion'] ?? ''}';
    insightLayout = decodeInsightLayout(meta['insight_layout_v1'] as String?);
    final savedReportSections = _decodeStringList(
      meta['insight_report_sections_v1'],
    );
    if (savedReportSections.isNotEmpty) {
      insightReportSections = savedReportSections;
    }
    calendarSystem = meta['calendarSystem'] == 'bs' ? 'bs' : 'ad';
    setAppCalendar(calendarSystem);
    categoryRules = decodeCategoryRules(
      meta['category_rules_v1'] is String
          ? meta['category_rules_v1'] as String
          : null,
    );
    _groupKinds = decodeGroupKinds(meta['group_kinds_v1']);
    categoryEmoji = {};
    if (meta['category_emoji_v1'] is String) {
      try {
        final decoded = jsonDecode(meta['category_emoji_v1'] as String);
        if (decoded is Map) {
          categoryEmoji = {
            for (final entry in decoded.entries)
              if (entry.value is String && (entry.value as String).isNotEmpty)
                '${entry.key}': entry.value as String,
          };
        }
      } catch (_) {
        // Ignore a corrupt settings blob; icons stay unchanged.
      }
    }
    CategoryEmoji.values
      ..clear()
      ..addAll(categoryEmoji);
    homeSpans = {};
    if (meta['home_spans_v1'] is String) {
      try {
        final decoded = jsonDecode(meta['home_spans_v1'] as String);
        if (decoded is Map) {
          homeSpans = {
            for (final entry in decoded.entries)
              if (entry.value is int && (entry.value as int) > 0)
                '${entry.key}': entry.value as int,
          };
        }
      } catch (_) {
        // A corrupt blob means "no choices": every card at its default width.
      }
    }
    homeLayout = decodeHomeLayout(
      meta['home_layout_v1'] is String
          ? meta['home_layout_v1'] as String
          : null,
    );
    // The bar used to be the default and was saved even when nobody chose it.
    // Until this install has saved once under the new default, it is a ring.
    homeRing =
        meta['home_ring_v1'] != true || meta['home_chart_v1'] != 'bar';
    // Before each card had its own say, one switch stacked them all.
    if (meta['home_stack_v1'] == true && homeStackOf(homeLayout).isEmpty) {
      homeLayout = withHomeStack(homeLayout, [
        for (final s in homeLayout)
          if (s.visible && s.section.stacks) s.section,
      ]);
    }
    reviewNotify = meta['review_notify_v1'] == true;
    reviewDismissed = '${meta['review_dismissed_v1'] ?? ''}';
    // Events used to default off. Existing installs get one migration to the
    // new default so tagged events (all of them, not just one) show on Home;
    // after that, any explicit Edit Home choice is kept as stored.
    // An install with no saved Home has nothing to migrate.
    if (meta['home_layout_v1'] is String && meta['home_events_v1'] != true) {
      homeLayout = [
        for (final s in homeLayout)
          s.section == HomeSection.events
              ? const HomeSectionSetting(
                  section: HomeSection.events,
                  visible: true,
                )
              : s,
      ];
    }
    smsMode = '${meta['smsMode'] ?? 'manual'}' == 'auto' ? 'auto' : 'manual';
    final senders = meta['smsSenders'];
    smsSenders = senders is List
        ? senders
              .whereType<String>()
              .map((s) => s.trim())
              .where((s) => s.length >= 2)
              .toSet()
              .toList()
        : [];
    smsAutoSince = meta['smsAutoSince'] is int
        ? meta['smsAutoSince'] as int
        : 0;
    ownAccounts = _decodeStringList(meta['ownAccounts']);
    notOwnAccounts = _decodeStringList(meta['notOwnAccounts']);
    currentLedgerId = '${meta['currentLedgerId'] ?? kPersonalLedgerId}';
    if (currentLedgerId.isEmpty) currentLedgerId = kPersonalLedgerId;
    // Absent on older installs: individual-book selection stays the default.
    _allAccounts = meta['all_accounts_v1'] == true;
    final savedUpdated = '${meta['updatedAt'] ?? ''}';
    if (savedUpdated.isNotEmpty) updatedAt = savedUpdated;
    lastSynced = '${meta['lastSynced'] ?? 'never'}';
  }

  /// Today's effective legacy state: the four domain keys decoded leniently,
  /// plus first-run seeding and the fuel upgrade. Unchanged Phase 0/1
  /// behavior; doubles as migration input on native platforms.
  void _readLegacyDomain(SharedPreferences p) {
    categories = _decodeList(p.getString(_kCats), Category.fromJson);
    final savedAccounts = p.getString('expense_accounts_v1');
    accounts = savedAccounts == null
        ? defaultAccounts()
        : _decodeList(savedAccounts, Account.fromJson);
    if (accounts.isEmpty) accounts = defaultAccounts();
    _ledgers = normalizeLedgers(
      _decodeList(p.getString(PrefsDomainStore.kLedgers), Ledger.fromJson),
    );
    transactions = _decodeList(p.getString(_kTxns), Txn.fromJson);
    loans = _decodeList(p.getString(_kLoans), Loan.fromJson);
    projects = _decodeList(p.getString(_kProjects), Project.fromJson);
    bills = _decodeList(p.getString(PrefsDomainStore.kBills), Bill.fromJson);
    goals = _decodeList(p.getString(PrefsDomainStore.kGoals), Goal.fromJson);
    goalMoves = _decodeList(
      p.getString(PrefsDomainStore.kGoalMoves),
      GoalMove.fromJson,
    );
    captures = mergeCaptures(
      _decodeList(
        p.getString(PrefsDomainStore.kCaptures),
        CaptureRecord.fromJson,
      ),
    );
    if (p.getString(_kCats) == null) {
      // First run: seed defaults.
      categories = defaultCategories();
      _touch();
    }
    if (categories.isNotEmpty && categories.every((c) => c.id != 'fuel')) {
      // One-time upgrade: Fuel did not exist in earlier versions.
      // It goes before Other so Other stays last.
      final at = categories.indexWhere((c) => c.id == 'other');
      if (at < 0) {
        categories.add(fuelDefault());
      } else {
        categories.insert(at, fuelDefault());
      }
      _touch();
    }
  }

  // ---------- persistence ----------

  List<T> _decodeList<T>(
    String? raw,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    if (raw == null || raw.isEmpty) return <T>[];
    try {
      final v = jsonDecode(raw);
      if (v is! List) return <T>[];
      return v.whereType<Map<String, dynamic>>().map(fromJson).toList();
    } catch (_) {
      return <T>[];
    }
  }

  List<String> _decodeStringList(Object? raw) {
    if (raw is List) return raw.map((v) => '$v').toList();
    if (raw is String && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) return decoded.map((v) => '$v').toList();
      } catch (_) {}
    }
    return <String>[];
  }

  Map<String, dynamic> _decodeMap(String? raw) {
    if (raw == null || raw.isEmpty) return {};
    try {
      final v = jsonDecode(raw);
      return v is Map<String, dynamic> ? v : {};
    } catch (_) {
      return {};
    }
  }

  void _touch() {
    updatedAt = DateTime.now().toUtc().toIso8601String();
    _saveAll();
  }

  /// Saves prefs-side state only (device/link/settings/sync stamps).
  /// Domain collections persist through [_domain]; backups stay separate.
  Future<void> _saveAll() async {
    final p = _prefs;
    if (p == null) return;
    await p.setString(
      _kMeta,
      jsonEncode({
        'deviceId': deviceId,
        'deviceName': deviceName,
        'updatedAt': updatedAt,
        'lastSynced': lastSynced,
        'relayOrigin': relayOrigin,
        'currency': currency,
        'themeMode': themeMode,
        'accent': accent,
        'accentSource': accentFromTheme ? 'theme' : 'own',
        'look': look.id,
        'pureBlack': pureBlack,
        'font': font.id,
        'materialYou': materialYou,
        'userName': userName,
        'avatar_style_v1': avatarStyle,
        'avatar_previous_style_v1': avatarPreviousStyle,
        'avatar_character_v1': avatarCharacterId,
        'avatar_emoji_v1': avatarEmoji,
        'avatar_photo_v1': avatarPhotoPath,
        'avatar_photo_original_v1': avatarPhotoOriginalPath,
        'avatar_photo_scale_v1': avatarPhotoScale,
        'avatar_photo_x_v1': avatarPhotoOffsetX,
        'avatar_photo_y_v1': avatarPhotoOffsetY,
        'avatar_ring_v1': ringColor,
        'account_recent_icons_v1': recentAccountIcons,
        'account_recent_emoji_v1': recentAccountEmoji,
        'hideBalance': _hidesAmounts,
        'onboarded': onboarded,
        'lastSeenVersion': lastSeenVersion,
        'calendarSystem': calendarSystem,
        'category_rules_v1': encodeCategoryRules(categoryRules),
        'category_emoji_v1': jsonEncode(categoryEmoji),
        if (_groupKinds.isNotEmpty)
          'group_kinds_v1': jsonEncode([
            for (final k in _groupKinds) k.toJson(),
          ]),
        'home_layout_v1': encodeHomeLayout(homeLayout),
        'home_chart_v1': homeChart,
        'home_ring_v1': true,
        'review_notify_v1': reviewNotify,
        'review_dismissed_v1': reviewDismissed,
        'home_spans_v1': jsonEncode(homeSpans),
        'insight_layout_v1': encodeInsightLayout(insightLayout),
        'insight_report_sections_v1': insightReportSections,
        'home_events_v1': true,
        'smsMode': smsMode,
        'smsSenders': smsSenders,
        'smsAutoSince': smsAutoSince,
        'ownAccounts': ownAccounts,
        'notOwnAccounts': notOwnAccounts,
        'currentLedgerId': currentLedgerId,
        'all_accounts_v1': _allAccounts,
        'backup_receipts_v1': backupReceipts,
        'linkId': linkId,
        'linkPin': linkPin,
        'linkPeer': linkPeer,
        'linkSecret': linkSecret,
      }),
    );
  }

  void _pushBackup(String snapshotJson) {
    final p = _prefs;
    if (p == null) return;
    final list = List<String>.from(p.getStringList(_kBackups) ?? []);
    list.insert(0, snapshotJson);
    while (list.length > 5) {
      list.removeLast();
    }
    p.setStringList(_kBackups, list);
  }

  List<String> get backups =>
      List<String>.from(_prefs?.getStringList(_kBackups) ?? []);

  void noteSynced() {
    lastSynced = DateTime.now().toUtc().toIso8601String();
    _saveAll();
    notifyListeners();
  }

  /// Remembers where the LAN relay lives (learned from a scanned code),
  /// so this device can offer codes too.
  Future<void> setRelayOrigin(String v) async {
    relayOrigin = v;
    _saveAll();
    notifyListeners();
  }

  /// Saves a pairing. From now on the engine keeps this device synced.
  /// [secret] is the high-entropy link credential (empty for legacy
  /// PIN-only pairings); it is stored with the pairing and cleared with it.
  Future<void> setLink({
    required String id,
    required String pin,
    required String peer,
    String secret = '',
  }) async {
    linkId = id;
    linkPin = pin;
    linkPeer = peer;
    linkSecret = secret;
    linkStatus = 'Linked with $peer.';
    _saveAll();
    notifyListeners();
  }

  /// Forgets a pairing (data stays, auto-sync stops). The link secret is
  /// revoked here: a stopped pairing's credential never lingers.
  Future<void> clearLink([String why = '']) async {
    linkId = '';
    linkPin = '';
    linkPeer = '';
    linkSecret = '';
    linkStatus = why;
    _saveAll();
    notifyListeners();
  }

  void setLinkStatus(String s) {
    linkStatus = s;
    notifyListeners();
  }

  /// Switches display currency everywhere (amounts are stored raw).
  Future<void> setCurrency(String v) async {
    if (!currencySymbols.containsKey(v)) return;
    currency = v;
    setDisplaySymbol(currencySymbol);
    _saveAll();
    await cloudChangeHook?.call('settings', 'currency', {'value': v});
    notifyListeners();
  }

  static const accentChoices = [
    kDefaultAccent, // Ocean (the owner's wallpaper colour)
    0xFF009688, // teal
    0xFF1565C0, // blue
    0xFF2E7D32, // green
    0xFFEF6C00, // orange
    0xFF6A1B9A, // purple
    0xFFC2185B, // pink
    0xFFC62828, // red
    0xFF455A64, // slate
    0xFFFFA000, // amber
    0xFF795548, // brown
    0xFF827717, // lime
    0xFF3949AB, // indigo
    0xFFB9784F, // copper
    0xFF98715B, // coffee
    0xFF789B91, // euca
  ];

  static const accentNames = {
    kDefaultAccent: 'Ocean',
    0xFF009688: 'Teal',
    0xFF1565C0: 'Blue',
    0xFF2E7D32: 'Green',
    0xFFEF6C00: 'Orange',
    0xFF6A1B9A: 'Purple',
    0xFFC2185B: 'Pink',
    0xFFC62828: 'Red',
    0xFF455A64: 'Slate',
    0xFFFFA000: 'Amber',
    0xFF795548: 'Brown',
    0xFF827717: 'Lime',
    0xFF3949AB: 'Indigo',
    0xFFB9784F: 'Copper',
    0xFF98715B: 'Coffee',
    0xFF789B91: 'Euca',
  };

  static String accentName(int v) => accentNames[v] ?? 'Custom';

  Future<void> setThemeMode(String v) async {
    if (v != 'light' && v != 'dark') v = 'system';
    themeMode = v;
    _saveAll();
    notifyListeners();
  }

  /// The accent in use: the wallpaper's, the user's own, or null for the one
  /// that comes with the theme.
  int? get accentSeed => materialYou && dynamicSeedArgb != null
      ? dynamicSeedArgb
      : accentFromTheme
      ? null
      : accent;

  Future<void> setAccent(int v) async {
    accent = v;
    accentFromTheme = false;
    // A picked colour is the one to show: the wallpaper's would hide it.
    materialYou = false;
    dynamicSeedArgb = null;
    _saveAll();
    notifyListeners();
  }

  Future<void> setAccentFromTheme() async {
    accent = kDefaultAccent;
    accentFromTheme = true;
    materialYou = false;
    dynamicSeedArgb = null;
    _saveAll();
    notifyListeners();
  }

  Future<void> setLook(AppLook v) async {
    look = v;
    _saveAll();
    notifyListeners();
  }

  Future<void> setPureBlack(bool v) async {
    pureBlack = v;
    _saveAll();
    notifyListeners();
  }

  Future<void> setFont(AppFont v) async {
    font = v;
    _saveAll();
    notifyListeners();
  }

  /// How the app looks, as a backup carries it.
  Map<String, dynamic> get _appearance => {
    'themeMode': themeMode,
    'look': look.id,
    'pureBlack': pureBlack,
    'font': font.id,
    'accent': accent,
    'accentSource': accentFromTheme ? 'theme' : 'own',
    'materialYou': materialYou,
  };

  /// Takes the look of a backup the user chose to restore. Backups made
  /// before it was carried have none and leave everything as it is; a value
  /// this version does not know is skipped.
  Future<void> _applyAppearance(Map<String, dynamic> from) async {
    if (from.isEmpty) return;
    final mode = from['themeMode'];
    if (const ['system', 'light', 'dark'].contains(mode)) themeMode = '$mode';
    if (from['look'] is String) look = AppLook.fromId(from['look']);
    if (from['pureBlack'] is bool) pureBlack = from['pureBlack'] as bool;
    if (from['font'] is String) font = AppFont.fromId(from['font']);
    if (from['accent'] is int) accent = from['accent'] as int;
    if (from['accentSource'] is String) {
      accentFromTheme = from['accentSource'] == 'theme';
    }
    if (from['materialYou'] is bool) {
      materialYou = from['materialYou'] as bool;
      dynamicSeedArgb = null;
      if (materialYou) await _refreshDynamicSeed();
    }
    _saveAll();
    notifyListeners();
  }

  Future<void> setMaterialYou(bool v) async {
    materialYou = v;
    dynamicSeedArgb = null;
    if (v) await _refreshDynamicSeed();
    _saveAll();
    notifyListeners();
  }

  Future<void> setUserName(String v) async {
    userName = v.trim();
    _saveAll();
    await cloudChangeHook?.call('settings', 'userName', {'value': userName});
    notifyListeners();
  }

  /// Backwards-compatible setter; legacy values map to the new four styles.
  Future<void> setAvatarStyle(String v) async {
    final normalized = normalizeAvatarStyle(v);
    if (avatarStyle == normalized) return;
    avatarStyle = normalized;
    _saveAll();
    await cloudChangeHook?.call('settings', 'avatarStyle', {
      'value': avatarStyle,
    });
    notifyListeners();
  }

  /// Persists every profile/avatar field in one write and announces the ones
  /// that travel with backups and Link-to-PC sync.
  Future<void> saveProfile({
    required String name,
    required String style,
    required String characterId,
    required String emoji,
    required String photoPath,
    required String ring,
    String? originalPath,
    double? photoScale,
    double? photoOffsetX,
    double? photoOffsetY,
    String? previousStyle,
  }) async {
    userName = name.trim();
    if (previousStyle != null) {
      avatarPreviousStyle = normalizeAvatarStyle(previousStyle);
    }
    avatarStyle = normalizeAvatarStyle(style);
    avatarCharacterId = normalizeAvatarCharacter(characterId);
    avatarEmoji = emoji;
    avatarPhotoPath = photoPath;
    if (originalPath != null) avatarPhotoOriginalPath = originalPath;
    if (photoScale != null) avatarPhotoScale = photoScale;
    if (photoOffsetX != null) avatarPhotoOffsetX = photoOffsetX;
    if (photoOffsetY != null) avatarPhotoOffsetY = photoOffsetY;
    ringColor = avatarRingColors.containsKey(ring) ? ring : 'coral';
    _saveAll();
    await cloudChangeHook?.call('settings', 'userName', {'value': userName});
    await cloudChangeHook?.call('settings', 'avatar', {
      'value': avatarSettingsValue(),
    });
    notifyListeners();
  }

  /// The profile photo came back from a backup, at [path]. Only the finished
  /// picture travels, so it is also what the editor starts from.
  void adoptProfilePhoto(String path) {
    avatarPhotoPath = path;
    avatarPhotoOriginalPath = path;
    avatarPhotoScale = 1;
    avatarPhotoOffsetX = 0;
    avatarPhotoOffsetY = 0;
    _saveAll();
    notifyListeners();
  }

  /// The avatar settings value used by the file backup and LAN payloads.
  Map<String, String> avatarSettingsValue() => {
    'displayName': userName,
    'avatarStyle': avatarStyle,
    'avatarPreviousStyle': avatarPreviousStyle,
    'avatarCharacterId': avatarCharacterId,
    'avatarEmoji': avatarEmoji,
    'avatarPhotoPath': avatarPhotoPath,
    'avatarPhotoOriginalPath': avatarPhotoOriginalPath,
    'avatarPhotoScale': '$avatarPhotoScale',
    'avatarPhotoOffsetX': '$avatarPhotoOffsetX',
    'avatarPhotoOffsetY': '$avatarPhotoOffsetY',
    'ringColor': ringColor,
    'recentAccountIcons': jsonEncode(recentAccountIcons),
    'recentAccountEmoji': jsonEncode(recentAccountEmoji),
  };

  /// Applies an avatar settings map coming from a peer or a backup.
  Future<void> applyAvatarSettings(Map<String, dynamic> value) async {
    final name = value['displayName'];
    if (name is String && name.isNotEmpty) userName = name;
    final style = value['avatarStyle'];
    if (style is String) avatarStyle = normalizeAvatarStyle(style);
    final previous = value['avatarPreviousStyle'];
    if (previous is String) {
      avatarPreviousStyle = normalizeAvatarStyle(previous);
    }
    final character = value['avatarCharacterId'];
    if (character is String) {
      avatarCharacterId = normalizeAvatarCharacter(character);
    }
    final emoji = value['avatarEmoji'];
    if (emoji is String) avatarEmoji = emoji;
    final photo = value['avatarPhotoPath'];
    if (photo is String) avatarPhotoPath = photo;
    final original = value['avatarPhotoOriginalPath'];
    if (original is String) avatarPhotoOriginalPath = original;
    final scale = value['avatarPhotoScale'];
    if (scale is num) {
      avatarPhotoScale = scale.toDouble();
    } else if (scale is String) {
      avatarPhotoScale = double.tryParse(scale) ?? avatarPhotoScale;
    }
    final offsetX = value['avatarPhotoOffsetX'];
    if (offsetX is num) {
      avatarPhotoOffsetX = offsetX.toDouble();
    } else if (offsetX is String) {
      avatarPhotoOffsetX = double.tryParse(offsetX) ?? avatarPhotoOffsetX;
    }
    final offsetY = value['avatarPhotoOffsetY'];
    if (offsetY is num) {
      avatarPhotoOffsetY = offsetY.toDouble();
    } else if (offsetY is String) {
      avatarPhotoOffsetY = double.tryParse(offsetY) ?? avatarPhotoOffsetY;
    }
    final ring = value['ringColor'];
    if (ring is String && avatarRingColors.containsKey(ring)) ringColor = ring;
    final recentIcons = value['recentAccountIcons'];
    if (recentIcons != null) {
      recentAccountIcons = _decodeStringList(recentIcons);
    }
    final recentEmoji = value['recentAccountEmoji'];
    if (recentEmoji != null) {
      recentAccountEmoji = _decodeStringList(recentEmoji);
    }
    _saveAll();
    notifyListeners();
  }

  /// Shows hidden amounts while an eye is held. Nothing is saved.
  void peek(bool on) {
    if (_peeking == on || (on && !_hidesAmounts)) return;
    _peeking = on;
    notifyListeners();
  }

  /// Masks Home amounts. The eye on Home and the Settings switch call this;
  /// the pref is per-device and never enters snapshots. Home-screen widgets
  /// read the same pref, so repaint them once the write has landed.
  Future<void> setHideBalance(bool v) async {
    if (_hidesAmounts == v) return;
    _hidesAmounts = v;
    notifyListeners();
    // A pending bill reminder carries the amount in its body.
    _billsChanged();
    await _saveAll();
    // Best-effort repaint. Never block the caller (or the test binding's
    // message loop) on a platform channel: the widget also refresh on resume.
    unawaited(WidgetBridge.refresh());
  }

  /// Switches the display/grouping calendar. Stored dates never change.
  Future<void> setCalendarSystem(String value) async {
    if (value != 'ad' && value != 'bs') return;
    if (calendarSystem == value) return;
    calendarSystem = value;
    setAppCalendar(value);
    _saveAll();
    // The monthly review reminder is set for a month of this calendar.
    _billsChanged();
    await cloudChangeHook?.call('settings', 'calendarSystem', {'value': value});
    notifyListeners();
  }

  /// Remind on the first of a month that the last one can be reviewed. Per
  /// device, off by default.
  bool reviewNotify = false;

  /// The first day ('yyyy-mm-dd') of the month whose Home review card was
  /// closed. Per device.
  String reviewDismissed = '';

  Future<void> setReviewNotify(bool v) async {
    if (reviewNotify == v) return;
    reviewNotify = v;
    notifyListeners();
    _billsChanged();
    await _saveAll();
  }

  Future<void> dismissReview(String month) async {
    if (reviewDismissed == month) return;
    reviewDismissed = month;
    notifyListeners();
    await _saveAll();
  }

  void _commitRules(List<CategoryRule> rules) {
    categoryRules = rules;
    _saveAll();
    notifyListeners();
  }

  Future<void> addCategoryRule({
    required String text,
    required String categoryId,
    String type = 'any',
  }) async {
    final clean = normalizeRuleText(text);
    if (clean.length < 2) return;
    final ruleType = CategoryRuleType.values.firstWhere(
      (t) => t.name == type,
      orElse: () => CategoryRuleType.any,
    );
    if (categoryRules.any(
      (r) =>
          normalizeRuleText(r.text) == clean &&
          r.categoryId == categoryId &&
          r.type == ruleType,
    )) {
      return;
    }
    _commitRules([
      ...categoryRules,
      CategoryRule(
        id: const Uuid().v4(),
        text: clean,
        categoryId: categoryId,
        type: ruleType,
      ),
    ]);
  }

  Future<void> updateCategoryRule(String id, CategoryRule rule) async {
    _commitRules([
      for (final r in categoryRules)
        if (r.id == id) rule else r,
    ]);
  }

  /// Replaces the whole rule list (the computer's Auto-category rules page
  /// sends it ordered); the caller has cleaned it with
  /// [sanitizeCategoryRules].
  Future<void> setCategoryRules(List<CategoryRule> rules) async {
    if (listEquals(rules, categoryRules)) return;
    _commitRules(rules);
  }

  Future<void> deleteCategoryRule(String id) async {
    _commitRules([
      for (final r in categoryRules)
        if (r.id != id) r,
    ]);
  }

  Future<void> reorderCategoryRule(int oldIndex, int newIndex) async {
    _commitRules(moveCategoryRule(categoryRules, oldIndex, newIndex));
  }

  /// First enabled matching rule, or null. Rules are per-device and never
  /// applied retroactively to stored entries.
  CategoryRule? categoryRuleFor(String note, String type) => matchCategoryRule(
    categoryRules,
    note: note,
    type: type,
    validCategoryIds: {for (final c in categories) c.id},
  );

  /// Applies a Home section order/visibility list immediately. Balance stays
  /// pinned first and unknown sections are added hidden by [normalizeHomeLayout].
  Future<void> setHomeLayout(List<HomeSectionSetting> layout) async {
    final next = normalizeHomeLayout(layout);
    homeLayout = next;
    _saveAll();
    await cloudChangeHook?.call('settings', 'homeLayout', {
      'value': encodeHomeLayout(next),
    });
    notifyListeners();
  }

  Future<void> resetHomeLayout() => setHomeLayout(defaultHomeLayout());

  /// [homeRing] as it is stored and sent: "ring" or "bar".
  String get homeChart => homeRing ? 'ring' : 'bar';

  Future<void> setHomeRing(bool ring) async {
    homeRing = ring;
    _saveAll();
    await cloudChangeHook?.call('settings', 'homeChart', {'value': homeChart});
    notifyListeners();
  }

  /// Applies an Insights card order/visibility list immediately.
  Future<void> setInsightLayout(List<InsightCardSetting> layout) async {
    insightLayout = normalizeInsightLayout(layout);
    _saveAll();
    notifyListeners();
  }

  Future<void> resetInsightLayout() => setInsightLayout(defaultInsightLayout());

  /// Persists the report's chosen section ids.
  Future<void> setInsightReportSections(Iterable<String> ids) async {
    insightReportSections = ids.toSet().toList(growable: false);
    _saveAll();
    notifyListeners();
  }

  Future<void> setBackupReceipts(bool v) async {
    backupReceipts = v;
    _saveAll();
    notifyListeners();
  }

  Future<void> setSmsMode(String v) async {
    final next = v == 'auto' ? 'auto' : 'manual';
    if (next == 'auto' && smsMode != 'auto') {
      smsAutoSince = DateTime.now().millisecondsSinceEpoch;
    }
    smsMode = next;
    _saveAll();
    notifyListeners();
  }

  Future<void> setSmsAutoSince(int ms) async {
    smsAutoSince = ms;
    await _saveAll();
  }

  /// Remembers that [number], as a message printed it, is or is not the
  /// owner's.
  Future<void> rememberAccount(String number, {required bool mine}) async {
    final clean = number
        .replaceAll(RegExp(r'[Xx#•]'), '*')
        .replaceAll(RegExp(r'[^0-9*]'), '');
    if (!clean.contains(RegExp(r'[0-9]'))) return;
    List<String> without(List<String> list) => [
      for (final n in list)
        if (n != clean) n,
    ];
    ownAccounts = [...without(ownAccounts), if (mine) clean];
    notOwnAccounts = [...without(notOwnAccounts), if (!mine) clean];
    await _saveAll();
    notifyListeners();
  }

  /// [rememberAccount] for a bank that a statement only names.
  Future<void> rememberBank(String name, {required bool mine}) async {
    final clean = name.trim();
    if (clean.isEmpty) return;
    final low = clean.toLowerCase();
    List<String> without(List<String> list) => [
      for (final n in list)
        if (n.toLowerCase() != low) n,
    ];
    ownAccounts = [...without(ownAccounts), if (mine) clean];
    notOwnAccounts = [...without(notOwnAccounts), if (!mine) clean];
    await _saveAll();
    notifyListeners();
  }

  /// Replaces the saved own numbers. One added here is no longer someone
  /// else's; one removed is simply unknown again.
  Future<void> setOwnAccounts(List<String> numbers) async {
    ownAccounts = {...numbers}.toList();
    notOwnAccounts = [
      for (final n in notOwnAccounts)
        if (!ownAccounts.contains(n)) n,
    ];
    await _saveAll();
    notifyListeners();
  }

  // ---------- messages made into entries ----------

  /// Saves [entries] and the records of the messages in one write. A message
  /// that already made an entry is left alone, with its new entry, so a second
  /// tap or two runs at once add nothing twice.
  Future<bool> saveCaptured({
    required List<Txn> entries,
    required List<CaptureRecord> records,
  }) async {
    final used = {
      for (final r in captures)
        if (r.txnId.isNotEmpty) r.id,
    };
    final usedRefs = {
      for (final r in captures)
        if (r.txnId.isNotEmpty && r.refKey.isNotEmpty) r.refKey,
    };
    final refused = <String>{};
    final keep = <CaptureRecord>[];
    for (final r in records) {
      if (used.contains(r.id) || usedRefs.contains(r.refKey)) {
        if (r.txnId.isNotEmpty) refused.add(r.txnId);
      } else {
        keep.add(r);
      }
    }
    final have = {for (final t in transactions) t.id};
    final added = [
      for (final t in entries)
        if (!refused.contains(t.id) && !have.contains(t.id)) t,
    ];
    if (added.isEmpty && keep.isEmpty) return true;
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    // Memory changes before the first await: a call right behind sees them.
    transactions.addAll(added);
    _sortTxns();
    captures = mergeCaptures([...captures, ...keep]);
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) {
      final rows = <CapturedEntry>[];
      for (final t in added) {
        final rm = _bumpRev(SyncType.txn, t.id);
        rows.add((txn: t, rev: rm.rev, by: rm.by));
      }
      return d.saveCaptured(entries: rows, records: keep);
    });
    // A failed write has already told the listeners.
    if (!ok) return false;
    // One write and one notify, however long the batch.
    var noted = false;
    for (final t in added) {
      noted = _noteMerchant(t.merchant, t.dateTime) || noted;
    }
    if (noted) await _writeMerchants();
    notifyListeners();
    return true;
  }

  /// Takes back entries made from messages; the messages wait for review
  /// again. An entry already deleted by hand stays remembered as it is.
  Future<bool> undoCaptured(List<String> entryIds) async {
    final wanted = entryIds.toSet();
    final ids = {
      for (final t in transactions)
        if (wanted.contains(t.id)) t.id,
    };
    if (ids.isEmpty) return true;
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    final held = [
      for (final r in captures)
        if (ids.contains(r.txnId)) r.copyWith(txnId: '', status: 'held'),
    ];
    transactions.removeWhere((t) => ids.contains(t.id));
    captures = mergeCaptures([...captures, ...held]);
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) {
      return d.saveCaptured(
        records: held,
        removed: [for (final id in ids) _makeTomb(SyncType.txn, id)],
      );
    });
    notifyListeners();
    return ok;
  }

  /// The records of what entry [txnId] was made from; empty for a typed one.
  List<CaptureRecord> capturesOf(String txnId) => [
    for (final r in captures)
      if (r.txnId == txnId) r,
  ];

  /// The entry turned out to be the owner's own money on the move: it goes,
  /// and what it came from counts as moved. Null when it came from nothing,
  /// was split, or could not be saved. [undoMove] needs the result.
  Future<CapturedMove?> moveCaptured(String txnId) async {
    final entry = transactions.where((t) => t.id == txnId).firstOrNull;
    final from = capturesOf(txnId);
    if (entry == null || from.isEmpty || splitsOf(txnId).isNotEmpty) {
      return null;
    }
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    final moved = [
      for (final r in from) r.copyWith(txnId: '', status: 'moved'),
    ];
    transactions = [
      for (final t in transactions)
        if (t.id != txnId) t,
    ];
    captures = mergeCaptures([...captures, ...moved]);
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) {
      return d.saveCaptured(
        records: moved,
        removed: [_makeTomb(SyncType.txn, txnId)],
      );
    });
    if (!ok) return null;
    notifyListeners();
    if (entry.billId != null) _billsChanged();
    return CapturedMove(entry: entry, records: from);
  }

  /// Undo of [moveCaptured]: the entry first, so a failure in between leaves
  /// an entry that is only no longer linked to its message.
  Future<bool> undoMove(CapturedMove move) async {
    if (!await restoreEntries(EntryDeletion(entries: [move.entry]))) {
      return false;
    }
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    captures = mergeCaptures([...captures, ...move.records]);
    final ok = await _persistDomain(
      before,
      prevUpdated,
      (d) => d.saveCaptured(records: move.records),
    );
    notifyListeners();
    return ok;
  }

  /// Adds the records a merged file import carries; the file wins on an id.
  Future<void> _adoptCaptures(List<CaptureRecord> file) async {
    if (file.isEmpty) return;
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    captures = mergeCaptures([...captures, ...file]);
    await _persistDomain(
      before,
      prevUpdated,
      (d) => d.saveCaptured(records: file),
    );
    notifyListeners();
  }

  /// Replaces the sender allowlist (trimmed, deduped, min 2 chars).
  Future<void> setSmsSenders(List<String> v) async {
    final clean = <String>[];
    for (final s in v) {
      final t = s.trim();
      if (t.length >= 2 &&
          !clean.any((e) => e.toLowerCase() == t.toLowerCase())) {
        clean.add(t);
      }
    }
    smsSenders = clean;
    _saveAll();
    notifyListeners();
  }

  Future<void> _refreshDynamicSeed() async {
    try {
      final palette = await DynamicColorPlugin.getCorePalette();
      final tone = palette?.primary.get(40);
      if (tone != null) dynamicSeedArgb = tone;
    } catch (_) {
      // No dynamic color here (older Android, desktop, tests).
    }
  }

  /// Wipes everything on this device (UI double-confirms first).
  Future<void> eraseAll() async {
    final p = _prefs;
    if (p == null) return;
    // First, so nothing is saved while the data goes. Its files stay.
    await autoBackup.forget();
    await payApps.clear();
    // Not waited for: off and gone, whenever the phone answers.
    unawaited(askAlerts.clear());
    await p.clear();
    _lastPayment = {};
    // Receipts are app-private files, not part of any database.
    // Wiping all data must remove them too.
    try {
      await (await ReceiptStore.create()).clearAll();
    } catch (_) {}
    try {
      await (await QrCardStore.create()).clearAll();
    } catch (_) {}
    qrCards = [];
    groups = [];
    captures = [];
    smsAutoSince = 0;
    ownAccounts = [];
    notOwnAccounts = [];
    _smsToCheck = 0;
    categories = [];
    transactions = [];
    loans = [];
    projects = [];
    bills = [];
    goals = [];
    goalMoves = [];
    _revs = {};
    _tombs = {};
    _v2ready = false;
    linkId = '';
    linkPin = '';
    linkPeer = '';
    linkSecret = '';
    linkStatus = '';
    currency = 'NPR';
    themeMode = 'system';
    accent = kDefaultAccent;
    accentFromTheme = true;
    look = AppLook.ledger;
    pureBlack = false;
    font = AppFont.google;
    backupReceipts = true;
    relayOrigin = '';
    setDisplaySymbol('रू');
    // Before load() reseeds: prefs.clear() already dropped the migration
    // marker, so load() re-migrates into the same database. resetSyncMeta
    // clears the tombstones the wipe must forget and the revisions the
    // reseeded defaults would otherwise inherit, so this device stops
    // re-publishing pre-wipe deletions to peers and rejoins at rev 0.
    try {
      await _domain?.resetSyncMeta();
    } catch (e) {
      debugPrint(
        'Dhadda: erase-all could not reset sync meta: ${e.runtimeType}',
      );
    }
    await load(); // re-seeds defaults + notifies
    _billsChanged();
    // After load(), which empties the database and, on the way, may have
    // taken a safety copy of what was still in it.
    try {
      if (_domain case final DriftDomainStore d) await d.compact();
    } catch (e) {
      debugPrint('Dhadda: erase-all could not compact: ${e.runtimeType}');
    }
    await deleteOwnerFiles();
    unawaited(WidgetBridge.refresh());
  }

  // ---------- lookups ----------

  Category categoryOf(String id) {
    for (final c in categories) {
      if (c.id == id) return c;
    }
    return categories.isNotEmpty
        ? categories.last
        : Category(id: 'other', name: 'Other', icon: 0xe148, color: 0xFF607D8B);
  }

  void _sortTxns() {
    transactions.sort((a, b) => b.date.compareTo(a.date));
  }

  // ---------- merchants ----------

  /// Rebuilds usage data from the merchant names stored on expenses. This
  /// keeps suggestions correct after a backup restore, a sync merge or a
  /// hand-edited prefs value while preserving newer local usage counts.
  void _reconcileMerchants() {
    final merged = <String, Merchant>{for (final m in merchants) m.key: m};
    for (final t in transactions) {
      final name = normalizedMerchant(t.merchant);
      if (name == null) continue;
      final key = merchantKey(name);
      final old = merged[key];
      merged[key] = Merchant(
        name: old?.name ?? name,
        lastUsedAt: old == null || t.date > old.lastUsedAt
            ? t.date
            : old.lastUsedAt,
        useCount: (old?.useCount ?? 0) + 1,
      );
    }
    merchants = MerchantStore.mostRecent(merged.values);
  }

  /// Remembers a merchant name from a saved expense. Names are trimmed and
  /// de-duplicated case-insensitively; the newest spelling is kept.
  Future<void> rememberMerchant(String? value, {DateTime? at}) async {
    if (!_noteMerchant(value, at)) return;
    await _writeMerchants();
    notifyListeners();
  }

  /// One use of a merchant, in memory only. False without a usable name.
  bool _noteMerchant(String? value, DateTime? at) {
    final name = normalizedMerchant(value);
    if (name == null) return false;
    final key = merchantKey(name);
    final now = (at ?? DateTime.now()).millisecondsSinceEpoch;
    final old = merchants.where((m) => m.key == key).firstOrNull;
    merchants = [
      Merchant(
        name: name,
        lastUsedAt: old == null || now >= old.lastUsedAt ? now : old.lastUsedAt,
        useCount: (old?.useCount ?? 0) + 1,
      ),
      ...merchants.where((m) => m.key != key),
    ];
    return true;
  }

  Future<void> _writeMerchants() async {
    try {
      await _prefs?.setString(_kMerchants, MerchantStore.encode(merchants));
    } catch (_) {
      // Suggestion data is a convenience; never fail a saved expense for it.
    }
  }

  /// Commits a merchant from the Add form without saving an expense yet. An
  /// existing name (matched case-insensitively) is reused verbatim; a new one
  /// is inserted with its first use. Usage is updated again when the entry is
  /// saved, exactly as for a merchant picked from the recents.
  Future<String> ensureMerchant(String? value, {DateTime? at}) async {
    final name = normalizedMerchant(value);
    if (name == null) return '';
    final old = merchants.where((m) => m.key == merchantKey(name)).firstOrNull;
    if (old != null) return old.name;
    final now = (at ?? DateTime.now()).millisecondsSinceEpoch;
    merchants = [
      Merchant(name: name, lastUsedAt: now, useCount: 1),
      ...merchants,
    ];
    try {
      await _prefs?.setString(_kMerchants, MerchantStore.encode(merchants));
    } catch (_) {
      // A convenience list must never block the form.
    }
    notifyListeners();
    return name;
  }

  /// Eight most recently used merchants for the idle Add-field pills.
  List<Merchant> get recentMerchants => MerchantStore.mostRecent(merchants);

  /// Up to four prefix-first, then substring matches from all known names.
  List<Merchant> merchantSuggestions(String query) =>
      MerchantStore.suggestions(merchants, query);

  // ---------- transactions ----------

  /// Adds a transaction. Returns false when persisting failed and the
  /// in-memory state was reverted — callers must not claim success.
  Future<bool> addTransaction({
    required String type,
    required double amount,
    required String categoryId,
    required DateTime date,
    String note = '',
    String mode = 'cash',
    String accountId = '',
    String projectId = '',
    String? ledgerId,
    String? id,
    String? merchant,
    String? billId,
    String? billDue,
  }) async {
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    final txn = Txn(
      id: id ?? _uuid.v4(),
      type: type,
      amount: amount,
      categoryId: categoryId,
      date: date.millisecondsSinceEpoch,
      note: note,
      mode: mode,
      accountId: accountId,
      projectId: projectId,
      ledgerId: ledgerId ?? currentLedgerId,
      merchant: normalizedMerchant(merchant),
      billId: billId,
      billDue: billDue,
    );
    transactions.add(txn);
    _sortTxns();
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) {
      final rm = _bumpRev(SyncType.txn, txn.id);
      return d.upsertTransaction(txn, rev: rm.rev, by: rm.by);
    });
    if (ok && normalizedMerchant(merchant) != null) {
      await rememberMerchant(merchant, at: date);
    }
    notifyListeners();
    if (txn.billId != null) _billsChanged();
    return ok;
  }

  /// Edits an entry in place. Only non-null fields change.
  /// Returns false when the id is unknown or persisting failed
  /// (state reverted) — callers must not claim success.
  Future<bool> updateTransaction(
    String id, {
    double? amount,
    String? note,
    String? categoryId,
    String? mode,
    String? accountId,
    String? ledgerId,
    DateTime? date,
    String? projectId,

    /// null keeps the old value; an empty string clears it.
    String? merchant,
  }) async {
    final i = transactions.indexWhere((t) => t.id == id);
    if (i < 0) return false;
    final t = transactions[i];
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    final updated = Txn(
      id: t.id,
      type: t.type,
      amount: amount ?? t.amount,
      categoryId: categoryId ?? t.categoryId,
      date: date?.millisecondsSinceEpoch ?? t.date,
      note: note ?? t.note,
      mode: mode ?? t.mode,
      accountId: accountId ?? t.accountId,
      projectId: projectId ?? t.projectId,
      ledgerId: ledgerId ?? t.ledgerId,
      merchant: merchant == null ? t.merchant : normalizedMerchant(merchant),
      billId: t.billId,
      billDue: t.billDue,
    );
    transactions[i] = updated;
    _sortTxns();
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) {
      final rm = _bumpRev(SyncType.txn, id);
      return d.upsertTransaction(updated, rev: rm.rev, by: rm.by);
    });
    if (ok && merchant != null && normalizedMerchant(merchant) != null) {
      await rememberMerchant(merchant, at: updated.dateTime);
    }
    notifyListeners();
    if (updated.billId != null) _billsChanged();
    return ok;
  }

  Future<bool> deleteTransaction(String id) async {
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    final paidBill = transactions.any((t) => t.id == id && t.billId != null);
    transactions.removeWhere((t) => t.id == id);
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) async {
      final tomb = _makeTomb(SyncType.txn, id);
      // Tombstone BEFORE the row delete. If the process dies between the two,
      // the merge still converges to deleted (the tombstone wins on rev).
      // Delete-first would leave the row gone with no tombstone, and the next
      // merge re-adopts it from any peer still holding it -- the deletion
      // silently un-does itself.
      await d.saveTombstone(tomb);
      await d.deleteTransaction(id);
    });
    notifyListeners();
    if (paidBill) _billsChanged();
    // Receipt cleanup for a user delete is owned by the Undo snackbar: it
    // must only run if the snackbar closes without an undo, so a restored
    // entry keeps its photos. The startup orphan pass is the safety net.
    return ok;
  }

  /// Best-effort immediate receipt cleanup. Never touches a live entry.
  Future<void> _cleanReceiptsForRemoved(Set<String> removedIds) async {
    if (removedIds.isEmpty) return;
    try {
      final live = {for (final t in transactions) t.id};
      await cleanupRemovedReceipts(removedIds, live);
    } catch (_) {}
  }

  /// Puts back a deleted entry (Undo). Keeps id/date so sync stays sane.
  Future<bool> restoreTransaction(Txn txn) async {
    if (transactions.any((t) => t.id == txn.id)) return true;
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    transactions.add(txn);
    _sortTxns();
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) async {
      final rm = _reviveRev(SyncType.txn, txn.id);
      await d.upsertTransaction(txn, rev: rm.rev, by: rm.by);
      await d.deleteTombstone(SyncType.txn, txn.id);
    });
    notifyListeners();
    if (txn.billId != null) _billsChanged();
    return ok;
  }

  // ---------- several entries at once ----------
  //
  // Each call is one write and one notify: all of it happens or none of it.

  static String _fieldOf(Txn t, EntryField field) => switch (field) {
    EntryField.category => t.categoryId,
    EntryField.ledger => t.ledgerId,
    EntryField.project => t.projectId,
  };

  static Txn _withField(Txn t, EntryField field, String value) =>
      switch (field) {
        EntryField.category => t.copyWith(categoryId: value),
        EntryField.ledger => t.copyWith(ledgerId: value),
        EntryField.project => t.copyWith(projectId: value),
      };

  /// Puts [next] (by id) in place of the entries it names and saves them.
  Future<bool> _replaceEntries(Map<String, Txn> next) async {
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    transactions = [for (final t in transactions) next[t.id] ?? t];
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) {
      final rows = <CapturedEntry>[];
      for (final t in next.values) {
        final rm = _bumpRev(SyncType.txn, t.id);
        rows.add((txn: t, rev: rm.rev, by: rm.by));
      }
      return d.saveBatch(entries: rows);
    });
    // A failed write has already told the listeners.
    if (!ok) return false;
    notifyListeners();
    if (next.values.any((t) => t.billId != null)) _billsChanged();
    return true;
  }

  /// Gives the entries one new category, account or event ([projectId] ''
  /// means no event). The result names only entries that really changed.
  /// Null when refused (unknown target, or a category of the other type) or
  /// when saving failed; nothing changes then.
  Future<EntryChange?> changeEntries(
    Iterable<String> ids, {
    String? categoryId,
    String? ledgerId,
    String? projectId,
  }) async {
    assert(
      [categoryId, ledgerId, projectId].nonNulls.length == 1,
      'exactly one field per call',
    );
    final wanted = ids.toSet();
    final picked = [
      for (final t in transactions)
        if (wanted.contains(t.id)) t,
    ];
    final EntryField field;
    final String value;
    if (categoryId != null) {
      final type = categories
          .where((c) => c.id == categoryId)
          .firstOrNull
          ?.type;
      if (type == null || picked.any((t) => t.type != type)) return null;
      field = EntryField.category;
      value = categoryId;
    } else if (ledgerId != null) {
      if (!_ledgers.any((l) => l.id == ledgerId)) return null;
      field = EntryField.ledger;
      value = ledgerId;
    } else if (projectId != null) {
      if (projectId.isNotEmpty && !projects.any((p) => p.id == projectId)) {
        return null;
      }
      field = EntryField.project;
      value = projectId;
    } else {
      return null;
    }
    final old = {
      for (final t in picked)
        if (_fieldOf(t, field) != value) t.id: _fieldOf(t, field),
    };
    final change = EntryChange(field: field, value: value, oldValues: old);
    if (old.isEmpty) return change;
    final ok = await _replaceEntries({
      for (final t in picked)
        if (old.containsKey(t.id)) t.id: _withField(t, field, value),
    });
    return ok ? change : null;
  }

  /// Puts the old values back, only on entries that still hold the new one and
  /// whose old category, account or event still exists. False if saving failed.
  Future<bool> undoEntryChange(EntryChange change) async {
    final known = switch (change.field) {
      EntryField.category => {for (final c in categories) c.id},
      // '' is an entry saved without an account: it counts as the current one.
      EntryField.ledger => {'', for (final l in _ledgers) l.id},
      EntryField.project => {'', for (final p in projects) p.id},
    };
    final next = <String, Txn>{};
    for (final t in transactions) {
      final old = change.oldValues[t.id];
      if (old == null ||
          !known.contains(old) ||
          _fieldOf(t, change.field) != change.value) {
        continue;
      }
      next[t.id] = _withField(t, change.field, old);
    }
    return next.isEmpty || await _replaceEntries(next);
  }

  /// Deletes the entries. Their split loans go too, or stay as ordinary loans.
  /// Capture records are kept, so a deleted message never comes back. The
  /// result is what [restoreEntries] needs; null if saving failed.
  Future<EntryDeletion?> deleteEntries(
    Iterable<String> ids, {
    required bool deleteLoans,
  }) async {
    final wanted = ids.toSet();
    final gone = [
      for (final t in transactions)
        if (wanted.contains(t.id)) t,
    ];
    if (gone.isEmpty) return const EntryDeletion();
    final goneIds = {for (final t in gone) t.id};
    final removed = <Loan>[];
    final indexes = <int>[];
    final unlinked = <String, String>{};
    final kept = <Loan>[];
    final changed = <Loan>[];
    for (var i = 0; i < loans.length; i++) {
      final l = loans[i];
      final of = l.splitOf;
      if (of == null || !goneIds.contains(of)) {
        kept.add(l);
      } else if (deleteLoans) {
        removed.add(l);
        indexes.add(i);
      } else {
        unlinked[l.id] = of;
        final free = l.copyWith(clearSplitOf: true);
        kept.add(free);
        changed.add(free);
      }
    }
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    transactions = [
      for (final t in transactions)
        if (!goneIds.contains(t.id)) t,
    ];
    loans = kept;
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) {
      final rows = <RevisedLoan>[];
      for (final l in changed) {
        final rm = _bumpRev(SyncType.loan, l.id);
        rows.add((loan: l, rev: rm.rev, by: rm.by));
      }
      return d.saveBatch(
        removed: [for (final id in goneIds) _makeTomb(SyncType.txn, id)],
        removedLoans: [
          for (final l in removed) _makeTomb(SyncType.loan, l.id),
        ],
        loans: rows,
      );
    });
    if (!ok) return null;
    notifyListeners();
    if (gone.any((t) => t.billId != null)) _billsChanged();
    if (removed.isNotEmpty || changed.isNotEmpty) _loansChanged();
    return EntryDeletion(
      entries: gone,
      removedLoans: removed,
      removedIndexes: indexes,
      unlinkedLoans: unlinked,
    );
  }

  /// Undo of [deleteEntries]. Anything already back is left as it is. False if
  /// saving failed.
  Future<bool> restoreEntries(EntryDeletion deletion) async {
    final have = {for (final t in transactions) t.id};
    final back = [
      for (final t in deletion.entries)
        if (!have.contains(t.id)) t,
    ];
    final live = {...have, for (final t in back) t.id};
    final haveLoans = {for (final l in loans) l.id};
    final returned = <Loan>[];
    final relinked = <Loan>[];
    final nextLoans = [
      for (final l in loans)
        if (l.splitOf == null && live.contains(deletion.unlinkedLoans[l.id]))
          () {
            final next = l.copyWith(splitOf: deletion.unlinkedLoans[l.id]);
            relinked.add(next);
            return next;
          }()
        else
          l,
    ];
    // Ascending indexes, so each loan lands where it sat.
    for (var i = 0; i < deletion.removedLoans.length; i++) {
      final l = deletion.removedLoans[i];
      if (haveLoans.contains(l.id)) continue;
      _insertAt(nextLoans, deletion.removedIndexes[i], l);
      returned.add(l);
    }
    if (back.isEmpty && returned.isEmpty && relinked.isEmpty) return true;
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    transactions = [...transactions, ...back];
    _sortTxns();
    loans = nextLoans;
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) {
      final entries = <CapturedEntry>[];
      final rows = <RevisedLoan>[];
      final revived = <({String type, String id})>[];
      final meta = <RevisedRecord>[];
      for (final t in back) {
        final rm = _reviveRev(SyncType.txn, t.id);
        entries.add((txn: t, rev: rm.rev, by: rm.by));
        revived.add((type: SyncType.txn, id: t.id));
      }
      for (final l in returned) {
        final rm = _reviveRev(SyncType.loan, l.id);
        rows.add((loan: l, rev: rm.rev, by: rm.by));
        revived.add((type: SyncType.loan, id: l.id));
        for (final (type, id) in [
          for (final t in l.topups) (SyncType.topup, t.id),
          for (final r in l.repayments) (SyncType.repay, r.id),
        ]) {
          final m = _bumpRev(type, id);
          meta.add((type: type, id: id, rev: m.rev, by: m.by));
        }
      }
      for (final l in relinked) {
        final rm = _bumpRev(SyncType.loan, l.id);
        rows.add((loan: l, rev: rm.rev, by: rm.by));
      }
      return d.saveBatch(
        entries: entries,
        loans: rows,
        revived: revived,
        meta: meta,
      );
    });
    if (!ok) return false;
    notifyListeners();
    if (back.any((t) => t.billId != null)) _billsChanged();
    if (returned.isNotEmpty || relinked.isNotEmpty) _loansChanged();
    return true;
  }

  // ---------- undo of deletes ----------
  //
  // Each restore puts back what the matching delete removed, including the
  // records the delete moved elsewhere. Restored and moved records get a
  // revision that outranks the tombstone, so a later sync keeps them.

  static void _insertAt<T>(List<T> list, int index, T value) =>
      list.insert(index.clamp(0, list.length), value);

  /// [entryIds] are the entries the delete moved to "Other".
  Future<bool> restoreCategory(
    Category category, {
    required int index,
    required Set<String> entryIds,
    Set<String> billIds = const {},
    String? emoji,
  }) async {
    if (categories.any((c) => c.id == category.id)) return true;
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    _insertAt(categories, index, category);
    final moved = <String>[];
    transactions = [
      for (final t in transactions)
        if (entryIds.contains(t.id) && t.categoryId == 'other')
          () {
            moved.add(t.id);
            return t.copyWith(categoryId: category.id);
          }()
        else
          t,
    ];
    final movedBills = _moveBills(
      (b) => billIds.contains(b.id) && b.categoryId == 'other',
      (b) => b.copyWith(categoryId: category.id),
    );
    _sortTxns();
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) async {
      await _saveMovedBills(d, movedBills);
      final rm = _reviveRev(SyncType.cat, category.id);
      await d.saveCategories(categories);
      await d.saveRecordMeta(SyncType.cat, category.id, rm.rev, rm.by);
      await d.deleteTombstone(SyncType.cat, category.id);
      await d.saveTransactions(transactions);
      for (final id in moved) {
        final tm = _bumpRev(SyncType.txn, id);
        await d.saveRecordMeta(SyncType.txn, id, tm.rev, tm.by);
      }
    });
    if (ok && emoji != null) await setCategoryEmoji(category.id, emoji);
    notifyListeners();
    if (movedBills.isNotEmpty) _billsChanged();
    return ok;
  }

  /// [entryIds] are the entries the delete untagged from the event.
  Future<bool> restoreProject(
    Project project, {
    required int index,
    required Set<String> entryIds,
  }) async {
    if (projects.any((p) => p.id == project.id)) return true;
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    _insertAt(projects, index, project);
    final moved = <String>[];
    transactions = [
      for (final t in transactions)
        if (entryIds.contains(t.id) && t.projectId.isEmpty)
          () {
            moved.add(t.id);
            return t.copyWith(projectId: project.id);
          }()
        else
          t,
    ];
    _sortTxns();
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) async {
      final rm = _reviveRev(SyncType.proj, project.id);
      await d.upsertProject(project, rev: rm.rev, by: rm.by);
      await d.deleteTombstone(SyncType.proj, project.id);
      await d.saveTransactions(transactions);
      for (final id in moved) {
        final tm = _bumpRev(SyncType.txn, id);
        await d.saveRecordMeta(SyncType.txn, id, tm.rev, tm.by);
      }
    });
    notifyListeners();
    return ok;
  }

  /// Puts a custom book back and returns to it the entries and loans that
  /// moved to Personal. [mergedBudgetKeys] are the budget keys the delete
  /// added to Personal (the deleted book's keys Personal did not already
  /// have): only those leave Personal again, so a budget set on Personal while
  /// the Undo prompt was showing is kept.
  Future<bool> restoreLedger(
    Ledger ledger, {
    required int index,
    required Set<String> mergedBudgetKeys,
    required Set<String> entryIds,
    required Set<String> loanIds,
    Set<String> billIds = const {},
    Set<String> goalIds = const {},
    required bool wasCurrent,
  }) async {
    if (_ledgers.any((l) => l.id == ledger.id)) return true;
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    final next = [
      for (final l in _ledgers)
        l.id == kPersonalLedgerId
            ? l.copyWith(
                budgets: {
                  for (final e in l.budgets.entries)
                    if (!mergedBudgetKeys.contains(e.key)) e.key: e.value,
                },
              )
            : l,
    ];
    _insertAt(next, index, ledger);
    _ledgers = normalizeLedgers(next);
    final movedTxns = <String>[];
    transactions = [
      for (final t in transactions)
        if (entryIds.contains(t.id) && t.ledgerId == kPersonalLedgerId)
          () {
            movedTxns.add(t.id);
            return t.copyWith(ledgerId: ledger.id);
          }()
        else
          t,
    ];
    final movedLoans = <Loan>[];
    loans = [
      for (final l in loans)
        if (loanIds.contains(l.id) && l.ledgerId == kPersonalLedgerId)
          () {
            final back = l.copyWith(ledgerId: ledger.id);
            movedLoans.add(back);
            return back;
          }()
        else
          l,
    ];
    final movedBills = _moveBills(
      (b) => billIds.contains(b.id) && b.ledgerId == kPersonalLedgerId,
      (b) => b.copyWith(ledgerId: ledger.id),
    );
    final movedGoals = _moveGoals(
      (g) => goalIds.contains(g.id) && g.ledgerId == kPersonalLedgerId,
      ledger.id,
    );
    final prevCurrent = currentLedgerId;
    if (wasCurrent) currentLedgerId = ledger.id;
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) async {
      final rm = _reviveRev(SyncType.ledger, ledger.id);
      await d.saveLedgers(_ledgers);
      await d.saveRecordMeta(SyncType.ledger, ledger.id, rm.rev, rm.by);
      await d.deleteTombstone(SyncType.ledger, ledger.id);
      await d.saveTransactions(transactions);
      for (final id in movedTxns) {
        final tm = _bumpRev(SyncType.txn, id);
        await d.saveRecordMeta(SyncType.txn, id, tm.rev, tm.by);
      }
      for (final l in movedLoans) {
        final lm = _bumpRev(SyncType.loan, l.id);
        await d.upsertLoan(l, rev: lm.rev, by: lm.by);
      }
      await _saveMovedBills(d, movedBills);
      await _saveMovedGoals(d, movedGoals);
    });
    if (!ok) _backToLedger(prevCurrent);
    notifyListeners();
    if (movedBills.isNotEmpty) _billsChanged();
    return ok;
  }

  /// Puts back a deleted payment account (it can only be deleted while no
  /// entry uses it, so there is nothing else to move).
  Future<bool> restoreAccount(Account account, {required int index}) async {
    if (accounts.any((a) => a.id == account.id)) return true;
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    final next = [...accounts];
    _insertAt(next, index, account);
    accounts = next;
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) async {
      final rm = _reviveRev(SyncType.acct, account.id);
      await d.saveAccounts(next);
      await d.saveRecordMeta(SyncType.acct, account.id, rm.rev, rm.by);
      await d.deleteTombstone(SyncType.acct, account.id);
    });
    notifyListeners();
    return ok;
  }

  /// Puts back a loan with its top-ups and repayments.
  Future<bool> restoreLoan(Loan loan, {required int index}) async {
    if (loans.any((l) => l.id == loan.id)) return true;
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    _insertAt(loans, index, loan);
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) async {
      final rm = _reviveRev(SyncType.loan, loan.id);
      await d.upsertLoan(loan, rev: rm.rev, by: rm.by);
      await d.deleteTombstone(SyncType.loan, loan.id);
      for (final t in loan.topups) {
        final m = _bumpRev(SyncType.topup, t.id);
        await d.saveRecordMeta(SyncType.topup, t.id, m.rev, m.by);
      }
      for (final r in loan.repayments) {
        final m = _bumpRev(SyncType.repay, r.id);
        await d.saveRecordMeta(SyncType.repay, r.id, m.rev, m.by);
      }
    });
    notifyListeners();
    _loansChanged();
    return ok;
  }

  // Groups, QR cards and category rules are phone-local: no revisions.

  Future<bool> _editGroup(String id, Group Function(Group) edit) =>
      _writeGroups([
        for (final g in groups)
          if (g.id == id) edit(g) else g,
      ]);

  Future<bool> restoreGroup(Group group, {required int index}) async {
    if (groups.any((g) => g.id == group.id)) return true;
    final next = [...groups];
    _insertAt(next, index, group);
    final ok = await _writeGroups(next);
    return ok;
  }

  Future<bool> restoreGroupMember(
    String groupId,
    GroupMember member, {
    required int index,
  }) => _editGroup(groupId, (g) {
    if (g.members.any((m) => m.id == member.id)) return g;
    final next = [...g.members];
    _insertAt(next, index, member);
    return g.copyWith(members: next);
  });

  Future<bool> restoreGroupExpense(
    String groupId,
    GroupExpense expense, {
    required int index,
  }) => _editGroup(groupId, (g) {
    if (g.expenses.any((e) => e.id == expense.id)) return g;
    final next = [...g.expenses];
    _insertAt(next, index, expense);
    return g.copyWith(expenses: next);
  });

  Future<bool> restoreGroupSettlement(
    String groupId,
    GroupSettlement settlement, {
    required int index,
  }) => _editGroup(groupId, (g) {
    if (g.settlements.any((s) => s.id == settlement.id)) return g;
    final next = [...g.settlements];
    _insertAt(next, index, settlement);
    return g.copyWith(settlements: next);
  });

  Future<bool> restoreQrCard(QrCard card, {required int index}) async {
    if (qrCards.any((c) => c.id == card.id)) return true;
    final next = [...qrCards];
    _insertAt(next, index, card);
    final ok = await _writeQrCards(next);
    return ok;
  }

  /// Removes a deleted card's image once Undo is no longer offered.
  Future<void> purgeQrImage(String imagePath) async {
    if (qrCards.any((c) => c.imagePath == imagePath)) return;
    final files = await QrCardStore.create();
    await files.remove(imagePath);
  }

  void restoreCategoryRule(CategoryRule rule, {required int index}) {
    if (categoryRules.any((r) => r.id == rule.id)) return;
    final next = [...categoryRules];
    _insertAt(next, index, rule);
    _commitRules(next);
  }

  // ---------- accounts (Round 3) ----------

  List<Account> get activeAccounts {
    final list = accounts.where((a) => !a.archived).toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return list;
  }

  Map<String, String> _lastPayment = {};

  /// The payment method a new entry of [type] ('expense' or 'income') opens
  /// on: the last one used for that type, or the first in the list if there is
  /// none yet or it is gone.
  Account startingPayment(String type) {
    final active = activeAccounts;
    for (final a in active) {
      if (a.id == _lastPayment[type]) return a;
    }
    return active.isEmpty ? defaultAccounts().first : active.first;
  }

  /// Called when a new entry of [type] was saved by hand.
  Future<void> rememberPayment(String type, String accountId) async {
    if (_lastPayment[type] == accountId) return;
    _lastPayment = {..._lastPayment, type: accountId};
    try {
      await _prefs?.setString(_kLastPayment, jsonEncode(_lastPayment));
    } catch (_) {
      // Only a convenience: the entry itself is saved.
    }
  }

  Account accountOf(String idOrMode) {
    for (final a in accounts) {
      if (a.id == idOrMode) return a;
    }
    final legacy = accountIdForMode(idOrMode);
    for (final a in accounts) {
      if (a.id == legacy) return a;
    }
    return accounts.isEmpty ? defaultAccounts().first : accounts.first;
  }

  String accountName(String idOrMode) => accountOf(idOrMode).name;

  /// Number of entries currently pointing at [id], including archived
  /// accounts' history. Used to explain why an account cannot be deleted.
  int accountEntryCount(String id) =>
      transactions.where((t) => t.effectiveAccountId == id).length;

  /// SMS/legacy modes map to the first active account of the matching type,
  /// with a graceful fallback to the first active account.
  String accountIdForModeOrDefault(String mode) {
    // An e-wallet account's type is 'wallet', its mode 'ewallet'.
    final wanted = mode == 'ewallet' ? 'wallet' : modeForAccountType(mode);
    for (final a in activeAccounts) {
      if (a.type == wanted) return a.id;
    }
    return activeAccounts.isEmpty
        ? defaultAccounts().first.id
        : activeAccounts.first.id;
  }

  Future<bool> _writeAccounts(
    List<Account> next,
    Future<void> Function(DomainStore d) persist,
  ) async {
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    accounts = next;
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) async {
      await d.saveAccounts(next);
      await persist(d);
    });
    notifyListeners();
    return ok;
  }

  Future<String> addAccount(String name, String type, {int color = 0}) async {
    final clean = name.trim();
    if (clean.isEmpty) return '';
    final id = _uuid.v4();
    final next = [
      ...accounts,
      Account(
        id: id,
        name: clean,
        type: type,
        color: color,
        sortOrder: accounts.length,
      ),
    ];
    final ok = await _writeAccounts(next, (d) async {
      final rm = _bumpRev(SyncType.acct, id);
      // Re-write so the new row carries its own revision.
      await d.saveAccounts(next);
      await d.saveRecordMeta(SyncType.acct, id, rm.rev, rm.by);
    });
    return ok ? id : '';
  }

  Future<bool> updateAccount(Account account) async {
    final next = [
      for (final a in accounts)
        if (a.id == account.id) account else a,
    ];
    final ok = await _writeAccounts(next, (d) async {
      final rm = _bumpRev(SyncType.acct, account.id);
      await d.saveRecordMeta(SyncType.acct, account.id, rm.rev, rm.by);
    });
    return ok;
  }

  Future<bool> reorderAccounts(int oldIndex, int newIndex) async {
    final order = activeAccounts;
    if (oldIndex < 0 || oldIndex >= order.length) return true;
    final moved = order.removeAt(oldIndex);
    order.insert(newIndex.clamp(0, order.length), moved);
    // Number the moved active list first, then the archived ones after it.
    final archived = accounts.where((a) => a.archived).toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final reordered = <Account>[
      for (var i = 0; i < order.length; i++) order[i].copyWith(sortOrder: i),
      for (var j = 0; j < archived.length; j++)
        archived[j].copyWith(sortOrder: order.length + j),
    ];
    final ok = await _writeAccounts(reordered, (d) async {});
    return ok;
  }

  Future<bool> archiveAccount(String id) async {
    final a = accountOf(id);
    if (a.archived || activeAccounts.length <= 1) return false;
    return updateAccount(a.copyWith(archived: true));
  }

  Future<bool> deleteAccount(String id) async {
    final a = accountOf(id);
    if (a.archived == false && activeAccounts.length <= 1) return false;
    if (transactions.any((t) => t.effectiveAccountId == a.id)) return false;
    if (accountPaysBill(a.id)) return false;
    final next = [
      for (final acc in accounts)
        if (acc.id != a.id) acc,
    ];
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    accounts = next;
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) async {
      await d.saveTombstone(_makeTomb(SyncType.acct, a.id));
      await d.saveAccounts(next);
    });
    notifyListeners();
    return ok;
  }

  /// Re-points entries to [targetId], archives the source account (keeping its
  /// history and tombstone semantics) and never loses a transaction.
  Future<bool> mergeAccount(String sourceId, String targetId) async {
    if (sourceId == targetId) return true;
    final target = accountOf(targetId);
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    final mode = modeForAccountType(target.type);
    transactions = [
      for (final t in transactions)
        t.effectiveAccountId == sourceId
            ? Txn(
                id: t.id,
                type: t.type,
                amount: t.amount,
                categoryId: t.categoryId,
                date: t.date,
                note: t.note,
                mode: mode,
                accountId: target.id,
                projectId: t.projectId,
                ledgerId: t.ledgerId,
                merchant: t.merchant,
                billId: t.billId,
                billDue: t.billDue,
              )
            : t,
    ];
    final movedBills = _moveBills(
      (b) => b.effectiveAccountId == sourceId,
      (b) => b.copyWith(mode: mode, accountId: target.id),
    );
    accounts = [
      for (final a in accounts)
        if (a.id == sourceId) a.copyWith(archived: true) else a,
    ];
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) async {
      await d.saveTombstone(_makeTomb(SyncType.acct, sourceId));
      await d.saveAccounts(accounts);
      await d.saveTransactions(transactions);
      await _saveMovedBills(d, movedBills);
    });
    notifyListeners();
    if (movedBills.isNotEmpty) _billsChanged();
    return ok;
  }

  Future<bool> setEntryAccount(String txnId, String accountId) async {
    final i = transactions.indexWhere((t) => t.id == txnId);
    if (i < 0) return true;
    final a = accountOf(accountId);
    final t = transactions[i];
    final updated = Txn(
      id: t.id,
      type: t.type,
      amount: t.amount,
      categoryId: t.categoryId,
      date: t.date,
      note: t.note,
      mode: modeForAccountType(a.type),
      accountId: a.id,
      projectId: t.projectId,
      ledgerId: t.ledgerId,
      merchant: t.merchant,
      billId: t.billId,
      billDue: t.billDue,
    );
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    transactions[i] = updated;
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) async {
      final rm = _bumpRev(SyncType.txn, txnId);
      await d.upsertTransaction(updated, rev: rm.rev, by: rm.by);
    });
    notifyListeners();
    if (updated.billId != null) _billsChanged();
    return ok;
  }

  // ---------- ledgers ("Accounts" in the UI) ----------

  /// All books, Personal and Business first. Returns a copy so callers
  /// cannot mutate the store behind its back.
  List<Ledger> ledgers() => normalizeLedgers(_ledgers);

  Ledger get currentLedger {
    for (final l in _ledgers) {
      if (l.id == currentLedgerId) return l;
    }
    return defaultLedgers().first;
  }

  /// Every entry in the active books. "All accounts" returns the same raw
  /// list view — every record once, in its original ledger. Raw [transactions]
  /// stays unfiltered so backup, sync and migration see the whole database.
  List<Txn> get ledgerTransactions => List<Txn>.unmodifiable(
    _allAccounts
        ? transactions
        : transactions.where((t) => t.ledgerId == currentLedgerId),
  );

  /// Every loan in the active books (all books when All accounts is active).
  List<Loan> get ledgerLoans => List<Loan>.unmodifiable(
    _allAccounts ? loans : loans.where((l) => l.ledgerId == currentLedgerId),
  );

  /// Most recent entries in the active books (transactions are date-sorted).
  List<Txn> recentTransactions([int limit = 8]) =>
      ledgerTransactions.take(limit < 0 ? 0 : limit).toList(growable: false);

  /// Switches to one book and leaves the combined view. Unknown ids ignored.
  Future<bool> setCurrentLedger(String id) async {
    if (!_ledgers.any((l) => l.id == id)) return false;
    currentLedgerId = id;
    _allAccounts = false;
    _saveAll();
    notifyListeners();
    return true;
  }

  /// Selects the combined view across Personal, Business and every custom
  /// book. [currentLedgerId] is intentionally left untouched: it is the
  /// individual book new entries default to and the one we return to.
  Future<void> selectAllAccounts() async {
    if (_allAccounts) return;
    _allAccounts = true;
    _saveAll();
    notifyListeners();
  }

  Future<bool> _writeLedgers(
    List<Ledger> next,
    Future<void> Function(DomainStore d) persist,
  ) async {
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    _ledgers = normalizeLedgers(next);
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) async {
      await d.saveLedgers(_ledgers);
      await persist(d);
    });
    notifyListeners();
    return ok;
  }

  Ledger ledgerOf(String id) {
    for (final l in _ledgers) {
      if (l.id == id) return l;
    }
    return currentLedger;
  }

  /// Adds a custom ledger and returns its id. Empty names are rejected.
  Future<String> addLedger(
    String name, {
    int? icon,
    String? iconType,
    String? iconValue,
  }) async {
    final clean = name.trim();
    if (clean.isEmpty) return '';
    final id = _uuid.v4();
    final sortOrder = _ledgers.fold<int>(
      0,
      (max, l) => l.sortOrder > max ? l.sortOrder : max,
    );
    final type = iconType == kAccountIconTypeEmoji
        ? kAccountIconTypeEmoji
        : kAccountIconTypeIcon;
    final value = (iconValue ?? '').trim();
    // Legacy callers pass only a code point; keep their exact choice.
    final resolved = value.isNotEmpty
        ? value
        : icon != null && icon != 0
        ? accountIconKeyForCodePoint(icon)
        : 'wallet';
    final next = [
      ..._ledgers,
      Ledger(
        id: id,
        name: clean,
        sortOrder: sortOrder + 1,
        createdAt: DateTime.now().toUtc().millisecondsSinceEpoch,
        icon: icon ?? accountIconCodePoint(resolved),
        iconType: type,
        iconValue: resolved,
      ),
    ];
    final ok = await _writeLedgers(next, (d) async {
      final rm = _bumpRev(SyncType.ledger, id);
      await d.saveRecordMeta(SyncType.ledger, id, rm.rev, rm.by);
    });
    return ok ? id : '';
  }

  /// Renames / re-icons a ledger (built-ins can be renamed too).
  Future<bool> renameLedger(
    String id,
    String name, {
    int? icon,
    String? iconType,
    String? iconValue,
  }) async {
    final clean = name.trim();
    if (clean.isEmpty || !_ledgers.any((l) => l.id == id)) return false;
    final ok = await _writeLedgers(
      [
        for (final l in _ledgers)
          l.id == id
              ? l.copyWith(
                  name: clean,
                  icon: iconType != null || iconValue != null
                      ? accountIconCodePoint(iconValue ?? l.effectiveIconValue)
                      : icon,
                  iconType: iconType,
                  iconValue: iconValue,
                )
              : l,
      ],
      (d) async {
        final rm = _bumpRev(SyncType.ledger, id);
        await d.saveRecordMeta(SyncType.ledger, id, rm.rev, rm.by);
      },
    );
    return ok;
  }

  /// The budget keys deleting [id] adds to Personal: the book's keys that
  /// Personal does not already have (Personal keeps its own value on a clash).
  /// Read it before [deleteLedger] and pass it to [restoreLedger].
  Set<String> budgetKeysMergedByDelete(String id) {
    final personal = ledgerOf(kPersonalLedgerId).budgets;
    return {
      for (final k in ledgerOf(id).budgets.keys)
        if (!personal.containsKey(k)) k,
    };
  }

  /// Deletes a custom ledger, moving its entries, loans and budgets to
  /// Personal. The two built-in books can never be deleted.
  Future<bool> deleteLedger(String id) async {
    if (isBuiltInLedgerId(id)) return false;
    final removed = ledgerOf(id);
    if (!_ledgers.any((l) => l.id == id)) return false;
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    _ledgers = normalizeLedgers([
      for (final l in _ledgers)
        if (l.id != id)
          l.id == kPersonalLedgerId
              ? l.copyWith(budgets: {...removed.budgets, ...l.budgets})
              : l,
    ]);
    final movedTxns = <String>[];
    transactions = [
      for (final t in transactions)
        if (t.ledgerId == id)
          () {
            movedTxns.add(t.id);
            return t.copyWith(ledgerId: kPersonalLedgerId);
          }()
        else
          t,
    ];
    final movedLoans = <Loan>[];
    loans = [
      for (final l in loans)
        if (l.ledgerId == id)
          () {
            final moved = l.copyWith(ledgerId: kPersonalLedgerId);
            movedLoans.add(moved);
            return moved;
          }()
        else
          l,
    ];
    final movedBills = _moveBills(
      (b) => b.ledgerId == id,
      (b) => b.copyWith(ledgerId: kPersonalLedgerId),
    );
    final movedGoals = _moveGoals((g) => g.ledgerId == id, kPersonalLedgerId);
    final prevCurrent = currentLedgerId;
    if (currentLedgerId == id) currentLedgerId = kPersonalLedgerId;
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) async {
      // Tombstone first: saveLedgers drops the ledger row wholesale, so a
      // crash after it would otherwise leave the book gone with no record of
      // the deletion. Moved entries and loans changed book: bump each one so
      // a later sync keeps them in Personal.
      await d.saveTombstone(_makeTomb(SyncType.ledger, id));
      await d.saveLedgers(_ledgers);
      await d.saveTransactions(transactions);
      for (final tid in movedTxns) {
        final rm = _bumpRev(SyncType.txn, tid);
        await d.saveRecordMeta(SyncType.txn, tid, rm.rev, rm.by);
      }
      for (final l in movedLoans) {
        final lm = _bumpRev(SyncType.loan, l.id);
        await d.upsertLoan(l, rev: lm.rev, by: lm.by);
      }
      await _saveMovedBills(d, movedBills);
      await _saveMovedGoals(d, movedGoals);
    });
    if (!ok) _backToLedger(prevCurrent);
    notifyListeners();
    if (movedBills.isNotEmpty) _billsChanged();
    return ok;
  }

  /// A change that moved the selected book was not saved: select it again.
  void _backToLedger(String id) {
    if (currentLedgerId == id) return;
    currentLedgerId = id;
    _saveAll();
  }

  // ---------- categories & budgets ----------

  /// The categories belonging to one add-form type, in saved order.
  List<Category> categoriesOf(String type) => [
    for (final c in categories)
      if (c.type == (type == 'income' ? 'income' : 'expense')) c,
  ];

  /// Adds the income seed set to older installs that only ever had expenses.
  /// Idempotent and safe to call when the Income tab is first opened.
  Future<void> ensureIncomeCategories() async {
    if (categories.any((c) => c.type == 'income')) return;
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    final otherAt = categories.indexWhere((c) => c.id == 'other');
    if (otherAt < 0) {
      categories.addAll(defaultIncomeCategories());
    } else {
      categories.insertAll(otherAt, defaultIncomeCategories());
    }
    _touch();
    await _persistDomain(before, prevUpdated, (d) async {
      for (final seed in defaultIncomeCategories()) {
        final rm = _bumpRev(SyncType.cat, seed.id);
        await d.saveRecordMeta(SyncType.cat, seed.id, rm.rev, rm.by);
      }
      await d.saveCategories(categories);
    });
    notifyListeners();
  }

  Future<String> addCategory(
    String name, {
    double budget = 0,
    String type = 'expense',
  }) async {
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    final newId = _uuid.v4();
    // Fresh look for user-created categories: first palette entry not
    // taken by an existing category, cycling through the pool when the
    // palette is exhausted. Deterministic, so sync replays stay identical.
    final usedColors = categories.map((c) => c.color).toSet();
    final newColor = kColorChoices.firstWhere(
      (k) => !usedColors.contains(k),
      orElse: () => kColorChoices[categories.length % kColorChoices.length],
    );
    final usedIcons = categories.map((c) => c.icon).toSet();
    final newIcon = kIconChoices
        .firstWhere(
          (i) => !usedIcons.contains(i.codePoint),
          orElse: () => kIconChoices[categories.length % kIconChoices.length],
        )
        .codePoint;
    categories.add(
      Category(
        id: newId,
        name: name,
        icon: newIcon,
        color: newColor,
        budget: budget,
        type: type == 'income' ? 'income' : 'expense',
      ),
    );
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) async {
      final rm = _bumpRev(SyncType.cat, newId);
      await d.saveCategories(categories);
      await d.saveRecordMeta(SyncType.cat, newId, rm.rev, rm.by);
    });
    notifyListeners();
    return ok ? newId : '';
  }

  /// Monthly budget for a category in a book. Personal still uses the legacy
  /// [Category.budget] field; other books use their own budget map. In the
  /// combined view (and without an explicit book) budgets are summed across
  /// every book — never double-counting, each book contributes once.
  double budgetFor(String categoryId, {String? ledgerId}) {
    if (ledgerId == null && _allAccounts) {
      var sum = 0.0;
      for (final l in _ledgers) {
        sum += _budgetInLedger(categoryId, l.id);
      }
      return roundMoney(sum);
    }
    return _budgetInLedger(categoryId, ledgerId ?? currentLedgerId);
  }

  double _budgetInLedger(String categoryId, String id) {
    if (id == kPersonalLedgerId) {
      for (final c in categories) {
        if (c.id == categoryId) return c.budget;
      }
      return 0;
    }
    for (final l in _ledgers) {
      if (l.id == id) return l.budgets[categoryId] ?? 0;
    }
    return 0;
  }

  /// The budgets set in one book (positive ones only), by category id.
  Map<String, double> budgetsIn(String ledgerId) => {
    for (final c in categories)
      if (c.type != 'income' && _budgetInLedger(c.id, ledgerId) > 0)
        c.id: _budgetInLedger(c.id, ledgerId),
  };

  /// What a book may spend in a month; 0 = no limit.
  double monthlyLimitOf(String ledgerId) {
    for (final l in _ledgers) {
      if (l.id == ledgerId) return l.monthlyLimit;
    }
    return 0;
  }

  /// Sets or (with 0) removes a book's monthly limit, without changing the
  /// selected book. [ledgerId] defaults to the current one.
  Future<bool> setMonthlyLimit(double limit, {String? ledgerId}) async {
    final id = ledgerId ?? currentLedgerId;
    if (!_ledgers.any((l) => l.id == id)) return true;
    final value = limit > 0 ? roundMoney(limit) : 0.0;
    if (monthlyLimitOf(id) == value) return true;
    final ok = await _writeLedgers(
      [
        for (final l in _ledgers)
          l.id == id ? l.copyWith(monthlyLimit: value) : l,
      ],
      (d) async {
        final rm = _bumpRev(SyncType.ledger, id);
        await d.saveRecordMeta(SyncType.ledger, id, rm.rev, rm.by);
      },
    );
    return ok;
  }

  /// Safe to spend in [period] for one book, or (no [ledgerId]) for the
  /// selection: All accounts adds up each book's own figure. A book with a
  /// monthly limit counts everything against it; one without counts only its
  /// budgeted categories.
  SafeToSpend safeToSpend({
    required Period period,
    required DateTime today,
    String? ledgerId,
  }) {
    SafeToSpend of(String id) {
      final limit = monthlyLimitOf(id);
      final budgets = limit > 0 ? const <String, double>{} : budgetsIn(id);
      return computeSafeToSpend(
        plan: limit > 0 ? limit : sumMoney(budgets.values),
        categories: limit > 0 ? null : budgets.keys.toSet(),
        expenses: transactions.where((t) => t.ledgerId == id),
        bills: bills.where((b) => b.ledgerId == id),
        period: period,
        today: today,
        paidFrom: transactions,
      );
    }

    if (ledgerId != null) return of(ledgerId);
    if (!_allAccounts) return of(currentLedgerId);
    return combineSafeToSpend(
      [for (final l in _ledgers) of(l.id)],
      period: period,
      today: today,
    );
  }

  /// Sets or (with 0) removes a category budget in one book, without changing
  /// the selected book. [ledgerId] defaults to the current one.
  Future<bool> setBudget(String id, double budget, {String? ledgerId}) async {
    if (!categories.any((c) => c.id == id)) return true;
    final book = ledgerId ?? currentLedgerId;
    if (book != kPersonalLedgerId) {
      if (!_ledgers.any((l) => l.id == book)) return true;
      final ledger = ledgerOf(book);
      final budgets = {...ledger.budgets};
      if (budget <= 0) {
        budgets.remove(id);
      } else {
        budgets[id] = budget;
      }
      return _writeLedgers(
        [
          for (final l in _ledgers)
            l.id == ledger.id ? l.copyWith(budgets: budgets) : l,
        ],
        (d) async {
          final rm = _bumpRev(SyncType.ledger, ledger.id);
          await d.saveRecordMeta(SyncType.ledger, ledger.id, rm.rev, rm.by);
        },
      );
    }
    final i = categories.indexWhere((c) => c.id == id);
    final c = categories[i];
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    categories[i] = Category(
      id: c.id,
      name: c.name,
      icon: c.icon,
      color: c.color,
      budget: budget,
      type: c.type,
    );
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) async {
      final rm = _bumpRev(SyncType.cat, id);
      await d.saveCategories(categories);
      await d.saveRecordMeta(SyncType.cat, id, rm.rev, rm.by);
    });
    notifyListeners();
    return ok;
  }

  /// Stores the emoji chosen in Edit category. The icon code point stays as
  /// the fallback for screens that need an [IconData].
  Future<void> setCategoryEmoji(String id, String emoji) async {
    if (!categories.any((c) => c.id == id) || emoji.trim().isEmpty) return;
    if (categoryEmoji[id] == emoji) return;
    categoryEmoji[id] = emoji;
    CategoryEmoji.values[id] = emoji;
    _saveAll();
    notifyListeners();
  }

  Future<void> clearCategoryEmoji(String id) async {
    if (categoryEmoji.remove(id) == null) return;
    CategoryEmoji.values.remove(id);
    _saveAll();
    notifyListeners();
  }

  /// Renames / re-icons / re-colors a category (budget optional).
  Future<bool> updateCategory(
    String id, {
    String? name,
    int? icon,
    int? color,
    double? budget,
  }) async {
    final i = categories.indexWhere((c) => c.id == id);
    if (i < 0) return true;
    final c = categories[i];
    final n = (name ?? c.name).trim();
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    categories[i] = Category(
      id: c.id,
      name: n.isEmpty ? c.name : n,
      icon: icon ?? c.icon,
      color: color ?? c.color,
      budget: currentLedgerId == kPersonalLedgerId
          ? budget ?? c.budget
          : c.budget,
      type: c.type,
    );
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) async {
      final rm = _bumpRev(SyncType.cat, id);
      await d.saveCategories(categories);
      await d.saveRecordMeta(SyncType.cat, id, rm.rev, rm.by);
    });
    notifyListeners();
    if (ok && budget != null && currentLedgerId != kPersonalLedgerId) {
      return setBudget(id, budget);
    }
    return ok;
  }

  /// Deletes a category (never 'other'); its entries move to Other.
  Future<bool> deleteCategory(String id) async {
    if (id == 'other') return false;
    if (!categories.any((c) => c.id == id)) return false;
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    categories.removeWhere((c) => c.id == id);
    // copyWith keeps every other field, the payment method (accountId) included.
    transactions = [
      for (final t in transactions)
        t.categoryId == id ? t.copyWith(categoryId: 'other') : t,
    ];
    final movedBills = _moveBills(
      (b) => b.categoryId == id,
      (b) => b.copyWith(categoryId: 'other'),
    );
    _sortTxns();
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) async {
      final tomb = _makeTomb(SyncType.cat, id);
      // Reassigned entries changed category: bump each moved one.
      final oldCat = {for (final t in before.transactions) t.id: t.categoryId};
      final moved = <String>[
        for (final t in transactions)
          if (t.categoryId == 'other' && oldCat[t.id] != 'other') t.id,
      ];
      // Tombstone first: saveCategories deletes the category row wholesale, so
      // a crash after it would otherwise leave the category gone with nothing
      // recording the deletion. See deleteTransaction.
      await d.saveTombstone(tomb);
      await d.saveCategories(categories);
      await d.saveTransactions(transactions);
      await _saveMovedBills(d, movedBills);
      for (final tid in moved) {
        final rm = _bumpRev(SyncType.txn, tid);
        await d.saveRecordMeta(SyncType.txn, tid, rm.rev, rm.by);
      }
    });
    if (ok && categoryEmoji.remove(id) != null) {
      CategoryEmoji.values.remove(id);
      _saveAll();
    }
    notifyListeners();
    if (movedBills.isNotEmpty) _billsChanged();
    return ok;
  }

  /// Moves a category up (delta -1) or down (+1) in the user order.
  Future<bool> moveCategory(String id, int delta) async {
    final i = categories.indexWhere((c) => c.id == id);
    final j = i + delta;
    if (i < 0 || j < 0 || j >= categories.length) return true;
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    final c = categories.removeAt(i);
    categories.insert(j, c);
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) async {
      await d.saveCategories(categories);
      await _saveMovedCategoryRevs(d, before);
    });
    notifyListeners();
    return ok;
  }

  /// Moves a category to an exact position (drag & drop, menu edges).
  /// Out-of-range positions clamp to the ends. When [type] is supplied the
  /// index is within that type only, so Expense and Income keep their own
  /// saved order; without it the index is global (legacy callers).
  Future<bool> moveCategoryTo(String id, int index, {String? type}) async {
    final i = categories.indexWhere((c) => c.id == id);
    if (i < 0) return true;
    int j = 0;
    String? targetId;
    bool forward = false;
    if (type == null) {
      j = index.clamp(0, categories.length - 1);
      if (i == j) return true;
    } else {
      final sameType = categoriesOf(type);
      final from = sameType.indexWhere((c) => c.id == id);
      if (from < 0 || sameType.isEmpty) return true;
      final to = index.clamp(0, sameType.length - 1);
      if (from == to) return true;
      forward = from < to;
      targetId = sameType[to].id;
    }
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    final c = categories.removeAt(i);
    if (targetId != null) {
      j = categories.indexWhere((item) => item.id == targetId);
      if (j < 0) {
        j = categories.length;
      } else if (forward) {
        j += 1;
      }
    }
    categories.insert(j, c);
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) async {
      await d.saveCategories(categories);
      await _saveMovedCategoryRevs(d, before);
    });
    notifyListeners();
    return ok;
  }

  /// Bumps revisions for categories whose list position changed (order is
  /// merged sync state, so reorder is an edit).
  Future<void> _saveMovedCategoryRevs(DomainStore d, DomainData before) async {
    final oldPos = <String, int>{};
    for (var k = 0; k < before.categories.length; k++) {
      oldPos[before.categories[k].id] = k;
    }
    for (var k = 0; k < categories.length; k++) {
      final id = categories[k].id;
      if (oldPos[id] != k) {
        final rm = _bumpRev(SyncType.cat, id);
        await d.saveRecordMeta(SyncType.cat, id, rm.rev, rm.by);
      }
    }
  }

  // ---------- lent-money ledger ----------

  Future<bool> addLoan({
    required String person,
    required double amount,
    required DateTime date,
    String note = '',
    DateTime? due,
    String? ledgerId,
  }) async {
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    final newId = _uuid.v4();
    loans.add(
      Loan(
        id: newId,
        person: person,
        lent: amount,
        dateLent: date.millisecondsSinceEpoch,
        dueDate: due?.millisecondsSinceEpoch,
        note: note,
        kind: 'lent',
        ledgerId: ledgerId ?? currentLedgerId,
      ),
    );
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) {
      final rm = _bumpRev(SyncType.loan, newId);
      return d.upsertLoan(loans.last, rev: rm.rev, by: rm.by);
    });
    notifyListeners();
    _loansChanged();
    return ok;
  }

  /// Money you took from someone. Same ledger math, opposite direction.
  Future<bool> addBorrow({
    required String person,
    required double amount,
    required DateTime date,
    String note = '',
    DateTime? due,
    String? ledgerId,
  }) async {
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    final newId = _uuid.v4();
    loans.add(
      Loan(
        id: newId,
        person: person,
        lent: amount,
        dateLent: date.millisecondsSinceEpoch,
        dueDate: due?.millisecondsSinceEpoch,
        note: note,
        kind: 'borrowed',
        ledgerId: ledgerId ?? currentLedgerId,
      ),
    );
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) {
      final rm = _bumpRev(SyncType.loan, newId);
      return d.upsertLoan(loans.last, rev: rm.rev, by: rm.by);
    });
    notifyListeners();
    _loansChanged();
    return ok;
  }

  /// Corrects what was entered for a loan. Its repayments, top-ups, reminder
  /// and split link stay.
  Future<bool> updateLoan(
    String loanId, {
    required String person,
    required double amount,
    required DateTime date,
    required String note,
    required bool borrowed,
    required String ledgerId,
  }) async {
    final i = loans.indexWhere((l) => l.id == loanId);
    if (i < 0) return true;
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    final next = loans[i].copyWith(
      person: person,
      lent: amount,
      dateLent: date.millisecondsSinceEpoch,
      note: note,
      kind: borrowed ? 'borrowed' : 'lent',
      ledgerId: ledgerId,
    );
    loans[i] = next;
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) {
      final rm = _bumpRev(SyncType.loan, loanId);
      return d.upsertLoan(next, rev: rm.rev, by: rm.by);
    });
    notifyListeners();
    _loansChanged();
    return ok;
  }

  /// One-time reminder moment (null = off). Past moments fire nothing.
  Future<bool> setReminderAt(String loanId, DateTime? when) async {
    final i = loans.indexWhere((l) => l.id == loanId);
    if (i < 0) return true;
    final l = loans[i];
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    loans[i] = Loan(
      id: l.id,
      person: l.person,
      lent: l.lent,
      dateLent: l.dateLent,
      dueDate: l.dueDate,
      note: l.note,
      repayments: l.repayments,
      topups: l.topups,
      kind: l.kind,
      remindAt: when?.millisecondsSinceEpoch ?? 0,
      ledgerId: l.ledgerId,
      splitOf: l.splitOf,
    );
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) {
      final rm = _bumpRev(SyncType.loan, loanId);
      return d.upsertLoan(loans[i], rev: rm.rev, by: rm.by);
    });
    notifyListeners();
    _loansChanged();
    return ok;
  }

  Future<bool> addRepayment(
    String loanId,
    double amount,
    DateTime date,
    String note,
  ) async {
    final i = loans.indexWhere((l) => l.id == loanId);
    if (i < 0) return true;
    final l = loans[i];
    final reps = List<Repayment>.from(l.repayments);
    final newRepId = _uuid.v4();
    reps.add(
      Repayment(
        id: newRepId,
        amount: amount,
        date: date.millisecondsSinceEpoch,
        note: note,
      ),
    );
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    loans[i] = Loan(
      id: l.id,
      person: l.person,
      lent: l.lent,
      dateLent: l.dateLent,
      dueDate: l.dueDate,
      note: l.note,
      repayments: reps,
      topups: l.topups,
      kind: l.kind,
      remindAt: l.remindAt,
      ledgerId: l.ledgerId,
      splitOf: l.splitOf,
    );
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) async {
      final rm = _bumpRev(SyncType.loan, loanId);
      await d.upsertLoan(loans[i], rev: rm.rev, by: rm.by);
      final cm = _bumpRev(SyncType.repay, newRepId);
      await d.saveRecordMeta(SyncType.repay, newRepId, cm.rev, cm.by);
    });
    notifyListeners();
    _loansChanged();
    return ok;
  }

  /// Lend more money to the same person (top-up). Mirrors repayments:
  /// raises pending instead of lowering it.
  Future<bool> lendMore(
    String loanId,
    double amount,
    DateTime date,
    String note,
  ) async {
    final i = loans.indexWhere((l) => l.id == loanId);
    if (i < 0) return true;
    final l = loans[i];
    final tops = List<Topup>.from(l.topups);
    final newTopId = _uuid.v4();
    tops.add(
      Topup(
        id: newTopId,
        amount: amount,
        date: date.millisecondsSinceEpoch,
        note: note,
      ),
    );
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    loans[i] = Loan(
      id: l.id,
      person: l.person,
      lent: l.lent,
      dateLent: l.dateLent,
      dueDate: l.dueDate,
      note: l.note,
      repayments: l.repayments,
      topups: tops,
      kind: l.kind,
      remindAt: l.remindAt,
      ledgerId: l.ledgerId,
      splitOf: l.splitOf,
    );
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) async {
      final rm = _bumpRev(SyncType.loan, loanId);
      await d.upsertLoan(loans[i], rev: rm.rev, by: rm.by);
      final cm = _bumpRev(SyncType.topup, newTopId);
      await d.saveRecordMeta(SyncType.topup, newTopId, cm.rev, cm.by);
    });
    notifyListeners();
    _loansChanged();
    return ok;
  }

  Future<bool> deleteLoan(String id) async {
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    loans.removeWhere((l) => l.id == id);
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) async {
      final tomb = _makeTomb(SyncType.loan, id);
      // Tombstone first, then the row -- see deleteTransaction.
      await d.saveTombstone(tomb);
      await d.deleteLoan(id);
    });
    notifyListeners();
    _loansChanged();
    return ok;
  }

  // ---------- bills ----------

  /// Bills of the active books (all books when All accounts is active).
  List<Bill> get ledgerBills => List<Bill>.unmodifiable(
    _allAccounts ? bills : bills.where((b) => b.ledgerId == currentLedgerId),
  );

  /// Whether a bill still to come is paid with this method, which keeps it. A
  /// finished bill does not: it is no longer listed, so it could not be changed.
  bool accountPaysBill(String accountId) => bills.any(
    (b) =>
        b.effectiveAccountId == accountId &&
        nextOpenDue(b, transactions, today: DateTime.now()) != null,
  );

  /// Fired after anything that can change what is due, so the UI can refresh
  /// OS reminders.
  void Function()? onBillsChanged;

  void _billsChanged() {
    final f = onBillsChanged;
    if (f != null) f();
  }

  /// Rewrites the bills [test] picks, in memory. Returns the new versions for
  /// [_saveMovedBills].
  List<Bill> _moveBills(
    bool Function(Bill) test,
    Bill Function(Bill) change,
  ) {
    final moved = <Bill>[];
    bills = [
      for (final b in bills)
        if (test(b))
          () {
            final next = change(b);
            moved.add(next);
            return next;
          }()
        else
          b,
    ];
    return moved;
  }

  Future<void> _saveMovedBills(DomainStore d, List<Bill> moved) async {
    for (final b in moved) {
      final rm = _bumpRev(SyncType.bill, b.id);
      await d.upsertBill(b, rev: rm.rev, by: rm.by);
    }
  }

  /// Returns the new bill's id, or null when saving failed.
  Future<String?> addBill({
    required String name,
    required double amount,
    required String categoryId,
    required String anchor,
    String mode = 'cash',
    String accountId = '',
    String repeat = 'month',
    String cal = 'ad',
    int remindDays = 1,
    int remindMinute = kBillDefaultRemindMinute,
    String? ledgerId,
    String note = '',
    int every = 1,
    String? endDate,
    int? endCount,
    String iconType = '',
    String iconValue = '',
  }) async {
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    var bill = Bill(
      id: _uuid.v4(),
      ledgerId: ledgerId ?? currentLedgerId,
      name: name,
      amount: amount,
      categoryId: categoryId,
      mode: mode,
      accountId: accountId,
      repeat: repeat,
      cal: cal,
      anchor: anchor,
      remindDays: remindDays,
      remindMinute: remindMinute,
      createdAt: DateTime.now().millisecondsSinceEpoch,
      note: note.trim(),
      every: every,
      endDate: endDate,
      endCount: endCount,
      iconType: iconType,
      iconValue: iconValue,
    );
    bill = _cleanBill(bill);
    bills.add(bill);
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) {
      final rm = _bumpRev(SyncType.bill, bill.id);
      return d.upsertBill(bill, rev: rm.rev, by: rm.by);
    });
    notifyListeners();
    _billsChanged();
    return ok ? bill.id : null;
  }

  Bill _cleanBill(Bill b) {
    final emoji = b.iconType == kAccountIconTypeEmoji;
    final icon = emoji ? singleAccountEmoji(b.iconValue) : b.iconValue.trim();
    return b.copyWith(
      every: b.every.clamp(1, kBillMaxEvery),
      endDate: optionalIsoDate(b.endDate),
      endCount: (b.endCount ?? 0) > 0 ? b.endCount : null,
      // Nothing chosen is stored as two empty strings: the category's icon.
      iconType: icon.isEmpty
          ? ''
          : (emoji ? kAccountIconTypeEmoji : kAccountIconTypeIcon),
      iconValue: icon,
    );
  }

  Bill? billById(String id) {
    for (final b in bills) {
      if (b.id == id) return b;
    }
    return null;
  }

  /// The paid and skipped cycles of a bill, newest first.
  List<BillHistoryEntry> billHistoryOf(String id) {
    for (final b in bills) {
      if (b.id == id) return billHistory(b, transactions);
    }
    return const [];
  }

  /// Replaces the bill with the same id. False when unknown or not saved.
  Future<bool> updateBill(Bill next) async {
    final i = bills.indexWhere((b) => b.id == next.id);
    if (i < 0) return false;
    final bill = _cleanBill(next);
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    bills[i] = bill;
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) {
      final rm = _bumpRev(SyncType.bill, bill.id);
      return d.upsertBill(bill, rev: rm.rev, by: rm.by);
    });
    notifyListeners();
    _billsChanged();
    return ok;
  }

  /// Entries the bill already paid are kept.
  Future<bool> deleteBill(String id) async {
    if (!bills.any((b) => b.id == id)) return true;
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    bills.removeWhere((b) => b.id == id);
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) async {
      // Tombstone first, then the row -- see deleteTransaction.
      await d.saveTombstone(_makeTomb(SyncType.bill, id));
      await d.deleteBill(id);
    });
    notifyListeners();
    _billsChanged();
    return ok;
  }

  /// Undo of [deleteBill].
  Future<bool> restoreBill(Bill bill, {required int index}) async {
    if (bills.any((b) => b.id == bill.id)) return true;
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    _insertAt(bills, index, bill);
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) async {
      final rm = _reviveRev(SyncType.bill, bill.id);
      await d.upsertBill(bill, rev: rm.rev, by: rm.by);
      await d.deleteTombstone(SyncType.bill, bill.id);
    });
    notifyListeners();
    _billsChanged();
    return ok;
  }

  Future<void> skipBill(String id, DateTime due) async {
    final i = bills.indexWhere((b) => b.id == id);
    if (i < 0 || isBillSkipped(bills[i], due)) return;
    await updateBill(
      bills[i].copyWith(
        skips: normalizedSkips([...bills[i].skips, isoDay(due)]),
      ),
    );
  }

  Future<void> unskipBill(String id, DateTime due) async {
    final i = bills.indexWhere((b) => b.id == id);
    if (i < 0 || !isBillSkipped(bills[i], due)) return;
    final bill = bills[i];
    final key = billCycleKey(bill, due);
    await updateBill(
      bill.copyWith(
        skips: [
          for (final s in bill.skips)
            if (parseIsoDay(s) case final d?
                when billCycleKey(bill, d) != key)
              s,
        ],
      ),
    );
  }

  /// Records the one expense that pays [due] of bill [id] and returns its id.
  /// Null when the bill is unknown, that cycle is already paid (so a double
  /// tap cannot pay twice) or saving failed. A different [amount] becomes the
  /// bill's amount, so the next Pay starts from what was paid last.
  /// [accountId] is the payment method used this time (default: the bill's);
  /// the bill keeps its own.
  Future<String?> payBill(
    String id,
    DateTime due, {
    double? amount,
    DateTime? date,
    String? accountId,
  }) async {
    final i = bills.indexWhere((b) => b.id == id);
    if (i < 0) return null;
    final bill = bills[i];
    if (isBillPaid(bill, due, transactions)) return null;
    final txnId = _uuid.v4();
    final ok = await addTransaction(
      id: txnId,
      type: 'expense',
      amount: amount ?? bill.amount,
      categoryId: bill.categoryId,
      date: date ?? DateTime.now(),
      note: bill.name,
      mode: accountId == null
          ? bill.mode
          : modeForAccountType(accountOf(accountId).type),
      accountId: accountId ?? bill.accountId,
      ledgerId: bill.ledgerId,
      billId: bill.id,
      billDue: isoDay(due),
    );
    if (!ok) return null;
    if (amount != null && amount > 0 && !sameMoney(amount, bill.amount)) {
      // The stored bill, so a skip made meanwhile is kept.
      final stored = billById(id);
      if (stored != null) await updateBill(stored.copyWith(amount: amount));
    }
    return txnId;
  }

  // ---------- goals ----------

  /// Goals of the active books (all books when All accounts is active).
  List<Goal> get ledgerGoals => _sortedGoals(
    (g) => _allAccounts || g.ledgerId == currentLedgerId,
  );

  /// One book's goals, oldest first.
  List<Goal> goalsFor(String ledgerId) =>
      _sortedGoals((g) => g.ledgerId == ledgerId);

  List<Goal> _sortedGoals(bool Function(Goal) test) =>
      [
        for (final g in goals)
          if (!g.archived && test(g)) g,
      ]..sort((a, b) {
        final c = a.createdAt.compareTo(b.createdAt);
        return c != 0 ? c : a.id.compareTo(b.id);
      });

  /// A goal's moves, newest first.
  List<GoalMove> movesOf(String goalId) =>
      [
        for (final m in goalMoves)
          if (m.goalId == goalId) m,
      ]..sort((a, b) {
        final c = b.date.compareTo(a.date);
        return c != 0 ? c : b.id.compareTo(a.id);
      });

  double goalSavedOf(String goalId) => goalSaved(goalId, goalMoves);

  /// What to set aside each month, in the app calendar. Null when the goal is
  /// unknown, has no date or is reached.
  double? goalMonthlyNeededOf(String goalId, {DateTime? today}) {
    for (final g in goals) {
      if (g.id != goalId) continue;
      return goalMonthlyNeeded(
        target: g.target,
        saved: goalSavedOf(goalId),
        targetDate: g.targetDate,
        today: today ?? DateTime.now(),
        isBs: calendarSystem == 'bs',
      );
    }
    return null;
  }

  /// Returns the new goal's id, or null when the name is empty, the target is
  /// not above 0 or saving failed.
  Future<String?> addGoal({
    required String name,
    required double target,
    String? ledgerId,
    String iconType = kAccountIconTypeIcon,
    String iconValue = '',
    int color = 0,
    String? targetDate,
  }) async {
    final clean = name.trim();
    if (clean.isEmpty || moneyCents(target) <= 0) return null;
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    final goal = Goal(
      id: _uuid.v4(),
      ledgerId: ledgerId ?? currentLedgerId,
      name: clean,
      iconType: iconType,
      iconValue: iconValue,
      color: color,
      target: roundMoney(target),
      targetDate: optionalIsoDate(targetDate),
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    goals = [...goals, goal];
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) {
      final rm = _bumpRev(SyncType.goal, goal.id);
      return d.upsertGoal(goal, rev: rm.rev, by: rm.by);
    });
    notifyListeners();
    return ok ? goal.id : null;
  }

  /// Replaces the goal with the same id. False when unknown, invalid or not
  /// saved.
  Future<bool> updateGoal(Goal goal) async {
    final i = goals.indexWhere((g) => g.id == goal.id);
    if (i < 0 || goal.name.trim().isEmpty || moneyCents(goal.target) <= 0) {
      return false;
    }
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    goals = [...goals]..[i] = goal;
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) {
      final rm = _bumpRev(SyncType.goal, goal.id);
      return d.upsertGoal(goal, rev: rm.rev, by: rm.by);
    });
    notifyListeners();
    return ok;
  }

  /// Deletes a goal and its moves. Read [movesOf] first to offer Undo.
  Future<bool> deleteGoal(String id) async {
    if (!goals.any((g) => g.id == id)) return true;
    final moves = movesOf(id);
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    goals = [
      for (final g in goals)
        if (g.id != id) g,
    ];
    goalMoves = [
      for (final m in goalMoves)
        if (m.goalId != id) m,
    ];
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) async {
      // Tombstones first, then the rows -- see deleteTransaction.
      await d.saveTombstone(_makeTomb(SyncType.goal, id));
      await d.deleteGoal(id);
      for (final m in moves) {
        await d.saveTombstone(_makeTomb(SyncType.goalMove, m.id));
        await d.deleteGoalMove(m.id);
      }
    });
    notifyListeners();
    return ok;
  }

  /// Undo of [deleteGoal].
  Future<bool> restoreGoal(
    Goal goal, {
    required int index,
    List<GoalMove> moves = const [],
  }) async {
    if (goals.any((g) => g.id == goal.id)) return true;
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    goals = [...goals];
    _insertAt(goals, index, goal);
    goalMoves = [...goalMoves, ...moves];
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) async {
      final rm = _reviveRev(SyncType.goal, goal.id);
      await d.upsertGoal(goal, rev: rm.rev, by: rm.by);
      await d.deleteTombstone(SyncType.goal, goal.id);
      for (final m in moves) {
        final mm = _reviveRev(SyncType.goalMove, m.id);
        await d.upsertGoalMove(m, rev: mm.rev, by: mm.by);
        await d.deleteTombstone(SyncType.goalMove, m.id);
      }
    });
    notifyListeners();
    return ok;
  }

  /// The goal's balance in paisa, without the never-below-0 floor.
  int _goalCents(String goalId, {String? without}) {
    var cents = 0;
    for (final m in goalMoves) {
      if (m.goalId == goalId && m.id != without) cents += moneyCents(m.amount);
    }
    return cents;
  }

  /// Puts money in (positive [amount]) or takes it out (negative). Returns the
  /// move's id, or null when the goal is unknown, the amount is 0, taking out
  /// more than is saved, or saving failed. Never an expense or income.
  Future<String?> addGoalMove(
    String goalId,
    double amount, {
    DateTime? date,
    String note = '',
  }) async {
    final cents = moneyCents(amount);
    if (cents == 0 || !goals.any((g) => g.id == goalId)) return null;
    if (cents < 0 && moneyCents(goalSavedOf(goalId)) + cents < 0) return null;
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    final move = GoalMove(
      id: _uuid.v4(),
      goalId: goalId,
      amount: cents / 100,
      date: (date ?? DateTime.now()).millisecondsSinceEpoch,
      note: note.trim(),
    );
    goalMoves = [...goalMoves, move];
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) {
      final rm = _bumpRev(SyncType.goalMove, move.id);
      return d.upsertGoalMove(move, rev: rm.rev, by: rm.by);
    });
    notifyListeners();
    return ok ? move.id : null;
  }

  /// False when unknown, when removing it would leave less than was taken out,
  /// or when not saved.
  Future<bool> deleteGoalMove(String id) async {
    final i = goalMoves.indexWhere((m) => m.id == id);
    if (i < 0) return false;
    if (_goalCents(goalMoves[i].goalId, without: id) < 0) return false;
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    goalMoves = [
      for (final m in goalMoves)
        if (m.id != id) m,
    ];
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) async {
      await d.saveTombstone(_makeTomb(SyncType.goalMove, id));
      await d.deleteGoalMove(id);
    });
    notifyListeners();
    return ok;
  }

  /// Undo of [deleteGoalMove].
  Future<bool> restoreGoalMove(GoalMove move) async {
    if (goalMoves.any((m) => m.id == move.id)) return false;
    if (!goals.any((g) => g.id == move.goalId)) return false;
    if (_goalCents(move.goalId) + moneyCents(move.amount) < 0) return false;
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    goalMoves = [...goalMoves, move];
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) async {
      final rm = _reviveRev(SyncType.goalMove, move.id);
      await d.upsertGoalMove(move, rev: rm.rev, by: rm.by);
      await d.deleteTombstone(SyncType.goalMove, move.id);
    });
    notifyListeners();
    return ok;
  }

  /// Moves the goals [test] picks to another book, in memory. Returns the new
  /// versions for [_saveMovedGoals].
  List<Goal> _moveGoals(bool Function(Goal) test, String ledgerId) {
    final moved = <Goal>[];
    goals = [
      for (final g in goals)
        if (test(g))
          () {
            final next = g.copyWith(ledgerId: ledgerId);
            moved.add(next);
            return next;
          }()
        else
          g,
    ];
    return moved;
  }

  Future<void> _saveMovedGoals(DomainStore d, List<Goal> moved) async {
    for (final g in moved) {
      final rm = _bumpRev(SyncType.goal, g.id);
      await d.upsertGoal(g, rev: rm.rev, by: rm.by);
    }
  }

  // ---------- split with ----------

  /// The loans created by splitting [txnId], in creation order.
  List<Loan> splitsOf(String txnId) => [
    for (final l in loans)
      if (l.splitOf == txnId) l,
  ];

  static String _personKey(String name) => name.trim().toLowerCase();

  /// Existing split loans that [parts] would remove and that already have
  /// repayments or top-ups. The caller confirms before saving with them.
  List<Loan> splitRemovalsWithActivity(String txnId, List<SplitPart> parts) {
    final keep = {for (final p in parts) _personKey(p.person)};
    return [
      for (final l in splitsOf(txnId))
        if (!keep.contains(_personKey(l.person)) &&
            (l.repayments.isNotEmpty || l.topups.isNotEmpty))
          l,
    ];
  }

  /// Creates, updates and removes the lent-out loans of an expense's split so
  /// they match [parts] (one per person). The transaction itself is never
  /// changed. Returns false, changing nothing, when the transaction is
  /// missing or not an expense, a part is empty or repeated, the parts add up
  /// to more than the amount, a person with repayments would be removed
  /// without [confirmRemovals], or persisting failed.
  Future<bool> splitTransaction(
    String txnId,
    List<SplitPart> parts, {
    bool confirmRemovals = false,
  }) async {
    final ti = transactions.indexWhere((t) => t.id == txnId);
    if (ti < 0) return false;
    final txn = transactions[ti];
    if (txn.type != 'expense') return false;
    final seen = <String>{};
    var cents = 0;
    for (final p in parts) {
      final key = _personKey(p.person);
      if (key.isEmpty || moneyCents(p.amount) <= 0 || !seen.add(key)) {
        return false;
      }
      cents += moneyCents(p.amount);
    }
    if (cents > moneyCents(txn.amount)) return false;
    if (!confirmRemovals &&
        splitRemovalsWithActivity(txnId, parts).isNotEmpty) {
      return false;
    }

    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    final existing = {for (final l in splitsOf(txnId)) _personKey(l.person): l};
    final cat = categoryOf(txn.categoryId);
    final what = txn.note.trim().isEmpty ? cat.name : txn.note.trim();
    final upserted = <String>[];
    for (final p in parts) {
      final key = _personKey(p.person);
      final old = existing.remove(key);
      if (old != null) {
        final i = loans.indexWhere((l) => l.id == old.id);
        loans[i] = old.copyWith(person: p.person.trim(), lent: p.amount);
        upserted.add(old.id);
      } else {
        final id = _uuid.v4();
        loans.add(
          Loan(
            id: id,
            person: p.person.trim(),
            lent: p.amount,
            dateLent: txn.date,
            note: 'Split · $what',
            kind: 'lent',
            ledgerId: txn.ledgerId,
            splitOf: txnId,
          ),
        );
        upserted.add(id);
      }
    }
    final removed = existing.values.toList();
    final removedIds = {for (final l in removed) l.id};
    loans.removeWhere((l) => removedIds.contains(l.id));
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) async {
      for (final id in upserted) {
        final rm = _bumpRev(SyncType.loan, id);
        await d.upsertLoan(
          loans.firstWhere((l) => l.id == id),
          rev: rm.rev,
          by: rm.by,
        );
      }
      for (final l in removed) {
        await d.saveTombstone(_makeTomb(SyncType.loan, l.id));
        await d.deleteLoan(l.id);
      }
    });
    notifyListeners();
    _loansChanged();
    return ok;
  }

  /// A bill you paid and shared outside a group: the expense, then its split.
  /// Trying again with the same [id] does not add the expense twice.
  Future<bool> addSplitBill({
    required String id,
    required double amount,
    required String categoryId,
    required DateTime date,
    required String note,
    required String mode,
    required String accountId,
    required List<SplitPart> parts,
  }) async {
    if (!transactions.any((t) => t.id == id)) {
      final ok = await addTransaction(
        id: id,
        type: 'expense',
        amount: amount,
        categoryId: categoryId,
        date: date,
        note: note,
        mode: mode,
        accountId: accountId,
      );
      if (!ok) return false;
    }
    return splitTransaction(id, parts);
  }

  /// Fired after any loan mutation so the UI can refresh OS reminders.
  /// Null in tests. Never awaited - reminders are best-effort.
  void Function()? onLoansChanged;

  void _loansChanged() {
    final f = onLoansChanged;
    if (f != null) f();
  }

  /// Lent out, still to receive.
  double get pendingLoansTotal {
    var sum = 0.0;
    for (final l in ledgerLoans) {
      if (!l.settled && !l.isBorrowed) sum += l.pending;
    }
    return roundMoney(sum);
  }

  /// Borrowed, still to return.
  double get pendingBorrowedTotal {
    var sum = 0.0;
    for (final l in ledgerLoans) {
      if (!l.settled && l.isBorrowed) sum += l.pending;
    }
    return roundMoney(sum);
  }

  // ---------- aggregates ----------

  // Memoized monthly analytics (Phase 6): the dashboard calls all three
  // aggregates on every build, and the historical triple-scan rebuilt
  // DateTimes per transaction per call (~1.4s at 50k). Keyed on
  // updatedAt, which every data mutation touches, so settings-only
  // rebuilds (theme, navigation) reuse the cached summary for free.
  String _analyticsKey = '';
  MonthlyAnalytics? _analyticsCache;

  MonthlyAnalytics monthly(DateTime month) {
    final period = appCalendar.periodOf(month);
    final key = '$updatedAt|$_scopeKey|$calendarSystem|${period.index}';
    final hit = _analyticsCache;
    if (hit != null && _analyticsKey == key) return hit;
    final fresh = computeMonthlyAnalytics(
      ledgerTransactions,
      month,
      periodStart: period.start,
      periodEnd: period.end,
    );
    _analyticsKey = key;
    _analyticsCache = fresh;
    return fresh;
  }

  List<Txn> monthTxns(DateTime month) {
    final period = appCalendar.periodOf(month);
    final start = period.start.millisecondsSinceEpoch;
    final end = period.end.millisecondsSinceEpoch;
    return ledgerTransactions
        .where((t) => t.date >= start && t.date < end)
        .toList(growable: false);
  }

  double monthSpend(DateTime month) => monthly(month).spend;

  double monthIncome(DateTime month) => monthly(month).income;

  Map<String, double> spendByCategory(DateTime month) =>
      Map.of(monthly(month).byCategory);

  // Memoized Insights summaries. The key is the data revision (updatedAt)
  // plus the period; clearing the map on a revision change keeps every
  // period cached while settings-only rebuilds reuse the last result.
  // The day is part of the revision because the per-day average depends on
  // how much of the window has elapsed.
  String _insightsRevision = '';
  final Map<InsightPeriod, InsightsAnalytics> _insightsCache = {};
  final Map<InsightPeriod, HowYouPay> _howYouPayCache = {};

  void _ensureInsightsRevision() {
    final now = DateTime.now();
    final revision =
        '$updatedAt|$_scopeKey|$calendarSystem|${now.year}-${now.month}-${now.day}';
    if (_insightsRevision == revision) return;
    _insightsRevision = revision;
    _insightsCache.clear();
    _howYouPayCache.clear();
  }

  InsightsAnalytics insights(InsightPeriod period) {
    _ensureInsightsRevision();
    final now = DateTime.now();
    return _insightsCache.putIfAbsent(
      period,
      () => computeInsights(
        ledgerTransactions,
        now,
        period,
        asOf: now,
        calendar: appCalendar,
      ),
    );
  }

  /// Memoized account split for the "How you pay" card. Uses the same
  /// window and revision as [insights], so both cards always agree.
  HowYouPay howYouPay(InsightPeriod period) {
    _ensureInsightsRevision();
    final window = insights(period);
    return _howYouPayCache.putIfAbsent(
      period,
      () => computeHowYouPay(
        ledgerTransactions,
        start: window.start,
        end: window.end,
        accounts: accounts,
        accountIdFor: (t) => t.accountId.isEmpty
            ? accountIdForModeOrDefault(t.mode)
            : t.accountId,
      ),
    );
  }

  // ---------- event projects ----------

  Project projectOf(String id) {
    for (final e in projects) {
      if (e.id == id) return e;
    }
    return Project(id: '', name: 'No event', created: 0);
  }

  /// Creates an event project and returns its id (for inline creation).
  Future<String> addProject(String name, String note) async {
    final id = _uuid.v4();
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    projects.add(
      Project(
        id: id,
        name: name,
        note: note,
        created: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) {
      final rm = _bumpRev(SyncType.proj, id);
      return d.upsertProject(projects.last, rev: rm.rev, by: rm.by);
    });
    notifyListeners();
    return ok ? id : '';
  }

  /// Renames / re-icons / re-colors an event.
  Future<bool> updateProject(
    String id, {
    String? name,
    String? note,
    int? icon,
    int? color,
  }) async {
    final i = projects.indexWhere((e) => e.id == id);
    if (i < 0) return true;
    final p = projects[i];
    final n = (name ?? p.name).trim();
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    projects[i] = Project(
      id: p.id,
      name: n.isEmpty ? p.name : n,
      note: note ?? p.note,
      created: p.created,
      icon: icon ?? p.icon,
      color: color ?? p.color,
    );
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) {
      final rm = _bumpRev(SyncType.proj, id);
      return d.upsertProject(projects[i], rev: rm.rev, by: rm.by);
    });
    notifyListeners();
    return ok;
  }

  Future<bool> deleteProject(String id) async {
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    projects.removeWhere((e) => e.id == id);
    // copyWith keeps every other field, the payment method (accountId) included.
    transactions = [
      for (final t in transactions)
        t.projectId == id ? t.copyWith(projectId: '') : t,
    ];
    _sortTxns();
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) async {
      final tomb = _makeTomb(SyncType.proj, id);
      // Untagged entries changed project: bump each moved one.
      final oldProj = {for (final t in before.transactions) t.id: t.projectId};
      final moved = <String>[
        for (final t in transactions)
          if (t.projectId.isEmpty && oldProj[t.id] == id) t.id,
      ];
      // Tombstone first: a crash after deleteProject would otherwise leave the
      // project gone with nothing recording the deletion. See deleteTransaction.
      await d.saveTombstone(tomb);
      await d.deleteProject(id);
      await d.saveTransactions(transactions);
      for (final tid in moved) {
        final rm = _bumpRev(SyncType.txn, tid);
        await d.saveRecordMeta(SyncType.txn, tid, rm.rev, rm.by);
      }
    });
    notifyListeners();
    return ok;
  }

  List<Txn> projectTxns(String id) =>
      ledgerTransactions.where((t) => t.projectId == id).toList();

  double projectSpend(String id) {
    var sum = 0.0;
    for (final t in ledgerTransactions) {
      if (t.projectId == id && t.isExpense) sum += t.amount;
    }
    return roundMoney(sum);
  }

  // ---------- phone-local bill groups ----------

  /// New shares arrive from the split form without an id; give them stable
  /// local ids before the wholesale group write.
  List<GroupShare> _shareIds(List<GroupShare> shares) => [
    for (final s in shares)
      if (s.id.isEmpty)
        GroupShare(
          id: _uuid.v4(),
          memberId: s.memberId,
          amount: s.amount,
          weight: s.weight,
        )
      else
        s,
  ];

  Future<bool> _writeGroups(List<Group> next) async {
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    groups = next;
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) async {
      await d.saveGroups(next);
    });
    // A failed write has already told the listeners.
    if (ok) notifyListeners();
    return ok;
  }

  /// Creates a group with "You" pre-added and the given extra member names.
  Future<String> addGroup(
    String name, {
    List<String> memberNames = const [],
    String kind = '',
  }) async {
    final clean = name.trim();
    if (clean.isEmpty) return '';
    final now = DateTime.now().millisecondsSinceEpoch;
    final members = <GroupMember>[
      const GroupMember(id: kYouMemberId, name: kYouMemberName),
    ];
    final seen = <String>{kYouMemberName.toLowerCase()};
    for (final raw in memberNames) {
      final n = raw.trim();
      if (n.isEmpty || !seen.add(n.toLowerCase())) continue;
      members.add(GroupMember(id: _uuid.v4(), name: n));
    }
    final group = Group(
      id: _uuid.v4(),
      name: clean,
      createdAt: now,
      members: members,
      kind: kind,
    );
    final ok = await _writeGroups([...groups, group]);
    return ok ? group.id : '';
  }

  // ---------- group types ----------

  /// The type a group stores, or Other when it has none or it was deleted.
  GroupKind groupKindOf(String id) {
    for (final k in groupKinds) {
      if (k.id == id) return k;
    }
    return groupKinds.firstWhere(
      (k) => k.id == kGroupOther,
      orElse: () => kOtherGroupKind,
    );
  }

  void _commitGroupKinds(List<GroupKind> kinds) {
    _groupKinds = kinds;
    _saveAll();
    notifyListeners();
  }

  /// Returns the new type's id. Without a colour it takes the first unused one.
  String addGroupKind(
    String name, {
    int icon = 0,
    int? color,
    String emoji = '',
  }) {
    final used = {for (final k in groupKinds) k.color};
    final kind = GroupKind(
      id: _uuid.v4(),
      name: name.trim(),
      icon: icon,
      color:
          color ??
          kColorChoices.firstWhere(
            (c) => !used.contains(c),
            orElse: () =>
                kColorChoices[groupKinds.length % kColorChoices.length],
          ),
      emoji: emoji,
    );
    // New types go before Other, which stays last unless moved.
    final next = [...groupKinds];
    final other = next.indexWhere((k) => k.id == kGroupOther);
    next.insert(other == next.length - 1 ? other : next.length, kind);
    _commitGroupKinds(next);
    return kind.id;
  }

  void updateGroupKind(GroupKind kind) {
    if (kind.name.trim().isEmpty) return;
    _commitGroupKinds([
      for (final k in groupKinds)
        if (k.id == kind.id) kind else k,
    ]);
  }

  /// Groups of a deleted type keep its id, so they draw as Other until an
  /// Undo brings the type back.
  bool deleteGroupKind(String id) {
    if (id == kGroupOther || !groupKinds.any((k) => k.id == id)) return false;
    _commitGroupKinds([
      for (final k in groupKinds)
        if (k.id != id) k,
    ]);
    return true;
  }

  void restoreGroupKind(GroupKind kind, {required int index}) {
    if (groupKinds.any((k) => k.id == kind.id)) return;
    final next = [...groupKinds];
    _insertAt(next, index, kind);
    _commitGroupKinds(next);
  }

  void moveGroupKind(String id, int index) {
    final next = [...groupKinds];
    final from = next.indexWhere((k) => k.id == id);
    if (from < 0) return;
    final kind = next.removeAt(from);
    next.insert(index.clamp(0, next.length), kind);
    _commitGroupKinds(next);
  }

  /// Renames a group and, when [kind] is given, changes its type.
  Future<bool> updateGroup(String id, {required String name, String? kind}) {
    final clean = name.trim();
    if (clean.isEmpty) return Future.value(true);
    return _editGroup(id, (g) => g.copyWith(name: clean, kind: kind));
  }

  /// Removes a group with its expenses and payments.
  Future<bool> deleteGroup(String id) => _writeGroups([
    for (final g in groups)
      if (g.id != id) g,
  ]);

  Future<bool> addGroupMember(String groupId, String name) async {
    final clean = name.trim();
    if (clean.isEmpty) return true;
    final ok = await _writeGroups([
      for (final g in groups)
        if (g.id == groupId)
          g.copyWith(
            members: [
              ...g.members,
              if (!g.members.any(
                (m) => m.name.toLowerCase() == clean.toLowerCase(),
              )) ...[
                GroupMember(id: _uuid.v4(), name: clean),
              ],
            ],
          )
        else
          g,
    ]);
    return ok;
  }

  /// Expenses and payments point at the member's id, so they all show the new
  /// name and no amount changes. A name someone else here has is refused.
  Future<bool> renameGroupMember(
    String groupId,
    String memberId,
    String name,
  ) async {
    final clean = name.trim();
    final group = groups.where((g) => g.id == groupId).firstOrNull;
    if (group == null || clean.isEmpty || memberId == kYouMemberId) {
      return false;
    }
    final key = clean.toLowerCase();
    if (!group.members.any((m) => m.id == memberId) ||
        group.members.any(
          (m) => m.id != memberId && m.name.toLowerCase() == key,
        )) {
      return false;
    }
    return _writeGroups([
      for (final g in groups)
        if (g.id == groupId)
          g.copyWith(
            members: [
              for (final m in g.members)
                if (m.id == memberId) m.copyWith(name: clean) else m,
            ],
          )
        else
          g,
    ]);
  }

  /// Refuses to remove "You" or a member who already has shares/settlements.
  Future<bool> removeGroupMember(String groupId, String memberId) async {
    final group = groups.where((g) => g.id == groupId).firstOrNull;
    if (group == null || memberId == kYouMemberId) return false;
    if (groupMemberInUse(group, memberId)) return false;
    final ok = await _writeGroups([
      for (final g in groups)
        if (g.id == groupId)
          g.copyWith(
            members: [
              for (final m in g.members)
                if (m.id != memberId) m,
            ],
          )
        else
          g,
    ]);
    return ok;
  }

  Future<String> addGroupExpense({
    required String groupId,
    required String title,
    required double total,
    required String paidByMemberId,
    required String splitMethod,
    required List<GroupShare> shares,
    String categoryId = '',
    DateTime? date,
  }) async {
    final expense = GroupExpense(
      id: _uuid.v4(),
      title: title.trim(),
      total: total,
      paidByMemberId: paidByMemberId,
      splitMethod: splitMethod,
      createdAt: (date ?? DateTime.now()).millisecondsSinceEpoch,
      shares: _shareIds(shares),
      categoryId: categoryId,
    );
    final ok = await _writeGroups([
      for (final g in groups)
        if (g.id == groupId)
          g.copyWith(expenses: [...g.expenses, expense])
        else
          g,
    ]);
    return ok ? expense.id : '';
  }

  /// Copies expense entries into a group, paid by You and split equally. The
  /// entries stay as they are and group money enters no totals. The record's
  /// id comes from the entry's, so an entry is in one group once. Null when
  /// the group is unknown or saving failed.
  Future<GroupAdd?> addEntriesToGroup(
    String groupId,
    Iterable<String> ids,
  ) async {
    final group = groups.where((g) => g.id == groupId).firstOrNull;
    if (group == null) return null;
    final byId = {for (final t in transactions) t.id: t};
    final taken = {
      for (final g in groups)
        for (final e in g.expenses) e.id,
    };
    final splitIds = {for (final l in loans) l.splitOf};
    final names = {for (final c in categories) c.id: c.name};
    final members = [for (final m in group.members) m.id];
    final added = <GroupExpense>[];
    var already = 0, split = 0, income = 0;
    for (final id in ids.toSet()) {
      final t = byId[id];
      if (t == null) continue;
      if (!t.isExpense) {
        income++;
      } else if (taken.contains('entry-$id')) {
        already++;
      } else if (splitIds.contains(id)) {
        split++;
      } else {
        final share = splitEqually(t.amount, members, kYouMemberId);
        final title = [
          t.note,
          t.merchant ?? '',
          names[t.categoryId] ?? '',
        ].map((s) => s.trim()).firstWhere((s) => s.isNotEmpty, orElse: () => '');
        added.add(
          GroupExpense(
            id: 'entry-$id',
            title: title,
            total: t.amount,
            paidByMemberId: kYouMemberId,
            splitMethod: kSplitEqual,
            createdAt: t.date,
            shares: _shareIds([
              for (final m in members)
                GroupShare(id: '', memberId: m, amount: share[m]!),
            ]),
            categoryId: t.categoryId,
          ),
        );
      }
    }
    final result = GroupAdd(
      groupId: groupId,
      expenseIds: [for (final e in added) e.id],
      alreadyInGroup: already,
      split: split,
      income: income,
    );
    if (added.isEmpty) return result;
    final ok = await _writeGroups([
      for (final g in groups)
        if (g.id == groupId)
          g.copyWith(expenses: [...g.expenses, ...added])
        else
          g,
    ]);
    return ok ? result : null;
  }

  /// Removes just the records [addEntriesToGroup] made. False if saving failed.
  Future<bool> undoGroupAdd(GroupAdd add) async {
    final ids = add.expenseIds.toSet();
    final held = groups.any(
      (g) => g.id == add.groupId && g.expenses.any((e) => ids.contains(e.id)),
    );
    if (!held) return true;
    return _writeGroups([
      for (final g in groups)
        if (g.id == add.groupId)
          g.copyWith(
            expenses: [
              for (final e in g.expenses)
                if (!ids.contains(e.id)) e,
            ],
          )
        else
          g,
    ]);
  }

  Future<bool> updateGroupExpense(String groupId, GroupExpense expense) async {
    final updated = expense.copyWith(shares: _shareIds(expense.shares));
    final ok = await _writeGroups([
      for (final g in groups)
        if (g.id == groupId)
          g.copyWith(
            expenses: [
              for (final e in g.expenses)
                if (e.id == updated.id) updated else e,
            ],
          )
        else
          g,
    ]);
    return ok;
  }

  Future<bool> deleteGroupExpense(String groupId, String expenseId) async {
    final ok = await _writeGroups([
      for (final g in groups)
        if (g.id == groupId)
          g.copyWith(
            expenses: [
              for (final e in g.expenses)
                if (e.id != expenseId) e,
            ],
          )
        else
          g,
    ]);
    return ok;
  }

  Future<bool> addGroupSettlement({
    required String groupId,
    required String fromMemberId,
    required String toMemberId,
    required double amount,
    String note = '',
    DateTime? date,
  }) async {
    final settlement = GroupSettlement(
      id: _uuid.v4(),
      fromMemberId: fromMemberId,
      toMemberId: toMemberId,
      amount: amount,
      createdAt: (date ?? DateTime.now()).millisecondsSinceEpoch,
      note: note.trim(),
    );
    final ok = await _writeGroups([
      for (final g in groups)
        if (g.id == groupId)
          g.copyWith(settlements: [...g.settlements, settlement])
        else
          g,
    ]);
    return ok;
  }

  /// Removes a recorded payment (undo a mistaken settle-up).
  Future<bool> deleteGroupSettlement(
    String groupId,
    String settlementId,
  ) async {
    final ok = await _writeGroups([
      for (final g in groups)
        if (g.id == groupId)
          g.copyWith(
            settlements: [
              for (final s in g.settlements)
                if (s.id != settlementId) s,
            ],
          )
        else
          g,
    ]);
    return ok;
  }

  // ---------- phone-local QR cards ----------

  Future<bool> _writeQrCards(List<QrCard> next) async {
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    qrCards = next;
    _touch();
    final ok = await _persistDomain(before, prevUpdated, (d) async {
      await d.saveQrCards(next);
    });
    notifyListeners();
    return ok;
  }

  /// The picture is copied verbatim into app-private storage; only the path is
  /// kept in the card record. The first card is pinned automatically.
  Future<String> addQrCard({
    required String label,
    required String holder,
    required String maskedRef,
    required QrPicture picture,
  }) async {
    final id = _uuid.v4();
    final path = await (await QrCardStore.create()).save(id, picture);
    final card = QrCard(
      id: id,
      label: label.trim(),
      holder: holder.trim(),
      maskedRef: maskedRef.trim(),
      imagePath: path,
      isPinned: qrCards.isEmpty,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    if (await _writeQrCards([...qrCards, card])) return id;
    await purgeQrImage(path);
    return '';
  }

  /// A new picture gets a new file name: pictures are cached by path, so the
  /// card would go on showing the old one.
  Future<bool> updateQrCard(QrCard card, {QrPicture? picture}) async {
    final files = await QrCardStore.create();
    var imagePath = card.imagePath;
    if (picture != null) {
      imagePath = await files.save(
        '${card.id}_${DateTime.now().microsecondsSinceEpoch}',
        picture,
      );
    }
    final ok = await _writeQrCards([
      for (final c in qrCards)
        if (c.id == card.id) card.copyWith(imagePath: imagePath) else c,
    ]);
    // Whichever picture the card does not use goes.
    if (imagePath != card.imagePath) {
      await purgeQrImage(ok ? card.imagePath : imagePath);
    }
    return ok;
  }

  /// Deleting the last pinned card pins the next one.
  /// With [keepImage] the file stays until [purgeQrImage], so Undo can bring
  /// the card back.
  Future<bool> deleteQrCard(String id, {bool keepImage = false}) async {
    final removed = qrCards.where((c) => c.id == id).toList();
    if (removed.isEmpty) return true;
    final remaining = [
      for (final c in qrCards)
        if (c.id != id) c,
    ];
    if (removed.any((c) => c.isPinned) &&
        remaining.isNotEmpty &&
        !remaining.any((c) => c.isPinned)) {
      remaining[0] = remaining[0].copyWith(isPinned: true);
    }
    // Not saved: the card is still there and needs its picture.
    if (!await _writeQrCards(remaining)) return false;
    if (keepImage) return true;
    final files = await QrCardStore.create();
    for (final c in removed) {
      await files.remove(c.imagePath);
    }
    return true;
  }

  /// Any number of cards can be pinned.
  Future<bool> pinQrCard(String id) async {
    final ok = await _writeQrCards([
      for (final c in qrCards) c.id == id ? c.copyWith(isPinned: true) : c,
    ]);
    return ok;
  }

  /// Takes the pin off [id]; the other cards keep theirs.
  Future<bool> unpinQrCard(String id) async {
    final ok = await _writeQrCards([
      for (final c in qrCards) c.id == id ? c.copyWith(isPinned: false) : c,
    ]);
    return ok;
  }

  // ---------- snapshot / sync ----------

  Snapshot toSnapshot() => Snapshot(
    version: kSnapshotVersion,
    updatedAt: updatedAt,
    deviceId: deviceId,
    deviceName: deviceName,
    userName: userName,
    displayName: userName,
    avatarStyle: avatarStyle,
    avatarPreviousStyle: avatarPreviousStyle,
    avatarCharacterId: avatarCharacterId,
    avatarEmoji: avatarEmoji,
    avatarPhotoPath: avatarPhotoPath,
    avatarPhotoOriginalPath: avatarPhotoOriginalPath,
    avatarPhotoScale: avatarPhotoScale,
    avatarPhotoOffsetX: avatarPhotoOffsetX,
    avatarPhotoOffsetY: avatarPhotoOffsetY,
    ringColor: ringColor,
    recentAccountIcons: List<String>.from(recentAccountIcons),
    recentAccountEmoji: List<String>.from(recentAccountEmoji),
    categories: List<Category>.from(categories),
    accounts: List<Account>.from(accounts),
    ledgers: ledgers(),
    transactions: List<Txn>.from(transactions),
    loans: List<Loan>.from(loans),
    projects: List<Project>.from(projects),
    bills: List<Bill>.from(bills),
    goals: List<Goal>.from(goals),
    goalMoves: List<GoalMove>.from(goalMoves),
    groups: List<Group>.from(groups),
    groupKinds: List<GroupKind>.from(_groupKinds),
    qrCards: List<QrCard>.from(qrCards),
    captures: List<CaptureRecord>.from(captures),
    currentLedgerId: currentLedgerId,
    appearance: _appearance,
  );

  /// Applies per-record cloud rows additively (Prompt 2). Rows are already
  /// LWW-resolved by CloudSync using the shared vector rules. Never clears a
  /// collection: unknown ids are inserted, known ids are replaced.
  Future<void> applyCloudRows(List<Map<String, dynamic>> rows) async {
    cloudApplying = true;
    try {
      for (final r in rows) {
        final t = '${r['t'] ?? ''}';
        final id = '${r['id'] ?? ''}';
        if (id.isEmpty) continue;
        final deleted = r['d'] == 1;
        final raw = r['data'];
        if (raw is! Map) continue;
        final data = Map<String, dynamic>.from(raw);
        switch (t) {
          case 'categories':
            if (deleted) {
              categories.removeWhere((x) => x.id == id);
            } else {
              final v = Category.fromJson(data);
              categories.removeWhere((x) => x.id == id);
              categories.add(v);
            }
            break;
          case 'entries':
            if (deleted) {
              transactions.removeWhere((x) => x.id == id);
            } else {
              final v = Txn.fromJson(data);
              transactions.removeWhere((x) => x.id == id);
              transactions.add(v);
            }
            break;
          case 'events':
            if (deleted) {
              projects.removeWhere((x) => x.id == id);
            } else {
              final v = Project.fromJson(data);
              projects.removeWhere((x) => x.id == id);
              projects.add(v);
            }
            break;
          case 'ledgers':
            // Remote deletes never remove a built-in book.
            if (!deleted) {
              // A row without a key this device knows keeps its value.
              final old = _ledgers.where((x) => x.id == id).firstOrNull;
              final v = Ledger.fromJson({...?old?.toJson(), ...data});
              if (v.id.isNotEmpty) {
                _ledgers.removeWhere((x) => x.id == id);
                _ledgers.add(v);
              }
            }
            break;
          case 'people':
            if (deleted) {
              loans.removeWhere((x) => x.id == id);
            } else {
              final v = Loan.fromJson(data);
              loans.removeWhere((x) => x.id == id);
              loans.add(v);
            }
            break;
          case 'settings':
            final value = data['value'];
            switch (id) {
              case 'userName':
                if (value is String) userName = value;
                break;
              case 'currency':
                if (value is String) await setCurrency(value);
                break;
              case 'calendarSystem':
                if (value is String) await setCalendarSystem(value);
                break;
              case 'homeLayout':
                if (value is String) homeLayout = decodeHomeLayout(value);
                break;
              case 'homeChart':
                if (value is String) homeRing = value == 'ring';
                break;
              case 'avatar':
                if (value is Map) {
                  await applyAvatarSettings(Map<String, dynamic>.from(value));
                }
                break;
              case 'displayName':
                if (value is String) userName = value;
                break;
              case 'avatarStyle':
                if (value is String) avatarStyle = normalizeAvatarStyle(value);
                break;
              case 'fiscalYearStart':
                break; // additive, not yet consumed
            }
            break;
        }
      }
      _sortTxns();
      _ledgers = normalizeLedgers(_ledgers);
      await _domain?.replaceAll(
        DomainData(
          categories: categories,
          accounts: accounts,
          ledgers: _ledgers,
          transactions: transactions,
          loans: loans,
          projects: projects,
          bills: bills,
          goals: goals,
          goalMoves: goalMoves,
          groups: groups,
          qrCards: qrCards,
          captures: captures,
        ),
      );
      _touch();
      notifyListeners();
      if (rows.any((r) => r['t'] == 'entries')) _billsChanged();
    } finally {
      cloudApplying = false;
    }
  }

  /// [captures] is false for anything that leaves the phone by itself; the
  /// look of the app stays behind then too.
  String exportJson({bool captures = true}) {
    final json = toSnapshot().toJson();
    if (!captures) {
      json
        ..remove('captures')
        ..remove('appearance');
    }
    return jsonEncode(json);
  }

  /// Applies [raw] snapshot JSON if it is newer than local data.
  /// Returns a short human-readable message for the UI.
  ///
  /// Sync metadata is re-keyed, never reset: existing revisions survive per
  /// id, new ids baseline at 0. Tombstones: [force] (explicit restore) drops
  /// them all; [dropTombstonesForPresent] drops them for ids the snapshot
  /// contains. Restored-over
  /// tombstone ids outrank the deletion they undo.
  Future<String> importSnapshotString(
    String raw, {
    bool force = false,
    bool dropTombstonesForPresent = false,
  }) async {
    late Snapshot remote;
    try {
      remote = Snapshot.decode(raw);
    } catch (_) {
      return 'Could not read that file.';
    }
    final r = remote.updatedAtTime;
    final l =
        DateTime.tryParse(updatedAt) ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    if (!force && !r.isAfter(l)) {
      return 'Already up to date (this device is newer).';
    }
    final fileCards = await _adoptQrCards(remote.qrCards);
    _pushBackup(exportJson());
    final before = _snapshotDomain();
    final prevUpdated = updatedAt;
    final prevLedgerId = currentLedgerId;
    final prevRevs = Map.of(_revs);
    final prevTombs = Map.of(_tombs);
    categories = remote.categories.isEmpty
        ? defaultCategories()
        : remote.categories;
    // Old snapshots carry no accounts: seed the deterministic defaults so
    // every device derives the same ids from the same legacy modes.
    accounts = remote.accounts.isEmpty ? defaultAccounts() : remote.accounts;
    // Snapshot.fromJson seeds Personal + Business for old backups and maps
    // every entry/loan without a ledgerId into Personal.
    _ledgers = normalizeLedgers(remote.ledgers);
    transactions = remote.transactions;
    loans = remote.loans;
    projects = remote.projects;
    // Written only when non-empty, so a file without the key (every old
    // backup) leaves the bills here alone.
    if (remote.bills.isNotEmpty) bills = [...remote.bills];
    // The same for goals, with their moves.
    if (remote.goals.isNotEmpty) {
      goals = [...remote.goals];
      goalMoves = [...remote.goalMoves];
    }
    // Additive field: old backups carry no groups, so they restore empty.
    groups = remote.groups;
    // Backups made before types could be edited carry none: keep these.
    if (remote.groupKinds.isNotEmpty) _groupKinds = [...remote.groupKinds];
    // Additive field: old backups carry no QR cards, so they restore empty.
    qrCards = fileCards;
    final hadEntries = {for (final t in before.transactions) t.id};
    if (force) {
      // Explicit restore returns to the books chosen in the backup. Ambient
      // peer sync leaves the local view alone.
      currentLedgerId =
          remote.currentLedgerId.isNotEmpty &&
              _ledgers.any((l) => l.id == remote.currentLedgerId)
          ? remote.currentLedgerId
          : kPersonalLedgerId;
    } else if (!_ledgers.any((l) => l.id == currentLedgerId)) {
      currentLedgerId = kPersonalLedgerId;
    }
    await _markLedgersMigrated();
    final present = <String>{
      for (final c in categories) _mkey(SyncType.cat, c.id),
      for (final a in accounts) _mkey(SyncType.acct, a.id),
      for (final l in _ledgers) _mkey(SyncType.ledger, l.id),
      for (final t in transactions) _mkey(SyncType.txn, t.id),
      for (final p in projects) _mkey(SyncType.proj, p.id),
      for (final b in bills) _mkey(SyncType.bill, b.id),
      for (final g in goals) _mkey(SyncType.goal, g.id),
      for (final m in goalMoves) _mkey(SyncType.goalMove, m.id),
      for (final l in loans) ...[
        _mkey(SyncType.loan, l.id),
        for (final t in l.topups) _mkey(SyncType.topup, t.id),
        for (final r in l.repayments) _mkey(SyncType.repay, r.id),
      ],
    };
    final dropped = <String, TombEntry>{};
    if (force) {
      dropped.addAll(_tombs);
      _tombs.clear();
    } else if (dropTombstonesForPresent) {
      for (final k in _tombs.keys.toList()) {
        if (present.contains(k)) dropped[k] = _tombs.remove(k)!;
      }
    }
    for (final k in present) {
      _revs.putIfAbsent(k, () => const RecordMeta(rev: 0, by: ''));
    }
    for (final e in dropped.entries) {
      final cur = _revs[e.key];
      final want = e.value.rev + 1;
      if (cur == null || cur.rev < want) {
        _revs[e.key] = RecordMeta(rev: want, by: deviceId);
      }
    }
    if (!force) {
      // Ambient/file imports keep tombstones for absent ids: those records
      // must not reappear in the lists (suppressed until explicitly
      // restored). Force-restore cleared every tombstone above.
      bool tombed(String t, String id) => _tombs.containsKey(_mkey(t, id));
      transactions = [
        for (final t in transactions)
          if (!tombed(SyncType.txn, t.id)) t,
      ];
      categories = [
        for (final c in categories)
          if (!tombed(SyncType.cat, c.id)) c,
      ];
      projects = [
        for (final p in projects)
          if (!tombed(SyncType.proj, p.id)) p,
      ];
      bills = [
        for (final b in bills)
          if (!tombed(SyncType.bill, b.id)) b,
      ];
      goals = [
        for (final g in goals)
          if (!tombed(SyncType.goal, g.id)) g,
      ];
      goalMoves = [
        for (final m in goalMoves)
          if (!tombed(SyncType.goalMove, m.id)) m,
      ];
      loans = [
        for (final l in loans)
          if (!tombed(SyncType.loan, l.id))
            Loan(
              id: l.id,
              person: l.person,
              kind: l.kind,
              lent: l.lent,
              dateLent: l.dateLent,
              dueDate: l.dueDate,
              note: l.note,
              remindAt: l.remindAt,
              ledgerId: l.ledgerId,
              splitOf: l.splitOf,
              topups: [
                for (final t in l.topups)
                  if (!tombed(SyncType.topup, t.id)) t,
              ],
              repayments: [
                for (final r in l.repayments)
                  if (!tombed(SyncType.repay, r.id)) r,
              ],
            ),
      ];
    }
    // Bills kept from before may name things the backup does not have.
    bills = [
      for (final b in bills)
        _attachBill(
          b,
          categoryIds: {for (final c in categories) c.id},
          accountIds: {for (final a in accounts) a.id},
          ledgerIds: {for (final l in _ledgers) l.id},
        ),
    ];
    goals = [
      for (final g in goals)
        _attachGoal(g, ledgerIds: {for (final l in _ledgers) l.id}),
    ];
    final goalIds = {for (final g in goals) g.id};
    goalMoves = [
      for (final m in goalMoves)
        if (goalIds.contains(m.goalId)) m,
    ];
    // A record here whose entry this import removes is forgotten, so the
    // message is offered again. One deleted by hand before stays remembered.
    final keptEntries = {for (final t in transactions) t.id};
    captures = mergeCaptures([
      for (final r in before.captures)
        if (keptEntries.contains(r.txnId) || !hadEntries.contains(r.txnId)) r,
      ...remote.captures,
    ]);
    final d = _domain;
    if (d != null) {
      try {
        await d.replaceAll(
          DomainData(
            categories: List.of(categories),
            accounts: List.of(accounts),
            ledgers: List.of(_ledgers),
            transactions: List.of(transactions),
            loans: List.of(loans),
            projects: List.of(projects),
            bills: List.of(bills),
            goals: List.of(goals),
            goalMoves: List.of(goalMoves),
            groups: List.of(groups),
            qrCards: List.of(qrCards),
            captures: List.of(captures),
          ),
        );
        for (final e in dropped.entries) {
          final m = _revs[e.key]!;
          final sep = e.key.indexOf('/');
          await d.saveRecordMeta(
            e.key.substring(0, sep),
            e.key.substring(sep + 1),
            m.rev,
            m.by,
          );
          await d.deleteTombstone(
            e.key.substring(0, sep),
            e.key.substring(sep + 1),
          );
        }
        lastPersistError = null;
      } catch (e) {
        // The import must not claim success while the database rejected it:
        // restore everything and say so through the message channel.
        _restoreDomain(before, prevUpdated);
        currentLedgerId = prevLedgerId;
        await _prefs?.remove(_kLedgerMigrated);
        _saveAll();
        _revs
          ..clear()
          ..addAll(prevRevs);
        _tombs
          ..clear()
          ..addAll(prevTombs);
        lastPersistError = '$e';
        debugPrint(
          'Dhadda: import persist failed, reverted (${e.runtimeType})',
        );
        return 'Could not save the import. Nothing was changed.';
      }
    }
    _sortTxns();
    _reconcileMerchants();
    updatedAt = remote.updatedAt;
    // Backups carry the display name (optional field; older exports have
    // none) so a restore on another device greets the same person.
    if (remote.userName.isNotEmpty) {
      userName = remote.userName;
    }
    // Old backups decode with Initial/coral defaults, so restoring one also
    // resets the avatar to the documented defaults.
    await applyAvatarSettings(remote.avatarSettings());
    // Only a restore the user asked for; another device never changes it.
    if (force) await _applyAppearance(remote.appearance);
    lastSynced = DateTime.now().toUtc().toIso8601String();
    _saveAll();
    notifyListeners();
    _loansChanged();
    _billsChanged();
    return 'Synced from ${remote.deviceName}.';
  }

  Future<String> restoreBackup(int index) async {
    final list = backups;
    if (index < 0 || index >= list.length) return 'Backup not found.';
    return importSnapshotString(list[index], force: true);
  }

  Future<List<QrCard>> _adoptQrCards(List<QrCard> cards) async {
    if (cards.isEmpty) return cards;
    final files = await QrCardStore.create();
    return [for (final c in cards) files.adopt(c)];
  }

  /// User-picked file import: v1 and v2 payloads both merge record-level,
  /// and records the file still contains come back even if this device had
  /// deleted them (file-restore UX). The old v1 path gated the whole file
  /// on `updatedAt`, so re-importing your own export (equal timestamps)
  /// reported "Already up to date" and imported nothing. A true
  /// point-in-time snapshot restore stays with Local backups -> Restore
  /// (force) or erase-all + import.
  Future<String> importFilePayload(String raw) async {
    final fmt = V2Snapshot.detectFormat(raw);
    if (fmt == 2) return _importV2File(raw);
    if (fmt == 1) return _importV1File(raw);
    return 'Could not read that file.';
  }

  /// What an import says when the file held nothing this phone lacks.
  static const nothingNewToImport =
      'Nothing new to import - this device already has '
      'everything in the file.';

  /// Applies the merge result and, for v1 file imports, pulls the backup's
  /// display name (optional field; empty in older exports = no change).
  /// [preImportJson] (the explicit file-import path only) becomes a rolling
  /// backup when the import changes anything — same safety net the old
  /// whole-replace import had.
  Future<String> _importMerged(
    ({bool changed, int adopted, int tombs, String? error}) r, {
    String adoptedName = '',
    String adoptedLedgerId = '',
    Snapshot? adoptedProfile,
    String preImportJson = '',
  }) async {
    if (r.error != null) {
      return 'Could not save the import. Nothing was changed.';
    }
    if (r.changed && preImportJson.isNotEmpty) {
      _pushBackup(preImportJson);
    }
    if (adoptedName.isNotEmpty && adoptedName != userName) {
      await setUserName(adoptedName);
    }
    if (adoptedProfile != null) {
      await applyAvatarSettings(adoptedProfile.avatarSettings());
      await _applyAppearance(adoptedProfile.appearance);
    }
    if (adoptedLedgerId.isNotEmpty) {
      final wanted = adoptedLedgerId;
      currentLedgerId = _ledgers.any((l) => l.id == wanted)
          ? wanted
          : kPersonalLedgerId;
      _saveAll();
    }
    if (!r.changed) {
      return nothingNewToImport;
    }
    final n = r.adopted + r.tombs;
    return 'Imported $n change${n == 1 ? '' : 's'} from the file.';
  }

  Future<String> _importV2File(String raw) async {
    final snap = V2Snapshot.tryDecode(raw);
    if (snap == null) return 'Could not read that sync data.';
    if (!_v2ready) await _ensureV2Init(_prefs!);
    final drop = <String>{
      for (final rec in snap.records)
        if (!rec.dead) rec.key,
    };
    final preJson = exportJson();
    await _markLedgersMigrated();
    return _importMerged(
      await _mergeAndApply(snap.records, dropTombstonesFor: drop),
      preImportJson: preJson,
    );
  }

  Future<String> _importV1File(String raw) async {
    final Snapshot remote;
    try {
      remote = Snapshot.decode(raw);
    } catch (_) {
      return 'Could not read that file.';
    }
    if (!_v2ready) await _ensureV2Init(_prefs!);
    final drop = <String>{
      for (final c in remote.categories) '${SyncType.cat}/${c.id}',
      for (final t in remote.transactions) '${SyncType.txn}/${t.id}',
      for (final p in remote.projects) '${SyncType.proj}/${p.id}',
      for (final b in remote.bills) '${SyncType.bill}/${b.id}',
      for (final g in remote.goals) '${SyncType.goal}/${g.id}',
      for (final m in remote.goalMoves) '${SyncType.goalMove}/${m.id}',
      for (final l in remote.loans) ...[
        '${SyncType.loan}/${l.id}',
        for (final t in l.topups) '${SyncType.topup}/${t.id}',
        for (final r in l.repayments) '${SyncType.repay}/${r.id}',
      ],
    };
    final preJson = exportJson();
    final merged = await _mergeAndApply(
      v1ToRev0Records(remote),
      dropTombstonesFor: drop,
      file: (
        groups: remote.groups,
        kinds: remote.groupKinds,
        cards: await _adoptQrCards(remote.qrCards),
      ),
    );
    if (merged.error == null) await _adoptCaptures(remote.captures);
    return _importMerged(
      merged,
      adoptedName: remote.userName,
      adoptedLedgerId: remote.currentLedgerId,
      adoptedProfile: remote,
      preImportJson: preJson,
    );
  }

  // ---------- Snapshot v2 (record-level sync) ----------

  static Map<String, dynamic> _catContent(Category c, int order) => {
    ...c.toJson(),
    'sortOrder': order,
  };

  static Map<String, dynamic> _acctContent(Account a, int order) => {
    ...a.toJson(),
    'sortOrder': order,
  };

  static Map<String, dynamic> _ledgerContent(Ledger l, int order) => {
    ...l.toJson(),
    'sortOrder': order,
  };

  static Map<String, dynamic> _loanContent(Loan l) => {
    'id': l.id,
    'person': l.person,
    'kind': l.kind,
    'lent': l.lent,
    'dateLent': l.dateLent,
    'dueDate': l.dueDate,
    'note': l.note,
    'remindAt': l.remindAt,
    'ledgerId': l.ledgerId,
    if (l.splitOf != null) 'splitOf': l.splitOf,
  };

  /// This device's full state as v2 records (live + tombstones outsourced
  /// to the caller for message counts).
  /// Categories, accounts and ledgers. Their list position is part of the
  /// record data and some reorders do not bump a revision, so the LAN host
  /// rebuilds these (tens of items) instead of trusting revisions.
  List<SyncRecord> orderedV2Records() {
    final out = <SyncRecord>[];
    for (var i = 0; i < categories.length; i++) {
      final c = categories[i];
      final m = _metaFor(SyncType.cat, c.id);
      out.add(
        SyncRecord(
          type: SyncType.cat,
          id: c.id,
          rev: m.rev,
          by: m.by,
          data: _catContent(c, i),
        ),
      );
    }
    for (var i = 0; i < accounts.length; i++) {
      final a = accounts[i];
      final m = _metaFor(SyncType.acct, a.id);
      out.add(
        SyncRecord(
          type: SyncType.acct,
          id: a.id,
          rev: m.rev,
          by: m.by,
          data: _acctContent(a, i),
        ),
      );
    }
    final ledgersNow = ledgers();
    for (var i = 0; i < ledgersNow.length; i++) {
      final l = ledgersNow[i];
      final m = _metaFor(SyncType.ledger, l.id);
      out.add(
        SyncRecord(
          type: SyncType.ledger,
          id: l.id,
          rev: m.rev,
          by: m.by,
          data: _ledgerContent(l, i),
        ),
      );
    }
    return out;
  }

  List<SyncRecord> _localV2Records() => [
    for (final c in _localV2RecordChunks(1 << 30)) ...c,
  ];

  /// The same records as [_localV2Records], in slices of about [size], built
  /// lazily so a caller can yield to the event loop between slices. The
  /// transaction, project and loan lists are copied up front (pointers only),
  /// so edits made between slices cannot break the iteration.
  Iterable<List<SyncRecord>> _localV2RecordChunks(int size) sync* {
    var out = orderedV2Records();
    final txns = List<Txn>.of(transactions);
    final projs = List<Project>.of(projects);
    final loanList = List<Loan>.of(loans);
    final billList = List<Bill>.of(bills);
    final goalList = List<Goal>.of(goals);
    final moveList = List<GoalMove>.of(goalMoves);
    for (final t in txns) {
      final m = _metaFor(SyncType.txn, t.id);
      out.add(
        SyncRecord(
          type: SyncType.txn,
          id: t.id,
          rev: m.rev,
          by: m.by,
          data: t.toJson(),
        ),
      );
      if (out.length >= size) {
        yield out;
        out = [];
      }
    }
    for (final p in projs) {
      final m = _metaFor(SyncType.proj, p.id);
      out.add(
        SyncRecord(
          type: SyncType.proj,
          id: p.id,
          rev: m.rev,
          by: m.by,
          data: p.toJson(),
        ),
      );
    }
    for (final l in loanList) {
      final m = _metaFor(SyncType.loan, l.id);
      out.add(
        SyncRecord(
          type: SyncType.loan,
          id: l.id,
          rev: m.rev,
          by: m.by,
          data: _loanContent(l),
        ),
      );
      for (final t in l.topups) {
        final cm = _metaFor(SyncType.topup, t.id);
        out.add(
          SyncRecord(
            type: SyncType.topup,
            id: t.id,
            rev: cm.rev,
            by: cm.by,
            parent: l.id,
            data: t.toJson(),
          ),
        );
      }
      for (final r in l.repayments) {
        final cm = _metaFor(SyncType.repay, r.id);
        out.add(
          SyncRecord(
            type: SyncType.repay,
            id: r.id,
            rev: cm.rev,
            by: cm.by,
            parent: l.id,
            data: r.toJson(),
          ),
        );
      }
    }
    for (final b in billList) {
      final m = _metaFor(SyncType.bill, b.id);
      out.add(
        SyncRecord(
          type: SyncType.bill,
          id: b.id,
          rev: m.rev,
          by: m.by,
          data: b.toJson(),
        ),
      );
    }
    for (final g in goalList) {
      final m = _metaFor(SyncType.goal, g.id);
      out.add(
        SyncRecord(
          type: SyncType.goal,
          id: g.id,
          rev: m.rev,
          by: m.by,
          data: g.toJson(),
        ),
      );
    }
    for (final move in moveList) {
      final m = _metaFor(SyncType.goalMove, move.id);
      out.add(
        SyncRecord(
          type: SyncType.goalMove,
          id: move.id,
          rev: m.rev,
          by: m.by,
          data: move.toJson(),
        ),
      );
    }
    if (out.isNotEmpty) yield out;
  }

  String exportSnapshotV2() {
    final records = _localV2Records();
    for (final t in _tombs.values) {
      records.add(
        SyncRecord(type: t.type, id: t.id, rev: t.rev, by: t.by, dead: true),
      );
    }
    return V2Snapshot(
      deviceId: deviceId,
      deviceName: deviceName,
      exportedAt: DateTime.now().toUtc().toIso8601String(),
      records: records,
    ).encode();
  }

  /// Read-only view of every live record's revision, keyed 'type/id'. Cheap
  /// (no copy): the LAN host compares it with what it last sent.
  Map<String, RecordMeta> get recordRevisions => UnmodifiableMapView(_revs);

  /// Read-only view of every tombstone, keyed 'type/id'.
  Map<String, TombEntry> get tombstoneEntries => UnmodifiableMapView(_tombs);

  /// Every record (live then tombstones) as v2 records, without the JSON
  /// envelope round trip of [exportSnapshotV2].
  List<SyncRecord> allV2Records() => [
    for (final c in allV2RecordChunks(1 << 30)) ...c,
  ];

  /// [allV2Records] in lazily built slices of about [size] records; see
  /// [_localV2RecordChunks].
  Iterable<List<SyncRecord>> allV2RecordChunks(int size) sync* {
    yield* _localV2RecordChunks(size);
    var out = <SyncRecord>[];
    for (final t in List<TombEntry>.of(_tombs.values)) {
      out.add(
        SyncRecord(type: t.type, id: t.id, rev: t.rev, by: t.by, dead: true),
      );
      if (out.length >= size) {
        yield out;
        out = [];
      }
    }
    if (out.isNotEmpty) yield out;
  }

  /// Live records for the given 'type/id' keys only. Keys that no longer
  /// exist are skipped (the caller reads those from [tombstoneEntries]).
  /// Cost is proportional to the keys asked for, plus one pass over the
  /// transaction list when transactions are among them.
  List<SyncRecord> v2RecordsFor(Iterable<String> keys) {
    final wanted = <String, Set<String>>{};
    for (final k in keys) {
      final i = k.indexOf('/');
      if (i <= 0) continue;
      (wanted[k.substring(0, i)] ??= <String>{}).add(k.substring(i + 1));
    }
    final out = <SyncRecord>[];
    SyncRecord rec(
      String type,
      String id,
      Map<String, dynamic> data, {
      String parent = '',
    }) {
      final m = _metaFor(type, id);
      return SyncRecord(
        type: type,
        id: id,
        rev: m.rev,
        by: m.by,
        parent: parent,
        data: data,
      );
    }

    final txnIds = wanted[SyncType.txn];
    if (txnIds != null && txnIds.isNotEmpty) {
      var left = txnIds.length;
      for (final t in transactions) {
        if (txnIds.contains(t.id)) {
          out.add(rec(SyncType.txn, t.id, t.toJson()));
          if (--left == 0) break;
        }
      }
    }
    final projIds = wanted[SyncType.proj];
    if (projIds != null) {
      for (final p in projects) {
        if (projIds.contains(p.id)) {
          out.add(rec(SyncType.proj, p.id, p.toJson()));
        }
      }
    }
    final billIds = wanted[SyncType.bill];
    if (billIds != null) {
      for (final b in bills) {
        if (billIds.contains(b.id)) {
          out.add(rec(SyncType.bill, b.id, b.toJson()));
        }
      }
    }
    final goalWanted = wanted[SyncType.goal];
    if (goalWanted != null) {
      for (final g in goals) {
        if (goalWanted.contains(g.id)) {
          out.add(rec(SyncType.goal, g.id, g.toJson()));
        }
      }
    }
    final moveWanted = wanted[SyncType.goalMove];
    if (moveWanted != null) {
      for (final m in goalMoves) {
        if (moveWanted.contains(m.id)) {
          out.add(rec(SyncType.goalMove, m.id, m.toJson()));
        }
      }
    }
    final loanIds = wanted[SyncType.loan];
    final topupIds = wanted[SyncType.topup];
    final repayIds = wanted[SyncType.repay];
    if (loanIds != null || topupIds != null || repayIds != null) {
      for (final l in loans) {
        if (loanIds != null && loanIds.contains(l.id)) {
          out.add(rec(SyncType.loan, l.id, _loanContent(l)));
        }
        if (topupIds != null) {
          for (final t in l.topups) {
            if (topupIds.contains(t.id)) {
              out.add(rec(SyncType.topup, t.id, t.toJson(), parent: l.id));
            }
          }
        }
        if (repayIds != null) {
          for (final r in l.repayments) {
            if (repayIds.contains(r.id)) {
              out.add(rec(SyncType.repay, r.id, r.toJson(), parent: l.id));
            }
          }
        }
      }
    }
    if (wanted.containsKey(SyncType.cat) ||
        wanted.containsKey(SyncType.acct) ||
        wanted.containsKey(SyncType.ledger)) {
      for (final r in orderedV2Records()) {
        if (wanted[r.type]?.contains(r.id) ?? false) out.add(r);
      }
    }
    return out;
  }

  /// Converts v1 content to baseline rev-0 records for compat merging.
  /// Unknown history loses nothing: union by id, current revs win conflicts.
  static List<SyncRecord> v1ToRev0Records(Snapshot snap) {
    final out = <SyncRecord>[];
    for (var i = 0; i < snap.categories.length; i++) {
      final c = snap.categories[i];
      out.add(
        SyncRecord(
          type: SyncType.cat,
          id: c.id,
          rev: 0,
          by: '',
          data: _catContent(c, i),
        ),
      );
    }
    for (var i = 0; i < snap.accounts.length; i++) {
      final a = snap.accounts[i];
      out.add(
        SyncRecord(
          type: SyncType.acct,
          id: a.id,
          rev: 0,
          by: '',
          data: _acctContent(a, i),
        ),
      );
    }
    final ledgers = normalizeLedgers(snap.ledgers);
    for (var i = 0; i < ledgers.length; i++) {
      final l = ledgers[i];
      out.add(
        SyncRecord(
          type: SyncType.ledger,
          id: l.id,
          rev: 0,
          by: '',
          data: _ledgerContent(l, i),
        ),
      );
    }
    for (final t in snap.transactions) {
      out.add(
        SyncRecord(
          type: SyncType.txn,
          id: t.id,
          rev: 0,
          by: '',
          data: t.toJson(),
        ),
      );
    }
    for (final p in snap.projects) {
      out.add(
        SyncRecord(
          type: SyncType.proj,
          id: p.id,
          rev: 0,
          by: '',
          data: p.toJson(),
        ),
      );
    }
    for (final b in snap.bills) {
      out.add(
        SyncRecord(
          type: SyncType.bill,
          id: b.id,
          rev: 0,
          by: '',
          data: b.toJson(),
        ),
      );
    }
    for (final g in snap.goals) {
      out.add(
        SyncRecord(
          type: SyncType.goal,
          id: g.id,
          rev: 0,
          by: '',
          data: g.toJson(),
        ),
      );
    }
    for (final m in snap.goalMoves) {
      out.add(
        SyncRecord(
          type: SyncType.goalMove,
          id: m.id,
          rev: 0,
          by: '',
          data: m.toJson(),
        ),
      );
    }
    for (final l in snap.loans) {
      out.add(
        SyncRecord(
          type: SyncType.loan,
          id: l.id,
          rev: 0,
          by: '',
          data: _loanContent(l),
        ),
      );
      for (final t in l.topups) {
        out.add(
          SyncRecord(
            type: SyncType.topup,
            id: t.id,
            rev: 0,
            by: '',
            parent: l.id,
            data: t.toJson(),
          ),
        );
      }
      for (final r in l.repayments) {
        out.add(
          SyncRecord(
            type: SyncType.repay,
            id: r.id,
            rev: 0,
            by: '',
            parent: l.id,
            data: r.toJson(),
          ),
        );
      }
    }
    return out;
  }

  /// [b] with any reference to something that no longer exists replaced by
  /// the same fallback a deletion uses.
  static Bill _attachBill(
    Bill b, {
    required Set<String> categoryIds,
    required Set<String> accountIds,
    required Set<String> ledgerIds,
  }) => b.copyWith(
    categoryId: categoryIds.contains(b.categoryId) ? null : 'other',
    accountId: b.accountId.isEmpty || accountIds.contains(b.accountId)
        ? null
        : '',
    ledgerId: ledgerIds.contains(b.ledgerId) ? null : kPersonalLedgerId,
  );

  static Goal _attachGoal(Goal g, {required Set<String> ledgerIds}) =>
      ledgerIds.contains(g.ledgerId)
      ? g
      : g.copyWith(ledgerId: kPersonalLedgerId);

  /// A peer (or an older copy of the web page) that does not know a field of a
  /// bill or an account sends the record without that key. It keeps this
  /// device's value, in this device's key order so an unchanged record still
  /// compares as unchanged.
  static SyncRecord _keepUnknownFields(SyncRecord r, SyncRecord? local) {
    final data = r.data, mine = local?.data;
    if (r.dead || data == null || mine == null) return r;
    if (r.type != SyncType.bill && r.type != SyncType.ledger) return r;
    if (mine.keys.every(data.containsKey)) return r;
    return SyncRecord(
      type: r.type,
      id: r.id,
      rev: r.rev,
      by: r.by,
      parent: r.parent,
      data: {...mine, ...data},
    );
  }

  /// Materializes a merge result into domain state with the invariant pass:
  /// deterministic category order (`other` forced last, re-seeded if
  /// missing), dangling category refs fall back to `other` (current display
  /// behavior), dangling project refs are untagged (current delete behavior),
  /// orphan loan children are dropped (counted, never crash).
  ({DomainData data, Map<String, RecordMeta> meta, List<TombEntry> tombs})
  _materializeMerge(MergeResult result) {
    var skippedOrphans = 0;
    final catRecs = <SyncRecord>[];
    for (final r in result.records.values) {
      if (r.type == SyncType.cat && !r.dead) catRecs.add(r);
    }
    int sortOf(SyncRecord r) {
      final v = r.data?['sortOrder'];
      return v is int ? v : 1 << 30;
    }

    catRecs.sort((a, b) {
      final s = sortOf(a).compareTo(sortOf(b));
      return s != 0 ? s : a.id.compareTo(b.id);
    });
    final otherIdx = catRecs.indexWhere((r) => r.id == 'other');
    SyncRecord? other;
    if (otherIdx >= 0) {
      other = catRecs.removeAt(otherIdx);
    } else {
      // The app invariant needs an Other: re-seed it rather than run broken.
      other = const SyncRecord(
        type: SyncType.cat,
        id: 'other',
        rev: 0,
        by: '',
        data: {
          'id': 'other',
          'name': 'Other',
          'icon': 0xe148,
          'color': 0xFF607D8B,
          'budget': 0,
        },
      );
    }
    catRecs.add(other);
    final catIds = {for (final r in catRecs) r.id};

    // Accounts: deterministic defaults are added when a peer has none, so
    // two devices converging from old snapshots never create duplicates.
    final acctRecs = <SyncRecord>[
      for (final r in result.records.values)
        if (r.type == SyncType.acct && !r.dead) r,
    ];
    for (final d in defaultAccounts()) {
      if (!acctRecs.any((r) => r.id == d.id)) {
        acctRecs.add(
          SyncRecord(
            type: SyncType.acct,
            id: d.id,
            rev: 0,
            by: '',
            data: _acctContent(d, d.sortOrder),
          ),
        );
      }
    }
    acctRecs.sort((a, b) {
      final s = sortOf(a).compareTo(sortOf(b));
      return s != 0 ? s : a.id.compareTo(b.id);
    });
    var mergedAccounts = [
      for (final r in acctRecs)
        Account.fromJson(Map<String, dynamic>.from(r.data ?? {'id': r.id})),
    ];
    if (mergedAccounts.isEmpty || mergedAccounts.every((a) => a.archived)) {
      mergedAccounts = [
        for (var i = 0; i < mergedAccounts.length; i++)
          i == 0
              ? mergedAccounts[i].copyWith(archived: false)
              : mergedAccounts[i],
      ];
      if (mergedAccounts.isEmpty) mergedAccounts = defaultAccounts();
    }

    // Ledgers: Personal + Business are re-seeded if a peer has none, so a
    // merge never leaves entries without a book to belong to.
    final ledgerRecs = <SyncRecord>[
      for (final r in result.records.values)
        if (r.type == SyncType.ledger && !r.dead) r,
    ];
    for (final d in defaultLedgers()) {
      if (!ledgerRecs.any((r) => r.id == d.id)) {
        ledgerRecs.add(
          SyncRecord(
            type: SyncType.ledger,
            id: d.id,
            rev: 0,
            by: '',
            data: _ledgerContent(d, d.sortOrder),
          ),
        );
      }
    }
    ledgerRecs.sort((a, b) {
      final s = sortOf(a).compareTo(sortOf(b));
      return s != 0 ? s : a.id.compareTo(b.id);
    });
    final mergedLedgers = normalizeLedgers([
      for (final r in ledgerRecs)
        Ledger.fromJson(Map<String, dynamic>.from(r.data ?? {'id': r.id})),
    ]);

    final categories = <Category>[];
    final meta = <String, RecordMeta>{};
    for (final r in ledgerRecs) {
      meta[_mkey(SyncType.ledger, r.id)] = RecordMeta(rev: r.rev, by: r.by);
    }
    for (final r in catRecs) {
      categories.add(
        Category.fromJson(Map<String, dynamic>.from(r.data ?? {'id': r.id})),
      );
      meta[_mkey(r.type, r.id)] = RecordMeta(rev: r.rev, by: r.by);
    }

    final projects = <Project>[];
    for (final r in result.records.values) {
      if (r.type != SyncType.proj || r.dead) continue;
      projects.add(
        Project.fromJson(Map<String, dynamic>.from(r.data ?? {'id': r.id})),
      );
      meta[_mkey(r.type, r.id)] = RecordMeta(rev: r.rev, by: r.by);
    }
    final projIds = {for (final p in projects) p.id};

    final loans = <Loan>[];
    final topupsByLoan = <String, List<Topup>>{};
    final repaysByLoan = <String, List<Repayment>>{};
    for (final r in result.records.values) {
      if (r.type == SyncType.topup && !r.dead) {
        if (!result.records.containsKey('loan/${r.parent}')) {
          skippedOrphans++;
          continue;
        }
        final t = Topup.fromJson(Map<String, dynamic>.from(r.data ?? {}));
        (topupsByLoan[r.parent] ??= []).add(
          Topup(id: r.id, amount: t.amount, date: t.date, note: t.note),
        );
        meta[_mkey(r.type, r.id)] = RecordMeta(rev: r.rev, by: r.by);
      } else if (r.type == SyncType.repay && !r.dead) {
        if (!result.records.containsKey('loan/${r.parent}')) {
          skippedOrphans++;
          continue;
        }
        final x = Repayment.fromJson(Map<String, dynamic>.from(r.data ?? {}));
        (repaysByLoan[r.parent] ??= []).add(
          Repayment(id: r.id, amount: x.amount, date: x.date, note: x.note),
        );
        meta[_mkey(r.type, r.id)] = RecordMeta(rev: r.rev, by: r.by);
      }
    }
    // Loan rows whose parent lost (deleted) are dropped with the children.
    for (final r in result.records.values) {
      if (r.type != SyncType.loan || r.dead) continue;
      final d = Map<String, dynamic>.from(r.data ?? {'id': r.id});
      loans.add(
        Loan(
          id: r.id,
          person: '${d['person'] ?? ''}',
          kind: d['kind'] == 'borrowed' ? 'borrowed' : 'lent',
          lent: d['lent'] is num ? (d['lent'] as num).toDouble() : 0,
          dateLent: d['dateLent'] is int
              ? d['dateLent'] as int
              : DateTime.now().millisecondsSinceEpoch,
          dueDate: d['dueDate'] is int ? d['dueDate'] as int : null,
          note: '${d['note'] ?? ''}',
          remindAt: d['remindAt'] is int ? d['remindAt'] as int : 0,
          ledgerId: ledgerIdFromJson(d['ledgerId']),
          splitOf: d['splitOf'] is String && (d['splitOf'] as String).isNotEmpty
              ? d['splitOf'] as String
              : null,
          topups: topupsByLoan[r.id] ?? const [],
          repayments: repaysByLoan[r.id] ?? const [],
        ),
      );
      meta[_mkey(r.type, r.id)] = RecordMeta(rev: r.rev, by: r.by);
    }

    final acctIds = {for (final a in mergedAccounts) a.id};
    final transactions = <Txn>[];
    for (final r in result.records.values) {
      if (r.type != SyncType.txn || r.dead) continue;
      final d = Map<String, dynamic>.from(r.data ?? {'id': r.id});
      final catId = catIds.contains('${d['categoryId'] ?? ''}')
          ? '${d['categoryId']}'
          : 'other';
      final projId = projIds.contains('${d['projectId'] ?? ''}')
          ? '${d['projectId']}'
          : '';
      transactions.add(
        Txn(
          id: r.id,
          type: d['type'] == 'income' ? 'income' : 'expense',
          amount: d['amount'] is num ? (d['amount'] as num).toDouble() : 0,
          categoryId: catId,
          date: d['date'] is int
              ? d['date'] as int
              : DateTime.now().millisecondsSinceEpoch,
          note: '${d['note'] ?? ''}',
          mode: '${d['mode'] ?? 'cash'}',
          accountId: acctIds.contains('${d['accountId'] ?? ''}')
              ? '${d['accountId']}'
              : '',
          projectId: projId,
          ledgerId: ledgerIdFromJson(d['ledgerId']),
          merchant: normalizedMerchant(d['merchant']),
          billId: optionalId(d['billId']),
          billDue: optionalId(d['billDue']),
        ),
      );
      meta[_mkey(r.type, r.id)] = RecordMeta(rev: r.rev, by: r.by);
    }
    final ledgerIds = {for (final l in mergedLedgers) l.id};
    final mergedBills = <Bill>[];
    for (final r in result.records.values) {
      if (r.type != SyncType.bill || r.dead) continue;
      mergedBills.add(
        _attachBill(
          Bill.fromJson({...?r.data, 'id': r.id}),
          categoryIds: catIds,
          accountIds: acctIds,
          ledgerIds: ledgerIds,
        ),
      );
      meta[_mkey(r.type, r.id)] = RecordMeta(rev: r.rev, by: r.by);
    }
    final mergedGoals = <Goal>[];
    for (final r in result.records.values) {
      if (r.type != SyncType.goal || r.dead) continue;
      mergedGoals.add(
        _attachGoal(
          Goal.fromJson({...?r.data, 'id': r.id}),
          ledgerIds: ledgerIds,
        ),
      );
      meta[_mkey(r.type, r.id)] = RecordMeta(rev: r.rev, by: r.by);
    }
    // A move whose goal lost (deleted) goes with it, as loan children do.
    final mergedGoalIds = {for (final g in mergedGoals) g.id};
    final mergedMoves = <GoalMove>[];
    for (final r in result.records.values) {
      if (r.type != SyncType.goalMove || r.dead) continue;
      final move = GoalMove.fromJson({...?r.data, 'id': r.id});
      if (!mergedGoalIds.contains(move.goalId)) {
        skippedOrphans++;
        continue;
      }
      mergedMoves.add(move);
      meta[_mkey(r.type, r.id)] = RecordMeta(rev: r.rev, by: r.by);
    }
    for (final r in acctRecs) {
      meta[_mkey(SyncType.acct, r.id)] = RecordMeta(rev: r.rev, by: r.by);
    }

    final tombs = <TombEntry>[];
    for (final t in result.tombs.values) {
      tombs.add(TombEntry(type: t.type, id: t.id, rev: t.rev, by: t.by));
    }
    if (skippedOrphans > 0) {
      debugPrint('Dhadda: merge dropped $skippedOrphans orphan children.');
    }
    return (
      data: DomainData(
        categories: categories,
        accounts: mergedAccounts,
        ledgers: mergedLedgers,
        transactions: transactions,
        loans: loans,
        projects: projects,
        bills: mergedBills,
        goals: mergedGoals,
        goalMoves: mergedMoves,
        groups: groups,
        qrCards: qrCards,
        captures: captures,
      ),
      meta: meta,
      tombs: tombs,
    );
  }

  /// Merges peer records and applies the result atomically (Phase 2 revert
  /// discipline extended to rev/tomb maps). Never throws: failures restore
  /// everything and surface through the returned error.
  ///
  /// [dropTombstonesFor] removes local tombstones for those `type/id` keys
  /// before merging — used by file imports, where a record the file still
  /// contains should come back (file-restore UX). Safe: a dropped tombstone
  /// means the file holds a live record for the id, so the merge always
  /// adopts it and the result is applied (no memory/database divergence).
  ///
  /// [file] is what only a backup file has, as these never sync: what is
  /// missing here is added in the same write.
  ///
  /// Held under the write lock: the merge is computed from in-memory state
  /// and then written as a wholesale replace, so it must not interleave with
  /// another writer (see [_serialized]).
  Future<({bool changed, int adopted, int tombs, String? error})>
  _mergeAndApply(
    List<SyncRecord> remote, {
    Set<String> dropTombstonesFor = const {},
    _PhoneOnly? file,
  }) => _serialized(
    () => _mergeAndApplyLocked(remote, dropTombstonesFor, file),
  );

  Future<({bool changed, int adopted, int tombs, String? error})>
  _mergeAndApplyLocked(
    List<SyncRecord> remote,
    Set<String> dropTombstonesFor,
    _PhoneOnly? file,
  ) async {
    final d = _domain;
    if (d == null) {
      return (changed: false, adopted: 0, tombs: 0, error: 'not ready');
    }
    final local = <String, SyncRecord>{};
    for (final r in _localV2Records()) {
      local[r.key] = r;
    }
    final localTombs = <String, SyncRecord>{
      for (final t in _tombs.values)
        if (!dropTombstonesFor.contains(t.key))
          t.key: SyncRecord(
            type: t.type,
            id: t.id,
            rev: t.rev,
            by: t.by,
            dead: true,
          ),
    };
    final result = mergeRecords(
      localRecords: local,
      localTombs: localTombs,
      remote: [for (final r in remote) _keepUnknownFields(r, local[r.key])],
    );
    final fileGroups = mergeGroups(groups, file?.groups ?? const []);
    final cardIds = {for (final c in qrCards) c.id};
    final newCards = [
      for (final c in file?.cards ?? const <QrCard>[])
        if (c.id.isNotEmpty && cardIds.add(c.id)) c,
    ];
    final added = fileGroups.added + newCards.length;
    if (!result.changed && added == 0) {
      return (changed: false, adopted: 0, tombs: 0, error: null);
    }
    final mat = _materializeMerge(result);
    final before = _snapshotDomain();
    final removedIds = {
      for (final t in before.transactions)
        if (!mat.data.transactions.any((n) => n.id == t.id)) t.id,
    };
    final prevUpdated = updatedAt;
    final prevRevs = Map.of(_revs);
    final prevTombs = Map.of(_tombs);
    try {
      final cards = [...qrCards, ...newCards];
      await _atomic(d, () async {
        await d.applyV2(data: mat.data, meta: mat.meta, tombs: mat.tombs);
        if (fileGroups.added > 0) await d.saveGroups(fileGroups.groups);
        if (newCards.isNotEmpty) await d.saveQrCards(cards);
      });
      if (fileGroups.added > 0) {
        groups = fileGroups.groups;
        _groupKinds = mergeGroupKinds(_groupKinds, file!.kinds, {
          for (final g in groups) g.kind,
        });
      }
      qrCards = cards;
      categories = mat.data.categories;
      accounts = mat.data.accounts.isEmpty
          ? defaultAccounts()
          : mat.data.accounts;
      _ledgers = normalizeLedgers(
        mat.data.ledgers.isEmpty ? defaultLedgers() : mat.data.ledgers,
      );
      if (!_ledgers.any((l) => l.id == currentLedgerId)) {
        currentLedgerId = kPersonalLedgerId;
      }
      transactions = mat.data.transactions;
      loans = mat.data.loans;
      projects = mat.data.projects;
      bills = mat.data.bills;
      goals = mat.data.goals;
      goalMoves = mat.data.goalMoves;
      _revs = mat.meta;
      _tombs = {for (final t in mat.tombs) t.key: t};
      _sortTxns();
      _reconcileMerchants();
      // Tell the next write that the copy it built its edit against is stale.
      _mergeOverwroteMemory = true;
      updatedAt = DateTime.now().toUtc().toIso8601String();
      _saveAll();
      lastPersistError = null;
      notifyListeners();
      _loansChanged();
      _billsChanged();
      _cleanReceiptsForRemoved(removedIds);
      return (
        changed: true,
        adopted: result.adopted + added,
        tombs: result.tombsChanged,
        error: null,
      );
    } catch (e) {
      _restoreDomain(before, prevUpdated);
      _revs
        ..clear()
        ..addAll(prevRevs);
      _tombs
        ..clear()
        ..addAll(prevTombs);
      _saveFailed(e);
      debugPrint('Dhadda: merge apply failed, reverted (${e.runtimeType})');
      notifyListeners();
      return (changed: false, adopted: 0, tombs: 0, error: '$e');
    }
  }

  /// Applies a v2 peer snapshot with record-level merge. Human message for
  /// snackbars; never throws into the UI.
  Future<String> importSnapshotV2(String raw) async {
    final snap = V2Snapshot.tryDecode(raw);
    if (snap == null) return 'Could not read that sync data.';
    if (!_v2ready) await _ensureV2Init(_prefs!);
    final r = await _mergeAndApply(snap.records);
    if (r.error != null) {
      return 'Could not save the sync merge. Nothing was changed.';
    }
    if (!r.changed) return 'Already in sync.';
    final n = r.adopted + r.tombs;
    return 'Synced $n change${n == 1 ? '' : 's'} from ${snap.deviceName}.';
  }

  /// Uniform network ingest for every sync transport: v2 payloads merge by
  /// revision; v1 payloads convert to baseline rev-0 records and merge the
  /// same way (never whole-replace). Malformed payloads throw for the
  /// existing friendly-error UX.
  Future<String> ingestPeerSnapshot(
    String raw, {
    String peerName = 'device',
  }) async {
    final fmt = V2Snapshot.detectFormat(raw);
    if (fmt == 2) return importSnapshotV2(raw);
    if (fmt == 1) {
      final Snapshot remote;
      try {
        remote = Snapshot.decode(raw);
      } catch (_) {
        throw FormatException('Could not read that snapshot.');
      }
      if (!_v2ready) await _ensureV2Init(_prefs!);
      final r = await _mergeAndApply(v1ToRev0Records(remote));
      if (r.error != null) {
        return 'Could not save the sync merge. Nothing was changed.';
      }
      // Profile settings ride in the v1 half of every relay payload; keep
      // the peer's icons/avatar in step with its account records.
      await applyAvatarSettings(remote.avatarSettings());
      if (!r.changed) return 'Already in sync.';
      final n = r.adopted + r.tombs;
      return 'Synced $n change${n == 1 ? '' : 's'} from $peerName.';
    }
    throw FormatException('Could not read that snapshot.');
  }
}
