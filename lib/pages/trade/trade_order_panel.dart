import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../groups/group_ui.dart';
import 'trade_api.dart';
import 'trade_models.dart';
import 'trade_texts.dart';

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
  });

  final String sym;
  final double? price;
  final bool feedOk, advanced;
  final double? balance;
  final VoidCallback onPlaced;

  @override
  State<TradeOrderPanel> createState() => _TradeOrderPanelState();
}

class _TradeOrderPanelState extends State<TradeOrderPanel> {
  String _side = 'long';
  String _type = 'market';
  int _lev = 2;
  final TextEditingController _margin = TextEditingController(text: '1000');
  final TextEditingController _sl = TextEditingController();
  final TextEditingController _tp = TextEditingController();
  final TextEditingController _limit = TextEditingController();
  String? _cid;
  bool _busy = false;

  @override
  void dispose() {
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

  double? get _entry => _type == 'limit' ? double.tryParse(_limit.text) : widget.price;

  double _liq(double entry) => _side == 'long' ? entry * (1 - 1 / _lev + _mmr) : entry * (1 + 1 / _lev - _mmr);

  void _autoSl() {
    final p = _entry;
    if (p == null) return;
    final v = _side == 'long' ? p * 0.98 : p * 1.02;
    _sl.text = fmtPrice(v).replaceAll(',', '');
    _touch();
  }

  Future<void> _submit() async {
    final margin = double.tryParse(_margin.text) ?? 0;
    final sl = double.tryParse(_sl.text);
    final tp = _tp.text.trim().isEmpty ? null : double.tryParse(_tp.text);
    if (margin < _minMargin) {
      gToast(context, TT.err('min_margin'));
      return;
    }
    if (sl == null) {
      gToast(context, TT.err('sl_required'));
      return;
    }
    final entry = _entry;
    if (entry == null) {
      gToast(context, TT.err('feed_down'));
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
            '${widget.sym} · ${_side == 'long' ? TT.t('long') : TT.t('short')} · x$_lev\n'
            '${TT.t('margin')}: ${fmtNum(margin, 0)}\n'
            '${TT.t('entry')}: ${fmtPrice(entry)}\n'
            '${TT.t('sl')}: ${fmtPrice(sl)}\n'
            '${TT.t('liq')}: ${fmtPrice(_liq(entry))}',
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
      'type': _type,
      if (_type == 'limit') 'limit': entry,
      'client_id': _cid,
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (r.ok) {
      _cid = null;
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
    if (!levs.contains(_lev)) _lev = levs.last;
    final margin = double.tryParse(_margin.text) ?? 0;
    final entry = _entry;
    final sl = double.tryParse(_sl.text);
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
            _kv(TT.t('liq'), fmtPrice(_liq(entry))),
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
            Expanded(child: _sideBtn('long', TT.t('long'), gTeal)),
            const SizedBox(width: 10),
            Expanded(child: _sideBtn('short', TT.t('short'), _red)),
          ]),
          const SizedBox(height: 12),
          Text(TT.t('lev'), style: const TextStyle(color: gMuted, fontSize: 12)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, children: [for (final l in levs) _chip('x$l', _lev == l, () => _touch(() => _lev = l))]),
          if (!widget.advanced) Padding(padding: const EdgeInsets.only(top: 4), child: Text(TT.t('lev_note'), style: const TextStyle(color: gMuted, fontSize: 11))),
          if (widget.advanced) ...[
            const SizedBox(height: 12),
            Text(TT.t('otype'), style: const TextStyle(color: gMuted, fontSize: 12)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, children: [
              _chip(TT.t('market'), _type == 'market', () => _touch(() => _type = 'market')),
              _chip(TT.t('limit'), _type == 'limit', () => _touch(() => _type = 'limit')),
            ]),
            if (_type == 'limit') _field(_limit, TT.t('limit_price')),
          ],
          _field(_margin, '${TT.t('margin')} · ${TT.t('min_margin')} 250'),
          Wrap(spacing: 8, children: [for (final v in const <String>['250', '1000', '5000']) _chip(v, false, () { _margin.text = v; _touch(); })]),
          _field(_sl, TT.t('sl'), suffix: TextButton(onPressed: _autoSl, child: Text(TT.t('sl2'), style: const TextStyle(color: gGold, fontSize: 12)))),
          if (widget.advanced) _field(_tp, TT.t('tp')),
          if (preview != null) preview,
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: _side == 'long' ? gTeal : _red, foregroundColor: const Color(0xff04160f), disabledBackgroundColor: gLine),
              onPressed: canPlace ? _submit : null,
              child: _busy
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(widget.feedOk ? TT.t('place') : TT.t('feed_down'), style: const TextStyle(fontWeight: FontWeight.w900)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sideBtn(String s, String label, Color c) {
    final on = _side == s;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _touch(() => _side = s),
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

  Widget _chip(String label, bool on, VoidCallback f) => ChoiceChip(
        label: Text(label),
        selected: on,
        onSelected: (_) => f(),
        selectedColor: gGold.withValues(alpha: 0.25),
        backgroundColor: gBg,
        labelStyle: TextStyle(color: on ? gGold : gMuted, fontWeight: FontWeight.w700),
        side: BorderSide(color: on ? gGold : gLine),
        showCheckmark: false,
      );

  Widget _field(TextEditingController c, String label, {Widget? suffix}) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: TextField(
          controller: c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
          onChanged: (_) => _touch(),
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
