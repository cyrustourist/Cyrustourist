import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// انتخاب‌های نمودار (تایم‌فریم، کندل/خط و اندیکاتورها) روی گوشی ذخیره می‌شود
/// تا با بستن صفحه یا برنامه از بین نرود.
class ChartPrefs {
  ChartPrefs({
    this.tf = '15m',
    this.line = false,
    this.ma = true,
    this.ema = false,
    this.bb = false,
    this.vol = true,
    this.rsi = true,
    this.macd = false,
  });

  String tf;
  bool line, ma, ema, bb, vol, rsi, macd;

  static const String _k = 'cyrus_trade_chart_v1';

  /// اگر چیزی ذخیره نشده باشد null برمی‌گردد (مقدارهای پیش‌فرض صفحه دست‌نخورده می‌مانند).
  static Future<ChartPrefs?> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_k);
      if (raw == null) return null;
      final j = jsonDecode(raw);
      if (j is! Map) return null;
      bool b(String k, bool d) => j[k] is bool ? j[k] as bool : d;
      return ChartPrefs(
        tf: j['tf'] is String ? j['tf'] as String : '15m',
        line: b('line', false),
        ma: b('ma', true),
        ema: b('ema', false),
        bb: b('bb', false),
        vol: b('vol', true),
        rsi: b('rsi', true),
        macd: b('macd', false),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> save() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(
        _k,
        jsonEncode(<String, dynamic>{
          'tf': tf,
          'line': line,
          'ma': ma,
          'ema': ema,
          'bb': bb,
          'vol': vol,
          'rsi': rsi,
          'macd': macd,
        }),
      );
    } catch (_) {}
  }
}
