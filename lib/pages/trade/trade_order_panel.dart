import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../groups/group_ui.dart';
import 'trade_api.dart';
import 'trade_draft.dart';
import 'trade_hold_picker.dart';
import 'trade_models.dart';
import 'trade_texts.dart';
import 'trade_theme.dart';

const Color _red = Color(0xffff5b6e);
const double _fee = 0.0005;
const double _mmr = 0.005;
const double _minMargin = 250;

/// پنل ثبت سفارش آزمایشی (Long/Short، اهرم، حد ضرر اجباری، حد سود، سفارش بازار/حد).
/// همه‌ی اعتبارسنجی‌ها و محاسبه‌ی نهایی سمت سرور است؛ این پنل فقط پیش‌نمایش ریسک می‌دهد.
class TradeOrderPanel extends StatefulWidget {
  const TradeOrderPanel({
    super.key,
    required this.sym,
    required this.price,
    required this.feedOk,
    required this.advanced,
    required this.balance,
    required this.onPlaced,
    required this.draft,
    this.gate,
  });

  /// بررسی شناسه تأییدشده و ۱۰۰۰ سکه؛ فقط هنگام ثبت سفارش صدا زده می‌شود.
  final Future<bool> Function()? gate;
  final String sym;
  final double? price;
  final bool feedOk, advanced;
  final double? balance;
  final VoidCallback onPlaced;
  final TradeDraft draft;

  @override
  State<TradeOrderPanel> createState() => _TradeOrderPanelState();
}

class _TradeOrderPanelState extends State<TradeOrderPanel> {
  String _side = 'long';
  int _lev = 2;
  bool _spot = false; // اسپات: خرید بدون اهرم (lev=1)، فقط Long
  final TextEditingController _margin = TextEditingController(text: '1000');
  final TextEditingController _sl = TextEditingController();
  final TextEditingController _tp = TextEditingController();
  final TextEditingController _limit = TextEditingController();
  String? _cid;
  bool _busy = false;
  double _riskPct = 1; // درصدی از سرمایه که کاربر حاضر است در این معامله ریسک کند

  @override
  void initState() {
    super.initState();
    widget.draft.margin = double.tryParse(_margin.text) ?? 0;
    widget.draft.addListener(_sync);
  }

  /// نمودار (کشیدن خط) یا همیار چیزی را در پیش‌نویس عوض کرده؛ فیلدها را هماهنگ کن.
  void _sync() {
    if (!mounted) return;
    final d = widget.draft;
    if (_side != d.side) {
      _side = d.side;
      _cid = null;
    }
    _syncText(_sl, d.sl);
    _syncText(_tp, d.tp);
    _syncText(_limit, d.limitEntry);
    _cid = null;
    setState(() {});
  }

  bool _syncText(TextEditingController c, double? v) {
    final cur = double.tryParse(c.text);
    if (v == null) {
      if (cur == null) return false;
      c.text = '';
      _cid = null;
      return true;
    }
    if (cur != null && (cur - v).abs() < 1e-9) return false;
    c.text = fmtPrice(v).replaceAll(',', '');
    _cid = null;
    return true;
  }

  @override
  void dispose() {
    widget.draft.removeListener(_sync);
    _margin.dispose();
    _sl.dispose();
    _tp.dispose();
    _limit.dispose();
    super.dispose();
  }

  void _touch([VoidCallback? f]) {
    _cid = null; // پارامتر عوض شد؛ شناسه‌ی سفارش تازه
    setState(() => f?.call());
  }

  /// سفارش حدی = خط سفید «اوردر» روی نمودار (در حالت ساده و پیشرفته)
  bool get _isLimit => widget.draft.limitOn;

  double? get _entry => _isLimit ? (widget.draft.limitEntry ?? double.tryParse(_limit.text)) : widget.price;

  double _liq(double entry) => _side == 'long' ? entry * (1 - 1 / _lev + _mmr) : entry * (1 + 1 / _lev - _mmr);

  void _autoSl() {
    final p = _entry;
    if (p == null) return;
    final v = _side == 'long' ? p * 0.98 : p * 1.02;
    final c = widget.draft.clampSl(v);
    _sl.text = fmtPrice(c).replaceAll(',', '');
    _touch();
    widget.draft.setSl(c);
  }

  Future<void> _submit() async {
    final g = widget.gate;
    if (g != null && !await g()) return;
    if (!mounted) return;
    final margin = (double.tryParse(_margin.text) ?? 0).roundToDouble();
    // منبع اصلی خطوط خود پیش‌نویس (نمودار) است؛ اگر متن فیلد هماهنگ نشده بود هم ثبت از روی خط‌ها انجام می‌شود.
    final sl = widget.draft.sl ?? double.tryParse(_sl.text);
    final tp = widget.draft.tp ?? (_tp.text.trim().isEmpty ? null : double.tryParse(_tp.text));
    if (margin < _minMargin) {
      gToast(context, TT.err('min_margin'));
      return;
    }
    final bal0 = widget.balance;
    if (bal0 != null && margin > bal0) {
      gToast(context, TT.err('no_coins'));
      return;
    }
    if (sl == null) {
      gToast(context, TT.err('sl_required'));
      return;
    }
    final entry = _entry;
    if (entry == null) {
      // قیمت زنده هست؛ اگر نبودش مربوط به قیمت اوردر است، نه قطع داده
      gToast(context, _isLimit ? TT.err('limit_req') : TT.err('feed_down'));
      return;
    }
    final live = widget.price;
    if (_isLimit && live != null && (_side == 'long' ? entry >= live : entry <= live)) {
      gToast(context, TT.err('limit_side'));
      return;
    }
    if (sl > 0) {
      final lq = _liq(entry);
      final slOk = _side == 'long' ? (sl < entry && sl > lq) : (sl > entry && sl < lq);
      if (!slOk) {
        gToast(context, TT.err('sl_side'));
        return;
      }
    }
    if (tp != null && (_side == 'long' ? tp <= entry : tp >= entry)) {
      gToast(context, TT.err('tp_side'));
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: gDir,
        child: AlertDialog(
          backgroundColor: gPanel,
          title: Text(TT.t('confirm_title'), style: const TextStyle(color: gGold, fontWeight: FontWeight.w900)),
          content: Text(
            '${widget.sym} · ${_spot ? TT.t('spot_tag') : '${_side == 'long' ? TT.t('long') : TT.t('short')} · x$_lev'}\n'
            '${TT.t('margin')}: ${fmtNum(margin, 0)}\n'
            '${_isLimit ? '${TT.t('order_line')} · ' : ''}${TT.t('entry')}: ${fmtPrice(entry)}\n'
            '${TT.t('sl')}: ${fmtPrice(sl)}\n'
            '${tp == null ? '' : '${TT.t('tp')}: ${fmtPrice(tp)}\n'}'
            '${_spot ? '' : '${TT.t('liq')}: ${fmtPrice(_liq(entry))}'}'
            '${widget.draft.holdMin > 0 ? '\n${TT.t('hold')}: ${holdLabel(widget.draft.holdMin)}' : ''}',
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
    setState(() => _busy = true);
    _cid ??= TradeApi.newId();
    final r = await TradeApi.post('/api/trade/open', <String, dynamic>{
      'sym': widget.sym,
      'side': _side,
      'lev': _lev,
      'margin': margin,
      'sl': sl,
      'tp': tp,
      'type': _isLimit ? 'limit' : 'market',
      if (_isLimit) 'limit': entry,
      if (widget.draft.holdMin > 0) 'hold_min': widget.draft.holdMin,
      'client_id': _cid,
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (r.ok) {
      final pid = '${(r.data?['position'] as Map?)?['id'] ?? ''}';
      await TradeHold.save(pid, widget.draft.holdMin * 60000);
      _cid = null;
      widget.draft.clearLines();
      gToast(context, '✅ ${TT.t('placed')}');
      widget.onPlaced();
    } else {
      // خطای شبکه: شناسه می‌ماند تا تلاش دوباره سفارش را دوبار ثبت نکند
      if (!r.net) _cid = null;
      gToast(context, TT.err(r.error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final maxLev = widget.advanced ? 10 : 4;
    final levs = <int>[for (final l in const <int>[2, 4, 8, 10]) if (l <= maxLev) l];
    if (_spot) {
      _lev = 1;
      _side = 'long';
    } else if (!levs.contains(_lev)) {
      _lev = levs.last;
    }
    widget.draft.lev = _lev;
    final margin = double.tryParse(_margin.text) ?? 0;
    final entry = _entry;
    final sl = widget.draft.sl ?? double.tryParse(_sl.text);
    final canPlace = widget.feedOk && !_busy;

    Widget? preview;
    if (entry != null && entry > 0 && margin > 0) {
      final qty = margin * _lev / entry;
      final fee = margin * _lev * _fee;
      double? loss;
      double? pct;
      if (sl != null) {
        loss = (entry - sl).abs() * qty + fee + qty * sl * _fee;
        final bal = widget.balance;
        if (bal != null && bal > 0) pct = loss / bal * 100;
      }
      preview = Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: gBg, borderRadius: BorderRadius.circular(14), border: Border.all(color: gLine)),
        child: Column(
          children: [
            _kv(TT.t('entry'), fmtPrice(entry)),
            _kv(TT.t('qty'), qty.toStringAsFixed(qty < 1 ? 5 : 3)),
            if (!_spot) _kv(TT.t('liq'), fmtPrice(_liq(entry))),
            _kv(TT.t('fee'), fmtNum(fee, 2)),
            if (loss != null) _kv(TT.t('risk_sl'), '${fmtNum(loss, 2)}${pct == null ? '' : ' (${pct.toStringAsFixed(1)}%)'}', color: (pct ?? 0) > 5 ? _red : null),
            if ((pct ?? 0) > 5) Padding(padding: const EdgeInsets.only(top: 6), child: Text(TT.t('risk_high'), style: const TextStyle(color: _red, fontSize: 12))),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(18), border: Border.all(color: gLine)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(child: _modeBtn(false, TT.t('futures'))),
            const SizedBox(width: 10),
            Expanded(child: _modeBtn(true, '🪙 ${TT.t('spot')}')),
          ]),
          const SizedBox(height: 12),
          if (_spot)
            Text(TT.t('spot_note'), style: const TextStyle(color: gMuted, fontSize: 11.5, height: 1.7))
          else ...[
            Row(children: [
              Expanded(child: _sideBtn('long', TT.t('long'), gTeal)),
              const SizedBox(width: 10),
              Expanded(child: _sideBtn('short', TT.t('short'), _red)),
            ]),
            const SizedBox(height: 12),
            Text(TT.t('lev'), style: const TextStyle(color: gMuted, fontSize: 12)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, children: [for (final l in levs) _chip('x$l', _lev == l, () { _touch(() => _lev = l); widget.draft.setLev(l); })]),
            if (!widget.advanced) Padding(padding: const EdgeInsets.only(top: 4), child: Text(TT.t('lev_note'), style: const TextStyle(color: gMuted, fontSize: 11))),
          ],
          const SizedBox(height: 12),
          Text(TT.t('otype'), style: const TextStyle(color: gMuted, fontSize: 12)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, children: [
            _chip(_spot ? TT.t('spot_buy_now') : TT.t('market'), !_isLimit, () { _touch(); widget.draft.setLimit(null); }),
            _chip(_spot ? '⚪ ${TT.t('spot_buy_low')}' : '⚪ ${TT.t('order_line')} (${TT.t('limit')})', _isLimit, () {
              _touch();
              if (widget.price == null) {
                gToast(context, TT.err('feed_down'));
                return;
              }
              widget.draft.setLimit(widget.draft.clampLimit(widget.draft.defaultLimit()));
            }),
          ]),
          if (_isLimit) _field(_limit, _spot ? TT.t('spot_buy_price') : TT.t('limit_price'), onChanged: (v) {
            final x = double.tryParse(v);
            widget.draft.limitEntry = x;
          }),
          if (_isLimit) Padding(padding: const EdgeInsets.only(top: 4), child: Text(TT.t('order_hint'), style: const TextStyle(color: gMuted, fontSize: 11, height: 1.6))),
          if (_spot) ..._spotQuick(),
          _field(_margin, _spot ? TT.t('spot_amount') : '${TT.t('margin')} · ${TT.t('min_margin')} 250', onChanged: (v) => widget.draft.margin = double.tryParse(v) ?? 0),
          Wrap(spacing: 8, children: [for (final v in const <String>['250', '1000', '5000']) _chip(v, false, () { _margin.text = v; _touch(); widget.draft.setMargin(double.parse(v)); })]),
          _riskCalc(),
          _field(_sl, _spot ? TT.t('spot_stop') : TT.t('sl'), onChanged: (v) => widget.draft.sl = double.tryParse(v), suffix: TextButton(onPressed: _autoSl, child: Text(TT.t('sl2'), style: const TextStyle(color: gGold, fontSize: 12)))),
          _field(_tp, _spot ? TT.t('spot_target') : TT.t('tp'), onChanged: (v) => widget.draft.tp = double.tryParse(v)),
          TradeHoldPicker(draft: widget.draft),
          if (preview != null) preview,
          if (entry != null && entry > 0) _lineTable(),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: _side == 'long' ? gTeal : _red, foregroundColor: const Color(0xff04160f), disabledBackgroundColor: gLine),
              onPressed: canPlace ? _submit : null,
              child: _busy
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(widget.feedOk ? (_spot ? TT.t('spot_place') : TT.t('place')) : TT.t('feed_down'), style: const TextStyle(fontWeight: FontWeight.w900)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _modeBtn(bool spot, String label) {
    final on = _spot == spot;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () {
        if (_spot == spot) return;
        _touch(() {
          _spot = spot;
          _lev = spot ? 1 : 2;
          if (spot) _side = 'long';
        });
        if (spot) widget.draft.setSide('long');
        widget.draft.setLev(_lev);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? gGold.withValues(alpha: 0.16) : gBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: on ? gGold : gLine, width: 1.4),
        ),
        child: Text(label, style: TextStyle(color: on ? gGold : gMuted, fontWeight: FontWeight.w900)),
      ),
    );
  }

  /// اسپات: دکمه‌های سریع برای قیمت خرید پایین‌تر از قیمت فعلی، هدف فروش و حد ضرر نسبت به قیمت ورود.
  List<Widget> _spotQuick() {
    final live = widget.price;
    final e = _entry;
    String f(double v) => fmtPrice(v).replaceAll(',', '');
    final out = <Widget>[];
    if (_isLimit && live != null) {
      out.add(Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('${TT.t('spot_hint_below')}:', style: const TextStyle(color: gMuted, fontSize: 12)),
          for (final x in const <double>[0.5, 1, 2, 5])
            _chip('-$x%', false, () {
              _touch();
              widget.draft.setLimit(widget.draft.clampLimit(live * (1 - x / 100)));
            }),
        ]),
      ));
    }
    if (e != null && e > 0) {
      out.add(Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('${TT.t('spot_target')}:', style: const TextStyle(color: gMuted, fontSize: 12)),
          for (final x in const <double>[1, 2, 5, 10])
            _chip('+$x%', false, () {
              _touch();
              final v = e * (1 + x / 100);
              _tp.text = f(v);
              widget.draft.setTp(v);
            }),
        ]),
      ));
      out.add(Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('${TT.t('spot_stop')}:', style: const TextStyle(color: gMuted, fontSize: 12)),
          for (final x in const <double>[1, 2, 3, 5])
            _chip('-$x%', false, () {
              _touch();
              final v = e * (1 - x / 100);
              _sl.text = f(v);
              widget.draft.setSl(v);
            }),
        ]),
      ));
    }
    return out;
  }

  Widget _lineTable() {
    final d = widget.draft;
    final slV = d.sl ?? double.tryParse(_sl.text);
    final tpV = d.tp ?? (_tp.text.trim().isEmpty ? null : double.tryParse(_tp.text));
    if (slV == null && tpV == null) return const SizedBox.shrink();
    final mg = double.tryParse(_margin.text) ?? 0;
    d.margin = mg > 0 ? mg : _minMargin;
    final rows = <Widget>[];
    Widget row(String name, Color c, double price) {
      final r = d.resultAt(price);
      if (r == null) return const SizedBox.shrink();
      final good = r.net >= 0;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            SizedBox(width: 34, child: Text(name, style: TextStyle(color: c, fontWeight: FontWeight.w900, fontSize: 13))),
            Expanded(child: Text('${fmtPrice(price)}  (${r.move >= 0 ? '+' : ''}${r.move.toStringAsFixed(2)}%)', style: const TextStyle(color: Colors.white, fontSize: 12.5))),
            Text('${good ? '+' : ''}${fmtNum(r.net, 0)}  (${r.pctOfMargin.toStringAsFixed(0)}%)', style: TextStyle(color: good ? gTeal : _red, fontWeight: FontWeight.w900, fontSize: 12.5)),
          ],
        ),
      );
    }

    if (slV != null) rows.add(row('SL', _red, slV));
    if (tpV != null) rows.add(row('TP', gTeal, tpV));
    final e = d.entry;
    if (slV != null && tpV != null && e != null && (e - slV).abs() > 0) {
      final rr = (tpV - e).abs() / (e - slV).abs();
      rows.add(Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(TT.t('rr'), style: const TextStyle(color: gMuted, fontSize: 12.5)),
          Text('1 : ${rr.toStringAsFixed(2)}', style: TextStyle(color: rr >= 1.5 ? gTeal : (rr < 1 ? _red : Colors.white), fontWeight: FontWeight.w900, fontSize: 13)),
        ]),
      ));
    }
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: gBg, borderRadius: BorderRadius.circular(14), border: Border.all(color: d.locked ? gGold : gLine, width: d.locked ? 1.6 : 1)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(d.locked ? '✓ ${TT.t('table_final')}' : TT.t('table_live'), style: TextStyle(color: d.locked ? gGold : gMuted, fontSize: 12, fontWeight: FontWeight.w900)),
          const SizedBox(height: 6),
          ...rows,
        ],
      ),
    );
  }

  Widget _sideBtn(String s, String label, Color c) {
    final on = _side == s;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () { _touch(() => _side = s); widget.draft.setSide(s); },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? c.withValues(alpha: 0.18) : gBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: on ? c : gLine, width: 1.4),
        ),
        child: Text(label, style: TextStyle(color: on ? c : gMuted, fontWeight: FontWeight.w900)),
      ),
    );
  }

  /// همان کلید زنده و خوانای بالای نمودار (رنگ پر وقتی انتخاب شده)
  Widget _chip(String label, bool on, VoidCallback f) => tradeChip(label, on, f);

  /// مبلغ ورود (مارجین) که اگر قیمت دقیقاً به حد ضرر برسد، ضرر خالص (با کارمزدها) برابر مبلغ ریسک شود.
  /// همان فرمول پیش‌نمایش ریسک: ضرر = مارجین × اهرم × (فاصله‌ی حد ضرر + کارمزد بازشدن + کارمزد بستن).
  double? _marginForRisk(double risk, double entry, double sl) {
    if (entry <= 0 || sl <= 0 || risk <= 0) return null;
    final per = _lev * ((entry - sl).abs() / entry + _fee + _fee * sl / entry);
    return per <= 0 ? null : risk / per;
  }

  /// محاسبه‌گر حجم از روی ریسک: «می‌خواهم ۱٪ سرمایه را ریسک کنم» ← مبلغ ورود پیشنهادی
  Widget _riskCalc() {
    final fa = TT.fa;
    final bal = widget.balance;
    final entry = _entry;
    final sl = widget.draft.sl ?? double.tryParse(_sl.text);
    final children = <Widget>[
      Text(fa ? '🎯 محاسبه‌گر ریسک (آموزشی)' : '🎯 Risk calculator (educational)', style: const TextStyle(color: gGold, fontWeight: FontWeight.w800, fontSize: 13)),
      const SizedBox(height: 6),
      Wrap(spacing: 8, runSpacing: 6, children: [
        for (final v in const <double>[0.5, 1, 2, 3]) _chip('${v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString()}%', _riskPct == v, () => setState(() => _riskPct = v)),
      ]),
      const SizedBox(height: 6),
    ];
    Text hint(String t) => Text(t, style: const TextStyle(color: gMuted, fontSize: 11.5, height: 1.7));
    if (bal == null || bal <= 0) {
      children.add(hint(fa ? 'موجودی کیف پول هنوز نیامده است.' : 'Wallet balance is not loaded yet.'));
    } else if (entry == null || sl == null) {
      children.add(hint(fa ? 'اول حد ضرر را روی نمودار یا در فیلد حد ضرر بگذارید؛ بعد مبلغ پیشنهادی نشان داده می‌شود.' : 'Set the stop loss first (on the chart or in its field); the suggested amount then appears.'));
    } else {
      final risk = bal * _riskPct / 100;
      final raw = _marginForRisk(risk, entry, sl);
      if (raw == null) {
        children.add(hint(fa ? 'با این حد ضرر محاسبه ممکن نیست.' : 'Cannot calculate with this stop loss.'));
      } else {
        var m = raw.floorToDouble();
        String? note;
        if (m > bal) {
          m = bal.floorToDouble();
          note = fa ? 'مبلغ لازم از موجودی بیشتر بود؛ تا سقف موجودی کم شد (ریسک واقعی کمتر از انتخاب شماست). برای مبلغ کمتر، حد ضرر را دورتر یا اهرم را پایین‌تر بگذارید.' : 'The needed amount exceeded your balance and was capped (real risk is below your choice).';
        } else if (m < _minMargin) {
          m = _minMargin;
          note = fa ? 'مبلغ محاسبه‌شده کمتر از حداقل ۲۵۰ بود؛ حداقل گذاشته شد و ریسک واقعی بیشتر از انتخاب شماست. حد ضرر را نزدیک‌تر کنید.' : 'The calculated amount was below the 250 minimum; the minimum is used so real risk is above your choice. Move the stop loss closer.';
        }
        final per = _lev * ((entry - sl).abs() / entry + _fee + _fee * sl / entry);
        final real = m * per;
        final realPct = real / bal * 100;
        children.add(Text(
          fa ? 'مبلغ ورود پیشنهادی: ${fmtNum(m, 0)} CYR' : 'Suggested entry amount: ${fmtNum(m, 0)} CYR',
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15),
        ));
        children.add(hint(fa
            ? 'اگر قیمت به حد ضرر برسد حدود ${fmtNum(real, 1)} CYR (${realPct.toStringAsFixed(1)}٪ موجودی) از دست می‌روید؛ اهرم x$_lev.'
            : 'If price hits the stop loss you lose about ${fmtNum(real, 1)} CYR (${realPct.toStringAsFixed(1)}% of balance); leverage x$_lev.'));
        if (note != null) children.add(Padding(padding: const EdgeInsets.only(top: 4), child: Text(note, style: const TextStyle(color: _red, fontSize: 11.5, height: 1.7))));
        children.add(Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: () {
              _margin.text = m.toStringAsFixed(0);
              _touch();
              widget.draft.setMargin(m);
            },
            child: Text(fa ? 'اعمال در مبلغ ورود' : 'Apply to entry amount', style: const TextStyle(color: gGold, fontWeight: FontWeight.w900)),
          ),
        ));
      }
    }
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: gBg, borderRadius: BorderRadius.circular(14), border: Border.all(color: gLine)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
    );
  }

  Widget _field(TextEditingController c, String label, {Widget? suffix, ValueChanged<String>? onChanged}) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: TextField(
          controller: c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
          onChanged: (v) {
            _touch();
            if (onChanged != null) onChanged(v);
            if (c == _sl || c == _tp) widget.draft.locked = false;
            widget.draft.touch();
          },
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
          decoration: InputDecoration(
            labelText: label,
            labelStyle: const TextStyle(color: gMuted, fontSize: 13),
            filled: true,
            fillColor: gBg,
            suffixIcon: suffix,
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: gLine)),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: gGold)),
          ),
        ),
      );

  Widget _kv(String k, String v, {Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(k, style: const TextStyle(color: gMuted, fontSize: 13)),
            Text(v, style: TextStyle(color: color ?? Colors.white, fontWeight: FontWeight.w800, fontSize: 13)),
          ],
        ),
      );
}
