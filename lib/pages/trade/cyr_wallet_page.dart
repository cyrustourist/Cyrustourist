import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/referral_service.dart';
import '../games/game_api.dart';
import '../groups/group_ui.dart';
import '../profile/my_profile_page.dart';
import 'cyr_coin_info_page.dart';
import 'cyr_history_page.dart';
import 'cyr_market.dart';
import 'cyr_widgets.dart';
import 'stake_page.dart';
import 'trade_api.dart';

/// ولت CYR (سبک ولت‌های واقعی): جمع به دلار، ارسال، دریافت، سواپ دمو، استیک، تاریخچه، تنظیمات و فهرست قیمت.
class CyrWalletPage extends StatefulWidget {
  const CyrWalletPage({super.key});
  @override
  State<CyrWalletPage> createState() => _CyrWalletPageState();
}

class _CyrWalletPageState extends State<CyrWalletPage> {
  static const double feeRate = 0.0001; // ۰٫۰۱٪ از خود CYR
  static const List<String> allSyms = <String>['BTC', 'ETH', 'TON', 'DOGE'];
  static const Map<String, String> names = <String, String>{'BTC': 'بیت‌کوین', 'ETH': 'اتریوم', 'TON': 'گرام', 'DOGE': 'دوج‌کوین'};
  /// نماد نمایشی (کد داخلی TON برای قیمت زنده همان می‌ماند)
  static const Map<String, String> labels = <String, String>{'TON': 'GRAM'};
  static String label(String s) => labels[s] ?? s;
  /// صفحه هر ارز در CoinMarketCap
  static const Map<String, String> cmcUrls = <String, String>{
    'BTC': 'https://coinmarketcap.com/currencies/bitcoin/',
    'ETH': 'https://coinmarketcap.com/currencies/ethereum/',
    'DOGE': 'https://coinmarketcap.com/currencies/dogecoin/',
    'TON': 'https://coinmarketcap.com/currencies/toncoin/',
  };

  Future<void> _openCmc(String s) async {
    final u = cmcUrls[s];
    if (u == null) return;
    try {
      final ok = await launchUrl(Uri.parse(u), mode: LaunchMode.externalApplication);
      if (!ok && mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('باز کردن لینک ممکن نشد')));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('باز کردن لینک ممکن نشد')));
    }
  }

  Widget _coinLead(String s) {
    if (s == 'TON') return const _GramLogo(size: 42);
    return Container(
      width: 42,
      height: 42,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: colors[s], shape: BoxShape.circle),
      child: Text(s.substring(0, s.length > 3 ? 3 : s.length), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12)),
    );
  }
  static const Map<String, Color> colors = <String, Color>{'BTC': Color(0xfff7931a), 'ETH': Color(0xff627eea), 'TON': Color(0xff0098ea), 'DOGE': Color(0xffc2a633)};

  final CyrMarket m = CyrMarket.instance;
  List<String> watch = List<String>.from(allSyms);
  bool? verified; // null = هنوز از سرور نیامده

  @override
  void initState() {
    super.initState();
    m.addListener(_u);
    m.start();
    GameWallet.instance.addListener(_u);
    ReferralService.instance.init().then((_) => ReferralService.instance.refresh());
    ReferralService.instance.addListener(_u);
    _loadWatch();
    _loadMe();
  }

  void _u() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    m.removeListener(_u);
    m.stop();
    GameWallet.instance.removeListener(_u);
    ReferralService.instance.removeListener(_u);
    super.dispose();
  }

  Future<void> _loadWatch() async {
    try {
      final p = await SharedPreferences.getInstance();
      final l = p.getStringList('cyr_watch');
      if (l != null && mounted) setState(() => watch = l.where(allSyms.contains).toList());
    } catch (_) {}
  }

  Future<void> _saveWatch() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setStringList('cyr_watch', watch);
    } catch (_) {}
  }

  Future<void> _loadMe() async {
    final r = await TradeApi.get('/api/wallet/me');
    if (!mounted) return;
    if (r.ok) setState(() => verified = r.data!['verified'] == true);
  }

  /// همه‌ی کارهای مالی (ارسال، دریافت، سواپ، استیک) فقط بعد از احراز هویت (جیمیل یا شماره همراه).
  Future<bool> _guard() async {
    if (verified == null) await _loadMe();
    if (verified == null) return true; // ورکر هنوز مسیر ولت ندارد؛ کنترل هویت فعلاً سمت خود سرور است
    if (verified == true) return true;
    if (!mounted) return false;
    await showDialog<void>(
      context: context,
      builder: (c) => Directionality(
        textDirection: gDir,
        child: AlertDialog(
          backgroundColor: gPanel,
          title: const Text('احراز هویت لازم است', style: TextStyle(color: gGold, fontWeight: FontWeight.w900)),
          content: const Text('برای ارسال، دریافت، سواپ و استیک سکه، شناسه کاربری را با جیمیل یا شماره همراه تأیید کن تا کد یکتای تو روی سرور ذخیره شود.', style: TextStyle(color: Colors.white, height: 1.8)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('بعداً', style: TextStyle(color: gMuted))),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: gGold, foregroundColor: gBg),
              onPressed: () {
                Navigator.pop(c);
                _openProfile();
              },
              child: const Text('تکمیل شناسه کاربری', style: TextStyle(fontWeight: FontWeight.w900)),
            ),
          ],
        ),
      ),
    );
    return false;
  }

  Future<void> _openProfile() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MyProfilePage()));
    await ReferralService.instance.refresh();
    await _loadMe();
  }

  Future<void> _sheet(Widget child) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: gPanel,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (c) => Directionality(
        textDirection: gDir,
        child: Padding(
          padding: EdgeInsets.fromLTRB(18, 18, 18, 18 + MediaQuery.of(c).viewInsets.bottom),
          child: SingleChildScrollView(child: child),
        ),
      ),
    );
  }

  // ------------------------------------------------------------ ارسال
  Future<void> _send() async {
    if (!await _guard()) return;
    if (verified == null) {
      if (mounted) gToast(context, 'ارسال سکه به‌زودی فعال می‌شود.');
      return;
    }
    final to = TextEditingController();
    final amt = TextEditingController();
    bool busy = false;
    String err = '';
    if (!mounted) return;
    await _sheet(StatefulBuilder(builder: (c, setS) {
      final a = int.tryParse(amt.text.trim()) ?? 0;
      final fee = a > 0 ? (a * feeRate).ceil().clamp(1, 1 << 40) : 0;
      return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('ارسال سکه CYR', style: TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 17)),
        const SizedBox(height: 12),
        TextField(
          controller: to,
          textDirection: TextDirection.ltr,
          style: const TextStyle(color: Colors.white),
          decoration: _dec('شناسه یکتای گیرنده (مثلاً Cyrus123456)'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: amt,
          keyboardType: TextInputType.number,
          onChanged: (_) => setS(() {}),
          style: const TextStyle(color: Colors.white),
          decoration: _dec('تعداد سکه'),
        ),
        const SizedBox(height: 10),
        Text('موجودی: ${m.coins}  ·  کارمزد ۰٫۰۱٪: $fee سکه (از CYR کسر می‌شود)\nجمع کسر از تو: ${a + fee} سکه  ≈ ${CyrMarket.usd(m.usdOf(a + fee))}', style: const TextStyle(color: gMuted, fontSize: 12.5, height: 1.8)),
        if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(err, style: const TextStyle(color: Colors.orangeAccent, fontSize: 12.5))),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            style: FilledButton.styleFrom(backgroundColor: gGold, foregroundColor: gBg, padding: const EdgeInsets.symmetric(vertical: 14)),
            onPressed: busy
                ? null
                : () async {
                    final code = to.text.trim();
                    if (code.length < 4 || a <= 0) {
                      setS(() => err = 'شناسه گیرنده و تعداد سکه را درست وارد کن.');
                      return;
                    }
                    if (a + fee > m.coins) {
                      setS(() => err = 'موجودی کافی نیست.');
                      return;
                    }
                    setS(() {
                      busy = true;
                      err = '';
                    });
                    final r = await TradeApi.post('/api/wallet/send', <String, dynamic>{'to_code': code, 'amount': a, 'client_id': TradeApi.newId()});
                    if (r.ok) {
                      await GameWallet.instance.refresh();
                      if (c.mounted) Navigator.pop(c);
                      if (mounted) gToast(context, 'ارسال شد؛ $a سکه برای $code');
                    } else {
                      setS(() {
                        busy = false;
                        err = _sendErr(r.error);
                      });
                      if (r.error == 'not_verified') {
                        if (c.mounted) Navigator.pop(c);
                        verified = false;
                        await _guard();
                      }
                    }
                  },
            child: busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('تأیید و ارسال', style: TextStyle(fontWeight: FontWeight.w900)),
          ),
        ),
      ]);
    }));
  }

  String _sendErr(String e) {
    switch (e) {
      case 'net':
        return 'اتصال اینترنت یا سرور برقرار نیست.';
      case 'no_coins':
        return 'موجودی کافی نیست.';
      case 'no_such_code':
        return 'این شناسه پیدا نشد.';
      case 'self':
        return 'به خودت نمی‌شود ارسال کرد.';
      case 'recipient_unverified':
        return 'گیرنده هنوز احراز هویت نکرده است.';
      case 'not_verified':
        return 'احراز هویت تو کامل نیست.';
      default:
        return 'ارسال انجام نشد ($e).';
    }
  }

  InputDecoration _dec(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: gMuted, fontSize: 13),
        filled: true,
        fillColor: gBg,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: gLine)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: gLine)),
      );

  // ------------------------------------------------------------ دریافت
  Future<void> _receive() async {
    if (!await _guard()) return;
    final code = ReferralService.instance.code;
    if (code.isEmpty) {
      if (mounted) gToast(context, 'کد یکتا هنوز از سرور نیامده؛ چند ثانیه بعد دوباره امتحان کن.');
      return;
    }
    final link = 'http://cafebazaar.ir/app/?id=cyrustourist.ir.app&ref=$code';
    final text = 'سایروس توریست را نصب کن؛ سفر، بازی و گروه‌های گردشگری در یک برنامه 🎲♟️\nدانلود از بازار:\n$link\nکد معرف من: $code';
    if (!mounted) return;
    await _sheet(Column(mainAxisSize: MainAxisSize.min, children: [
      const Text('دریافت سکه', style: TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 17)),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
        child: QrImageView(data: link, size: 190),
      ),
      const SizedBox(height: 12),
      Text(code, textDirection: TextDirection.ltr, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 22)),
      const SizedBox(height: 4),
      const Text('شناسه یکتای تو؛ برای دوستت بفرست تا سکه برایت بفرستد', textAlign: TextAlign.center, style: TextStyle(color: gMuted, fontSize: 12.5)),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: gGold, side: const BorderSide(color: gGold), padding: const EdgeInsets.symmetric(vertical: 12)),
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: const Text('کپی شناسه'),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: code));
              if (mounted) gToast(context, 'شناسه کپی شد');
            },
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: gGold, foregroundColor: gBg, padding: const EdgeInsets.symmetric(vertical: 12)),
            icon: const Icon(Icons.share_rounded, size: 18),
            label: const Text('اشتراک‌گذاری', style: TextStyle(fontWeight: FontWeight.w900)),
            onPressed: () => Share.share(text, subject: 'سایروس توریست'),
          ),
        ),
      ]),
    ]));
  }

  // ------------------------------------------------------------ سواپ دمو
  Future<void> _swap() async {
    if (!await _guard()) return;
    final amt = TextEditingController(text: '1000');
    String to = 'BTC';
    if (!mounted) return;
    await _sheet(StatefulBuilder(builder: (c, setS) {
      final a = double.tryParse(amt.text.trim()) ?? 0;
      final fee = a * feeRate;
      final price = m.prices[to] ?? 0;
      final out = price > 0 ? (a - fee) * m.cyrUsd / price : 0;
      return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('سواپ (دمو)', style: TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 17)),
        const SizedBox(height: 4),
        const Text('فقط شبیه‌سازی آموزشی است؛ موجودی واقعی تغییر نمی‌کند.', style: TextStyle(color: gMuted, fontSize: 12.5)),
        const SizedBox(height: 12),
        TextField(controller: amt, keyboardType: TextInputType.number, onChanged: (_) => setS(() {}), style: const TextStyle(color: Colors.white), decoration: _dec('تعداد CYR')),
        const SizedBox(height: 10),
        Wrap(spacing: 8, children: [
          for (final s in allSyms)
            ChoiceChip(
              label: Text(label(s)),
              selected: to == s,
              selectedColor: gGold,
              labelStyle: TextStyle(color: to == s ? gBg : Colors.white, fontWeight: FontWeight.w800),
              backgroundColor: gBg,
              onSelected: (_) => setS(() => to = s),
            ),
        ]),
        const SizedBox(height: 12),
        Text('کارمزد ۰٫۰۱٪: ${fee.toStringAsFixed(2)} CYR (از خود CYR کسر می‌شود)\nدریافت تقریبی: ${price > 0 ? out.toStringAsPrecision(6) : '—'} ${label(to)}', textDirection: TextDirection.rtl, style: const TextStyle(color: Colors.white, height: 1.9)),
      ]);
    }));
  }

  // ------------------------------------------------------------ فهرست قیمت‌ها و تنظیمات
  Future<void> _pickWatch() async {
    await _sheet(StatefulBuilder(builder: (c, setS) {
      return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('قیمت‌هایی که می‌خواهی ببینی', style: TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 17)),
        const SizedBox(height: 8),
        for (final s in allSyms)
          CheckboxListTile(
            value: watch.contains(s),
            activeColor: gGold,
            checkColor: gBg,
            title: Text('${names[s]} (${label(s)})', style: const TextStyle(color: Colors.white)),
            onChanged: (v) {
              setS(() {});
              setState(() {
                if (v == true) {
                  if (!watch.contains(s)) watch.add(s);
                } else {
                  watch.remove(s);
                }
              });
              _saveWatch();
            },
          ),
      ]);
    }));
  }

  Future<void> _settings() async {
    await _sheet(Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('تنظیمات ولت', style: TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 17)),
      const SizedBox(height: 8),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(verified == true ? Icons.verified_rounded : Icons.shield_outlined, color: verified == true ? gTeal : gGold),
        title: const Text('احراز هویت', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
        subtitle: Text(verified == true ? 'تأیید شده' : 'تکمیل نشده؛ با جیمیل یا شماره همراه تأیید کن', style: const TextStyle(color: gMuted, fontSize: 12.5)),
        trailing: const Icon(Icons.chevron_left_rounded, color: gGold),
        onTap: () {
          Navigator.pop(context);
          _openProfile();
        },
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.tune_rounded, color: gGold),
        title: const Text('قیمت‌های نمایشی', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
        subtitle: const Text('انتخاب ارزهایی که قیمت زنده‌شان دیده شود', style: TextStyle(color: gMuted, fontSize: 12.5)),
        onTap: () {
          Navigator.pop(context);
          _pickWatch();
        },
      ),
    ]));
  }

  // ------------------------------------------------------------ ساخت صفحه
  Widget _action(IconData icon, String label, VoidCallback onTap) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Column(children: [
          Container(
            width: 58,
            height: 58,
            decoration: const BoxDecoration(color: Color(0xff12303f), shape: BoxShape.circle),
            child: Icon(icon, color: Colors.white, size: 26),
          ),
          const SizedBox(height: 6),
          Text(label, style: const TextStyle(color: gMuted, fontWeight: FontWeight.w700, fontSize: 12.5)),
        ]),
      ),
    );
  }

  Widget _row(Widget lead, String title, String sub, String right1, String right2) {
    return Container(
      margin: const EdgeInsets.only(bottom: 1),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: const BoxDecoration(color: gPanel, border: Border(bottom: BorderSide(color: gBg, width: 1.5))),
      child: Row(children: [
        lead,
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15)),
            Text(sub, textDirection: TextDirection.ltr, style: const TextStyle(color: gMuted, fontSize: 12.5)),
          ]),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(right1, textDirection: TextDirection.ltr, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15)),
          if (right2.isNotEmpty) Text(right2, textDirection: TextDirection.ltr, style: const TextStyle(color: gMuted, fontSize: 12.5)),
        ]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final coins = m.coins;
    final code = ReferralService.instance.code;
    return Directionality(
      textDirection: gDir,
      child: Scaffold(
        backgroundColor: gBg,
        appBar: AppBar(
          backgroundColor: gBg,
          elevation: 0,
          centerTitle: true,
          iconTheme: const IconThemeData(color: gGold),
          title: const Text('ولت', style: TextStyle(color: gGold, fontWeight: FontWeight.w900)),
          actions: [
            IconButton(tooltip: 'تاریخچه', icon: const Icon(Icons.history_rounded, color: gGold), onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CyrHistoryPage()))),
            IconButton(tooltip: 'تنظیمات', icon: const Icon(Icons.settings_rounded, color: gGold), onPressed: _settings),
          ],
        ),
        body: RefreshIndicator(
          color: gGold,
          onRefresh: () async {
            await m.refresh();
            await GameWallet.instance.refresh();
            await _loadMe();
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 30),
            children: [
              const SizedBox(height: 8),
              Center(child: Text(CyrMarket.usd(m.usdOf(coins)), textDirection: TextDirection.ltr, style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w900))),
              Center(child: Text('≈ ${CyrMarket.toman(m.tomanOf(coins))}', style: const TextStyle(color: gMuted, fontSize: 13))),
              const SizedBox(height: 4),
              Center(
                child: Text(code.isEmpty ? 'شناسه یکتا: —' : 'شناسه یکتا: $code', textDirection: TextDirection.ltr, style: const TextStyle(color: gMuted, fontSize: 12.5)),
              ),
              const SizedBox(height: 18),
              Row(children: [
                _action(Icons.arrow_upward_rounded, 'ارسال', _send),
                _action(Icons.arrow_downward_rounded, 'دریافت', _receive),
                _action(Icons.swap_vert_rounded, 'سواپ', _swap),
                _action(Icons.savings_rounded, 'استیک', () async {
                  if (!await _guard()) return;
                  if (!mounted) return;
                  await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const StakePage()));
                  await GameWallet.instance.refresh();
                }),
              ]),
              const SizedBox(height: 20),
              Row(children: [
                const Text('دارایی‌ها', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
                const Spacer(),
                TextButton.icon(onPressed: _pickWatch, icon: const Icon(Icons.tune_rounded, color: gMuted, size: 18), label: const Text('مدیریت', style: TextStyle(color: gMuted))),
              ]),
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: Column(children: [
                  InkWell(
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CyrCoinInfoPage())),
                    child: _row(const CyrCoin(size: 42), 'سکه CYR', CyrMarket.usd(m.cyrUsd), '$coins', CyrMarket.usd(m.usdOf(coins))),
                  ),
                  for (final s in watch)
                    InkWell(
                      onTap: () => _openCmc(s),
                      child: _row(
                        _coinLead(s),
                        names[s] ?? s,
                        m.prices[s] == null ? '—' : CyrMarket.usd(m.prices[s]!),
                        'نمایشی',
                        '',
                      ),
                    ),
                ]),
              ),
              if (!m.live)
                const Padding(padding: EdgeInsets.only(top: 10), child: Text('اتصال به قیمت زنده برقرار نیست؛ مقدارهای پیش‌فرض نمایش داده می‌شود.', style: TextStyle(color: Colors.orangeAccent, fontSize: 12))),
            ],
          ),
        ),
      ),
    );
  }
}

/// لوگوی گرام: دایره‌ی گرادیانی با حرف G و حلقه‌ی روشن
class _GramLogo extends StatelessWidget {
  final double size;
  const _GramLogo({this.size = 42});
  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xff19d3a2), Color(0xff0a6cff)]),
        border: Border.all(color: Colors.white.withOpacity(0.85), width: size * 0.05),
        boxShadow: [BoxShadow(color: const Color(0xff19d3a2).withOpacity(0.35), blurRadius: size * 0.3)],
      ),
      child: Text('G', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: size * 0.55, height: 1.0)),
    );
  }
}
