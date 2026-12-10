import 'dart:async';

import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import 'hotspot_service.dart';

/// یک نشست بازتاب فعال: آدرسی که مرورگر تلویزیون باید باز کند.
class MirrorSession {
  const MirrorSession(this.url, this.audio, {this.address = '', this.code = ''});

  final String url;

  /// آدرس کوتاه برای تایپ در مرورگر تلویزیون (مثل http://192.168.1.5:8766) و کد ۶ رقمی ورود.
  final String address;
  final String code;

  /// true یعنی صدای گوشی هم پخش می‌شود (اندروید ۱۰ به بالا + اجازهٔ میکروفون).
  final bool audio;
}

/// بازتاب واقعی صفحهٔ گوشی: MediaProjection ← سرور MJPEG داخل برنامه ← مرورگر تلویزیون.
class ScreenMirrorService {
  ScreenMirrorService._();
  static final ScreenMirrorService instance = ScreenMirrorService._();

  static const MethodChannel _ch = MethodChannel('cyrus/mirror');

  MirrorSession? session;

  /// شروع بازتاب. اندروید پنجرهٔ «شروع ضبط / Start now» را نشان می‌دهد.
  Future<({MirrorSession? session, String error})> start({bool audio = true}) async {
    var wantAudio = audio;
    if (audio) {
      try {
        wantAudio = (await Permission.microphone.request()).isGranted;
      } catch (_) {
        wantAudio = false;
      }
    }
    Map<dynamic, dynamic>? r;
    try {
      r = await _ch.invokeMethod<Map<dynamic, dynamic>>('start', {'audio': wantAudio});
    } catch (e) {
      return (session: null, error: '$e');
    }
    if (r?['ok'] != true) return (session: null, error: '${r?['error'] ?? 'failed'}');
    var st = r;
    for (var i = 0; i < 25 && st?['running'] != true; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      try {
        st = await _ch.invokeMethod<Map<dynamic, dynamic>>('status');
      } catch (_) {}
    }
    if (st?['running'] != true) return (session: null, error: 'not_running');
    final ip = await HotspotService.localIp();
    if (ip == null) return (session: null, error: 'no_network');
    final addr = 'http://$ip:${st?['port']}';
    final s = MirrorSession('$addr/mirror?k=${st?['token']}', st?['audio'] == true, address: addr, code: '${st?['token']}');
    session = s;
    return (session: s, error: '');
  }

  Future<Map<dynamic, dynamic>?> status() async {
    try {
      return await _ch.invokeMethod<Map<dynamic, dynamic>>('status');
    } catch (_) {
      return null;
    }
  }

  Future<bool> isRunning() async => (await status())?['running'] == true;

  /// تعداد تلویزیون‌ها/مرورگرهایی که همین الان تصویر را دریافت می‌کنند.
  Future<int> clients() async => ((await status())?['clients'] as num?)?.toInt() ?? 0;

  Future<void> stop() async {
    try {
      await _ch.invokeMethod('stop');
    } catch (_) {}
    session = null;
  }
}
