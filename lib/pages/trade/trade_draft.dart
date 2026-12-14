import 'package:flutter/foundation.dart';

const double _fee = 0.0005;
const double _mmr = 0.005;

/// نتیجه‌ی احتمالی رسیدن قیمت به یک خط (حد ضرر یا حد سود)
class LineResult {
  const LineResult(this.move, this.net, this.pctOfMargin);
  final double move; // درصد حرکت قیمت نسبت به ورود (علامت‌دار)
  final double net; // سود/زیان خالص به CYR مجازی، بعد از کارمزدها
  final double pctOfMargin; // درصد نسبت به مبلغ ورود
}

/// پیش‌نویس خطوط حد ضرر و حد سود؛ بین نمودار و پنل سفارش مشترک است.
/// کشیدن خط روی نمودار = تغییر فیلد؛ تایپ در فیلد = جابه‌جایی خط.
class TradeDraft extends ChangeNotifier {
  String side = 'long';
  int lev = 2;
  double margin = 1000;
  double? limitEntry;
  double? livePrice;
  double? sl;
  double? tp;
  bool locked = false; // بعد از «تأیید خطوط» true می‌شود

  bool get isLong => side == 'long';
  double? get entry => limitEntry ?? livePrice;

  double? get liq {
    final e = entry;
    if (e == null) return null;
    return isLong ? e * (1 - 1 / lev + _mmr) : e * (1 + 1 / lev - _mmr);
  }

  double defaultSl(double e) => isLong ? e * 0.99 : e * 1.01;
  double defaultTp(double e) => isLong ? e * 1.02 : e * 0.98;

  /// حد ضرر باید بین ورود و لیکوییدیشن باشد (همان قاعده‌ی سرور)
  double clampSl(double p) {
    final e = entry, l = liq;
    if (e == null || l == null) return p;
    double lo, hi;
    if (isLong) {
      lo = l + (e - l) * 0.02;
      hi = e * 0.9995;
    } else {
      lo = e * 1.0005;
      hi = l - (l - e) * 0.02;
    }
    if (lo > hi) return p;
    return p.clamp(lo, hi).toDouble();
  }

  /// حد سود باید در جهت سود باشد
  double clampTp(double p) {
    final e = entry;
    if (e == null) return p;
    final lo = isLong ? e * 1.0005 : e * 0.2;
    final hi = isLong ? e * 3 : e * 0.9995;
    return p.clamp(lo, hi).toDouble();
  }

  void setSl(double? v) {
    sl = v;
    locked = false;
    notifyListeners();
  }

  void setTp(double? v) {
    tp = v;
    locked = false;
    notifyListeners();
  }

  /// فیلد دستی عوض شده؛ فقط شنونده‌ها را خبر کن
  void touch() => notifyListeners();

  void setLocked(bool v) {
    locked = v;
    notifyListeners();
  }

  void setMargin(double v) {
    margin = v;
    notifyListeners();
  }

  void setLimit(double? v) {
    limitEntry = v;
    notifyListeners();
  }

  void setLev(int v) {
    lev = v;
    if (sl != null) sl = clampSl(sl!);
    notifyListeners();
  }

  /// با عوض شدن جهت، خط‌های قبلی نامعتبر می‌شوند؛ در جای پیش‌فرض جهت تازه گذاشته می‌شوند.
  void setSide(String s) {
    if (side == s) return;
    side = s;
    final e = entry;
    if (e != null) {
      if (sl != null) sl = clampSl(defaultSl(e));
      if (tp != null) tp = clampTp(defaultTp(e));
    }
    locked = false;
    notifyListeners();
  }

  void clearLines() {
    sl = null;
    tp = null;
    locked = false;
    notifyListeners();
  }

  /// قرار دادن یک‌باره‌ی پیشنهاد (مثلاً از همیار)
  void apply(String s, double newSl, double newTp) {
    side = s;
    sl = clampSl(newSl);
    tp = clampTp(newTp);
    locked = false;
    notifyListeners();
  }

  LineResult? resultAt(double price) {
    final e = entry;
    if (e == null || e <= 0 || margin <= 0) return null;
    final qty = margin * lev / e;
    final feeOpen = (margin * lev * _fee).ceilToDouble();
    final gross = (price - e) * qty * (isLong ? 1 : -1);
    final feeClose = qty * price * _fee;
    var net = gross - feeClose - feeOpen;
    if (net < -(margin + feeOpen)) net = -(margin + feeOpen);
    final move = (price - e) / e * 100;
    return LineResult(move, net, net / margin * 100);
  }
}
