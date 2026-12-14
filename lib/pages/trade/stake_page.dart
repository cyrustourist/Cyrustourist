import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../games/game_api.dart';
import '../groups/group_ui.dart';
import 'trade_api.dart';
import 'trade_models.dart';
import 'trade_texts.dart';

String _two(int n) => n < 10 ? '0$n' : '$n';
String _date(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

/// استیک سکه: قفل سکه برای ۳۰ روز و پرداخت خودکار پاداش توسط «موتور» روی سرور (Cron + بررسی هنگام ورود).
/// سکه‌ی استیک‌شده همان سکه‌ی کیف پول بازی است و در سرور قفل و بعداً با پاداش برگردانده می‌شود.
class StakePage extends StatefulWidget {
  const StakePage({super.key});

  @override
  State<StakePage> createState() => _StakePageState();
}

class _StakePageState extends State<StakePage> {
  final TextEditingController _amt = TextEditingController();
  int _rateBp = 2500;
  int _days = 30;
  int _min = 100;
  int _coins = 0;
  int _poolLeft = 0;
  int _now = DateTime.now().millisecondsSinceEpoch;
  List<StakeItem> _stakes = <StakeItem>[];
  bool _loading = true;
  bool _busy = false;
  String _error = '';
  String? _cid;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _amt.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final a = await TradeApi.get('/api/stake/info');
    final b = await TradeApi.get('/api/stake/list');
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (a.ok) {
        final d = a.data!;
        _rateBp = (d['rate_bp'] as num?)?.toInt() ?? _rateBp;
        _days = (d['days'] as num?)?.toInt() ?? _days;
        _min = (d['min'] as num?)?.toInt() ?? _min;
        _coins = (d['coins'] as num?)?.toInt() ?? 0;
        _poolLeft = (d['pool_left'] as num?)?.toInt() ?? 0;
        _error = '';
      } else {
        _error = TT.err(a.error);
      }
      if (b.ok) {
        _now = (b.data!['now'] as num?)?.toInt() ?? _now;
        _stakes = <StakeItem>[for (final e in (b.data!['stakes'] as List? ?? const <dynamic>[])) if (e is Map<String, dynamic>) StakeItem(e)];
      }
    });
  }

  int get _amount => int.tryParse(_amt.text) ?? 0;
  int get _reward => (_amount * _rateBp / 10000).floor();

  void _quick(int pct) {
    _cid = null;
    _amt.text = '${(_coins * pct / 100).floor()}';
    setState(() {});
  }

  Future<void> _stake() async {
    final v = _amount;
    if (v < _min) {
      gToast(context, '${TT.err('min_stake')}: $_min');
      return;
    }
    setState(() => _busy = true);
    _cid ??= TradeApi.newId();
    final r = await TradeApi.post('/api/stake/create', <String, dynamic>{'amount': v, 'client_id': _cid});
    if (!mounted) return;
    setState(() => _busy = false);
    if (r.ok) {
      _cid = null;
      _amt.clear();
      gToast(context, '✅ ${TT.t('s_done')}');
      GameWallet.instance.refresh();
      _load();
    } else {
      if (!r.net) _cid = null; // خطای شبکه: همان شناسه می‌ماند تا دوباره ثبت نشود
      gToast(context, TT.err(r.error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final end = DateTime.now().add(Duration(days: _days));
    final ok = _amount >= _min && _amount <= _coins && !_busy;
    return Directionality(
      textDirection: gDir,
      child: Scaffold(
        backgroundColor: gBg,
        appBar: AppBar(
          backgroundColor: gBg,
          iconTheme: const IconThemeData(color: gGold),
          title: Text(TT.t('s_title'), style: const TextStyle(color: gGold, fontWeight: FontWeight.w900)),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator(color: gGold))
            : RefreshIndicator(
                color: gGold,
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
                  children: [
                    if (_error.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(_error, style: const TextStyle(color: Color(0xffff5b6e)))),
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(22), border: Border.all(color: gLine)),
                      child: Column(children: [
                        TextField(
                          controller: _amt,
                          textAlign: TextAlign.center,
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          onChanged: (_) {
                            _cid = null;
                            setState(() {});
                          },
                          style: const TextStyle(color: gGold, fontSize: 34, fontWeight: FontWeight.w900),
                          decoration: const InputDecoration(border: InputBorder.none, hintText: '0', hintStyle: TextStyle(color: gMuted)),
                        ),
                        Text('${TT.t('s_amount')} CYR', style: const TextStyle(color: gMuted, fontSize: 12)),
                        const SizedBox(height: 6),
                        Text('${TT.t('s_avail')}: ${fmtNum(_coins.toDouble(), 0)}', style: const TextStyle(color: gMuted, fontSize: 12.5)),
                      ]),
                    ),
                    const SizedBox(height: 10),
                    Row(children: [
                      for (final p in const <int>[25, 50, 75, 100]) ...[
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(side: const BorderSide(color: gLine), foregroundColor: gMuted, padding: const EdgeInsets.symmetric(vertical: 10)),
                            onPressed: () => _quick(p),
                            child: Text(p == 100 ? 'MAX' : '$p%'),
                          ),
                        ),
                        if (p != 100) const SizedBox(width: 8),
                      ],
                    ]),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(18), border: Border.all(color: gGold, width: 1.3)),
                      child: Row(children: [
                        Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(color: gGold.withValues(alpha: 0.15), shape: BoxShape.circle),
                          child: const Icon(Icons.settings_suggest_rounded, color: gGold),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(TT.t('s_engine'), style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 15)),
                            const SizedBox(height: 2),
                            Text('${(_rateBp / 100).toStringAsFixed(_rateBp % 100 == 0 ? 0 : 2)}% / $_days ${TT.fa ? 'روز' : 'days'}', style: const TextStyle(color: gTeal, fontWeight: FontWeight.w800)),
                            Text(TT.t('s_sub'), style: const TextStyle(color: gMuted, fontSize: 11.5)),
                          ]),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(16), border: Border.all(color: gLine)),
                      child: Column(children: [
                        _kv(TT.t('s_days'), '$_days'),
                        _kv(TT.t('s_reward'), _amount > 0 ? '+${fmtNum(_reward.toDouble(), 0)} CYR' : '—', color: gTeal),
                        _kv(TT.t('s_total'), _amount > 0 ? '${fmtNum((_amount + _reward).toDouble(), 0)} CYR' : '—'),
                        _kv(TT.t('s_end'), _date(end)),
                        _kv(TT.t('s_pool'), fmtNum(_poolLeft.toDouble(), 0)),
                      ]),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      height: 50,
                      child: FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: gGold, foregroundColor: const Color(0xff1a1300), disabledBackgroundColor: gLine),
                        onPressed: ok ? _stake : null,
                        child: _busy
                            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                            : Text(_amount > 0 ? '${TT.t('s_go')} ${fmtNum(_amount.toDouble(), 0)} CYR' : TT.t('s_enter'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(TT.t('s_auto'), style: const TextStyle(color: gMuted, fontSize: 12, height: 1.7)),
                    const SizedBox(height: 4),
                    Text(TT.t('s_note'), style: const TextStyle(color: gMuted, fontSize: 11.5, height: 1.7)),
                    const SizedBox(height: 18),
                    Text(TT.t('s_mine'), style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 16)),
                    const SizedBox(height: 8),
                    if (_stakes.isEmpty)
                      Padding(padding: const EdgeInsets.all(20), child: Center(child: Text(TT.t('s_empty'), style: const TextStyle(color: gMuted))))
                    else
                      for (final s in _stakes) _stakeCard(s),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _stakeCard(StakeItem s) {
    final paid = s.status == 'paid';
    final daysLeft = ((s.endTs - _now) / 86400000).ceil().clamp(0, 9999).toInt();
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(14), border: Border.all(color: gLine)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('${fmtNum(s.amount.toDouble(), 0)} CYR', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(color: (paid ? gTeal : gGold).withValues(alpha: 0.16), borderRadius: BorderRadius.circular(8)),
            child: Text(paid ? TT.t('s_paid') : TT.t('s_active'), style: TextStyle(color: paid ? gTeal : gGold, fontSize: 11, fontWeight: FontWeight.w800)),
          ),
        ]),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(value: paid ? 1 : s.progress(_now), minHeight: 7, backgroundColor: gBg, color: paid ? gTeal : gGold),
        ),
        const SizedBox(height: 6),
        Text(
          '${TT.t('s_reward')}: +${fmtNum(s.reward.toDouble(), 0)} · ${paid ? _date(DateTime.fromMillisecondsSinceEpoch(s.endTs)) : '$daysLeft ${TT.t('s_left')}'}',
          style: const TextStyle(color: gMuted, fontSize: 12),
        ),
      ]),
    );
  }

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
