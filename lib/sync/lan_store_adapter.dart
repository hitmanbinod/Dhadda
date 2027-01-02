// Adapts the real ExpenseStore to the LAN server's row interface.
// Reuses the existing v2 record protocol (rev/by/tombstones) and the store's
// repository merge path, so validation and derived totals stay consistent.
import 'dart:convert';

import 'package:flutter/material.dart' show Brightness, Color, IconData, Icons;

import '../data/domain_store.dart' show RecordMeta;
import '../category_rules.dart';
import '../home_layout.dart';
import '../insight_layout.dart';
import '../models.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/category_emoji.dart';
import '../theme/palette.dart' show AppColors;
import '../widgets/account_icon.dart' show singleAccountEmoji;
import '../widgets/category_icon.dart' show categoryGlyph;
import '../widgets/emoji_picker.dart' show kEmojiPages;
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
    'recent': 8, 'payment': 4, 'lent': 4,
  };

  /// The spans each card accepts on the web's 12-column grid (mirrors SPANS in
  /// webapp/js/home-layout.js). The phone has no spans, so the owner's last
  /// choice from the web's Edit Home is kept in [ExpenseStore.homeSpans]
  /// (saved with the other settings) and echoed back.
  static const _validSpans = {
    'summary': [12], 'pace': [8, 12], 'category': [4, 6],
    'recent': [6, 8, 12], 'payment': [4, 6], 'lent': [4, 6],
  };
  static const _toPhone = {
    'summary': 'balance', 'category': 'categories', 'recent': 'recent',
  };
  static const _toWeb = {
    'balance': 'summary', 'categories': 'category', 'recent': 'recent',
  };

  /// The accent the phone actually shows: the wallpaper seed while Match
  /// wallpaper is on and resolved (same rule as the app's theme), else the
  /// stored accent.
  int get _shownAccent => (store.materialYou && store.dynamicSeedArgb != null)
      ? store.dynamicSeedArgb!
      : store.accent;

  String get _accentHex =>
      '#${(_shownAccent & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  String get _onAccent {
    final a = _shownAccent;
    final r = ((a >> 16) & 0xFF) / 255;
    final g = ((a >> 8) & 0xFF) / 255;
    final b = (a & 0xFF) / 255;
    return (0.2126 * r + 0.7152 * g + 0.0722 * b) >= 0.5 ? '#1A0D11' : '#F5F7F6';
  }

  static String _hex(Color c) =>
      '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  /// The accent-driven roles the phone renders in [brightness]: the picked
  /// colour, moved only as far as text in it needs (`AppColors.resolve`). The
  /// phone draws the Add button, selected nav item, bars and links with
  /// `primary` and the text on them with `onPrimary`.
  Map<String, String> _accentRoles(Brightness brightness) {
    final seed = Color(_shownAccent);
    final colors = AppColors.resolve(seed: seed, brightness: brightness);
    final scheme = AppColors.schemeFor(seed, brightness);
    return {
      'primary': _hex(colors.accent),
      'onPrimary': _hex(colors.onAccent),
      'primaryContainer': _hex(scheme.primaryContainer),
      'onPrimaryContainer': _hex(scheme.onPrimaryContainer),
    };
  }

  Map<String, dynamic> get _accentValue => {
        'name': ExpenseStore.accentName(_shownAccent),
        'hex': _accentHex,
        'onAccent': _onAccent,
        'light': _accentRoles(Brightness.light),
        'dark': _accentRoles(Brightness.dark),
      };

  /// A saved span, if it is still one the card accepts, else the default.
  int _spanFor(String id) {
    final saved = store.homeSpans[id];
    return saved != null && (_validSpans[id]?.contains(saved) ?? false)
        ? saved
        : _webSpans[id]!;
  }

  String get _webHomeLayout {
    final visible = {for (final s in store.homeLayout) s.section.id: s.visible};
    return jsonEncode(_webOrder.map((id) {
      final phoneId = _toPhone[id];
      return {
        'id': id,
        'span': _spanFor(id),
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
  String _phoneLayoutFromWeb(dynamic value, Map<String, int> spansOut) {
    if (value is! String) return encodeHomeLayout(store.homeLayout);
    try {
      final rows = jsonDecode(value) as List;
      final hidden = <String, bool>{};
      for (final row in rows) {
        if (row is! Map<String, dynamic>) continue;
        final id = '${row['id'] ?? ''}';
        if (id.isEmpty) continue;
        hidden[id] = row['hidden'] == true;
        final span = (row['span'] as num?)?.toInt();
        if (span != null && (_validSpans[id]?.contains(span) ?? false)) {
          spansOut[id] = span;
        }
      }
      final next = store.homeLayout.map((setting) {
        final webId = _toWeb[setting.section.id];
        if (webId == null || !hidden.containsKey(webId)) return setting;
        return setting.copyWith(visible: hidden[webId] != true);
      }).toList();
      return encodeHomeLayout(next);
    } catch (_) {
      return encodeHomeLayout(store.homeLayout);
    }
  }

  /// Glyph code points the web draws chrome with, from the phone's own
  /// [AppIcons] so the two never drift. Static, so computed once.
  static final Map<String, int> _uiGlyphs = {
    'add': AppIcons.add.codePoint,
    'search': AppIcons.search.codePoint,
    'close': AppIcons.close.codePoint,
    'delete': AppIcons.delete.codePoint,
    'archive': AppIcons.archive.codePoint,
    'merge': AppIcons.merge.codePoint,
    'dragHandle': AppIcons.dragHandle.codePoint,
    'edit': AppIcons.edit.codePoint,
    'back': AppIcons.back.codePoint,
    'chevronLeft': AppIcons.chevronLeft.codePoint,
    'chevronRight': AppIcons.chevronRight.codePoint,
    'chevronDown': AppIcons.chevronDown.codePoint,
    'chevronUp': AppIcons.chevronUp.codePoint,
    'check': AppIcons.check.codePoint,
    'sync': AppIcons.sync.codePoint,
    'refresh': AppIcons.refresh.codePoint,
    'visible': AppIcons.visible.codePoint,
    'hidden': AppIcons.hidden.codePoint,
    'calendar': AppIcons.calendar.codePoint,
    'filter': AppIcons.filter.codePoint,
    'moreVertical': AppIcons.moreVertical.codePoint,
    'moreHorizontal': AppIcons.moreHorizontal.codePoint,
    'income': AppIcons.income.codePoint,
    'expense': AppIcons.expense.codePoint,
    'theme': AppIcons.theme.codePoint,
    'computer': AppIcons.computer.codePoint,
    'lock': AppIcons.lock.codePoint,
    'arrowUp': AppIcons.arrowUp.codePoint,
    'arrowDown': AppIcons.arrowDown.codePoint,
    'info': AppIcons.info.codePoint,
    'sparkle': AppIcons.sparkle.codePoint,
    'restart': AppIcons.restart.codePoint,
    // The Add drawer's Details card rows (the phone's add_screen.dart).
    'time': AppIcons.time.codePoint,
    'merchant': AppIcons.merchant.codePoint,
    'ledger': AppIcons.account.codePoint,
    'event': AppIcons.event.codePoint,
    'note': AppIcons.note.codePoint,
  };

  /// The one glyph that is an SVG asset and not in a font.
  static const _accountAllSvg = '/icons/account_all.svg';

  /// The tabs' glyphs, at rest and open, as the phone's bar draws them.
  static final Map<String, Object> _navGlyphs = {
    for (final (i, name) in const [
      'home',
      'history',
      'insights',
      'ledger',
    ].indexed)
      name: {
        'rest': AppIcons.tabs[i].rest.codePoint,
        'open': AppIcons.tabs[i].open.codePoint,
      },
  };

  /// What the phone draws for each category, account and event, resolved by
  /// the app's own resolvers so the web never re-implements them. `cp` is a
  /// code point of the phone's own icon font (or of MaterialIcons, for a glyph
  /// that font does not have), `emoji` replaces it when the phone shows an
  /// emoji, `symbol` is a currency text glyph (Salary), `color` is ARGB.
  String get _glyphs {
    final categories = <String, dynamic>{};
    for (final c in store.categories) {
      final emoji = CategoryEmoji.of(c.id);
      if (emoji != null && emoji.isNotEmpty) {
        categories[c.id] = {'emoji': emoji, 'color': c.shownColor};
        continue;
      }
      final g = categoryGlyph(c);
      final icon = renderIcon(g.icon);
      categories[c.id] = {
        'cp': icon.codePoint,
        if (g.symbol != null) 'symbol': g.symbol,
        'color': c.shownColor,
      };
    }
    final accounts = <String, dynamic>{};
    for (final l in store.ledgers()) {
      final value =
          l.iconValue.isEmpty ? defaultAccountIconValue(l.id) : l.iconValue;
      final emoji = l.iconType == kAccountIconTypeEmoji
          ? singleAccountEmoji(value)
          : '';
      accounts[l.id] = emoji.isNotEmpty
          ? {'emoji': emoji}
          : value == kAccountIconAll
          ? {'svg': _accountAllSvg}
          : {
              'cp': renderIcon(
                accountIconDataForKey(value) ??
                    Icons.account_balance_wallet_outlined,
              ).codePoint,
            };
    }
    final events = <String, dynamic>{};
    for (final p in store.projects) {
      events[p.id] = {'cp': renderIcon(p.iconData).codePoint, 'color': p.color};
    }
    return jsonEncode({
      'categories': categories,
      'accounts': accounts,
      'events': events,
      // The glyph each payment-method type draws (renderPaymentIcon), for the
      // computer's payment tiles and list.
      'payment': {
        for (final t in const ['cash', 'bank', 'card', 'wallet', 'other'])
          t: renderPaymentIcon(t).codePoint,
      },
      'ui': {
        ..._uiGlyphs,
        'accountAll': _accountAllSvg,
        'nav': _navGlyphs,
      },
      'pick': pickerChoices,
    });
  }

  /// What the phone's icon, colour and emoji pickers offer, computed from the
  /// same consts the pickers read, so the computer's editors list exactly
  /// those and never a copy. Each icon is `{v, cp}`: `v` is the code point
  /// the phone stores, `cp` the glyph it draws for it ([renderIcon]).
  static Map<String, dynamic> get pickerChoices => {
        'categoryIcons': [
          for (final page in kCategoryIconPages)
            [for (final icon in page) _pickIcon(icon)],
        ],
        'iconChoices': [for (final icon in kIconChoices) _pickIcon(icon)],
        'colors': [...kColorChoices],
        'emoji': [
          for (final page in kEmojiPages) [...page],
        ],
        'accountIcons': [
          for (final page in kAccountIconPages)
            [
              for (final e in page)
                {'key': e.key, 'cp': renderIcon(e.value).codePoint},
            ],
        ],
      };

  static Map<String, int> _pickIcon(IconData icon) =>
      {'v': icon.codePoint, 'cp': renderIcon(icon).codePoint};

  /// The settings the web mirrors. The accent is the colour the phone shows:
  /// the wallpaper seed while Match wallpaper is on and resolved.
  Map<String, dynamic> _settingsValues() => {
        'userName': store.userName,
        'currency': store.currency,
        // The symbol the phone shows (रू, ₹, \$…), so the web never guesses.
        'currencySymbol': store.currencySymbol,
        'calendarSystem': store.calendarSystem,
        'homeLayout': _webHomeLayout,
        'homeChart': store.homeChart,
        // Customize insights: the phone's whole list, [{id, visible}] in order.
        'insightLayout': encodeInsightLayout(store.insightLayout),
        // Auto-category rules, in order (first match wins).
        'categoryRules': encodeCategoryRules(store.categoryRules),
        'accent': _accentValue,
        'themeMode': store.themeMode,
        'accounts': _accounts,
        // The web client stores scalar settings rows in meta as-is; encode the
        // profile object so it arrives without touching the pairing renderer.
        'avatar': jsonEncode(store.avatarSettingsValue()),
        'glyphs': _glyphs,
      };

  List<Map<String, dynamic>> _settingsRows(Map<String, dynamic> values) => [
        for (final entry in values.entries)
          {
            't': 'settings',
            'id': entry.key,
            'ua': _settingsUa,
            'device_id': store.deviceId,
            'd': 0,
            'data': {'value': entry.value},
          },
      ];

  /// Current settings values. Stamps a new revision when the fingerprint
  /// moved (strictly increasing, so two quick changes never tie).
  Map<String, dynamic> _stampSettings() {
    final values = _settingsValues();
    final fingerprint = values.toString();
    if (fingerprint != _settingsFingerprint) {
      _settingsFingerprint = fingerprint;
      final now = DateTime.now().millisecondsSinceEpoch;
      _settingsUa = now > _settingsUa ? now : _settingsUa + 1;
    }
    return values;
  }

  static Map<String, dynamic> _row(SyncRecord r) {
    final row = <String, dynamic>{
      't': r.type,
      'id': r.id,
      'ua': r.rev,
      'device_id': r.by,
      'd': r.dead ? 1 : 0,
      'data': r.data ?? <String, dynamic>{},
    };
    if (r.parent.isNotEmpty) row['parent'] = r.parent;
    return row;
  }

  @override
  List<Map<String, dynamic>> rows() =>
      [for (final chunk in rowChunks(1 << 30)) ...chunk];

  /// [rows] in slices of about [size], built lazily (the server yields to the
  /// event loop between slices so a 50,000-entry ledger never stalls the UI).
  @override
  Iterable<List<Map<String, dynamic>>> rowChunks(int size) sync* {
    for (final chunk in store.allV2RecordChunks(size)) {
      yield [
        for (final r in chunk)
          if (r.type.isNotEmpty && r.id.isNotEmpty) _row(r),
      ];
    }
    yield _settingsRows(_stampSettings());
  }

  /// Current rows for just the records [incoming] names (used to resolve a
  /// push from the computer without building the whole ledger).
  @override
  List<Map<String, dynamic>> rowsFor(List<Map<String, dynamic>> incoming) {
    final keys = <String>{};
    final settingIds = <String>{};
    for (final r in incoming) {
      final type = '${r['t'] ?? ''}';
      final id = '${r['id'] ?? ''}';
      if (type == 'settings') {
        settingIds.add(id);
      } else if (type.isNotEmpty && id.isNotEmpty) {
        keys.add('$type/$id');
      }
    }
    final out = <Map<String, dynamic>>[
      for (final r in store.v2RecordsFor(keys)) _row(r),
    ];
    final tombs = store.tombstoneEntries;
    for (final k in keys) {
      final t = tombs[k];
      if (t != null) {
        out.add(_row(SyncRecord(
            type: t.type, id: t.id, rev: t.rev, by: t.by, dead: true)));
      }
    }
    if (settingIds.isNotEmpty) {
      out.addAll(_settingsRows(_stampSettings())
          .where((r) => settingIds.contains(r['id'])));
    }
    return out;
  }

  // ---------------- incremental changes ----------------
  //
  // The host asks for "what changed since last time". Records carry a revision
  // that every edit bumps, so a pass of integer compares over the revision
  // index finds them; only those records are then built and encoded. The
  // three ordered types (categories, accounts, ledgers) hold their list
  // position in the record data and an account reorder does not bump a
  // revision, so those few are compared by content instead.

  Map<String, RecordMeta> _sentRevs = {};
  Map<String, int> _sentTombs = {};
  Map<String, String> _sentOrdered = {};
  String _sentSettings = '';
  bool _baseline = false;

  static bool _isOrdered(String key) =>
      key.startsWith('${SyncType.cat}/') ||
      key.startsWith('${SyncType.acct}/') ||
      key.startsWith('${SyncType.ledger}/');

  static String _orderedSig(SyncRecord r) =>
      '${r.rev}|${r.by}|${jsonEncode(r.data)}';

  /// Records the current state as already delivered (a computer that
  /// connects pulls a full snapshot first).
  void markAllSent() {
    store.trackRecordChanges(true);
    _sentRevs = Map.of(store.recordRevisions);
    _sentTombs = {
      for (final e in store.tombstoneEntries.entries) e.key: e.value.rev,
    };
    _sentOrdered = {
      for (final r in store.orderedV2Records()) r.key: _orderedSig(r),
    };
    _stampSettings();
    _sentSettings = _settingsFingerprint;
    _baseline = true;
  }

  /// Rows that changed since the previous call (or since [markAllSent]).
  /// Cost is proportional to the changes plus an integer-compare pass over
  /// the revision index; nothing is re-encoded for unchanged records.
  List<Map<String, dynamic>> takeChangedRows() {
    if (!_baseline) {
      final all = rows();
      markAllSent();
      return all;
    }
    final out = <Map<String, dynamic>>[];

    // 1+2. Live records and deletions, by revision. The store journals which
    // keys were written since the last call, so this is O(changes); when it
    // cannot say (a wholesale replace such as a sync merge) every key is
    // checked once, with integer compares only.
    final revs = store.recordRevisions;
    final tombs = store.tombstoneEntries;
    final dirty = store.drainChangedRecordKeys();
    final changedKeys = <String>[];
    final deletions = <SyncRecord>[];

    void check(String key) {
      final cur = revs[key];
      if (cur != null) {
        final prev = _sentRevs[key];
        if (!identical(prev, cur)) {
          _sentRevs[key] = cur;
          final same = prev != null && prev.rev == cur.rev && prev.by == cur.by;
          if (!same && !_isOrdered(key)) changedKeys.add(key);
        }
      } else {
        _sentRevs.remove(key);
      }
      final t = tombs[key];
      if (t != null) {
        if (_sentTombs[key] != t.rev) {
          _sentTombs[key] = t.rev;
          deletions.add(SyncRecord(
              type: t.type, id: t.id, rev: t.rev, by: t.by, dead: true));
        }
      } else {
        _sentTombs.remove(key);
      }
    }

    if (dirty != null) {
      dirty.forEach(check);
    } else {
      revs.forEach((key, _) => check(key));
      tombs.forEach((key, _) => check(key));
      if (_sentRevs.length != revs.length) {
        _sentRevs.removeWhere((k, _) => !revs.containsKey(k));
      }
      if (_sentTombs.length != tombs.length) {
        _sentTombs.removeWhere((k, _) => !tombs.containsKey(k));
      }
    }
    if (changedKeys.isNotEmpty) {
      for (final r in store.v2RecordsFor(changedKeys)) {
        out.add(_row(r));
      }
    }
    for (final r in deletions) {
      out.add(_row(r));
    }

    // 3. Ordered types, by content.
    final seen = <String>{};
    for (final r in store.orderedV2Records()) {
      seen.add(r.key);
      final sig = _orderedSig(r);
      if (_sentOrdered[r.key] == sig) continue;
      _sentOrdered[r.key] = sig;
      out.add(_row(r));
    }
    if (_sentOrdered.length != seen.length) {
      _sentOrdered.removeWhere((k, _) => !seen.contains(k));
    }

    // 4. Settings, only when a value actually changed.
    final values = _stampSettings();
    if (_settingsFingerprint != _sentSettings) {
      _sentSettings = _settingsFingerprint;
      out.addAll(_settingsRows(values));
    }
    return out;
  }

  /// Customize insights from the computer: a JSON list of {id, visible}. The
  /// store normalises it (unknown ids dropped, missing cards appended with
  /// their defaults); a value with no known card is ignored.
  Future<void> _applyInsightLayout(dynamic value) async {
    if (value is! String) return;
    try {
      final list = jsonDecode(value);
      if (list is! List) return;
      final known = [
        for (final item in list)
          if (item is Map && insightCardFromId('${item['id']}') != null) item,
      ];
      if (known.isEmpty) return;
      await store.setInsightLayout(decodeInsightLayout(jsonEncode(known)));
    } catch (_) {}
  }

  /// Auto-category rules from the computer: the whole ordered list. Each rule
  /// is cleaned as the phone's Add rule does (text normalised, at least two
  /// characters, a category, a known type); bad ones are dropped.
  Future<void> _applyCategoryRules(dynamic value) async {
    if (value is! String) return;
    try {
      final list = jsonDecode(value);
      if (list is! List) return;
      await store.setCategoryRules(sanitizeCategoryRules([
        for (final item in list)
          if (item is Map) CategoryRule.fromJson(Map<String, dynamic>.from(item)),
      ]));
    } catch (_) {}
  }

  /// The computer sends a category's emoji as `{categoryId: emoji}`; an empty
  /// string clears it, as the phone's Edit category does when an icon is
  /// chosen instead. Unknown categories are ignored.
  Future<void> _applyCategoryEmoji(dynamic value) async {
    if (value is! Map) return;
    for (final e in value.entries) {
      final id = '${e.key}';
      final emoji = e.value is String ? (e.value as String).trim() : '';
      if (emoji.isEmpty) {
        await store.clearCategoryEmoji(id);
      } else if (store.categories.any((c) => c.id == id)) {
        await store.setCategoryEmoji(id, emoji);
      }
    }
  }

  @override
  Future<void> applyRows(List<Map<String, dynamic>> incoming) async {
    if (incoming.isEmpty) return;
    final spans = <String, int>{};
    final emojiChoices = <dynamic>[];
    final settings = <Map<String, dynamic>>[];
    dynamic insights;
    dynamic rules;
    for (final row in incoming) {
      if (row['t'] != 'settings') continue;
      final value = (row['data'] as Map?)?['value'];
      if (row['id'] == 'insightLayout') {
        insights = value;
      } else if (row['id'] == 'categoryRules') {
        rules = value;
      } else if (row['id'] == 'categoryEmoji') {
        // After the records: a new category is created in the same push.
        emojiChoices.add(value);
      } else if (row['id'] == 'homeLayout') {
        settings.add(<String, dynamic>{
          ...row,
          'data': {'value': _phoneLayoutFromWeb(value, spans)},
        });
      } else {
        settings.add(row);
      }
    }
    if (spans.isNotEmpty) await store.setHomeSpans({...store.homeSpans, ...spans});
    if (insights != null) await _applyInsightLayout(insights);
    if (rules != null) await _applyCategoryRules(rules);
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
    if (records.isNotEmpty) {
      _keepBillLinks(records);
      await _ingestRecords(records);
    }
    for (final choice in emojiChoices) {
      await _applyCategoryEmoji(choice);
    }
  }

  /// The computer rebuilds an edited entry from the fields it knows, which
  /// do not include the bill it paid: carry those over from the phone's copy
  /// so a web edit never turns a paid bill unpaid.
  void _keepBillLinks(List<SyncRecord> records) {
    Map<String, Txn>? paid;
    for (final r in records) {
      final data = r.data;
      if (r.type != SyncType.txn || r.dead || data == null) continue;
      if (data.containsKey('billId')) continue;
      paid ??= {
        for (final t in store.transactions)
          if (t.billId != null) t.id: t,
      };
      final old = paid[r.id];
      if (old == null) continue;
      data['billId'] = old.billId;
      if (old.billDue != null) data['billDue'] = old.billDue;
    }
  }

  Future<void> _ingestRecords(List<SyncRecord> records) async {
    final envelope = V2Snapshot(
      deviceId: 'lan-computer',
      deviceName: 'Computer',
      exportedAt: DateTime.now().toUtc().toIso8601String(),
      records: records,
    ).encode();
    final failures = store.saveFailures.value;
    await store.ingestPeerSnapshot(envelope, peerName: 'Computer');
    // Answering "ok" would make the computer drop a change that is not saved
    // here. An error keeps it there, to be sent again.
    if (store.saveFailures.value != failures) {
      throw StateError('not saved');
    }
  }
}
