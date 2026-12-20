import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import 'radios_service.dart';

/// یک تلویزیون Miracast که از راه Wi‑Fi Direct دیده شده.
class WfdPeer {
  const WfdPeer(this.name, this.address);
  final String name;
  final String address;
}

/// Miracast داخل خود برنامه: پیدا کردن تلویزیون با Wi‑Fi Direct، سپس فرستادن تصویر صفحه
/// با پروتکل Wi‑Fi Display (RTSP + H.264 روی MPEG‑TS). به مجوز سیستمی «Cast» نیاز ندارد و
/// روی گوشی‌هایی که Miracast سیستمی‌شان خاکستری است هم کار می‌کند (به شرط داشتن Wi‑Fi Direct).
class WfdMiracastService {
  WfdMiracastService._();
  static const MethodChannel _ch = MethodChannel('cyrus/mirror');

  /// مجوزها را (با پنجرهٔ سیستمی) می‌گیرد و وای‌فای/GPS را روشن می‌کند. خروجی: '' یا کد خطا (perm | wifi).
  static Future<String> prepare() async {
    if (kIsWeb) return 'perm';
    try {
      final r = await <Permission>[Permission.locationWhenInUse, Permission.nearbyWifiDevices].request();
      final loc = r[Permission.locationWhenInUse]?.isGranted ?? false;
      final near = r[Permission.nearbyWifiDevices]?.isGranted ?? false;
      if (!loc && !near) return 'perm';
    } catch (e) {
      debugPrint('WfdMiracast perm: $e');
    }
    // مجوز ضبط صدا برای فرستادن صدای بازی/فیلم هم‌زمان با تصویر؛ ندادنش فقط صدا را حذف می‌کند، نه اتصال را
    try {
      await Permission.microphone.request();
    } catch (e) {
      debugPrint('WfdMiracast mic: $e');
    }
    try {
      final off = await RadiosService.ensureOn();
      if (off.contains('wifi')) return 'wifi';
    } catch (e) {
      debugPrint('WfdMiracast radios: $e');
    }
    return '';
  }

  static Future<List<WfdPeer>> scan({int ms = 7000}) async {
    try {
      final r = await _ch.invokeMethod<List<dynamic>>('wfdScan', <String, dynamic>{'ms': ms});
      return <WfdPeer>[
        for (final e in (r ?? const <dynamic>[]))
          if (e is Map && '${e['address']}'.isNotEmpty) WfdPeer('${e['name']}', '${e['address']}'),
      ];
    } catch (e) {
      debugPrint('WfdMiracast scan: $e');
      return const <WfdPeer>[];
    }
  }

  /// وصل می‌شود و تا شروع پخش صبر می‌کند. [onState]: p2p | rtsp | streaming.
  /// خروجی: '' یعنی موفق؛ وگرنه کد خطا (denied، p2p_refused، p2p_timeout، no_sink_connection، …).
  static Future<String> connect(WfdPeer p, {void Function(String state)? onState}) async {
    Map<dynamic, dynamic>? r;
    try {
      r = await _ch.invokeMethod<Map<dynamic, dynamic>>('wfdStart', <String, dynamic>{'address': p.address, 'name': p.name});
    } catch (e) {
      return 'error';
    }
    if (r?['ok'] != true) return '${r?['error'] ?? 'failed'}';
    final end = DateTime.now().add(const Duration(seconds: 100));
    var last = '';
    while (DateTime.now().isBefore(end)) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      Map<dynamic, dynamic>? st;
      try {
        st = await _ch.invokeMethod<Map<dynamic, dynamic>>('wfdStatus');
      } catch (_) {}
      final s = '${st?['state'] ?? ''}';
      if (s != last) {
        last = s;
        if (s.isNotEmpty) onState?.call(s);
      }
      if (s == 'streaming') return '';
      if (s == 'failed' || s == 'ended') return '${st?['detail'] ?? 'failed'}';
    }
    await stop();
    return 'timeout';
  }

  /// آیا الان در حال پخش است؟
  static Future<bool> isStreaming() async {
    try {
      final st = await _ch.invokeMethod<Map<dynamic, dynamic>>('wfdStatus');
      return st?['state'] == 'streaming';
    } catch (_) {
      return false;
    }
  }

  static Future<void> stop() async {
    try {
      await _ch.invokeMethod('wfdStop');
    } catch (_) {}
  }

  /// متن خطا برای کاربر.
  static String describe(String code, bool fa) {
    var sub = '';
    if (code.startsWith('p2p_refused:')) {
      sub = code.substring(12);
      code = 'p2p_refused';
    }
    if (code.startsWith('rtsp:')) code = 'rtsp';
    if (code.startsWith('error:')) code = 'error';
    switch (code) {
      case 'perm':
        return fa ? 'مجوز «دستگاه‌های نزدیک» و «مکان» را بدهید' : 'Allow Nearby devices and Location permissions';
      case 'wifi':
        return fa ? 'وای‌فای گوشی را روشن کنید (نیازی به اینترنت نیست)' : 'Turn Wi‑Fi on (no internet needed)';
      case 'denied':
        return fa ? 'اجازهٔ ضبط صفحه داده نشد' : 'Screen capture was not allowed';
      case 'p2p_refused':
        if (sub == '2') {
          return fa
              ? 'Wi‑Fi Direct گوشی مشغول است. وای‌فای را یک بار خاموش و روشن کنید و دوباره امتحان کنید'
              : 'Wi‑Fi Direct is busy. Toggle Wi‑Fi off and on, then retry';
        }
        return fa
            ? 'اتصال مستقیم به تلویزیون برقرار نشد (کد $sub). روی تلویزیون صفحهٔ «اشتراک صفحه / Screen Share» را باز نگه دارید'
            : 'Could not connect to the TV (code $sub). Keep the TV on its Screen Share page';
      case 'p2p_timeout':
        return fa ? 'روی تلویزیون «قبول» را نزدید یا اتصال برقرار نشد' : 'The TV did not accept the connection';
      case 'no_sink_connection':
        return fa ? 'تلویزیون پروتکل Miracast را شروع نکرد' : 'The TV did not start the Miracast session';
      case 'rtsp':
        return fa ? 'تلویزیون مذاکره را قبول نکرد' : 'The TV rejected the negotiation';
      case 'rtsp_timeout':
        return fa ? 'تلویزیون پاسخ نداد' : 'The TV did not answer';
      case 'no_wifi_direct':
        return fa ? 'این گوشی Wi‑Fi Direct ندارد' : 'This phone has no Wi‑Fi Direct';
      case 'permission':
        return fa ? 'اندروید اجازهٔ Wi‑Fi Direct نداد' : 'Android blocked Wi‑Fi Direct';
      default:
        return code.isEmpty ? '-' : code;
    }
  }
}
