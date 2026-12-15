import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../games/game_api.dart';
import '../games/game_wheel.dart';
import 'trade_api.dart';
import 'trade_feed.dart';

/// موتور زنده‌ی قیمت (داخل خود اپ اندروید): هر ۳۰ ثانیه از ورکر می‌خواند، بدون وابستگی به سایت دیگر.
/// قیمت سکه‌ی CYR و نرخ دلار به تومان از تنظیمات ورکر می‌آید؛ تا رسیدن پاسخ، مقدار پیش‌فرض نمایش داده می‌شود.
/// تحلیل سبک قیمت CYR که روی خود گوشی انجام می‌شود (میانگین متحرک + تغییر + نوسان).
class CyrAnalysis {
  const CyrAnalysis(this.samples, this.changePct, this.sma, this.volPct, this.trend);
  final int samples;
  final double changePct; // تغییر نسبت به قدیمی‌ترین نمونهٔ ۲۴ ساعت اخیر
  final double sma; // میانگین ۱۲ نمونهٔ آخر
  final double volPct; // نوسان (بیشترین−کمترین) به میانگین
  final int trend; // 1 صعودی، -1 نزولی، 0 خنثی
}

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

  // موتور مستقل داخل اپ: آخرین مقدارها و نمونه‌های قیمت روی گوشی ذخیره می‌شود تا بدون ورکر هم فوری نمایش داده شود.
  static const String _kStore = 'cyr_market_local_v1';
  static const int _sampleGapMs = 5 * 60 * 1000;
  static const int _keepMs = 24 * 60 * 60 * 1000;
  static const int _ratesGapMs = 5 * 60 * 1000; // ورکر فقط هر ۵ دقیقه (قیمت CYR و نرخ دلار پنل)
  final List<List<num>> _hist = <List<num>>[]; // [زمان، قیمت دلاری]
  bool _loaded = false;
  int _lastRates = 0;

  Future<void> _loadLocal() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_kStore);
      if (raw == null) return;
      final j = jsonDecode(raw);
      if (j is! Map) return;
      final c = (j['cyr'] as num?)?.toDouble() ?? 0;
      final t = (j['usd_toman'] as num?)?.toDouble() ?? 0;
      if (c > 0) cyrUsd = c;
      if (t > 0) usdToman = t;
      final h = j['hist'];
      if (h is List) {
        for (final e in h) {
          if (e is List && e.length == 2 && e[0] is num && e[1] is num) _hist.add(<num>[e[0] as num, e[1] as num]);
        }
      }
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _saveLocal() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_kStore, jsonEncode(<String, dynamic>{'cyr': cyrUsd, 'usd_toman': usdToman, 'hist': _hist}));
    } catch (_) {}
  }

  void _sample() {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (_hist.isNotEmpty && now - _hist.last[0].toInt() < _sampleGapMs) return;
    _hist.add(<num>[now, cyrUsd]);
    _hist.removeWhere((e) => now - e[0].toInt() > _keepMs);
    _saveLocal();
  }

  /// تحلیل سبک؛ null اگر هنوز نمونهٔ کافی نیست
  CyrAnalysis? get analysis {
    if (_hist.length < 3) return null;
    final last = _hist.length > 12 ? _hist.sublist(_hist.length - 12) : _hist;
    var sum = 0.0, mn = double.infinity, mx = 0.0;
    for (final e in last) {
      final v = e[1].toDouble();
      sum += v;
      if (v < mn) mn = v;
      if (v > mx) mx = v;
    }
    final sma = sum / last.length;
    final first = _hist.first[1].toDouble();
    final ch = first > 0 ? (cyrUsd - first) / first * 100 : 0.0;
    final vol = sma > 0 ? (mx - mn) / sma * 100 : 0.0;
    final tr = cyrUsd > sma * 1.002 ? 1 : (cyrUsd < sma * 0.998 ? -1 : 0);
    return CyrAnalysis(_hist.length, ch, sma, vol, tr);
  }

  /// هر صفحه‌ای که قیمت زنده می‌خواهد start و در dispose، stop را صدا می‌زند.
  void start() {
    _users++;
    if (_t != null) return;
    _loadLocal();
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
    // قیمت ارزها مستقیم از صرافی‌ها داخل اپ (بدون ورکر)
    var any = false;
    await Future.wait(<String>['BTC', 'ETH', 'TON', 'DOGE'].map((s) async {
      final x = await TradeFeed.price(s);
      if (x != null) {
        prices[s] = x.price;
        any = true;
      }
    }));
    if (any) {
      live = true;
      notifyListeners();
    }
    // فقط قیمت سکهٔ CYR و نرخ دلار به تومان (تنظیم پنل) از ورکر می‌آید؛ هر ۵ دقیقه، نه هر ۳۰ ثانیه.
    // اگر ورکر جواب ندهد، موتور داخلی با آخرین مقدار ذخیره‌شده کار را ادامه می‌دهد.
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (_lastRates != 0 && nowMs - _lastRates < _ratesGapMs) {
      _sample();
      return;
    }
    final r = await TradeApi.get('/api/wallet/rates');
    if (!r.ok) {
      live = any || _hist.isNotEmpty;
      _sample();
      notifyListeners();
      return;
    }
    _lastRates = nowMs;
    final d = r.data!;
    final c = (d['cyr_usd'] as num?)?.toDouble() ?? 0;
    final t = (d['usd_toman'] as num?)?.toDouble() ?? 0;
    if (c > 0) cyrUsd = c;
    if (t > 0) usdToman = t;
    final p = d['prices'];
    if (p is Map) {
      p.forEach((k, v) {
        if (v is num && v > 0 && !prices.containsKey('$k')) prices['$k'] = v.toDouble();
      });
    }
    live = true;
    _sample();
    _saveLocal();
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
