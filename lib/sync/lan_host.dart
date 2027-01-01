// Owning controller for phone-hosted LAN sync. Survives screen navigation and
// is the seam Phase 7's foreground service will talk to.
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../store.dart';
import 'lan_foreground.dart';
import 'lan_persistence.dart';
import 'permissions.dart';
import 'lan_server.dart';
import 'lan_store_adapter.dart';

/// Shared controller: one phone-hosted server per app process.
final LanHostController lanHost = LanHostController();

/// The app's own copy of a file the computer page asks for. The page's logo is
/// the app icon, so the app carries that picture once.
String lanAssetKey(String name) => name == 'webapp/assets/logo.png'
    ? 'assets/icon/app_icon.png'
    : name;

class LanHostController extends ChangeNotifier {
  LanServer? _server;
  ExpenseStore? _store;
  PrefsLanTrustStore? _trust;
  String? _code;
  DateTime? _codeAt;
  bool _starting = false;
  String _networkName = '';
  bool _hasAddress = false;
  Timer? _connectionTimer;
  bool _foregroundStarted = false;

  /// One adapter for the server's lifetime, so settings rows keep a stable
  /// revision instead of a new one per broadcast.
  ExpenseLanDataStore? _data;

  /// Coalesces a burst of store notifications into one broadcast.
  Timer? _broadcastTimer;

  bool get running => _server != null;
  bool get starting => _starting;
  String? get url => _server?.baseUrl;
  String? get code => _code;
  DateTime? get codeAt => _codeAt;
  String get networkName => _networkName;
  bool get hasAddress => _hasAddress;
  List<LanSession> get sessions => _server?.sessions ?? const [];
  List<Map<String, dynamic>> get pendingApprovals =>
      _server?.pendingApprovals ?? const [];
  List<LanTrustedDevice> get trusted => _trust?.all() ?? const [];

  Future<void> prepare() async {
    final trust = PrefsLanTrustStore();
    await trust.load();
    _trust = trust;
    await _refreshNetwork();
    notifyListeners();
  }

  Future<void> _refreshNetwork() async {
    try {
      final ifs = await NetworkInterface.list(
        includeLoopback: false,
        type: InternetAddressType.IPv4,
      );
      // Wi-Fi first: a 10.x cellular interface is often listed before wlan0,
      // and picking it made the shown "Link to PC" address unreachable
      // from the PC. Keep the same order as LanServer._privateAddresses.
      bool wifi(NetworkInterface i) {
        final n = i.name.toLowerCase();
        return n.contains('wlan') || n.contains('wifi');
      }

      final ordered = [
        ...ifs.where(wifi),
        ...ifs.where((i) => !wifi(i)),
      ];
      var found = false;
      var name = '';
      for (final i in ordered) {
        for (final a in i.addresses) {
          if (a.address.startsWith('169.254.')) continue;
          if (a.address.startsWith('192.168.') ||
              a.address.startsWith('10.') ||
              a.address.startsWith('172.')) {
            found = true;
            name = i.name;
            break;
          }
        }
        if (found) break;
      }
      _hasAddress = found;
      _networkName = name;
    } catch (_) {
      _hasAddress = false;
      _networkName = '';
    }
  }

  Future<void> refreshNetwork() async {
    await _refreshNetwork();
    final server = _server;
    if (server != null) await server.refreshAddresses();
    notifyListeners();
  }

  Future<void> start(ExpenseStore store, {int port = 8765}) async {
    if (_server != null || _starting) return;
    _starting = true;
    notifyListeners();
    try {
      _store = store;
      configureLanAssetLoader((name) async {
        final data = await rootBundle.load(lanAssetKey(name));
        return data.buffer.asUint8List(
            data.offsetInBytes, data.lengthInBytes);
      });
      await prepare();
      final data = ExpenseLanDataStore(store);
      _data = data;
      // A computer pulls a full snapshot when it connects; only changes after
      // this point need broadcasting.
      data.markAllSent();
      final server = LanServer(
        data: data,
        trust: _trust,
        options: LanServerOptions(port: port, allowLoopback: port == 0),
      );
      await server.start();
      _server = server;
      _code = server.newCode();
      _codeAt = DateTime.now();
      await refreshNetwork();
      // Phone edits reach the computer within a second.
      store.addListener(_onStoreChanged);
      // Phase 7: keep the process alive while serving. Never required for the
      // app-open version; failures simply leave the foreground server running.
      if (port != 0) {
        await Permissions.ensureNotifications();
        LanForeground.onStopRequested(() => stop());
        _foregroundStarted = await LanForeground.start();
        _connectionTimer = Timer.periodic(const Duration(seconds: 30), (_) {
          LanForeground.updateConnected(sessions.isNotEmpty);
        });
        await LanForeground.updateConnected(false);
      }
    } finally {
      _starting = false;
      notifyListeners();
    }
  }

  void _onStoreChanged() {
    final server = _server;
    if (server == null || (store?.cloudApplying ?? false)) return;
    // No computer listening: skip the work. A computer pulls a full snapshot
    // when it connects, so nothing is lost.
    if (!server.hasLiveConnections) return;
    // One user action can notify several times; send once, shortly after.
    _broadcastTimer ??= Timer(const Duration(milliseconds: 150), _broadcast);
  }

  void _broadcast() {
    _broadcastTimer = null;
    final server = _server;
    final data = _data;
    if (server == null || data == null || (store?.cloudApplying ?? false)) {
      return;
    }
    if (!server.hasLiveConnections) return;
    // The web client merges rows by revision, so rows it already has are
    // skipped there anyway: send only the records whose revision moved. The
    // adapter finds them from the revision index, so the cost follows the
    // number of changes, not the size of the ledger.
    final changed = data.takeChangedRows();
    if (changed.isNotEmpty) unawaited(server.notifyRowsChanged(changed));
  }

  Future<void> stop() async {
    _connectionTimer?.cancel();
    _connectionTimer = null;
    _broadcastTimer?.cancel();
    _broadcastTimer = null;
    _data = null;
    if (_foregroundStarted) {
      _foregroundStarted = false;
      await LanForeground.stop();
    }
    final store = _store;
    if (store != null) {
      try {
        store.removeListener(_onStoreChanged);
        store.trackRecordChanges(false);
      } catch (_) {}
    }
    final server = _server;
    _server = null;
    _code = null;
    _codeAt = null;
    _store = null;
    await server?.stop();
    notifyListeners();
  }

  String newCode() {
    final code = _server?.newCode() ?? '';
    _code = code.isEmpty ? null : code;
    _codeAt = code.isEmpty ? null : DateTime.now();
    notifyListeners();
    return code;
  }

  void disconnect(String sid) {
    _server?.disconnect(sid);
    notifyListeners();
  }

  void approve(String sid) => _server?.approve(sid);
  void deny(String sid) => _server?.deny(sid);
  void approveQr(String sid, List<int> epc) =>
      _server?.approveQr(sid, Uint8List.fromList(epc));

  Future<void> forget(String deviceId) async {
    _server?.forget(deviceId);
    _trust?.remove(deviceId);
    notifyListeners();
  }

  Future<void> forgetAll() async {
    _server?.forgetAll();
    for (final d in [...?_trust?.all()]) {
      _trust?.remove(d.id);
    }
    notifyListeners();
  }

  @override
  void dispose() {
    store?.removeListener(_onStoreChanged);
    super.dispose();
  }

  ExpenseStore? get store => _store;
}
