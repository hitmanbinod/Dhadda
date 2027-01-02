import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show IconData;
import 'package:shared_preferences/shared_preferences.dart';

import 'theme/app_icons.dart';

/// What a drop of hold + can open, in the order the Gestures page lists them.
/// [id] is saved: never rename one.
enum QuickAdd {
  expense('expense', 'Add expense', 'Expense', AppIcons.arrowOut),
  income('income', 'Add income', 'Income', AppIcons.arrowIn),
  loan('loan', 'Add loan', 'Loan', AppIcons.loan),
  split('split', 'Split a bill', 'Split', AppIcons.split),
  groupExpense('group', 'Group expense', 'Group', AppIcons.receipt),
  bill('bill', 'Add bill', 'Bill', AppIcons.bill),
  messages('messages', 'Scan messages', 'Messages', AppIcons.sms),
  search('search', 'Search', 'Search', AppIcons.search),
  qr('qr', 'My QR', 'My QR', AppIcons.qr);

  const QuickAdd(this.id, this.label, this.short, this.icon);

  final String id;
  final String label;

  /// Beside three other drops.
  final String short;
  final IconData icon;
}

/// The choices of Settings > Gestures. This phone only: never in a backup or
/// sync. Each is a notifier, so what it switches follows at once.
abstract final class Gestures {
  static const shakeKey = 'expense_shake_hide_v1';
  static const shakeToldKey = 'expense_shake_told_v1';
  static const faceDownKey = 'expense_face_down_v1';
  static const peekKey = 'expense_peek_v1';
  static const holdAddKey = 'expense_hold_add_v1';
  static const dropsKey = 'expense_hold_add_drops_v1';

  static const int maxDrops = 4;
  static const List<QuickAdd> firstDrops = [
    QuickAdd.expense,
    QuickAdd.loan,
    QuickAdd.split,
  ];

  /// A shake hides or shows amounts.
  static final ValueNotifier<bool> shake = ValueNotifier(false);

  /// Laying the phone face down locks, or hides amounts without a PIN.
  static final ValueNotifier<bool> faceDown = ValueNotifier(false);

  /// Holding an eye shows hidden amounts until it is let go.
  static final ValueNotifier<bool> peek = ValueNotifier(true);

  /// Holding + lets its drops out.
  static final ValueNotifier<bool> holdAdd = ValueNotifier(true);

  /// One to [maxDrops] of them, in the order they were picked.
  static final ValueNotifier<List<QuickAdd>> drops = ValueNotifier(firstDrops);

  static SharedPreferences? _prefs;

  static void load(SharedPreferences prefs) {
    _prefs = prefs;
    shake.value = prefs.getBool(shakeKey) ?? false;
    faceDown.value = prefs.getBool(faceDownKey) ?? false;
    peek.value = prefs.getBool(peekKey) ?? true;
    holdAdd.value = prefs.getBool(holdAddKey) ?? true;
    final saved = {
      for (final id in prefs.getStringList(dropsKey) ?? const <String>[])
        for (final drop in QuickAdd.values)
          if (drop.id == id) drop,
    }.take(maxDrops).toList();
    drops.value = saved.isEmpty ? firstDrops : saved;
  }

  static Future<void> setShake(bool on) => _set(shake, shakeKey, on);
  static Future<void> setFaceDown(bool on) => _set(faceDown, faceDownKey, on);
  static Future<void> setPeek(bool on) => _set(peek, peekKey, on);
  static Future<void> setHoldAdd(bool on) => _set(holdAdd, holdAddKey, on);

  static Future<void> _set(
    ValueNotifier<bool> choice,
    String key,
    bool on,
  ) async {
    choice.value = on;
    await (_prefs ??= await SharedPreferences.getInstance()).setBool(key, on);
  }

  /// Adds or takes out [drop]. False when it cannot: there are already
  /// [maxDrops], or it is the last one.
  static Future<bool> toggleDrop(QuickAdd drop) async {
    final now = drops.value;
    final out = now.contains(drop);
    if (out ? now.length == 1 : now.length >= maxDrops) return false;
    drops.value = [
      for (final d in now)
        if (d != drop) d,
      if (!out) drop,
    ];
    await (_prefs ??= await SharedPreferences.getInstance()).setStringList(
      dropsKey,
      [for (final d in drops.value) d.id],
    );
    return true;
  }

  /// True once, for the first shake ever: it is told what it did.
  static bool takeShakeHint() {
    final prefs = _prefs;
    if (prefs == null || (prefs.getBool(shakeToldKey) ?? false)) return false;
    unawaited(prefs.setBool(shakeToldKey, true));
    return true;
  }

  @visibleForTesting
  static void resetForTest() {
    _prefs = null;
    shake.value = faceDown.value = false;
    peek.value = holdAdd.value = true;
    drops.value = firstDrops;
  }
}
