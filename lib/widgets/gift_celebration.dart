import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../pages/games/game_wheel.dart' show wFa;
import '../pages/groups/group_ui.dart';
import '../services/referral_service.dart';

/// جشن هدیه: آتش‌بازی + شمارش سکه + دکمهٔ «ادامه».
/// هنگام باز شدن برنامه هدیه‌های منتظر (پاداش معرفی و هدیهٔ مدیر) را می‌گیرد و نشان می‌دهد.
class GiftCelebration {
  GiftCelebration._();

  static bool _busy = false;

  /// از صفحهٔ اصلی صدا زده می‌شود؛ اگر هدیه‌ای نبود هیچ چیز نشان نمی‌دهد.
  static Future<void> checkOnOpen(BuildContext? Function() ctx) async {
    await Future<void>.delayed(const Duration(seconds: 3));
    await checkNow(ctx, full: true);
  }

  static Timer? _poll;
  static BuildContext? Function()? _ctx;
  static bool _again = false;
  static Timer? _wakeT;

  /// پیام FCM «gift» رسید: یک ثانیه بعد هدیه‌ها را می‌گیرد (چند پیام پشت‌سرهم یکی می‌شود).
  static void wake() {
    final c = _ctx;
    if (c == null) return;
    _wakeT?.cancel();
    _wakeT = Timer(const Duration(seconds: 1), () => checkNow(c));
  }

  /// بررسی دوره‌ای هدیه‌ها (هر ۱۵ ثانیه) تا واریز مدیر بدون بستن و بازکردن برنامه نمایش داده شود.
  static void startWatching(BuildContext? Function() ctx) {
    _ctx = ctx;
    _poll?.cancel();
    // با وجود پوش لحظه‌ای، هر ۶۰ ثانیه هم یک بار به‌عنوان پشتیبان بررسی می‌شود (اگر پوش نرسید)
    _poll = Timer.periodic(const Duration(seconds: 60), (_) => checkNow(ctx));
  }

  static void stopWatching({bool dispose = false}) {
    _poll?.cancel();
    _poll = null;
    if (dispose) {
      _wakeT?.cancel();
      _ctx = null;
    }
  }

  /// یک بار هدیه‌های منتظر را می‌پرسد و در صورت وجود می‌گیرد و جشن می‌گیرد.
  /// full=true یعنی با refresh کامل (هنگام باز شدن)؛ در حالت دوره‌ای فقط یک درخواست سبک زده می‌شود.
  static Future<void> checkNow(BuildContext? Function() ctx, {bool full = false}) async {
    if (_busy) {
      _again = true; // وسط دریافت/نمایش هستیم؛ بعد از پایان دوباره بررسی می‌کنیم
      return;
    }
    _busy = true;
    try {
      final svc = ReferralService.instance;
      if (full) {
        if (!await svc.refresh() || svc.pending <= 0) return;
      } else {
        final n = await svc.peekPending();
        if (n <= 0) return;
      }
      // اگر صفحه‌ای برای نمایش جشن نیست، هدیه را نمی‌گیریم تا بعداً با جشن نمایش داده شود
      final c0 = ctx();
      if (c0 == null || !c0.mounted) return;
      final r = await svc.claim();
      if (r == null || r.coins <= 0) return;
      final c = ctx();
      if (c == null || !c.mounted) return;
      final welcome = r.kinds.contains('welcome');
      final invited = r.kinds.contains('ref_inviter');
      final deposit = r.kinds.contains('wallet_in');
      final only = r.kinds.toSet().length == 1;
      if (deposit && only) {
        // واریز از ولت یک کاربر دیگر: سکه هنگام ارسال به حساب اضافه شده؛ اینجا فقط جشن نشان داده می‌شود
        await show(c, r.coins, emoji: '💰', title: '💰🎁CYR واریز شد', subtitle: r.titles.take(3).join('\n'), footer: 'به ولت سایروس توریست اضافه شد');
      } else if (welcome && only) {
        await show(c, r.coins, title: '🎁 هدیهٔ خوش‌آمدگویی', subtitle: 'به سایروس توریست خوش آمدی!\nاین سکه‌ها هدیهٔ نصب برنامه است.');
      } else if (invited && only) {
        await show(c, r.coins, title: '🎉 شادباش! یک دوست را دعوت کردی', subtitle: 'دوستت با کد تو ثبت شد و سکهٔ معرفی به حسابت اضافه شد.');
      } else {
        final lines = <String>[
          if (welcome) 'هدیهٔ خوش‌آمدگویی',
          if (invited) 'یک دوست را دعوت کردی',
          ...r.titles.where((t) => t != 'هدیهٔ خوش‌آمدگویی' && !t.contains('دوست را دعوت کردی')).take(2),
        ];
        await show(c, r.coins, subtitle: lines.take(3).join('\n'));
      }
    } catch (_) {
    } finally {
      _busy = false;
      if (_again) {
        _again = false;
        final c = _ctx;
        if (c != null) Timer(const Duration(seconds: 1), () => checkNow(c));
      }
    }
  }

  static Future<void> show(BuildContext context, int coins, {String title = '🎁 هدیه برای تو!', String subtitle = '', String emoji = '🎁', String footer = 'به کیف سکه‌ات اضافه شد'}) {
    HapticFeedback.heavyImpact();
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black.withValues(alpha: .86),
      transitionDuration: const Duration(milliseconds: 350),
      pageBuilder: (_, __, ___) => _GiftView(coins: coins, title: title, subtitle: subtitle, emoji: emoji, footer: footer),
      transitionBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
    );
  }
}

class _Burst {
  _Burst(this.start, this.cx, this.cy, this.color, this.seed);
  final double start; // ثانیه
  final double cx, cy; // کسری از صفحه
  final Color color;
  final int seed;
}

class _GiftView extends StatefulWidget {
  const _GiftView({required this.coins, required this.title, required this.subtitle, this.emoji = '🎁', this.footer = 'به کیف سکه‌ات اضافه شد'});
  final int coins;
  final String title;
  final String subtitle;
  final String emoji;
  final String footer;

  @override
  State<_GiftView> createState() => _GiftViewState();
}

class _GiftViewState extends State<_GiftView> with TickerProviderStateMixin {
  static const double _period = 6.0;
  late final AnimationController _fx = AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat();
  late final AnimationController _count = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..forward();
  late final List<_Burst> _bursts;
  Timer? _beat;

  @override
  void initState() {
    super.initState();
    final r = math.Random(7);
    const cols = <Color>[Color(0xffffd36a), Color(0xffff5d73), Color(0xff4de1c1), Color(0xff6aa8ff), Color(0xffc77dff), Color(0xffffffff)];
    _bursts = <_Burst>[
      for (var i = 0; i < 14; i++) _Burst(i * (_period / 14), .15 + r.nextDouble() * .7, .12 + r.nextDouble() * .4, cols[i % cols.length], r.nextInt(1 << 30)),
    ];
    _beat = Timer.periodic(const Duration(milliseconds: 430), (_) => HapticFeedback.selectionClick());
    Timer(const Duration(milliseconds: 1900), () => _beat?.cancel());
  }

  @override
  void dispose() {
    _beat?.cancel();
    _fx.dispose();
    _count.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: gDir,
      child: Material(
        color: Colors.transparent,
        child: Stack(
          children: [
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _fx,
                builder: (_, __) => CustomPaint(painter: _FireworksPainter(_bursts, _fx.value * _period, _period)),
              ),
            ),
            Center(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 28),
                padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
                decoration: BoxDecoration(
                  color: gPanel.withValues(alpha: .95),
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: gGold, width: 1.8),
                  boxShadow: const <BoxShadow>[BoxShadow(color: Color(0x66ffd36a), blurRadius: 36)],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TweenAnimationBuilder<double>(
                      tween: Tween<double>(begin: .3, end: 1),
                      duration: const Duration(milliseconds: 700),
                      curve: Curves.elasticOut,
                      builder: (_, v, __) => Transform.scale(scale: v, child: Text(widget.emoji, style: const TextStyle(fontSize: 64))),
                    ),
                    const SizedBox(height: 6),
                    Text(widget.title, textAlign: TextAlign.center, style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 21)),
                    const SizedBox(height: 10),
                    AnimatedBuilder(
                      animation: _count,
                      builder: (_, __) {
                        final v = (widget.coins * Curves.easeOutCubic.transform(_count.value)).round();
                        return Text('+${wFa(v)} 🪙', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 40, shadows: <Shadow>[Shadow(color: Color(0xffffd36a), blurRadius: 18)]));
                      },
                    ),
                    if (widget.subtitle.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(widget.subtitle, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 13.5, height: 1.7)),
                    ],
                    const SizedBox(height: 4),
                    Text(widget.footer, style: const TextStyle(color: gMuted, fontSize: 12.5)),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: gGold, foregroundColor: gBg, padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('ادامه', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FireworksPainter extends CustomPainter {
  _FireworksPainter(this.bursts, this.t, this.period);
  final List<_Burst> bursts;
  final double t;
  final double period;

  @override
  void paint(Canvas canvas, Size size) {
    const life = 1.9;
    final p = Paint()..style = PaintingStyle.fill;
    for (final b in bursts) {
      var age = t - b.start;
      if (age < 0) age += period; // چرخهٔ بعدی
      if (age > life) continue;
      final r = math.Random(b.seed);
      final c = Offset(b.cx * size.width, b.cy * size.height);
      final fade = (1 - age / life).clamp(0.0, 1.0);
      for (var i = 0; i < 46; i++) {
        final a = r.nextDouble() * math.pi * 2;
        final sp = 70 + r.nextDouble() * 170;
        final pos = c + Offset(math.cos(a) * sp * age, math.sin(a) * sp * age + 90 * age * age);
        p.color = b.color.withValues(alpha: fade * (.55 + .45 * r.nextDouble()));
        canvas.drawCircle(pos, 1.6 + 2.2 * fade, p);
        // دنبالهٔ نورانی
        final tail = pos - Offset(math.cos(a) * 7, math.sin(a) * 7);
        canvas.drawLine(tail, pos, Paint()..color = p.color.withValues(alpha: fade * .35)..strokeWidth = 1.2);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _FireworksPainter old) => old.t != t;
}
