import 'dart:io';

import 'package:current_audit_mobile/api.dart';
import 'package:current_audit_mobile/backup.dart';
import 'package:current_audit_mobile/viewer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // made by the desktop's app/core/backup_crypto.py (same format as Backup → Share with phone)
  final bytes = File('test/fixtures/sample_phone.cabak').readAsBytesSync();

  test('opens a desktop backup with the right password', () async {
    final b = PhoneBackup.fromZip(bytes);
    expect(b.company, 'Alpha Traders');
    final view = await b.open('Kesar#2026');
    expect((view['company'] as Map)['name'], 'Alpha Traders');
    final src = ViewerSource(view);
    expect(src.isSnapshot, true);
    expect(((await src.call('ledgers', {'search': 'ren'}))['ledgers'] as List).single['name'], 'Rent');
    final tb = (await src.call('report', {'name': 'trial_balance'}))['report'] as Map;
    expect(tb['title'], 'Trial Balance');
    expect(((await src.call('report', {'name': 'ledger', 'ledger_id': 1}))['report'] as Map)['totals'], {'dr': 50000});
    expect(() => src.call('post_voucher'), throwsA(isA<ApiError>()));
  });

  test('wrong password and wrong files are refused', () async {
    final b = PhoneBackup.fromZip(bytes);
    expect(() => b.open('nope-nope'), throwsA(isA<ApiError>()));
    expect(() => PhoneBackup.fromZip([1, 2, 3]), throwsA(isA<ApiError>()));
    final again = PhoneBackup.fromJson(b.toJson());
    expect(again.viewBlob, b.viewBlob);
  });

  test('share QR', () {
    final q = ShareQr.parse('{"app":"CURRENT AUDIT","v":1,"kind":"viewer","name":"Alpha","urls":["http://192.168.1.4:47323"],"token":"abc"}');
    expect(q.urls.single, 'http://192.168.1.4:47323');
    expect(() => ShareQr.parse('{"app":"CURRENT AUDIT","v":1,"name":"x","urls":[],"key":"k"}'), throwsA(isA<ApiError>()));
  });
}
