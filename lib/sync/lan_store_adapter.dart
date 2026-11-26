// Adapts the real ExpenseStore to the LAN server's row interface.
// Reuses the existing v2 record protocol (rev/by/tombstones) and the store's
// repository merge path, so validation and derived totals stay consistent.
import 'dart:convert';

import '../home_layout.dart';
import '../store.dart';
import 'lan_server.dart';
import 'sync_v2.dart';

class ExpenseLanDataStore implements LanDataStore {
  final ExpenseStore store;
  ExpenseLanDataStore(this.store);

  // Settings come from plain fields, not v2 records, so they need their own
  // revision. It must be stable across reads or every snapshot looks changed
  // and the web client pulls forever.
  int _settingsUa = 0;
  String _settingsFingerprint = '';

  /// Web layout ids in their default order, with the phone sections they
  /// mirror. The phone has no pace/payment/lent sections, so those keep their
  /// web defaults and only their visibility is local to the web.
  static const _webOrder = ['summary', 'pace', 'category', 'recent', 'payment', 'lent'];
  static const _webSpans = {
    'summary': 12, 'pace': 8, 'category': 4,
    'recent': 5, 'payment': 3, 'lent': 4,
  };
  static const _toPhone = {
    'summary': 'balance', 'category': 'categories', 'recent': 'recent',
  };
  static const _toWeb = {
    'balance': 'summary', 'categories': 'category', 'recent': 'recent',
  };

  String get _accentHex =>
      '#${(store.accent & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  String get _onAccent {
    final r = ((store.accent >> 16) & 0xFF) / 255;
    final g = ((store.accent >> 8) & 0xFF) / 255;
    final b = (store.accent & 0xFF) / 255;
    return (0.2126 * r + 0.7152 * g + 0.0722 * b) >= 0.5 ? '#1A0D11' : '#F5F7F6';
  }

  Map<String, dynamic> get _accentValue => {
        'name': ExpenseStore.accentName(store.accent),
        'hex': _accentHex,
        'onAccent': _onAccent,
      };

  String get _webHomeLayout {
    final visible = {for (final s in store.homeLayout) s.section.id: s.visible};
    return jsonEncode(_webOrder.map((id) {
      final phoneId = _toPhone[id];
      return {
        'id': id,
        'span': _webSpans[id],
        'hidden': phoneId == null ? false : visible[phoneId] != true,
      };
    }).toList());
  }

  /// Web-facing account list: the same icon/emoji and order the phone uses.
  List<Map<String, dynamic>> get _accounts => store.ledgers()
      .map((l) => {
            'id': l.id,
            'name': l.name,
            'icon': l.iconValue,
            'iconType': l.iconType,
            'iconValue': l.effectiveIconValue,
            'sortOrder': l.sortOrder,
          })
      .toList();

  /// Web edits send {id, span, hidden}[]; the phone only understands
  /// {id, visible}. Keep every unsupported section as it was.
  String _phoneLayoutFromWeb(dynamic value) {
    if (value is! String) return encodeHomeLayout(store.homeLayout);
    try {
      final rows = jsonDecode(value) as List;
      final hidden = <String, bool>{};
      for (final row in rows) {
        if (row is! Map<String, dynamic>) continue;
        final id = '${row['id'] ?? ''}';
        if (id.isNotEmpty) hidden[id] = row['hidden'] == true;
      }
      final next = store.homeLayout.map((setting) {
        final webId = _toWeb[setting.section.id];
        if (webId == null || !hidden.containsKey(webId)) return setting;
        return HomeSectionSetting(
          section: setting.section,
          visible: hidden[webId] != true,
        );
      }).toList();
      return encodeHomeLayout(next);
    } catch (_) {
      return encodeHomeLayout(store.homeLayout);
    }
  }

  @override
  List<Map<String, dynamic>> rows() {
    final decoded = jsonDecode(store.exportSnapshotV2());
    final list = (decoded['records'] as List? ?? const []);
    final out = <Map<String, dynamic>>[];
    for (final e in list) {
      if (e is! Map<String, dynamic>) continue;
      final type = '${e['t'] ?? ''}';
      final id = '${e['id'] ?? ''}';
      if (type.isEmpty || id.isEmpty) continue;
      final row = <String, dynamic>{
        't': type,
        'id': id,
        'ua': e['rev'] ?? 0,
        'device_id': '${e['by'] ?? ''}',
        'd': e['dead'] == true ? 1 : 0,
        'data': e['d'] is Map<String, dynamic> ? e['d'] : <String, dynamic>{},
      };
      final parent = '${e['parent'] ?? ''}';
      if (parent.isNotEmpty) row['parent'] = parent;
      out.add(row);
    }
    final values = {
      'userName': store.userName,
      'currency': store.currency,
      'calendarSystem': store.calendarSystem,
      'homeLayout': _webHomeLayout,
      'accent': _accentValue,
      'accounts': _accounts,
      // The web client stores scalar settings rows in meta as-is; encode the
      // profile object so it arrives without touching the pairing renderer.
      'avatar': jsonEncode(store.avatarSettingsValue()),
    };
    final fingerprint = values.toString();
    if (fingerprint != _settingsFingerprint) {
      _settingsFingerprint = fingerprint;
      _settingsUa = DateTime.now().millisecondsSinceEpoch;
    }
    for (final entry in values.entries) {
      out.add({
        't': 'settings',
        'id': entry.key,
        'ua': _settingsUa,
        'device_id': store.deviceId,
        'd': 0,
        'data': {'value': entry.value},
      });
    }
    return out;
  }

  @override
  Future<void> applyRows(List<Map<String, dynamic>> incoming) async {
    if (incoming.isEmpty) return;
    final settings = incoming.where((r) => r['t'] == 'settings').map((row) {
      if (row['id'] != 'homeLayout') return row;
      final phoneLayout = _phoneLayoutFromWeb((row['data'] as Map?)?['value']);
      return <String, dynamic>{
        ...row,
        'data': {'value': phoneLayout},
      };
    }).toList();
    if (settings.isNotEmpty) await store.applyCloudRows(settings);
    final records = <SyncRecord>[];
    for (final r in incoming) {
      final type = '${r['t'] ?? ''}';
      final id = '${r['id'] ?? ''}';
      if (!SyncType.known.contains(type) || id.isEmpty) continue;
      records.add(SyncRecord(
        type: type,
        id: id,
        rev: (r['ua'] as num?)?.toInt() ?? 0,
        by: '${r['device_id'] ?? ''}',
        dead: r['d'] == 1,
        parent: '${r['parent'] ?? ''}',
        data: r['data'] is Map<String, dynamic>
            ? Map<String, dynamic>.from(r['data'] as Map)
            : null,
      ));
    }
    if (records.isEmpty) return;
    final envelope = V2Snapshot(
      deviceId: 'lan-computer',
      deviceName: 'Computer',
      exportedAt: DateTime.now().toUtc().toIso8601String(),
      records: records,
    ).encode();
    await store.ingestPeerSnapshot(envelope, peerName: 'Computer');
  }
}
