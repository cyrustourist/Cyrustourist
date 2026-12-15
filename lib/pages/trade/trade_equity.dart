import 'package:flutter/material.dart';

import '../groups/group_ui.dart';
import 'trade_models.dart';
import 'trade_texts.dart';

const Color _up = Color(0xff29e0ad);
const Color _down = Color(0xffff5b6e);

/// کارت آمار و «منحنی سرمایه» از معامله‌های بسته‌شده (سود/زیان تجمعی به ترتیب زمان).
class TradeEquityCard extends StatelessWidget {
  const TradeEquityCard({super.key, required this.history});

  /// تاریخچه به ترتیب جدید به قدیم (همان خروجی سرور)
  final List<TradePos> history;

  @override
  Widget build(BuildContext context) {
    final done = <TradePos>[
      for (final h in history.reversed)
        if (h.reason == 'sl' || h.reason == 'tp' || h.reason == 'manual' || h.reason == 'liq' || h.reason == 'time') h,
    ];
    if (done.isEmpty) return const SizedBox.shrink();
    final curve = <double>[0];
    var wins = 0;
    var best = -double.infinity, worst = double.infinity;
    for (final h in done) {
      final net = h.pnl - h.feeOpen;
      curve.add(curve.last + net);
      if (net > 0) wins++;
      if (net > best) best = net;
      if (net < worst) worst = net;
    }
    final total = curve.last;
    final col = total >= 0 ? _up : _down;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(16), border: Border.all(color: gLine)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Text(TT.t('equity_title'), style: const TextStyle(color: gGold, fontWeight: FontWeight.w900)),
            const Spacer(),
            Text('${total >= 0 ? '+' : ''}${fmtNum(total, 1)} CYR', style: TextStyle(color: col, fontWeight: FontWeight.w900)),
          ]),
          const SizedBox(height: 8),
          SizedBox(
            height: 90,
            width: double.infinity,
            child: RepaintBoundary(child: CustomPaint(painter: _EquityPainter(curve, col))),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 14, runSpacing: 4, children: [
            _kv(TT.t('scalp_count'), '${done.length}'),
            _kv(TT.t('scalp_winrate'), '${(wins / done.length * 100).toStringAsFixed(0)}%'),
            _kv(TT.t('wins'), '$wins'),
            _kv(TT.t('losses'), '${done.length - wins}'),
            _kv(TT.t('best'), '+${fmtNum(best, 1)}'),
            _kv(TT.t('worst'), fmtNum(worst, 1)),
          ]),
        ],
      ),
    );
  }

  Widget _kv(String k, String v) => RichText(
        text: TextSpan(children: [
          TextSpan(text: '$k: ', style: const TextStyle(color: gMuted, fontSize: 12)),
          TextSpan(text: v, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
        ]),
      );
}

class _EquityPainter extends CustomPainter {
  _EquityPainter(this.v, this.color);
  final List<double> v;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (v.length < 2) return;
    var lo = v.first, hi = v.first;
    for (final x in v) {
      if (x < lo) lo = x;
      if (x > hi) hi = x;
    }
    if (lo > 0) lo = 0;
    if (hi < 0) hi = 0;
    if (hi - lo < 1e-9) hi = lo + 1;
    final pad = (hi - lo) * 0.08;
    lo -= pad;
    hi += pad;
    double y(double x) => size.height - (x - lo) / (hi - lo) * size.height;
    final dx = size.width / (v.length - 1);
    canvas.drawLine(Offset(0, y(0)), Offset(size.width, y(0)), Paint()..color = gLine..strokeWidth = 0.8);
    final line = Path()..moveTo(0, y(v[0]));
    for (var i = 1; i < v.length; i++) {
      line.lineTo(dx * i, y(v[i]));
    }
    final fill = Path.from(line)
      ..lineTo(size.width, y(0))
      ..lineTo(0, y(0))
      ..close();
    canvas.drawPath(fill, Paint()..color = color.withValues(alpha: 0.14));
    canvas.drawPath(line, Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 1.8..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(covariant _EquityPainter o) => o.v != v || o.color != color;
}
