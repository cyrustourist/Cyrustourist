import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../groups/group_ui.dart';
import 'cyr_market.dart';
import 'cyr_widgets.dart';

class _Seg {
  const _Seg(this.label, this.value, this.color);
  final String label;
  final double value;
  final Color color;
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.segs);
  final List<_Seg> segs;

  @override
  void paint(Canvas canvas, Size size) {
    final total = segs.fold<double>(0, (a, s) => a + s.value);
    final stroke = size.width * 0.2;
    final rect = Rect.fromCircle(center: size.center(Offset.zero), radius: (size.width - stroke) / 2);
    final bg = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = gLine;
    canvas.drawArc(rect, 0, math.pi * 2, false, bg);
    if (total <= 0) return;
    var a = -math.pi / 2;
    for (final s in segs) {
      if (s.value <= 0) continue;
      final sweep = s.value / total * math.pi * 2;
      final p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = s.color;
      canvas.drawArc(rect, a, sweep, false, p);
      a += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) => true;
}

/// اطلاعات سکه‌ی CYR: عرضه، در گردش، سوخته، دست کاربران، استیک، استخر نقدینگی و نمودارها.
class CyrCoinInfoPage extends StatefulWidget {
  const CyrCoinInfoPage({super.key});
  @override
  State<CyrCoinInfoPage> createState() => _CyrCoinInfoPageState();
}

class _CyrCoinInfoPageState extends State<CyrCoinInfoPage> {
  final CyrMarket m = CyrMarket.instance;

  @override
  void initState() {
    super.initState();
    m.addListener(_u);
    m.start();
    m.refreshInfo();
  }

  void _u() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    m.removeListener(_u);
    m.stop();
    super.dispose();
  }

  double _d(String k, [double def = 0]) => ((m.info?[k] as num?)?.toDouble()) ?? def;

  Widget _section(String title, Widget child) {
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(22), border: Border.all(color: gLine, width: 1.4)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 16)),
        const SizedBox(height: 12),
        child,
      ]),
    );
  }

  Widget _kv(String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(children: [
        Expanded(child: Text(k, style: const TextStyle(color: gMuted, fontSize: 13))),
        Text(v, textDirection: TextDirection.ltr, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13.5)),
      ]),
    );
  }

  Widget _bar(String label, double part, double whole, Color c, String right) {
    final f = whole <= 0 ? 0.0 : (part / whole).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 13))),
          Text(right, textDirection: TextDirection.ltr, style: const TextStyle(color: gMuted, fontSize: 12.5)),
        ]),
        const SizedBox(height: 5),
        ClipRRect(borderRadius: BorderRadius.circular(6), child: LinearProgressIndicator(value: f, minHeight: 8, backgroundColor: gBg, color: c)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final has = m.info != null;
    final supply = _d('supply', 1000000000);
    final holders = _d('holders'), staked = _d('staked'), pool = _d('pool'), burned = _d('burned');
    final treasury = has ? _d('treasury') : supply;
    final circ = _d('circulating');
    final segs = <_Seg>[
      _Seg('در دست کاربران', holders, gTeal),
      _Seg('استیک‌شده', staked, gGold),
      _Seg('استخر نقدینگی', pool, const Color(0xff4da3ff)),
      _Seg('سوزانده‌شده', burned, const Color(0xffff6b4a)),
      _Seg('ذخیره و خزانه', treasury, const Color(0xff9a7b4f)),
    ];
    final st = (m.info?['stake'] as Map?) ?? const <String, dynamic>{};
    final rate = ((st['rate_bp'] as num?) ?? 0) / 100;
    final days = (st['days'] as num?)?.toInt() ?? 0;
    final cap = ((st['pool_cap'] as num?) ?? 0).toDouble();
    final committed = ((st['reward_committed'] as num?) ?? 0).toDouble();
    final tx = (m.info?['tx24h'] as Map?) ?? const <String, dynamic>{};
    return Directionality(
      textDirection: gDir,
      child: Scaffold(
        backgroundColor: gBg,
        appBar: AppBar(backgroundColor: gBg, elevation: 0, centerTitle: true, iconTheme: const IconThemeData(color: gGold), title: const Text('اطلاعات سکه', style: TextStyle(color: gGold, fontWeight: FontWeight.w900))),
        body: RefreshIndicator(
          color: gGold,
          onRefresh: () async {
            await m.refresh();
            await m.refreshInfo();
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 30),
            children: [
              Row(children: [
                const CyrCoin(size: 64),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('سکه‌ی سایروس توریست', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17)),
                    const Text('CYR', style: TextStyle(color: gMuted)),
                    const SizedBox(height: 4),
                    Text(CyrMarket.usd(m.cyrUsd), textDirection: TextDirection.ltr, style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 22)),
                    Text('هر سکه ≈ ${CyrMarket.toman(m.cyrTomanEach)}', style: const TextStyle(color: gMuted, fontSize: 12.5)),
                  ]),
                ),
              ]),
              if (!has)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text('آمار زنده هنوز از سرور نیامده؛ فعلاً فقط عرضه کل نمایش داده می‌شود.', style: TextStyle(color: Colors.orangeAccent, fontSize: 12.5)),
                ),
              _section(
                'توزیع سکه‌ها',
                Column(children: [
                  SizedBox(
                    width: 200,
                    height: 200,
                    child: Stack(alignment: Alignment.center, children: [
                      CustomPaint(size: const Size(200, 200), painter: _DonutPainter(segs)),
                      Column(mainAxisSize: MainAxisSize.min, children: [
                        const Text('عرضه کل', style: TextStyle(color: gMuted, fontSize: 12)),
                        Text(CyrMarket.num0(supply), textDirection: TextDirection.ltr, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
                      ]),
                    ]),
                  ),
                  const SizedBox(height: 12),
                  for (final s in segs)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(children: [
                        Container(width: 12, height: 12, decoration: BoxDecoration(color: s.color, borderRadius: BorderRadius.circular(3))),
                        const SizedBox(width: 10),
                        Expanded(child: Text(s.label, style: const TextStyle(color: Colors.white, fontSize: 13.5))),
                        Text('${CyrMarket.num0(s.value)}  (${supply <= 0 ? 0 : (s.value / supply * 100).toStringAsFixed(s.value / supply * 100 < 1 && s.value > 0 ? 3 : 1)}%)', textDirection: TextDirection.ltr, style: const TextStyle(color: gMuted, fontSize: 12.5)),
                      ]),
                    ),
                ]),
              ),
              _section(
                'نمودارهای پیشرفته',
                Column(children: [
                  _bar('سکه‌ی در گردش از کل عرضه', circ, supply, gTeal, '${CyrMarket.num0(circ)} / ${CyrMarket.num0(supply)}'),
                  _bar('استیک‌شده از سکه‌ی در گردش', staked, circ, gGold, '${CyrMarket.num0(staked)}'),
                  _bar('استخر پاداش استیک (تعهد شده)', committed, cap, const Color(0xffb07cff), '${CyrMarket.num0(committed)} / ${CyrMarket.num0(cap)}'),
                  _bar('سوزانده‌شده از کل عرضه', burned, supply, const Color(0xffff6b4a), '${CyrMarket.num0(burned)}'),
                  _bar('استخر نقدینگی از کل عرضه', pool, supply, const Color(0xff4da3ff), '${CyrMarket.num0(pool)}'),
                ]),
              ),
              _section(
                'مشخصات سکه',
                Column(children: [
                  _kv('عرضه کل', '${CyrMarket.num0(supply)} CYR'),
                  _kv('حداکثر عرضه', '${CyrMarket.num0(_d('max_supply', supply))} CYR'),
                  _kv('در گردش', has ? '${CyrMarket.num0(circ)} CYR' : '—'),
                  _kv('در دست کاربران', has ? '${CyrMarket.num0(holders)} CYR  (${CyrMarket.num0(_d('holders_n'))} نفر)' : '—'),
                  _kv('استیک‌شده', has ? '${CyrMarket.num0(staked)} CYR  (${CyrMarket.num0(_d('staked_n'))} موقعیت)' : '—'),
                  _kv('استخر نقدینگی', has ? '${CyrMarket.num0(pool)} CYR' : '—'),
                  _kv('توکن‌سوزی تاکنون', has ? '${CyrMarket.num0(burned)} CYR' : '—'),
                  _kv('نرخ توکن‌سوزی هر انتقال', '0.01%'),
                  _kv('ارزش بازار (محاسبه‌ای)', has ? CyrMarket.usd(_d('market_cap_usd')) : '—'),
                  _kv('ارزش کامل (کل عرضه)', CyrMarket.usd(supply * m.cyrUsd)),
                  _kv('قیمت مرجع هر سکه', CyrMarket.usd(m.cyrUsd)),
                  _kv('سود استیک', has && rate > 0 ? '$rate% در $days روز' : '—'),
                  _kv('انتقال ۲۴ ساعت گذشته', has ? '${CyrMarket.num0(((tx['count'] as num?) ?? 0))} بار · ${CyrMarket.num0(((tx['volume'] as num?) ?? 0))} CYR' : '—'),
                ]),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
