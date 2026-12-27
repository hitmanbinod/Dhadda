// Finding an entry's message again by its record. Made-up data only.
import 'package:expense/sync/capture_sort.dart';
import 'package:expense/sync/sms.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('expense/sms');
  const sender = 'SBL_Alert';
  const body = 'NPR 70.00 withdrawn for QR Payment';
  const date = 1788220800123;

  CaptureRecord record(String id) => CaptureRecord(
    id: id,
    textKey: '',
    refKey: '',
    amount: 70,
    isIncome: false,
    date: date,
  );

  void mock(Future<Object?> Function(MethodCall) handler) =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, handler);

  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null),
  );

  test('the message and its charge are found by id', () async {
    final asked = <Object?>[];
    mock((call) async {
      if (call.method == 'hasPermission') return true;
      asked.add((call.arguments as Map)['date']);
      return [
        {'id': '1', 'sender': sender, 'body': 'Another', 'date': date},
        {'id': '2', 'sender': sender, 'body': body, 'date': date},
      ];
    });
    final id = captureId(sender, body, date);
    final found = await SmsReader.original(record(id));
    expect(found?.body, body);
    expect(found?.sender, sender);
    expect((await SmsReader.original(record(chargeId(id))))?.body, body);
    expect(await SmsReader.original(record('gone')), isNull);
    expect(asked, [date, date, date]);
  });

  test('no permission or a failed read finds nothing, and never asks', () async {
    final calls = <String>[];
    var allowed = false;
    mock((call) async {
      calls.add(call.method);
      if (call.method == 'hasPermission') return allowed;
      throw PlatformException(code: 'SMS');
    });
    final id = captureId(sender, body, date);
    expect(await SmsReader.original(record(id)), isNull);
    expect(calls, ['hasPermission']);
    allowed = true;
    expect(await SmsReader.original(record(id)), isNull);
    expect(calls, isNot(contains('ensurePermission')));
  });
}
