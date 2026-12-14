import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../groups/group_ui.dart';
import 'cyr_market.dart';
import 'cyr_widgets.dart';

// =============================================================================
// سواپ آموزشی پیشرفته
// - انتخاب ارز و شبکه برای هر دو طرف، قیمت زنده، کارمزد و گاز از رزرو CYR
// - اگر شبکه‌ها یکسان نباشند هشدار آموزشی (پل بین‌شبکه‌ای) نشان داده می‌شود
// - موجودی واقعی هیچ‌وقت تغییر نمی‌کند؛ فقط شبیه‌سازی و آموزش است
// =============================================================================

/// کمیسیون و گاز شبکه، هرکدام به‌صورت ثابت از رزرو CYR کم می‌شوند (قابل تغییر).
const double kSwapCommissionCyr = 0.01;
const double kSwapGasCyr = 0.01;

class SwapNet {
  const SwapNet(this.id, this.fa, this.en, this.color, this.speed, this.gas);
  final String id;
  final String fa;
  final String en;
  final Color color;
  final String speed;
  final String gas;
}

const Map<String, SwapNet> kSwapNets = <String, SwapNet>{
  'ton': SwapNet('ton', 'تون', 'TON', Color(0xff0098ea), 'چند ثانیه', 'خیلی کم'),
  'eth': SwapNet('eth', 'اتریوم', 'Ethereum', Color(0xff627eea), '۱ تا ۳ دقیقه', 'نسبتاً زیاد'),
  'bsc': SwapNet('bsc', 'بایننس اسمارت‌چین', 'BNB Chain', Color(0xfff3ba2f), 'چند ثانیه', 'کم'),
  'tron': SwapNet('tron', 'ترون', 'TRON', Color(0xffeb0029), '۱ تا ۲ دقیقه', 'کم تا متوسط'),
  'sol': SwapNet('sol', 'سولانا', 'Solana', Color(0xff9945ff), 'چند ثانیه', 'خیلی کم'),
  'arb': SwapNet('arb', 'آربیتروم', 'Arbitrum', Color(0xff28a0f0), 'چند ثانیه تا ۱ دقیقه', 'کم'),
  'poly': SwapNet('poly', 'پالیگان', 'Polygon', Color(0xff8247e5), 'چند ثانیه تا ۱ دقیقه', 'خیلی کم'),
  'btc': SwapNet('btc', 'بیت‌کوین', 'Bitcoin', Color(0xfff7931a), '۱۰ تا ۶۰ دقیقه', 'متوسط'),
  'doge': SwapNet('doge', 'دوج‌کوین', 'Dogecoin', Color(0xffc2a633), 'چند دقیقه', 'کم'),
};

class SwapTok {
  const SwapTok(this.sym, this.label, this.name, this.nets, this.color, this.depthUsd);
  final String sym; // کد داخلی (برای قیمت زنده)
  final String label; // نماد نمایشی
  final String name;
  final List<String> nets;
  final Color color;
  final double depthUsd; // عمق نقدینگی آموزشی برای محاسبه‌ی تأثیر قیمت
}

const List<String> _allNetIds = <String>['ton', 'eth', 'bsc', 'tron', 'sol', 'arb', 'poly'];

const Map<String, SwapTok> kSwapToks = <String, SwapTok>{
  'CYR': SwapTok('CYR', 'CYR', 'سکه CYR', _allNetIds, Color(0xffe0a920), 20000),
  'TON': SwapTok('TON', 'GRAM', 'گرام', <String>['ton'], Color(0xff19d3a2), 3000000),
  'BTC': SwapTok('BTC', 'BTC', 'بیت‌کوین', <String>['btc'], Color(0xfff7931a), 50000000),
  'ETH': SwapTok('ETH', 'ETH', 'اتریوم', <String>['eth', 'arb'], Color(0xff627eea), 30000000),
  'DOGE': SwapTok('DOGE', 'DOGE', 'دوج‌کوین', <String>['doge'], Color(0xffc2a633), 2000000),
  'USDT': SwapTok('USDT', 'USDT', 'تتر', <String>['ton', 'eth', 'tron', 'bsc', 'sol', 'arb', 'poly'], Color(0xff26a17b), 80000000),
};

String _fmt(double v, {int small = 8}) {
  if (v.isNaN || v.isInfinite) return '—';
  final a = v.abs();
  var s = a >= 1000 ? v.toStringAsFixed(2) : (a >= 1 ? v.toStringAsFixed(4) : v.toStringAsFixed(small));
  if (s.contains('.')) {
    s = s.replaceFirst(RegExp(r'0+$'), '');
    s = s.replaceFirst(RegExp(r'\.$'), '');
  }
  return s;
}

/// لوگوی گرام: دایره‌ی گرادیانی با حرف G
class GramLogo extends StatelessWidget {
  const GramLogo({super.key, this.size = 42});
  final double size;
  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xff19d3a2), Color(0xff0a6cff)]),
        border: Border.all(color: Colors.white.withValues(alpha: 0.85), width: size * 0.05),
        boxShadow: [BoxShadow(color: const Color(0xff19d3a2).withValues(alpha: 0.35), blurRadius: size * 0.3)],
      ),
      child: Text('G', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: size * 0.55, height: 1.0)),
    );
  }
}

class _TokIcon extends StatelessWidget {
  const _TokIcon(this.sym, {this.size = 32});
  final String sym;
  final double size;
  @override
  Widget build(BuildContext context) {
    if (sym == 'CYR') return CyrCoin(size: size);
    if (sym == 'TON') return GramLogo(size: size);
    final t = kSwapToks[sym]!;
    final txt = sym == 'USDT' ? 'T' : (sym.length > 3 ? sym.substring(0, 3) : sym);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: t.color, shape: BoxShape.circle),
      child: Text(txt, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: size * (txt.length == 1 ? 0.5 : 0.31))),
    );
  }
}

class CyrSwapPage extends StatefulWidget {
  const CyrSwapPage({super.key});
  @override
  State<CyrSwapPage> createState() => _CyrSwapPageState();
}

class _CyrSwapPageState extends State<CyrSwapPage> {
  static const String _histKey = 'cyr_swap_demo_history_v1';

  final CyrMarket m = CyrMarket.instance;
  final TextEditingController amt = TextEditingController();

  String fromSym = 'CYR';
  String fromNet = 'ton';
  String toSym = 'TON';
  String toNet = 'ton';
  double slip = 0.5;
  int deadline = 10;
  bool ack = false;
  bool adv = false;
  int countdown = 30;
  Timer? _t;
  List<Map<String, dynamic>> hist = <Map<String, dynamic>>[];

  @override
  void initState() {
    super.initState();
    m.addListener(_u);
    m.start();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        countdown--;
        if (countdown <= 0) {
          countdown = 30;
          m.refresh();
        }
      });
    });
    _loadHist();
  }

  @override
  void dispose() {
    _t?.cancel();
    m.removeListener(_u);
    m.stop();
    amt.dispose();
    super.dispose();
  }

  void _u() {
    if (mounted) setState(() {});
  }

  // ------------------------------------------------------------ داده‌ها
  Future<void> _loadHist() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_histKey);
      if (raw == null) return;
      final l = jsonDecode(raw);
      if (l is List && mounted) {
        setState(() => hist = l.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList());
      }
    } catch (_) {}
  }

  Future<void> _saveHist() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_histKey, jsonEncode(hist));
    } catch (_) {}
  }

  double _price(String sym) {
    if (sym == 'CYR') return m.cyrUsd;
    if (sym == 'USDT') return 1;
    return m.prices[sym] ?? 0;
  }

  double get _a {
    var s = amt.text.trim();
    s = s.replaceAllMapped(RegExp(r'[۰-۹]'), (x) => '${x[0]!.codeUnitAt(0) - 0x06F0}');
    s = s.replaceAllMapped(RegExp(r'[٠-٩]'), (x) => '${x[0]!.codeUnitAt(0) - 0x0660}');
    s = s.replaceAll(RegExp(r'[,٬\s]'), '').replaceAll('٫', '.');
    return double.tryParse(s) ?? 0;
  }

  bool get _sameNet => fromNet == toNet;
  double get _fees => kSwapCommissionCyr + kSwapGasCyr;
  double get _reserve => m.coins.toDouble();

  double get _fromUsd => _a * _price(fromSym);
  double get _impactPct {
    final depth = [kSwapToks[fromSym]!.depthUsd, kSwapToks[toSym]!.depthUsd].reduce((a, b) => a < b ? a : b);
    final v = _fromUsd / depth * 50; // آموزشی: نصفِ نسبت به عمق
    return v.clamp(0.0, 50.0);
  }

  double get _gross {
    final pt = _price(toSym);
    if (pt <= 0) return 0;
    return _fromUsd / pt;
  }

  double get _out => _gross * (1 - _impactPct / 100);
  double get _minOut => _out * (1 - slip / 100);

  String? get _blocker {
    if (fromSym == toSym) return 'ارز مبدأ و مقصد باید فرق داشته باشند';
    if (_a <= 0) return 'مقدار را وارد کن';
    if (_price(fromSym) <= 0 || _price(toSym) <= 0) return 'قیمت زنده در دسترس نیست';
    if (_reserve < _fees) return 'رزرو CYR برای کارمزد کافی نیست';
    if (fromSym == 'CYR' && _a + _fees > _reserve) return 'موجودی CYR کافی نیست';
    if (!_sameNet && !ack) return 'هشدار شبکه را تأیید کن';
    return null;
  }

  // ------------------------------------------------------------ اکشن‌ها
  void _flip() {
    setState(() {
      final s = fromSym, n = fromNet;
      fromSym = toSym;
      fromNet = toNet;
      toSym = s;
      toNet = n;
      ack = false;
    });
  }

  void _setPct(double p) {
    final base = (_reserve - _fees).clamp(0.0, double.infinity);
    final v = p >= 1 ? base : base * p;
    setState(() => amt.text = v == v.roundToDouble() ? v.toStringAsFixed(0) : _fmt(v, small: 4));
  }

  Future<void> _pickToken(bool from) async {
    final cur = from ? fromSym : toSym;
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: gPanel,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (c) {
        String q = '';
        return Directionality(
          textDirection: TextDirection.rtl,
          child: StatefulBuilder(builder: (c, setS) {
            final items = kSwapToks.values.where((t) => q.isEmpty || t.label.toLowerCase().contains(q.toLowerCase()) || t.name.contains(q) || t.sym.toLowerCase().contains(q.toLowerCase())).toList();
            return Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(c).viewInsets.bottom),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(from ? 'انتخاب ارز برای ارسال' : 'انتخاب ارز برای دریافت', style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 17)),
                const SizedBox(height: 10),
                TextField(
                  onChanged: (v) => setS(() => q = v.trim()),
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    hintText: 'جست‌وجوی ارز',
                    hintStyle: const TextStyle(color: gMuted),
                    prefixIcon: const Icon(Icons.search_rounded, color: gMuted),
                    filled: true,
                    fillColor: gBg,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: gLine)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: gLine)),
                  ),
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: ListView(shrinkWrap: true, children: [
                    for (final t in items)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: _TokIcon(t.sym, size: 38),
                        title: Text('${t.name} (${t.label})', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                        subtitle: Text(_price(t.sym) > 0 ? CyrMarket.usd(_price(t.sym)) : 'قیمت زنده: —', textDirection: TextDirection.ltr, textAlign: TextAlign.right, style: const TextStyle(color: gMuted, fontSize: 12.5)),
                        trailing: t.sym == cur ? const Icon(Icons.check_circle_rounded, color: gTeal) : null,
                        onTap: () => Navigator.pop(c, t.sym),
                      ),
                  ]),
                ),
              ]),
            );
          }),
        );
      },
    );
    if (picked == null || !mounted) return;
    final other = from ? toSym : fromSym;
    if (picked == other) {
      _flip();
      return;
    }
    final nets = kSwapToks[picked]!.nets;
    final curNet = from ? fromNet : toNet;
    final net = nets.contains(curNet) ? curNet : nets.first;
    setState(() {
      ack = false;
      if (from) {
        fromSym = picked;
        fromNet = net;
      } else {
        toSym = picked;
        toNet = net;
      }
    });
  }

  Future<void> _pickNet(bool from) async {
    final sym = from ? fromSym : toSym;
    final cur = from ? fromNet : toNet;
    final nets = kSwapToks[sym]!.nets;
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: gPanel,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (c) => Directionality(
        textDirection: TextDirection.rtl,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('شبکه‌ی ${kSwapToks[sym]!.label}', style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 17)),
            const SizedBox(height: 4),
            const Text('زمان و هزینه‌ی واقعی هر شبکه تقریبی و متغیر است و فقط برای آموزش آمده.', style: TextStyle(color: gMuted, fontSize: 12.5)),
            const SizedBox(height: 8),
            Flexible(
              child: ListView(shrinkWrap: true, children: [
                for (final id in nets)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(radius: 16, backgroundColor: kSwapNets[id]!.color, child: Text(kSwapNets[id]!.en.substring(0, 1), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900))),
                    title: Text('${kSwapNets[id]!.fa} (${kSwapNets[id]!.en})', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                    subtitle: Text('سرعت: ${kSwapNets[id]!.speed} · گاز: ${kSwapNets[id]!.gas}', style: const TextStyle(color: gMuted, fontSize: 12.5)),
                    trailing: id == cur ? const Icon(Icons.check_circle_rounded, color: gTeal) : null,
                    onTap: () => Navigator.pop(c, id),
                  ),
              ]),
            ),
          ]),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      ack = false;
      if (from) {
        fromNet = picked;
      } else {
        toNet = picked;
      }
    });
  }

  void _explain(String title, String body) {
    showDialog<void>(
      context: context,
      builder: (c) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: gPanel,
          title: Text(title, style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 16)),
          content: Text(body, style: const TextStyle(color: Colors.white, height: 1.8, fontSize: 13.5)),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('متوجه شدم', style: TextStyle(color: gGold)))],
        ),
      ),
    );
  }

  Future<void> _confirm() async {
    final a = _a;
    final out = _out;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: gPanel,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (c) => Directionality(
        textDirection: TextDirection.rtl,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 22),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('تأیید سواپ آموزشی', style: TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 17)),
            const SizedBox(height: 12),
            _sumRow('می‌دهی', '${_fmt(a)} ${kSwapToks[fromSym]!.label} (${kSwapNets[fromNet]!.fa})'),
            _sumRow('دریافت تقریبی', '${_fmt(out)} ${kSwapToks[toSym]!.label} (${kSwapNets[toNet]!.fa})'),
            _sumRow('حداقل دریافتی', '${_fmt(_minOut)} ${kSwapToks[toSym]!.label}'),
            _sumRow('کارمزد از رزرو CYR', '${_fmt(_fees)} CYR'),
            if (!_sameNet) const Padding(padding: EdgeInsets.only(top: 8), child: Text('⚠️ شبکه‌ها یکسان نیست؛ در دنیای واقعی این کار به پل بین‌شبکه‌ای نیاز دارد.', style: TextStyle(color: Colors.orangeAccent, fontSize: 12.5, height: 1.7))),
            const SizedBox(height: 6),
            const Text('این فقط شبیه‌سازی است و موجودی واقعی تغییر نمی‌کند.', style: TextStyle(color: gMuted, fontSize: 12.5)),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: OutlinedButton(style: OutlinedButton.styleFrom(foregroundColor: gMuted, side: const BorderSide(color: gLine), padding: const EdgeInsets.symmetric(vertical: 13)), onPressed: () => Navigator.pop(c, false), child: const Text('انصراف'))),
              const SizedBox(width: 10),
              Expanded(flex: 2, child: FilledButton(style: FilledButton.styleFrom(backgroundColor: gGold, foregroundColor: gBg, padding: const EdgeInsets.symmetric(vertical: 13)), onPressed: () => Navigator.pop(c, true), child: const Text('تأیید و شبیه‌سازی', style: TextStyle(fontWeight: FontWeight.w900)))),
            ]),
          ]),
        ),
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      hist.insert(0, <String, dynamic>{
        't': DateTime.now().millisecondsSinceEpoch,
        'from': fromSym,
        'fromNet': fromNet,
        'to': toSym,
        'toNet': toNet,
        'a': a,
        'out': out,
        'same': _sameNet,
      });
      if (hist.length > 15) hist = hist.sublist(0, 15);
      amt.clear();
      ack = false;
    });
    _saveHist();
    if (mounted) gToast(context, 'سواپ آموزشی ثبت شد؛ موجودی واقعی تغییر نکرد.');
  }

  Widget _sumRow(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Text(k, style: const TextStyle(color: gMuted, fontSize: 13)),
          const SizedBox(width: 10),
          Expanded(child: Text(v, textAlign: TextAlign.left, textDirection: TextDirection.ltr, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13))),
        ]),
      );

  // ------------------------------------------------------------ ساخت صفحه
  Widget _netChip(bool from) {
    final id = from ? fromNet : toNet;
    final n = kSwapNets[id]!;
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => _pickNet(from),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: n.color.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(20), border: Border.all(color: n.color.withValues(alpha: 0.6))),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: n.color, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Text('شبکه ${n.fa}', style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700)),
          const Icon(Icons.keyboard_arrow_down_rounded, color: gMuted, size: 18),
        ]),
      ),
    );
  }

  Widget _tokButton(bool from) {
    final sym = from ? fromSym : toSym;
    return InkWell(
      borderRadius: BorderRadius.circular(30),
      onTap: () => _pickToken(from),
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
        decoration: BoxDecoration(color: const Color(0xff12303f), borderRadius: BorderRadius.circular(30)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          _TokIcon(sym, size: 30),
          const SizedBox(width: 8),
          Text(kSwapToks[sym]!.label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
          const Icon(Icons.unfold_more_rounded, color: gMuted, size: 20),
        ]),
      ),
    );
  }

  Widget _sendCard() {
    final isCyr = fromSym == 'CYR';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(20), border: Border.all(color: gLine)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Text('ارسال', style: TextStyle(color: gMuted, fontWeight: FontWeight.w700)),
          const Spacer(),
          Text(isCyr ? 'موجودی: ${CyrMarket.num0(m.coins)}' : 'موجودی آموزشی: نامحدود', style: const TextStyle(color: gMuted, fontSize: 12.5)),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: TextField(
              controller: amt,
              onChanged: (_) => setState(() {}),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              textDirection: TextDirection.ltr,
              style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800),
              decoration: const InputDecoration(hintText: '0', hintStyle: TextStyle(color: gMuted, fontSize: 30), border: InputBorder.none, isDense: true),
            ),
          ),
          _tokButton(true),
        ]),
        const SizedBox(height: 6),
        Row(children: [
          Text(_fromUsd > 0 ? '≈ ${CyrMarket.usd(_fromUsd)}' : '≈ \$0', textDirection: TextDirection.ltr, style: const TextStyle(color: gMuted, fontSize: 12.5)),
          const Spacer(),
          _netChip(true),
        ]),
        if (isCyr) ...[
          const SizedBox(height: 10),
          Row(children: [
            for (final p in <double>[0.25, 0.5, 0.75, 1])
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(foregroundColor: gGold, side: const BorderSide(color: gLine), padding: const EdgeInsets.symmetric(vertical: 6), minimumSize: const Size(0, 34)),
                    onPressed: () => _setPct(p),
                    child: Text(p >= 1 ? 'MAX' : '${(p * 100).round()}٪', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                  ),
                ),
              ),
          ]),
        ],
      ]),
    );
  }

  Widget _receiveCard() {
    final out = _a > 0 && _price(toSym) > 0 && fromSym != toSym ? _out : 0.0;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(20), border: Border.all(color: gLine)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('دریافت', style: TextStyle(color: gMuted, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: Text(out > 0 ? _fmt(out) : '0', textDirection: TextDirection.ltr, style: TextStyle(color: out > 0 ? Colors.white : gMuted, fontSize: 30, fontWeight: FontWeight.w800))),
          _tokButton(false),
        ]),
        const SizedBox(height: 6),
        Row(children: [
          Text(out > 0 ? '≈ ${CyrMarket.usd(out * _price(toSym))}' : '≈ \$0', textDirection: TextDirection.ltr, style: const TextStyle(color: gMuted, fontSize: 12.5)),
          const Spacer(),
          _netChip(false),
        ]),
      ]),
    );
  }

  Widget _netNotice() {
    if (_sameNet) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: gTeal.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(16), border: Border.all(color: gTeal.withValues(alpha: 0.5))),
        child: Row(children: [
          const Icon(Icons.check_circle_rounded, color: gTeal, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text('هر دو طرف روی شبکه‌ی ${kSwapNets[fromNet]!.fa} است؛ سواپ مستقیم و سریع انجام می‌شود.', style: const TextStyle(color: Colors.white, fontSize: 12.5, height: 1.7))),
        ]),
      );
    }
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.orangeAccent.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.orangeAccent.withValues(alpha: 0.6))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.warning_amber_rounded, color: Colors.orangeAccent, size: 22),
          const SizedBox(width: 8),
          Expanded(child: Text('هشدار آموزشی: شبکه‌ها یکسان نیست (${kSwapNets[fromNet]!.fa} ← ${kSwapNets[toNet]!.fa})', style: const TextStyle(color: Colors.orangeAccent, fontWeight: FontWeight.w900, fontSize: 13))),
        ]),
        const SizedBox(height: 6),
        const Text(
          'سواپ عادی فقط بین دو ارز روی یک شبکه انجام می‌شود. برای رفتن به شبکه‌ی دیگر باید از «پل بین‌شبکه‌ای» (Bridge) استفاده کرد؛ کندتر است، کارمزد بیشتری دارد و اگر آدرس یا شبکه را اشتباه بزنی ممکن است دارایی برنگردد. بهتر است هر دو طرف را روی یک شبکه بگذاری.',
          style: TextStyle(color: Colors.white, fontSize: 12.5, height: 1.8),
        ),
        const SizedBox(height: 6),
        Row(children: [
          Checkbox(value: ack, activeColor: gGold, checkColor: gBg, onChanged: (v) => setState(() => ack = v == true)),
          const Expanded(child: Text('خطر را فهمیدم؛ فقط شبیه‌سازی آموزشی انجام شود', style: TextStyle(color: Colors.white, fontSize: 12.5))),
        ]),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _matchNets,
            icon: const Icon(Icons.auto_fix_high_rounded, color: gGold, size: 18),
            label: const Text('یکسان‌سازی خودکار شبکه', style: TextStyle(color: gGold, fontWeight: FontWeight.w800, fontSize: 12.5)),
          ),
        ),
      ]),
    );
  }

  /// اگر هر دو ارز یک شبکه‌ی مشترک دارند، هر دو را روی آن می‌گذارد.
  void _matchNets() {
    final a = kSwapToks[fromSym]!.nets;
    final b = kSwapToks[toSym]!.nets;
    final common = a.where(b.contains).toList();
    if (common.isEmpty) {
      gToast(context, 'این دو ارز شبکه‌ی مشترک ندارند؛ ارز دیگری را امتحان کن (مثلاً USDT).');
      return;
    }
    setState(() {
      fromNet = common.first;
      toNet = common.first;
      ack = false;
    });
  }

  Widget _detailRow(String k, Widget v, {VoidCallback? info}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          Text(k, style: const TextStyle(color: gMuted, fontSize: 13)),
          if (info != null)
            InkWell(onTap: info, child: const Padding(padding: EdgeInsets.symmetric(horizontal: 4), child: Icon(Icons.info_outline_rounded, color: gMuted, size: 16))),
          const Spacer(),
          v,
        ]),
      );

  TextStyle get _vs => const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13);

  Widget _details() {
    final pf = _price(fromSym), pt = _price(toSym);
    final valid = pf > 0 && pt > 0 && fromSym != toSym;
    final rate = valid ? pf / pt : 0.0;
    final imp = _impactPct;
    final impColor = imp < 1 ? gTeal : (imp < 3 ? Colors.orangeAccent : Colors.redAccent);
    final route = _sameNet
        ? '${kSwapToks[fromSym]!.label} ← ${kSwapToks[toSym]!.label} روی ${kSwapNets[fromNet]!.en}'
        : '${kSwapNets[fromNet]!.en} ← پل بین‌شبکه‌ای ← ${kSwapNets[toNet]!.en}';
    final time = _sameNet ? kSwapNets[fromNet]!.speed : '۵ تا ۳۰ دقیقه (پل)';
    final enough = _reserve >= _fees;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(20), border: Border.all(color: gLine)),
      child: Column(children: [
        _detailRow('نرخ', Text(valid ? '۱ ${kSwapToks[fromSym]!.label} = ${_fmt(rate)} ${kSwapToks[toSym]!.label}' : '—', textDirection: TextDirection.ltr, style: _vs)),
        _detailRow(
          'تأثیر قیمت',
          Text('${imp.toStringAsFixed(imp < 0.01 ? 4 : 2)}٪', textDirection: TextDirection.ltr, style: _vs.copyWith(color: impColor)),
          info: () => _explain('تأثیر قیمت (Price Impact)', 'هرچه مقدار سواپ نسبت به نقدینگی استخر بزرگ‌تر باشد، قیمت بدتر می‌شود. در این شبیه‌سازی از یک عمق آموزشی برای هر ارز استفاده شده است. سواپ‌های بزرگ را بهتر است خرد کنی.'),
        ),
        _detailRow(
          'حداقل دریافتی',
          Text(valid && _a > 0 ? '${_fmt(_minOut)} ${kSwapToks[toSym]!.label}' : '—', textDirection: TextDirection.ltr, style: _vs),
          info: () => _explain('حداقل دریافتی', 'اگر تا لحظه‌ی انجام، قیمت بیشتر از «لغزش مجاز» تغییر کند، تراکنش لغو می‌شود تا کمتر از این مقدار نگیری.'),
        ),
        const Divider(color: gLine, height: 18),
        _detailRow(
          'کمیسیون سواپ',
          Text('${_fmt(kSwapCommissionCyr)} CYR', textDirection: TextDirection.ltr, style: _vs),
          info: () => _explain('کمیسیون سواپ', 'کارمزد سرویس سواپ است. در سایروس توریست این مبلغ ثابت ${_fmt(kSwapCommissionCyr)} سکه CYR است و از رزرو CYR تو کم می‌شود، نه از مقداری که تبدیل می‌کنی.'),
        ),
        _detailRow(
          'گاز شبکه',
          Text('${_fmt(kSwapGasCyr)} CYR', textDirection: TextDirection.ltr, style: _vs),
          info: () => _explain('گاز شبکه (Gas)', 'در دنیای واقعی هر تراکنش به شبکه کارمزد می‌دهد (مثلاً در اتریوم با ETH). اینجا گاز هم مثل کمیسیون ثابت ${_fmt(kSwapGasCyr)} سکه CYR است و از رزرو CYR پرداخت می‌شود.'),
        ),
        _detailRow(
          'کل از رزرو CYR',
          Text('${_fmt(_fees)} CYR', textDirection: TextDirection.ltr, style: _vs.copyWith(color: enough ? gGold : Colors.redAccent)),
        ),
        _detailRow('رزرو CYR تو', Text(CyrMarket.num0(m.coins), textDirection: TextDirection.ltr, style: _vs)),
        const Divider(color: gLine, height: 18),
        _detailRow('مسیر', Flexible(child: Text(route, textAlign: TextAlign.left, textDirection: TextDirection.ltr, style: _vs.copyWith(fontSize: 12)))),
        _detailRow('زمان تقریبی', Text(time, style: _vs)),
        const SizedBox(height: 6),
        Row(children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: m.live ? gTeal : Colors.orangeAccent, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Expanded(child: Text(m.live ? 'قیمت زنده؛ تازه‌سازی بعدی تا $countdown ثانیه' : 'اتصال به قیمت زنده برقرار نیست؛ مقدار پیش‌فرض/قبلی استفاده می‌شود.', style: TextStyle(color: m.live ? gMuted : Colors.orangeAccent, fontSize: 12))),
          IconButton(visualDensity: VisualDensity.compact, onPressed: () { setState(() => countdown = 30); m.refresh(); }, icon: const Icon(Icons.refresh_rounded, color: gGold, size: 20)),
        ]),
      ]),
    );
  }

  Widget _advanced() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(20), border: Border.all(color: gLine)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        InkWell(
          onTap: () => setState(() => adv = !adv),
          child: Row(children: [
            const Icon(Icons.tune_rounded, color: gGold, size: 20),
            const SizedBox(width: 8),
            const Expanded(child: Text('تنظیمات پیشرفته', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900))),
            Icon(adv ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded, color: gMuted),
          ]),
        ),
        if (adv) ...[
          const SizedBox(height: 12),
          Row(children: [
            const Text('لغزش مجاز (Slippage)', style: TextStyle(color: gMuted, fontSize: 13)),
            InkWell(
              onTap: () => _explain('لغزش مجاز', 'قیمت بین ثبت و انجام تراکنش ممکن است عوض شود. لغزش مجاز بیشینه‌ی تغییر قابل‌قبول است. عدد خیلی کم باعث ناموفق شدن و عدد خیلی زیاد باعث ضرر بیشتر می‌شود. معمولاً ۰٫۵٪ تا ۱٪ مناسب است.'),
              child: const Padding(padding: EdgeInsets.symmetric(horizontal: 4), child: Icon(Icons.info_outline_rounded, color: gMuted, size: 16)),
            ),
          ]),
          const SizedBox(height: 6),
          Wrap(spacing: 8, children: [
            for (final s in <double>[0.1, 0.5, 1, 3])
              ChoiceChip(
                label: Text('${_fmt(s)}٪'),
                selected: slip == s,
                selectedColor: gGold,
                backgroundColor: gBg,
                labelStyle: TextStyle(color: slip == s ? gBg : Colors.white, fontWeight: FontWeight.w800),
                onSelected: (_) => setState(() => slip = s),
              ),
          ]),
          if (slip >= 3) const Padding(padding: EdgeInsets.only(top: 6), child: Text('لغزش بالا یعنی ممکن است قیمت بدتری بگیری.', style: TextStyle(color: Colors.orangeAccent, fontSize: 12))),
          const SizedBox(height: 12),
          const Text('مهلت تراکنش', style: TextStyle(color: gMuted, fontSize: 13)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, children: [
            for (final d in <int>[5, 10, 20, 30])
              ChoiceChip(
                label: Text('$d دقیقه'),
                selected: deadline == d,
                selectedColor: gGold,
                backgroundColor: gBg,
                labelStyle: TextStyle(color: deadline == d ? gBg : Colors.white, fontWeight: FontWeight.w800),
                onSelected: (_) => setState(() => deadline = d),
              ),
          ]),
        ],
      ]),
    );
  }

  Widget _history() {
    if (hist.isEmpty) return const SizedBox.shrink();
    String two(int v) => v.toString().padLeft(2, '0');
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(20), border: Border.all(color: gLine)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Expanded(child: Text('تاریخچه‌ی سواپ آموزشی', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900))),
          TextButton(
            onPressed: () {
              setState(() => hist = <Map<String, dynamic>>[]);
              _saveHist();
            },
            child: const Text('پاک کردن', style: TextStyle(color: gMuted)),
          ),
        ]),
        for (final h in hist.take(6))
          Builder(builder: (_) {
            final d = DateTime.fromMillisecondsSinceEpoch((h['t'] as num).toInt());
            final f = kSwapToks[h['from']]?.label ?? '${h['from']}';
            final t = kSwapToks[h['to']]?.label ?? '${h['to']}';
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: [
                Icon(h['same'] == true ? Icons.swap_horiz_rounded : Icons.warning_amber_rounded, color: h['same'] == true ? gTeal : Colors.orangeAccent, size: 20),
                const SizedBox(width: 8),
                Expanded(child: Text('${_fmt((h['a'] as num).toDouble())} $f ← ${_fmt((h['out'] as num).toDouble())} $t', textDirection: TextDirection.ltr, style: const TextStyle(color: Colors.white, fontSize: 12.5))),
                Text('${two(d.hour)}:${two(d.minute)}', style: const TextStyle(color: gMuted, fontSize: 12)),
              ]),
            );
          }),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final blocker = _blocker;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: gBg,
        appBar: AppBar(
          backgroundColor: gBg,
          foregroundColor: Colors.white,
          elevation: 0,
          title: const Text('سواپ', style: TextStyle(color: gGold, fontWeight: FontWeight.w900)),
          actions: [
            TextButton.icon(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CyrSwapGuidePage())),
              icon: const Icon(Icons.school_rounded, color: gGold, size: 20),
              label: const Text('آموزش سواپ', style: TextStyle(color: gGold, fontWeight: FontWeight.w800)),
            ),
          ],
        ),
        body: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 30),
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: gGold.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(14), border: Border.all(color: gGold.withValues(alpha: 0.35))),
                child: const Row(children: [
                  Icon(Icons.science_rounded, color: gGold, size: 20),
                  SizedBox(width: 8),
                  Expanded(child: Text('حالت آموزشی: قیمت‌ها زنده است ولی موجودی واقعی تغییر نمی‌کند. کمیسیون و گاز شبکه از رزرو CYR حساب می‌شود.', style: TextStyle(color: Colors.white, fontSize: 12.5, height: 1.7))),
                ]),
              ),
              const SizedBox(height: 12),
              _sendCard(),
              Center(
                child: Transform.translate(
                  offset: const Offset(0, 0),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: _flip,
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(color: const Color(0xff12303f), shape: BoxShape.circle, border: Border.all(color: gBg, width: 3)),
                        child: const Icon(Icons.swap_vert_rounded, color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ),
              _receiveCard(),
              const SizedBox(height: 12),
              _netNotice(),
              const SizedBox(height: 12),
              _details(),
              const SizedBox(height: 12),
              _advanced(),
              const SizedBox(height: 16),
              SizedBox(
                height: 52,
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: gGold, foregroundColor: gBg, disabledBackgroundColor: const Color(0xff12303f), disabledForegroundColor: gMuted, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                  onPressed: blocker == null ? _confirm : null,
                  child: Text(blocker ?? 'ادامه', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                ),
              ),
              const SizedBox(height: 16),
              _history(),
            ],
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// صفحه‌ی آموزش سواپ
// =============================================================================
class CyrSwapGuidePage extends StatefulWidget {
  const CyrSwapGuidePage({super.key});
  @override
  State<CyrSwapGuidePage> createState() => _CyrSwapGuidePageState();
}

class _Lesson {
  const _Lesson(this.icon, this.title, this.body);
  final IconData icon;
  final String title;
  final String body;
}

class _Q {
  const _Q(this.q, this.opts, this.right, this.why);
  final String q;
  final List<String> opts;
  final int right;
  final String why;
}

class _CyrSwapGuidePageState extends State<CyrSwapGuidePage> {
  static const List<_Lesson> lessons = <_Lesson>[
    _Lesson(Icons.swap_horiz_rounded, 'سواپ یعنی چه؟', 'سواپ یعنی تعویض مستقیم یک ارز دیجیتال با ارز دیگر، بدون خرید و فروش جداگانه. مثلاً بخشی از CYR را با گرام یا USDT عوض می‌کنی. در صرافی‌های غیرمتمرکز این کار با «استخر نقدینگی» انجام می‌شود، نه با سفارش‌گذاری.'),
    _Lesson(Icons.format_list_numbered_rounded, 'مراحل یک سواپ', '۱) ارز و شبکه‌ی مبدأ را انتخاب کن.\n۲) مقدار را بنویس یا با ۲۵٪، ۵۰٪، ۷۵٪ و MAX پر کن.\n۳) ارز و شبکه‌ی مقصد را انتخاب کن.\n۴) هشدار شبکه، نرخ، تأثیر قیمت و کارمزدها را بخوان.\n۵) در پنجره‌ی تأیید دوباره بررسی کن و تأیید بزن.'),
    _Lesson(Icons.hub_rounded, 'شبکه (Network) چیست؟', 'هر ارز روی یک یا چند بلاکچین زندگی می‌کند؛ مثل تون، اتریوم، ترون، بایننس اسمارت‌چین، سولانا، آربیتروم، پالیگان، بیت‌کوین و دوج‌کوین. ارز USDT روی چند شبکه وجود دارد و روی هر شبکه یک نسخه‌ی جداست؛ نسخه‌ی یک شبکه را نمی‌شود مستقیم روی شبکه‌ی دیگر خرج کرد.'),
    _Lesson(Icons.link_rounded, 'چرا شبکه‌ها باید یکسان باشند؟', 'سواپ عادی فقط بین دو ارز روی همان شبکه کار می‌کند. اگر دو طرف روی شبکه‌های متفاوت باشند باید از پل بین‌شبکه‌ای (Bridge) استفاده شود. پل کندتر و گران‌تر است و خطر بیشتری دارد؛ به همین دلیل اگر شبکه‌ها فرق کنند اینجا هشدار آموزشی می‌بینی. دکمه‌ی «یکسان‌سازی خودکار شبکه» در صورت وجود شبکه‌ی مشترک هر دو را یکی می‌کند.'),
    _Lesson(Icons.price_change_rounded, 'نرخ و قیمت زنده', 'نرخ یعنی هر واحد ارز مبدأ چند واحد ارز مقصد می‌دهد. قیمت از بازار زنده گرفته می‌شود و هر ۳۰ ثانیه تازه می‌شود. USDT را برابر ۱ دلار حساب می‌کنیم.'),
    _Lesson(Icons.trending_down_rounded, 'تأثیر قیمت (Price Impact)', 'هرچه مبلغ نسبت به نقدینگی استخر بزرگ‌تر باشد، قیمت بدتری می‌گیری. این عدد را قبل از تأیید ببین: زیر ۱٪ خوب، بین ۱ تا ۳٪ قابل‌توجه و بالای ۳٪ خطرناک است.'),
    _Lesson(Icons.shield_moon_rounded, 'لغزش مجاز (Slippage)', 'بین ثبت و انجام تراکنش قیمت تکان می‌خورد. لغزش مجاز بیشینه‌ی افت قابل‌قبول است و از آن «حداقل دریافتی» ساخته می‌شود. اگر قیمت بدتر شود، تراکنش لغو می‌شود. معمولاً ۰٫۵٪ تا ۱٪ مناسب است.'),
    _Lesson(Icons.local_gas_station_rounded, 'کمیسیون و گاز شبکه', 'کمیسیون هزینه‌ی سرویس سواپ و گاز هزینه‌ی ثبت تراکنش روی بلاکچین است. در سایروس توریست هر دو از رزرو CYR کم می‌شوند: ${_fee} سکه برای کمیسیون و ${_fee} سکه برای گاز. پس حتماً باید رزرو CYR داشته باشی، حتی وقتی ارز دیگری را سواپ می‌کنی.'),
    _Lesson(Icons.security_rounded, 'نکته‌های امنیتی', 'هیچ‌وقت عبارت بازیابی (Seed) را به کسی نده. شبکه و آدرس را دقیق بررسی کن. به لینک‌ها و ارزهای ناشناس اعتماد نکن. اول با مبلغ کم تمرین کن. این صفحه فقط آموزشی است و توصیه‌ی مالی نیست.'),
  ];

  static const String _fee = '۰٫۰۱';

  static const List<_Q> quiz = <_Q>[
    _Q('اگر ارز مبدأ روی شبکه‌ی TON و ارز مقصد روی شبکه‌ی Ethereum باشد، چه لازم است؟', ['هیچ‌چیز، سواپ عادی است', 'پل بین‌شبکه‌ای و دقت بیشتر', 'فقط صبر کردن'], 1, 'شبکه‌های متفاوت یعنی نیاز به پل (Bridge) که کندتر، گران‌تر و پرخطرتر است.'),
    _Q('کمیسیون و گاز شبکه در این سواپ از کجا کم می‌شود؟', ['از مقدار سواپ‌شده', 'از رزرو CYR', 'از کیف پول دوستان'], 1, 'هر دو مبلغ ثابت از رزرو CYR پرداخت می‌شود.'),
    _Q('تأثیر قیمت ۵٪ یعنی چه؟', ['قیمت خیلی بدتر از بازار می‌گیری', 'کارمزد ۵٪ می‌دهی', 'سواپ لغو می‌شود'], 0, 'مبلغ نسبت به نقدینگی بزرگ است و نرخ بدی می‌گیری؛ بهتر است مبلغ را کم یا خرد کنی.'),
  ];

  final Map<int, int> picked = <int, int>{};

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: gBg,
        appBar: AppBar(backgroundColor: gBg, foregroundColor: Colors.white, elevation: 0, title: const Text('آموزش سواپ', style: TextStyle(color: gGold, fontWeight: FontWeight.w900))),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 30),
          children: [
            for (final l in lessons)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(18), border: Border.all(color: gLine)),
                child: Theme(
                  data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    iconColor: gGold,
                    collapsedIconColor: gMuted,
                    leading: Icon(l.icon, color: gGold),
                    title: Text(l.title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15)),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                    expandedCrossAxisAlignment: CrossAxisAlignment.start,
                    children: [Text(l.body, style: const TextStyle(color: Colors.white, height: 1.9, fontSize: 13.5))],
                  ),
                ),
              ),
            const SizedBox(height: 8),
            const Text('آزمون کوتاه', style: TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 17)),
            const SizedBox(height: 8),
            for (var i = 0; i < quiz.length; i++) _quizCard(i),
          ],
        ),
      ),
    );
  }

  Widget _quizCard(int i) {
    final q = quiz[i];
    final sel = picked[i];
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(18), border: Border.all(color: gLine)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${i + 1}. ${q.q}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, height: 1.7)),
        const SizedBox(height: 8),
        for (var j = 0; j < q.opts.length; j++)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: sel == null ? () => setState(() => picked[i] = j) : null,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: sel == null ? gBg : (j == q.right ? gTeal.withValues(alpha: 0.18) : (j == sel ? Colors.redAccent.withValues(alpha: 0.18) : gBg)),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: sel == null ? gLine : (j == q.right ? gTeal : (j == sel ? Colors.redAccent : gLine))),
                ),
                child: Text(q.opts[j], style: const TextStyle(color: Colors.white, fontSize: 13.5)),
              ),
            ),
          ),
        if (sel != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('${sel == q.right ? 'درست گفتی! ' : 'نه دقیقاً. '}${q.why}', style: TextStyle(color: sel == q.right ? gTeal : Colors.orangeAccent, fontSize: 12.5, height: 1.7)),
          ),
      ]),
    );
  }
}
