import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../pages/games/game_api.dart';
import 'badge_service.dart';

/// نتیجهٔ دریافت هدیه‌ها: جمع سکه و فهرست هدیه‌ها.
class GiftClaim {
  const GiftClaim(this.coins, this.titles, [this.kinds = const <String>[]]);
  final int coins;
  final List<String> titles;

  /// نوع هدیه‌ها: welcome | ref_inviter | admin
  final List<String> kinds;
}

/// کد معرف یکتا (Cyrus + عدد) و هدیه‌ها؛ همهٔ منطق و سکه‌ها سمت ورکر است.
/// کد برای هر نصب خودکار ساخته می‌شود (حتی اگر کاربر شناسه، جیمیل یا شماره ثبت نکرده باشد)،
/// چون به شناسهٔ تصادفی نصب (user_uid) و توکن دستگاه وصل است.
class ReferralService extends ChangeNotifier {
  ReferralService._();
  static final ReferralService instance = ReferralService._();

  static const String _k = 'cyrus_ref_v2';

  String code = '';
  String appliedCode = '';
  int invited = 0;
  int earned = 0;
  int pending = 0;
  int rewardInvitee = 500;
  int rewardInviter = 500;
  int coinsTotal = 0; // جمع سکهٔ معرفی و اشتراک‌گذاری (از دفتر سکهٔ سرور؛ با تأیید حساب پاک نمی‌شود)
  int serverShares = 0;
  int serverSharesToday = 0;
  int welcomeCoins = 100;
  bool enabled = true;
  bool loaded = false;

  /// دلیل آخرین شکست claim/saveShares: 'net' (اینترنت/پاسخ نامعتبر) یا کد/پیام خطای سرور.
  String lastError = '';
  String lastErrorMessage = '';

  Future<void> _loadCache() async {
    if (loaded) return;
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_k);
      if (raw != null) {
        final m = jsonDecode(raw) as Map<String, dynamic>;
        code = (m['code'] as String?) ?? '';
        appliedCode = (m['applied'] as String?) ?? '';
        invited = (m['invited'] as num?)?.toInt() ?? 0;
        earned = (m['earned'] as num?)?.toInt() ?? 0;
        coinsTotal = (m['total'] as num?)?.toInt() ?? 0;
      }
    } catch (_) {}
    loaded = true;
  }

  Future<void> _save() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_k, jsonEncode(<String, dynamic>{'code': code, 'applied': appliedCode, 'invited': invited, 'earned': earned, 'total': coinsTotal}));
    } catch (_) {}
  }

  /// کش محلی را می‌خواند (برای نمایش فوری).
  Future<void> init() => _loadCache();

  /// بعد از تأیید حساب: کش قدیمی کنار گذاشته می‌شود و کد/آمار حساب اصلی از ورکر گرفته می‌شود.
  void resetCache() {
    appliedCode = '';
    pending = 0;
    notifyListeners();
  }

  /// کد و آمار را از ورکر می‌گیرد (اگر کد نبود می‌سازد). true = موفق.
  Future<bool> refresh() async {
    await _loadCache();
    final j = await GameApi.get('/api/ref/me');
    if (j == null || j['success'] != true) return false;
    code = (j['code'] as String?) ?? code;
    appliedCode = (j['applied_code'] as String?) ?? '';
    invited = (j['invited'] as num?)?.toInt() ?? 0;
    earned = (j['earned'] as num?)?.toInt() ?? 0;
    pending = (j['pending'] as num?)?.toInt() ?? 0;
    rewardInvitee = (j['reward_invitee'] as num?)?.toInt() ?? rewardInvitee;
    rewardInviter = (j['reward_inviter'] as num?)?.toInt() ?? rewardInviter;
    coinsTotal = (j['coins_total'] as num?)?.toInt() ?? coinsTotal;
    serverShares = (j['shares'] as num?)?.toInt() ?? serverShares;
    serverSharesToday = (j['shares_today'] as num?)?.toInt() ?? serverSharesToday;
    welcomeCoins = (j['welcome_coins'] as num?)?.toInt() ?? welcomeCoins;
    enabled = j['enabled'] != false;
    await _save();
    notifyListeners();
    return true;
  }

  /// ثبت کد دوست. خروجی: ('', coins) موفق، وگرنه (پیام خطا، 0).
  Future<(String, int)> apply(String input) async {
    final j = await GameApi.post('/api/ref/apply', <String, dynamic>{'code': input.trim()});
    if (j == null) return ('اتصال اینترنت لازم است؛ دوباره تلاش کن.', 0);
    if (j['success'] != true) return ('${j['message'] ?? 'کد ثبت نشد.'}', 0);
    GameWallet.instance.applyWallet(j['wallet']);
    appliedCode = (j['applied_code'] as String?) ?? input.trim();
    await _save();
    notifyListeners();
    return ('', (j['coins'] as num?)?.toInt() ?? 0);
  }

  /// تعداد هدیه‌های منتظر را سبک و بدون دریافت می‌پرسد (برای بررسی دوره‌ای). -1 = اتصال نشد.
  Future<int> peekPending() async {
    final j = await GameApi.get('/api/ref/gifts');
    if (j == null || j['success'] != true) return -1;
    final l = j['gifts'];
    pending = l is List ? l.length : 0;
    return pending;
  }

  /// همهٔ هدیه‌های منتظر (پاداش معرف + هدیهٔ مدیر) را دریافت می‌کند.
  Future<GiftClaim?> claim() async {
    var j = await _postRetry('/api/ref/claim', null);
    if (j != null && j['success'] != true && _needsRegister('${j['error'] ?? ''}')) {
      // کاربر هنوز در سرور ثبت نشده؛ یک بار ثبت می‌کنیم و دوباره تلاش می‌کنیم
      try {
        await BadgeService.registerUser();
      } catch (_) {}
      j = await _postRetry('/api/ref/claim', null);
    }
    if (j == null) {
      lastError = 'net';
      lastErrorMessage = BadgeService.lastError;
      return null;
    }
    if (j['success'] != true) {
      lastError = '${j['error'] ?? 'fail'}';
      lastErrorMessage = '${j['message'] ?? ''}';
      return null;
    }
    lastError = '';
    lastErrorMessage = '';
    GameWallet.instance.applyWallet(j['wallet']);
    final titles = <String>[];
    final kinds = <String>[];
    for (final e in (j['claimed'] as List? ?? const <dynamic>[])) {
      if (e is Map) {
        kinds.add('${e['kind'] ?? ''}');
        if ('${e['title'] ?? ''}'.isNotEmpty) titles.add('${e['title']}');
      }
    }
    pending = 0;
    notifyListeners();
    return GiftClaim((j['coins'] as num?)?.toInt() ?? 0, titles, kinds);
  }

  /// ورکر روی اولین درخواست (شروع سرد) ممکن است دیرتر از ۸ ثانیه جواب بدهد؛
  /// پس مهلت ۱۵ ثانیه و در صورت نرسیدن پاسخ، یک تلاش دوباره.
  Future<Map<String, dynamic>?> _postRetry(String path, Map<String, dynamic>? b) async {
    final r = await GameApi.post(path, b, const Duration(seconds: 15));
    if (r != null) return r;
    return GameApi.post(path, b, const Duration(seconds: 15));
  }

  bool _needsRegister(String e) => e == 'not_registered' || e == 'no_name';

  /// پاداش اشتراک‌گذاری لینک را در حساب کاربر (کیف سکهٔ سرور) ذخیره می‌کند.
  /// خروجی: سکهٔ واریزشده، یا -1 اگر اتصال برقرار نشد.
  Future<int> saveShares(int n) async {
    var j = await _postRetry('/api/ref/share', <String, dynamic>{'n': n});
    if (j != null && j['success'] != true && _needsRegister('${j['error'] ?? ''}')) {
      try {
        await BadgeService.registerUser();
      } catch (_) {}
      j = await _postRetry('/api/ref/share', <String, dynamic>{'n': n});
    }
    if (j == null) {
      lastError = 'net';
      lastErrorMessage = BadgeService.lastError;
      return -1;
    }
    if (j['success'] != true) {
      lastError = '${j['error'] ?? 'fail'}';
      lastErrorMessage = '${j['message'] ?? ''}';
      return -1;
    }
    GameWallet.instance.applyWallet(j['wallet']);
    notifyListeners();
    return (j['credited'] as num?)?.toInt() ?? 0;
  }
}
