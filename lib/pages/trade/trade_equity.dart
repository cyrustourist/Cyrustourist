import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../groups/group_ui.dart';
import 'trade_models.dart';
import 'trade_texts.dart';
import 'trade_theme.dart';

const Color _up = Color(0xff29e0ad);
const Color _down = Color(0xffff5b6e);

enum _Kind { all, manual, scalp, bot }

/// کارت آمار و «منحنی سرمایه» از معامله‌های بسته‌شده (سود/زیان تجمعی به ترتیب زمان).
/// فیلتر: همه، ترید عادی، اسکلپ، همیار. آمار: درصد برد، میانگین سود و ضرر، ضریب سود، بهترین و بدترین، افت سرمایه.
class TradeEquityCard extends StatefulWidget {
  const TradeEquityCard({super.key, required this.history});

  /// تاریخچه به ترتیب جدید به قدیم (همان خروجی سرور)
  final List<TradePos> history;

  @override
  State<TradeEquityCard> createState() => _TradeEquityCardState();
}

class _TradeEquityCardState extends State<TradeEquityCard> {
  _Kind _kind = _Kind.all;

  static bool _closed(TradePos h) => h.reason == 'sl' || h.reason == 'tp' || h.reason == 'manual' || h.reason == 'liq' || h.reason == 'time';

  bool _match(TradePos h) {
    switch (_kind) {
      case _Kind.all:
        return true;
      case _Kind.manual:
        return !h.isScalp;
      case _Kind.scalp:
        return h.isScalp && !h.isBot;
      case _Kind.bot:
        return h.isBot;
    }
  }

  @override
  Widget build(BuildContext context) {
    final fa = TT.fa;
    final every = <TradePos>[for (final h in widget.history.reversed) if (_closed(h)) h];
    if (every.isEmpty) return const SizedBox.shrink();
    final done = <TradePos>[for (final h in every) if (_match(h)) h];

    final curve = <double>[0];
    var wins = 0, losses = 0;
    var sumWin = 0.0, sumLoss = 0.0;
    TradePos? bestT, worstT;
    var best = -double.infinity, worst = double.infinity;
    var streak = 0, maxWinStreak = 0, maxLossStreak = 0;
    var peak = 0.0, maxDd = 0.0;
    for (final h in done) {
      final net = h.pnl - h.feeOpen;
      curve.add(curve.last + net);
      if (net > 0) {
        wins++;
        sumWin += net;
        streak = streak > 0 ? streak + 1 : 1;
        maxWinStreak = math.max(maxWinStreak, streak);
      } else {
        losses++;
        sumLoss += net;
        streak = streak < 0 ? streak - 1 : -1;
        maxLossStreak = math.max(maxLossStreak, -streak);
      }
      if (net > best) {
        best = net;
        bestT = h;
      }
      if (net < worst) {
        worst = net;
        worstT = h;
      }
      if (curve.last > peak) peak = curve.last;
      maxDd = math.max(maxDd, peak - curve.last);
    }
    final total = curve.last;
    final col = total >= 0 ? _up : _down;
    final n = done.length;
    final avgWin = wins > 0 ? sumWin / wins : 0.0;
    final avgLoss = losses > 0 ? sumLoss / losses : 0.0;
    final pf = sumLoss < 0 ? sumWin / -sumLoss : null;
    final expect = n > 0 ? total / n : 0.0;

    String sgn(double v, [int d = 1]) => '${v > 0 ? '+' : ''}${fmtNum(v, d)}';
    String tag(TradePos? t) => t == null ? '' : ' (${t.sym == 'TON' ? 'GRAM' : t.sym})';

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
            Text('${sgn(total)} CYR', style: TextStyle(color: col, fontWeight: FontWeight.w900)),
          ]),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 6, children: [
            tradeChip(fa ? 'همه' : 'All', _kind == _Kind.all, () => setState(() => _kind = _Kind.all)),
            tradeChip(fa ? 'ترید عادی' : 'Normal', _kind == _Kind.manual, () => setState(() => _kind = _Kind.manual)),
            tradeChip(fa ? 'اسکلپ' : 'Scalp', _kind == _Kind.scalp, () => setState(() => _kind = _Kind.scalp)),
            tradeChip(fa ? 'همیار' : 'Helper', _kind == _Kind.bot, () => setState(() => _kind = _Kind.bot)),
          ]),
          const SizedBox(height: 8),
          if (n == 0)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(child: Text(fa ? 'برای این بخش هنوز معامله‌ی بسته‌شده‌ای نیست.' : 'No closed trades in this group yet.', style: const TextStyle(color: gMuted, fontSize: 12.5))),
            )
          else ...[
            SizedBox(
              height: 90,
              width: double.infinity,
              child: RepaintBoundary(child: CustomPaint(painter: _EquityPainter(curve, col))),
            ),
            const SizedBox(height: 8),
            Wrap(spacing: 14, runSpacing: 4, children: [
              _kv(TT.t('scalp_count'), '$n'),
              _kv(TT.t('scalp_winrate'), '${(wins / n * 100).toStringAsFixed(0)}%'),
              _kv(TT.t('wins'), '$wins'),
              _kv(TT.t('losses'), '$losses'),
              _kv(fa ? 'میانگین سود' : 'Avg win', wins > 0 ? sgn(avgWin) : '—', color: _up),
              _kv(fa ? 'میانگین ضرر' : 'Avg loss', losses > 0 ? fmtNum(avgLoss, 1) : '—', color: _down),
              _kv(fa ? 'ضریب سود' : 'Profit factor', pf == null ? (wins > 0 ? '∞' : '—') : pf.toStringAsFixed(2)),
              _kv(fa ? 'میانگین هر معامله' : 'Per trade', sgn(expect), color: expect >= 0 ? _up : _down),
              _kv(TT.t('best'), '${best.isFinite ? sgn(best) : '—'}${tag(bestT)}'),
              _kv(TT.t('worst'), '${worst.isFinite ? fmtNum(worst, 1) : '—'}${tag(worstT)}'),
              _kv(fa ? 'بیشترین افت سرمایه' : 'Max drawdown', maxDd > 0 ? '-${fmtNum(maxDd, 1)}' : '0', color: maxDd > 0 ? _down : null),
              _kv(fa ? 'بیشترین برد پشت‌هم' : 'Win streak', '$maxWinStreak'),
              _kv(fa ? 'بیشترین باخت پشت‌هم' : 'Loss streak', '$maxLossStreak'),
            ]),
            if (widget.history.length >= 50)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(fa ? 'آمار از روی ۵۰ معامله‌ی آخر محاسبه شده است.' : 'Stats are based on the last 50 trades.', style: const TextStyle(color: gMuted, fontSize: 11)),
              ),
          ],
        ],
      ),
    );
  }

  Widget _kv(String k, String v, {Color? color}) => RichText(
        text: TextSpan(children: [
          TextSpan(text: '$k: ', style: const TextStyle(color: gMuted, fontSize: 12)),
          TextSpan(text: v, style: TextStyle(color: color ?? Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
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
