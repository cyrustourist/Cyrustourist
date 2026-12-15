double _d(dynamic x) => (x as num?)?.toDouble() ?? 0;
int _i(dynamic x) => (x as num?)?.toInt() ?? 0;

String fmtPrice(double p) {
  if (p >= 1000) return p.toStringAsFixed(1);
  if (p >= 1) return p.toStringAsFixed(3);
  return p.toStringAsFixed(5);
}

String fmtNum(double v, [int d = 2]) {
  final neg = v < 0;
  final s = v.abs().toStringAsFixed(d);
  final parts = s.split('.');
  final buf = StringBuffer();
  final ip = parts[0];
  for (var i = 0; i < ip.length; i++) {
    if (i > 0 && (ip.length - i) % 3 == 0) buf.write(',');
    buf.write(ip[i]);
  }
  return '${neg ? '-' : ''}$buf${parts.length > 1 && d > 0 ? '.${parts[1]}' : ''}';
}

class Candle {
  const Candle(this.t, this.o, this.h, this.l, this.c, this.v);
  final int t;
  final double o, h, l, c, v;
}

List<Candle> parseCandles(dynamic raw) {
  final out = <Candle>[];
  if (raw is! List) return out;
  for (final e in raw) {
    if (e is List && e.length >= 6) {
      out.add(Candle(_i(e[0]), _d(e[1]), _d(e[2]), _d(e[3]), _d(e[4]), _d(e[5])));
    }
  }
  return out;
}

class PriceTick {
  const PriceTick(this.price, this.source, this.ts);
  final double price;
  final String source;
  final int ts;
}

class TradePos {
  TradePos(Map<String, dynamic> j)
      : id = '${j['id']}',
        sym = '${j['sym']}',
        side = '${j['side']}',
        status = '${j['status']}',
        reason = '${j['reason'] ?? ''}',
        clientId = '${j['client_id'] ?? ''}',
        openTs = _i(j['open_ts']),
        lev = _i(j['lev']),
        createdAt = _i(j['created_at']),
        closeTs = _i(j['close_ts']),
        holdMs = _i(j['hold_ms']),
        closeAt = _i(j['close_at']),
        margin = _d(j['margin']),
        qty = _d(j['qty']),
        entry = _d(j['entry']),
        limitPrice = _d(j['limit_price']),
        sl = _d(j['sl']),
        tp = _d(j['tp']),
        liq = _d(j['liq']),
        feeOpen = _d(j['fee_open']),
        closePrice = _d(j['close_price']),
        pnl = _d(j['pnl']);

  final String id, sym, side, status, reason;
  final String clientId;
  final int openTs;
  final int lev, createdAt, closeTs;

  /// مدت بستن خودکار (میلی‌ثانیه؛ ۰ = دستی) و زمان بسته‌شدن خودکار طبق سرور (۰ اگر سرور پشتیبانی نکند)
  final int holdMs, closeAt;
  final double margin, qty, entry, limitPrice, sl, tp, liq, feeOpen, closePrice, pnl;

  bool get isLong => side == 'long';
  bool get isPending => status == 'pending';

  /// معامله‌ی اسکلپ (شناسه‌ی s…) یا معامله‌ی ربات (شناسه‌ی b…)
  bool get isScalp => clientId.startsWith('s') || clientId.startsWith('b');
  bool get isBot => clientId.startsWith('b');

  /// مدت نگه‌داشتن معامله به میلی‌ثانیه (۰ اگر معلوم نباشد)
  int get heldMs => (closeTs > 0 && openTs > 0 && closeTs >= openTs) ? closeTs - openTs : 0;
  bool get hasTp => tp > 0;

  /// سود و زیان لحظه‌ای (بدون کارمزد بستن)
  double upnl(double price) => isLong ? (price - entry) * qty : (entry - price) * qty;
}

class TradeWalletInfo {
  TradeWalletInfo(Map<String, dynamic> j)
      : balance = _d(j['balance']),
        locked = _d(j['locked']),
        realized = _d(j['realized']),
        points = _i(j['points']),
        dailyNet = _d(j['daily_net']),
        dailyCap = _d(j['daily_cap']),
        openCount = _i(j['open_count']);

  final double balance, locked, realized, dailyNet, dailyCap;
  final int points, openCount;
}

class StakeItem {
  StakeItem(Map<String, dynamic> j)
      : id = '${j['id']}',
        amount = _i(j['amount']),
        reward = _i(j['reward']),
        startTs = _i(j['start_ts']),
        endTs = _i(j['end_ts']),
        status = '${j['status']}';

  final String id, status;
  final int amount, reward, startTs, endTs;

  double progress(int now) {
    final total = endTs - startTs;
    if (total <= 0) return 1;
    return ((now - startTs) / total).clamp(0.0, 1.0);
  }
}
