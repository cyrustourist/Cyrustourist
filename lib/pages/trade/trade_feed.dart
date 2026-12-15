import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'trade_models.dart';

/// منبع قیمت و نمودار زنده‌ی بازار؛ کاملاً داخل اپ اندروید (بدون ورکر).
/// چند صرافی هم‌زمان صدا زده می‌شوند و اولین پاسخ درست برنده است؛ پس اگر یکی بسته یا کند بود
/// کاربر منتظر نمی‌ماند. آخرین نتیجه در حافظه می‌ماند تا صفحه فوری باز شود.
class FeedPrice {
  const FeedPrice(this.price, this.source, this.ts);
  final double price;
  final String source;
  final int ts;
}

class FeedCandles {
  const FeedCandles(this.candles, this.source);
  final List<Candle> candles;
  final String source;
}

class TradeFeed {
  TradeFeed._();

  static const Duration _timeout = Duration(seconds: 5);
  static HttpClient? _client;

  static HttpClient _c() {
    return _client ??= HttpClient()
      ..connectionTimeout = const Duration(seconds: 4)
      ..idleTimeout = const Duration(seconds: 20)
      ..userAgent = 'CyrusTourist/1.0';
  }

  // حافظه‌ی آخرین نتیجه (برای نمایش فوری هنگام باز شدن صفحه)
  static final Map<String, FeedCandles> _cacheK = <String, FeedCandles>{};
  static final Map<String, FeedPrice> _cacheP = <String, FeedPrice>{};

  static FeedCandles? cachedCandles(String sym, String tf) => _cacheK['$sym|$tf'];
  static FeedPrice? cachedPrice(String sym) => _cacheP[sym];

  static const Map<String, Map<String, String>> _tf = <String, Map<String, String>>{
    '1m': {'bybit': '1', 'okx': '1m', 'kucoin': '1min', 'gate': '1m', 'mexc': '1m'},
    '5m': {'bybit': '5', 'okx': '5m', 'kucoin': '5min', 'gate': '5m', 'mexc': '5m'},
    '15m': {'bybit': '15', 'okx': '15m', 'kucoin': '15min', 'gate': '15m', 'mexc': '15m'},
    '30m': {'bybit': '30', 'okx': '30m', 'kucoin': '30min', 'gate': '30m', 'mexc': '30m'},
    '1h': {'bybit': '60', 'okx': '1H', 'kucoin': '1hour', 'gate': '1h', 'mexc': '60m'},
    '4h': {'bybit': '240', 'okx': '4H', 'kucoin': '4hour', 'gate': '4h', 'mexc': '4h'},
    '1d': {'bybit': 'D', 'okx': '1D', 'kucoin': '1day', 'gate': '1d', 'mexc': '1d'},
    '1w': {'bybit': 'W', 'okx': '1W', 'kucoin': '1week', 'gate': '7d', 'mexc': '1W'},
    '1M': {'bybit': 'M', 'okx': '1M', 'kucoin': '1month', 'gate': '30d', 'mexc': '1M'},
  };

  static Future<dynamic> _json(String url) async {
    final req = await _c().getUrl(Uri.parse(url)).timeout(_timeout);
    final res = await req.close().timeout(_timeout);
    if (res.statusCode != 200) {
      await res.drain<void>();
      throw HttpException('status ${res.statusCode}');
    }
    final body = await res.transform(utf8.decoder).join().timeout(_timeout);
    return jsonDecode(body);
  }

  static double _d(dynamic x) => x is num ? x.toDouble() : (double.tryParse('$x') ?? 0);
  static int _i(dynamic x) => x is num ? x.toInt() : (int.tryParse('$x') ?? 0);

  /// اولین منبعی که جواب درست بدهد برنده است؛ بقیه رها می‌شوند.
  static Future<T?> _race<T>(List<MapEntry<String, Future<T> Function()>> jobs) {
    final done = Completer<T?>();
    var left = jobs.length;
    for (final j in jobs) {
      Future<void>(() async {
        try {
          final v = await j.value();
          if (!done.isCompleted) done.complete(v);
        } catch (_) {
          // این منبع جواب نداد
        } finally {
          left--;
          if (left == 0 && !done.isCompleted) done.complete(null);
        }
      });
    }
    return done.future;
  }

  // ───────────────────────── قیمت لحظه‌ای ─────────────────────────

  static Future<FeedPrice?> price(String sym) async {
    final pair = '${sym}USDT';
    final dash = '$sym-USDT';
    final under = '${sym}_USDT';
    FeedPrice ok(double p, String src) {
      if (p <= 0) throw const FormatException('bad price');
      return FeedPrice(p, src, DateTime.now().millisecondsSinceEpoch);
    }

    final r = await _race<FeedPrice>(<MapEntry<String, Future<FeedPrice> Function()>>[
      MapEntry('binance', () async {
        final j = await _json('https://data-api.binance.vision/api/v3/ticker/price?symbol=$pair');
        return ok(_d(j['price']), 'binance');
      }),
      MapEntry('okx', () async {
        final j = await _json('https://www.okx.com/api/v5/market/ticker?instId=$dash');
        return ok(_d((j['data'] as List).first['last']), 'okx');
      }),
      MapEntry('bybit', () async {
        final j = await _json('https://api.bybit.com/v5/market/tickers?category=spot&symbol=$pair');
        return ok(_d((j['result']['list'] as List).first['lastPrice']), 'bybit');
      }),
      MapEntry('kucoin', () async {
        final j = await _json('https://api.kucoin.com/api/v1/market/orderbook/level1?symbol=$dash');
        return ok(_d(j['data']['price']), 'kucoin');
      }),
      MapEntry('gate', () async {
        final j = await _json('https://api.gateio.ws/api/v4/spot/tickers?currency_pair=$under');
        return ok(_d((j as List).first['last']), 'gate');
      }),
      MapEntry('mexc', () async {
        final j = await _json('https://api.mexc.com/api/v3/ticker/price?symbol=$pair');
        return ok(_d(j['price']), 'mexc');
      }),
    ]);
    if (r != null) _cacheP[sym] = r;
    return r;
  }

  // ───────────────────────── کندل‌ها ─────────────────────────

  static List<Candle> _sorted(List<Candle> l) {
    l.sort((a, b) => a.t.compareTo(b.t));
    return l;
  }

  /// بازه‌های ۱۲ ساعته و سالانه در صرافی‌ها نیست؛ از کندل ۴ ساعته و ماهانه ساخته می‌شود.
  static Future<FeedCandles?> klines(String sym, String tf, {int limit = 300}) async {
    final key = '$sym|$tf';
    if (tf != '12h' && tf != '1Y') return _klinesBase(sym, tf, limit: limit);
    final base = await _klinesBase(sym, tf == '12h' ? '4h' : '1M', limit: 300);
    if (base == null) return null;
    final out = <Candle>[];
    int? cur;
    double o = 0, h = 0, l = 0, c = 0, v = 0;
    int t0 = 0;
    for (final k in base.candles) {
      final d = DateTime.fromMillisecondsSinceEpoch(k.t, isUtc: true);
      final b = tf == '12h' ? k.t ~/ 43200000 : d.year;
      if (cur != b) {
        if (cur != null) out.add(Candle(t0, o, h, l, c, v));
        cur = b;
        t0 = k.t;
        o = k.o;
        h = k.h;
        l = k.l;
        c = k.c;
        v = k.v;
      } else {
        if (k.h > h) h = k.h;
        if (k.l < l) l = k.l;
        c = k.c;
        v += k.v;
      }
    }
    if (cur != null) out.add(Candle(t0, o, h, l, c, v));
    if (out.length < 2) return null;
    final r = FeedCandles(out, base.source);
    _cacheK[key] = r;
    return r;
  }

  static Future<FeedCandles?> _klinesBase(String sym, String tf, {int limit = 300}) async {
    final m = _tf[tf] ?? _tf['15m']!;
    final pair = '${sym}USDT';
    final dash = '$sym-USDT';
    final under = '${sym}_USDT';
    FeedCandles ok(List<Candle> c, String src) {
      if (c.length < 2) throw const FormatException('few candles');
      return FeedCandles(_sorted(c), src);
    }

    final r = await _race<FeedCandles>(<MapEntry<String, Future<FeedCandles> Function()>>[
      MapEntry('binance', () async {
        final j = await _json('https://data-api.binance.vision/api/v3/klines?symbol=$pair&interval=$tf&limit=$limit');
        return ok(<Candle>[for (final e in j as List) Candle(_i(e[0]), _d(e[1]), _d(e[2]), _d(e[3]), _d(e[4]), _d(e[5]))], 'binance');
      }),
      MapEntry('okx', () async {
        final lim = limit > 300 ? 300 : limit;
        final j = await _json('https://www.okx.com/api/v5/market/candles?instId=$dash&bar=${m['okx']}&limit=$lim');
        return ok(<Candle>[for (final e in j['data'] as List) Candle(_i(e[0]), _d(e[1]), _d(e[2]), _d(e[3]), _d(e[4]), _d(e[5]))], 'okx');
      }),
      MapEntry('bybit', () async {
        final j = await _json('https://api.bybit.com/v5/market/kline?category=spot&symbol=$pair&interval=${m['bybit']}&limit=$limit');
        return ok(<Candle>[for (final e in j['result']['list'] as List) Candle(_i(e[0]), _d(e[1]), _d(e[2]), _d(e[3]), _d(e[4]), _d(e[5]))], 'bybit');
      }),
      MapEntry('kucoin', () async {
        final j = await _json('https://api.kucoin.com/api/v1/market/candles?type=${m['kucoin']}&symbol=$dash');
        // kucoin: [time(sec), open, close, high, low, volume, turnover]
        return ok(<Candle>[for (final e in j['data'] as List) Candle(_i(e[0]) * 1000, _d(e[1]), _d(e[3]), _d(e[4]), _d(e[2]), _d(e[5]))], 'kucoin');
      }),
      MapEntry('gate', () async {
        final j = await _json('https://api.gateio.ws/api/v4/spot/candlesticks?currency_pair=$under&interval=${m['gate']}&limit=$limit');
        // gate: [time(sec), quoteVol, close, high, low, open, baseVol]
        return ok(<Candle>[for (final e in j as List) Candle(_i(e[0]) * 1000, _d(e[5]), _d(e[3]), _d(e[4]), _d(e[2]), _d(e[6]))], 'gate');
      }),
      MapEntry('mexc', () async {
        final j = await _json('https://api.mexc.com/api/v3/klines?symbol=$pair&interval=${m['mexc']}&limit=$limit');
        return ok(<Candle>[for (final e in j as List) Candle(_i(e[0]), _d(e[1]), _d(e[2]), _d(e[3]), _d(e[4]), _d(e[5]))], 'mexc');
      }),
    ]);
    if (r != null) _cacheK['$sym|$tf'] = r;
    return r;
  }
}
