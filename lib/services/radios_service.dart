import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:location/location.dart' as location;

/// روشن‌کردن بلوتوث، وای‌فای و GPS پیش از شروع شبکهٔ آفلاین.
/// اندروید اجازهٔ روشن‌کردن بی‌صدا نمی‌دهد، پس برای هر کدام که خاموش است
/// یک پنجرهٔ سیستمی یک‌لمسی نشان داده می‌شود و کاربر فقط تأیید می‌کند.
class RadiosService {
  RadiosService._();
  static const MethodChannel _ch = MethodChannel('cyrus/radios');

  // اگر کاربر پنجره را رد کرد، تا ۴۵ ثانیه دوباره مزاحمش نمی‌شویم (بازی‌ها ممکن است چند بار start بزنند)
  static final Map<String, int> _asked = <String, int>{};
  static const Duration _wait = Duration(seconds: 30);

  static bool _canAsk(String k) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final t = _asked[k];
    if (t != null && now - t < 45000) return false;
    _asked[k] = now;
    return true;
  }

  /// {bt, hasBt, wifi}
  static Future<Map<String, bool>> state() async {
    try {
      final r = await _ch.invokeMethod<Map<dynamic, dynamic>>('state');
      if (r != null) {
        return <String, bool>{
          'bt': r['bt'] == true,
          'hasBt': r['hasBt'] == true,
          'wifi': r['wifi'] == true,
        };
      }
    } catch (e) {
      debugPrint('RadiosService.state: $e');
    }
    return <String, bool>{'bt': true, 'hasBt': false, 'wifi': true};
  }

  /// خروجی: فهرست چیزهایی که هنوز خاموش مانده‌اند ('bt' | 'wifi' | 'gps')؛ خالی یعنی همه روشن‌اند.
  static Future<List<String>> ensureOn() async {
    final off = <String>[];
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return off;

    // GPS (برای پیدا کردن گوشی‌های نزدیک)
    try {
      final l = location.Location.instance;
      if (!await l.serviceEnabled()) {
        if (_canAsk('gps')) await l.requestService().timeout(_wait, onTimeout: () => false);
        if (!await l.serviceEnabled()) off.add('gps');
      }
    } catch (e) {
      debugPrint('RadiosService gps: $e');
    }

    var s = await state();

    // بلوتوث
    if (s['hasBt'] == true && s['bt'] != true) {
      try {
        if (_canAsk('bt')) await _ch.invokeMethod<Map<dynamic, dynamic>>('enableBt').timeout(_wait);
      } catch (e) {
        debugPrint('RadiosService bt: $e');
      }
      s = await state();
      if (s['bt'] != true) off.add('bt');
    }

    // وای‌فای
    if (s['wifi'] != true) {
      if (_canAsk('wifi')) {
        try {
          await _ch.invokeMethod<Map<dynamic, dynamic>>('enableWifi').timeout(_wait);
        } catch (e) {
          debugPrint('RadiosService wifi: $e');
        }
        // بعد از بسته‌شدن پنل، وضعیت چند لحظه دیرتر به‌روز می‌شود
        for (var i = 0; i < 6; i++) {
          s = await state();
          if (s['wifi'] == true) break;
          await Future<void>.delayed(const Duration(milliseconds: 400));
        }
      } else {
        s = await state();
      }
      if (s['wifi'] != true) off.add('wifi');
    }
    return off;
  }
}
