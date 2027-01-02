import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// "Ask right away": the phone's side of it, through channel "expense/ask"
/// (AskWorker.kt). Safe to call where the channel is missing.
class AskAlerts extends ChangeNotifier {
  static const channel = MethodChannel('expense/ask');

  /// False on web, desktop and a phone build without the channel.
  bool available = false;

  /// The switch on Automatic tracking.
  bool on = false;

  /// Notifications are allowed and the channel for questions is not blocked.
  bool notify = false;

  /// Android says when an SMS arrives.
  bool sms = false;

  Future<T?> _call<T>(String method, [Object? arguments]) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      return await channel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      available = false;
    } catch (_) {}
    return null;
  }

  void _take(Map<Object?, Object?>? status) {
    if (status == null) return;
    available = true;
    on = status['on'] == true;
    notify = status['notify'] == true;
    sms = status['sms'] == true;
    notifyListeners();
  }

  Future<void> refresh() async =>
      _take(await _call<Map<Object?, Object?>>('status'));

  /// Asks Android for what the notification needs.
  Future<void> permit() async =>
      _take(await _call<Map<Object?, Object?>>('permit'));

  Future<void> setOn(bool value) async {
    await _call<void>('setOn', {'on': value});
    if (!value) await cancelAll();
    await refresh();
  }

  /// Off and nothing left showing, for "Erase all". Both are sent at once, so
  /// they arrive even when nothing waits for the answer.
  Future<void> clear() async {
    on = false;
    await Future.wait([
      _call<void>('setOn', {'on': false}),
      cancelAll(),
    ]);
    notifyListeners();
  }

  Future<void> openSettings() => _call<void>('openSettings');

  Future<void> show(Map<String, Object?> notice) =>
      _call<void>('show', notice);

  Future<void> cancel(String tag) => _call<void>('cancel', {'tag': tag});

  Future<void> cancelAll() => _call<void>('cancelAll');

  /// What is showing now. [asks]: still a question. [undo]: offers Undo.
  Future<List<({String tag, bool asks, bool undo})>> shown() async {
    final list = await _call<List<Object?>>('shown');
    return [
      for (final map in (list ?? const []).whereType<Map<Object?, Object?>>())
        (
          tag: '${map['tag']}',
          asks: map['asks'] == true,
          undo: map['undo'] == true,
        ),
    ];
  }

  /// Takes the "Saved" notices away: their Undo belongs to the closed app.
  Future<void> cancelSaved() async {
    for (final n in await shown()) {
      if (n.undo) await cancel(n.tag);
    }
  }

  /// This engine has its store loaded and takes jobs.
  Future<void> ready() => _call<void>('ready');

  /// Answers once no other engine has a store loaded.
  Future<void> idle() => _call<void>('idle');

  @visibleForTesting
  void reset() {
    available = on = notify = sms = false;
  }
}

final askAlerts = AskAlerts();
