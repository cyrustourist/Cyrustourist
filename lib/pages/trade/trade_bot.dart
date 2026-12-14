import 'trade_indicators.dart';
import 'trade_models.dart';
import 'trade_texts.dart';

String _x(String fa, String en) => TT.fa ? fa : en;

/// پیشنهاد «همیار»: فقط آموزشی است و از میانگین متحرک، RSI، MACD و ATR می‌آید.
class BotAdvice {
  const BotAdvice({required this.side, required this.confidence, required this.reasons, required this.sl, required this.tp, required this.price});
  final String? side; // 'long' | 'short' | null (صبر)
  final int confidence; // ۰ تا ۱۰۰
  final List<String> reasons;
  final double sl, tp, price;

  double get rr => (price - sl).abs() == 0 ? 0 : (tp - price).abs() / (price - sl).abs();
}

BotAdvice? analyzeCandles(List<Candle> cs, {bool scalp = false}) {
  if (cs.length < 60) return null;
  final closes = <double>[for (final c in cs) c.c];
  final n = closes.length;
  final ma20 = sma(closes, 20);
  final ma50 = sma(closes, 50);
  final r = rsi(closes);
  final m = macd(closes);
  final price = closes[n - 1];
  final a20 = ma20[n - 1], a50 = ma50[n - 1], rv = r[n - 1];
  if (a20 == null || a50 == null || rv == null) return null;

  // ATR ۱۴
  var atr = 0.0;
  for (var i = n - 14; i < n; i++) {
    final c = cs[i], pc = cs[i - 1].c;
    final tr = [c.h - c.l, (c.h - pc).abs(), (c.l - pc).abs()].reduce((a, b) => a > b ? a : b);
    atr += tr;
  }
  atr /= 14;

  var score = 0.0;
  final why = <String>[];
  if (a20 > a50) {
    score += 1;
    why.add(_x('میانگین ۲۰ بالای ۵۰ است (روند صعودی)', 'MA20 is above MA50 (uptrend)'));
  } else {
    score -= 1;
    why.add(_x('میانگین ۲۰ زیر ۵۰ است (روند نزولی)', 'MA20 is below MA50 (downtrend)'));
  }
  if (price > a20) {
    score += 1;
    why.add(_x('قیمت بالای میانگین ۲۰ است', 'Price is above MA20'));
  } else {
    score -= 1;
    why.add(_x('قیمت زیر میانگین ۲۰ است', 'Price is below MA20'));
  }
  if (rv < 35) {
    score += 1;
    why.add(_x('RSI ${rv.toStringAsFixed(0)}: ناحیه‌ی اشباع فروش', 'RSI ${rv.toStringAsFixed(0)}: oversold zone'));
  } else if (rv > 65) {
    score -= 1;
    why.add(_x('RSI ${rv.toStringAsFixed(0)}: ناحیه‌ی اشباع خرید', 'RSI ${rv.toStringAsFixed(0)}: overbought zone'));
  } else {
    why.add(_x('RSI ${rv.toStringAsFixed(0)}: خنثی', 'RSI ${rv.toStringAsFixed(0)}: neutral'));
  }
  final h1 = m.hist[n - 1], h0 = m.hist[n - 2];
  if (h1 > 0 && h1 >= h0) {
    score += 1;
    why.add(_x('مومنتوم MACD مثبت و رو به رشد', 'MACD momentum positive and rising'));
  } else if (h1 < 0 && h1 <= h0) {
    score -= 1;
    why.add(_x('مومنتوم MACD منفی و رو به افت', 'MACD momentum negative and falling'));
  } else {
    why.add(_x('مومنتوم MACD در حال تغییر جهت', 'MACD momentum is turning'));
  }

  String? side;
  if (score >= 2) side = 'long';
  if (score <= -2) side = 'short';
  final isLong = side != 'short';
  var slD = atr * (scalp ? 1.0 : 1.5);
  final minD = price * (scalp ? 0.0015 : 0.004);
  if (slD < minD) slD = minD;
  final tpD = slD * (scalp ? 1.5 : 1.7);
  return BotAdvice(
    side: side,
    confidence: (score.abs() / 4 * 100).round(),
    reasons: why,
    sl: isLong ? price - slD : price + slD,
    tp: isLong ? price + tpD : price - tpD,
    price: price,
  );
}
