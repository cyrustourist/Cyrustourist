import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/account_service.dart';
import '../groups/group_ui.dart';
import '../profile/my_profile_page.dart';
import 'trade_alerts.dart';
import 'trade_api.dart';
import 'trade_bot.dart';
import 'trade_chart.dart';
import 'trade_draft.dart';
import 'cyr_coin_info_page.dart';
import 'cyr_exchanges_page.dart';
import 'cyr_widgets.dart';
import 'trade_equity.dart';
import 'trade_feed.dart';
import 'trade_hold_picker.dart';
import 'trade_lessons.dart';
import 'trade_lock_card.dart';
import 'trade_models.dart';
import 'trade_order_panel.dart';
import 'trade_prefs.dart';
import 'trade_scalp_panel.dart';
import 'trade_texts.dart';
import 'trade_theme.dart';

const Color _red = Color(0xffff5b6e);
const List<String> _syms = <String>['BTC', 'ETH', 'DOGE', 'TON'];
const List<String> _tfsAdv = <String>['1m', '5m', '15m', '30m', '1h', '4h', '12h', '1d', '1w', '1M', '1Y'];
const List<String> _tfsSimple = <String>['15m', '1h', '1d'];
const String _prefAdv = 'cyrus_trade_adv_v1';

String _two(int n) => n < 10 ? '0$n' : '$n';
String _hms(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${_two(d.hour)}:${_two(d.minute)}:${_two(d.second)}';
}

String _dt(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${_two(d.month)}-${_two(d.day)} ${_two(d.hour)}:${_two(d.minute)}';
}

/// صفحه‌ی «ترید آزمایشی»: بازار و نمودار زنده، ثبت سفارش، معاملات باز، تاریخچه، کیف پول مجازی و آموزش.
/// کاملاً مستقل از بقیه‌ی اپ است؛ فقط از BadgeService (توکن کاربر) برای تماس با سرور استفاده می‌کند.
class TradeHubPage extends StatefulWidget {
  const TradeHubPage({super.key});

  @override
  State<TradeHubPage> createState() => _TradeHubPageState();
}

class _TradeHubPageState extends State<TradeHubPage> with SingleTickerProviderStateMixin {
  late final TabController _tab = TabController(length: 5, vsync: this);
  Timer? _timer;
  bool _busy = false;

  final TradeDraft _draft = TradeDraft();
  bool _scalp = false;
  final GlobalKey<TradeScalpPanelState> _scalpKey = GlobalKey<TradeScalpPanelState>();
  bool _chartTouch = false; // انگشت روی نمودار است؛ اسکرول صفحه قفل می‌شود
  bool _auto = false; // حالت خودکار همیار (سکه‌ی مجازی)
  bool _autoBusy = false;
  int _autoCount = 0;
  int _autoLastMs = 0;
  BotAdvice? _advice;
  TradeLockInfo? _lock; // null = هنوز از سرور نیامده
  bool _lockBusy = false;
  bool get _unlocked => _lock?.unlocked ?? false;

  String _sym = 'BTC';
  String _tf = '15m';
  bool _adv = false;
  bool _line = false;
  bool _ma = true;
  bool _ema = false;
  bool _bb = false;
  bool _vol = true;
  bool _rsi = true; // نمودار RSI در هر دو حالت (ساده و پیشرفته) نشان داده می‌شود
  bool _full = false; // نمودار تمام‌صفحه‌ی عمودی
  Timer? _holdTimer;
  final Set<String> _expiring = <String>{};
  bool _macd = false;

  List<Candle> _candles = <Candle>[];
  PriceTick? _tick;
  bool _feedBad = false;
  String _source = '';

  List<TradePos> _pos = <TradePos>[];
  Map<String, double> _marks = <String, double>{};
  List<TradePos> _hist = <TradePos>[];
  TradeWalletInfo? _wallet;

  bool get _feedOk => _tick != null && !_feedBad && DateTime.now().millisecondsSinceEpoch - _tick!.ts < 20000;

  @override
  void initState() {
    super.initState();
    _tab.addListener(() {
      if (_tab.indexIsChanging) return;
      if (_tab.index == 1 || _tab.index == 3) _loadPositions();
      if (_tab.index == 2) _loadHistory();
    });
    TradeHold.load();
    _holdTimer = Timer.periodic(const Duration(seconds: 1), (_) => _expireCheck());
    TradeTheme.i.addListener(_onTheme);
    TradeTheme.i.load();
    TradeAlerts.i.addListener(_onTheme);
    TradeAlerts.i.load();
    _loadPrefs();
    _fromCache();
    _loadLock();
    _poll();
    _loadPositions();
    _timer = Timer.periodic(const Duration(seconds: 4), (_) => _poll());
  }

  void _onTheme() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    TradeTheme.i.removeListener(_onTheme);
    TradeAlerts.i.removeListener(_onTheme);
    if (_full) {
      SystemChrome.setPreferredOrientations(<DeviceOrientation>[]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    _holdTimer?.cancel();
    _draft.dispose();
    _timer?.cancel();
    _tab.dispose();
    super.dispose();
  }

  Future<void> _loadPrefs() async {
    try {
      final p = await SharedPreferences.getInstance();
      final a = p.getBool(_prefAdv) ?? false;
      final cp = await ChartPrefs.load();
      if (!mounted) return;
      final tfs = a ? _tfsAdv : _tfsSimple;
      setState(() {
        _adv = a;
        if (cp != null) {
          _line = cp.line;
          _ma = cp.ma;
          _ema = cp.ema;
          _bb = cp.bb;
          _vol = cp.vol;
          _rsi = cp.rsi;
          _macd = a && cp.macd;
        }
      });
      // تایم‌فریم ذخیره‌شده (اگر در حالت فعلی مجاز باشد) برگردانده می‌شود
      if (cp != null && cp.tf != _tf && tfs.contains(cp.tf)) _pick(_sym, cp.tf);
    } catch (_) {}
  }

  /// انتخاب‌های نمودار (کندل/خط، اندیکاتورها، تایم‌فریم) روی گوشی ذخیره می‌شود.
  Future<void> _saveChart() => ChartPrefs(tf: _tf, line: _line, ma: _ma, ema: _ema, bb: _bb, vol: _vol, rsi: _rsi, macd: _macd).save();

  /// تغییر یک انتخاب نمودار + ذخیره‌ی همان لحظه
  void _chart(VoidCallback f) {
    setState(f);
    _saveChart();
  }

  Future<void> _setAdv(bool v) async {
    setState(() {
      _adv = v;
      if (!v) {
        _macd = false;
        _scalp = false;
        _auto = false;
        _advice = null;
        if (!_tfsSimple.contains(_tf)) _tf = '15m';
      }
    });
    if (!v) _poll();
    _saveChart();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(_prefAdv, v);
    } catch (_) {}
  }

  /// آخرین قیمت و نمودارِ ذخیره‌شده را همان لحظه نشان می‌دهد تا صفحه خالی/در حال بارگذاری نماند.
  void _fromCache() {
    final ck = TradeFeed.cachedCandles(_sym, _tf);
    if (ck != null) {
      _candles = ck.candles;
      _source = ck.source;
    }
    final cp = TradeFeed.cachedPrice(_sym);
    if (cp != null) {
      _tick = PriceTick(cp.price, cp.source, cp.ts);
      _draft.livePrice = cp.price;
    }
  }

  /// قیمت و نمودار مستقیم از صرافی‌ها داخل خود اپ می‌آید (بدون ورکر)؛ فقط اگر همهٔ صرافی‌ها در
  /// دسترس نبودند، آخرین راه، مسیر قدیمی سرور امتحان می‌شود.
  Future<void> _poll() async {
    if (!mounted || _busy) return;
    _busy = true;
    final sym = _sym, tf = _tf;
    FeedPrice? fp;
    FeedCandles? fk;
    try {
      final rs = await Future.wait<Object?>(<Future<Object?>>[TradeFeed.price(sym), TradeFeed.klines(sym, tf)]);
      fp = rs[0] as FeedPrice?;
      fk = rs[1] as FeedCandles?;
    } catch (_) {}
    if (fp == null && fk == null) {
      final pr = await TradeApi.get('/api/trade/price', <String, String>{'sym': sym});
      final kl = await TradeApi.get('/api/trade/klines', <String, String>{'sym': sym, 'tf': tf, 'limit': '300'});
      if (pr.ok) fp = FeedPrice((pr.data!['price'] as num).toDouble(), '${pr.data!['source']}', (pr.data!['ts'] as num).toInt());
      if (kl.ok) fk = FeedCandles(parseCandles(kl.data!['candles']), '${kl.data!['source']}');
    }
    if (fp == null && fk != null && fk.candles.isNotEmpty) {
      fp = FeedPrice(fk.candles.last.c, fk.source, DateTime.now().millisecondsSinceEpoch);
    }
    _busy = false;
    if (!mounted || sym != _sym || tf != _tf) return;
    setState(() {
      if (fp != null) {
        _tick = PriceTick(fp.price, fp.source, fp.ts);
        _draft.livePrice = fp.price;
      }
      if (fk != null) {
        _candles = fk.candles;
        _source = fk.source;
      }
      _feedBad = fp == null;
    });
    if (fp != null) _checkAlerts(sym, fp.price);
    if (_tab.index == 1 || _tab.index == 3 || _auto || (_scalp && _pos.isNotEmpty) || _trail.isNotEmpty || _pos.any((p) => _endOf(p) > 0)) await _loadPositions();
    _autoStep();
  }

  int _alertTick = 0;

  /// هشدارهای قیمت: نماد فعلی هر بار بررسی می‌شود، نمادهای دیگر هر ۳ بار (برای کم‌بودن بار شبکه).
  Future<void> _checkAlerts(String sym, double price) async {
    final ta = TradeAlerts.i;
    if (ta.all.isEmpty) return;
    final fired = <PriceAlert>[...ta.check(sym, price)];
    _alertTick++;
    if (_alertTick % 3 == 0) {
      for (final s in ta.symbolsWithAlerts()) {
        if (s == sym) continue;
        FeedPrice? f;
        try {
          f = await TradeFeed.price(s);
        } catch (_) {}
        if (f != null) fired.addAll(ta.check(s, f.price));
      }
    }
    for (final a in fired) {
      await TradeAlerts.announce(a);
      if (mounted) gToast(context, '🔔 ${a.sym == 'TON' ? 'GRAM' : a.sym}: ${fmtPrice(a.price)}');
    }
  }

  int _holdMsOf(TradePos p) => p.holdMs > 0 ? p.holdMs : TradeHold.ms(p.id);

  /// زمان بسته‌شدن خودکار (میلی‌ثانیه)؛ ۰ = بدون زمان یا هنوز باز نشده
  int _endOf(TradePos p) {
    if (p.isPending) return 0;
    if (p.closeAt > 0) return p.closeAt;
    final h = _holdMsOf(p);
    return (h > 0 && p.openTs > 0) ? p.openTs + h : 0;
  }

  /// بستن زمان‌دار: سرور (اگر پشتیبانی کند) خودش می‌بندد؛ این بررسی پشتیبان است تا وقتی برنامه باز است.
  Future<void> _expireCheck() async {
    if (!mounted || _pos.isEmpty || !_feedOk) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final p in List<TradePos>.of(_pos)) {
      final end = _endOf(p);
      if (end <= 0 || _expiring.contains(p.id)) continue;
      final grace = p.closeAt > 0 ? 8000 : 0; // به سرور فرصت بده اول خودش ببندد
      if (now < end + grace) continue;
      _expiring.add(p.id);
      final r = await TradeApi.post('/api/trade/close', <String, dynamic>{'id': p.id});
      if (!mounted) return;
      if (r.ok && r.data?['dup'] != true) gToast(context, '⏱ ${TT.t('closed_timer')}');
      _loadPositions();
      _loadHistory();
    }
  }

  /// حالت خودکار همیار: فقط با سیگنال قوی، مبلغ کم، اهرم ۴ و حد ضرر؛ تا وقتی صفحه باز است.
  Future<void> _autoStep() async {
    if (!_auto || _autoBusy || !mounted || !_feedOk || !_unlocked) return;
    if (_autoCount >= 10) {
      setState(() => _auto = false);
      return;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _autoLastMs < 90000) return; // حداقل ۹۰ ثانیه بین دو معامله
    if (_pos.any((p) => p.isBot && !p.isPending && p.sym == _sym)) return;
    final bal = _wallet?.balance;
    if (bal != null && bal < 500) return;
    final a = analyzeCandles(_candles, scalp: _tf == '1m' || _tf == '5m');
    if (a == null || a.side == null || a.confidence < 75) return;
    _autoBusy = true;
    _autoLastMs = now;
    final r = await TradeApi.post('/api/trade/open', <String, dynamic>{
      'sym': _sym,
      'side': a.side,
      'lev': 4,
      'margin': 250,
      'sl': a.sl,
      'tp': a.tp,
      'type': 'market',
      'client_id': TradeApi.newId('b'),
    });
    _autoBusy = false;
    if (!mounted) return;
    if (r.ok) {
      setState(() => _autoCount++);
      gToast(context, '🤖 ${TT.t('placed')}');
      _loadPositions();
      _loadHistory();
    } else if (r.error == 'no_balance' || r.error == 'locked') {
      setState(() => _auto = false);
      gToast(context, TT.err(r.error));
    }
  }

  /// قبل از ثبت هر سفارش: ۱) شناسه کاربری تأییدشده (جی‌میل یا شماره همراه) ۲) فعال‌سازی با ۱۰۰۰ سکه.
  /// دیدن بازار، نمودار و امکانات آزاد است؛ فقط ثبت سفارش این دو شرط را دارد.
  Future<bool> _orderGate() async {
    var verified = await AccountService.isVerified();
    if (!mounted) return false;
    if (verified == null) {
      gToast(context, TT.t('e_net'));
      return false;
    }
    if (verified != true) {
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => Directionality(
          textDirection: gDir,
          child: AlertDialog(
            backgroundColor: gPanel,
            title: Text(TT.fa ? 'تأیید شناسه کاربری لازم است' : 'Verify your user ID', style: const TextStyle(color: gGold, fontWeight: FontWeight.w900)),
            content: Text(
              TT.fa
                  ? 'برای ثبت سفارش، شناسه کاربری را با جی‌میل یا شماره همراه تأیید کنید.'
                  : 'To place an order, verify your user ID with Gmail or your mobile number.',
              style: const TextStyle(color: Colors.white, height: 1.8),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(TT.t('cancel'), style: const TextStyle(color: gMuted))),
              TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(TT.fa ? 'تأیید شناسه' : 'Verify ID', style: const TextStyle(color: gGold, fontWeight: FontWeight.w900))),
            ],
          ),
        ),
      );
      if (go != true || !mounted) return false;
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MyProfilePage()));
      if (!mounted) return false;
      verified = await AccountService.isVerified();
      if (!mounted) return false;
      if (verified != true) {
        if (verified == null) gToast(context, TT.t('e_net'));
        return false;
      }
    }
    if (_lock == null) await _loadLock();
    if (!mounted) return false;
    if (_lock == null) {
      gToast(context, TT.t('e_net'));
      return false;
    }
    if (!_unlocked) {
      await _unlock(); // پنجرهٔ تأیید ۱۰۰۰ سکه و فعال‌سازی
      if (!mounted) return false;
    }
    return _unlocked;
  }

  Future<void> _loadLock() async {
    final r = await TradeApi.get('/api/trade/status');
    if (!mounted || !r.ok) return;
    final d = r.data!;
    setState(() {
      _lock = TradeLockInfo(
        unlocked: d['unlocked'] == true,
        need: (d['need'] as num?)?.toInt() ?? 1000,
        coins: (d['coins'] as num?)?.toInt() ?? 0,
        days: (d['days'] as num?)?.toInt() ?? 30,
        rateBp: (d['rate_bp'] as num?)?.toInt() ?? 0,
      );
    });
  }

  Future<void> _unlock() async {
    final l = _lock;
    if (l == null || _lockBusy) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: gDir,
        child: AlertDialog(
          backgroundColor: gPanel,
          title: Text(TT.t('lock_confirm_title'), style: const TextStyle(color: gGold, fontWeight: FontWeight.w900)),
          content: Text(
            TT.t('lock_confirm_body').replaceAll('{n}', fmtNum(l.need.toDouble(), 0)).replaceAll('{d}', '${l.days}').replaceAll('{p}', (l.rateBp / 100).toStringAsFixed(0)),
            style: const TextStyle(color: Colors.white, height: 1.8),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(TT.t('cancel'), style: const TextStyle(color: gMuted))),
            TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(TT.t('confirm'), style: const TextStyle(color: gGold, fontWeight: FontWeight.w900))),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _lockBusy = true);
    final r = await TradeApi.post('/api/trade/unlock', <String, dynamic>{});
    if (!mounted) return;
    setState(() => _lockBusy = false);
    if (r.ok) {
      gToast(context, '✅ ${TT.t('lock_done')}');
    } else {
      gToast(context, TT.err(r.error));
    }
    await _loadLock();
    _loadPositions();
  }

  Future<void> _loadPositions() async {
    final r = await TradeApi.get('/api/trade/positions');
    if (!mounted || !r.ok) return;
    final d = r.data!;
    final marks = <String, double>{};
    final m = d['marks'];
    if (m is Map) {
      m.forEach((k, v) => marks['$k'] = (v as num).toDouble());
    }
    setState(() {
      _pos = <TradePos>[for (final e in (d['positions'] as List? ?? const <dynamic>[])) if (e is Map<String, dynamic>) TradePos(e)];
      _marks = marks;
      final w = d['wallet'];
      if (w is Map<String, dynamic>) _wallet = TradeWalletInfo(w);
    });
    _runTrail();
  }

  Future<void> _loadHistory() async {
    final r = await TradeApi.get('/api/trade/history', <String, String>{'limit': '50'});
    if (!mounted || !r.ok) return;
    setState(() {
      _hist = <TradePos>[for (final e in (r.data!['history'] as List? ?? const <dynamic>[])) if (e is Map<String, dynamic>) TradePos(e)];
    });
  }

  void _pick(String sym, String tf) {
    if (sym != _sym) _draft.clearLines();
    setState(() {
      _advice = null;
      _sym = sym;
      _tf = tf;
      _candles = <Candle>[];
      _tick = null;
      _fromCache();
    });
    _busy = false;
    _saveChart();
    _poll();
  }

  /// بستن معامله: اول سود/زیان خالص و مبلغ برگشتی نشان داده می‌شود، بعد با تأیید کاربر بسته می‌شود.
  Future<void> _close(TradePos p) async {
    final mark = _marks[p.sym];
    String body;
    if (mark != null) {
      final fee = p.qty * mark * 0.0005;
      final net = p.upnl(mark) - fee;
      final back = (p.margin + net).clamp(0.0, double.infinity).toDouble();
      body = '${p.sym} · ${p.lev == 1 ? TT.t('spot_tag') : (p.isLong ? 'LONG' : 'SHORT')}${p.lev == 1 ? '' : ' · x${p.lev}'}\n'
          '${TT.t('close_now')}: ${fmtPrice(mark)}\n'
          '${TT.t('close_pnl')}: ${net >= 0 ? '+' : ''}${fmtNum(net, 2)} CYR\n'
          '${TT.t('close_back')}: ${fmtNum(back, 2)} CYR\n\n'
          '${net >= 0 ? TT.t('close_note_win') : TT.t('close_note_loss')}\n'
          '${TT.t('close_note_demo')}';
    } else {
      body = '${p.sym}\n${TT.t('close_note_demo')}';
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: gDir,
        child: AlertDialog(
          backgroundColor: gPanel,
          title: Text(TT.t('close_q'), style: const TextStyle(color: gGold, fontWeight: FontWeight.w900)),
          content: Text(body, style: const TextStyle(color: Colors.white, height: 1.8)),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(TT.t('cancel'), style: const TextStyle(color: gMuted))),
            TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(TT.t('close'), style: const TextStyle(color: gGold, fontWeight: FontWeight.w900))),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final r = await TradeApi.post('/api/trade/close', <String, dynamic>{'id': p.id});
    if (!mounted) return;
    _trail.remove(p.id);
    if (r.ok) {
      final real = ((r.data?['position'] as Map?)?['pnl'] as num?)?.toDouble();
      final msg = r.data?['capped'] == true
          ? TT.t('cap_reached')
          : (real == null
              ? '✅ ${TT.t('closed_ok')}'
              : '${real >= 0 ? TT.t('close_result_win') : TT.t('close_result_loss')} (${real >= 0 ? '+' : ''}${fmtNum(real, 2)})');
      gToast(context, msg);
    } else {
      gToast(context, TT.err(r.error));
    }
    _loadPositions();
    _loadHistory();
  }

  // ---------------------------------------------------------------- ابزارهای معامله‌ی باز
  final Map<String, double> _trail = <String, double>{}; // شناسه‌ی معامله → فاصله‌ی حد ضرر متحرک (٪)
  bool _trailBusy = false;

  Future<bool> _modify(TradePos p, {double? sl, double? tp, bool quiet = false}) async {
    final r = await TradeApi.post('/api/trade/modify', <String, dynamic>{'id': p.id, if (sl != null) 'sl': sl, if (tp != null) 'tp': tp});
    if (!mounted) return false;
    if (r.ok) {
      if (!quiet) {
        gToast(context, TT.t('mod_done'));
        _loadPositions();
      }
      return true;
    }
    if (!quiet) gToast(context, r.error == 'not_found' ? TT.err('mod_unsupported') : TT.err(r.error));
    return false;
  }

  /// حد ضرر متحرک: هر بار که قیمت به نفع معامله برود، حد ضرر پشت آن (به فاصله‌ی انتخابی) جلو می‌آید و هرگز عقب نمی‌رود.
  Future<void> _runTrail() async {
    if (_trail.isEmpty || _trailBusy) return;
    _trailBusy = true;
    try {
      _trail.removeWhere((id, _) => !_pos.any((p) => p.id == id && !p.isPending));
      var changed = false;
      for (final p in List<TradePos>.of(_pos)) {
        final pct = _trail[p.id];
        final mark = _marks[p.sym];
        if (pct == null || mark == null || p.isPending) continue;
        final ns = p.isLong ? mark * (1 - pct / 100) : mark * (1 + pct / 100);
        final better = p.isLong ? ns > p.sl * 1.0001 : ns < p.sl * 0.9999;
        final valid = p.isLong ? ns < mark : ns > mark;
        if (better && valid && await _modify(p, sl: double.parse(ns.toStringAsFixed(ns < 1 ? 6 : 2)), quiet: true)) changed = true;
      }
      if (changed && mounted) {
        _trailBusy = false;
        await _loadPositions();
      }
    } finally {
      _trailBusy = false;
    }
  }

  Future<void> _breakEven(TradePos p) async {
    final mark = _marks[p.sym];
    if (mark == null) return;
    final be = p.isLong ? p.entry * 1.0011 : p.entry * 0.9989; // ورود ± کارمزد باز و بسته شدن
    final ready = p.isLong ? mark > be * 1.0001 : mark < be * 0.9999;
    if (!ready) {
      gToast(context, TT.t('be_not_yet'));
      return;
    }
    if (await _modify(p, sl: double.parse(be.toStringAsFixed(be < 1 ? 6 : 2)), quiet: true)) {
      if (!mounted) return;
      gToast(context, TT.t('be_done'));
      _loadPositions();
    } else if (mounted) {
      gToast(context, TT.err('sl_side'));
    }
  }

  Future<void> _editSlTp(TradePos p) async {
    final slC = TextEditingController(text: fmtPrice(p.sl).replaceAll(',', ''));
    final tpC = TextEditingController(text: p.hasTp ? fmtPrice(p.tp).replaceAll(',', '') : '');
    InputDecoration dec(String l) => InputDecoration(labelText: l, labelStyle: const TextStyle(color: gMuted), enabledBorder: const UnderlineInputBorder(borderSide: BorderSide(color: gLine)));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: gDir,
        child: AlertDialog(
          backgroundColor: gPanel,
          title: Text(TT.t('edit_sltp'), style: const TextStyle(color: gGold, fontWeight: FontWeight.w900)),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: slC, keyboardType: const TextInputType.numberWithOptions(decimal: true), style: const TextStyle(color: Colors.white), decoration: dec('SL')),
            TextField(controller: tpC, keyboardType: const TextInputType.numberWithOptions(decimal: true), style: const TextStyle(color: Colors.white), decoration: dec('TP')),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(TT.t('cancel'), style: const TextStyle(color: gMuted))),
            TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(TT.t('mod_save'), style: const TextStyle(color: gGold, fontWeight: FontWeight.w900))),
          ],
        ),
      ),
    );
    final sl = double.tryParse(slC.text.trim());
    final tp = double.tryParse(tpC.text.trim());
    slC.dispose();
    tpC.dispose();
    if (ok != true || !mounted) return;
    if (sl == null || sl <= 0) {
      gToast(context, TT.err('sl_required'));
      return;
    }
    await _modify(p, sl: sl, tp: (tp != null && tp > 0) ? tp : null);
  }

  Future<void> _pickTrail(TradePos p) async {
    final cur = _trail[p.id];
    final v = await showDialog<double>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: gDir,
        child: AlertDialog(
          backgroundColor: gPanel,
          title: Text(TT.t('trailing'), style: const TextStyle(color: gGold, fontWeight: FontWeight.w900)),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(TT.t('trail_note'), style: const TextStyle(color: gMuted, fontSize: 12.5, height: 1.7)),
            const SizedBox(height: 10),
            Text(TT.t('trail_dist'), style: const TextStyle(color: gMuted, fontSize: 12)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final x in const <double>[0.2, 0.5, 1, 2]) tradeChip('$x%', cur == x, () => Navigator.of(ctx).pop(x)),
              tradeChip(TT.t('trail_off'), cur == null, () => Navigator.of(ctx).pop(0.0)),
            ]),
          ]),
        ),
      ),
    );
    if (v == null || !mounted) return;
    setState(() {
      if (v <= 0) {
        _trail.remove(p.id);
      } else {
        _trail[p.id] = v;
      }
    });
    if (v > 0) _runTrail();
  }

  /// «بستن سریع»: همه‌ی معامله‌های اسکلپ باز با هم بسته می‌شوند
  Future<void> _closeAll(List<TradePos> list) async {
    final rs = await Future.wait(<Future<ApiRes>>[for (final p in list) TradeApi.post('/api/trade/close', <String, dynamic>{'id': p.id})]);
    if (!mounted) return;
    final okCount = rs.where((r) => r.ok).length;
    final capped = rs.any((r) => r.ok && r.data?['capped'] == true);
    gToast(context, okCount > 0 ? (capped ? TT.t('cap_reached') : '✅ ${TT.t('closed_ok')} ($okCount)') : TT.err(rs.first.error));
    _loadPositions();
    _loadHistory();
  }

  Future<void> _cancelOrder(TradePos p) async {
    final r = await TradeApi.post('/api/trade/cancel', <String, dynamic>{'id': p.id});
    if (!mounted) return;
    if (!r.ok) gToast(context, TT.err(r.error));
    _loadPositions();
  }

  Future<void> _reset() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: gDir,
        child: AlertDialog(
          backgroundColor: gPanel,
          content: Text(TT.t('w_reset_q'), style: const TextStyle(color: Colors.white, height: 1.8)),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(TT.t('cancel'), style: const TextStyle(color: gMuted))),
            TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(TT.t('confirm'), style: const TextStyle(color: gGold, fontWeight: FontWeight.w900))),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final r = await TradeApi.post('/api/trade/reset', <String, dynamic>{'confirm': true});
    if (!mounted) return;
    if (!r.ok) gToast(context, TT.err(r.error));
    _loadPositions();
  }

  double _unrealized() {
    var s = 0.0;
    for (final p in _pos) {
      final m = _marks[p.sym];
      if (!p.isPending && m != null) s += p.upnl(m);
    }
    return s;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_full,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _full) _exitFull();
      },
      child: Directionality(
      textDirection: gDir,
      child: _full ? _fullScreen() : Scaffold(
        backgroundColor: gBg,
        appBar: AppBar(
          backgroundColor: gBg,
          iconTheme: const IconThemeData(color: gGold),
          title: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(TT.t('title'), style: const TextStyle(color: gGold, fontWeight: FontWeight.w900)),
            if (_unlocked) const Padding(padding: EdgeInsetsDirectional.only(start: 6), child: Icon(Icons.verified_rounded, color: gTeal, size: 20)),
          ]),
          actions: [
            IconButton(tooltip: 'CYR', icon: const CyrCoin(size: 26), onPressed: _openCyr),
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: SegmentedButton<bool>(
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(visualDensity: VisualDensity.compact, foregroundColor: gMuted, selectedForegroundColor: const Color(0xff1a1300), selectedBackgroundColor: gGold),
                segments: <ButtonSegment<bool>>[
                  ButtonSegment<bool>(value: false, label: Text(TT.t('simple'), style: const TextStyle(fontSize: 12))),
                  ButtonSegment<bool>(value: true, label: Text(TT.t('advanced'), style: const TextStyle(fontSize: 12))),
                ],
                selected: <bool>{_adv},
                onSelectionChanged: (s) => _setAdv(s.first),
              ),
            ),
          ],
          bottom: TabBar(
            controller: _tab,
            isScrollable: true,
            indicatorColor: gGold,
            labelColor: gGold,
            unselectedLabelColor: gMuted,
            tabs: [
              Tab(text: TT.t('tab_market')),
              Tab(text: TT.t('tab_pos')),
              Tab(text: TT.t('tab_hist')),
              Tab(text: TT.t('tab_wallet')),
              Tab(text: TT.t('tab_learn')),
            ],
          ),
        ),
        body: Column(
          children: [
            Container(
              width: double.infinity,
              color: gPanel,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Text(TT.t('banner'), style: const TextStyle(color: gMuted, fontSize: 11.5, height: 1.5)),
            ),
            Expanded(
              child: TabBarView(
                controller: _tab,
                physics: const NeverScrollableScrollPhysics(), // کشیدن انگشت روی نمودار، صفحه را ورق نمی‌زند
                children: [_marketTab(), _positionsTab(), _historyTab(), _walletTab(), _learnTab()],
              ),
            ),
          ],
        ),
      ),
    ));
  }

  Widget _marketTab() {
    final tfs = _adv ? _tfsAdv : _tfsSimple;
    final lines = _posLines();
    final price = _tick?.price;
    final chartH = (MediaQuery.of(context).size.height * TradeTheme.i.chartFactor).clamp(TradeTheme.i.chartMin, TradeTheme.i.chartMax).toDouble();
    final kb = MediaQuery.of(context).viewInsets.bottom > 60;
    final panel = _scalp
            ? TradeScalpPanel(
                key: _scalpKey,
                sym: _sym,
                price: price,
                feedOk: _feedOk,
                balance: _wallet?.balance,
                positions: _pos,
                marks: _marks,
                history: _hist,
                dailyNet: _wallet?.dailyNet ?? 0,
                dailyCap: _wallet?.dailyCap ?? 0,
                onChanged: () {
                  _loadPositions();
                  _loadHistory();
                },
                onClose: (p) async {
                  await _close(p);
                  _loadHistory();
                },
                onCloseAll: _closeAll,
                draft: _draft,
                gate: _orderGate,
              )
            : TradeOrderPanel(
                sym: _sym,
                price: price,
                feedOk: _feedOk,
                advanced: _adv,
                balance: _wallet?.balance,
                draft: _draft,
                gate: _orderGate,
                onPlaced: () {
                  _loadPositions();
                  _tab.animateTo(1);
                },
              );
    // وقتی کیبورد باز است: نمودار پنهان می‌شود و قیمت و بخش ورودی بالا می‌آید تا زیر کیبورد نرود.
    // (Offstage ساختار درخت را ثابت نگه می‌دارد تا فیلدِ در حال تایپ فوکوس خود را از دست ندهد.)
    final kbMode = kb;
    return RefreshIndicator(
      color: gGold,
      onRefresh: _poll,
      child: ListView(
        physics: _chartTouch ? const NeverScrollableScrollPhysics() : const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 30),
        children: [
          Offstage(
            offstage: !kbMode,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(children: [
                Text(_sym == 'TON' ? 'GRAM' : _sym, style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 16)),
                const SizedBox(width: 10),
                Text(price == null ? '—' : fmtPrice(price), style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
                const Text('  USDT', style: TextStyle(color: gMuted, fontSize: 12)),
              ]),
            ),
          ),
          Offstage(
            offstage: kbMode,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final s in _syms) _chip(s == 'TON' ? 'GRAM' : s, _sym == s, () => _pick(s, _tf)),
            _cyrChip(),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: TT.t('th_title'),
              icon: Icon(Icons.palette_rounded, color: TradeTheme.i.key, size: 26),
              onPressed: () => showTradeThemeSheet(context),
            ),
          ]),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(price == null ? '—' : fmtPrice(price), style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900)),
              const SizedBox(width: 6),
              const Text('USDT', style: TextStyle(color: gMuted, fontSize: 13)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: (_feedOk ? gTeal : _red).withValues(alpha: 0.16), borderRadius: BorderRadius.circular(20)),
                child: Text(_feedOk ? '● ${TT.t('feed_ok')}' : '● ${TT.t('feed_down')}', style: TextStyle(color: _feedOk ? gTeal : _red, fontSize: 11, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          if (_tick != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('${TT.t('source')}: ${_tick!.source}${_source.isNotEmpty && _source != _tick!.source ? ' / $_source' : ''} · ${TT.t('updated')}: ${_hms(_tick!.ts)}', style: const TextStyle(color: gMuted, fontSize: 11)),
            ),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [for (final t in tfs) _chip(t, _tf == t, () => _pick(_sym, t))]),
          if (_adv) ...[
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 8, children: [
              _chip(TT.t('mode_normal'), !_scalp, () => _setScalp(false)),
              _chip('⚡ ${TT.t('mode_scalp')}', _scalp, () => _setScalp(true)),
            ]),
          ],
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [
            _chip(TT.t('candles'), !_line, () => _chart(() => _line = false)),
            _chip(TT.t('line'), _line, () => _chart(() => _line = true)),
            if (_adv) ...[
              _chip('MA', _ma, () => _chart(() => _ma = !_ma)),
              _chip('EMA', _ema, () => _chart(() => _ema = !_ema)),
              _chip('BB', _bb, () => _chart(() => _bb = !_bb)),
              _chip('Vol', _vol, () => _chart(() => _vol = !_vol)),
            ],
            _chip('RSI', _rsi, () => _chart(() => _rsi = !_rsi)),
            if (_adv) _chip('MACD', _macd, () => _chart(() => _macd = !_macd)),
          ]),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
            decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(16), border: Border.all(color: gLine)),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: TradeChart(
                candles: _candles,
                line: _line,
                showMa: _adv && _ma,
                showEma: _adv && _ema,
                showBb: _adv && _bb,
                showVol: !_adv || _vol,
                showRsi: _rsi,
                showMacd: _adv && _macd,
                lines: lines,
                price: price,
                symbol: _sym,
                height: chartH,
                onFullscreen: _enterFull,
                onTouch: (v) {
                  if (_chartTouch != v && mounted) setState(() => _chartTouch = v);
                },
                draft: _draft,
              ),
            ),
          ),
          ...[
            const SizedBox(height: 8),
            _lineBar(),
          ],
          if (_adv) ...[
            const SizedBox(height: 12),
            _botCard(),
          ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          panel,
          const SizedBox(height: 10),
          Text(TT.t('disclaimer'), textAlign: TextAlign.center, style: const TextStyle(color: gMuted, fontSize: 11)),
        ],
      ),
    );
  }

  void _enterFull() {
    SystemChrome.setPreferredOrientations(<DeviceOrientation>[DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    setState(() => _full = true);
  }

  void _exitFull() {
    SystemChrome.setPreferredOrientations(<DeviceOrientation>[]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    setState(() => _full = false);
  }

  List<ChartLine> _posLines() {
    final lines = <ChartLine>[];
    for (final p in _pos) {
      if (p.sym != _sym || p.isPending) continue;
      lines.add(ChartLine(p.entry, gGold, TT.t('entry')));
      lines.add(ChartLine(p.sl, _red, 'SL'));
      if (p.hasTp) lines.add(ChartLine(p.tp, gTeal, 'TP'));
      if (_adv) lines.add(ChartLine(p.liq, const Color(0xffb28cff), 'LIQ'));
    }
    lines.addAll(TradeAlerts.i.chartLines(_sym)); // خط‌های هشدار قیمت (صورتی)
    return lines;
  }

  /// نمودار تمام‌صفحه‌ی عمودی (۹:۱۶): نمودار تا لبه‌ها بزرگ می‌شود؛ خطوط SL/TP/اوردر همان‌جا قابل کشیدن‌اند.
  Widget _fullScreen() {
    final price = _tick?.price;
    final tfs = _adv ? _tfsAdv : _tfsSimple;
    return Scaffold(
      backgroundColor: gBg,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 4, 0),
              child: Row(children: [
                Text(_sym == 'TON' ? 'GRAM' : _sym, style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 16)),
                const SizedBox(width: 10),
                Text(price == null ? '—' : fmtPrice(price), style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
                const SizedBox(width: 8),
                Text('● ${_feedOk ? TT.t('feed_ok') : TT.t('feed_down')}', style: TextStyle(color: _feedOk ? gTeal : _red, fontSize: 11, fontWeight: FontWeight.w700)),
                const Spacer(),
                IconButton(icon: Icon(Icons.palette_rounded, color: TradeTheme.i.key, size: 24), onPressed: () => showTradeThemeSheet(context)),
                IconButton(icon: const Icon(Icons.fullscreen_exit_rounded, color: gGold, size: 28), onPressed: _exitFull),
              ]),
            ),
            SizedBox(
              height: 40,
              child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
                for (final t in tfs) Padding(padding: const EdgeInsets.only(right: 6), child: _chip(t, _tf == t, () => _pick(_sym, t))),
                Padding(padding: const EdgeInsets.only(right: 6), child: _chip(TT.t('candles'), !_line, () => _chart(() => _line = false))),
                Padding(padding: const EdgeInsets.only(right: 6), child: _chip(TT.t('line'), _line, () => _chart(() => _line = true))),
                if (_adv) Padding(padding: const EdgeInsets.only(right: 6), child: _chip('MA', _ma, () => _chart(() => _ma = !_ma))),
                if (_adv) Padding(padding: const EdgeInsets.only(right: 6), child: _chip('EMA', _ema, () => _chart(() => _ema = !_ema))),
                if (_adv) Padding(padding: const EdgeInsets.only(right: 6), child: _chip('BB', _bb, () => _chart(() => _bb = !_bb))),
                if (_adv) Padding(padding: const EdgeInsets.only(right: 6), child: _chip('Vol', _vol, () => _chart(() => _vol = !_vol))),
                Padding(padding: const EdgeInsets.only(right: 6), child: _chip('RSI', _rsi, () => _chart(() => _rsi = !_rsi))),
                if (_adv) Padding(padding: const EdgeInsets.only(right: 6), child: _chip('MACD', _macd, () => _chart(() => _macd = !_macd))),
              ]),
            ),
            Expanded(
              child: LayoutBuilder(builder: (context, box) {
                final extra = (_rsi ? 70.0 : 0.0) + (_adv && _macd ? 80.0 : 0.0);
                final h = (box.maxHeight - 60 - extra).clamp(180.0, 2000.0).toDouble();
                return Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 0),
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: TradeChart(
                      candles: _candles,
                      line: _line,
                      showMa: _adv && _ma,
                      showEma: _adv && _ema,
                      showBb: _adv && _bb,
                      showVol: !_adv || _vol,
                      showRsi: _rsi,
                      showMacd: _adv && _macd,
                      lines: _posLines(),
                      price: price,
                      symbol: _sym,
                      height: h,
                      onTouch: (v) {
                        if (_chartTouch != v && mounted) setState(() => _chartTouch = v);
                      },
                      draft: _draft,
                    ),
                  ),
                );
              }),
            ),
            Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 8), child: _lineBar()),
          ],
        ),
      ),
    );
  }

  void _setScalp(bool v) {
    _draft.clearLines();
    setState(() {
      _scalp = v;
      _advice = null;
    });
    if (v) {
      if (_tf != '1m' && _tf != '5m') _pick(_sym, '1m');
      _loadHistory();
      _loadPositions();
    }
  }

  void _toggleSl() {
    if (_draft.sl != null) {
      _draft.setSl(null);
      return;
    }
    final e = _draft.entry;
    if (e == null) {
      gToast(context, TT.err('feed_down'));
      return;
    }
    _draft.setSl(_draft.clampSl(_draft.defaultSl(e)));
  }

  void _toggleTp() {
    if (_draft.tp != null) {
      _draft.setTp(null);
      return;
    }
    final e = _draft.entry;
    if (e == null) {
      gToast(context, TT.err('feed_down'));
      return;
    }
    _draft.setTp(_draft.clampTp(_draft.defaultTp(e)));
  }

  /// «اوردر» = سفارش حدی: خط سفید روی نمودار؛ وقتی بازار به آن برسد معامله باز می‌شود (خرید پایین‌تر، فروش بالاتر از قیمت فعلی)
  void _toggleLimit() {
    if (_draft.limitOn) {
      _draft.setLimit(null);
      return;
    }
    if (_draft.livePrice == null) {
      gToast(context, TT.err('feed_down'));
      return;
    }
    _draft.setLimit(_draft.clampLimit(_draft.defaultLimit()));
  }

  /// کلید سکه‌ی CYR: عرضه، در گردش، سوخته‌شده، استیک، استخر و نمودارهای مخصوص CYR
  void _openCyr() => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CyrCoinInfoPage()));

  Widget _cyrChip() => ActionChip(
        avatar: const CyrCoin(size: 20),
        label: Text('CYR ${TT.t('coin_info')}', style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 12.5)),
        onPressed: _openCyr,
        backgroundColor: gPanel,
        side: const BorderSide(color: gGold, width: 1.4),
        visualDensity: VisualDensity.compact,
      );

  Widget _lineBar() {
    return AnimatedBuilder(
      animation: _draft,
      builder: (context, _) {
        final hasSl = _draft.sl != null;
        final hasTp = _draft.tp != null;
        final hasLim = _draft.limitOn;
        final any = hasSl || hasTp || hasLim;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(spacing: 8, runSpacing: 4, children: [
              _chip('🔴 ${TT.t('sl_line')}', hasSl, _toggleSl),
              _chip('🟢 ${TT.t('tp_line')}', hasTp, _toggleTp),
              _chip('⚪ ${TT.t('order_line')}', hasLim, _toggleLimit),
              _chip('🔔 ${TT.fa ? 'هشدار' : 'Alert'}', TradeAlerts.i.forSym(_sym).isNotEmpty, () => showPriceAlertSheet(context, _sym, _tick?.price)),
              if (hasSl || hasTp) _chip(_draft.locked ? '✏️ ${TT.t('edit_lines')}' : '✓ ${TT.t('confirm_lines')}', _draft.locked, () => _draft.setLocked(!_draft.locked)),
            ]),
            if (any && !_draft.locked)
              Padding(padding: const EdgeInsets.only(top: 4), child: Text(hasLim && !hasSl && !hasTp ? TT.t('order_hint') : TT.t('drag_hint'), style: const TextStyle(color: gMuted, fontSize: 11.5))),
          ],
        );
      },
    );
  }

  void _runBot() {
    final a = analyzeCandles(_candles, scalp: _scalp);
    if (a == null) {
      gToast(context, TT.t('bot_need'));
      return;
    }
    setState(() => _advice = a);
  }

  Widget _botCard() {
    final a = _advice;
    final sideTxt = a == null ? '' : (a.side == null ? TT.t('bot_wait') : (a.side == 'long' ? TT.t('bot_long') : TT.t('bot_short')));
    final sideCol = a?.side == 'long' ? gTeal : (a?.side == 'short' ? _red : gMuted);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(16), border: Border.all(color: gLine)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Text('🤖 ${TT.t('bot_title')}', style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 15)),
            const Spacer(),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: gGold, foregroundColor: const Color(0xff1a1300), visualDensity: VisualDensity.compact),
              onPressed: _runBot,
              child: Text(TT.t('bot_run'), style: const TextStyle(fontWeight: FontWeight.w900)),
            ),
          ]),
          if (a == null)
            Padding(padding: const EdgeInsets.only(top: 6), child: Text(TT.t('bot_hint'), style: const TextStyle(color: gMuted, fontSize: 12, height: 1.6))),
          if (a != null) ...[
            const SizedBox(height: 8),
            Text('$sideTxt  ·  ${a.confidence}%', style: TextStyle(color: sideCol, fontWeight: FontWeight.w900, fontSize: 16)),
            const SizedBox(height: 4),
            for (final r in a.reasons) Text('• $r', style: const TextStyle(color: Colors.white, fontSize: 12.5, height: 1.7)),
            if (a.side != null) ...[
              const SizedBox(height: 6),
              Text('SL ${fmtPrice(a.sl)}  ·  TP ${fmtPrice(a.tp)}  ·  R:R 1:${a.rr.toStringAsFixed(1)}', style: const TextStyle(color: gMuted, fontSize: 12.5)),
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(side: const BorderSide(color: gGold), foregroundColor: gGold),
                  onPressed: _scalp ? () => _scalpKey.currentState?.openBot(a.side!, a.sl, a.tp) : () => _draft.apply(a.side!, a.sl, a.tp),
                  child: Text(_scalp ? TT.t('bot_scalp_go') : TT.t('bot_apply')),
                ),
              ),
            ],
            const SizedBox(height: 6),
            Text(TT.t('bot_note'), style: const TextStyle(color: gMuted, fontSize: 11)),
          ],
          const Divider(color: gLine, height: 22),
          Row(children: [
            Expanded(child: Text(TT.t('bot_auto'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13))),
            Switch(
              value: _auto,
              activeColor: gGold,
              onChanged: (v) async {
                if (v && !await _orderGate()) return;
                if (!mounted) return;
                setState(() {
                  _auto = v;
                  if (v) _autoCount = 0;
                });
                if (v) {
                  gToast(context, TT.t('bot_auto_on'));
                  _loadPositions();
                  _loadHistory();
                  _autoStep();
                }
              },
            ),
          ]),
          Text(TT.t('bot_auto_note'), style: const TextStyle(color: gMuted, fontSize: 11, height: 1.6)),
          if (_auto) Padding(padding: const EdgeInsets.only(top: 4), child: Text('${TT.t('bot_auto_log')}: $_autoCount / 10', style: const TextStyle(color: gGold, fontSize: 12, fontWeight: FontWeight.w800))),
        ],
      ),
    );
  }

  Widget _positionsTab() {
    return RefreshIndicator(
      color: gGold,
      onRefresh: _loadPositions,
      child: _pos.isEmpty
          ? ListView(children: [Padding(padding: const EdgeInsets.all(60), child: Center(child: Text(TT.t('pos_empty'), style: const TextStyle(color: gMuted))))])
          : ListView(
              padding: const EdgeInsets.all(14),
              children: [for (final p in _pos) _posCard(p)],
            ),
    );
  }

  Widget _posCard(TradePos p) {
    final mark = _marks[p.sym];
    final up = (!p.isPending && mark != null) ? p.upnl(mark) : null;
    final pct = up == null ? null : up / p.margin * 100;
    final c = (up ?? 0) >= 0 ? gTeal : _red;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(16), border: Border.all(color: gLine)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Text(p.sym, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
            const SizedBox(width: 8),
            if (p.lev == 1) _tag(TT.t('spot_tag'), gSky) else ...[
              _tag(p.isLong ? 'LONG' : 'SHORT', p.isLong ? gTeal : _red),
              const SizedBox(width: 6),
              _tag('x${p.lev}', gGold),
            ],
            if (_trail.containsKey(p.id)) ...[const SizedBox(width: 6), _tag('↗ ${_trail[p.id]}%', gGold)],
            if (p.isPending) ...[const SizedBox(width: 6), _tag(TT.t('pending'), gSky)],
            const Spacer(),
            if (up != null) Text('${up >= 0 ? '+' : ''}${fmtNum(up, 2)}  (${pct!.toStringAsFixed(1)}%)', style: TextStyle(color: c, fontWeight: FontWeight.w900)),
          ]),
          const SizedBox(height: 8),
          _kv(TT.t('margin'), fmtNum(p.margin, 2)),
          _kv(TT.t('entry'), fmtPrice(p.isPending ? p.limitPrice : p.entry)),
          if (mark != null && !p.isPending) _kv(TT.t('now'), fmtPrice(mark)),
          _kv('SL', fmtPrice(p.sl)),
          if (p.hasTp) _kv('TP', fmtPrice(p.tp)),
          if (p.lev != 1) _kv(TT.t('liq'), fmtPrice(p.liq)),
          if (_endOf(p) > 0)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text('⏱ ${TT.t('hold_left')}', style: const TextStyle(color: gMuted, fontSize: 13)),
                HoldCountdown(endMs: _endOf(p)),
              ]),
            ),
          if (p.isPending && _holdMsOf(p) > 0) _kv('⏱ ${TT.t('hold')}', '${_holdMsOf(p) ~/ 60000} min'),
          if (_adv) ..._advRows(p, mark),
          if (_adv && !p.isPending) ...[
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 4, children: [
              _chip('✎ ${TT.t('edit_sltp')}', false, () => _editSlTp(p)),
              _chip('⚖ ${TT.t('breakeven')}', false, () => _breakEven(p)),
              _chip('↗ ${TT.t('trailing')}', _trail.containsKey(p.id), () => _pickTrail(p)),
            ]),
          ],
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(side: const BorderSide(color: gGold), foregroundColor: gGold),
              onPressed: _feedOk || p.isPending ? () => p.isPending ? _cancelOrder(p) : _close(p) : null,
              child: Text(p.isPending ? TT.t('cancel_order') : TT.t('close')),
            ),
          ),
        ],
      ),
    );
  }

  /// جزئیات حالت پیشرفته: حجم، کارمزد، مدت باز بودن، فاصله تا حد ضرر/سود و نسبت سود به ضرر
  List<Widget> _advRows(TradePos p, double? mark) {
    final out = <Widget>[
      const Divider(color: gLine, height: 14),
      _kv(TT.t('pos_size'), '${fmtNum(p.margin * p.lev, 2)}  (${p.qty.toStringAsFixed(p.qty < 1 ? 5 : 3)})'),
      _kv(TT.t('fee'), fmtNum(p.feeOpen, 2)),
    ];
    if (!p.isPending && p.openTs > 0) {
      final sec = ((DateTime.now().millisecondsSinceEpoch - p.openTs) / 1000).floor().clamp(0, 99999999).toInt();
      final m = sec ~/ 60, s = sec % 60;
      out.add(_kv(TT.t('pos_held'), '${_two(m)}:${_two(s)}'));
    }
    final e = p.isPending ? p.limitPrice : p.entry;
    if (e > 0) {
      out.add(_kv(TT.t('dist_sl'), '${((p.sl - e) / e * 100).toStringAsFixed(2)}%', color: _red));
      if (p.hasTp) {
        out.add(_kv(TT.t('dist_tp'), '${((p.tp - e) / e * 100).toStringAsFixed(2)}%', color: gTeal));
        final risk = (e - p.sl).abs();
        if (risk > 0) out.add(_kv(TT.t('rr'), '1 : ${((p.tp - e).abs() / risk).toStringAsFixed(2)}'));
      } else {
        out.add(Padding(padding: const EdgeInsets.only(top: 2), child: Text(TT.t('sl_tp_hint'), style: const TextStyle(color: gMuted, fontSize: 12))));
      }
    }
    if (mark != null && !p.isPending && p.hasTp && p.tp != p.sl) {
      final f = ((mark - p.sl) / (p.tp - p.sl)).clamp(0.0, 1.0).toDouble();
      out.add(Padding(
        padding: const EdgeInsets.only(top: 8),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(value: p.isLong ? f : 1 - f, minHeight: 8, backgroundColor: _red.withValues(alpha: 0.4), color: gTeal),
        ),
      ));
    }
    return out;
  }

  Widget _historyTab() {
    return RefreshIndicator(
      color: gGold,
      onRefresh: _loadHistory,
      child: _hist.isEmpty
          ? ListView(children: [Padding(padding: const EdgeInsets.all(60), child: Center(child: Text(TT.t('hist_empty'), style: const TextStyle(color: gMuted))))])
          : ListView(
              padding: const EdgeInsets.all(14),
              children: [
                TradeEquityCard(history: _hist),
                for (final p in _hist)
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(14), border: Border.all(color: gLine)),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Text(p.sym, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
                            const SizedBox(width: 6),
                            if (p.lev == 1) _tag(TT.t('spot_tag'), gSky) else ...[
                              _tag(p.isLong ? 'LONG' : 'SHORT', p.isLong ? gTeal : _red),
                              const SizedBox(width: 6),
                              _tag('x${p.lev}', gGold),
                            ],
                          ]),
                          const SizedBox(height: 4),
                          Text('${_reason(p.reason)} · ${p.closeTs > 0 ? _dt(p.closeTs) : _dt(p.createdAt)}', style: const TextStyle(color: gMuted, fontSize: 11.5)),
                          Text('${fmtPrice(p.entry)} → ${p.closePrice > 0 ? fmtPrice(p.closePrice) : '—'}', style: const TextStyle(color: gMuted, fontSize: 11.5)),
                        ]),
                      ),
                      Text('${p.pnl >= 0 ? '+' : ''}${fmtNum(p.pnl, 2)}', style: TextStyle(color: p.pnl >= 0 ? gTeal : _red, fontWeight: FontWeight.w900)),
                    ]),
                  ),
              ],
            ),
    );
  }

  String _reason(String r) {
    switch (r) {
      case 'sl':
        return TT.t('r_sl');
      case 'tp':
        return TT.t('r_tp');
      case 'liq':
        return TT.t('r_liq');
      case 'manual':
        return TT.t('r_manual');
      case 'time':
        return TT.t('r_time');
      case 'reset':
        return TT.t('r_reset');
      case 'cancel':
        return TT.t('r_cancel');
      default:
        return r;
    }
  }

  Widget _walletTab() {
    final w = _wallet;
    final un = _unrealized();
    return RefreshIndicator(
      color: gGold,
      onRefresh: _loadPositions,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: gPanel,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: gGold, width: 1.5),
            ),
            child: Column(children: [
              Text(TT.t('w_balance'), style: const TextStyle(color: gMuted)),
              const SizedBox(height: 4),
              Text(w == null ? '—' : fmtNum(w.balance, 2), style: const TextStyle(color: gGold, fontSize: 34, fontWeight: FontWeight.w900)),
              const Text('CYR (demo)', style: TextStyle(color: gMuted, fontSize: 12)),
            ]),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(16), border: Border.all(color: gLine)),
            child: Column(children: [
              _kv(TT.t('w_locked'), w == null ? '—' : fmtNum(w.locked, 2)),
              _kv(TT.t('w_unreal'), '${un >= 0 ? '+' : ''}${fmtNum(un, 2)}', color: un >= 0 ? gTeal : _red),
              _kv(TT.t('w_real'), w == null ? '—' : '${w.realized >= 0 ? '+' : ''}${fmtNum(w.realized, 2)}', color: (w?.realized ?? 0) >= 0 ? gTeal : _red),
              _kv(TT.t('w_points'), w == null ? '—' : '${w.points}'),
              if (w != null && w.dailyCap > 0) ...[
                _kv(TT.t('daily_today'), '${w.dailyNet >= 0 ? '+' : ''}${fmtNum(w.dailyNet, 1)} / ${fmtNum(w.dailyCap, 0)}', color: w.dailyNet >= 0 ? gTeal : _red),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(value: (w.dailyNet / w.dailyCap).clamp(0.0, 1.0).toDouble(), minHeight: 6, backgroundColor: gLine, color: gGold),
                ),
                const SizedBox(height: 4),
                Text(TT.t('daily_cap'), style: const TextStyle(color: gMuted, fontSize: 11)),
              ],
            ]),
          ),
          const SizedBox(height: 10),
          Text(TT.t('w_note'), style: const TextStyle(color: gMuted, fontSize: 12, height: 1.7)),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(side: const BorderSide(color: _red), foregroundColor: _red),
            onPressed: _reset,
            icon: const Icon(Icons.restart_alt_rounded),
            label: Text(TT.t('w_reset')),
          ),
        ],
      ),
    );
  }

  Widget _learnTab() {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(16), border: Border.all(color: gGold)),
          child: Row(children: [
            const Icon(Icons.school_rounded, color: gGold),
            const SizedBox(width: 10),
            Expanded(child: Text('${TT.t('w_points')}: ${_wallet?.points ?? 0}\n${TT.t('learn_note')}', style: const TextStyle(color: Colors.white, fontSize: 12.5, height: 1.7))),
          ]),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 48,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: gGold,
              foregroundColor: Colors.black,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            icon: const Icon(Icons.public_rounded),
            label: Text(TT.t('live_market'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CyrExchangesPage())),
          ),
        ),
        const SizedBox(height: 10),
        for (final l in TT.lessons)
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(14), border: Border.all(color: gLine)),
              child: ExpansionTile(
                iconColor: gGold,
                collapsedIconColor: gMuted,
                title: Text(l[0], style: const TextStyle(color: gGold, fontWeight: FontWeight.w800)),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [Text(l[1], style: const TextStyle(color: Colors.white70, height: 1.8))],
              ),
            ),
          ),
        ...TradeLessonsSection.widgets(),
        const SizedBox(height: 6),
        Text(TT.t('disclaimer'), textAlign: TextAlign.center, style: const TextStyle(color: gMuted, fontSize: 11.5)),
      ],
    );
  }

  Widget _chip(String label, bool on, VoidCallback f) => tradeChip(label, on, f);

  Widget _tag(String s, Color c) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
        decoration: BoxDecoration(color: c.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(8)),
        child: Text(s, style: TextStyle(color: c, fontSize: 11, fontWeight: FontWeight.w800)),
      );

  Widget _kv(String k, String v, {Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(k, style: const TextStyle(color: gMuted, fontSize: 13)),
            Text(v, style: TextStyle(color: color ?? Colors.white, fontWeight: FontWeight.w800, fontSize: 13)),
          ],
        ),
      );
}
