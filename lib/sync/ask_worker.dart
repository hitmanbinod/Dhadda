import 'dart:convert';

import 'package:flutter/widgets.dart';

import '../app_paths.dart';
import '../store.dart';
import 'ask_alerts.dart';
import 'payment_ask.dart';

/// Takes this engine's jobs from now on, and says its store is loaded.
void handleAskJobs(ExpenseStore store) {
  AskAlerts.channel.setMethodCallHandler((call) async {
    if (call.method != 'job') return null;
    try {
      return await runAskJob(
        store,
        jsonDecode(call.arguments as String) as Map<String, dynamic>,
      );
    } catch (e) {
      // The kind only: an error's text could carry a payment's.
      debugPrint('A payment job failed: ${e.runtimeType}');
      return null;
    }
  });
  askAlerts.ready();
}

/// The headless engine: a store and the jobs, nothing on screen and nothing
/// that listens on the network. Runs only while no screen's engine does.
@pragma('vm:entry-point')
Future<void> askWorkerMain(List<String> args) async {
  readLaunchArgs(args);
  WidgetsFlutterBinding.ensureInitialized();
  final store = ExpenseStore();
  await store.load();
  // With a database problem every job is refused (runAskJob).
  handleAskJobs(store);
}
