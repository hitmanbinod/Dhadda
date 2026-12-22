// The payment app of a bill: listing and opening apps, and the quiet "bill
// details" notification, through the `expense/pay_apps` channel. The other app
// is only ever opened; nothing is sent to it.
import 'package:flutter/services.dart';

import '../models.dart';

/// One app on the phone.
class PayApp {
  final String package;
  final String label;
  const PayApp(this.package, this.label);
}

class PayApps {
  static const _ch = MethodChannel('expense/pay_apps');
  static const esewa = 'com.f1soft.esewa';
  static const khalti = 'com.khalti';

  /// The name of a wallet Dhadda knows, else ''.
  static String knownName(String package) => switch (package) {
    esewa => 'eSewa',
    khalti => 'Khalti',
    _ => '',
  };

  static bool isWallet(String package) => knownName(package).isNotEmpty;

  /// The app's name, or null when it cannot be opened on this phone.
  static Future<String?> label(String package) async {
    if (package.isEmpty) return null;
    try {
      return await _ch.invokeMethod<String>('label', {'package': package});
    } catch (_) {
      return null;
    }
  }

  /// Every app with a launcher icon, by name.
  static Future<List<PayApp>> installed() async {
    try {
      final raw = await _ch.invokeMethod<List>('list');
      final out = [
        for (final row in raw?.whereType<Map>() ?? const <Map>[])
          PayApp('${row['package'] ?? ''}', '${row['label'] ?? ''}'),
      ]..removeWhere((a) => a.package.isEmpty || a.label.isEmpty);
      out.sort(
        (a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()),
      );
      return out;
    } catch (_) {
      return const [];
    }
  }

  /// False when the app could not be opened.
  static Future<bool> open(String package) async {
    try {
      return await _ch.invokeMethod<bool>('open', {'package': package}) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// One line per detail, with copy actions for up to two. Skipped by the
  /// native side when notifications are not allowed.
  static Future<void> showDetails({
    required String billId,
    required String billName,
    required List<BillDetail> details,
  }) async {
    final copied = primaryDetail(details);
    try {
      await _ch.invokeMethod<void>('showDetails', {
        'billId': billId,
        'title': '$billName bill details',
        'lines': [
          for (final d in details)
            '${d.label.isEmpty ? '' : '${d.label}: '}${d.value}'
                '${identical(d, copied) ? ' (copied)' : ''}',
        ],
        'copies': [
          for (final d in copyActions(details))
            {'label': 'Copy ${detailName(d)}', 'value': d.value},
        ],
      });
    } catch (_) {}
  }

  static Future<void> cancelDetails(String billId) async {
    try {
      await _ch.invokeMethod<void>('cancelDetails', {'billId': billId});
    } catch (_) {}
  }
}

/// What a detail is called where it has no label of its own.
String detailName(BillDetail d) => d.label.isEmpty ? 'detail' : d.label;

final _customerRe = RegExp(
  r'^customer\s*(id|number|no\.?)$',
  caseSensitive: false,
);

/// What is copied when the app opens: the Customer ID (or number), else the
/// first detail. Null without details.
BillDetail? primaryDetail(List<BillDetail> details) {
  for (final d in details) {
    if (_customerRe.hasMatch(d.label.trim())) return d;
  }
  return details.isEmpty ? null : details.first;
}

/// The two details the notification offers to copy: the primary one and the
/// next one worth typing (a number before a name), in the bill's order.
List<BillDetail> copyActions(List<BillDetail> details) {
  final first = primaryDetail(details);
  if (first == null) return const [];
  final rest = [
    for (final d in details)
      if (!identical(d, first)) d,
  ];
  BillDetail? second;
  for (final d in rest) {
    if (d.value.contains(RegExp(r'\d'))) {
      second = d;
      break;
    }
  }
  second ??= rest.isEmpty ? null : rest.first;
  return [
    for (final d in details)
      if (identical(d, first) || identical(d, second)) d,
  ];
}
