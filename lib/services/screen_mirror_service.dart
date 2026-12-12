import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import 'lan_info.dart';

/// یک نشست بازتاب فعال: آدرسی که مرورگر تلویزیون باید باز کند.
class MirrorSession {
  const MirrorSession(this.url, this.audio, {this.address = '', this.code = ''});

  final String url;

  /// آدرس کوتاه برای تایپ در مرورگر تلویزیون (مثل http://192.168.1.5:8766) و کد ۶ رقمی ورود.
  final String address;
  final String code;

  /// true یعنی صدای گوشی هم پخش می‌شود (اندروید ۱۰ به بالا + اجازهٔ میکروفون).
  final bool audio;

  /// همین نشست با آدرسی از گوشی که تلویزیون [tvIp] به آن دسترسی دارد.
  MirrorSession forTv(LanInfo lan, String? tvIp) {
    final ip = lan.ipFor(tvIp);
    final old = Uri.parse(url);
    if (ip == null || ip == old.host) return this;
    return MirrorSession(old.replace(host: ip).toString(), audio, address: 'http://$ip:${old.port}', code: code);
  }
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
    final ip = (await LanInfo.read()).ipFor(null);
    if (ip == null) return (session: null, error: 'no_network');
    final addr = 'http://$ip:${st?['port']}';
    final s = MirrorSession('$addr/mirror?k=${st?['token']}', st?['audio'] == true, address: addr, code: '${st?['token']}');
    session = s;
    return (session: s, error: '');
  }

  /// حالت «فقط تصویر بازی»: وقتی روشن است، به‌جای ضبط صفحه، همان فریم‌هایی که بازی می‌فرستد پخش می‌شود.
  Future<void> setExternal(bool on) async {
    try {
      await _ch.invokeMethod<dynamic>('external', {'on': on});
    } catch (_) {}
  }

  Future<void> pushFrame(Uint8List jpeg) async {
    try {
      await _ch.invokeMethod<dynamic>('frame', jpeg);
    } catch (_) {}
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
