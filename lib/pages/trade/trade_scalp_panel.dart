import 'dart:async';

import 'package:flutter/material.dart';

import '../groups/group_ui.dart';
import 'trade_api.dart';
import 'trade_draft.dart';
import 'trade_hold_picker.dart';
import 'trade_models.dart';
import 'trade_texts.dart';
import 'trade_theme.dart';

const Color _red = Color(0xffff5b6e);
const double _fee = 0.0005;

String _mmss(int ms) {
  final s = (ms / 1000).floor().clamp(0, 359999).toInt();
  final m = s ~/ 60, r = s % 60;
  return '${m < 10 ? '0$m' : '$m'}:${r < 10 ? '0$r' : '$r'}';
}

/// اسکلپ آموزشی: ورود با یک لمس، حد ضرر و حد سود خودکار بر اساس درصد کوچک؛ برای تایم‌فریم ۱ و ۵ دقیقه.
/// زمان‌سنج هر معامله، آمار (تعداد، درصد برد، میانگین مدت، سود خالص) و دکمه‌ی «بستن سریع».
class TradeScalpPanel extends StatefulWidget {
  const TradeScalpPanel({
    super.key,
    required this.sym,
    required this.price,
    required this.feedOk,
    required this.balance,
    required this.positions,
    required this.marks,
    required this.history,
    required this.dailyNet,
    required this.dailyCap,
    required this.onChanged,
    required this.onClose,
    required this.onCloseAll,
    required this.draft,
    this.gate,
  });

  /// بررسی شناسه تأییدشده و ۱۰۰۰ سکه؛ فقط هنگام ثبت سفارش صدا زده می‌شود.
  final Future<bool> Function()? gate;

  final String sym;
  final double? price;
  final bool feedOk;
  final double? balance;
  final List<TradePos> positions;
  final Map<String, double> marks;
  final List<TradePos> history;
  final double dailyNet, dailyCap;
  final VoidCallback onChanged;
  final Future<void> Function(TradePos) onClose;
  final Future<void> Function(List<TradePos>) onCloseAll;

  /// خط سفید «اوردر» روی نمودار و مدت معامله از همین پیش‌نویس می‌آید
  final TradeDraft draft;

  @override
  State<TradeScalpPanel> createState() => TradeScalpPanelState();
}

class TradeScalpPanelState extends State<TradeScalpPanel> {
  int _lev = 10;
  int _margin = 500;
  double _slPct = 0.3;
  double _rr = 1.5;
  bool _busy = false;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    widget.draft.lev = _lev;
    widget.draft.margin = _margin.toDouble();
    // زمان‌سنج: هر ثانیه فقط همین پنل دوباره ساخته می‌شود
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && widget.positions.any((p) => p.isScalp && !p.isPending)) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  double get _risk {
    final notional = _margin * _lev;
    return notional * _slPct / 100 + (notional * _fee).ceil() + notional * _fee;
  }

  /// ورود با لمس (دستی)
  Future<void> _go(String side) async {
    final live = widget.price;
    if (live == null) return;
    final isLong = side == 'long';
    final lim = widget.draft.limitEntry;
    var p = live;
    if (widget.draft.limitOn && lim == null) {
      gToast(context, TT.err('limit_req'));
      return;
    }
    if (lim != null) {
      // اوردر: ورود در قیمت خط سفید (خرید پایین‌تر، فروش بالاتر از قیمت فعلی)
      if (isLong ? lim >= live : lim <= live) {
        gToast(context, TT.err('limit_side'));
        return;
      }
      p = lim;
    }
    var sl = isLong ? p * (1 - _slPct / 100) : p * (1 + _slPct / 100);
    var tp = isLong ? p * (1 + _slPct * _rr / 100) : p * (1 - _slPct * _rr / 100);
    // خط‌های حد ضرر/حد سود که روی نمودار گذاشته شده‌اند، جایگزین درصدهای خودکار می‌شوند
    final d = widget.draft;
    final usedLines = d.hasLines;
    if (usedLines) {
      if (d.side != side) {
        gToast(context, TT.err('line_side'));
        return;
      }
      d.lev = _lev;
      final bad = d.checkLines(side, p);
      if (bad != null) {
        gToast(context, TT.err(bad));
        return;
      }
      if (d.sl != null) {
        sl = d.sl!;
        if (d.tp == null) tp = isLong ? p + (p - sl) * _rr : p - (sl - p) * _rr;
      }
      if (d.tp != null) tp = d.tp!;
    }
    final ok = await _open(side, sl, tp, 's', limit: lim);
    if (ok && usedLines && mounted) {
      d.sl = null;
      d.tp = null;
      d.setLocked(false);
    }
  }

  /// ورود با پیشنهاد همیار (حد ضرر و سود از تحلیل می‌آید؛ اهرم و مبلغ از همین پنل)
  Future<void> openBot(String side, double sl, double tp) async {
    await _open(side, sl, tp, 'b');
  }

  Future<bool> _open(String side, double sl, double tp, String prefix, {double? limit}) async {
    final p = widget.price;
    if (p == null || _busy || !widget.feedOk) return false;
    final g = widget.gate;
    if (g != null && !await g()) return false;
    if (!mounted) return false;
    final bal = widget.balance;
    if (bal != null && _margin > bal) {
      gToast(context, TT.err('no_coins'));
      return false;
    }
    setState(() => _busy = true);
    final r = await TradeApi.post('/api/trade/open', <String, dynamic>{
      'sym': widget.sym,
      'side': side,
      'lev': _lev,
      'margin': _margin,
      'sl': sl,
      'tp': tp,
      'type': limit == null ? 'market' : 'limit',
      if (limit != null) 'limit': limit,
      if (widget.draft.holdMin > 0) 'hold_min': widget.draft.holdMin,
      'client_id': TradeApi.newId(prefix),
    });
    if (!mounted) return false;
    setState(() => _busy = false);
    gToast(context, r.ok ? '✅ ${TT.t('placed')}' : TT.err(r.error));
    if (r.ok) {
      final pid = '${(r.data?['position'] as Map?)?['id'] ?? ''}';
      await TradeHold.save(pid, widget.draft.holdMin * 60000);
      if (limit != null) widget.draft.setLimit(null);
      widget.onChanged();
    }
    return r.ok;
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final open = <TradePos>[for (final p in widget.positions) if (p.isScalp && !p.isPending) p];
    final done = widget.history.where((h) => h.isScalp && (h.reason == 'sl' || h.reason == 'tp' || h.reason == 'manual' || h.reason == 'liq' || h.reason == 'time')).toList();
    final wins = done.where((h) => h.pnl > 0).length;
    final held = done.where((h) => h.heldMs > 0).toList();
    final avgMs = held.isEmpty ? 0 : (held.fold<int>(0, (a, h) => a + h.heldMs) / held.length).round();
    final net = done.fold<double>(0, (a, h) => a + h.pnl - h.feeOpen);
    final capLeft = widget.dailyCap > 0 ? (widget.dailyCap - widget.dailyNet).clamp(0.0, widget.dailyCap).toDouble() : null;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(18), border: Border.all(color: gGold.withValues(alpha: 0.5))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('⚡ ${TT.t('scalp_title')}', style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 15)),
          const SizedBox(height: 4),
          Text(TT.t('scalp_note'), style: const TextStyle(color: gMuted, fontSize: 11.5, height: 1.6)),
          const SizedBox(height: 10),
          Text(TT.t('lev'), style: const TextStyle(color: gMuted, fontSize: 12)),
          Wrap(spacing: 8, children: [for (final l in const <int>[4, 8, 10]) _chip('x$l', _lev == l, () { setState(() => _lev = l); widget.draft.setLev(l); })]),
          const SizedBox(height: 8),
          Text(TT.t('margin'), style: const TextStyle(color: gMuted, fontSize: 12)),
          Wrap(spacing: 8, children: [for (final m in const <int>[250, 500, 1000, 2000]) _chip('$m', _margin == m, () { setState(() => _margin = m); widget.draft.setMargin(m.toDouble()); })]),
          const SizedBox(height: 8),
          Text('${TT.t('scalp_sl')} %', style: const TextStyle(color: gMuted, fontSize: 12)),
          Wrap(spacing: 8, children: [for (final v in const <double>[0.15, 0.3, 0.5]) _chip('$v', _slPct == v, () => setState(() => _slPct = v))]),
          const SizedBox(height: 8),
          Text(TT.t('rr'), style: const TextStyle(color: gMuted, fontSize: 12)),
          Wrap(spacing: 8, children: [for (final v in const <double>[1, 1.5, 2]) _chip('1 : $v', _rr == v, () => setState(() => _rr = v))]),
          const SizedBox(height: 8),
          Text('${TT.t('scalp_risk')}: ${fmtNum(_risk, 0)} CYR', style: const TextStyle(color: gMuted, fontSize: 12.5)),
          if (capLeft != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('${TT.t('daily_cap_left')}: ${fmtNum(capLeft, 0)} / ${fmtNum(widget.dailyCap, 0)} CYR', style: const TextStyle(color: gMuted, fontSize: 12)),
            ),
          AnimatedBuilder(
            animation: widget.draft,
            builder: (context, _) {
              final lim = widget.draft.limitEntry;
              if (!widget.draft.limitOn || lim == null) return const SizedBox.shrink();
              return Container(
                margin: const EdgeInsets.only(top: 10),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(color: gBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.white54)),
                child: Row(children: [
                  const Text('⚪', style: TextStyle(fontSize: 14)),
                  const SizedBox(width: 8),
                  Expanded(child: Text('${TT.t('order_line')}: ${fmtPrice(lim)}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13))),
                  TextButton(onPressed: () => widget.draft.setLimit(null), child: Text(TT.t('order_clear'), style: const TextStyle(color: gGold, fontSize: 12))),
                ]),
              );
            },
          ),
          _linesBlock(),
          TradeHoldPicker(draft: widget.draft),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: _goBtn(TT.t('long'), gTeal, () => _go('long'))),
            const SizedBox(width: 10),
            Expanded(child: _goBtn(TT.t('short'), _red, () => _go('short'))),
          ]),
          if (done.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: gBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: gLine)),
              child: Column(children: [
                _stat(TT.t('scalp_count'), '${done.length}'),
                _stat(TT.t('scalp_winrate'), '${(wins / done.length * 100).toStringAsFixed(0)}%  ($wins/${done.length})'),
                _stat(TT.t('scalp_avg'), avgMs > 0 ? _mmss(avgMs) : '—'),
                _stat(TT.t('scalp_net'), '${net >= 0 ? '+' : ''}${fmtNum(net, 1)} CYR', color: net >= 0 ? gTeal : _red),
              ]),
            ),
          ],
          if (open.isNotEmpty) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(side: const BorderSide(color: gGold, width: 1.6), foregroundColor: gGold),
                onPressed: widget.feedOk ? () => widget.onCloseAll(open) : null,
                icon: const Icon(Icons.flash_on_rounded),
                label: Text('${TT.t('quick_close')} (${open.length})', style: const TextStyle(fontWeight: FontWeight.w900)),
              ),
            ),
          ],
          for (final p in open) _openRow(p, now),
        ],
      ),
    );
  }

  /// جهت خطوط + جدول زنده‌ی سود/زیان حد ضرر و حد سود (وقتی خط روی نمودار گذاشته شده)
  Widget _linesBlock() {
    return AnimatedBuilder(
      animation: widget.draft,
      builder: (context, _) {
        final d = widget.draft;
        if (!d.hasLines) return const SizedBox.shrink();
        d.margin = _margin.toDouble();
        d.lev = _lev;
        Widget row(String name, Color c, double price) {
          final r = d.resultAt(price);
          if (r == null) return const SizedBox.shrink();
          final good = r.net >= 0;
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              SizedBox(width: 34, child: Text(name, style: TextStyle(color: c, fontWeight: FontWeight.w900, fontSize: 13))),
              Expanded(child: Text('${fmtPrice(price)}  (${r.move >= 0 ? '+' : ''}${r.move.toStringAsFixed(2)}%)', style: const TextStyle(color: Colors.white, fontSize: 12.5))),
              Text('${good ? '+' : ''}${fmtNum(r.net, 0)}  (${r.pctOfMargin.toStringAsFixed(0)}%)', style: TextStyle(color: good ? gTeal : _red, fontWeight: FontWeight.w900, fontSize: 12.5)),
            ]),
          );
        }

        return Container(
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: gBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: d.locked ? gGold : gLine, width: d.locked ? 1.6 : 1)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(spacing: 8, children: [
                _chip(TT.t('long'), d.side == 'long', () => d.setSide('long')),
                _chip(TT.t('short'), d.side == 'short', () => d.setSide('short')),
              ]),
              const SizedBox(height: 6),
              Text(d.locked ? '✓ ${TT.t('table_final')}' : TT.t('table_live'), style: TextStyle(color: d.locked ? gGold : gMuted, fontSize: 12, fontWeight: FontWeight.w900)),
              const SizedBox(height: 4),
              if (d.sl != null) row('SL', _red, d.sl!),
              if (d.tp != null) row('TP', gTeal, d.tp!),
            ],
          ),
        );
      },
    );
  }

  Widget _stat(String k, String v, {Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(k, style: const TextStyle(color: gMuted, fontSize: 12)),
          Text(v, style: TextStyle(color: color ?? Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5)),
        ]),
      );

  Widget _openRow(TradePos p, int now) {
    final m = widget.marks[p.sym];
    final up = m == null ? null : p.upnl(m);
    final since = p.openTs > 0 ? now - p.openTs : 0;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: gBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: gLine)),
      child: Row(children: [
        Text(p.isLong ? 'LONG' : 'SHORT', style: TextStyle(color: p.isLong ? gTeal : _red, fontWeight: FontWeight.w900, fontSize: 12)),
        if (p.isBot) const Padding(padding: EdgeInsets.symmetric(horizontal: 4), child: Text('🤖', style: TextStyle(fontSize: 12))),
        const SizedBox(width: 6),
        Text('⏱ ${_mmss(since)}', style: const TextStyle(color: gMuted, fontSize: 12)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(up == null ? '—' : '${up >= 0 ? '+' : ''}${fmtNum(up, 1)}', style: TextStyle(color: (up ?? 0) >= 0 ? gTeal : _red, fontWeight: FontWeight.w900)),
        ),
        TextButton(onPressed: widget.feedOk ? () => widget.onClose(p) : null, child: Text(TT.t('close'), style: const TextStyle(color: gGold, fontWeight: FontWeight.w900))),
      ]),
    );
  }

  Widget _goBtn(String label, Color c, VoidCallback f) => SizedBox(
        height: 52,
        child: FilledButton(
          style: FilledButton.styleFrom(backgroundColor: c, foregroundColor: const Color(0xff04160f), disabledBackgroundColor: gLine),
          onPressed: widget.feedOk && !_busy ? f : null,
          child: _busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : Text(label, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
        ),
      );

  /// همان کلید زنده و خوانای بالای نمودار (رنگ پر وقتی انتخاب شده)
  Widget _chip(String label, bool on, VoidCallback f) => tradeChip(label, on, f);
}
