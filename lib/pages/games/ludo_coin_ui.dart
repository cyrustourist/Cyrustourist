import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../groups/group_ui.dart';
import 'game_texts.dart';

String ludoFmt(int n) {
  final s = '$n';
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

String ludoPlaceName(int place) {
  final fa = GameT.fa;
  switch (place) {
    case 1:
      return fa ? 'رتبهٔ نخست' : '1st place';
    case 2:
      return fa ? 'رتبهٔ دوم' : '2nd place';
    case 3:
      return fa ? 'رتبهٔ سوم' : '3rd place';
    default:
      return fa ? 'رتبهٔ چهارم' : '4th place';
  }
}

/// والتر مارکت «cyrustourist» که مثل یک سکه دور خودش می‌چرخد.
class LudoRotatingMark extends StatefulWidget {
  const LudoRotatingMark({super.key, this.fontSize = 22});
  final double fontSize;

  @override
  State<LudoRotatingMark> createState() => _LudoRotatingMarkState();
}

class _LudoRotatingMarkState extends State<LudoRotatingMark> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 4))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) {
          final a = _c.value * 2 * pi;
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.002)
              ..rotateY(a),
            child: ShaderMask(
              shaderCallback: (r) => const LinearGradient(colors: <Color>[Color(0xfffff1b8), Color(0xffffc83a), Color(0xffd98a00)]).createShader(r),
              child: Text(
                'cyrustourist',
                style: TextStyle(color: Colors.white, fontSize: widget.fontSize, fontWeight: FontWeight.w900, letterSpacing: 2),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// انتخاب نوع بازی: رایگان یا با سکه (ورودی‌ها و جایزهٔ رتبه‌ها از ورکر می‌آید).
class LudoModePicker extends StatelessWidget {
  const LudoModePicker({
    super.key,
    required this.loading,
    required this.stakes,
    required this.coins,
    required this.error,
    required this.onFree,
    required this.onStake,
  });

  final bool loading;
  final List<Map<String, dynamic>> stakes;
  final int coins;
  final String error;
  final VoidCallback onFree;
  final ValueChanged<int> onStake;

  @override
  Widget build(BuildContext context) {
    final fa = GameT.fa;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        Text(fa ? 'نوع بازی را انتخاب کنید' : 'Choose the game type', textAlign: TextAlign.center, style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 17)),
        const SizedBox(height: 12),
        _free(fa),
        const SizedBox(height: 14),
        Row(
          children: [
            const Expanded(child: Divider(color: Colors.white24)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(fa ? 'بازی با سکه 🪙  موجودی: ${ludoFmt(coins)}' : 'Coin game 🪙  Balance: ${ludoFmt(coins)}', style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w800, fontSize: 12.5)),
            ),
            const Expanded(child: Divider(color: Colors.white24)),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: const Color(0x22ffd23f), borderRadius: BorderRadius.circular(14), border: Border.all(color: gGold.withOpacity(0.5))),
          child: Text(
            fa
                ? 'جایزه: 🥇 نفر اول ۷۰٪ سود · 🥈 نفر دوم ۴۰٪ سود · 🥉 نفر سوم ۲۰٪ سود · نفر چهارم ورودی را از دست می‌دهد. سکهٔ ورودی هنگام شروع بازی از موجودی کم می‌شود.'
                : 'Prizes: 🥇 1st +70% · 🥈 2nd +40% · 🥉 3rd +20% · 4th loses the entry. The entry is deducted when the game starts.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 12.5, height: 1.8),
          ),
        ),
        const SizedBox(height: 10),
        if (loading) const Padding(padding: EdgeInsets.all(18), child: Center(child: CircularProgressIndicator(color: gGold))),
        if (!loading && stakes.isEmpty)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(fa ? 'جدول سکه‌ها بارگیری نشد (اینترنت یا ورود به حساب را بررسی کنید). بازی رایگان همچنان فعال است.' : 'Could not load the coin table. Free play is still available.', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, height: 1.8)),
          ),
        for (final s in stakes) _stakeTile(s, fa),
        if (error.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(error, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xffff8a8a), fontWeight: FontWeight.w800, height: 1.8)),
          ),
      ],
    );
  }

  Widget _free(bool fa) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onFree,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(18), border: Border.all(color: gGold, width: 2)),
        child: Row(
          children: [
            const Text('🎲', style: TextStyle(fontSize: 28)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(fa ? 'بازی رایگان' : 'Free game', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
                  Text(fa ? 'بدون ورودی و بدون سکه' : 'No entry, no coins', style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: gGold),
          ],
        ),
      ),
    );
  }

  Widget _stakeTile(Map<String, dynamic> s, bool fa) {
    final stake = (s['stake'] as num?)?.toInt() ?? 0;
    final pr = (s['prizes'] as List?)?.map((e) => (e as num).toInt()).toList() ?? <int>[(s['prize'] as num?)?.toInt() ?? 0];
    final ok = coins >= stake;
    return Opacity(
      opacity: ok ? 1 : 0.5,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => onStake(stake),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(16), border: Border.all(color: gLine)),
            child: Row(
              children: [
                Text('🪙 ${ludoFmt(stake)}', style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 16)),
                const Spacer(),
                Text(
                  [
                    if (pr.isNotEmpty) '🥇 ${ludoFmt(pr[0])}',
                    if (pr.length > 1) '🥈 ${ludoFmt(pr[1])}',
                    if (pr.length > 2) '🥉 ${ludoFmt(pr[2])}',
                  ].join('   '),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// شادباش لحظه‌ای وقتی همهٔ مهره‌های من به خانه رسید (حتی اگر بازی برای بقیه ادامه دارد).
class LudoFinishBanner extends StatefulWidget {
  const LudoFinishBanner({super.key, required this.place, required this.stake, required this.onClose});
  final int place;
  final int stake;
  final VoidCallback onClose;

  @override
  State<LudoFinishBanner> createState() => _LudoFinishBannerState();
}

class _LudoFinishBannerState extends State<LudoFinishBanner> {
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer(const Duration(seconds: 7), () {
      if (mounted) widget.onClose();
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fa = GameT.fa;
    final first = widget.place == 1;
    final medal = first ? '🥇' : (widget.place == 2 ? '🥈' : (widget.place == 3 ? '🥉' : '🏁'));
    final title = first ? (fa ? 'شادباش! رتبهٔ نخست را به دست آوردید' : 'Congratulations! You took 1st place') : (fa ? 'آفرین! ${ludoPlaceName(widget.place)} را به دست آوردید' : 'Well done! You finished in ${ludoPlaceName(widget.place)}');
    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
          child: GestureDetector(
            onTap: widget.onClose,
            child: Container(
              constraints: const BoxConstraints(maxWidth: 420),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              decoration: BoxDecoration(
                gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: <Color>[Color(0xff1b3f9a), Color(0xff0b1d55)]),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: const Color(0xfff0b53a), width: 2.5),
                boxShadow: const <BoxShadow>[BoxShadow(color: Color(0xaa000000), blurRadius: 18, offset: Offset(0, 6))],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('$medal 🎉', style: const TextStyle(fontSize: 34)),
                  const SizedBox(height: 4),
                  Text(title, textAlign: TextAlign.center, style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 16, height: 1.7)),
                  if (widget.stake > 0)
                    Text(fa ? 'جایزهٔ سکه پس از پایان بازی تسویه می‌شود' : 'Coins are settled when the game ends', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                  const SizedBox(height: 8),
                  const LudoRotatingMark(fontSize: 22),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// نتیجهٔ سکه‌ای پایان بازی: جشن 🎁 برای برنده‌ها، پیام کسر سکه برای بقیه.
class LudoResultCard extends StatelessWidget {
  const LudoResultCard({super.key, required this.place, required this.stake, required this.paid, required this.done, required this.refunded});
  final int place;
  final int stake;
  final int paid;
  final bool done;
  final bool refunded;

  @override
  Widget build(BuildContext context) {
    final fa = GameT.fa;
    if (stake <= 0) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(fa ? '${ludoPlaceName(place)} · بازی رایگان' : '${ludoPlaceName(place)} · free game', style: const TextStyle(color: Colors.white70, fontSize: 13)),
          if (place == 1) ...[const SizedBox(height: 6), const LudoRotatingMark(fontSize: 20)],
        ],
      );
    }
    if (refunded) {
      return Text(fa ? '↩️ بازی نامعتبر شد؛ سکهٔ ورودی به همه برگشت' : '↩️ The game was voided; entry coins were refunded', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, height: 1.8));
    }
    if (!done) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: gGold)),
          const SizedBox(width: 10),
          Text(fa ? 'در حال تسویهٔ سکه‌ها…' : 'Settling coins…', style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w800)),
        ],
      );
    }
    if (paid > 0) {
      return Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(color: const Color(0x33ffd23f), borderRadius: BorderRadius.circular(18), border: Border.all(color: gGold, width: 2)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('🎁', style: TextStyle(fontSize: 44)),
            const SizedBox(height: 2),
            Text(fa ? 'شادباش! برنده شدی' : 'Congratulations! You won', textAlign: TextAlign.center, style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 20)),
            Text(fa ? '${ludoPlaceName(place)} · 🪙 ${ludoFmt(paid)} سکه' : '${ludoPlaceName(place)} · 🪙 ${ludoFmt(paid)} coins', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17, height: 1.8)),
            const SizedBox(height: 8),
            const LudoRotatingMark(fontSize: 22),
          ],
        ),
      );
    }
    return Text(
      fa ? 'این بار نشد 💪\n🪙 ${ludoFmt(stake)} سکهٔ ورودی از موجودی شما کم شد' : 'Not this time 💪\n🪙 ${ludoFmt(stake)} entry coins were deducted from your balance',
      textAlign: TextAlign.center,
      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, height: 1.9),
    );
  }
}

/// بازیکنی که سه جانش تمام شده: پیام خروج از بازی (بازی برای بقیه ادامه دارد).
class LudoOutBanner extends StatelessWidget {
  const LudoOutBanner({super.key, required this.stake, required this.onClose});
  final int stake;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final fa = GameT.fa;
    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
          child: GestureDetector(
            onTap: onClose,
            child: Container(
              constraints: const BoxConstraints(maxWidth: 420),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              decoration: BoxDecoration(
                gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: <Color>[Color(0xff5a1620), Color(0xff2a0a10)]),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: const Color(0xffff5a5f), width: 2.5),
                boxShadow: const <BoxShadow>[BoxShadow(color: Color(0xaa000000), blurRadius: 18, offset: Offset(0, 6))],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [for (var i = 0; i < 3; i++) const Padding(padding: EdgeInsets.symmetric(horizontal: 3), child: Icon(Icons.favorite_border_rounded, color: Color(0x99ffffff), size: 28))]),
                  const SizedBox(height: 6),
                  Text(
                    fa ? 'سه جان شما تمام شد و از بازی خارج شدید' : 'You lost all 3 lives and are out of the game',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15.5, height: 1.7),
                  ),
                  if (stake > 0)
                    Text(
                      fa ? '🪙 ${ludoFmt(stake)} سکهٔ ورودی شما به استخر نقدینگی رفت' : '🪙 Your ${ludoFmt(stake)} entry coins went to the liquidity pool',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.7),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
