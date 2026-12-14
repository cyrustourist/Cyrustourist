import 'dart:async';

import 'package:flutter/material.dart';

import '../games/game_api.dart';
import '../games/game_wheel.dart';
import 'trade_api.dart';

/// موتور زنده‌ی قیمت (داخل خود اپ اندروید): هر ۳۰ ثانیه از ورکر می‌خواند، بدون وابستگی به سایت دیگر.
/// قیمت سکه‌ی CYR و نرخ دلار به تومان از تنظیمات ورکر می‌آید؛ تا رسیدن پاسخ، مقدار پیش‌فرض نمایش داده می‌شود.
class CyrMarket extends ChangeNotifier {
  CyrMarket._();
  static final CyrMarket instance = CyrMarket._();

  static const double defaultCyrUsd = 0.0001;
  static const double defaultUsdToman = 295000; // تقریبی؛ نرخ واقعی از تنظیمات ورکر (usd_toman)

  double cyrUsd = defaultCyrUsd;
  double usdToman = defaultUsdToman;
  Map<String, double> prices = <String, double>{};
  bool live = false;
  Map<String, dynamic>? info; // آمار سکه از /api/wallet/coininfo (null = ورکر هنوز ندارد)
  Timer? _t;
  int _users = 0;

  /// هر صفحه‌ای که قیمت زنده می‌خواهد start و در dispose، stop را صدا می‌زند.
  void start() {
    _users++;
    if (_t != null) return;
    refresh();
    _t = Timer.periodic(const Duration(seconds: 30), (_) => refresh());
  }

  void stop() {
    if (_users > 0) _users--;
    if (_users == 0) {
      _t?.cancel();
      _t = null;
    }
  }

  Future<void> refresh() async {
    final r = await TradeApi.get('/api/wallet/rates');
    if (!r.ok) {
      // ورکر هنوز مسیر ولت ندارد: قیمت‌ها از همان مسیر موجود ترید آزمایشی گرفته می‌شود (CYR و تومان پیش‌فرض می‌ماند).
      var any = false;
      await Future.wait(<String>['BTC', 'ETH', 'TON', 'DOGE'].map((s) async {
        final x = await TradeApi.get('/api/trade/price', <String, String>{'sym': s});
        final v = x.ok ? (x.data!['price'] as num?)?.toDouble() : null;
        if (v != null && v > 0) {
          prices[s] = v;
          any = true;
        }
      }));
      live = any;
      notifyListeners();
      return;
    }
    final d = r.data!;
    final c = (d['cyr_usd'] as num?)?.toDouble() ?? 0;
    final t = (d['usd_toman'] as num?)?.toDouble() ?? 0;
    if (c > 0) cyrUsd = c;
    if (t > 0) usdToman = t;
    final p = d['prices'];
    if (p is Map) {
      p.forEach((k, v) {
        if (v is num && v > 0) prices['$k'] = v.toDouble();
      });
    }
    live = true;
    notifyListeners();
  }

  Future<void> refreshInfo() async {
    final r = await TradeApi.get('/api/wallet/coininfo');
    if (r.ok) {
      info = r.data;
      final p = (info!['price_usd'] as num?)?.toDouble() ?? 0;
      if (p > 0) cyrUsd = p;
      notifyListeners();
    }
  }

  static String num0(num v) {
    final s = v.round().toString();
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
      b.write(s[i]);
    }
    return b.toString();
  }

  int get coins {
    final v = GameWallet.instance.coins + WheelStore.instance.net;
    return v < 0 ? 0 : v;
  }

  double get cyrTomanEach => cyrUsd * usdToman;
  double usdOf(num coins) => coins * cyrUsd;
  double tomanOf(num coins) => coins * cyrUsd * usdToman;

  static String usd(double v) {
    if (v >= 1) return '\$${v.toStringAsFixed(2)}';
    if (v >= 0.01) return '\$${v.toStringAsFixed(4)}';
    return '\$${v.toStringAsFixed(v < 0.0001 ? 8 : 6)}';
  }

  static String _fa(String s) {
    const f = ['۰', '۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹'];
    return s.replaceAllMapped(RegExp(r'\d'), (m) => f[int.parse(m[0]!)]);
  }

  static String toman(double v) {
    final n = v >= 100 ? v.round().toString() : v.toStringAsFixed(1).replaceAll('.', '٫');
    final b = StringBuffer();
    final intPart = n.split('٫').first;
    for (var i = 0; i < intPart.length; i++) {
      if (i > 0 && (intPart.length - i) % 3 == 0) b.write('٬');
      b.write(intPart[i]);
    }
    final frac = n.contains('٫') ? '٫${n.split('٫').last}' : '';
    return '${_fa('$b$frac')} تومان';
  }
}
