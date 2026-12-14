import 'dart:math';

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
