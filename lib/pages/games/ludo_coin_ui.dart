import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../groups/group_ui.dart';
import 'game_api.dart';
import 'game_fx.dart';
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
                ? 'بازی با اولین برنده تمام می‌شود 🏆 فقط نفر اول جایزه می‌گیرد: ورودی خودش + ۴۰٪ سود. سکهٔ ورودی سه نفر دیگر به استخر نقدینگی می‌رود و ۰٫۰۱٪ آن سوزانده می‌شود. هر بازیکن ۳ جان ❤️ دارد؛ هر بار تمام‌شدن مهلت نوبت یک جان کم می‌شود و با تمام‌شدن جان‌ها از بازی بیرون می‌شود. سکهٔ ورودی هنگام شروع بازی از موجودی کم می‌شود.'
                : 'The game ends when the first player wins 🏆 Only 1st place is paid: own entry + 40% profit. The other three entries go to the liquidity pool and 0.01% of it is burned. Each player has 3 lives ❤️; every turn timeout costs one life and at zero you are out. The entry is deducted when the game starts.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 12.5, height: 1.8),
          ),
        ),
        const SizedBox(height: 10),
        const LudoPoolChart(),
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
                  pr.isNotEmpty ? '🥇 ${ludoFmt(pr[0])}' : '',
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
            Text(fa ? '${ludoPlaceName(place)} · پاداش شما' : '${ludoPlaceName(place)} · your reward', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16, height: 1.8)),
            LudoCoinCount(coins: paid),
            const SizedBox(height: 8),
            const LudoRotatingMark(fontSize: 22),
            const SizedBox(height: 8),
            const LudoPoolChart(compact: true),
          ],
        ),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          fa ? 'این بار نشد 💪\n🪙 ${ludoFmt(stake)} سکهٔ ورودی شما به استخر نقدینگی رفت' : 'Not this time 💪\n🪙 Your ${ludoFmt(stake)} entry coins went to the liquidity pool',
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, height: 1.9),
        ),
        const SizedBox(height: 8),
        const LudoPoolChart(compact: true),
      ],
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


// ===================================================================== ADMIN 90

/// شمارندهٔ پاداش: عدد از صفر تا مقدار پاداش بالا می‌رود (دریافت سکه با پاداش).
class LudoCoinCount extends StatelessWidget {
  const LudoCoinCount({super.key, required this.coins});
  final int coins;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: coins.toDouble()),
      duration: const Duration(milliseconds: 2200),
      curve: Curves.easeOutCubic,
      builder: (_, v, __) => Text(
        '+${ludoFmt(v.round())} 🪙',
        textAlign: TextAlign.center,
        style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 30, height: 1.4, shadows: <Shadow>[Shadow(color: Color(0xaa000000), blurRadius: 8)]),
      ),
    );
  }
}

/// هشدار از دست رفتن یک جان (وقتی مهلت نوبت تمام می‌شود).
class LudoLifeAlert extends StatelessWidget {
  const LudoLifeAlert({super.key, required this.left});
  final int left;

  @override
  Widget build(BuildContext context) {
    final fa = GameT.fa;
    return IgnorePointer(
      child: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 64, 14, 0),
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: 1),
              duration: const Duration(milliseconds: 500),
              curve: Curves.elasticOut,
              builder: (_, v, child) => Transform.scale(scale: 0.7 + 0.3 * v, child: Opacity(opacity: v.clamp(0.0, 1.0).toDouble(), child: child)),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 420),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: <Color>[Color(0xff7a2a12), Color(0xff3a1208)]),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xffffa24a), width: 2.5),
                  boxShadow: const <BoxShadow>[BoxShadow(color: Color(0xaa000000), blurRadius: 16, offset: Offset(0, 6))],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text('⏰', style: TextStyle(fontSize: 24)),
                        const SizedBox(width: 8),
                        for (var i = 0; i < 3; i++)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: Icon(i < left ? Icons.favorite_rounded : Icons.favorite_border_rounded, color: i < left ? const Color(0xffff3b4a) : const Color(0x99ffffff), size: 28),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      fa ? 'مهلت نوبتت تمام شد! یک جان از دست رفت' : 'Your turn timed out! You lost a life',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15, height: 1.7),
                    ),
                    Text(
                      fa ? 'جان باقی‌مانده: $left از ۳ · با تمام‌شدن جان‌ها از بازی بیرون می‌شوی' : 'Lives left: $left of 3 · at zero you are out of the game',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.7),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// جشن برنده: آتش‌بازی + بارش سکه + آهنگ شادی.
class LudoVictoryFx extends StatefulWidget {
  const LudoVictoryFx({super.key});

  @override
  State<LudoVictoryFx> createState() => _LudoVictoryFxState();
}

class _LudoVictoryFxState extends State<LudoVictoryFx> with SingleTickerProviderStateMixin {
  static const double _cycle = 9.0;
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 9))..repeat();
  final List<Timer> _ts = <Timer>[];
  final Random _r = Random(11);
  // هر ترکیدن: [زمان شروع، x، y، رنگ، تعداد ذره، شعاع]
  late final List<List<double>> _bursts = List<List<double>>.generate(
    9,
    (i) => <double>[i * 0.95 + _r.nextDouble() * 0.3, 0.12 + _r.nextDouble() * 0.76, 0.12 + _r.nextDouble() * 0.38, _r.nextInt(7).toDouble(), 26 + _r.nextInt(14).toDouble(), _r.nextDouble()],
  );
  // هر سکه: [x، سرعت (۲ یا ۳)، فاز، اندازه]
  late final List<List<double>> _coins = List<List<double>>.generate(
    22,
    (_) => <double>[_r.nextDouble(), (2 + _r.nextInt(2)).toDouble(), _r.nextDouble(), 12 + _r.nextDouble() * 10],
  );

  @override
  void initState() {
    super.initState();
    _ts.add(Timer(const Duration(milliseconds: 600), () {
      if (mounted) GameFx.joy();
    }));
    for (final ms in <int>[250, 1200, 2100, 3000, 3900, 4800]) {
      _ts.add(Timer(Duration(milliseconds: ms), () {
        if (mounted) GameFx.boom();
      }));
    }
  }

  @override
  void dispose() {
    for (final t in _ts) {
      t.cancel();
    }
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) => CustomPaint(size: Size.infinite, painter: _LudoFireworksPainter(_c.value * _cycle, _bursts, _coins)),
    );
  }
}

class _LudoFireworksPainter extends CustomPainter {
  const _LudoFireworksPainter(this.t, this.bursts, this.coins);
  final double t;
  final List<List<double>> bursts;
  final List<List<double>> coins;
  static const List<Color> _cols = <Color>[Color(0xffffd23f), Color(0xffff5a5a), Color(0xff4fc3f7), Color(0xff7cfc8a), Color(0xffff9800), Color(0xffd36bff), Colors.white];

  @override
  void paint(Canvas canvas, Size size) {
    for (final b in bursts) {
      var a = (t - b[0]) % 9.0;
      if (a < 0) a += 9.0;
      final cx = b[1] * size.width;
      final cy = b[2] * size.height;
      final col = _cols[b[3].toInt() % _cols.length];
      if (a < 0.45) {
        final k = Curves.easeOut.transform(a / 0.45);
        final y = size.height - (size.height - cy) * k;
        canvas.drawLine(Offset(cx, y + 26), Offset(cx, y), Paint()..color = const Color(0xccffffff)..strokeWidth = 2.5..strokeCap = StrokeCap.round);
        continue;
      }
      final e = a - 0.45;
      if (e > 2.0) continue;
      final k = e / 2.0;
      final fade = (1 - k).clamp(0.0, 1.0).toDouble();
      final n = b[4].toInt();
      final rad = 70 + b[5] * 70;
      final sp = Curves.easeOutCubic.transform(k);
      final p = Paint()
        ..color = col.withOpacity(fade)
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 2.2;
      for (var j = 0; j < n; j++) {
        final ang = j / n * 2 * pi;
        final dir = Offset(cos(ang), sin(ang));
        final o = Offset(cx + dir.dx * rad * sp, cy + dir.dy * rad * sp + 55 * k * k);
        canvas.drawCircle(o, 2.6 * fade + 0.6, p);
        canvas.drawLine(o, o - dir * (9 * fade), p);
      }
      if (e < 0.18) {
        canvas.drawCircle(Offset(cx, cy), 40 * (e / 0.18), Paint()..color = col.withOpacity(0.35 * (1 - e / 0.18)));
      }
    }
    // بارش سکه
    for (final c in coins) {
      final y = (((t / 9.0) * c[1] + c[2]) % 1.0) * (size.height + 40) - 20;
      final x = c[0] * size.width + sin(t * 2 + c[2] * 6.28) * 14;
      final s = c[3];
      final w = max(2.0, s * cos(t * 3 + c[2] * 6.28).abs());
      final rect = Rect.fromCenter(center: Offset(x, y), width: w, height: s);
      canvas.drawOval(rect, Paint()..color = const Color(0xffffc83a));
      canvas.drawOval(rect.deflate(min(w, s) * 0.18), Paint()..color = const Color(0xffffe58a));
      canvas.drawOval(rect, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.3..color = const Color(0xffb87400));
    }
  }

  @override
  bool shouldRepaint(covariant _LudoFireworksPainter old) => old.t != t;
}

/// نمودار استخر نقدینگی و سوزاندن (از ورکر: GET /api/ludo/pool_log).
class LudoPoolChart extends StatefulWidget {
  const LudoPoolChart({super.key, this.compact = false});
  final bool compact;

  @override
  State<LudoPoolChart> createState() => _LudoPoolChartState();
}

class _LudoPoolChartState extends State<LudoPoolChart> {
  bool _loading = true;
  int _pool = 0;
  int _burned = 0;
  int _games = 0;
  List<double> _poolSeries = <double>[];
  List<double> _burnSeries = <double>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final j = await GameApi.get('/api/ludo/pool_log', <String, String>{'limit': '40'});
      if (!mounted) return;
      if (j == null || j['success'] != true) {
        setState(() => _loading = false);
        return;
      }
      final pts = (j['points'] as List?) ?? const <dynamic>[];
      setState(() {
        _pool = (j['pool'] as num?)?.toInt() ?? 0;
        _burned = (j['burned'] as num?)?.toInt() ?? 0;
        _games = (j['games'] as num?)?.toInt() ?? 0;
        _poolSeries = <double>[for (final p in pts) (((p as Map)['pool']) as num?)?.toDouble() ?? 0];
        _burnSeries = <double>[for (final p in pts) (((p as Map)['burned']) as num?)?.toDouble() ?? 0];
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _stat(String label, String value, Color c) {
    return Expanded(
      child: Column(
        children: [
          Text(value, style: TextStyle(color: c, fontWeight: FontWeight.w900, fontSize: widget.compact ? 13.5 : 16)),
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fa = GameT.fa;
    final h = widget.compact ? 46.0 : 70.0;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(color: const Color(0x2200000f), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white24)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(fa ? 'نمودار استخر نقدینگی و سکهٔ سوزانده‌شده' : 'Liquidity pool & burned coins', textAlign: TextAlign.center, style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 12.5)),
          const SizedBox(height: 6),
          Row(
            children: [
              _stat(fa ? 'استخر نقدینگی' : 'Pool', '🪙 ${ludoFmt(_pool)}', gGold),
              _stat(fa ? 'سوزانده‌شده' : 'Burned', '🔥 ${ludoFmt(_burned)}', const Color(0xffff8a4a)),
              _stat(fa ? 'بازی‌های تسویه‌شده' : 'Games', ludoFmt(_games), Colors.white),
            ],
          ),
          const SizedBox(height: 6),
          if (_loading)
            const Padding(padding: EdgeInsets.all(8), child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: gGold)))
          else if (_poolSeries.isEmpty)
            Padding(padding: const EdgeInsets.all(6), child: Text(fa ? 'هنوز بازی سکه‌ای تسویه نشده' : 'No settled coin game yet', style: const TextStyle(color: Colors.white54, fontSize: 12)))
          else ...[
            SizedBox(height: h, width: double.infinity, child: CustomPaint(painter: _LudoSeriesPainter(_poolSeries, gGold))),
            const SizedBox(height: 4),
            SizedBox(height: h * 0.6, width: double.infinity, child: CustomPaint(painter: _LudoSeriesPainter(_burnSeries, const Color(0xffff8a4a)))),
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                fa ? 'بالا: استخر نقدینگی · پایین: مجموع سکهٔ سوزانده‌شده (هر بازی ۰٫۰۱٪ از ورودی بازنده‌ها)' : 'Top: pool · Bottom: total burned (0.01% of losers\' entries per game)',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white54, fontSize: 10.5, height: 1.5),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _LudoSeriesPainter extends CustomPainter {
  const _LudoSeriesPainter(this.v, this.color);
  final List<double> v;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (v.isEmpty) return;
    final grid = Paint()..color = const Color(0x22ffffff)..strokeWidth = 1;
    for (var i = 0; i < 3; i++) {
      final y = size.height * i / 2;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    var lo = v.reduce(min);
    var hi = v.reduce(max);
    if (hi - lo < 1) {
      hi = lo + 1;
    }
    lo = max(0.0, lo - (hi - lo) * 0.1);
    final n = v.length;
    Offset pt(int i) {
      final x = n == 1 ? size.width / 2 : size.width * i / (n - 1);
      final y = size.height - 4 - (size.height - 8) * ((v[i] - lo) / (hi - lo));
      return Offset(x, y);
    }

    final line = Path()..moveTo(pt(0).dx, pt(0).dy);
    final area = Path()..moveTo(pt(0).dx, size.height)..lineTo(pt(0).dx, pt(0).dy);
    for (var i = 1; i < n; i++) {
      line.lineTo(pt(i).dx, pt(i).dy);
      area.lineTo(pt(i).dx, pt(i).dy);
    }
    area..lineTo(pt(n - 1).dx, size.height)..close();
    canvas.drawPath(area, Paint()..color = color.withOpacity(0.18));
    canvas.drawPath(line, Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 2.2..strokeJoin = StrokeJoin.round);
    canvas.drawCircle(pt(n - 1), 3.6, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _LudoSeriesPainter old) => old.v != v || old.color != color;
}
