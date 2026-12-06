import 'package:current_audit_mobile/api.dart';
import 'package:flutter_test/flutter_test.dart';

String hex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

void main() {
  test('key matches the desktop server (tests/test_mobile.py)', () async {
    final k = await mobileKey('ABCD-EFGH-JKLM-NPQR-STUV-WXYZ');
    expect(hex(k), 'feb91f2d9a748e8096f2c94332865cb760ff277ffbb513c870b3e6fb5de3fad6');
    expect(hex(await mobileKey('abcdefghjklmnpqrstuvwxyz')), hex(k));
  });

  test('seal / open round trip', () async {
    final k = await mobileKey('ABCD-EFGH-JKLM-NPQR-STUV-WXYZ');
    final f = await seal(k, {'action': 'hello', 'n': 5});
    expect(f.sublist(0, 3), [0x43, 0x4D, 0x31]);
    expect(await openFrame(k, f), {'action': 'hello', 'n': 5});
    final other = await mobileKey('ZZZZ-ZZZZ-ZZZZ-ZZZZ-ZZZZ-ZZZZ');
    expect(() => openFrame(other, f), throwsA(isA<ApiError>()));
  });

  test('QR payload', () {
    final p = Pairing.fromQr('{"app":"CURRENT AUDIT","v":1,"name":"OFFICE","urls":["http://192.168.1.5:47321"],"key":"ABCD"}');
    expect(p.urls.single, 'http://192.168.1.5:47321');
    expect(() => Pairing.fromQr('{"app":"X","v":1,"urls":[],"key":""}'), throwsA(isA<ApiError>()));
  });
}
