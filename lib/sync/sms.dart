import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'capture_sort.dart' show CaptureRecord, captureId, chargeId;

export 'sms_parse.dart';

/// The inbox could not be read: never the same as an empty one.
class SmsReadFailed implements Exception {
  const SmsReadFailed();
}

/// Reads the SMS inbox through the native bridge (opt-in only).
/// Nothing leaves the device; parsed entries are saved only after
/// the user ticks them.
class SmsReader {
  static const _ch = MethodChannel('expense/sms');
  static const _idsKey = 'expense_sms_ids_v1';

  static Future<bool> ensurePermission() async {
    try {
      return await _ch.invokeMethod<bool>('ensurePermission') ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// Whether reading is allowed now; never asks.
  static Future<bool> hasPermission() async {
    try {
      return await _ch.invokeMethod<bool>('hasPermission') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// This app's page in the system settings, for when Android no longer asks.
  static Future<void> openSettings() async {
    try {
      await _ch.invokeMethod<void>('openSettings');
    } catch (_) {}
  }

  /// Newest first, from [since] (ms) and never older than 90 days.
  /// Throws [SmsReadFailed].
  static Future<List<Map<String, dynamic>>> readInbox(
      {int limit = 100, int? since}) async {
    try {
      final raw = await _ch.invokeMethod<List>(
          'readInbox', {'limit': limit, 'since': ?since});
      if (raw == null) throw const SmsReadFailed();
      return raw
          .whereType<Map>()
          .map((m) => Map<String, dynamic>.from(m))
          .toList();
    } catch (_) {
      throw const SmsReadFailed();
    }
  }

  /// The message [record] was made from, looked up again because its text is
  /// never stored. Null without permission (never asks), on failure, or when
  /// it is no longer in the inbox.
  static Future<({String sender, String body})?> original(
    CaptureRecord record,
  ) async {
    if (!await hasPermission()) return null;
    try {
      final raw = await _ch.invokeMethod<List>('readAt', {'date': record.date});
      for (final row in (raw ?? const []).whereType<Map>()) {
        final sender = '${row['sender'] ?? ''}';
        final body = '${row['body'] ?? ''}';
        final date = (row['date'] as num?)?.toInt() ?? 0;
        final id = captureId(sender, body, date);
        if (id == record.id || chargeId(id) == record.id) {
          return (sender: sender, body: body);
        }
      }
    } catch (_) {}
    return null;
  }

  static Future<Set<String>> importedIds() async {
    try {
      final p = await SharedPreferences.getInstance();
      return (p.getStringList(_idsKey) ?? []).toSet();
    } catch (_) {
      return {};
    }
  }

  static Future<void> markImported(Iterable<String> ids) async {
    try {
      final p = await SharedPreferences.getInstance();
      final cur = (p.getStringList(_idsKey) ?? []).toList();
      cur.addAll(ids);
      // Cap exists so prefs can't grow without bound. 2000 bank SMS is
      // years of heavy use; eviction stays oldest-first, which can only
      // re-import a message older than the whole window (dedup relies on
      // ids surviving, so fresh installs aside this is belt-and-braces).
      while (cur.length > 2000) {
        cur.removeAt(0);
      }
      await p.setStringList(_idsKey, cur);
    } catch (_) {}
  }
}