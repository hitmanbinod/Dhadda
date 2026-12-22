import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../store.dart';
import '../sync/bill_pay.dart';
import 'bill_pay_sheets.dart';

/// Asks "Did you pay?" when Dhadda is back after opening a payment app: on a
/// resume, and on a fresh start (the app may have been killed, or locked,
/// meanwhile). Also forgets questions answered some other way. Sits where the
/// app is unlocked.
class BillReturnWatcher extends StatefulWidget {
  const BillReturnWatcher({super.key, required this.child, this.now});

  final Widget child;

  /// Tests pin the clock.
  final DateTime Function()? now;

  @override
  State<BillReturnWatcher> createState() => _BillReturnWatcherState();
}

class _BillReturnWatcherState extends State<BillReturnWatcher>
    with WidgetsBindingObserver {
  late final ExpenseStore _store;

  /// The app was really left (not only covered by the notification shade).
  bool _left = false;
  bool _started = false;

  DateTime get _now => (widget.now ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _store = context.read<ExpenseStore>();
    _store.addListener(_onStore);
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onStore());
  }

  @override
  void dispose() {
    _store.removeListener(_onStore);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      _left = true;
    } else if (state == AppLifecycleState.resumed && _left) {
      _left = false;
      unawaited(_ask());
    }
  }

  void _onStore() {
    if (!mounted || !_store.loaded) return;
    if (!_started) {
      _started = true;
      unawaited(_ask());
    } else {
      unawaited(BillPay.instance.prune(_store, _now));
    }
  }

  Future<void> _ask() async {
    // Let a pending rebuild happen first: the app locks while it is away, and
    // until that frame this widget is still here, above what would become the
    // PIN screen. A question there would show amounts to anyone.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || !_store.loaded) return;
    final pay = BillPay.instance;
    await pay.load();
    await pay.prune(_store, _now);
    if (!mounted) return;
    final now = _now;
    BillPending? next;
    for (final bill in _store.bills) {
      final p = pay.pendingFor(_store, bill.id);
      if (p == null) continue;
      // Once by itself, and again while the payment is likely still going on.
      // After that the bill and its row keep asking.
      if (p.asked && now.difference(p.lastTap) > kBillAskWindow) continue;
      if (next == null || p.lastTap.isAfter(next.lastTap)) next = p;
    }
    if (next == null) return;
    await showDidYouPay(context, _store, next.billId, now: now);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
