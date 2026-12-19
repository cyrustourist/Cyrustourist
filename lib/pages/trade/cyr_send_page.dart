import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../games/game_api.dart';
import '../groups/group_ui.dart';
import 'cyr_market.dart';
import 'cyr_widgets.dart';
import 'trade_api.dart';

// =============================================================================
// ارسال سکه CYR (سبک ولت‌های واقعی)
// - مقصد: فقط «کد معرف» (Cyrus + ۶ تا ۸ رقم) یا «شمارهٔ همراه» با پیش‌شمارهٔ 09؛ فقط حروف و ارقام انگلیسی
// - تعداد سکه + دکمهٔ MAX + ارزش دلاری + مانده
// - شبکه (نمایشی و آموزشی): cyrustourist و چند شبکهٔ دیگر؛ کارمزد شبکه از «مبلغ نهایی» کم می‌شود
// - جدول ارسال: مبلغ، کارمزد سوخت ۰٫۰۱٪، کارمزد شبکه، و «تعداد واریزی به گیرنده پس از کسر»
// - ضد ربات: پازل کشیدنی (قطعه را بکش و در جای خالی بگذار)
// همهٔ محاسبهٔ نهایی را سرور انجام می‌دهد؛ اینجا فقط پیش‌نمایش است.
// =============================================================================

class _SendNet {
  const _SendNet(this.id, this.name, this.color, this.gas);
  final String id;
  final String name;
  final Color color;
  final int gas; // پیش‌فرض؛ مقدار واقعی از سرور (/api/wallet/me → nets) می‌آید
}

const List<_SendNet> _kNets = <_SendNet>[
  _SendNet('cyrustourist', 'سایروس توریست (cyrustourist)', Color(0xffffd36a), 1),
  _SendNet('ton', 'تون (TON)', Color(0xff0098ea), 1),
  _SendNet('sol', 'سولانا (Solana)', Color(0xff9945ff), 1),
  _SendNet('poly', 'پالیگان (Polygon)', Color(0xff8247e5), 1),
  _SendNet('bsc', 'بایننس اسمارت‌چین (BNB)', Color(0xfff3ba2f), 2),
  _SendNet('tron', 'ترون (TRON)', Color(0xffeb0029), 2),
  _SendNet('arb', 'آربیتروم (Arbitrum)', Color(0xff28a0f0), 2),
  _SendNet('doge', 'دوج‌کوین (Dogecoin)', Color(0xffc2a633), 2),
  _SendNet('eth', 'اتریوم (Ethereum)', Color(0xff627eea), 5),
  _SendNet('btc', 'بیت‌کوین (Bitcoin)', Color(0xfff7931a), 5),
];

String _n(int v) {
  final s = v.abs().toString();
  final b = StringBuffer(v < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

/// فقط حروف و ارقام انگلیسی؛ هر نویسهٔ دیگر (فارسی، ایموجی، نشانه‌ها) حذف و گزارش می‌شود.
class _AsciiGuard extends TextInputFormatter {
  _AsciiGuard(this.onReject);
  final VoidCallback onReject;
  static final RegExp _bad = RegExp(r'[^A-Za-z0-9]');

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final t = newValue.text;
    if (!_bad.hasMatch(t)) return newValue;
    final clean = t.replaceAll(_bad, '');
    // فاصله و خط تیره موقع جای‌گذاری بی‌صدا حذف می‌شوند؛ بقیه هشدار می‌دهند
    if (t.replaceAll(RegExp(r'[\s\-]'), '').contains(_bad)) onReject();
    final base = newValue.selection.baseOffset.clamp(0, t.length);
    final off = t.substring(0, base).replaceAll(_bad, '').length;
    return TextEditingValue(text: clean, selection: TextSelection.collapsed(offset: off.clamp(0, clean.length)));
  }
}

class _SendDone {
  _SendDone({required this.amount, required this.fee, required this.burn, required this.gas, required this.received, required this.net, required this.peer, required this.left});
  final int amount, fee, burn, gas, received, left;
  final String net, peer;
}

class CyrSendPage extends StatefulWidget {
  const CyrSendPage({super.key});
  @override
  State<CyrSendPage> createState() => _CyrSendPageState();
}

class _CyrSendPageState extends State<CyrSendPage> {
  static const int maxTx = 1000000;
  static final RegExp _codeRe = RegExp(r'^[Cc][Yy][Rr][Uu][Ss][0-9]{6,8}$');
  static final RegExp _phoneRe = RegExp(r'^09[0-9]{9}$');

  final CyrMarket m = CyrMarket.instance;
  final TextEditingController to = TextEditingController();
  final TextEditingController amt = TextEditingController();
  String net = 'cyrustourist';
  final Map<String, int> gas = <String, int>{for (final n in _kNets) n.id: n.gas};
  double feeRate = 0.0001;
  bool busy = false;
  bool rejected = false; // نویسهٔ غیر انگلیسی وارد/جای‌گذاری شد
  String err = '';
  _SendDone? done;

  @override
  void initState() {
    super.initState();
    GameWallet.instance.addListener(_u);
    _loadMe();
  }

  @override
  void dispose() {
    GameWallet.instance.removeListener(_u);
    to.dispose();
    amt.dispose();
    super.dispose();
  }

  void _u() {
    if (mounted) setState(() {});
  }

  Future<void> _loadMe() async {
    final r = await TradeApi.get('/api/wallet/me');
    if (!mounted || !r.ok) return;
    final d = r.data!;
    final n = d['nets'];
    setState(() {
      if (n is Map) {
        for (final e in n.entries) {
          final v = e.value;
          if (v is num) gas['${e.key}'] = v.toInt();
        }
      }
      final fr = d['fee_rate'];
      if (fr is num && fr > 0) feeRate = fr.toDouble();
    });
  }

  // ---------------------------------------------------------------- محاسبه
  int get a => int.tryParse(amt.text.trim()) ?? 0;
  int get burn => a > 0 ? math.max(1, (a * feeRate).ceil()) : 0;
  int get gasFee => a > 0 ? (gas[net] ?? 1) : 0;
  int get fee => burn + gasFee;
  int get received => a > 0 ? a - fee : 0;
  int get balance => m.coins;
  _SendNet get netInfo => _kNets.firstWhere((e) => e.id == net, orElse: () => _kNets.first);
  String get target => to.text.trim();
  String? get kind => _phoneRe.hasMatch(target) ? 'phone' : (_codeRe.hasMatch(target) ? 'code' : null);

  String get _targetHelp {
    if (rejected) return 'فقط حروف و اعداد انگلیسی قبول است؛ متن فارسی یا نویسهٔ دیگر پذیرفته نمی‌شود.';
    if (target.isEmpty) return 'کد معرف (مثل Cyrus123456) یا شمارهٔ همراه با 09 (مثل 09123456789)';
    if (kind == 'phone') return 'شمارهٔ همراه معتبر است';
    if (kind == 'code') return 'کد معرف معتبر است';
    if (RegExp(r'^[0-9]').hasMatch(target)) return 'شماره باید با 09 شروع شود و ۱۱ رقم باشد';
    return 'کد معرف باید Cyrus و ۶ تا ۸ رقم باشد';
  }

  bool get _targetBad {
    if (rejected) return true;
    if (target.isEmpty || kind != null) return false;
    final phonePrefix = RegExp(r'^0(9[0-9]{0,9})?$').hasMatch(target);
    final codePrefix = RegExp(r'^[Cc]([Yy]([Rr]([Uu]([Ss][0-9]{0,8})?)?)?)?$').hasMatch(target);
    return !(phonePrefix || codePrefix);
  }

  String? get _amountProblem {
    if (a <= 0) return null;
    if (a > maxTx) return 'سقف هر ارسال ${_n(maxTx)} سکه است.';
    if (a > balance) return 'موجودی کافی نیست.';
    if (received < 1) return 'مبلغ باید از کارمزد (${_n(fee)} سکه) بیشتر باشد؛ حداقل ${_n(fee + 1)}.';
    return null;
  }

  bool get _canContinue => !busy && kind != null && a > 0 && _amountProblem == null;

  void _max() {
    final v = math.min(balance, maxTx);
    setState(() {
      amt.text = v > 0 ? '$v' : '';
      amt.selection = TextSelection.collapsed(offset: amt.text.length);
      err = '';
    });
  }

  Future<void> _paste() async {
    try {
      final d = await Clipboard.getData(Clipboard.kTextPlain);
      final raw = (d?.text ?? '').trim();
      if (raw.isEmpty) return;
      final t = raw.replaceAll(RegExp(r'[\s\-]'), '');
      final bad = RegExp(r'[^A-Za-z0-9]');
      final bool hasBad = t.contains(bad);
      // اگر چیز فارسی یا ناشناس چسبانده شد، کلاً قبول نمی‌شود (به‌جای تکه‌کردن متن)
      setState(() {
        rejected = hasBad;
        to.text = hasBad ? '' : t;
        to.selection = TextSelection.collapsed(offset: to.text.length);
        err = '';
      });
    } catch (_) {}
  }

  // ---------------------------------------------------------------- ارسال
  Future<void> _continue() async {
    if (!_canContinue) return;
    FocusScope.of(context).unfocus();
    final cap = await showDialog<_CapResult>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black.withValues(alpha: .8),
      builder: (_) => const _PuzzleDialog(),
    );
    if (cap == null || !mounted) return;
    final amount = a;
    final before = balance;
    setState(() {
      busy = true;
      err = '';
    });
    final r = await TradeApi.post('/api/wallet/send', <String, dynamic>{
      'to': target,
      'amount': amount,
      'net': net,
      'client_id': TradeApi.newId(),
      'captcha_id': cap.id,
      'captcha_x': cap.x,
      'captcha_ms': cap.ms,
      'captcha_trace': cap.trace,
    });
    if (!mounted) return;
    if (r.ok) {
      await GameWallet.instance.refresh();
      final d = r.data!;
      HapticFeedback.heavyImpact();
      if (!mounted) return;
      setState(() {
        busy = false;
        done = _SendDone(
          amount: amount,
          fee: (d['fee'] as num?)?.toInt() ?? fee,
          burn: (d['burn'] as num?)?.toInt() ?? burn,
          gas: (d['gas'] as num?)?.toInt() ?? gasFee,
          received: (d['received'] as num?)?.toInt() ?? received,
          net: net,
          peer: target,
          left: (d['coins'] as num?)?.toInt() ?? (before - amount),
        );
      });
    } else {
      setState(() {
        busy = false;
        err = _errText(r.error, r.data);
      });
    }
  }

  String _errText(String e, Map<String, dynamic>? d) {
    switch (e) {
      case 'net':
        return 'اتصال اینترنت یا سرور برقرار نیست.';
      case 'no_coins':
        return 'موجودی کافی نیست.';
      case 'no_such_code':
        return 'گیرنده‌ای با این کد یا شماره پیدا نشد.';
      case 'bad_target':
        return 'گیرنده فقط کد معرف (Cyrus و ۶ تا ۸ رقم) یا شمارهٔ 09 با حروف انگلیسی باشد.';
      case 'self':
        return 'به خودت نمی‌شود ارسال کرد.';
      case 'recipient_unverified':
        return 'گیرنده هنوز احراز هویت نکرده است.';
      case 'not_verified':
        return 'احراز هویت تو کامل نیست؛ از تنظیمات ولت تکمیل کن.';
      case 'captcha_failed':
        return 'پازل درست جور نشد؛ دوباره «ادامه» را بزن و پازل تازه را حل کن.';
      case 'captcha_expired':
        return 'پازل منقضی شد؛ دوباره «ادامه» را بزن.';
      case 'captcha_required':
        return 'تأیید ضد ربات لازم است؛ دوباره «ادامه» را بزن.';
      case 'too_small':
        return 'مبلغ خیلی کم است؛ حداقل ${_n((d?['min'] as num?)?.toInt() ?? fee + 1)} سکه.';
      case 'rate':
        return 'درخواست‌ها زیاد است؛ یک دقیقه بعد دوباره امتحان کن.';
      default:
        return 'ارسال انجام نشد ($e).';
    }
  }

  Future<void> _pickNet() async {
    final id = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: gPanel,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (c) => Directionality(
        textDirection: gDir,
        child: SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * .82),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              children: [
                const Text('انتخاب شبکه', style: TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 17)),
                const SizedBox(height: 6),
                const Text('شبکه‌ها نمایشی و آموزشی‌اند؛ در هر حالت، سکه به ولت گیرنده در سایروس توریست اضافه می‌شود. کارمزد شبکه از مبلغ نهایی کم می‌شود.', style: TextStyle(color: gMuted, fontSize: 12.5, height: 1.8)),
                const SizedBox(height: 8),
                for (final n in _kNets)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Container(width: 38, height: 38, decoration: BoxDecoration(color: n.color, shape: BoxShape.circle), alignment: Alignment.center, child: Text(n.id == 'cyrustourist' ? 'CT' : n.id.toUpperCase().substring(0, math.min(3, n.id.length)), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 11))),
                    title: Text(n.name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                    subtitle: Text('کارمزد شبکه: ${gas[n.id] ?? n.gas} سکه${n.id == 'cyrustourist' ? ' · شبکهٔ اصلی و ارزان' : ''}', style: const TextStyle(color: gMuted, fontSize: 12.5)),
                    trailing: net == n.id ? const Icon(Icons.check_circle_rounded, color: gGold) : null,
                    onTap: () => Navigator.pop(c, n.id),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    if (id != null && mounted) setState(() => net = id);
  }

  // ---------------------------------------------------------------- ساخت صفحه
  Widget _circleBtn(IconData icon, VoidCallback onTap) => InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(width: 44, height: 44, decoration: const BoxDecoration(color: Color(0xff12303f), shape: BoxShape.circle), child: Icon(icon, color: Colors.white, size: 22)),
      );

  Widget _card({required Widget child}) => Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(color: const Color(0xff10293a), borderRadius: BorderRadius.circular(22), border: Border.all(color: gLine)),
        child: child,
      );

  Widget _row(String k, String v, {bool bold = false, Color? color, String? sub}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(k, style: TextStyle(color: bold ? Colors.white : gMuted, fontWeight: bold ? FontWeight.w900 : FontWeight.w600, fontSize: bold ? 14.5 : 13)),
              if (sub != null) Text(sub, style: const TextStyle(color: gMuted, fontSize: 11.5)),
            ]),
          ),
          Text(v, textDirection: TextDirection.ltr, style: TextStyle(color: color ?? Colors.white, fontWeight: bold ? FontWeight.w900 : FontWeight.w700, fontSize: bold ? 17 : 13.5)),
        ]),
      );

  /// جدول ارسال: مبلغ، کارمزدها و تعداد واریزی نهایی به گیرنده
  Widget _table({int? amountV, int? burnV, int? gasV, int? feeV, int? recvV, int? leftV, String? netId}) {
    final has = (amountV ?? a) > 0;
    String f(int v) => has ? '${_n(v)} CYR' : '—';
    final nn = _kNets.firstWhere((e) => e.id == (netId ?? net), orElse: () => _kNets.first);
    return _card(
      child: Column(children: [
        const Align(alignment: AlignmentDirectional.centerStart, child: Text('جدول ارسال', style: TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 15))),
        const SizedBox(height: 6),
        _row('مبلغ ارسال', f(amountV ?? a)),
        _row('کارمزد سوخت ۰٫۰۱٪', f(burnV ?? burn), sub: 'سوزانده می‌شود'),
        _row('کارمزد شبکه (${nn.id})', f(gasV ?? gasFee)),
        _row('جمع کارمزد (از مبلغ کم می‌شود)', f(feeV ?? fee)),
        const Divider(color: gLine, height: 14),
        _row('واریز به ولت گیرنده (پس از کسر)', has && (recvV ?? received) > 0 ? '${_n(recvV ?? received)} CYR' : '—', bold: true, color: gGold),
        _row('مانده ولت تو پس از ارسال', has ? '${_n(leftV ?? (balance - (amountV ?? a)))} CYR' : '${_n(balance)} CYR'),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = done;
    return Directionality(
      textDirection: gDir,
      child: Scaffold(
        backgroundColor: gBg,
        body: SafeArea(child: d != null ? _success(d) : _form()),
      ),
    );
  }

  Widget _form() {
    final tBad = _targetBad;
    final okKind = kind != null;
    final prob = _amountProblem;
    final remaining = math.max(0, balance - a);
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Row(children: [
          _circleBtn(Icons.arrow_back_rounded, () => Navigator.of(context).maybePop()),
          const Expanded(child: Text('ارسال CYR', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 22))),
          _circleBtn(Icons.close_rounded, () => Navigator.of(context).maybePop()),
        ]),
      ),
      Expanded(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          children: [
            // ---- گیرنده
            _card(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(
                    child: TextField(
                      controller: to,
                      textDirection: TextDirection.ltr,
                      textAlign: TextAlign.left,
                      keyboardType: TextInputType.visiblePassword, // کیبورد انگلیسی، بدون پیشنهاد متن
                      autocorrect: false,
                      enableSuggestions: false,
                      inputFormatters: <TextInputFormatter>[
                        _AsciiGuard(() => WidgetsBinding.instance.addPostFrameCallback((_) {
                              if (mounted) setState(() => rejected = true);
                            })),
                        LengthLimitingTextInputFormatter(13),
                      ],
                      onChanged: (v) => setState(() {
                        rejected = false; // اگر همین ورودی نویسهٔ بد داشته باشد، فرمت‌کننده بعد از فریم دوباره true می‌کند
                        err = '';
                      }),
                      style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700),
                      decoration: const InputDecoration(border: InputBorder.none, isDense: true, hintText: 'Cyrus123456 / 09xxxxxxxxx', hintStyle: TextStyle(color: gMuted, fontSize: 15)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (okKind) const Icon(Icons.check_circle_rounded, color: gTeal, size: 22),
                  const SizedBox(width: 8),
                  InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: _paste,
                    child: Container(padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11), decoration: BoxDecoration(color: const Color(0xff1f3a4e), borderRadius: BorderRadius.circular(18)), child: const Text('جای‌گذاری', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800))),
                  ),
                ]),
                const SizedBox(height: 6),
                Text(_targetHelp, style: TextStyle(color: tBad ? Colors.orangeAccent : (okKind ? gTeal : gMuted), fontSize: 12, height: 1.6)),
              ]),
            ),
            const SizedBox(height: 12),
            // ---- مبلغ (مثل ولت‌های واقعی)
            _card(
              child: Column(children: [
                Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('تعداد سکه', style: TextStyle(color: gMuted, fontSize: 13)),
                      TextField(
                        controller: amt,
                        textDirection: TextDirection.ltr,
                        textAlign: TextAlign.left,
                        keyboardType: TextInputType.number,
                        inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(7)],
                        onChanged: (_) => setState(() => err = ''),
                        style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w900),
                        decoration: const InputDecoration(border: InputBorder.none, isDense: true, hintText: '0', hintStyle: TextStyle(color: Color(0xff3f5666), fontSize: 32, fontWeight: FontWeight.w900)),
                      ),
                    ]),
                  ),
                  Container(
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                    decoration: BoxDecoration(color: const Color(0xff1f3a4e), borderRadius: BorderRadius.circular(26)),
                    child: const Row(mainAxisSize: MainAxisSize.min, children: [
                      CyrCoin(size: 30),
                      SizedBox(width: 8),
                      Text('CYR', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 20)),
                    ]),
                  ),
                ]),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: Text('≈ ${CyrMarket.usd(m.usdOf(a))}', textDirection: TextDirection.ltr, textAlign: TextAlign.left, style: const TextStyle(color: gMuted, fontSize: 14))),
                  Text('مانده: ${_n(remaining)} CYR', textDirection: TextDirection.ltr, style: const TextStyle(color: gMuted, fontSize: 14)),
                  const SizedBox(width: 10),
                  InkWell(onTap: _max, child: const Padding(padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4), child: Text('MAX', style: TextStyle(color: Color(0xff3d9bff), fontWeight: FontWeight.w900, fontSize: 16)))),
                ]),
                if (prob != null) Padding(padding: const EdgeInsets.only(top: 8), child: Align(alignment: AlignmentDirectional.centerStart, child: Text(prob, style: const TextStyle(color: Colors.orangeAccent, fontSize: 12.5, height: 1.6)))),
              ]),
            ),
            const SizedBox(height: 12),
            // ---- شبکه
            InkWell(
              borderRadius: BorderRadius.circular(22),
              onTap: _pickNet,
              child: _card(
                child: Row(children: [
                  Container(width: 34, height: 34, decoration: BoxDecoration(color: netInfo.color, shape: BoxShape.circle), alignment: Alignment.center, child: Text(net == 'cyrustourist' ? 'CT' : net.toUpperCase().substring(0, math.min(3, net.length)), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 10.5))),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('شبکه (نمایشی)', style: TextStyle(color: gMuted, fontSize: 12)),
                      Text(netInfo.name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
                    ]),
                  ),
                  Text('کارمزد ${gas[net] ?? netInfo.gas} سکه', style: const TextStyle(color: gGold, fontWeight: FontWeight.w800, fontSize: 12.5)),
                  const Icon(Icons.unfold_more_rounded, color: gMuted),
                ]),
              ),
            ),
            const SizedBox(height: 12),
            _table(),
            if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Text(err, style: const TextStyle(color: Colors.orangeAccent, fontSize: 13, height: 1.7))),
            const SizedBox(height: 8),
            const Text('کارمزد شبکه و کارمزد سوخت از همان مبلغ ارسالی کم می‌شود؛ گیرنده «مبلغ پس از کسر» را در ولت خودش می‌بیند.', style: TextStyle(color: gMuted, fontSize: 11.5, height: 1.7)),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
        child: SizedBox(
          width: double.infinity,
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: gGold,
              foregroundColor: gBg,
              disabledBackgroundColor: const Color(0xff17303f),
              disabledForegroundColor: const Color(0xff6c8392),
              padding: const EdgeInsets.symmetric(vertical: 17),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            ),
            onPressed: _canContinue ? _continue : null,
            child: busy ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4)) : const Text('ادامه', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 19)),
          ),
        ),
      ),
    ]);
  }

  Widget _success(_SendDone d) {
    return Column(children: [
      Expanded(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 30, 16, 16),
          children: [
            Center(
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: .2, end: 1),
                duration: const Duration(milliseconds: 650),
                curve: Curves.elasticOut,
                builder: (_, v, __) => Transform.scale(scale: v, child: Container(width: 96, height: 96, decoration: const BoxDecoration(color: Color(0x2229e0ad), shape: BoxShape.circle), child: const Icon(Icons.check_rounded, color: gTeal, size: 62))),
              ),
            ),
            const SizedBox(height: 14),
            const Center(child: Text('ارسال شد ✅', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 24))),
            const SizedBox(height: 6),
            Center(child: Text('${_n(d.received)} CYR به ${d.peer} واریز شد', textDirection: TextDirection.ltr, textAlign: TextAlign.center, style: const TextStyle(color: gGold, fontWeight: FontWeight.w800, fontSize: 16))),
            const SizedBox(height: 4),
            const Center(child: Text('گیرنده با آتش‌بازی از واریز آگاه می‌شود 🎁', style: TextStyle(color: gMuted, fontSize: 13))),
            const SizedBox(height: 18),
            _table(amountV: d.amount, burnV: d.burn, gasV: d.gas, feeV: d.fee, recvV: d.received, leftV: d.left, netId: d.net),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
        child: SizedBox(
          width: double.infinity,
          child: FilledButton(
            style: FilledButton.styleFrom(backgroundColor: gGold, foregroundColor: gBg, padding: const EdgeInsets.symmetric(vertical: 17), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22))),
            onPressed: () => Navigator.of(context).maybePop(),
            child: const Text('بستن', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 19)),
          ),
        ),
      ),
    ]);
  }
}

// =============================================================================
// ضد ربات: پازل کشیدنی
// تصویر از روی seed سرور ساخته می‌شود؛ قطعه را با اسلایدر بکش تا در جای خالی بنشیند.
// سرور موقعیت، زمان و مسیر کشیدن را بررسی می‌کند (نه فقط نتیجهٔ این صفحه).
// =============================================================================
class _CapResult {
  _CapResult(this.id, this.x, this.ms, this.trace);
  final String id;
  final int x;
  final int ms;
  final List<List<int>> trace;
}

class _PuzzleDialog extends StatefulWidget {
  const _PuzzleDialog();
  @override
  State<_PuzzleDialog> createState() => _PuzzleDialogState();
}

class _PuzzleDialogState extends State<_PuzzleDialog> {
  static const double sw = 290; // پهنای تصویر
  static const double sh = 150; // ارتفاع تصویر
  static const double pc = 44; // اندازهٔ بدنهٔ قطعه
  static const double pw = pc + 10; // پهنای کل قطعه با زائدهٔ سمت راست
  static const double handle = 46;

  String id = '';
  int tx = 0, ty = 0, seed = 1;
  bool loading = true;
  String msg = '';
  bool solved = false;
  bool wrong = false;
  double f = 0; // ۰..۱
  final Stopwatch clock = Stopwatch();
  final List<List<int>> trace = <List<int>>[];
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      id = '';
      msg = '';
      f = 0;
      wrong = false;
      solved = false;
      trace.clear();
      clock
        ..stop()
        ..reset();
    });
    await _fetch();
  }

  Future<void> _fetch() async {
    final r = await TradeApi.get('/api/wallet/captcha');
    if (!mounted) return;
    if (!r.ok) {
      setState(() {
        loading = false;
        msg = r.error == 'net' ? 'اتصال برقرار نشد.' : (r.error == 'not_verified' ? 'ابتدا احراز هویت را کامل کن.' : (r.error == 'rate' ? 'درخواست‌ها زیاد است؛ کمی بعد دوباره امتحان کن.' : 'پازل ساخته نشد (${r.error}).'));
      });
      return;
    }
    final d = r.data!;
    setState(() {
      id = '${d['id']}';
      tx = (d['tx'] as num).toInt();
      ty = (d['ty'] as num).toInt();
      seed = (d['seed'] as num).toInt();
      loading = false;
    });
  }

  Path _path(double left, double top) {
    final body = Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(left, top, pc, pc), const Radius.circular(9)));
    final knob = Path()..addOval(Rect.fromCircle(center: Offset(left + pc + 1, top + pc / 2), radius: 9));
    return ui.Path.combine(ui.PathOperation.union, body, knob);
  }

  double get _range => sw - pw;
  double get _holeLeft => tx / 1000 * _range;
  double get _holeTop => ty / 1000 * (sh - pc);

  void _start() {
    if (solved || loading || id.isEmpty) return;
    trace.clear();
    clock
      ..reset()
      ..start();
    setState(() {
      wrong = false;
      msg = '';
    });
  }

  void _update(double dx) {
    if (solved || loading || id.isEmpty) return;
    final nf = (f + dx / (sw - handle)).clamp(0.0, 1.0);
    final xi = (nf * 1000).round();
    if (trace.length < 150 && (trace.isEmpty || trace.last[0] != xi)) trace.add(<int>[xi, clock.elapsedMilliseconds]);
    setState(() => f = nf);
  }

  void _end() {
    if (solved || loading || id.isEmpty) return;
    clock.stop();
    final ms = clock.elapsedMilliseconds;
    final xi = (f * 1000).round();
    final good = (xi - tx).abs() <= 18;
    if (!good) {
      _fail('جور نشد؛ دوباره امتحان کن.');
      return;
    }
    // خیلی سریع یا بدون حرکت واقعی: مشکوک؛ سرور هم رد می‌کند، پس همین‌جا از نو
    final distinct = trace.map((e) => e[0]).toSet().length;
    if (ms < 500 || trace.length < 7 || distinct < 5) {
      _fail('کمی آرام‌تر و با دقت بکش.');
      return;
    }
    trace.add(<int>[xi, ms]);
    setState(() {
      solved = true;
      msg = 'عالی! تأیید شد ✅';
    });
    _t = Timer(const Duration(milliseconds: 550), () {
      if (mounted) Navigator.of(context).pop(_CapResult(id, xi, ms, List<List<int>>.from(trace)));
    });
  }

  void _fail(String text) {
    HapticFeedback.mediumImpact();
    setState(() {
      wrong = true;
      msg = text;
    });
    _t?.cancel();
    _t = Timer(const Duration(milliseconds: 500), () {
      if (mounted) {
        setState(() {
          f = 0;
          wrong = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final hole = _path(_holeLeft, _holeTop);
    final pieceLeft = f * _range;
    final dx = pieceLeft - _holeLeft;
    final borderColor = solved ? gTeal : (wrong ? Colors.redAccent : gLine);
    return Directionality(
      textDirection: gDir,
      child: Dialog(
        backgroundColor: gPanel,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              const Icon(Icons.shield_moon_rounded, color: gGold),
              const SizedBox(width: 8),
              const Expanded(child: Text('تأیید ربات نبودن', style: TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 17))),
              IconButton(onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close_rounded, color: gMuted)),
            ]),
            const Text('قطعهٔ پازل را با اسلایدر بکش و در جای خالی بگذار.', style: TextStyle(color: gMuted, fontSize: 12.5)),
            const SizedBox(height: 12),
            if (loading)
              const SizedBox(width: sw, height: sh + 70, child: Center(child: CircularProgressIndicator(color: gGold)))
            else if (id.isEmpty)
              SizedBox(
                width: sw,
                height: sh + 70,
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(msg, textAlign: TextAlign.center, style: const TextStyle(color: Colors.orangeAccent)),
                  const SizedBox(height: 12),
                  FilledButton(style: FilledButton.styleFrom(backgroundColor: gGold, foregroundColor: gBg), onPressed: _load, child: const Text('تلاش دوباره', style: TextStyle(fontWeight: FontWeight.w900))),
                ]),
              )
            else ...[
              Container(
                width: sw + 4,
                height: sh + 4,
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: borderColor, width: 2)),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(11),
                  child: SizedBox(
                    width: sw,
                    height: sh,
                    child: Stack(children: [
                      Positioned.fill(child: CustomPaint(painter: _ScenePainter(seed))),
                      Positioned.fill(child: CustomPaint(painter: _HolePainter(hole))),
                      Positioned.fill(child: CustomPaint(painter: _PiecePainter(seed, hole, dx, solved))),
                    ]),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              // اسلایدر: دستگیره را بکش
              SizedBox(
                width: sw,
                height: handle,
                child: Stack(children: [
                  Positioned.fill(
                    child: Container(
                      decoration: BoxDecoration(color: const Color(0xff0a1c29), borderRadius: BorderRadius.circular(handle / 2), border: Border.all(color: borderColor)),
                      alignment: Alignment.center,
                      child: Text(solved ? 'تأیید شد' : 'بکش ←', style: const TextStyle(color: gMuted, fontWeight: FontWeight.w700)),
                    ),
                  ),
                  Positioned(
                    left: f * (sw - handle),
                    top: 0,
                    child: GestureDetector(
                      onHorizontalDragStart: (_) => _start(),
                      onHorizontalDragUpdate: (d) => _update(d.delta.dx),
                      onHorizontalDragEnd: (_) => _end(),
                      onHorizontalDragCancel: () {
                        if (!solved) setState(() => f = 0);
                      },
                      child: Container(
                        width: handle,
                        height: handle,
                        decoration: BoxDecoration(color: solved ? gTeal : gGold, shape: BoxShape.circle, boxShadow: const <BoxShadow>[BoxShadow(color: Color(0x55000000), blurRadius: 6)]),
                        child: Icon(solved ? Icons.check_rounded : Icons.drag_indicator_rounded, color: gBg, size: 26),
                      ),
                    ),
                  ),
                ]),
              ),
              SizedBox(height: 26, child: Center(child: Text(msg, style: TextStyle(color: solved ? gTeal : Colors.orangeAccent, fontSize: 12.5)))),
              TextButton.icon(onPressed: solved ? null : _load, icon: const Icon(Icons.refresh_rounded, size: 18, color: gMuted), label: const Text('پازل دیگر', style: TextStyle(color: gMuted))),
            ],
          ]),
        ),
      ),
    );
  }
}

/// تصویر پازل: کاملاً از روی seed ساخته می‌شود (بدون فایل تصویر).
class _ScenePainter extends CustomPainter {
  _ScenePainter(this.seed);
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.Random(seed);
    final h = r.nextDouble() * 360;
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: <Color>[HSVColor.fromAHSV(1, h, .55, .95).toColor(), HSVColor.fromAHSV(1, (h + 80) % 360, .75, .55).toColor()]).createShader(rect),
    );
    for (var i = 0; i < 20; i++) {
      final c = HSVColor.fromAHSV(.5 + r.nextDouble() * .35, (h + r.nextDouble() * 200) % 360, .4 + r.nextDouble() * .5, .55 + r.nextDouble() * .45).toColor();
      final p = Paint()..color = c;
      final cx = r.nextDouble() * size.width, cy = r.nextDouble() * size.height, s = 12 + r.nextDouble() * 34;
      switch (r.nextInt(3)) {
        case 0:
          canvas.drawCircle(Offset(cx, cy), s * .7, p);
          break;
        case 1:
          canvas.save();
          canvas.translate(cx, cy);
          canvas.rotate(r.nextDouble() * math.pi);
          canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: s * 1.4, height: s), const Radius.circular(6)), p);
          canvas.restore();
          break;
        default:
          final t = Path()
            ..moveTo(cx, cy - s * .8)
            ..lineTo(cx + s * .8, cy + s * .6)
            ..lineTo(cx - s * .8, cy + s * .6)
            ..close();
          canvas.drawPath(t, p);
      }
    }
    final line = Paint()
      ..color = Colors.white.withValues(alpha: .28)
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke;
    for (var i = 0; i < 6; i++) {
      final y = r.nextDouble() * size.height;
      canvas.drawLine(Offset(0, y), Offset(size.width, y + (r.nextDouble() - .5) * 60), line);
    }
  }

  @override
  bool shouldRepaint(covariant _ScenePainter old) => old.seed != seed;
}

class _HolePainter extends CustomPainter {
  _HolePainter(this.hole);
  final Path hole;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(hole, Paint()..color = Colors.black.withValues(alpha: .6));
    canvas.drawPath(
      hole,
      Paint()
        ..color = Colors.white.withValues(alpha: .7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
  }

  @override
  bool shouldRepaint(covariant _HolePainter old) => false;
}

class _PiecePainter extends CustomPainter {
  _PiecePainter(this.seed, this.hole, this.dx, this.ok);
  final int seed;
  final Path hole;
  final double dx;
  final bool ok;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(dx, 0);
    canvas.drawShadow(hole, Colors.black, 4, true);
    canvas.clipPath(hole);
    _ScenePainter(seed).paint(canvas, size);
    canvas.restore();
    canvas.drawPath(
      hole.shift(Offset(dx, 0)),
      Paint()
        ..color = ok ? const Color(0xff29e0ad) : Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant _PiecePainter old) => old.dx != dx || old.seed != seed || old.ok != ok;
}
