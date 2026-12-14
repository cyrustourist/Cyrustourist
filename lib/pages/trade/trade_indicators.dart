/// اندیکاتورها: میانگین متحرک، RSI و MACD (محاسبه روی گوشی، بدون کتابخانه‌ی اضافه).
List<double?> sma(List<double> v, int n) {
  final out = List<double?>.filled(v.length, null);
  double sum = 0;
  for (var i = 0; i < v.length; i++) {
    sum += v[i];
    if (i >= n) sum -= v[i - n];
    if (i >= n - 1) out[i] = sum / n;
  }
  return out;
}

List<double> ema(List<double> v, int n) {
  final out = <double>[];
  final k = 2 / (n + 1);
  for (var i = 0; i < v.length; i++) {
    out.add(i == 0 ? v[0] : v[i] * k + out[i - 1] * (1 - k));
  }
  return out;
}

List<double?> rsi(List<double> c, [int n = 14]) {
  final out = List<double?>.filled(c.length, null);
  if (c.length <= n) return out;
  double gain = 0, loss = 0;
  for (var i = 1; i <= n; i++) {
    final d = c[i] - c[i - 1];
    if (d >= 0) {
      gain += d;
    } else {
      loss -= d;
    }
  }
  gain /= n;
  loss /= n;
  out[n] = loss == 0 ? 100 : 100 - 100 / (1 + gain / loss);
  for (var i = n + 1; i < c.length; i++) {
    final d = c[i] - c[i - 1];
    gain = (gain * (n - 1) + (d > 0 ? d : 0)) / n;
    loss = (loss * (n - 1) + (d < 0 ? -d : 0)) / n;
    out[i] = loss == 0 ? 100 : 100 - 100 / (1 + gain / loss);
  }
  return out;
}

class MacdResult {
  MacdResult(this.macd, this.signal, this.hist);
  final List<double> macd, signal, hist;
}

MacdResult macd(List<double> c) {
  if (c.isEmpty) return MacdResult(<double>[], <double>[], <double>[]);
  final fast = ema(c, 12);
  final slow = ema(c, 26);
  final m = <double>[for (var i = 0; i < c.length; i++) fast[i] - slow[i]];
  final s = ema(m, 9);
  final h = <double>[for (var i = 0; i < c.length; i++) m[i] - s[i]];
  return MacdResult(m, s, h);
}
