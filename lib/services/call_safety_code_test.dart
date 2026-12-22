import 'package:cyrustourist_app3/services/call_safety_code.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const a = 'v=0\r\na=fingerprint:sha-256 AA:BB:CC\r\n';
  const b = 'v=0\r\na=fingerprint:sha-256 11:22:33\r\n';
  const m = 'v=0\r\na=fingerprint:sha-256 99:88:77\r\n';

  test('both sides see the same code', () {
    expect(CallSafetyCode.fromSdp(a, b), CallSafetyCode.fromSdp(b, a));
    expect(CallSafetyCode.fromSdp(a, b)!.runes.length, CallSafetyCode.length);
  });

  test('a swapped key changes the code', () {
    expect(CallSafetyCode.fromSdp(a, m), isNot(CallSafetyCode.fromSdp(a, b)));
  });

  test('missing fingerprint gives no code', () {
    expect(CallSafetyCode.fromSdp(a, 'v=0'), isNull);
    expect(CallSafetyCode.fromSdp(null, null), isNull);
  });
}
