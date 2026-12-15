import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../../services/badge_service.dart';

/// نتیجه‌ی یک فراخوانی: data == null یعنی خطای شبکه.
class ApiRes {
  ApiRes(this.data);
  final Map<String, dynamic>? data;

  bool get net => data == null;
  bool get ok => data != null && data!['success'] == true;
  String get error => data == null ? 'net' : ((data!['error'] as String?) ?? 'server');
}

/// فراخوانی‌های /api/trade/* و /api/stake/* (از همان مسیر امن BadgeService با X-Cyrus-Token).
class TradeApi {
  TradeApi._();

  static final Random _rnd = Random();

  /// شناسه‌ی یکتا برای هر سفارش؛ ثبت دوباره‌ی همان سفارش (قطعی اینترنت) دوبار حساب نمی‌شود.
  /// prefix: c = دستی، s = اسکلپ، b = ربات همیار (برای آمار جدا)
  static String newId([String prefix = 'c']) {
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final b = StringBuffer(prefix);
    b.write(DateTime.now().millisecondsSinceEpoch.toRadixString(36));
    for (var i = 0; i < 8; i++) {
      b.write(chars[_rnd.nextInt(chars.length)]);
    }
    return b.toString();
  }

  static Future<ApiRes> get(String path, [Map<String, String>? q]) async {
    final uid = await BadgeService.userUid();
    return ApiRes(await BadgeService.call(
      'GET',
      path,
      query: <String, String>{'user_uid': uid, ...?q},
      timeout: const Duration(seconds: 12),
    ));
  }

  static Future<ApiRes> post(String path, Map<String, dynamic> b) async {
    final uid = await BadgeService.userUid();
    return ApiRes(await BadgeService.call(
      'POST',
      path,
      body: <String, dynamic>{'user_uid': uid, ...b},
      timeout: const Duration(seconds: 12),
    ));
  }
}

/// مدت بستن خودکار هر معامله روی خود گوشی هم نگه‌داری می‌شود؛ اگر سرور هنوز «بستن زمان‌دار» را
/// پشتیبانی نکند، تا وقتی برنامه باز است معامله سر وقت بسته می‌شود.
class TradeHold {
  TradeHold._();
  static const String _k = 'cyrus_trade_holds_v1';
  static Map<String, int> _m = <String, int>{};
  static bool _loaded = false;

  static Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_k);
      if (raw != null) {
        final j = jsonDecode(raw);
        if (j is Map) _m = <String, int>{for (final e in j.entries) '${e.key}': (e.value as num).toInt()};
      }
    } catch (_) {}
  }

  static int ms(String id) => _m[id] ?? 0;

  static Future<void> save(String id, int holdMs) async {
    if (holdMs <= 0 || id.isEmpty) return;
    await load();
    _m[id] = holdMs;
    if (_m.length > 200) _m.remove(_m.keys.first);
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_k, jsonEncode(_m));
    } catch (_) {}
  }
}
