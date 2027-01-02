import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'app_notice.dart';

/// The payment apps' notifications, kept by the phone. Every call is safe off
/// Android and where the phone has no such channel.
class PayApp {
  const PayApp({
    required this.package,
    required this.label,
    this.icon,
    this.known = false,
    this.chosen = false,
    this.seen = false,
  });

  factory PayApp.fromMap(Map<Object?, Object?> map) => PayApp(
    package: '${map['package'] ?? ''}',
    label: '${map['label'] ?? ''}',
    icon: map['icon'] is Uint8List && (map['icon'] as Uint8List).isNotEmpty
        ? map['icon'] as Uint8List
        : null,
    known: map['known'] == true,
    chosen: map['chosen'] == true,
    seen: map['seen'] == true,
  );

  final String package;
  final String label;

  /// The app's own icon as a PNG, when the phone gave one.
  final Uint8List? icon;

  /// On Dhadda's list of payment apps.
  final bool known;

  /// Switched on, so its notifications are read.
  final bool chosen;

  /// Sent a notification since access was given.
  final bool seen;

  PayApp withChosen(bool value) => PayApp(
    package: package,
    label: label,
    icon: icon,
    known: known,
    chosen: value,
    seen: seen,
  );
}

class PayApps extends ChangeNotifier {
  static const _channel = MethodChannel('expense/payapps');

  /// The phone has the channel. False until it has answered once.
  bool available = false;
  bool agreed = false;
  bool allowed = false;
  bool connected = false;

  /// Android may keep the access switch locked, as it does for an app that was
  /// installed from a file. False only where the phone says it does not.
  bool lockable = true;

  /// 'on' | 'off' | 'unknown' | 'none' (the phone has no such setting).
  String autostart = 'none';

  /// The phone's settings were opened to give access. Kept here and not on the
  /// page, because the app lock closes every page on the way out.
  bool givingAccess = false;

  /// How many apps are switched on.
  int chosen = 0;

  /// Still not connected after asking to be.
  bool stopped = false;
  List<PayApp> apps = const [];

  /// Every app that can be opened, once [loadInstalled] has asked. Kept only
  /// while the app runs.
  List<PayApp> installed = const [];
  final Map<String, Future<Uint8List?>> _icons = {};

  /// [installed] and [apps] together, by name.
  List<PayApp> get every =>
      {
        for (final a in installed) a.package: a,
        for (final a in apps) a.package: a,
      }.values.toList()..sort(
        (a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()),
      );

  /// Notices not to be dropped yet, because Undo can still bring them back.
  final Set<String> held = {};

  /// Agreed to and allowed: what waits can be read.
  bool get on => available && agreed && allowed;

  /// [on] with at least one app switched on.
  bool get reading => on && chosen > 0;

  bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<T?> _call<T>(String method, [Object? arguments]) async {
    if (!_android) return null;
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      available = false;
    } catch (_) {}
    return null;
  }

  bool _listening = false;

  /// The phone says so when the listener connects or is stopped.
  void _listen() {
    if (_listening) return;
    _listening = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'changed') await refresh();
    });
  }

  Future<void>? _running;
  bool _again = false;

  /// How things stand, without waking a stopped listener or listing apps.
  Future<void> refreshStatus() async {
    if (await _status()) notifyListeners();
  }

  /// What Settings shows: whether reading works or was stopped. Leaves out the
  /// list of apps, whose icons Android draws anew each time, and tells the
  /// screens only when the answer changed.
  Future<void> refreshStopped() async {
    final before = (available, stopped);
    if (_running != null) return _running;
    if (await _status()) {
      await _reconnect();
    } else {
      stopped = false;
    }
    if (before != (available, stopped)) notifyListeners();
  }

  /// Reads how things stand and the list of apps. A call during another one
  /// reads once more after it.
  Future<void> refresh() {
    if (_running != null) {
      _again = true;
      return _running!;
    }
    return _running = _readAll().whenComplete(() => _running = null);
  }

  Future<void> _readAll() async {
    do {
      _again = false;
      await _read();
    } while (_again);
  }

  Future<bool> _status() async {
    final map = await _call<Map<Object?, Object?>>('status');
    if (map == null) return false;
    _listen();
    available = true;
    agreed = map['agreed'] == true;
    allowed = map['allowed'] == true;
    connected = map['connected'] == true;
    lockable = map['lockable'] != false;
    autostart = '${map['autostart'] ?? 'none'}';
    chosen = map['chosen'] is int ? map['chosen'] as int : 0;
    return true;
  }

  Future<void> _read() async {
    final answered = await _status();
    if (!answered) {
      stopped = false;
      notifyListeners();
      return;
    }
    await _reconnect();
    final list = await _call<List<Object?>>('apps');
    apps = [
      for (final map in (list ?? const []).whereType<Map<Object?, Object?>>())
        PayApp.fromMap(map),
    ];
    notifyListeners();
  }

  /// A listener that Android let go is asked back before it counts as stopped.
  Future<void> _reconnect() async {
    if (reading && !connected) {
      if (await _call<bool>('reconnect') == true) connected = true;
      await _status();
    }
    stopped = reading && !connected;
  }

  /// The owner said yes to the explanation.
  Future<void> agree() async {
    await _call<void>('agree');
    await refresh();
  }

  /// Android's notification access page.
  Future<void> openAccess() {
    givingAccess = !allowed;
    return _call<void>('openAccess');
  }

  /// Dhadda's own page in the phone's settings, where the switch is unlocked.
  Future<void> openAppInfo() {
    givingAccess = true;
    return _call<void>('openAppInfo');
  }

  Future<bool> openAutostart() async =>
      await _call<bool>('openAutostart') ?? false;

  Future<void> loadInstalled() async {
    final list = await _call<List<Object?>>('installed');
    installed = [
      for (final map in (list ?? const []).whereType<Map<Object?, Object?>>())
        PayApp.fromMap(map),
    ];
    notifyListeners();
  }

  /// The list is not kept once the owner has picked.
  void forgetInstalled() => installed = const [];

  /// The app's own icon as a PNG, asked for once.
  Future<Uint8List?> iconOf(PayApp app) =>
      _icons[app.package] ??= app.icon != null
      ? SynchronousFuture(app.icon)
      : _call<Uint8List>('icon', {'package': app.package});

  Future<void> choose(String package, bool value) async {
    final fresh = [
      if (!apps.any((a) => a.package == package))
        ...installed.where((a) => a.package == package),
    ];
    apps = [
      for (final a in [...apps, ...fresh])
        a.package == package ? a.withChosen(value) : a,
    ];
    notifyListeners();
    await _call<void>('choose', {'package': package, 'on': value});
    await refresh();
  }

  Future<List<AppNotice>> waiting() async {
    final list = await _call<List<Object?>>('waiting');
    return [
      for (final map in (list ?? const []).whereType<Map<Object?, Object?>>())
        AppNotice.fromMap(map),
    ];
  }

  Future<void> drop(Iterable<String> ids) async {
    final list = ids.toList();
    if (list.isEmpty) return;
    await _call<void>('drop', {'ids': list});
  }

  /// Forgets what waits, what was chosen and that the owner agreed.
  Future<void> clear() async {
    await _call<void>('clear');
    agreed = false;
    givingAccess = false;
    chosen = 0;
    stopped = false;
    apps = installed = const [];
    _icons.clear();
    held.clear();
    notifyListeners();
  }

  @visibleForTesting
  void reset() {
    available = agreed = allowed = connected = stopped = false;
    lockable = true;
    givingAccess = false;
    autostart = 'none';
    chosen = 0;
    apps = installed = const [];
    _icons.clear();
    held.clear();
    _running = null;
    _again = false;
  }
}

final payApps = PayApps();
