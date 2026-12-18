import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../services/offline_mesh_service.dart';
import '../groups/group_ui.dart';
import 'game_api.dart';
import 'game_economy.dart';
import 'html_coin_game_page.dart' show HtmlCoinGamePage;
import 'game_shop_sheet.dart' show showGameShop;
import 'game_wheel.dart' show WheelStore;
import 'game_engine.dart' show BotLevel;
import 'game_play_page.dart' show NearbyGameLink;
import 'dice_picker.dart' show showDicePicker;
import 'dice_skins.dart';
import 'game_fx.dart';
import 'game_widgets.dart';
import 'game_texts.dart';
import 'game_skins.dart';
import 'game_sound_sheet.dart';
import 'hokm_prefs.dart' show HokmPrefs;
import 'hokm_widgets.dart' show HokmAvatar;
import 'ludo_layouts.dart';
import 'ludo_persepolis.dart';
import 'ludo_prefs.dart';
import 'ludo_extras.dart';
import 'ludo_wire.dart';
import 'ludo_online_wire.dart';
import 'ludo_coin_ui.dart';
import '../../services/user_profile_service.dart';

/// بازی‌های تاسی: «مار و پله» و «منچ» (با ربات یا دو نفره روی یک گوشی).
/// بدون اینترنت کار می‌کنند و نتیجه مثل بازی‌های آفلاین دیگر با [GameWallet.reportOffline] سکه می‌دهد.

enum DiceKind { snakes, ludo }

enum DiceMode { bot, local }

const Map<String, Map<String, String>> _dtx = {
  'roll': {'fa': 'تاس بینداز', 'en': 'Roll the dice'},
  'rolling': {'fa': 'در حال انداختن…', 'en': 'Rolling…'},
  'exact': {'fa': 'برای رسیدن به ۱۰۰ باید عدد دقیق بیاید', 'en': 'You need the exact number to reach 100'},
  'ladder': {'fa': 'نردبان! بالا رفتید', 'en': 'Ladder! Climb up'},
  'snake': {'fa': 'مار! پایین افتادید', 'en': 'Snake! Slide down'},
  'extra': {'fa': 'شش آمد؛ یک بار دیگر', 'en': 'A six — roll again'},
  'pick': {'fa': 'یک مهره را انتخاب کنید', 'en': 'Tap a piece to move'},
  'need_six': {'fa': 'برای بیرون آوردن مهره ۶ لازم است', 'en': 'You need a six to leave home'},
  'no_move': {'fa': 'حرکتی ممکن نیست', 'en': 'No move possible'},
  'captured': {'fa': 'مهره زده شد!', 'en': 'Captured!'},
  'start': {'fa': 'شروع', 'en': 'START'},
  'player_n': {'fa': 'بازیکن {n}', 'en': 'Player {n}'},
  'lu_host': {'fa': 'ساخت بازی (میزبان)', 'en': 'Host a game'},
  'lu_join': {'fa': 'پیوستن به بازی', 'en': 'Join a game'},
  'lu_join_short': {'fa': 'پیوستن · {n} نفر', 'en': 'Join · {n}'},
  'lu_players': {'fa': 'بازیکنان: {n} از ۴', 'en': 'Players: {n} of 4'},
  'lu_code': {'fa': 'کد بازی: {c}', 'en': 'Game code: {c}'},
  'lu_start': {'fa': 'شروع بازی', 'en': 'Start game'},
  'lu_needmin': {'fa': 'حداقل ۲ بازیکن لازم است', 'en': 'At least 2 players needed'},
  'lu_wait_host': {'fa': 'پیوستید. منتظر شروع بازی توسط میزبان…', 'en': 'Joined. Waiting for the host to start…'},
  'lu_none': {'fa': 'بازی‌ای در اطراف پیدا نشد.\nمیزبان باید «ساخت بازی» را بزند و همه نزدیک هم باشند.', 'en': 'No game found nearby.\nThe host must tap “Host a game”, and everyone must be close.'},
  'lu_lost': {'fa': 'ارتباط با میزبان قطع شد', 'en': 'Lost connection to the host'},
  'lu_note': {'fa': 'بدون اینترنت و بدون ورکر. همهٔ گوشی‌ها باید شبکهٔ آفلاین را روشن کنند و نزدیک هم باشند. تا ۴ نفر.', 'en': 'No internet needed. Everyone must turn on the offline network and stay close. Up to 4 players.'},
  'cell': {'fa': 'خانه {n}', 'en': 'Square {n}'},
  'snakes_rule': {
    'fa': 'تاس بریزید و به خانهٔ ۱۰۰ برسید. نردبان بالا می‌برد و مار پایین می‌آورد. برای رسیدن به ۱۰۰ عدد دقیق لازم است و ۶ یک بار دیگر تاس می‌دهد.',
    'en': 'Roll and reach square 100. Ladders lift you up, snakes slide you down. You need the exact number to finish, and a six gives another roll.'
  },
  'sl_players': {'fa': 'بازیکنان: {n} از ۶', 'en': 'Players: {n} of 6'},
  'sl_note': {'fa': 'بدون اینترنت و بدون ورکر. همهٔ گوشی‌ها باید شبکهٔ آفلاین را روشن کنند و نزدیک هم باشند. تا ۶ نفر.', 'en': 'No internet needed. Everyone must turn on the offline network and stay close. Up to 6 players.'},
  'star_title': {'fa': 'منچ ستاره‌ای ۳ بعدی', 'en': '3D Star Ludo'},
  'star_rule': {
    'fa': 'صفحهٔ ستاره‌ای تا ۶ نفره. با ۶ مهره از جایگاه رنگی بیرون می‌آید و روی خانهٔ رنگیِ نوک بازوی شما می‌نشیند. ساعتگرد دور ستاره بچرخید، مهرهٔ حریف را بزنید (خانه‌های ستاره‌دار و نوک بازوها امن‌اند) و هر ۴ مهره را از خط رنگی خودتان به مرکز برسانید. ۶، زدن مهره و رسیدن به مرکز یک بار دیگر تاس می‌دهد. نمای ۳ بعدی/۲ بعدی و شکل مهره‌ها را از «تنظیمات» عوض کنید.',
    'en': 'Star board for up to 6 players. A six brings a piece out onto the coloured square at the tip of your arm. Travel clockwise around the star, capture opponents (star squares and arm tips are safe) and bring all 4 pieces up your coloured lane to the centre. A six, a capture or reaching the centre gives another roll. Change the 3D/2D view and the pawn style from Settings.'
  },
  'ludo_rule': {
    'fa': 'با ۶ مهره از خانه بیرون می‌آید. مهرهٔ حریف را بزنید تا به خانه برگردد (خانه‌های ستاره‌دار و شروع امن‌اند). هر ۴ مهره را زودتر به مرکز برسانید. ۶، زدن مهره و رسیدن به مرکز یک بار دیگر تاس می‌دهد.',
    'en': 'A six brings a piece out. Capture opponent pieces to send them home (star and start squares are safe). Be first to bring all 4 pieces to the centre. A six, a capture or reaching the centre gives another roll.'
  },
};

String _dt(String key, [Map<String, String>? p]) {
  final m = _dtx[key];
  var s = m == null ? key : (m[GameT.fa ? 'fa' : 'en'] ?? m['en'] ?? key);
  if (p != null) {
    p.forEach((k, v) => s = s.replaceAll('{$k}', v));
  }
  return s;
}

// ---------------------------------------------------------------- ابزارهای مشترک

Widget _diceChip(String name, Color color, String sub, bool active, {bool isMe = false}) {
  return Expanded(
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: gPanel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: active ? gGold : gLine, width: active ? 2.2 : 1),
      ),
      child: Row(
        children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
          ),
          if (isMe) _myAvatar(28, const SizedBox.shrink()),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13.5)),
                if (sub.isNotEmpty) Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: gMuted, fontSize: 11)),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

Widget _diceResultCard({
  required String title,
  required int gained,
  required VoidCallback onAgain,
  required VoidCallback onBack,
}) {
  return Container(
    margin: const EdgeInsets.only(top: 12),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(18), border: Border.all(color: gGold)),
    child: Column(
      children: [
        Text(title, style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 18)),
        const SizedBox(height: 4),
        Text(
          gained > 0 ? '🪙 ${GameT.t('gained', <String, String>{'n': '$gained'})}' : GameT.t('no_reward'),
          style: const TextStyle(color: Colors.white70, fontSize: 13),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: gGold, foregroundColor: gBg),
                onPressed: onAgain,
                child: Text(GameT.t('play_again'), style: const TextStyle(fontWeight: FontWeight.w900)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: gLine)),
                onPressed: onBack,
                child: Text(GameT.t('back')),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

class _DiePainter extends CustomPainter {
  const _DiePainter(this.v, [this.skin]);
  final int v;
  final DiceSkin? skin;

  static List<Offset> _pips(int v, double w) {
    final a = w * 0.28;
    final b = w * 0.5;
    final c = w * 0.72;
    switch (v) {
      case 1:
        return <Offset>[Offset(b, b)];
      case 2:
        return <Offset>[Offset(a, a), Offset(c, c)];
      case 3:
        return <Offset>[Offset(a, a), Offset(b, b), Offset(c, c)];
      case 4:
        return <Offset>[Offset(a, a), Offset(c, a), Offset(a, c), Offset(c, c)];
      case 5:
        return <Offset>[Offset(a, a), Offset(c, a), Offset(b, b), Offset(a, c), Offset(c, c)];
      default:
        return <Offset>[Offset(a, a), Offset(c, a), Offset(a, b), Offset(c, b), Offset(a, c), Offset(c, c)];
    }
  }

  void _pip(Canvas canvas, Offset o, double r, DiceSkin sk) {
    final paint = Paint()..color = sk.pip;
    if (sk.glow) {
      canvas.drawCircle(o, r * 1.7, Paint()
        ..color = sk.pip.withAlpha(120)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.9));
    }
    switch (sk.pipShape) {
      case PipShape.ring:
        canvas.drawCircle(
            o,
            r * 0.82,
            Paint()
              ..color = sk.pip
              ..style = PaintingStyle.stroke
              ..strokeWidth = r * 0.5);
        break;
      case PipShape.square:
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: o, width: r * 1.8, height: r * 1.8), Radius.circular(r * 0.38)), paint);
        break;
      case PipShape.diamond:
        final path = Path()
          ..moveTo(o.dx, o.dy - r * 1.25)
          ..lineTo(o.dx + r * 1.05, o.dy)
          ..lineTo(o.dx, o.dy + r * 1.25)
          ..lineTo(o.dx - r * 1.05, o.dy)
          ..close();
        canvas.drawPath(path, paint);
        break;
      case PipShape.circle:
        canvas.drawCircle(o, r, paint);
        canvas.drawCircle(o - Offset(r * 0.25, r * 0.25), r * 0.3, Paint()..color = const Color(0x44ffffff));
        break;
    }
  }

  @override
  void paint(Canvas canvas, Size s) {
    final sk = skin ?? DiceSkins.skin;
    final w = s.width;
    final rect = Offset.zero & s;
    final rr = RRect.fromRectAndRadius(rect.deflate(w * 0.04), Radius.circular(w * 0.22));
    canvas.drawRRect(rr.shift(Offset(0, w * 0.05)), Paint()..color = const Color(0x66000000));
    if (sk.glow) {
      canvas.drawRRect(
          rr.inflate(w * 0.02),
          Paint()
            ..color = sk.edge.withAlpha(150)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.1));
    }
    final isGlass = sk.style == DiceStyle.glass;
    final c1 = isGlass ? const Color(0xbbffffff) : (Color.lerp(sk.face, Colors.white, 0.28) ?? sk.face);
    final c2 = sk.face2 == null || isGlass ? sk.face : (Color.lerp(sk.face, sk.face2, 0.5) ?? sk.face);
    final c3 = isGlass ? sk.face.withAlpha(0x55) : (Color.lerp(sk.face2 ?? sk.face, Colors.black, 0.22) ?? sk.face);
    canvas.drawRRect(
      rr,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[c1, c2, c3],
          stops: const <double>[0, 0.55, 1],
        ).createShader(rect),
    );
    canvas.save();
    canvas.clipRRect(rr);
    switch (sk.style) {
      case DiceStyle.glossy:
      case DiceStyle.glass:
        final gl = Rect.fromLTWH(w * 0.10, w * 0.07, w * 0.62, w * 0.30);
        canvas.drawOval(
            gl,
            Paint()
              ..shader = const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[Color(0x77ffffff), Color(0x00ffffff)],
              ).createShader(gl));
        break;
      case DiceStyle.wood:
        final g = Paint()
          ..color = const Color(0x33000000)
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.018;
        for (var i = 1; i < 7; i++) {
          final y = w * i / 7;
          final path = Path()
            ..moveTo(0, y)
            ..quadraticBezierTo(w * 0.5, y + (i.isEven ? w * 0.05 : -w * 0.05), w, y);
          canvas.drawPath(path, g);
        }
        break;
      case DiceStyle.gem:
        final lt = Paint()..color = const Color(0x2effffff);
        final dk = Paint()..color = const Color(0x28000000);
        final m = w / 2;
        canvas.drawPath(Path()..moveTo(0, 0)..lineTo(w, 0)..lineTo(m, m)..close(), lt);
        canvas.drawPath(Path()..moveTo(0, 0)..lineTo(0, w)..lineTo(m, m)..close(), lt);
        canvas.drawPath(Path()..moveTo(w, 0)..lineTo(w, w)..lineTo(m, m)..close(), dk);
        canvas.drawPath(Path()..moveTo(0, w)..lineTo(w, w)..lineTo(m, m)..close(), dk);
        break;
      case DiceStyle.neon:
        canvas.drawRRect(
            rr.deflate(w * 0.07),
            Paint()
              ..color = sk.edge.withAlpha(70)
              ..style = PaintingStyle.stroke
              ..strokeWidth = w * 0.015);
        break;
      case DiceStyle.classic:
        break;
    }
    canvas.restore();
    if (sk.glow) {
      canvas.drawRRect(
          rr,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = w * 0.06
            ..color = sk.edge.withAlpha(160)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.04));
    }
    canvas.drawRRect(
      rr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.045
        ..color = sk.edge,
    );
    for (final o in _pips(v, w)) {
      _pip(canvas, o, w * 0.088, sk);
    }
  }

  @override
  bool shouldRepaint(covariant _DiePainter old) => true;
}

Widget _diceControls({
  required int die,
  required bool rolling,
  required bool enabled,
  required VoidCallback onRoll,
}) {
  return Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      AnimatedScale(
        scale: rolling ? 1.15 : 1.0,
        duration: const Duration(milliseconds: 120),
        child: Container(
          width: 66,
          height: 66,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            boxShadow: <BoxShadow>[if (enabled) const BoxShadow(color: Color(0x88ffd23f), blurRadius: 18, spreadRadius: 1)],
          ),
          child: ValueListenableBuilder<String>(
            valueListenable: DiceSkins.current,
            builder: (_, __, ___) => CustomPaint(painter: _DiePainter(die)),
          ),
        ),
      ),
      const SizedBox(width: 8),
      Builder(
        builder: (ctx) => InkWell(
          onTap: () => showDicePicker(ctx),
          borderRadius: BorderRadius.circular(14),
          child: Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: gPanel,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: gLine),
            ),
            child: const Icon(Icons.palette_rounded, color: gGold),
          ),
        ),
      ),
      const SizedBox(width: 8),
      Flexible(
        child: FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: gGold,
            foregroundColor: gBg,
            disabledBackgroundColor: gLine,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          ),
          onPressed: enabled ? onRoll : null,
          icon: const Icon(Icons.casino_rounded),
          label: Text(
            rolling ? _dt('rolling') : _dt('roll'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
          ),
        ),
      ),
    ],
  );
}

// ================================================================= تاسِ وسطِ صفحه + نیم‌هلالِ مهره‌ها

/// وضعیت چهار مهره برای نیم‌هلال: ۰ = در خانه (هنوز وارد نشده)، ۱ = در مسیر، ۲ = رسیده به مقصد.
List<int> _pawnStates(List<int> row, int fin) => <int>[for (final p in row) p == 0 ? 0 : (p >= fin ? 2 : 1)];

/// نسبتِ بزرگ‌کردنِ ناحیهٔ لمسِ تاس از هر طرف (نسبت به اندازهٔ تاس)؛ در حالت «لمس بزرگ‌تر» ۰٫۵.
double _dieHitPad() => LudoPrefs.hitScale > 1 ? 0.6 : 0.35;

/// تاسِ میانهٔ تخته: فقط با لمسِ خودِ تاس می‌اندازید. دورِ تاس یک نیم‌هلالِ طلاییِ چهار مهره‌ای (مهره‌های بازیکنِ نوبت) است.
class _CenterDie extends StatefulWidget {
  const _CenterDie({
    required this.size,
    required this.die,
    required this.rolling,
    required this.enabled,
    required this.onRoll,
    required this.color,
    required this.pawns,
    this.active = false,
  });
  final double size;
  final int die;
  final bool rolling;
  final bool enabled;
  final bool active; // نوبت یک بازیکن است (چشمک به رنگ او)؛ لمس فقط وقتی enabled
  final VoidCallback onRoll;
  final Color color;
  final List<int> pawns;

  @override
  State<_CenterDie> createState() => _CenterDieState();
}

class _CenterDieState extends State<_CenterDie> with TickerProviderStateMixin {
  late final AnimationController _pulse;
  late final AnimationController _spin;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);
    _spin = AnimationController(vsync: this, duration: Duration(milliseconds: LudoPrefs.ms(560).clamp(120, 900).toInt()));
    if (widget.rolling) _spin.repeat();
  }

  @override
  void didUpdateWidget(covariant _CenterDie old) {
    super.didUpdateWidget(old);
    if (widget.rolling && !_spin.isAnimating) {
      _spin.repeat();
    } else if (!widget.rolling && _spin.isAnimating) {
      _spin.stop();
      _spin.value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    final dieS = s * 0.86;
    final pad = _dieHitPad();
    return SizedBox(
      width: s * (1 + 2 * pad),
      height: s * (1 + 2 * pad),
      child: IgnorePointer(
        ignoring: !widget.enabled,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: null,
          onTapDown: (_) => widget.onRoll(),
          child: Center(
            child: SizedBox(
              width: s,
              height: s,
              child: AnimatedBuilder(
            animation: Listenable.merge(<Listenable>[_pulse, _spin]),
            builder: (_, __) {
              final glow = (widget.enabled || widget.active) ? 0.35 + 0.65 * _pulse.value : 0.0;
              return Stack(
                alignment: Alignment.center,
                children: [
                  Positioned.fill(child: CustomPaint(painter: _CrescentPainter(color: widget.color, pawns: widget.pawns, glow: glow))),
                  Transform.translate(
                    offset: Offset(0, s * 0.08),
                    child: SizedBox(
                      width: dieS,
                      height: dieS,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          if (widget.enabled || widget.active)
                            Container(
                              width: dieS * 0.62,
                              height: dieS * 0.62,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                boxShadow: <BoxShadow>[BoxShadow(color: (widget.enabled ? const Color(0xffffd23f) : widget.color).withAlpha((200 * glow).round()), blurRadius: dieS * 0.5, spreadRadius: dieS * 0.04)],
                              ),
                            ),
                          ValueListenableBuilder<String>(
                            valueListenable: DiceSkins.current,
                            builder: (_, __, ___) => CustomPaint(size: Size(dieS, dieS), painter: widget.rolling ? _Die3DPainter(widget.die, _spin.value) : _DiePainter(widget.die)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
            ),
          ),
        ),
      ),
    );
  }
}

/// نیم‌هلالِ بالای تاس: یک کمانِ تیره با لبهٔ طلایی و چهار مهره (پر = در خانه، حلقه = در مسیر، طلایی = رسیده).
class _CrescentPainter extends CustomPainter {
  const _CrescentPainter({required this.color, required this.pawns, required this.glow});
  final Color color;
  final List<int> pawns;
  final double glow;

  static Color _mx(Color a, Color b, double t) => Color.lerp(a, b, t) ?? a;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final c = Offset(s / 2, s / 2 + s * 0.045);
    final radius = s * 0.385;
    final band = s * 0.19;
    final start = pi + 0.30;
    final sweep = pi - 0.60;
    final rect = Rect.fromCircle(center: c, radius: radius);

    // درخشش وقتی نوبتِ انداختن است
    if (glow > 0) {
      canvas.drawArc(
        rect,
        start,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = band
          ..color = const Color(0xffffd23f).withAlpha((120 * glow).round())
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, band * 0.55),
      );
    }
    // بدنهٔ هلال
    canvas.drawArc(
      rect,
      start,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = band
        ..color = const Color(0xcc1a1209),
    );
    canvas.drawArc(
      rect,
      start,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = band * 0.72
        ..color = _mx(color, Colors.black, 0.55).withAlpha(210),
    );
    // لبهٔ طلاییِ داخل و بیرون
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = max(0.8, band * 0.07)
      ..color = const Color(0xfff0c36a);
    canvas.drawArc(Rect.fromCircle(center: c, radius: radius + band * 0.5), start, sweep, false, rim);
    canvas.drawArc(Rect.fromCircle(center: c, radius: radius - band * 0.5), start, sweep, false, rim);

    // چهار مهره روی کمان
    final r = band * 0.40;
    for (var k = 0; k < 4; k++) {
      final a = start + sweep * (k + 0.5) / 4;
      final o = c + Offset(cos(a), sin(a)) * radius;
      final st = k < pawns.length ? pawns[k] : 0;
      final disc = Rect.fromCircle(center: o, radius: r);
      if (st == 0) {
        canvas.drawCircle(o + Offset(0, r * 0.18), r, Paint()..color = const Color(0x66000000));
        canvas.drawCircle(
          o,
          r,
          Paint()
            ..shader = RadialGradient(
              center: const Alignment(-0.35, -0.4),
              colors: <Color>[_mx(color, Colors.white, 0.6), color, _mx(color, Colors.black, 0.38)],
              stops: const <double>[0, 0.55, 1],
            ).createShader(disc),
        );
        canvas.drawCircle(
          o,
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = max(0.8, r * 0.14)
            ..color = _mx(color, Colors.black, 0.5),
        );
      } else if (st == 1) {
        canvas.drawCircle(o, r, Paint()..color = color.withAlpha(45));
        canvas.drawCircle(
          o,
          r * 0.86,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = max(1.0, r * 0.26)
            ..color = color.withAlpha(230),
        );
      } else {
        canvas.drawCircle(o, r, Paint()..color = const Color(0xfff0c36a));
        canvas.drawCircle(o, r * 0.34, Paint()..color = const Color(0xfffff3cf));
        canvas.drawCircle(
          o,
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = max(0.8, r * 0.14)
            ..color = const Color(0xffa8761f),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CrescentPainter old) => true;
}

/// نوار بالای تنظیمات: والت (موجودی سکه) و مارکت CyrusTourist.
class _WalletMarketBar extends StatefulWidget {
  const _WalletMarketBar();
  @override
  State<_WalletMarketBar> createState() => _WalletMarketBarState();
}

class _WalletMarketBarState extends State<_WalletMarketBar> {
  final Listenable _src = Listenable.merge(<Listenable>[GameWallet.instance, WheelStore.instance]);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await GameWallet.instance.init();
    await WheelStore.instance.load();
    if (mounted) setState(() {});
    await GameWallet.instance.refresh(); // بدون اینترنت، آخرین موجودیِ ذخیره‌شده نمایش داده می‌شود
  }

  Widget _tile(IconData icon, String title, String sub, VoidCallback onTap) => Expanded(
        child: Material(
          color: gBg,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: gGold)),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              child: Column(
                children: [
                  Icon(icon, color: gGold, size: 26),
                  const SizedBox(height: 4),
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12.5)),
                  const SizedBox(height: 2),
                  Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: gMuted, fontWeight: FontWeight.w700, fontSize: 12)),
                ],
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: AnimatedBuilder(
          animation: _src,
          builder: (_, __) => Row(
            children: [
              _tile(Icons.account_balance_wallet_rounded, GameT.fa ? 'والت CyrusTourist' : 'CyrusTourist Wallet', '🪙 ${GameEconomy.balance}', _load),
              const SizedBox(width: 8),
              _tile(Icons.storefront_rounded, GameT.fa ? 'مارکت CyrusTourist' : 'CyrusTourist Market', GameT.fa ? 'خرید با سکه' : 'Buy with coins', () => showGameShop(context)),
            ],
          ),
        ),
      );
}

/// دو تنظیم شخصی: روش حرکت مهره (خودکار/دستی) و انتخاب عکس یا ایموجی.
class _LudoNameField extends StatefulWidget {
  const _LudoNameField();

  @override
  State<_LudoNameField> createState() => _LudoNameFieldState();
}

class _LudoNameFieldState extends State<_LudoNameField> {
  late final TextEditingController _c = TextEditingController(text: LudoPrefs.name.value);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
        controller: _c,
        maxLength: 14,
        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
        decoration: InputDecoration(
          hintText: GameT.fa ? 'نام نمایشی شما (ذخیره می‌شود)' : 'Your display name (saved)',
          hintStyle: const TextStyle(color: gMuted, fontWeight: FontWeight.w500),
          counterText: '',
          filled: true,
          fillColor: gBg,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: gLine)),
        ),
        onChanged: (v) => LudoPrefs.setName(v),
      );
}

class _LudoMyPrefs extends StatelessWidget {
  const _LudoMyPrefs();

  Future<void> _pickPhoto(BuildContext context) async {
    try {
      final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 72, maxHeight: 72, imageQuality: 50);
      if (f == null) return;
      await LudoPrefs.setAvatar(base64Encode(await f.readAsBytes()));
    } catch (_) {
      if (context.mounted) gToast(context, GameT.fa ? 'این عکس باز نشد' : 'Could not open this photo');
    }
  }

  Widget _title(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 12, 2, 8),
        child: Text(t, style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 15)),
      );

  Widget _modeChip(String t, bool value, bool current) => ChoiceChip(
        label: Text(t, style: TextStyle(color: current == value ? gBg : Colors.white, fontWeight: FontWeight.w900)),
        selected: current == value,
        selectedColor: gGold,
        backgroundColor: gBg,
        side: const BorderSide(color: gLine),
        onSelected: (_) => LudoPrefs.setManual(value),
      );

  Widget _intChip(String t, int value, int current, Future<void> Function(int) set) => ChoiceChip(
        label: Text(t, style: TextStyle(color: current == value ? gBg : Colors.white, fontWeight: FontWeight.w900)),
        selected: current == value,
        selectedColor: gGold,
        backgroundColor: gBg,
        side: const BorderSide(color: gLine),
        onSelected: (_) => set(value),
      );

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _title(GameT.fa ? 'حرکت مهره' : 'Piece movement'),
          ValueListenableBuilder<bool>(
            valueListenable: LudoPrefs.manual,
            builder: (_, manual, __) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  children: [
                    _modeChip(GameT.fa ? 'خودکار' : 'Automatic', false, manual),
                    _modeChip(GameT.fa ? 'دستی (لمس مهره)' : 'Manual (tap piece)', true, manual),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  manual
                      ? (GameT.fa ? 'بعد از تاس، برای شروع حرکت خودتان مهره را لمس کنید.' : 'After rolling, tap the piece to start the move.')
                      : (GameT.fa ? 'اگر فقط یک حرکت ممکن باشد، مهره خودش حرکت می‌کند.' : 'If only one move is possible, the piece moves by itself.'),
                  style: const TextStyle(color: gMuted, fontSize: 12),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: gGold, foregroundColor: gBg, padding: const EdgeInsets.symmetric(vertical: 12)),
              onPressed: () async {
                final done = await Navigator.of(context).push<bool>(MaterialPageRoute<bool>(
                  builder: (_) => const HtmlCoinGamePage(asset: 'assets/games/ludo_boards.html', titleFa: 'تخته‌های منچ', titleEn: 'Ludo boards', prefKey: 'lb', bg: Color(0xFF0D1322), barColor: Color(0xFF1B2A4A), dailyCap: 0),
                ));
                // دکمهٔ سبز «تأیید»: برگهٔ تنظیمات هم بسته می‌شود و مستقیم به بازی برمی‌گردیم
                if (done == true && context.mounted) Navigator.of(context).pop();
              },
              icon: const Icon(Icons.grid_view_rounded),
              label: Text(GameT.fa ? 'تخته‌ها (شکل صفحه)' : 'Board shapes', style: const TextStyle(fontWeight: FontWeight.w900)),
            ),
          ),
          _title(GameT.fa ? 'سرعت تاس' : 'Dice speed'),
          ValueListenableBuilder<int>(
            valueListenable: LudoPrefs.diceSpeed,
            builder: (_, cur, __) => Wrap(
              spacing: 8,
              children: [
                for (var i = 0; i < 5; i++)
                  _intChip(GameT.fa ? const <String>['کند', 'عادی', 'سریع', 'خیلی سریع', 'فوری'][i] : const <String>['Slow', 'Normal', 'Fast', 'Very fast', 'Instant'][i], i, cur, LudoPrefs.setDiceSpeed),
              ],
            ),
          ),
          _title(GameT.fa ? 'حساسیت لمس' : 'Touch response'),
          ValueListenableBuilder<int>(
            valueListenable: LudoPrefs.touchMode,
            builder: (_, cur, __) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  children: [
                    for (var i = 0; i < 3; i++)
                      _intChip(GameT.fa ? const <String>['عادی', 'فوری', 'فوری + لمس بزرگ'][i] : const <String>['Normal', 'Instant', 'Instant + big area'][i], i, cur, LudoPrefs.setTouchMode),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  GameT.fa
                      ? 'اگر لمس تاس یا مهره دیر کار می‌کند «فوری» را بزنید: همان لحظهٔ فشردن انجام می‌شود. «لمس بزرگ» ناحیهٔ تاس و مهره را هم بزرگ‌تر می‌کند.'
                      : 'If taps on the die or pieces feel late, choose Instant: it reacts the moment you touch. Big area also enlarges the touch zone.',
                  style: const TextStyle(color: gMuted, fontSize: 12),
                ),
              ],
            ),
          ),
          _title(GameT.fa ? 'نام من' : 'My name'),
          const _LudoNameField(),
          _title(GameT.fa ? 'عکس یا ایموجی من' : 'My photo or emoji'),
          ValueListenableBuilder<String>(
            valueListenable: LudoPrefs.avatar,
            builder: (ctx, cur, __) => Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (var i = 0; i < HokmPrefs.avatars.length; i++)
                  GestureDetector(
                    onTap: () => LudoPrefs.setAvatar('$i'),
                    child: HokmAvatar(avatar: '$i', size: 44, border: cur == '$i' ? gTeal : gLine),
                  ),
                if (cur.length > 6) HokmAvatar(avatar: cur, size: 44, border: gTeal),
                ActionChip(
                  avatar: const Icon(Icons.photo_library_rounded, size: 18, color: gGold),
                  label: Text(GameT.fa ? 'عکس از گالری' : 'Photo from gallery', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                  backgroundColor: gBg,
                  side: const BorderSide(color: gLine),
                  onPressed: () => _pickPhoto(ctx),
                ),
                if (cur.isNotEmpty)
                  TextButton(
                    onPressed: () => LudoPrefs.setAvatar(''),
                    child: Text(GameT.fa ? 'حذف' : 'Remove', style: const TextStyle(color: gMuted)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
      );
}

/// آواتار انتخابی من؛ اگر چیزی انتخاب نشده باشد [fallback] نمایش داده می‌شود.
String _lname(Object? v) {
  final s = '${v ?? ''}'.trim();
  return s.length > 14 ? s.substring(0, 14) : s;
}

Widget _myAvatar(double size, Widget fallback) => ValueListenableBuilder<String>(
      valueListenable: LudoPrefs.avatar,
      builder: (_, a, __) => a.isEmpty ? fallback : HokmAvatar(avatar: a, size: size),
    );

/// تنظیمات منچ ۴ نفره (یک آیکون برای همه): طرح صفحه، انتخاب تاس، صدا، چت و راهنما.
Future<void> _showLudoSettings(BuildContext context, {VoidCallback? onBoard, VoidCallback? onChat}) async {
  final snapName = LudoPrefs.name.value;
  final snapAv = LudoPrefs.avatar.value;
  final snapManual = LudoPrefs.manual.value;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: gPanel,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (sheetCtx) => Directionality(
      textDirection: gDir,
      child: SafeArea(
        child: SizedBox(
          height: MediaQuery.of(sheetCtx).size.height * 0.9,
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
              Center(child: Text(GameT.fa ? 'تنظیمات منچ' : 'Ludo settings', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17))),
              const _WalletMarketBar(),
              const _LudoMyPrefs(),
              _SheetAction(
                icon: Icons.casino_rounded,
                title: GameT.fa ? 'انتخاب تاس' : 'Choose dice',
                onTap: () => showDicePicker(sheetCtx),
              ),
              if (onBoard != null)
                _SheetAction(
                  icon: Icons.grid_view_rounded,
                  title: GameT.fa ? 'صفحه بازی (طرح صفحه)' : 'Board style',
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    onBoard();
                  },
                ),
              _SheetAction(
                icon: Icons.wallpaper_rounded,
                title: GameT.fa ? 'پس‌زمینهٔ صفحه (چند مدل رنگی)' : 'Page background',
                onTap: () => _showLudoBgPicker(sheetCtx),
              ),
              const LudoSoundTypes(),
              _SheetAction(
                icon: Icons.volume_up_rounded,
                title: GameT.fa ? 'صدا و لرزش' : 'Sound & vibration',
                onTap: () => showGameSoundSheet(sheetCtx),
              ),
              _SheetAction(
                icon: Icons.tune_rounded,
                title: GameT.fa ? 'گزینه‌های پیشرفته (تم رنگ، ستاره، ربات‌ها)' : 'Advanced (colour theme, star, robots)',
                onTap: () => showLudoAdvancedSheet(sheetCtx),
              ),
              if (onChat != null)
                _SheetAction(
                  icon: Icons.chat_bubble_rounded,
                  title: GameT.fa ? 'چت' : 'Chat',
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    onChat();
                  },
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(2, 14, 2, 8),
                child: Text(GameT.fa ? 'راهنمای بازی' : 'How to play', style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 15)),
              ),
              Text(_dt('ludo_rule'), style: const TextStyle(color: gMuted, fontSize: 12.5, height: 1.8)),
                    ],
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                decoration: const BoxDecoration(color: gPanel, border: Border(top: BorderSide(color: gLine))),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: GestureDetector(
                        onTap: () {
                          FocusScope.of(sheetCtx).unfocus();
                          Navigator.of(sheetCtx).pop();
                        },
                        child: Container(
                          height: 48,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: <Color>[Color(0xffffd76a), Color(0xffd9921f)]),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xff7a4a14), width: 2),
                          ),
                          child: Text(GameT.fa ? 'ذخیره و بازگشت به بازی' : 'Save & back to game', style: const TextStyle(color: Color(0xff3b1d08), fontWeight: FontWeight.w900, fontSize: 15)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 1,
                      child: GestureDetector(
                        onTap: () async {
                          FocusScope.of(sheetCtx).unfocus();
                          await LudoPrefs.setName(snapName);
                          await LudoPrefs.setAvatar(snapAv);
                          await LudoPrefs.setManual(snapManual);
                          if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
                        },
                        child: Container(
                          height: 48,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: const Color(0xff5a6b78), borderRadius: BorderRadius.circular(14), border: Border.all(color: gLine, width: 1.5)),
                          child: Text(GameT.fa ? 'انصراف' : 'Cancel', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _SheetAction extends StatelessWidget {
  const _SheetAction({super.key, required this.icon, required this.title, required this.onTap});
  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
        dense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
        leading: Icon(icon, color: gGold),
        title: Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
        trailing: const Icon(Icons.chevron_left_rounded, color: gMuted),
        onTap: onTap,
      );
}


Widget _tokenDot(Color color, double d, {bool glow = false}) {
  return Container(
    width: d,
    height: d,
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white, width: max(1.5, d * 0.09)),
      boxShadow: <BoxShadow>[
        BoxShadow(
          color: glow ? gGold : Colors.black54,
          blurRadius: glow ? d * 0.7 : d * 0.25,
          spreadRadius: glow ? d * 0.12 : 0,
          offset: glow ? Offset.zero : Offset(0, d * 0.08),
        ),
      ],
    ),
  );
}

// ================================================================= مار و پله

const Map<int, int> _kJumps = <int, int>{
  1: 38, 4: 14, 9: 31, 21: 42, 28: 84, 36: 44, 51: 67, 71: 91, 80: 100, // نردبان
  16: 6, 47: 26, 49: 11, 56: 53, 62: 19, 64: 60, 87: 24, 93: 73, 95: 75, 98: 78, // مار
};

const List<Color> _snakePlayerColors = <Color>[Color(0xffff5a5f), Color(0xff4dabf7)];

/// مرکز خانهٔ n (۱ تا ۱۰۰) روی صفحهٔ ۱۰×۱۰ با واحد u.
Offset _snakeCellCenter(int n, double u) {
  final r = (n - 1) ~/ 10;
  final i = (n - 1) % 10;
  final col = r.isEven ? i : 9 - i;
  return Offset((col + 0.5) * u, (9 - r + 0.5) * u);
}

class SnakesPage extends StatefulWidget {
  const SnakesPage({super.key, required this.mode});
  final DiceMode mode;

  @override
  State<SnakesPage> createState() => _SnakesPageState();
}

class _SnakesPageState extends State<SnakesPage> {
  final GameWallet _w = GameWallet.instance;
  final Random _rnd = Random();
  final List<int> pos = <int>[0, 0];
  int turn = 0;
  int die = 1;
  bool rolling = false;
  bool busy = false;
  int winner = -1;
  String msg = '';
  int gained = 0;
  bool resultReady = false;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    SkinStore.load().then((_) {
      if (mounted) setState(() {});
    });
  }

  bool get isBot => widget.mode == DiceMode.bot;
  bool get finished => winner >= 0;
  bool get humanTurn => !finished && !(isBot && turn == 1);

  List<String> get names => isBot
      ? <String>[GameT.t('you'), GameT.t('robot')]
      : <String>[GameT.t('player1'), GameT.t('player2')];

  void _restart() {
    _gen++;
    setState(() {
      pos[0] = 0;
      pos[1] = 0;
      turn = 0;
      die = 1;
      rolling = false;
      busy = false;
      winner = -1;
      msg = '';
      gained = 0;
      resultReady = false;
    });
  }

  Future<void> _roll() async {
    if (busy || finished) return;
    final gen = _gen;
    setState(() {
      busy = true;
      rolling = true;
      msg = '';
    });
    for (var i = 0; i < LudoPrefs.spinFrames; i++) {
      await Future<void>.delayed(Duration(milliseconds: LudoPrefs.ms(70)));
      if (!mounted || gen != _gen) return;
      setState(() => die = _rnd.nextInt(6) + 1);
    }
    final r = _rnd.nextInt(6) + 1;
    GameFx.roll();
    setState(() {
      die = r;
      rolling = false;
    });
    await Future<void>.delayed(Duration(milliseconds: LudoPrefs.ms(300)));
    if (!mounted || gen != _gen) return;
    await _move(r, gen);
  }

  Future<void> _move(int r, int gen) async {
    final who = turn;
    var note = '';
    final target = pos[who] + r;
    if (target > 100) {
      note = _dt('exact');
    } else {
      GameFx.move();
      setState(() => pos[who] = target);
      await Future<void>.delayed(const Duration(milliseconds: 550));
      if (!mounted || gen != _gen) return;
      final j = _kJumps[target];
      if (j != null) {
        note = j > target ? _dt('ladder') : _dt('snake');
        if (j > target) {
          GameFx.move();
        } else {
          GameFx.hit();
        }
        setState(() {
          pos[who] = j;
          msg = note;
        });
        await Future<void>.delayed(const Duration(milliseconds: 650));
        if (!mounted || gen != _gen) return;
      }
      if (pos[who] == 100) {
        GameFx.win();
        setState(() {
          winner = who;
          busy = false;
        });
        _finish();
        return;
      }
    }
    final again = r == 6;
    if (again) note = note.isEmpty ? _dt('extra') : '$note · ${_dt('extra')}';
    setState(() {
      msg = note;
      if (!again) turn = 1 - turn;
      busy = false;
    });
    _maybeBot(gen);
  }

  void _maybeBot(int gen) {
    if (!isBot || turn != 1 || finished) return;
    Future<void>.delayed(const Duration(milliseconds: 800), () {
      if (!mounted || gen != _gen || finished || turn != 1 || busy) return;
      _roll();
    });
  }

  Future<void> _finish() async {
    final String result;
    final String level;
    if (isBot) {
      // مار و پله شانسی است؛ پاداش سطح «آسان» ثبت می‌شود
      result = winner == 0 ? 'win' : 'loss';
      level = 'easy';
    } else {
      result = 'win';
      level = 'local';
    }
    final g = await _w.reportOffline(result, level);
    if (!mounted) return;
    setState(() {
      gained = g;
      resultReady = true;
    });
  }

  String _statusText() {
    final n = names;
    if (finished) {
      if (isBot) return winner == 0 ? GameT.t('you_win') : GameT.t('you_lose');
      return GameT.t('wins', <String, String>{'n': n[winner]});
    }
    if (isBot) return turn == 0 ? GameT.t('your_turn') : GameT.t('opp_turn');
    return GameT.t('turn_of', <String, String>{'n': n[turn]});
  }

  Widget _token(int p, double u) {
    final n = pos[p];
    final dx = (p == 0 ? -0.17 : 0.17) * u;
    final Offset c;
    if (n <= 0) {
      c = Offset((0.7 + p * 0.7) * u, 10 * u + 0.45 * u);
    } else {
      final base = _snakeCellCenter(n, u);
      c = Offset(base.dx + dx, base.dy);
    }
    final d = u * 0.46;
    return AnimatedPositioned(
      key: ValueKey<int>(p),
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeInOut,
      left: c.dx - d / 2,
      top: c.dy - d / 2,
      width: d,
      height: d,
      child: _tokenDot(_snakePlayerColors[p], d, glow: !finished && turn == p),
    );
  }

  Widget _board(double w) {
    final u = w / 10;
    return SizedBox(
      width: w,
      height: w + u * 0.9,
      child: Stack(
        children: [
          Positioned.fill(
            child: RepaintBoundary(child: CustomPaint(painter: _SnakesPainter(_dt('start')))),
          ),
          _token(0, u),
          _token(1, u),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final n = names;
    return Directionality(
      textDirection: gDir,
      child: Scaffold(
        backgroundColor: gBg,
        appBar: AppBar(
          backgroundColor: gBg,
          elevation: 0,
          centerTitle: true,
          iconTheme: const IconThemeData(color: gGold),
          title: Text(GameT.t('snakes'), style: const TextStyle(color: gGold, fontWeight: FontWeight.w900)),
          actions: [skinAction(() => showSkinSheet(context, game: 'snakes', title: 'طرح صفحه مار و پله', names: <String>[for (final k in kSnakesSkins) k.name], prices: <int>[for (final k in kSnakesSkins) k.price], preview: snakesPreview, onChanged: () => setState(() {}))), gameFxAction(() => setState(() {}))],
        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (ctx, cons) {
              final w = min(cons.maxWidth - 8, 600.0);
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 20),
                child: Center(
                  child: SizedBox(
                    width: w,
                    child: Column(
                      children: [
                        Row(
                          children: [
                            _diceChip(n[0], _snakePlayerColors[0], pos[0] == 0 ? '' : _dt('cell', <String, String>{'n': '${pos[0]}'}), !finished && turn == 0),
                            const SizedBox(width: 10),
                            _diceChip(n[1], _snakePlayerColors[1], pos[1] == 0 ? '' : _dt('cell', <String, String>{'n': '${pos[1]}'}), !finished && turn == 1),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(_statusText(), style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 16)),
                        SizedBox(
                          height: 20,
                          child: Text(msg, style: const TextStyle(color: gSky, fontSize: 12.5, fontWeight: FontWeight.w700)),
                        ),
                        const SizedBox(height: 4),
                        _board(w),
                        const SizedBox(height: 14),
                        _diceControls(die: die, rolling: rolling, enabled: humanTurn && !busy, onRoll: _roll),
                        if (isBot) BotChatBox(botName: GameT.t('robot')),
                        if (finished && resultReady)
                          _diceResultCard(
                            title: _statusText(),
                            gained: gained,
                            onAgain: _restart,
                            onBack: () => Navigator.of(context).pop(),
                          ),
                        const SizedBox(height: 14),
                        Text(_dt('snakes_rule'), textAlign: TextAlign.center, style: const TextStyle(color: gMuted, fontSize: 11.5, height: 1.7)),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _SnakesPainter extends CustomPainter {
  _SnakesPainter(this.startLabel) : skin = kSnakesSkins[SkinStore.idx('snakes', kSnakesSkins.length)];
  final String startLabel;
  final SnakesSkin skin;

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 10;
    final bgRect = Offset.zero & Size(size.width, size.height);
    canvas.drawRRect(RRect.fromRectAndRadius(bgRect, Radius.circular(u * 0.25)), Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: <Color>[skin.frameA, skin.frameB]).createShader(bgRect));
    final cell = Paint();
    for (var n = 1; n <= 100; n++) {
      final c = _snakeCellCenter(n, u);
      final r = (n - 1) ~/ 10;
      final i = (n - 1) % 10;
      final col = r.isEven ? i : 9 - i;
      cell.color = n == 100 ? skin.finish : ((r + col).isEven ? skin.cellA : skin.cellB);
      final rect = Rect.fromCenter(center: c, width: u, height: u);
      canvas.drawRect(rect, cell);
      if (skin.motif == 1 && n != 100) {
        final d = Path()
          ..moveTo(c.dx, c.dy - u * 0.2)
          ..lineTo(c.dx + u * 0.14, c.dy)
          ..lineTo(c.dx, c.dy + u * 0.2)
          ..lineTo(c.dx - u * 0.14, c.dy)
          ..close();
        canvas.drawPath(d, Paint()..color = const Color(0x22ffffff));
      } else if (skin.motif == 2 && n != 100) {
        canvas.drawCircle(c + Offset(u * 0.18, u * 0.18), u * 0.07, Paint()..color = const Color(0x33ffffff));
      }
      final tp = TextPainter(
        text: TextSpan(text: n == 100 ? '🏁 100' : '$n', style: TextStyle(color: skin.num, fontSize: u * 0.26)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, rect.topLeft + Offset(u * 0.08, u * 0.04));
    }
    canvas.drawRect(
      Rect.fromLTWH(0, 0, u * 10, u * 10),
      Paint()
        ..style = PaintingStyle.stroke
        ..color = gLine
        ..strokeWidth = 2,
    );

    // نوار شروع
    final strip = RRect.fromRectAndRadius(Rect.fromLTWH(0, u * 10 + u * 0.08, u * 10, u * 0.8), Radius.circular(u * 0.25));
    canvas.drawRRect(strip, Paint()..color = skin.frameA);
    final st = TextPainter(
      text: TextSpan(text: startLabel, style: TextStyle(color: gMuted, fontSize: u * 0.3, fontWeight: FontWeight.w800)),
      textDirection: TextDirection.ltr,
    )..layout();
    st.paint(canvas, Offset(u * 3.0, u * 10 + u * 0.48 - st.height / 2));

    // نردبان‌ها و مارها
    var si = 0;
    _kJumps.forEach((from, to) {
      final a = _snakeCellCenter(from, u);
      final b = _snakeCellCenter(to, u);
      if (to > from) {
        _ladder(canvas, a, b, u);
      } else {
        _snake(canvas, a, b, u, skin.snakes[si % skin.snakes.length]);
        si++;
      }
    });
  }

  void _ladder(Canvas canvas, Offset a, Offset b, double u) {
    final dx = b.dx - a.dx;
    final dy = b.dy - a.dy;
    final len = sqrt(dx * dx + dy * dy);
    if (len < 1) return;
    final nx = -dy / len;
    final ny = dx / len;
    final w = u * 0.13;
    final rail = Paint()
      ..color = skin.rail
      ..strokeWidth = u * 0.07
      ..strokeCap = StrokeCap.round;
    final rung = Paint()
      ..color = skin.rung
      ..strokeWidth = u * 0.055
      ..strokeCap = StrokeCap.round;
    final off = Offset(nx * w, ny * w);
    canvas.drawLine(a + off, b + off, rail);
    canvas.drawLine(a - off, b - off, rail);
    final n = max(2, (len / (u * 0.38)).floor());
    for (var i = 1; i < n; i++) {
      final t = i / n;
      final p = Offset(a.dx + dx * t, a.dy + dy * t);
      canvas.drawLine(p + off, p - off, rung);
    }
  }

  void _snake(Canvas canvas, Offset a, Offset b, double u, Color color) {
    final dx = b.dx - a.dx;
    final dy = b.dy - a.dy;
    final len = sqrt(dx * dx + dy * dy);
    if (len < 1) return;
    final nx = -dy / len;
    final ny = dx / len;
    final waves = max(2, (len / (u * 1.6)).round()).toDouble();
    final path = Path();
    const steps = 40;
    for (var i = 0; i <= steps; i++) {
      final t = i / steps;
      final off = sin(t * pi * waves) * u * 0.2;
      final p = Offset(a.dx + dx * t + nx * off, a.dy + dy * t + ny * off);
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = u * 0.2
        ..color = color,
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = u * 0.07
        ..color = const Color(0x55ffffff),
    );
    canvas.drawCircle(a, u * 0.17, Paint()..color = color);
    final eye = Offset(nx * u * 0.07, ny * u * 0.07);
    canvas.drawCircle(a + eye, u * 0.045, Paint()..color = Colors.white);
    canvas.drawCircle(a - eye, u * 0.045, Paint()..color = Colors.white);
    canvas.drawCircle(a + eye, u * 0.02, Paint()..color = Colors.black);
    canvas.drawCircle(a - eye, u * 0.02, Paint()..color = Colors.black);
  }

  @override
  bool shouldRepaint(covariant _SnakesPainter old) => old.startLabel != startLabel || old.skin != skin;
}

// ================================================================= منچ

const Color _ludoRed = Color(0xffe8453c);
const Color _ludoGreen = Color(0xff3fae49);
const Color _ludoYellow = Color(0xfff6c445);
const Color _ludoBlue = Color(0xff2f8fe8);
const List<Color> _ludoSeatColors = <Color>[_ludoRed, _ludoGreen, _ludoYellow, _ludoBlue];

/// جای مهره‌های خانه: یک ستون عمودی کنار لبهٔ بیرونیِ خانهٔ رنگی (مثل بازی‌های حرفه‌ای)
Offset _yardSlot(int c, int i) {
  final o = _Ludo.layout.yardOrigin(c);
  final k = _Ludo.yardK;
  final left = c == 0 || c == 3;
  return Offset(o.dx + (left ? 1.2 : 4.8) * k, o.dy + (1.1 + i * 1.3) * k);
}

/// منطق منچ ۲ تا ۴ نفره. هر بازیکن یک «صندلی» رنگی دارد: ۰ قرمز، ۱ سبز، ۲ زرد، ۳ آبی (ساعتگرد).
/// پیشروی p: ۰ = در خانه، ۱..۵۱ = مسیر اصلی، ۵۲..۵۶ = ستون پایانی، ۵۷ = رسیده به مرکز.
class _Ludo {
  _Ludo._();

  static LudoLayout _sel = LudoLayouts.classic;

  /// منچ آنلاین (سکه‌ای) همیشه کلاسیک است؛ در گوشی‌های نزدیک میزبان تخته را انتخاب می‌کند و همه همان را می‌گیرند.
  static bool online = false;

  static LudoLayout get layout => online ? LudoLayouts.classic : _sel;
  static set layout(LudoLayout v) => _sel = v;

  static Set<int> get safe => layout.safe;
  static int get n => layout.n;
  static int get quarter => layout.quarter;
  static double get yardK => layout.yardK;

  /// پیشرویِ «رسیده به مرکز» (در تختهٔ کلاسیک ۵۷).
  static int get fin => layout.fin;

  /// خانهٔ مسیر اصلی برای مهره‌ای با پیشروی p از صندلی seat.
  static int trackIndex(int seat, int p) => (seat * layout.quarter + p - 1) % layout.n;

  /// true = برای رسیدن به خانهٔ پایانی تاسِ دقیق لازم است؛ false = هر تاسی که به پایان برسد یا از آن بگذرد، مهره را به خانهٔ پایانی می‌رساند.
  static const bool exactFinish = false;

  /// هر چهار مهره به خانهٔ پایانی رسیده‌اند.
  static bool done(List<List<int>> t, int pl) => t[pl].every((p) => p == fin);

  /// نوبت بعدی؛ بازیکنانی که کارشان تمام شده رد می‌شوند.
  static int nextTurn(List<List<int>> t, int cur) {
    var k = cur;
    for (var s = 0; s < t.length; s++) {
      k = (k + 1) % t.length;
      if (!done(t, k)) return k;
    }
    return cur;
  }

  static List<int> legal(List<List<int>> t, int pl, int roll) {
    final out = <int>[];
    for (var i = 0; i < 4; i++) {
      final p = t[pl][i];
      if (p == 0) {
        if (roll == 6) out.add(i);
      } else if (p < fin && (!exactFinish || p + roll <= fin)) {
        out.add(i);
      }
    }
    return out;
  }

  /// مهره را حرکت می‌دهد (t تغییر می‌کند) و تعداد مهره‌های زده‌شده را برمی‌گرداند.
  static int move(List<List<int>> t, List<int> seats, int pl, int i, int roll) {
    final p = t[pl][i];
    final np = p == 0 ? 1 : min(fin, p + roll);
    t[pl][i] = np;
    var captured = 0;
    if (np >= 1 && np <= n - 1) {
      final idx = trackIndex(seats[pl], np);
      if (!safe.contains(idx)) {
        for (var o = 0; o < t.length; o++) {
          if (o == pl) continue;
          for (var j = 0; j < 4; j++) {
            final q = t[o][j];
            if (q >= 1 && q <= n - 1 && trackIndex(seats[o], q) == idx) {
              t[o][j] = 0;
              captured++;
            }
          }
        }
      }
    }
    return captured;
  }

  static bool danger(List<List<int>> t, List<int> seats, int pl, int idx) {
    for (var o = 0; o < t.length; o++) {
      if (o == pl) continue;
      for (var j = 0; j < 4; j++) {
        final q = t[o][j];
        if (q < 1 || q > n - 1) continue;
        final d = (idx - trackIndex(seats[o], q) + n) % n;
        if (d >= 1 && d <= 6) return true;
      }
    }
    return false;
  }

  static int botPick(List<List<int>> t, List<int> seats, int pl, int roll, BotLevel level, Random rnd) {
    final opts = legal(t, pl, roll);
    if (opts.isEmpty) return -1;
    if (level == BotLevel.easy || opts.length == 1) return opts[rnd.nextInt(opts.length)];
    if (level == BotLevel.normal && rnd.nextInt(100) < 25) return opts[rnd.nextInt(opts.length)];
    var best = -1e9;
    var bestI = opts.first;
    for (final i in opts) {
      final p = t[pl][i];
      final copy = <List<int>>[for (final row in t) List<int>.from(row)];
      final cap = move(copy, seats, pl, i, roll);
      final np = copy[pl][i];
      var s = cap * 100.0 + roll + np * 0.1;
      if (np == fin) s += 80;
      if (p == 0) s += 45;
      if (p < n && np >= n) s += 30;
      if (np >= 1 && np <= n - 1) {
        final idx = trackIndex(seats[pl], np);
        if (safe.contains(idx)) {
          s += 18;
        } else if (level == BotLevel.hard && danger(copy, seats, pl, idx)) {
          s -= 25;
        }
      }
      if (level == BotLevel.hard && p >= 1 && p <= n - 1) {
        final cur = trackIndex(seats[pl], p);
        if (!safe.contains(cur) && danger(t, seats, pl, cur)) s += 20;
      }
      s += rnd.nextDouble();
      if (s > best) {
        best = s;
        bestI = i;
      }
    }
    return bestI;
  }

  /// مرکز مهره روی صفحهٔ ۱۵×۱۵ (واحد خانه).
  static Offset unit(List<int> seats, int pl, int i, int p) {
    final c = seats[pl];
    if (p == 0) {
      return _yardSlot(c, i);
    }
    if (p <= n - 1) {
      return layout.track[trackIndex(c, p)];
    }
    if (p <= fin - 1) {
      return layout.lane[c][p - n];
    }
    final f = (i - 1.5) * 0.3;
    switch (c) {
      case 0:
        return Offset(6.8, 7.5 + f);
      case 1:
        return Offset(7.5 + f, 6.8);
      case 2:
        return Offset(8.2, 7.5 + f);
      default:
        return Offset(7.5 + f, 8.2);
    }
  }
}


// ================================================================= ظاهر منچ: مهرهٔ شطرنجی ۳بعدی، تاس مکعبی، فروشگاه مهره

const List<Color> _kLookColors = <Color>[
  Color(0xffe53935), Color(0xfffb8c00), Color(0xfffdd835), Color(0xff43a047), Color(0xff00acc1),
  Color(0xff1e88e5), Color(0xff8e24aa), Color(0xffec407a), Color(0xffeceff1), Color(0xff37474f),
];
const List<String> _kLookColorFa = <String>['رنگ جایگاه', 'قرمز', 'نارنجی', 'زرد', 'سبز', 'فیروزه‌ای', 'آبی', 'بنفش', 'صورتی', 'سفید', 'مشکی'];
const List<String> _kLookColorEn = <String>['Seat colour', 'Red', 'Orange', 'Yellow', 'Green', 'Teal', 'Blue', 'Purple', 'Pink', 'White', 'Black'];
const List<String> _kFrameFa = <String>['بدون قاب', 'نقره‌ای', 'مسی', 'طلایی'];
const List<String> _kFrameEn = <String>['None', 'Silver', 'Copper', 'Gold'];
const List<Color?> _kFrameCols = <Color?>[null, Color(0xffcfd8dc), Color(0xffc8742e), Color(0xffffc83d)];

/// 0 = رنگ خودِ جایگاه؛ ۱ تا ۱۰ = رنگِ دلخواهِ من (فقط روی همین گوشی)
final ValueNotifier<int> _lookColor = ValueNotifier<int>(0);
final ValueNotifier<int> _lookFrame = ValueNotifier<int>(0);

Future<void> _lookLoad() async {
  await SkinStore.load();
  _lookColor.value = SkinStore.idx('ludo_color', _kLookColors.length + 1);
  _lookFrame.value = SkinStore.idx('ludo_frame', _kFrameCols.length);
  await _starPawnLoad();
}

Color _myPieceColor(Color seat) => _lookColor.value == 0 ? seat : _kLookColors[_lookColor.value - 1];

/// مهرهٔ شطرنجیِ سه‌بعدی (همان شکل‌های مهرهٔ منچ ستاره‌ای) روی تختهٔ منچ.
class _LudoPiecePainter extends CustomPainter {
  const _LudoPiecePainter(this.style, this.color, this.frame, this.glow, this.d);
  final int style;
  final Color color;
  final int frame;
  final bool glow;
  final double d;

  @override
  void paint(Canvas canvas, Size size) {
    final base = Offset(size.width / 2, size.height - d * 0.24);
    if (glow) {
      canvas.drawOval(
        Rect.fromCenter(center: base, width: d * 1.5, height: d * 0.7),
        Paint()
          ..color = const Color(0xffffd23f)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, d * 0.28),
      );
    }
    canvas.drawOval(
      Rect.fromCenter(center: base + Offset(0, d * 0.05), width: d * 1.05, height: d * 0.4),
      Paint()
        ..color = const Color(0x66000000)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, d * 0.07),
    );
    final fc = (frame > 0 && frame < _kFrameCols.length) ? _kFrameCols[frame] : null;
    if (fc != null) {
      canvas.drawOval(
        Rect.fromCenter(center: base, width: d * 1.28, height: d * 0.52),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = max(1.5, d * 0.1)
          ..color = fc,
      );
    }
    _paintPawnShape(canvas, style, color, (z) => Offset(base.dx, base.dy - z * d * 0.92), d, 0.38, 1.0);
  }

  @override
  bool shouldRepaint(covariant _LudoPiecePainter o) => o.style != style || o.color != color || o.frame != frame || o.glow != glow || o.d != d;
}

Widget _ludoPiece(Color c, double d, {bool glow = false, int frame = 0}) {
  return ValueListenableBuilder<int>(
    valueListenable: _starPawn,
    builder: (_, st, __) => SizedBox(
      width: d,
      height: d,
      child: OverflowBox(
        alignment: Alignment.bottomCenter,
        minWidth: 0,
        minHeight: 0,
        maxWidth: d * 1.5,
        maxHeight: d * 2.35,
        child: CustomPaint(size: Size(d * 1.5, d * 2.35), painter: _LudoPiecePainter((st == 0 && _ludoPersepActive()) ? 7 : st, c, frame, glow, d)),
      ),
    ),
  );
}

/// تاس مکعبیِ سه‌بعدی؛ spin منفی = ساکن (عدد روبه‌رو)، ۰ تا ۱ = در حال غلتیدن.
class _Die3DPainter extends CustomPainter {
  const _Die3DPainter(this.v, this.spin);
  final int v;
  final double spin;

  // مقدار، نرمال، محور u و محور v هر وجه (جمع وجه‌های مقابل ۷ است)
  static const List<List<double>> _f = <List<double>>[
    <double>[1, 0, 0, 1, 1, 0, 0, 0, 1, 0],
    <double>[6, 0, 0, -1, -1, 0, 0, 0, 1, 0],
    <double>[3, 1, 0, 0, 0, 0, -1, 0, 1, 0],
    <double>[4, -1, 0, 0, 0, 0, 1, 0, 1, 0],
    <double>[2, 0, 1, 0, 1, 0, 0, 0, 0, -1],
    <double>[5, 0, -1, 0, 1, 0, 0, 0, 0, 1],
  ];

  static List<double> _mul(List<double> a, List<double> b) {
    final r = List<double>.filled(9, 0);
    for (var i = 0; i < 3; i++) {
      for (var j = 0; j < 3; j++) {
        var s = 0.0;
        for (var k = 0; k < 3; k++) {
          s += a[i * 3 + k] * b[k * 3 + j];
        }
        r[i * 3 + j] = s;
      }
    }
    return r;
  }

  static List<double> _rx(double a) => <double>[1, 0, 0, 0, cos(a), -sin(a), 0, sin(a), cos(a)];
  static List<double> _ry(double a) => <double>[cos(a), 0, sin(a), 0, 1, 0, -sin(a), 0, cos(a)];

  static List<double> _ap(List<double> m, double x, double y, double z) =>
      <double>[m[0] * x + m[1] * y + m[2] * z, m[3] * x + m[4] * y + m[5] * z, m[6] * x + m[7] * y + m[8] * z];

  static List<double> _front(int v) {
    switch (v) {
      case 6:
        return _ry(pi);
      case 3:
        return _ry(-pi / 2);
      case 4:
        return _ry(pi / 2);
      case 2:
        return _rx(pi / 2);
      case 5:
        return _rx(-pi / 2);
      default:
        return <double>[1, 0, 0, 0, 1, 0, 0, 0, 1];
    }
  }

  static List<Offset> _pips(int v) {
    const a = -0.5, b = 0.0, c = 0.5;
    switch (v) {
      case 1:
        return const <Offset>[Offset(b, b)];
      case 2:
        return const <Offset>[Offset(a, a), Offset(c, c)];
      case 3:
        return const <Offset>[Offset(a, a), Offset(b, b), Offset(c, c)];
      case 4:
        return const <Offset>[Offset(a, a), Offset(c, a), Offset(a, c), Offset(c, c)];
      case 5:
        return const <Offset>[Offset(a, a), Offset(c, a), Offset(b, b), Offset(a, c), Offset(c, c)];
      default:
        return const <Offset>[Offset(a, a), Offset(c, a), Offset(a, b), Offset(c, b), Offset(a, c), Offset(c, c)];
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final sk = DiceSkins.skin;
    final a = size.width;
    final cx = a / 2;
    final cy = a * 0.47;
    final k = a / 3.3;
    var m = _mul(_rx(-0.5), _ry(-0.62));
    if (spin >= 0) m = _mul(m, _mul(_rx(spin * 2 * pi), _ry(spin * 4 * pi)));
    m = _mul(m, _front(v));
    Offset proj(List<double> p) {
      final s = 6.0 / (6.0 - p[2]);
      return Offset(cx + p[0] * k * s, cy + p[1] * k * s);
    }

    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, a * 0.92), width: a * 0.66, height: a * 0.14),
      Paint()
        ..color = const Color(0x77000000)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, a * 0.04),
    );
    const ln = 0.5774;
    for (final f in _f) {
      final nr = _ap(m, f[1], f[2], f[3]);
      if (nr[2] <= 0.02) continue;
      final pts = <Offset>[];
      for (final uv in const <List<double>>[<double>[-1, -1], <double>[1, -1], <double>[1, 1], <double>[-1, 1]]) {
        pts.add(proj(_ap(m, f[1] + f[4] * uv[0] + f[7] * uv[1], f[2] + f[5] * uv[0] + f[8] * uv[1], f[3] + f[6] * uv[0] + f[9] * uv[1])));
      }
      final path = Path()..addPolygon(pts, true);
      final lit = ((-nr[0] * 0.4 - nr[1] * 0.6 + nr[2] * 0.7) * ln * 1.4).clamp(0.0, 1.0);
      final shaded = Color.lerp(Color.lerp(sk.face, Colors.black, 0.45), Color.lerp(sk.face, Colors.white, 0.3), lit) ?? sk.face;
      canvas.drawPath(path, Paint()..color = shaded);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = a * 0.045
          ..strokeJoin = StrokeJoin.round
          ..color = shaded,
      );
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = a * 0.01
          ..color = sk.edge.withAlpha(150),
      );
      final cp = proj(_ap(m, f[1], f[2], f[3]));
      final up = proj(_ap(m, f[1] + f[4], f[2] + f[5], f[3] + f[6])) - cp;
      final vp = proj(_ap(m, f[1] + f[7], f[2] + f[8], f[3] + f[9])) - cp;
      canvas.save();
      canvas.transform(Float64List.fromList(<double>[up.dx, up.dy, 0, 0, vp.dx, vp.dy, 0, 0, 0, 0, 1, 0, cp.dx, cp.dy, 0, 1]));
      for (final o in _pips(f[0].toInt())) {
        canvas.drawCircle(o, 0.16, Paint()..color = sk.pip);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _Die3DPainter o) => o.v != v || o.spin != spin;
}

Future<void> _showPieceShop(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xff4a2216),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => const _PieceShopSheet(),
  );
}

/// فروشگاه/انتخاب مهره: شکل، رنگ و قاب؛ تا «ذخیره» نزنید ثبت نمی‌شود، «بازگشت» تغییرات را کنار می‌گذارد. فقط روی همین گوشی دیده می‌شود.
class _PieceShopSheet extends StatefulWidget {
  const _PieceShopSheet();

  @override
  State<_PieceShopSheet> createState() => _PieceShopSheetState();
}

class _PieceShopSheetState extends State<_PieceShopSheet> {
  late int _p = _starPawn.value;
  late int _c = _lookColor.value;
  late int _f = _lookFrame.value;

  Widget _row(String title, int count, int cur, void Function(int) on, Widget Function(int i) item) {
    int wrap(int i) => ((i % count) + count) % count;
    Widget cell(int i, bool sel) => GestureDetector(
          onTap: () => on(i),
          child: Container(
            width: 66,
            height: 66,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: sel ? const Color(0x33ffd23f) : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: sel ? gGold : Colors.transparent, width: 2),
            ),
            child: item(i),
          ),
        );
    Widget arrow(IconData ic, int d) => IconButton(onPressed: () => on(wrap(cur + d)), icon: Icon(ic, color: gGold, size: 34));
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 8),
      decoration: BoxDecoration(color: const Color(0x55000000), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0x66e3a93b))),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 3),
            decoration: BoxDecoration(color: const Color(0xff6d3a22), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xffe3a93b))),
            child: Text(title, style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 13)),
          ),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                arrow(Icons.chevron_left_rounded, -1),
                cell(wrap(cur - 1), false),
                cell(cur, true),
                cell(wrap(cur + 1), false),
                arrow(Icons.chevron_right_rounded, 1),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _save() async {
    _starPawn.value = _p;
    _lookColor.value = _c;
    _lookFrame.value = _f;
    await SkinStore.set('star_pawn', _p);
    await SkinStore.set('ludo_color', _c);
    await SkinStore.set('ludo_frame', _f);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final fa = GameT.fa;
    final seat = _ludoSeatColors[0];
    final col = _c == 0 ? seat : _kLookColors[_c - 1];
    return Directionality(
      textDirection: gDir,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(fa ? 'فروشگاه مهره' : 'Piece shop', style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 18)),
              const SizedBox(height: 10),
              Container(
                width: 150,
                height: 150,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xff1e88c8),
                  border: Border.all(color: const Color(0xfff29a3a), width: 8),
                  boxShadow: const <BoxShadow>[BoxShadow(color: Color(0x88000000), blurRadius: 12, offset: Offset(0, 4))],
                ),
                child: ClipOval(child: CustomPaint(size: const Size(134, 134), painter: _LudoPiecePainter(_p, col, _f, false, 58))),
              ),
              _row(fa ? 'مهره' : 'Piece', _kPawnCount, _p, (i) => setState(() => _p = i), (i) => SizedBox(width: 46, height: 58, child: CustomPaint(painter: _LudoPiecePainter(i, col, 0, false, 27)))),
              _row(fa ? 'رنگ مهره' : 'Colour', _kLookColors.length + 1, _c, (i) => setState(() => _c = i), (i) {
                if (i == 0) {
                  return Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2), gradient: const SweepGradient(colors: <Color>[_ludoRed, _ludoGreen, _ludoYellow, _ludoBlue, _ludoRed])),
                  );
                }
                return Container(width: 38, height: 38, decoration: BoxDecoration(shape: BoxShape.circle, color: _kLookColors[i - 1], border: Border.all(color: Colors.white, width: 2)));
              }),
              _row(fa ? 'قاب' : 'Frame', _kFrameCols.length, _f, (i) => setState(() => _f = i), (i) {
                final c = _kFrameCols[i];
                if (c == null) return const Icon(Icons.block_rounded, color: gGold, size: 34);
                return Container(width: 40, height: 40, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: c, width: 6)));
              }),
              const SizedBox(height: 12),
              Text(
                '${fa ? _kLookColorFa[_c] : _kLookColorEn[_c]} · ${fa ? _kFrameFa[_f] : _kFrameEn[_f]} · ${fa ? _kPawnFa[_p] : _kPawnEn[_p]}',
                style: const TextStyle(color: gGold, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(fa ? 'با «ذخیره» روی همین گوشی ثبت می‌شود' : 'Press Save to keep it on this phone', style: const TextStyle(color: gMuted, fontSize: 12)),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: gGold, foregroundColor: gBg, padding: const EdgeInsets.symmetric(vertical: 13)),
                      onPressed: _save,
                      child: Text(fa ? 'ذخیره' : 'Save', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white38), padding: const EdgeInsets.symmetric(vertical: 13)),
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(fa ? 'بازگشت' : 'Back', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// مهرهٔ براق منچ
Widget _pawn(Color c, double d, {bool glow = false}) {
  Color mix(Color a, Color b, double t) => Color.lerp(a, b, t) ?? a;
  return Container(
    width: d,
    height: d,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: RadialGradient(
        center: const Alignment(-0.35, -0.4),
        colors: <Color>[mix(c, Colors.white, 0.6), c, mix(c, Colors.black, 0.38)],
        stops: const <double>[0, 0.55, 1],
      ),
      border: Border.all(color: mix(c, Colors.black, 0.5), width: max(1.2, d * 0.07)),
      boxShadow: <BoxShadow>[
        BoxShadow(
          color: glow ? gGold : const Color(0x99000000),
          blurRadius: glow ? d * 0.9 : d * 0.3,
          spreadRadius: glow ? d * 0.18 : 0,
          offset: glow ? Offset.zero : Offset(0, d * 0.13),
        ),
      ],
    ),
    child: Center(
      child: Container(width: d * 0.34, height: d * 0.34, decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0x40ffffff))),
    ),
  );
}

/// صندلی‌های رنگی برای ۲ تا ۴ بازیکن: ۲ نفره قرمز و زرد، بقیه ساعتگرد.
List<int> _ludoSeats(int n) {
  if (n >= 4) return <int>[0, 1, 2, 3];
  if (n == 3) return <int>[0, 1, 2];
  return <int>[0, 2];
}

const double _kSeatH = 124;

// ================================================================= ظاهر جدید منچ: تمام‌صفحه ۹:۱۶، آواتار و چراغ‌ها داخل خانهٔ رنگی

bool _yardInner(int pos) => pos == 0 || pos == 3;

/// جای مهره‌های خانهٔ شروع روی صفحهٔ نمایش (بعد از چرخش صفحه): ستونی کنار لبهٔ نزدیک مرکز.
Offset _yardSlotScreen(int pos, int i) {
  final o = _Ludo.layout.yardOrigin(pos);
  final k = _Ludo.yardK;
  return Offset(o.dx + (_yardInner(pos) ? 4.8 : 1.2) * k, o.dy + (1.1 + i * 1.3) * k);
}

/// مرکز دایرهٔ عکس بازیکن داخل خانهٔ رنگی.
Offset _yardAvatarScreen(int pos) {
  final o = _Ludo.layout.yardOrigin(pos);
  final k = _Ludo.yardK;
  return Offset(o.dx + (_yardInner(pos) ? 2.5 : 3.5) * k, o.dy + 2.7 * k);
}

/// چهار چراغِ زیر عکس؛ با رسیدن هر مهره به خانهٔ پایانی یکی روشن می‌شود.
Offset _yardLampScreen(int pos, int i) {
  final a = _yardAvatarScreen(pos);
  final k = _Ludo.yardK;
  return Offset(a.dx + (i - 1.5) * 0.85 * k, _Ludo.layout.yardOrigin(pos).dy + 5.15 * k);
}

class _LudoYardPainter extends CustomPainter {
  _LudoYardPainter({required this.seats, required this.q, required this.activeSeat})
      : lid = _Ludo.layout.id,
        persep = _ludoPersepActive();
  final bool persep;
  final String lid;
  final List<int> seats;
  final int q;
  final int activeSeat;

  Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t) ?? a;

  @override
  void paint(Canvas canvas, Size size) {
    final k = _Ludo.yardK;
    final u = size.width / 15;
    final v = size.height / 15;
    for (var s = 0; s < 4; s++) {
      final pos = (s + q) % 4;
      final c = _ludoSeatColors[s];
      final o = _Ludo.layout.yardOrigin(pos);
      final rr = RRect.fromRectAndRadius(Rect.fromLTWH(o.dx * u + 0.2 * u * k, o.dy * v + 0.2 * v * k, 5.6 * u * k, 5.6 * v * k), Radius.circular(u * 1.0 * k));
      if (s == activeSeat) {
        canvas.drawRRect(
          rr,
          Paint()
            ..color = c.withAlpha(200)
            ..maskFilter = MaskFilter.blur(BlurStyle.outer, u * 0.8 * k),
        );
      }
      if (persep) {
        persepPaintYard(canvas, rr, c, u, k);
      } else {
        canvas.drawRRect(
          rr,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: <Color>[_mix(c, Colors.white, 0.28), c, _mix(c, Colors.black, 0.4)],
              stops: const <double>[0, 0.45, 1],
            ).createShader(rr.outerRect),
        );
        canvas.drawRRect(
          rr,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = u * 0.13
            ..color = const Color(0xfff0c36a),
        );
        canvas.drawRRect(
          rr.deflate(u * 0.28),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = u * 0.06
            ..color = Colors.white.withAlpha(70),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(rr.left + 0.3 * u, rr.top + 0.25 * v, rr.width - 0.6 * u, rr.height * 0.36), Radius.circular(u * 0.7)),
          Paint()..color = Colors.white.withAlpha(34),
        );
      }
      if (!seats.contains(s)) continue;
      final av = _yardAvatarScreen(pos);
      final mid = Offset(av.dx * u, av.dy * v);
      canvas.drawCircle(mid, 1.78 * u * k, Paint()..color = const Color(0x55000000));
      canvas.drawCircle(
        mid,
        1.7 * u * k,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = u * 0.14
          ..color = const Color(0xfff0c36a),
      );
      for (var li = 0; li < 4; li++) {
        final lp = _yardLampScreen(pos, li);
        final lc = Offset(lp.dx * u, lp.dy * v);
        canvas.drawCircle(lc, 0.3 * u * k, Paint()..color = const Color(0x66000000));
        canvas.drawCircle(
          lc,
          0.3 * u * k,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = u * 0.06
            ..color = Colors.white.withAlpha(120),
        );
      }
      for (var i = 0; i < 4; i++) {
        final sp = _yardSlotScreen(pos, i);
        final sc = Offset(sp.dx * u, sp.dy * v);
        canvas.drawCircle(sc, 0.5 * u * k, Paint()..color = _mix(c, Colors.black, 0.55));
        canvas.drawCircle(
          sc,
          0.5 * u * k,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = u * 0.1
            ..color = _mix(c, Colors.white, 0.35),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _LudoYardPainter old) => old.q != q || old.activeSeat != activeSeat || old.seats.length != seats.length || old.lid != lid || old.persep != persep;
}

/// دایرهٔ عکسِ بازیکن داخل خانهٔ رنگی: در نوبت او با نور رنگی چشمک می‌زند، تایمر دورش می‌چرخد و با خورده شدن مهره می‌لرزد.
class _LudoYardBadge extends StatefulWidget {
  const _LudoYardBadge({
    required this.name,
    required this.color,
    required this.active,
    required this.timeLeft,
    required this.timeTotal,
    required this.yard,
    required this.over,
    required this.alert,
    this.avatar = '',
    this.isMe = false,
    this.onBadge,
  });
  final String name;
  final Color color;
  final bool active;
  final int timeLeft;
  final int timeTotal;
  final int yard;
  final bool over;
  final bool alert;
  final String avatar;
  final bool isMe;
  final VoidCallback? onBadge;

  @override
  State<_LudoYardBadge> createState() => _LudoYardBadgeState();
}

class _LudoYardBadgeState extends State<_LudoYardBadge> with TickerProviderStateMixin {
  late final AnimationController _c;
  late final AnimationController _s;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
    _s = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
    if (widget.active) _c.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant _LudoYardBadge old) {
    super.didUpdateWidget(old);
    if (widget.alert && !old.alert) GameFx.move();
    if (widget.yard > old.yard && !old.over && !widget.over) _s.forward(from: 0);
    if (widget.active && !_c.isAnimating) {
      _c.repeat(reverse: true);
    } else if (!widget.active && _c.isAnimating) {
      _c.stop();
      _c.value = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    _s.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final timed = w.active && w.timeLeft > 0 && w.timeTotal > 0;
    final f = timed ? (w.timeLeft / w.timeTotal).clamp(0.0, 1.0).toDouble() : 0.0;
    final low = timed && f < 0.3;
    final init = w.name.isEmpty ? '?' : String.fromCharCode(w.name.runes.first);
    return LayoutBuilder(
      builder: (ctx, cons) {
        final d = cons.maxWidth;
        return AnimatedBuilder(
          animation: Listenable.merge(<Listenable>[_c, _s]),
          builder: (_, __) {
            final t = _c.value;
            final hit = _s.isAnimating;
            final sh = hit ? sin(_s.value * pi * 7) * 7 * (1 - _s.value) : 0.0;
            final lit = w.active || hit;
            final glowCol = hit ? const Color(0xffff4d5a) : Color.lerp(w.color, gGold, t)!;
            return Transform.translate(
              offset: Offset(sh, 0),
              child: Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: d,
                    height: d,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: <Color>[Color(0xfff7c65a), Color(0xffb8721d)]),
                      border: Border.all(color: lit ? glowCol : const Color(0xffe3a93b), width: lit ? d * 0.07 : d * 0.04),
                      boxShadow: <BoxShadow>[
                        BoxShadow(
                          color: (lit ? glowCol : Colors.black).withAlpha(lit ? (120 + 120 * t).round() : 90),
                          blurRadius: w.active ? d * (0.25 + 0.3 * t) : d * 0.12,
                          spreadRadius: w.active ? d * 0.03 * (1 + t) : 0,
                        ),
                      ],
                    ),
                  ),
                  if (timed) SizedBox(width: d, height: d, child: CircularProgressIndicator(value: f, strokeWidth: d * 0.06, backgroundColor: Colors.black26, color: low ? const Color(0xffff6b6b) : Colors.white)),
                  Container(
                    width: d * 0.8,
                    height: d * 0.8,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: w.color, shape: BoxShape.circle, border: Border.all(color: const Color(0xff7a4a14), width: 2)),
                    child: Text(init, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: d * 0.34)),
                  ),
                  if (w.isMe)
                    ClipOval(child: SizedBox(width: d * 0.8, height: d * 0.8, child: _myAvatar(d * 0.8, const SizedBox.shrink())))
                  else if (w.avatar.isNotEmpty)
                    ClipOval(child: SizedBox(width: d * 0.8, height: d * 0.8, child: HokmAvatar(avatar: w.avatar, size: d * 0.8))),
                  if (w.onBadge != null)
                    Positioned(
                      left: -d * 0.02,
                      top: -d * 0.02,
                      child: GestureDetector(
                        onTap: w.onBadge,
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xff6d3a22), border: Border.all(color: const Color(0xffe3a93b), width: 2)),
                          child: const Icon(Icons.palette_rounded, size: 16, color: Colors.white),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

Widget _ludoNamePlate(String name, double u, {bool big = false}) {
  final ps = _ludoPersepActive();
  return Container(
    padding: EdgeInsets.symmetric(horizontal: u * (ps ? 0.55 : 0.4)),
    decoration: ps
        ? persepNameDecoration(u)
        : BoxDecoration(
            gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: <Color>[Color(0xff1b3f9a), Color(0xff0b1d55)]),
            borderRadius: BorderRadius.circular(u * 0.3),
            border: Border.all(color: const Color(0xffe3a93b).withAlpha(220), width: 1.2),
          ),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        name,
        maxLines: 1,
        style: TextStyle(
          color: ps ? kPrsGoldLight : Colors.white,
          fontWeight: FontWeight.w900,
          fontSize: ps ? (big ? 24 : 18) : (big ? 18 : 12),
          shadows: ps ? const <Shadow>[Shadow(color: Color(0xcc000000), blurRadius: 3, offset: Offset(0, 1))] : null,
        ),
      ),
    ),
  );
}

/// چراغ زیر عکس؛ وقتی مهره‌ای به خانهٔ پایانی برسد روشن می‌شود.
Widget _ludoLamp(bool lit, Color c, double d) {
  return AnimatedContainer(
    duration: const Duration(milliseconds: 450),
    width: d,
    height: d,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: lit
          ? RadialGradient(center: const Alignment(-0.3, -0.4), colors: <Color>[Colors.white, c, Color.lerp(c, Colors.black, 0.35)!])
          : const RadialGradient(colors: <Color>[Color(0xff2b3350), Color(0xff131a2e)]),
      border: Border.all(color: lit ? Colors.white : Colors.white30, width: 1.3),
      boxShadow: lit ? <BoxShadow>[BoxShadow(color: c.withAlpha(230), blurRadius: d, spreadRadius: d * 0.15)] : const <BoxShadow>[],
    ),
  );
}

/// چیدمان منچ: صفحه تمام‌عرض؛ عکس، نام و چهار چراغ هر بازیکن داخل خانهٔ رنگی خودش.
/// صفحه طوری می‌چرخد که جایگاه من پایین‌سمت‌راست باشد (جهت چیدمان همیشه چپ‌به‌راست است).
Widget _ludoArena({
  required double w,
  double? h,
  required List<int> seats,
  required List<String> names,
  required List<int> home,
  required int turn,
  required bool over,
  required Widget board,
  int timeLeft = 0,
  int timeTotal = 25,
  List<int> yard = const <int>[],
  bool mine = false,
  int meIndex = 0,
  List<String> avatars = const <String>[],
  VoidCallback? onMyPieces,
  List<int> lives = const <int>[],
  List<int> out = const <int>[],
}) {
  return ValueListenableBuilder<String>(
    valueListenable: LudoPrefs.name,
    builder: (_, __, ___) => _ludoArenaBody(w: w, h: h, seats: seats, names: <String>[for (var k = 0; k < names.length; k++) k == meIndex ? LudoPrefs.display(names[k]) : names[k]], home: home, turn: turn, over: over, board: board, timeLeft: timeLeft, timeTotal: timeTotal, yard: yard, mine: mine, meIndex: meIndex, avatars: avatars, onMyPieces: onMyPieces, lives: lives, out: out),
  );
}

Widget _ludoArenaBody({
  required double w,
  double? h,
  required List<int> seats,
  required List<String> names,
  required List<int> home,
  required int turn,
  required bool over,
  required Widget board,
  int timeLeft = 0,
  int timeTotal = 25,
  List<int> yard = const <int>[],
  bool mine = false,
  int meIndex = 0,
  List<String> avatars = const <String>[],
  VoidCallback? onMyPieces,
  List<int> lives = const <int>[],
  List<int> out = const <int>[],
}) {
  final hh = h ?? w;
  final u = w / 15;
  final uy = hh / 15;
  final q = (meIndex >= 0 && meIndex < seats.length) ? ((2 - seats[meIndex]) % 4) : 0;
  final kids = <Widget>[board];
  for (var k = 0; k < seats.length && k < names.length; k++) {
    final pos = (seats[k] + q) % 4;
    final col = _ludoSeatColors[seats[k]];
    final a = _yardAvatarScreen(pos);
    final d = 3.3 * u * _Ludo.yardK;
    kids.add(
      Positioned(
        left: a.dx * u - d / 2,
        top: a.dy * uy - d / 2,
        width: d,
        height: d,
        child: _LudoYardBadge(
          name: names[k],
          color: col,
          active: !over && turn == k,
          timeLeft: timeLeft,
          timeTotal: timeTotal,
          yard: k < yard.length ? yard[k] : 0,
          over: over,
          alert: mine && !over && turn == k,
          avatar: k < avatars.length ? avatars[k] : '',
          isMe: k == meIndex,
          onBadge: k == meIndex ? onMyPieces : null,
        ),
      ),
    );
    if (k < lives.length) {
      // سه قلب جان بازیکن (بالای عکس هر بازیکن)
      kids.add(
        Positioned(
          left: a.dx * u - d / 2,
          top: a.dy * uy - d / 2 - 1.0 * u,
          width: d,
          height: 0.95 * u,
          child: IgnorePointer(child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: _ludoHearts(lives[k], u)))),
        ),
      );
    }
    if (out.contains(k)) {
      kids.add(
        Positioned(
          left: a.dx * u - d / 2,
          top: a.dy * uy - d / 2,
          width: d,
          height: d,
          child: IgnorePointer(
            child: Container(
              decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xb3000000)),
              child: Icon(Icons.close_rounded, color: const Color(0xffff5a5f), size: d * 0.62),
            ),
          ),
        ),
      );
    }
    // تخته‌های منظره‌دار: نام درشت‌تر، بیرون از خانهٔ رنگی (بالایی‌ها زیرش، پایینی‌ها بالایش)
    final big = _Ludo.layout.scene != 0;
    final persep = _ludoPersepActive();
    final yo = _Ludo.layout.yardOrigin(pos);
    kids.add(
      Positioned(
        left: big ? (yo.dx < 7 ? 0.05 * u : w - 4.05 * u) : a.dx * u - (persep ? 2.2 : 1.8) * u,
        top: big ? (yo.dy < 7 ? (yo.dy + 6 * _Ludo.yardK) * uy + 0.05 * u : yo.dy * uy - 1.05 * u) : (a.dy + 1.55) * uy - (persep ? 0.4 : 0.3) * u,
        width: big ? 4.0 * u : (persep ? 4.4 * u : 3.6 * u),
        height: big ? 1.0 * u : (persep ? 0.85 * u : 0.6 * u),
        child: IgnorePointer(child: Center(child: _ludoNamePlate(names[k], u, big: big))),
      ),
    );
    final hm = k < home.length ? home[k] : 0;
    for (var i = 0; i < 4; i++) {
      final lp = _yardLampScreen(pos, i);
      kids.add(
        Positioned(
          left: lp.dx * u - 0.27 * u,
          top: lp.dy * uy - 0.27 * u,
          width: 0.54 * u,
          height: 0.54 * u,
          child: IgnorePointer(child: _ludoLamp(i < hm, col, 0.54 * u)),
        ),
      );
    }
  }
  if (_Ludo.layout.scene != 0) {
    // والت و مارکت CyrusTourist پایین صفحه (همان دکمه‌های تنظیمات)
    kids.add(
      Positioned(
        key: const ValueKey<String>('scene-market'),
        left: 3.9 * u,
        width: 7.2 * u,
        bottom: 0.2 * u,
        height: 2.6 * u,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.bottomCenter,
          child: SizedBox(width: 300, child: Directionality(textDirection: gDir, child: const _WalletMarketBar())),
        ),
      ),
    );
  }
  return Directionality(
    textDirection: TextDirection.ltr,
    child: SizedBox(width: w, height: hh, child: Stack(clipBehavior: Clip.none, children: kids)),
  );
}

/// سه قلب جان: قلب قرمز = جان باقی‌مانده، قلب خالی = جان از دست رفته.
Widget _ludoHearts(int lives, double u) {
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      for (var i = 0; i < 3; i++)
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 0.05 * u),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 350),
            transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
            child: Icon(
              i < lives ? Icons.favorite_rounded : Icons.favorite_border_rounded,
              key: ValueKey<bool>(i < lives),
              size: 0.82 * u,
              color: i < lives ? const Color(0xffff3b4a) : const Color(0x99ffffff),
              shadows: const <Shadow>[Shadow(color: Color(0x88000000), blurRadius: 3)],
            ),
          ),
        ),
    ],
  );
}

/// دایرهٔ نورانیِ چشمک‌زن دور مهره‌ای که می‌شود با آن حرکت کرد.
class _LudoBlinkRing extends StatefulWidget {
  const _LudoBlinkRing({required this.d, required this.color});
  final double d;
  final Color color;

  @override
  State<_LudoBlinkRing> createState() => _LudoBlinkRingState();
}

class _LudoBlinkRingState extends State<_LudoBlinkRing> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 520))..repeat(reverse: true);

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
          final t = _c.value;
          return Opacity(
            opacity: 0.2 + 0.8 * t,
            child: Container(
              width: widget.d,
              height: widget.d,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Color.lerp(widget.color, Colors.white, t)!, width: 3),
                boxShadow: <BoxShadow>[BoxShadow(color: widget.color.withAlpha((80 + 170 * t).round()), blurRadius: 10 + 8 * t, spreadRadius: 2)],
              ),
            ),
          );
        },
      ),
    );
  }
}

// ----------------------------------------------------------------- پس‌زمینه‌های صفحه (چند مدل رنگی)

class _LudoBg {
  const _LudoBg(this.fa, this.en, this.colors, this.star, this.glow);
  final String fa;
  final String en;
  final List<Color> colors;
  final Color star;
  final Color glow;
}

const List<_LudoBg> _kLudoBgs = <_LudoBg>[
  _LudoBg('آسمان سایروس', 'Cyrus sky', <Color>[Color(0xff2a6bff), Color(0xff0f2f9a), Color(0xff050f45)], Color(0xffffffff), Color(0xff3ea0ff)),
  _LudoBg('غروب', 'Sunset', <Color>[Color(0xffff8a3d), Color(0xffc2185b), Color(0xff2e0a52)], Color(0xffffe0b2), Color(0xffff6e40)),
  _LudoBg('جنگل', 'Forest', <Color>[Color(0xff43a047), Color(0xff0f5a2e), Color(0xff03200f)], Color(0xffe8f5e9), Color(0xff69f0ae)),
  _LudoBg('شب طلایی', 'Golden night', <Color>[Color(0xff22223b), Color(0xff14142b), Color(0xff07070f)], Color(0xffffd54f), Color(0xffb8860b)),
  _LudoBg('اقیانوس', 'Ocean', <Color>[Color(0xff26c6da), Color(0xff0277bd), Color(0xff01214f)], Color(0xffe0f7fa), Color(0xff00e5ff)),
  _LudoBg('ارغوانی', 'Purple', <Color>[Color(0xffab47bc), Color(0xff4a148c), Color(0xff16042f)], Color(0xfff3e5f5), Color(0xffe040fb)),
  _LudoBg('گل‌رز', 'Rose', <Color>[Color(0xffff80ab), Color(0xffc2185b), Color(0xff4a0020)], Color(0xfffff0f5), Color(0xffff4081)),
  _LudoBg('بیابان', 'Desert', <Color>[Color(0xffffcc80), Color(0xffe65100), Color(0xff3e1500)], Color(0xfffff3e0), Color(0xffffab40)),
  _LudoBg('یخی', 'Ice', <Color>[Color(0xffb3e5fc), Color(0xff2979ff), Color(0xff0a2a6b)], Color(0xffffffff), Color(0xff82b1ff)),
];

final ValueNotifier<int> _ludoBgIdx = ValueNotifier<int>(0);
bool _ludoBgLoaded = false;

Future<void> _ludoBgLoad() async {
  if (_ludoBgLoaded) return;
  await SkinStore.load();
  _ludoBgIdx.value = SkinStore.idx('ludo_bg', _kLudoBgs.length);
  _ludoBgLoaded = true;
}

class _LudoSkyPainter extends CustomPainter {
  const _LudoSkyPainter(this.star, this.glow);
  final Color star;
  final Color glow;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Random(11);
    for (var i = 0; i < 90; i++) {
      final x = r.nextDouble() * size.width;
      final y = r.nextDouble() * size.height * 0.75;
      final s = 0.6 + r.nextDouble() * 1.8;
      canvas.drawCircle(Offset(x, y), s, Paint()..color = star.withAlpha(60 + r.nextInt(160)));
    }
    final top = Offset(size.width * 0.5, size.height * 0.1);
    canvas.drawCircle(
      top,
      size.width * 0.4,
      Paint()..shader = RadialGradient(colors: <Color>[glow.withAlpha(80), glow.withAlpha(0)]).createShader(Rect.fromCircle(center: top, radius: size.width * 0.4)),
    );
    final c = Offset(size.width * 0.5, size.height * 1.02);
    canvas.drawCircle(
      c,
      size.width * 0.95,
      Paint()
        ..shader = RadialGradient(
          colors: <Color>[glow.withAlpha(210), glow.withAlpha(70), glow.withAlpha(0)],
          stops: const <double>[0, 0.6, 1],
        ).createShader(Rect.fromCircle(center: c, radius: size.width * 0.95)),
    );
  }

  @override
  bool shouldRepaint(covariant _LudoSkyPainter old) => old.star != star || old.glow != glow;
}

class _LudoBackdrop extends StatefulWidget {
  const _LudoBackdrop();

  @override
  State<_LudoBackdrop> createState() => _LudoBackdropState();
}

class _LudoBackdropState extends State<_LudoBackdrop> {
  @override
  void initState() {
    super.initState();
    _ludoBgLoad();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: _ludoBgIdx,
      builder: (_, i, __) {
        final t = _kLudoBgs[i];
        return RepaintBoundary(
          child: Stack(
            fit: StackFit.expand,
            children: [
              DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: t.colors, stops: const <double>[0, 0.55, 1]))),
              CustomPaint(painter: _LudoSkyPainter(t.star, t.glow)),
            ],
          ),
        );
      },
    );
  }
}

/// انتخاب پس‌زمینهٔ صفحه؛ تا «ذخیره» نزنید ثبت نمی‌شود و «بازگشت» تغییرات را کنار می‌گذارد.
Future<void> _showLudoBgPicker(BuildContext context) async {
  await _ludoBgLoad();
  var sel = _ludoBgIdx.value;
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: gPanel,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (sheetCtx) => StatefulBuilder(
      builder: (c, setS) {
        final cur = _kLudoBgs[sel];
        return Directionality(
          textDirection: gDir,
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(child: Text(GameT.fa ? 'پس‌زمینهٔ صفحه' : 'Page background', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17))),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 120,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: cur.colors, stops: const <double>[0, 0.55, 1]))),
                          CustomPaint(painter: _LudoSkyPainter(cur.star, cur.glow)),
                          Center(child: Text(GameT.fa ? cur.fa : cur.en, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18, shadows: <Shadow>[Shadow(color: Colors.black54, blurRadius: 6)]))),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    alignment: WrapAlignment.center,
                    children: [
                      for (var i = 0; i < _kLudoBgs.length; i++)
                        GestureDetector(
                          onTap: () => setS(() => sel = i),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 62,
                                height: 62,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(16),
                                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: _kLudoBgs[i].colors),
                                  border: Border.all(color: sel == i ? gGold : gLine, width: sel == i ? 3 : 1),
                                ),
                                child: sel == i ? const Icon(Icons.check_rounded, color: Colors.white, size: 28) : null,
                              ),
                              const SizedBox(height: 4),
                              SizedBox(width: 70, child: Text(GameT.fa ? _kLudoBgs[i].fa : _kLudoBgs[i].en, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: gMuted, fontSize: 11))),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: gGold, foregroundColor: gBg, padding: const EdgeInsets.symmetric(vertical: 13)),
                          onPressed: () async {
                            _ludoBgIdx.value = sel;
                            await SkinStore.set('ludo_bg', sel);
                            if (c.mounted) Navigator.of(c).pop();
                          },
                          child: Text(GameT.fa ? 'ذخیره' : 'Save', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: gLine), padding: const EdgeInsets.symmetric(vertical: 13)),
                          onPressed: () => Navigator.of(c).pop(),
                          child: Text(GameT.fa ? 'بازگشت' : 'Back', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

// ----------------------------------------------------------------- قاب تمام‌صفحه: عنوان، روبان، تایمر

class _LudoRibbonPainter extends CustomPainter {
  const _LudoRibbonPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(w, 0)
      ..lineTo(w - h * 0.45, h / 2)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..lineTo(h * 0.45, h / 2)
      ..close();
    canvas.drawPath(path.shift(const Offset(0, 2)), Paint()..color = const Color(0x66000000));
    canvas.drawPath(
      path,
      Paint()
        ..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: <Color>[Color(0xffffe08a), Color(0xffe3a93b), Color(0xffb8721d)]).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = const Color(0xff7a4a14),
    );
  }

  @override
  bool shouldRepaint(covariant _LudoRibbonPainter old) => false;
}

/// ربات‌های منچ: نام و آواتار پیش‌فرض (اندیس آواتار در HokmPrefs.avatars)
const List<List<String>> _kBotPersonas = <List<String>>[
  <String>['میترا', 'Mitra', '1'],
  <String>['ماندا', 'Manda', '3'],
  <String>['بردیا', 'Bardia', '2'],
  <String>['داریوش', 'Dariush', '4'],
  <String>['کوروش', 'Kourosh', '0'],
];

/// n ربات با نام‌های متفاوت (ثابت در طول یک بازی).
List<List<String>> _pickBots(int n, Random r) {
  final l = List<List<String>>.of(_kBotPersonas)..shuffle(r);
  return l.take(n).toList();
}

String _botLabel(List<String> b) => '${GameT.fa ? b[0] : b[1]} · ${GameT.t('robot')}';

// ----------------------------------------------------------------- تأیید خروج از بازی (قرمز: بیرون، سبز: ادامه)

/// پرسش «بیرون می‌روید؟» هنگام خروج از بازی در حال انجام. true یعنی خروج.
Future<bool> _ludoConfirmExit(BuildContext context, {bool multi = false, bool host = false}) async {
  final fa = GameT.fa;
  final String body;
  if (multi && host) {
    body = fa ? 'شما میزبان هستید؛ اگر بیرون بروید، بازی برای همهٔ گوشی‌های اطراف قطع می‌شود.' : 'You are the host. If you leave, the game stops for every nearby phone.';
  } else if (multi) {
    body = fa ? 'اگر بیرون بروید، بازی را رها کرده‌اید و بقیهٔ بازیکنان بدون شما ادامه می‌دهند.' : 'If you leave, you abandon the game and the other players continue without you.';
  } else {
    body = fa ? 'پیشرفت این بازی از بین می‌رود.' : 'Your progress in this game will be lost.';
  }
  final r = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => Directionality(
      textDirection: gDir,
      child: Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 28),
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: <Color>[Color(0xff14307a), Color(0xff081a4a)]),
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: const Color(0xfff0b53a), width: 3),
            boxShadow: const <BoxShadow>[BoxShadow(color: Color(0x99000000), blurRadius: 18, offset: Offset(0, 8))],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.exit_to_app_rounded, color: Color(0xffffc83d), size: 44),
              const SizedBox(height: 8),
              Text(fa ? 'بیرون می‌روید؟' : 'Leave the game?', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              Text(body, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xffbfe6ff), fontSize: 14, height: 1.6, fontWeight: FontWeight.w700)),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(child: _exitBtn(fa ? 'بیرون می‌روم' : 'Leave', const Color(0xffe53935), const Color(0xff9b1c1c), Icons.logout_rounded, () => Navigator.of(ctx).pop(true))),
                  const SizedBox(width: 12),
                  Expanded(child: _exitBtn(fa ? 'ادامه می‌دهم' : 'Continue', const Color(0xff43c85a), const Color(0xff1f8a34), Icons.play_arrow_rounded, () => Navigator.of(ctx).pop(false))),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
  return r == true;
}

Widget _exitBtn(String label, Color top, Color bottom, IconData ic, VoidCallback onTap) {
  return GestureDetector(
    onTap: onTap,
    child: Container(
      height: 50,
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: <Color>[top, bottom]),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white70, width: 2),
        boxShadow: const <BoxShadow>[BoxShadow(color: Colors.black45, blurRadius: 6, offset: Offset(0, 3))],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(ic, color: Colors.white, size: 22),
          const SizedBox(width: 6),
          Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w900))),
        ],
      ),
    ),
  );
}

/// دکمهٔ بازگشت سیستم و دکمهٔ بالای صفحه را وقتی [active] است به پرسش خروج می‌برد.
class _LudoExitGuard extends StatelessWidget {
  const _LudoExitGuard({required this.active, required this.child, this.multi = false, this.host = false});
  final bool active;
  final bool multi;
  final bool host;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !active,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final out = await _ludoConfirmExit(context, multi: multi, host: host);
        if (out && context.mounted) Navigator.of(context).pop();
      },
      child: child,
    );
  }
}

Widget _ludoRoundBtn(IconData ic, VoidCallback onTap) {
  return GestureDetector(
    onTap: onTap,
    child: Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: <Color>[Color(0xffffd76a), Color(0xffd9921f)]),
        border: Border.all(color: const Color(0xff7a4a14), width: 2),
        boxShadow: const <BoxShadow>[BoxShadow(color: Colors.black45, blurRadius: 6, offset: Offset(0, 3))],
      ),
      child: Icon(ic, color: const Color(0xff3b1d08), size: 26),
    ),
  );
}

/// تایمر باریک زیر روبان: نوار کم‌شونده + عدد؛ زیر ۱۰ ثانیه نارنجی و زیر ۵ ثانیه قرمز.
Widget _ludoThinTimer(int tl, [int total = 30]) {
  final t = tl < 0 ? 0 : (tl > 99 ? 99 : tl);
  final f = total <= 0 ? 0.0 : (t / total).clamp(0.0, 1.0).toDouble();
  final col = t <= 5 ? const Color(0xffff5a5a) : (t <= 10 ? const Color(0xffff9a3d) : const Color(0xffffc83d));
  return Directionality(
    textDirection: TextDirection.ltr,
    child: SizedBox(
      width: 230,
      height: 20,
      child: Row(
        children: [
          Icon(Icons.hourglass_bottom_rounded, color: col, size: 17),
          const SizedBox(width: 6),
          Expanded(
            child: Container(
              height: 8,
              decoration: BoxDecoration(color: Colors.black38, borderRadius: BorderRadius.circular(6), border: Border.all(color: const Color(0xfff0b53a), width: 1)),
              child: Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(widthFactor: f, child: Container(decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(6)))),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Text('00:${t.toString().padLeft(2, '0')}', style: TextStyle(color: col, fontSize: 13, fontWeight: FontWeight.w900, shadows: const <Shadow>[Shadow(color: Colors.black54, blurRadius: 3)])),
        ],
      ),
    ),
  );
}

String _ludoRanksLine(List<int> order, List<String> names) {
  const m = <String>['🥇', '🥈', '🥉', '4️⃣'];
  return <String>[for (var i = 0; i < order.length && i < 4; i++) if (order[i] >= 0 && order[i] < names.length) '${m[i]} ${names[order[i]]}'].join('   ');
}

/// صفحهٔ تمام‌قد منچ (۹:۱۶): پس‌زمینهٔ رنگی، عنوان، روبان (با پیام راهنما)، تایمر باریک و صفحهٔ کشیده تا پایین.
Widget _ludoStage({
  required BuildContext context,
  required String status,
  required String msg,
  required String ranks,
  required int tl,
  required VoidCallback onSettings,
  required Widget Function(double w, double h) boardBuilder,
  VoidCallback? onChat,
  int tlTotal = 30,
  Widget? overlay,
  Widget? bottomLeft,
  Widget? extra,
}) {
  const shadow = <Shadow>[Shadow(color: Colors.black87, blurRadius: 6, offset: Offset(0, 2))];
  final sideW = onChat != null ? 94.0 : 44.0;
  return Stack(
    fit: StackFit.expand,
    children: [
      const _LudoBackdrop(),
      SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 2, 8, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: sideW, child: Align(alignment: AlignmentDirectional.centerStart, child: _ludoRoundBtn(Icons.arrow_forward_rounded, () => Navigator.of(context).maybePop()))),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ShaderMask(
                          shaderCallback: (r) => const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: <Color>[Color(0xffffe9a0), Color(0xffffb300), Color(0xffd9791f)]).createShader(r),
                          child: Text(GameT.t('ludo'), style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w900, height: 1.05, shadows: shadow)),
                        ),
                        Text(status, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900, shadows: shadow)),
                        if (ranks.isNotEmpty) Text(ranks, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xffffe08a), fontSize: 12.5, fontWeight: FontWeight.w800, shadows: shadow)),
                        const SizedBox(height: 4),
                        SizedBox(
                          width: 250,
                          height: 46,
                          child: CustomPaint(
                            painter: const _LudoRibbonPainter(),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 26),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Text('cyrustourist', maxLines: 1, style: TextStyle(color: Color(0xff0b2a6b), fontWeight: FontWeight.w900, fontSize: 16, height: 1.1)),
                                  if (msg.isNotEmpty)
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(msg, maxLines: 1, style: const TextStyle(color: Color(0xff3b1d08), fontWeight: FontWeight.w800, fontSize: 12, height: 1.15)),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 5),
                        _ludoThinTimer(tl, tlTotal),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: sideW,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (onChat != null) ...[_ludoRoundBtn(Icons.chat_bubble_rounded, onChat), const SizedBox(width: 6)],
                        _ludoRoundBtn(Icons.settings_rounded, onSettings),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (ctx, cons) {
                  final aw = cons.maxWidth;
                  final ah = cons.maxHeight - 2;
                  final w = max(120.0, aw);
                  final h = max(120.0, min(ah, w * 1.9)); // تا جای ممکن از بالا و پایین کشیده می‌شود
                  return Center(child: boardBuilder(w, h));
                },
              ),
            ),
            if (extra != null) extra,
            if (bottomLeft != null) Padding(padding: const EdgeInsets.fromLTRB(10, 0, 10, 4), child: Align(alignment: AlignmentDirectional.centerStart, child: bottomLeft)),
          ],
        ),
      ),
      const Positioned(left: 14, right: 14, bottom: 22, child: IgnorePointer(child: LudoBubbleLine())),
      if (overlay != null) Positioned.fill(child: overlay),
    ],
  );
}

// ----------------------------------------------------------------- پایان بازی: رتبه‌بندی، والتر مارک سایروس‌توریست، برگ‌های رنگی

class _LudoConfetti extends StatefulWidget {
  const _LudoConfetti();

  @override
  State<_LudoConfetti> createState() => _LudoConfettiState();
}

class _LudoConfettiState extends State<_LudoConfetti> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 7))..repeat();
  final Random _r = Random(5);
  late final List<List<double>> _p = List<List<double>>.generate(
    70,
    (_) => <double>[_r.nextDouble(), _r.nextDouble(), (1 + _r.nextInt(2)).toDouble(), 7 + _r.nextDouble() * 9, _r.nextDouble() * 6.28, _r.nextDouble(), _r.nextDouble() * 2],
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) => CustomPaint(size: Size.infinite, painter: _LudoConfettiPainter(_c.value, _p)),
    );
  }
}

class _LudoConfettiPainter extends CustomPainter {
  const _LudoConfettiPainter(this.t, this.p);
  final double t;
  final List<List<double>> p;
  static const List<Color> _cols = <Color>[Color(0xffffc83d), Color(0xff4cd964), Color(0xffff5a5a), Color(0xff4fc3f7), Color(0xffff9800), Color(0xffba68c8), Colors.white];

  @override
  void paint(Canvas canvas, Size size) {
    for (final e in p) {
      final y = (((t * e[2]) + e[1]) % 1.0) * (size.height + 60) - 30;
      final x = e[0] * size.width + sin(t * 6.28 * 2 + e[4]) * 22;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(e[4] + t * 6.28 * (1 + e[6]));
      final c = _cols[(e[5] * _cols.length).floor() % _cols.length];
      final s = e[3];
      if (e[5] < 0.55) {
        final leaf = Path()
          ..moveTo(0, -s)
          ..quadraticBezierTo(s * 0.9, -s * 0.2, 0, s)
          ..quadraticBezierTo(-s * 0.9, -s * 0.2, 0, -s)
          ..close();
        canvas.drawPath(leaf, Paint()..color = c);
        canvas.drawLine(Offset(0, -s), Offset(0, s), Paint()..color = Colors.black26..strokeWidth = 1);
      } else {
        canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: s, height: s * 0.5), Paint()..color = c);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _LudoConfettiPainter old) => old.t != t;
}

class _LudoPodium extends StatefulWidget {
  const _LudoPodium({
    required this.order,
    required this.names,
    required this.colors,
    required this.avatars,
    required this.meIndex,
    required this.gained,
    required this.onAgain,
    required this.onBack,
    this.footer,
    this.resultCard,
    this.showAgain = true,
  });
  final Widget? resultCard;
  final bool showAgain;
  final List<int> order;
  final List<String> names;
  final List<Color> colors;
  final List<String> avatars;
  final int meIndex;
  final int gained;
  final VoidCallback onAgain;
  final VoidCallback onBack;
  final Widget? footer;

  @override
  State<_LudoPodium> createState() => _LudoPodiumState();
}

class _LudoPodiumState extends State<_LudoPodium> {
  // ADMIN 90: برنده (یا بازی چندنفره‌ی هم‌گوشی) آتش‌بازی + آهنگ شادی + بارش سکه می‌بیند؛ بقیه فقط یک فانفار کوتاه
  bool get _iWon => widget.meIndex < 0 || (widget.order.isNotEmpty && widget.order.first == widget.meIndex);

  @override
  void initState() {
    super.initState();
    if (!_iWon) {
      Future<void>.delayed(const Duration(milliseconds: 900), () {
        if (mounted) GameFx.win();
      });
    }
  }

  Widget _avatar(int k, double s) {
    final name = k < widget.names.length ? widget.names[k] : '?';
    final col = k < widget.colors.length ? widget.colors[k] : gGold;
    final init = name.isEmpty ? '?' : String.fromCharCode(name.runes.first);
    final Widget photo = k == widget.meIndex ? _myAvatar(s, const SizedBox.shrink()) : (k < widget.avatars.length && widget.avatars[k].isNotEmpty ? HokmAvatar(avatar: widget.avatars[k], size: s) : const SizedBox.shrink());
    return SizedBox(
      width: s,
      height: s,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: s,
            height: s,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: col, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
            child: Text(init, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: s * 0.45)),
          ),
          ClipOval(child: SizedBox(width: s, height: s, child: photo)),
        ],
      ),
    );
  }

  Widget _row(int i, List<int> order) {
    const medals = <String>['🥇', '🥈', '🥉', '4️⃣'];
    final k = order[i];
    final name = k < widget.names.length ? widget.names[k] : '?';
    final first = i == 0;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: first ? 10 : 6),
      decoration: BoxDecoration(
        color: first ? const Color(0x33ffd23f) : const Color(0x22ffffff),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: first ? gGold : Colors.white24, width: first ? 2 : 1),
      ),
      child: Row(
        children: [
          Text(medals[i < 4 ? i : 3], style: TextStyle(fontSize: first ? 30 : 24)),
          const SizedBox(width: 10),
          _avatar(k, first ? 46 : 38),
          const SizedBox(width: 10),
          Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: first ? 17 : 14))),
          if (k == widget.meIndex) Text(GameT.fa ? 'شما' : 'You', style: const TextStyle(color: gGold, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order.isEmpty ? <int>[0] : widget.order;
    return Stack(
      children: [
        Positioned.fill(child: Container(color: const Color(0xb3050b24))),
        const Positioned.fill(child: IgnorePointer(child: _LudoConfetti())),
        if (_iWon) const Positioned.fill(child: IgnorePointer(child: LudoVictoryFx())),
        Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Container(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: <Color>[Color(0xff1b3f9a), Color(0xff0b1d55)]),
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(color: const Color(0xfff0b53a), width: 3),
                  boxShadow: const <BoxShadow>[BoxShadow(color: Color(0xaa000000), blurRadius: 24, offset: Offset(0, 8))],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(23),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: IgnorePointer(
                          child: Center(
                            child: Transform.rotate(
                              angle: -0.45,
                              child: const Text('cyrustourist', style: TextStyle(color: Color(0x22ffffff), fontSize: 46, fontWeight: FontWeight.w900, letterSpacing: 2)),
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text('🏆', style: TextStyle(fontSize: 54)),
                            Text(GameT.fa ? 'پایان بازی' : 'Game over', style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 20)),
                            for (var i = 0; i < order.length && i < 4; i++) _row(i, order),
                            const SizedBox(height: 10),
                            if (widget.resultCard != null)
                              widget.resultCard!
                            else
                              Text(
                                widget.gained > 0 ? '🪙 ${GameT.t('gained', <String, String>{'n': '${widget.gained}'})}' : GameT.t('no_reward'),
                                style: const TextStyle(color: Colors.white70, fontSize: 13),
                              ),
                            if (widget.footer != null) widget.footer!,
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                if (widget.showAgain) ...[
                                  Expanded(
                                    child: FilledButton(
                                      style: FilledButton.styleFrom(backgroundColor: gGold, foregroundColor: gBg, padding: const EdgeInsets.symmetric(vertical: 12)),
                                      onPressed: widget.onAgain,
                                      child: Text(GameT.t('play_again'), style: const TextStyle(fontWeight: FontWeight.w900)),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                ],
                                Expanded(
                                  child: OutlinedButton(
                                    style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white38), padding: const EdgeInsets.symmetric(vertical: 12)),
                                    onPressed: widget.onBack,
                                    child: Text(GameT.t('back')),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// صفحهٔ منچ با مهره‌ها. [movable] مهره‌های قابل انتخابِ بازیکنِ نوبت است (خالی = لمس غیرفعال).
Widget _buildLudoBoard({
  required double w,
  double? h,
  required List<int> seats,
  required List<List<int>> toks,
  required int turn,
  required List<int> movable,
  required void Function(int pl, int i) onTap,
  int? die,
  bool rolling = false,
  bool canRoll = false,
  VoidCallback? onRoll,
  bool over = false,
  int meIndex = 0,
  List<int> hide = const <int>[],
}) {
  final hh = h ?? w;
  final u = w / 15;
  final uy = hh / 15;
  final q = (meIndex >= 0 && meIndex < seats.length) ? ((2 - seats[meIndex]) % 4) : 0;
  Offset rotU(Offset p) {
    var r = p;
    for (var n = 0; n < q; n++) {
      final dx = r.dx - 7.5;
      final dy = r.dy - 7.5;
      r = Offset(7.5 - dy, 7.5 + dx);
    }
    return r;
  }

  final count = seats.length * 4;
  final groups = <String, List<int>>{};
  final keys = List<String>.filled(count, '');
  for (var pl = 0; pl < seats.length; pl++) {
    for (var i = 0; i < 4; i++) {
      final p = toks[pl][i];
      String key;
      if (p >= 1 && p <= _Ludo.n - 1) {
        key = 't${_Ludo.trackIndex(seats[pl], p)}';
      } else if (p >= _Ludo.n && p <= _Ludo.fin - 1) {
        key = 'h$pl-$p';
      } else {
        key = 'u$pl-$i';
      }
      keys[pl * 4 + i] = key;
      groups.putIfAbsent(key, () => <int>[]).add(pl * 4 + i);
    }
  }
  final children = <Widget>[
    Positioned.fill(child: RepaintBoundary(child: ValueListenableBuilder<String>(valueListenable: LudoPrefs.board, builder: (_, __, ___) => ValueListenableBuilder<int>(valueListenable: LudoAdv.look, builder: (_, __, ___) => CustomPaint(painter: _LudoPainter(activeSeat: seats[turn], q: q)))))),
    Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _LudoYardPainter(seats: seats, q: q, activeSeat: seats[turn])))),
  ];
  final pieceKids = <MapEntry<double, Widget>>[];
  for (var id = 0; id < count; id++) {
    final pl = id ~/ 4;
    final i = id % 4;
    if (hide.contains(pl)) continue; // بازیکن اخراج‌شده: مهره‌هایش از صفحه برداشته می‌شود
    final p = toks[pl][i];
    var c = p == 0 ? _yardSlotScreen((seats[pl] + q) % 4, i) : rotU(_Ludo.unit(seats, pl, i, p));
    if (p != 0) c = Offset(c.dx, 7.5 + (c.dy - 7.5) * _Ludo.layout.vk);
    final grp = groups[keys[id]]!;
    if (grp.length > 1) {
      final a = 2 * pi * grp.indexOf(id) / grp.length;
      c = c + Offset(cos(a) * 0.24, sin(a) * 0.24);
    }
    final d = (p == _Ludo.fin ? 0.5 : 0.88) * u;
    final hit = max(d, u * 1.15) * LudoPrefs.hitScale;
    final canTap = pl == turn && movable.contains(i);
    final isMe = pl == meIndex;
    final baseCol = _ludoSeatColors[seats[pl]];
    pieceKids.add(MapEntry<double, Widget>(
      c.dy,
      AnimatedPositioned(
        key: ValueKey<int>(id),
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeInOut,
        left: c.dx * u - hit / 2,
        top: c.dy * uy - hit / 2,
        width: hit,
        height: hit,
        child: IgnorePointer(
          ignoring: !canTap,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: LudoPrefs.instantTouch ? null : () => onTap(pl, i),
            onTapDown: LudoPrefs.instantTouch ? (_) => onTap(pl, i) : null,
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                if (canTap) _LudoBlinkRing(d: hit * 1.05, color: gGold),
                AnimatedBuilder(
                  animation: Listenable.merge(<Listenable>[_lookColor, _lookFrame]),
                  builder: (_, __) => Center(child: _ludoPiece(isMe ? _myPieceColor(baseCol) : baseCol, d, glow: canTap, frame: isMe ? _lookFrame.value : 0)),
                ),
              ],
            ),
          ),
        ),
      ),
    ));
  }
  // مهره‌های پایین‌تر روی مهره‌های بالاتر کشیده می‌شوند (حس سه‌بعدی)
  pieceKids.sort((a, b) => a.key.compareTo(b.key));
  children.addAll(pieceKids.map((e) => e.value));
  if (die != null) {
    children.add(
      Positioned(
        left: 6 * u - _dieHitPad() * 3 * u,
        top: 7.5 * uy - 1.5 * u - _dieHitPad() * 3 * u,
        width: 3 * u * (1 + 2 * _dieHitPad()),
        height: 3 * u * (1 + 2 * _dieHitPad()),
        child: _CenterDie(
          size: 3 * u,
          die: die,
          rolling: rolling,
          enabled: canRoll && onRoll != null,
          active: !over,
          onRoll: onRoll ?? () {},
          color: _ludoSeatColors[seats[turn]],
          pawns: _pawnStates(toks[turn], _Ludo.fin),
        ),
      ),
    );
  }
  return SizedBox(width: w, height: hh, child: Stack(clipBehavior: Clip.none, children: children));
}

class LudoPage extends StatefulWidget {
  const LudoPage({super.key, required this.mode, this.level = BotLevel.normal, this.players = 2});
  final DiceMode mode;
  final BotLevel level;

  /// ۲ (قرمز و زرد) یا ۴ بازیکن
  final int players;

  @override
  State<LudoPage> createState() => _LudoPageState();
}

class _LudoPageState extends State<LudoPage> {
  final GameWallet _w = GameWallet.instance;
  final Random _rnd = Random();
  late final List<int> seats = _ludoSeats(widget.players);
  late final List<List<int>> toks = <List<int>>[for (var i = 0; i < seats.length; i++) <int>[0, 0, 0, 0]];
  int turn = 0;
  int die = 1;
  bool rolling = false;
  bool busy = false;
  bool awaiting = false;
  int pendingRoll = 0;
  List<int> movable = <int>[];
  int yardTries = 0;
  int winner = -1;
  String msg = '';
  int gained = 0;
  bool resultReady = false;
  int _gen = 0;
  final List<int> order = <int>[]; // ترتیب تمام کردن بازیکن‌ها (رتبه ۱، ۲، ۳ …)
  int _tl = 30; // ثانیهٔ باقی‌ماندهٔ نوبتِ بازیکن انسانی
  Timer? _tm;
  String _tk = '';

  // جان‌ها (بازی با ربات): بازیکن ۳ جان دارد؛ هر بار تمام‌شدن مهلت نوبت یک جان کم می‌شود و با تمام‌شدن جان‌ها از بازی بیرون می‌رود
  static const int _maxLives = 3;
  late List<int> lives = List<int>.filled(seats.length, _maxLives);
  int _lifeLeft = -1;
  bool _outWarn = false;
  Timer? _lifeTm;

  void _flashLife(int left) {
    GameFx.hit();
    _lifeTm?.cancel();
    setState(() => _lifeLeft = left);
    _lifeTm = Timer(const Duration(milliseconds: 3600), () {
      if (mounted) setState(() => _lifeLeft = -1);
    });
  }

  int _progress(int pl) => toks[pl].fold<int>(0, (a, b) => a + b);

  /// یک جان کم می‌شود. true = جان‌ها تمام شد، بازیکن بیرون رفت و بازی تمام شد.
  bool _loseLifeLocal() {
    if (!isBot || finished || lives.isEmpty) return false;
    final left = max(0, lives[0] - 1);
    setState(() => lives[0] = left);
    if (left > 0) {
      _flashLife(left);
      return false;
    }
    _gen++;
    final rest = <int>[for (var k = 1; k < seats.length; k++) k]..sort((a, b) => _progress(b).compareTo(_progress(a)));
    order
      ..clear()
      ..addAll(rest)
      ..add(0);
    GameFx.hit();
    setState(() {
      winner = order.first;
      busy = false;
      awaiting = false;
      movable = <int>[];
      _outWarn = true;
      _lifeLeft = -1;
    });
    _finish();
    return true;
  }

  bool get isBot => widget.mode == DiceMode.bot;
  bool get finished => winner >= 0;
  late final List<List<String>> _bots = isBot ? _pickBots(seats.length - 1, _rnd) : <List<String>>[];
  List<String> get avatars => isBot ? <String>['', for (final b in _bots) b[2]] : const <String>[];
  @override
  void initState() {
    super.initState();
    _Ludo.online = false;
    _Ludo.layout = LudoLayouts.byId(LudoPrefs.board.value);
    LudoPrefs.load().then((_) {
      if (!mounted) return;
      setState(() => _Ludo.layout = LudoLayouts.byId(LudoPrefs.board.value));
    });
    LudoTalk.reset();
    _lookLoad().then((_) {
      if (mounted) setState(() {});
    });
    SkinStore.load().then((_) {
      if (mounted) setState(() {});
    });
    _tm = Timer.periodic(const Duration(seconds: 1), (_) => _clock());
  }

  @override
  void dispose() {
    _tm?.cancel();
    _lifeTm?.cancel();
    super.dispose();
  }

  /// تایمر نوبت: اگر بازیکن در ۳۰ ثانیه تاس نزند یا مهره انتخاب نکند، خودکار انجام می‌شود.
  void _clock() {
    if (!mounted || finished) return;
    final key = '$turn|$awaiting|$busy|$rolling';
    if (key != _tk) {
      _tk = key;
      setState(() => _tl = 30);
      return;
    }
    if (!humanTurn || (busy && !awaiting)) return;
    setState(() => _tl--);
    if (_tl <= 0) {
      _tl = 30;
      if (isBot && turn == 0 && _loseLifeLocal()) return;
      if (awaiting) {
        final i = _Ludo.botPick(toks, seats, turn, pendingRoll, BotLevel.easy, _rnd);
        _onTokenTap(turn, i);
      } else {
        _roll();
      }
    }
  }

  bool isBotSeat(int pl) => isBot && pl != 0;
  bool get humanTurn => !finished && !isBotSeat(turn);

  List<String> get names {
    final n = seats.length;
    if (isBot) {
      return <String>[GameT.t('you'), for (final b in _bots) _botLabel(b)];
    }
    return <String>[for (var k = 1; k <= n; k++) _dt('player_n', <String, String>{'n': '$k'})];
  }

  int _home(int pl) => toks[pl].where((p) => p == _Ludo.fin).length;

  void _openChat() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: gPanel,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (c) => Directionality(
        textDirection: gDir,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(12, 4, 12, 12 + MediaQuery.of(c).viewInsets.bottom),
            child: BotChatBox(botName: GameT.t('robot'), useLudoLog: true),
          ),
        ),
      ),
    );
  }

  Future<void> _openSettings() async {
    await _showLudoSettings(
      context,
      onBoard: () => showSkinSheet(context, game: 'ludo', title: 'طرح صفحه منچ', names: <String>[for (final k in kLudoSkins) k.name], prices: <int>[for (final k in kLudoSkins) k.price], preview: ludoPreview, onChanged: () => setState(() {})),
      onChat: isBot ? _openChat : null,
    );
    await _applyBoard();
  }

  /// تختهٔ تازه‌انتخاب‌شده را همان وسط بازی اعمال می‌کند.
  Future<void> _applyBoard() async {
    if (!mounted) return;
    final next = LudoLayouts.byId(LudoPrefs.board.value);
    final cur = _Ludo.layout;
    if (next.id == cur.id) return;
    final sameTrack = next.n == cur.n && next.laneLen == cur.laneLen;
    final untouched = toks.every((row) => row.every((p) => p == 0));
    if (sameTrack || untouched) {
      setState(() => _Ludo.layout = next);
      return;
    }
    if (finished) return; // دست بعد با تختهٔ تازه شروع می‌شود
    // طول مسیر فرق دارد (مسیر کوتاه): جای مهره‌ها قابل انتقال نیست
    final fa = GameT.fa;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: gDir,
        child: AlertDialog(
          title: Text(fa ? 'طول مسیر این تخته فرق دارد' : 'This board has a different track'),
          content: Text(fa ? 'برای استفاده از آن باید دست تازه شروع شود.' : 'A new game is needed to use it.'),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(fa ? 'ادامهٔ همین دست' : 'Keep playing')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: const Color(0xff17a673), foregroundColor: Colors.white),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(fa ? 'شروع دست تازه' : 'New game'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && mounted) _restart();
  }

  void _restart() {
    _gen++;
    LudoTalk.reset();
    setState(() {
      for (final row in toks) {
        for (var i = 0; i < 4; i++) {
          row[i] = 0;
        }
      }
      turn = 0;
      die = 1;
      rolling = false;
      busy = false;
      awaiting = false;
      pendingRoll = 0;
      movable = <int>[];
      yardTries = 0;
      winner = -1;
      msg = '';
      gained = 0;
      resultReady = false;
      order.clear();
      _tl = 30;
      lives = List<int>.filled(seats.length, _maxLives);
      _lifeLeft = -1;
      _outWarn = false;
    });
  }

  Future<void> _roll() async {
    if (busy || awaiting || finished) return;
    final gen = _gen;
    setState(() {
      busy = true;
      rolling = true;
      msg = '';
    });
    for (var i = 0; i < LudoPrefs.spinFrames; i++) {
      await Future<void>.delayed(Duration(milliseconds: LudoPrefs.ms(70)));
      if (!mounted || gen != _gen) return;
      setState(() => die = _rnd.nextInt(6) + 1);
    }
    final r = _rnd.nextInt(6) + 1;
    GameFx.roll();
    setState(() {
      die = r;
      rolling = false;
    });
    await Future<void>.delayed(Duration(milliseconds: LudoPrefs.ms(300)));
    if (!mounted || gen != _gen) return;
    await _afterRoll(r, gen);
  }

  Future<void> _afterRoll(int r, int gen) async {
    final opts = _Ludo.legal(toks, turn, r);
    if (opts.isEmpty) {
      final allYard = toks[turn].every((p) => p == 0);
      final again = allYard && yardTries < 2;
      setState(() => msg = allYard ? _dt('need_six') : _dt('no_move'));
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (!mounted || gen != _gen) return;
      setState(() {
        if (again) {
          yardTries++;
        } else {
          yardTries = 0;
          turn = _Ludo.nextTurn(toks, turn);
        }
        busy = false;
        msg = '';
      });
      _maybeBot(gen);
      return;
    }
    if (isBotSeat(turn)) {
      await Future<void>.delayed(Duration(milliseconds: LudoAdv.think(500, _rnd)));
      if (!mounted || gen != _gen) return;
      final i = _Ludo.botPick(toks, seats, turn, r, widget.level, _rnd);
      await _doMove(i, r, gen);
      return;
    }
    if (opts.length == 1 && !LudoPrefs.manual.value) {
      await Future<void>.delayed(const Duration(milliseconds: 350));
      if (!mounted || gen != _gen) return;
      await _doMove(opts.first, r, gen);
      return;
    }
    setState(() {
      awaiting = true;
      pendingRoll = r;
      movable = opts;
      msg = _dt('pick');
    });
  }

  void _onTokenTap(int pl, int i) {
    if (!awaiting || pl != turn || !movable.contains(i) || finished) return;
    final r = pendingRoll;
    final gen = _gen;
    setState(() {
      awaiting = false;
      movable = <int>[];
      msg = '';
    });
    _doMove(i, r, gen);
  }

  /// ربات‌ها بر پایهٔ نتیجهٔ حرکت پیام می‌دهند (زدن، خوردن، شش، رسیدن به مرکز)
  void _botReact(int who, List<List<int>> before, int r, int cap) {
    if (!isBot) return;
    LudoTalk.afterMove(
      who: who,
      roll: r,
      cap: cap,
      fin: _Ludo.fin,
      before: before,
      after: toks,
      n: seats.length,
      isBot: isBotSeat,
      nameOf: (pl) => LudoTalk.tag(_bots[pl - 1]),
    );
  }

  Future<void> _doMove(int i, int r, int gen) async {
    final who = turn;
    var cap = 0;
    final before = LudoTalk.copy(toks);
    setState(() {
      cap = _Ludo.move(toks, seats, who, i, r);
      msg = cap > 0 ? _dt('captured') : '';
    });
    if (cap > 0) {
      GameFx.hit();
    } else {
      GameFx.move();
    }
    _botReact(who, before, r, cap);
    await Future<void>.delayed(const Duration(milliseconds: 650));
    if (!mounted || gen != _gen) return;
    if (_home(who) == 4) {
      // ADMIN 90: بازی با اولین برنده تمام می‌شود؛ بقیه به ترتیب پیشرفت رتبه می‌گیرند
      order.add(who);
      final rest = <int>[for (var k = 0; k < seats.length; k++) if (!order.contains(k)) k]..sort((a, b) => _progress(b).compareTo(_progress(a)));
      order.addAll(rest);
      GameFx.win();
      setState(() {
        winner = order.first;
        busy = false;
        awaiting = false;
        movable = <int>[];
      });
      _finish();
      return;
    }
    final extra = r == 6 || cap > 0 || toks[who][i] == _Ludo.fin;
    setState(() {
      if (!extra) turn = _Ludo.nextTurn(toks, turn);
      yardTries = 0;
      busy = false;
      if (extra) msg = _dt('extra');
    });
    _maybeBot(gen);
  }

  void _maybeBot(int gen) {
    if (!isBotSeat(turn) || finished) return;
    Future<void>.delayed(Duration(milliseconds: LudoAdv.think(800, _rnd)), () {
      if (!mounted || gen != _gen || finished || !isBotSeat(turn) || busy || awaiting) return;
      _roll();
    });
  }

  Future<void> _finish() async {
    final String result;
    final String level;
    if (isBot) {
      result = winner == 0 ? 'win' : 'loss';
      level = widget.level.name;
    } else {
      result = 'win';
      level = 'local';
    }
    if (isBot) {
      LudoTalk.afterGame(winner: winner, n: seats.length, isBot: isBotSeat, nameOf: (pl) => LudoTalk.tag(_bots[pl - 1]));
    }
    final g = await _w.reportOffline(result, level, game: 'ludo');
    if (!mounted) return;
    setState(() {
      gained = g;
      resultReady = true;
    });
  }

  String _statusText() {
    final n = names;
    if (finished) {
      if (isBot) return winner == 0 ? GameT.t('you_win') : GameT.t('you_lose');
      return GameT.t('wins', <String, String>{'n': n[winner]});
    }
    if (isBot && turn == 0) return GameT.t('your_turn');
    if (isBot && seats.length == 2) return GameT.t('opp_turn');
    return GameT.t('turn_of', <String, String>{'n': n[turn]});
  }

  @override
  Widget build(BuildContext context) {
    final n = names;
    return _LudoExitGuard(
      active: !finished,
      multi: seats.length > 2,
      child: Directionality(
      textDirection: gDir,
      child: Scaffold(
        backgroundColor: gBg,
        body: _ludoStage(
          context: context,
          status: _statusText(),
          msg: msg,
          ranks: _ludoRanksLine(order, n),
          tl: _tl,
          onSettings: _openSettings,
          onChat: isBot ? _openChat : null,
          boardBuilder: (w, h) => _ludoArena(
            w: w,
            h: h,
            seats: seats,
            names: n,
            home: <int>[for (var k = 0; k < seats.length; k++) _home(k)],
            turn: turn,
            over: finished,
            timeLeft: humanTurn ? _tl : 0,
            timeTotal: 30,
            yard: <int>[for (var k = 0; k < seats.length; k++) toks[k].where((p) => p == 0).length],
            onMyPieces: () => _showPieceShop(context),
            mine: humanTurn,
            avatars: avatars,
            meIndex: isBot ? 0 : -1,
            lives: isBot ? lives : const <int>[],
            board: _buildLudoBoard(
              w: w,
              h: h,
              seats: seats,
              toks: toks,
              turn: turn,
              movable: awaiting ? movable : const <int>[],
              onTap: _onTokenTap,
              die: die,
              rolling: rolling,
              canRoll: humanTurn && !busy && !awaiting,
              onRoll: _roll,
              over: finished,
              meIndex: isBot ? 0 : -1,
            ),
          ),
          overlay: finished
              ? Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    Positioned.fill(
                      child: _LudoPodium(
                        order: order.isEmpty ? <int>[winner] : order,
                        names: n,
                        colors: <Color>[for (final s in seats) _ludoSeatColors[s]],
                        avatars: avatars,
                        meIndex: isBot ? 0 : -1,
                        gained: gained,
                        onAgain: _restart,
                        onBack: () => Navigator.of(context).pop(),
                      ),
                    ),
                    if (_outWarn) LudoOutBanner(stake: 0, onClose: () => setState(() => _outWarn = false)),
                  ],
                )
              : (_lifeLeft >= 0 ? LudoLifeAlert(left: _lifeLeft) : null),
        ),
      ),
    ),
    );
  }
}

/// تختهٔ فعلی (تم رنگی یا طرح انتخابی)؛ همان قاعدهٔ _LudoPainter.
LudoSkin _ludoCurSkin() => LudoAdv.themeSkin ?? kLudoSkins[SkinStore.idx('ludo', kLudoSkins.length) == 0 ? kLudoSkins.length - 2 : SkinStore.idx('ludo', kLudoSkins.length)];

bool _ludoPersepActive() => identical(_ludoCurSkin(), kPersepolisSkin);

class _LudoPainter extends CustomPainter {
  _LudoPainter({required this.activeSeat, this.q = 0}) : skin = LudoAdv.themeSkin ?? kLudoSkins[SkinStore.idx('ludo', kLudoSkins.length) == 0 ? kLudoSkins.length - 2 : SkinStore.idx('ludo', kLudoSkins.length)];
  final int activeSeat;
  final int q; // چرخش صفحه (۹۰ درجه‌ای) تا جایگاه من پایین‌سمت‌راست باشد
  final LudoSkin skin;
  final int lk = LudoAdv.look.value; // تغییر تم یا پررنگی ستاره = کشیدن دوباره
  final String lid = _Ludo.layout.id;

  Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t) ?? a;

  bool get persep => identical(skin, kPersepolisSkin);

  /// یک «توپ» براق روی مسیر: سفید برای خانه‌های معمولی، رنگی برای ستون پایانی.
  void _hole(Canvas canvas, Offset o, double r, {Color? ring, Color? tint, bool star = false, bool solid = false, Color? starColor}) {
    final tn = tint ?? skin.hole;
    canvas.drawCircle(
      o + Offset(0, r * 0.16),
      r * 1.02,
      Paint()
        ..color = const Color(0x55000000)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.12),
    );
    final rect = Rect.fromCircle(center: o, radius: r);
    canvas.drawCircle(
      o,
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.45),
          colors: (solid || persep)
              ? <Color>[_mix(tn, Colors.white, 0.6), tn, _mix(tn, Colors.black, 0.38)]
              : <Color>[Colors.white, tn, _mix(tn, const Color(0xff8fa3c4), 0.55)],
          stops: const <double>[0, 0.55, 1],
        ).createShader(rect),
    );
    if (ring != null) {
      canvas.drawCircle(
        o,
        r * 0.82,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.24
          ..color = ring,
      );
    }
    canvas.drawCircle(
      o,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.1
        ..color = const Color(0x55000000),
    );
    if (star) {
      final lv = LudoAdv.starLevel.value;
      if (lv == 0) {
        final tp = TextPainter(
          text: TextSpan(text: '★', style: TextStyle(color: starColor ?? const Color(0xff9aa6b8), fontSize: r * 1.25)),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, o - Offset(tp.width / 2, tp.height / 2));
      } else {
        ludoPaintStar(canvas, o, r * (lv >= 2 ? 0.86 : 0.8), starColor ?? const Color(0xff1f3a8a), level: lv, goldAtMax: starColor == null);
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final L = _Ludo.layout;
    // صفحه می‌تواند بلندتر از پهنایش باشد (۹:۱۶): ux عرض هر خانه، uy ارتفاع هر خانه؛ دایره‌ها همیشه گرد می‌مانند.
    final ux = size.width / 15;
    final uy = size.height / 15;
    final full = Offset.zero & size;

    // نقطهٔ خانه‌ای (در شبکهٔ ۱۵×۱۵) بعد از چرخش صفحه روی پیکسل
    Offset pt(double x, double y) {
      var dx = x - 7.5;
      var dy = y - 7.5;
      for (var n = 0; n < q; n++) {
        final t = dx;
        dx = -dy;
        dy = t;
      }
      return Offset((7.5 + dx) * ux, (7.5 + dy * L.vk) * uy);
    }

    if (L.scene != 0) {
      _paintScenicBoard(canvas, size, L, pt);
      return;
    }

    if (persep && L.cross) {
      persepPaintBoard(canvas, size, L);
    } else {
      // قاب
      canvas.drawRRect(
        RRect.fromRectAndRadius(full, Radius.circular(ux * 0.6)),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[skin.frameA, skin.frameB],
          ).createShader(full),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(full.deflate(ux * 0.18), Radius.circular(ux * 0.45)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = ux * 0.07
          ..color = skin.rim.withAlpha(204),
      );

      // صفحهٔ روشن: صلیب (کلاسیک و کوتاه) یا چندضلعیِ ضخیم (ستاره، کوه، جنگل)
      final Path plate;
      if (L.cross) {
        plate = Path.combine(
          PathOperation.union,
          Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTWH((7.5 - L.crossHalf) * ux, 6 * uy, 2 * L.crossHalf * ux, 3 * uy), Radius.circular(ux * 0.5))),
          Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(6 * ux, (7.5 - L.crossHalf) * uy, 3 * ux, 2 * L.crossHalf * uy), Radius.circular(ux * 0.5))),
        );
      } else {
        plate = Path();
        for (var i = 0; i < L.outline.length; i++) {
          final o = pt(L.outline[i].dx, L.outline[i].dy);
          if (i == 0) {
            plate.moveTo(o.dx, o.dy);
          } else {
            plate.lineTo(o.dx, o.dy);
          }
        }
        plate.close();
      }
      final plateStroke = L.cross ? 0.0 : L.plateW * ux;
      canvas.drawPath(
        plate.shift(Offset(0, ux * 0.14)),
        Paint()
          ..color = const Color(0x66000000)
          ..style = plateStroke > 0 ? PaintingStyle.stroke : PaintingStyle.fill
          ..strokeWidth = plateStroke
          ..strokeJoin = StrokeJoin.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
      final plateShader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[skin.plateA, skin.plateB],
      ).createShader(full);
      canvas.drawPath(plate, Paint()..shader = plateShader);
      if (plateStroke > 0) {
        canvas.drawPath(
          plate,
          Paint()
            ..shader = plateShader
            ..style = PaintingStyle.stroke
            ..strokeWidth = plateStroke
            ..strokeJoin = StrokeJoin.round,
        );
      }
    }

    // خانه‌های مسیر اصلی
    final hr = ux * L.cellR;
    for (var i = 0; i < L.n; i++) {
      final o = pt(L.track[i].dx, L.track[i].dy);
      final startOwner = i % L.quarter == 0 ? i ~/ L.quarter : -1;
      if (startOwner >= 0) {
        _hole(canvas, o, hr, ring: _ludoSeatColors[startOwner], star: true, starColor: _ludoSeatColors[startOwner]);
      } else {
        _hole(canvas, o, hr, star: L.safe.contains(i), starColor: persep ? const Color(0xff4a2812) : null);
      }
    }

    // ستون‌های پایانی رنگی
    for (var k = 0; k < 4; k++) {
      for (var n = 0; n < L.laneLen; n++) {
        _hole(canvas, pt(L.lane[k][n].dx, L.lane[k][n].dy), ux * L.laneR, tint: _ludoSeatColors[k], solid: true);
      }
    }

    // مرکز: چهار قطاع رنگی
    final c = Offset(7.5 * ux, 7.5 * uy);
    if (persep) {
      persepPaintHub(canvas, c, ux, q, _ludoSeatColors);
      return;
    }
    final hub = Rect.fromCircle(center: c, radius: 1.45 * ux);
    canvas.drawCircle(c, 1.58 * ux, Paint()..color = const Color(0x66000000));
    const starts = <double>[3 * pi / 4, -3 * pi / 4, -pi / 4, pi / 4];
    for (var k = 0; k < 4; k++) {
      canvas.drawArc(hub, starts[k] + q * pi / 2, pi / 2, true, Paint()..color = _ludoSeatColors[k]);
    }
    canvas.drawCircle(
      c,
      1.45 * ux,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = ux * 0.12
        ..color = const Color(0xfff0c36a),
    );
    canvas.drawCircle(c, 0.42 * ux, Paint()..color = const Color(0xfffff3cf));
    canvas.drawCircle(
      c,
      0.42 * ux,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = ux * 0.08
        ..color = const Color(0xffd9a441),
    );
  }

  /// تخته‌های منظره‌دار: فقط ظاهر؛ خانه‌ها همان خانه‌های منطق بازی‌اند.
  void _paintScenicBoard(Canvas canvas, Size size, LudoLayout L, Offset Function(double, double) pt) {
    final w = size.width;
    final h = size.height;
    final ux = w / 15;
    final uy = h / 15;
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(ux * 0.6)));
    _paintLudoScene(canvas, size, L.scene);
    canvas.restore();

    // صفحهٔ چوبی بیضی
    final c = Offset(w / 2, h / 2);
    final disc = Rect.fromCenter(center: c, width: 14.7 * ux, height: 14.7 * L.vk * uy + 0.4 * ux);
    canvas.drawOval(
      disc.shift(Offset(0, ux * 0.35)),
      Paint()
        ..color = const Color(0x88000000)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, ux * 0.35),
    );
    canvas.drawOval(disc, Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: <Color>[Color(0xffb8743c), Color(0xff6b3716)]).createShader(disc));
    final face = disc.deflate(ux * 0.32);
    canvas.drawOval(face, Paint()..shader = const RadialGradient(colors: <Color>[Color(0xfffff1d6), Color(0xffe4bd85)]).createShader(face));
    canvas.save();
    canvas.clipPath(Path()..addOval(face));
    final grain = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = ux * 0.05
      ..color = const Color(0x22804a1c);
    for (var x = face.left + ux * 0.4; x < face.right; x += ux * 0.75) {
      canvas.drawPath(
        Path()
          ..moveTo(x, face.top)
          ..cubicTo(x + ux * 0.5, face.top + face.height * 0.33, x - ux * 0.5, face.top + face.height * 0.66, x + ux * 0.15, face.bottom),
        grain,
      );
    }
    canvas.restore();

    final hr = ux * L.cellR;
    for (var i = 0; i < L.n; i++) {
      final o = pt(L.track[i].dx, L.track[i].dy);
      final owner = i % L.quarter == 0 ? i ~/ L.quarter : -1;
      if (owner >= 0) {
        _hole(canvas, o, hr, ring: _ludoSeatColors[owner], tint: const Color(0xfff7ead0), star: true, starColor: _ludoSeatColors[owner]);
      } else {
        _hole(canvas, o, hr, tint: const Color(0xffc9955c), solid: true, star: L.safe.contains(i), starColor: const Color(0xff5a2d0c));
      }
    }
    for (var k = 0; k < 4; k++) {
      for (var n = 0; n < L.laneLen; n++) {
        _hole(canvas, pt(L.lane[k][n].dx, L.lane[k][n].dy), ux * L.laneR, tint: _ludoSeatColors[k], solid: true);
      }
    }
    canvas.drawCircle(c, 1.65 * ux, Paint()..color = const Color(0xff7a421b));
    canvas.drawCircle(c, 1.42 * ux, Paint()..color = const Color(0xfff6dfb4));
  }

  @override
  bool shouldRepaint(covariant _LudoPainter old) => old.activeSeat != activeSeat || old.skin != skin || old.q != q || old.lk != lk || old.lid != lid;
}

/// منظرهٔ پشت تخته (با کد کشیده می‌شود؛ بدون عکس و بدون افزایش حجم برنامه).
void _paintLudoScene(Canvas canvas, Size size, int scene) {
  final w = size.width;
  final h = size.height;
  final rnd = Random(7);
  void band(double top, double bottom, List<Color> colors) {
    final r = Rect.fromLTRB(0, top * h, w, bottom * h);
    canvas.drawRect(r, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: colors).createShader(r));
  }

  void pine(double x, double y, double s, Color color) {
    canvas.drawRect(Rect.fromLTWH(x - s * 0.08, y - s * 0.2, s * 0.16, s * 0.3), Paint()..color = const Color(0xff4a2a12));
    for (var i = 0; i < 3; i++) {
      final by = y - s * 0.15 - i * s * 0.35;
      final half = s * (0.48 - i * 0.11);
      canvas.drawPath(
        Path()
          ..moveTo(x - half, by)
          ..lineTo(x, by - s * 0.6)
          ..lineTo(x + half, by)
          ..close(),
        Paint()..color = Color.lerp(color, Colors.white, i * 0.08)!,
      );
    }
  }

  void trees(double from, double to, int count, Color color) {
    for (var i = 0; i < count; i++) {
      final t = i / count;
      pine(rnd.nextDouble() * w, h * (from + (to - from) * t), w * (0.09 + 0.06 * t), Color.lerp(color, Colors.black, rnd.nextDouble() * 0.3)!);
    }
  }

  if (scene == 1) {
    band(0, 0.09, const <Color>[Color(0xff5ec8ff), Color(0xffd9f4ff)]);
    final sun = Offset(w * 0.64, h * 0.042);
    canvas.drawCircle(sun, w * 0.11, Paint()..shader = const RadialGradient(colors: <Color>[Color(0xaafff3b0), Color(0x00fff3b0)]).createShader(Rect.fromCircle(center: sun, radius: w * 0.11)));
    canvas.drawCircle(sun, w * 0.048, Paint()..color = const Color(0xffffe066));
    band(0.09, 0.24, const <Color>[Color(0xff0a6fb5), Color(0xff35c9d6)]);
    final foam = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.008
      ..strokeCap = StrokeCap.round
      ..color = const Color(0x99ffffff);
    for (var i = 0; i < 26; i++) {
      final x = rnd.nextDouble() * w;
      final y = h * (0.1 + rnd.nextDouble() * 0.12);
      canvas.drawArc(Rect.fromLTWH(x, y, w * 0.07, w * 0.03), 3.4, 2.6, false, foam);
    }
    band(0.23, 0.74, const <Color>[Color(0xfff7dfa3), Color(0xffe2b870)]);
    canvas.drawPath(
      Path()
        ..moveTo(0, h * 0.235)
        ..quadraticBezierTo(w * 0.25, h * 0.215, w * 0.5, h * 0.235)
        ..quadraticBezierTo(w * 0.75, h * 0.255, w, h * 0.232),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.022
        ..color = Colors.white,
    );
    band(0.72, 1, const <Color>[Color(0xff3f9b4b), Color(0xff0c3d1f)]);
    trees(0.75, 1.02, 60, const Color(0xff1f7a3a));
  } else {
    band(0, 0.26, const <Color>[Color(0xffffb76b), Color(0xffffe7b8)]);
    for (var i = 0; i < 3; i++) {
      final x = w * (0.2 + 0.32 * i);
      canvas.drawPath(
        Path()
          ..moveTo(x - w * 0.34, h * 0.2)
          ..lineTo(x, h * (0.045 + 0.025 * (i % 2)))
          ..lineTo(x + w * 0.34, h * 0.2)
          ..close(),
        Paint()..color = Color.lerp(const Color(0xff5b7fa6), const Color(0xff2f4f74), i / 3)!,
      );
    }
    band(0.19, 1, const <Color>[Color(0xff5cab4f), Color(0xff0a3319)]);
    trees(0.17, 0.27, 34, const Color(0xff2c7d3f));
    trees(0.3, 0.72, 46, const Color(0xff2f8a42));
    trees(0.74, 1.02, 60, const Color(0xff1c6b33));
  }
}

// ================================================================= منچ جمعی (گوشی‌های نزدیک، بدون اینترنت)

class _ChatMsg {
  const _ChatMsg(this.name, this.text, this.mine);
  final String name;
  final String text;
  final bool mine;
}

class _OpenRoom {
  _OpenRoom(this.code, this.hostUid, this.hostName, this.count, this.ts, {this.back = false});
  final bool back; // بازی شروع شده و این گوشی عضو آن است: «بازگشت به بازی»
  final String code;
  final String hostUid;
  final String hostName;
  int count;
  int ts;
}

/// منچ ۲ تا ۴ نفره بین چند گوشی نزدیک (Nearby، بدون اینترنت). یک گوشی «میزبان» است؛
/// قوانین و تاس فقط روی میزبان اجرا می‌شود و وضعیت بازی به بقیه فرستاده می‌شود.
/// اگر بازیکنی از برد خارج شود، میزبان نوبت او را خودکار بازی می‌کند.
class LudoNearbyPage extends StatefulWidget {
  const LudoNearbyPage({super.key, this.online = false});

  /// true = منچ ۴ نفرهٔ آنلاین (اینترنت)؛ false = گوشی‌های نزدیک بدون اینترنت
  final bool online;

  @override
  State<LudoNearbyPage> createState() => _LudoNearbyPageState();
}

class _LudoNearbyPageState extends State<LudoNearbyPage> {
  OnlineWire? _ow;
  late final LudoWire _mesh = widget.online ? _newOnline() : NearbyWire();

  LudoWire _newOnline() {
    final w = OnlineWire();
    _ow = w;
    return w;
  }
  final GameWallet _w = GameWallet.instance;
  final Random _rnd = Random();
  StreamSubscription<Map<String, dynamic>>? _sub;
  Timer? _tick;
  bool _starting = false;

  // لابی
  String stage = 'menu'; // menu | host | join | play
  bool isHost = false;
  bool joined = false;
  String code = '';
  String hostUid = '';
  final List<String> ids = <String>[];
  final List<String> pnames = <String>[];
  final Map<String, String> avOf = <String, String>{}; // uid → آواتار
  int _rosTick = 0;
  Timer? _profT;
  final Map<String, _OpenRoom> rooms = <String, _OpenRoom>{};

  // چت بین بازیکنان
  bool chatOn = true;
  bool _chatUp = false;
  final List<int> order = <int>[]; // ترتیب تمام کردن بازیکن‌ها
  final List<_ChatMsg> chat = <_ChatMsg>[];
  int _lastChatMs = 0;

  // بازی
  List<int> seats = <int>[0, 2];
  List<List<int>> toks = <List<int>>[];
  int turn = 0;
  int die = 1;
  String ph = 'roll'; // roll | rolling | shown | pick | over
  List<int> movable = <int>[];
  String msgKey = '';
  int winner = -1;
  int seq = 0;
  int yardTries = 0;
  bool busy = false;
  int gained = 0;
  bool reported = false;
  bool resultReady = false;
  bool lost = false;
  int _gen = 0;
  int _lastSnap = 0;

  // جان‌ها (فقط منچ آنلاین): هر بازیکن ۳ جان؛ هر بار تمام شدن مهلت نوبت یک جان کم می‌کند، سومی بازیکن را بیرون می‌اندازد
  static const int _maxLives = 3;
  List<int> lives = <int>[];
  final List<int> outOrder = <int>[]; // اخراج‌شده‌ها به ترتیب خروج
  final Map<int, int> _dropAt = <int, int>{};
  bool _outBannerClosed = false;
  int _lifeLeft = -1; // هشدار از دست رفتن جان (۳٫۶ ثانیه نمایش)
  Timer? _lifeTm;
  // بلیت تاس: میزبان با هر تاسِ پذیرفته‌شده بلیت را بالا می‌برد؛ کلیک تکراری یا کهنهٔ مهمان رد می‌شود
  int _rollTicket = 0; // میزبان
  int _rollTk = 0; // مهمان: آخرین بلیتی که دیده
  int _rollSentTk = -1;
  int _rollSentAt = 0;

  // زمان نوبت (روی میزبان اجرا می‌شود؛ به بقیه «ثانیه‌ی باقی‌مانده» فرستاده می‌شود)
  int dlMs = 0;
  String _dlKey = '';
  int tl = 0;
  int tlAt = 0;
  Timer? _clock;
  final Map<int, int> _timeouts = <int, int>{};

  // آنلاین: نوع بازی (رایگان / با سکه) و نتیجهٔ سکه‌ای
  int _stake = 0;
  List<Map<String, dynamic>> _stakes = <Map<String, dynamic>>[];
  int _myCoins = 0;
  bool _cfgLoading = false;
  String _modeErr = '';
  int _myPlace = 0;
  int _paid = 0;
  bool _coinDone = false;
  bool _refunded = false;
  bool _guest = false; // حریف آنلاین نبود: بازی مهمان، بدون ورودی و جایزه
  int get _feeNow => _guest ? 0 : ((_ow?.stake ?? 0) > 0 ? _ow!.stake : _stake);
  void _guestSnack() => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(GameT.fa ? 'مهمون ما باشید، سکه‌ای کسر نشد 🎁' : 'Be our guest, no coins were deducted 🎁')));
  bool _bannerClosed = false;
  int _goTries = 0;

  // آنلاین
  String _bootErr = '';
  bool _profSent = false;
  bool _going = false;
  int _lobbyEnd = 0;
  int _lobbyCap = 0;
  String _readyKey = '';
  Timer? _fakeT;
  Timer? _idleT;

  // بازی دوباره
  final Set<String> rmVotes = <String>{};
  bool rmSent = false;

  int get me => ids.indexOf(_mesh.myUid);

  @override
  void initState() {
    super.initState();
    _Ludo.layout = LudoLayouts.byId(LudoPrefs.board.value);
    // گوشی‌های نزدیک: تختهٔ میزبان برای همه اعمال می‌شود (در پیام وضعیت 'bd'). فقط منچ آنلاین (سکه‌ای) کلاسیک می‌ماند.
    _Ludo.online = widget.online;
    LudoPrefs.load();
    LudoTalk.reset();
    _lookLoad().then((_) {
      if (mounted) setState(() {});
    });
    SkinStore.load().then((_) {
      if (mounted) setState(() {});
    });
    LudoPrefs.name.addListener(_profChanged);
    LudoPrefs.avatar.addListener(_profChanged);
    _mesh.attach();
    _sub = _mesh.events.listen(_onEvent);
    _mesh.addListener(_onMesh);
    _tick = Timer.periodic(const Duration(seconds: 2), (_) => _onTick());
    _clock = Timer.periodic(const Duration(seconds: 1), (_) => _clockTick());
    LudoTalk.human = widget.online;
    if (widget.online) _openModePicker();
  }

  @override
  void dispose() {
    _Ludo.online = false;
    _gen++;
    _profT?.cancel();
    LudoPrefs.name.removeListener(_profChanged);
    LudoPrefs.avatar.removeListener(_profChanged);
    _clock?.cancel();
    _lifeTm?.cancel();
    if (stage == 'join' && joined && code.isNotEmpty) {
      _send(<String, dynamic>{'g': 'lu_leave', 'to': hostUid, 'code': code});
    }
    _tick?.cancel();
    _sub?.cancel();
    _mesh.removeListener(_onMesh);
    _mesh.detach();
    _fakeT?.cancel();
    _idleT?.cancel();
    LudoTalk.human = false;
    _ow?.dispose();
    super.dispose();
  }

  void _send(Map<String, dynamic> m) => _mesh.send(m);

  void _onMesh() {
    if (!mounted) return;
    if (widget.online) _syncOnline();
    setState(() {});
    if (stage == 'play' && isHost) _maybeAuto();
  }

  void _onTick() {
    if (!mounted || !_mesh.running) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (stage == 'host') {
      if (widget.online) {
        _sendRoster();
      } else {
        _send(<String, dynamic>{'g': 'lu_open', 'code': code, 'cnt': ids.length});
      }
    } else if (stage == 'join') {
      rooms.removeWhere((k, v) => now - v.ts > 7000);
      if (code.isNotEmpty && !joined) {
        _send(<String, dynamic>{'g': 'lu_join', 'to': hostUid, 'code': code, 'nm': LudoPrefs.display(_mesh.myName), 'av': LudoPrefs.avatarForNet});
      }
      setState(() {});
    } else if (stage == 'play') {
      if (isHost) {
        _send(_snap());
        if (!widget.online) _send(<String, dynamic>{'g': 'lu_open', 'code': code, 'cnt': ids.length, 'back': true, 'ids': ids});
        if (++_rosTick % 5 == 0) _sendRoster();
      } else if (!lost && now - _lastSnap > 15000 && ph != 'over') {
        setState(() => lost = true);
      }
    }
  }

  // ---------------------------------------------------------------- آنلاین

  String _onlineErr(String e) {
    final fa = GameT.fa;
    if (e == 'net') return fa ? 'اینترنت وصل نیست. دوباره تلاش کنید.' : 'No internet. Try again.';
    if (e == 'disabled') return fa ? 'بازی آنلاین در این ساعت‌ها بسته است؛ بازی با ربات و گوشی نزدیک همیشه باز است.' : 'Online play is closed at this hour.';
    if (e == 'no_coins') return fa ? 'سکهٔ شما برای این ورودی کافی نیست.' : 'Not enough coins for this entry.';
    if (e == 'bad_stake') return fa ? 'این مبلغ ورودی معتبر نیست. دوباره انتخاب کنید.' : 'Invalid entry amount.';
    if (e == 'not_registered' || e == 'no_name' || e == 'auth_required') return fa ? 'برای بازی آنلاین ابتدا در برنامه وارد حساب شوید.' : 'Please sign in to play online.';
    return fa ? 'پیدا کردن بازی انجام نشد. دوباره تلاش کنید.' : 'Could not find a game. Try again.';
  }

  Future<void> _openModePicker() async {
    setState(() {
      stage = 'mode';
      _modeErr = '';
      _cfgLoading = true;
    });
    final j = await OnlineWire.fetchConfig();
    if (!mounted) return;
    setState(() {
      _cfgLoading = false;
      if (j != null && j['success'] == true) {
        _stakes = (j['stakes'] as List? ?? const <dynamic>[]).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        _myCoins = (j['coins'] as num?)?.toInt() ?? 0;
      } else {
        _stakes = <Map<String, dynamic>>[];
      }
    });
  }

  void _pickMode(int stake) {
    if (stake > 0 && _myCoins < stake) {
      setState(() => _modeErr = GameT.fa ? 'سکهٔ شما برای این ورودی کافی نیست.' : 'Not enough coins for this entry.');
      return;
    }
    _stake = stake;
    _bootOnline();
  }

  Widget _modeBody() => LudoModePicker(loading: _cfgLoading, stakes: _stakes, coins: _myCoins, error: _modeErr, onFree: () => _pickMode(0), onStake: _pickMode);

  Future<void> _bootOnline() async {
    final w = _ow;
    if (w == null) return;
    setState(() {
      stage = 'boot';
      _bootErr = '';
      _profSent = false;
      _going = false;
    });
    var nm = '';
    try {
      final prof = await UserProfileService.load();
      nm = prof.displayName.trim().isNotEmpty ? prof.displayName.trim() : prof.username.trim();
    } catch (_) {}
    if (nm.isEmpty) nm = 'Traveler';
    final err = await w.matchmake(LudoPrefs.display(nm), stakeCoins: _stake);
    if (!mounted) return;
    if (err != null) {
      setState(() => _bootErr = _onlineErr(err));
      return;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    isHost = w.isHost;
    code = w.roomId;
    hostUid = 'p0';
    joined = true;
    ids.clear();
    pnames.clear();
    if (isHost) {
      ids.add('p0');
      pnames.add(_lname(w.myName));
      _lobbyEnd = now + 14000;
      _lobbyCap = now + 32000;
      setState(() => stage = 'host');
      _scheduleFakeJoin();
    } else {
      for (final m in w.members) {
        ids.add(m.uid);
        pnames.add(_lname(m.name));
      }
      setState(() => stage = 'join');
    }
  }

  /// میزبان: وضعیت اتاق از ورکر + اتصال‌های مستقیم را با فهرست بازیکن‌ها هماهنگ می‌کند.
  void _syncOnline() {
    final w = _ow;
    if (w == null) return;
    if (w.lastError == 'room_gone' && stage != 'play' && _bootErr.isEmpty) {
      _fakeT?.cancel();
      _bootErr = GameT.fa ? 'اتاق بسته شد. دوباره جستجو کنید.' : 'The room closed. Search again.';
      stage = 'boot';
      return;
    }
    if (stage == 'host' && isHost) {
      final now = DateTime.now().millisecondsSinceEpoch;
      var changed = false;
      final live = <String, String>{for (final m in w.members) m.uid: _lname(m.name)};
      for (var k = ids.length - 1; k >= 0; k--) {
        if (ids[k].startsWith('p') && ids[k] != 'p0' && !live.containsKey(ids[k])) {
          ids.removeAt(k);
          if (k < pnames.length) pnames.removeAt(k);
          changed = true;
        }
      }
      for (final e in live.entries) {
        if (ids.contains(e.key)) continue;
        if (ids.length >= 4) {
          final bi = ids.lastIndexWhere(_isBotId);
          if (bi < 0) continue;
          ids.removeAt(bi);
          pnames.removeAt(bi);
        }
        ids.add(e.key);
        pnames.add(e.value);
        changed = true;
        _lobbyEnd = min(_lobbyCap, max(_lobbyEnd, now + 9000));
      }
      if (ids.where((e) => !_isBotId(e)).length >= 4) _lobbyEnd = min(_lobbyEnd, now + 1500);
      final rk = w.members.where((m) => m.slot != 0 && w.peerReady(m.slot)).map((m) => m.slot).join(',');
      if (rk != _readyKey) {
        _readyKey = rk;
        changed = true;
      }
      if (changed) _sendRoster();
    } else if (!isHost && w.hostLinked && !_profSent && hostUid.isNotEmpty) {
      _profSent = true;
      _send(<String, dynamic>{'g': 'lu_prof', 'to': hostUid, 'code': code, 'nm': LudoPrefs.display(_mesh.myName), 'av': LudoPrefs.avatarForNet});
    }
  }

  // لابی میزبان: شمارش معکوس و پر شدن آرام جای خالی (بازیکن‌های همراه)
  void _scheduleFakeJoin() {
    _fakeT?.cancel();
    _fakeT = Timer(Duration(milliseconds: 2500 + _rnd.nextInt(4500)), () {
      if (!mounted || _going || stage != 'host') return;
      if (ids.length < 4 && DateTime.now().millisecondsSinceEpoch < _lobbyEnd - 2500) _addFakeBot(announce: true);
      _scheduleFakeJoin();
    });
  }

  void _addFakeBot({bool announce = false}) {
    if (ids.length >= 4) return;
    final p = LudoOnlineBots.pick(_rnd, pnames.toSet(), HokmPrefs.avatars.length);
    final id = 'bot:${_rnd.nextInt(1 << 30)}-${ids.length}';
    setState(() {
      ids.add(id);
      pnames.add(_lname(p.name));
      avOf[id] = p.av;
    });
    _sendRoster();
    if (announce) LudoTalk.botSay(_lname(p.name), 'greet', onSay: _botOnSay);
  }

  void _lobbyTick() {
    if (!mounted || _going) return;
    if (DateTime.now().millisecondsSinceEpoch >= _lobbyEnd) {
      _onlineGo();
      return;
    }
    setState(() {});
  }

  Future<void> _onlineGo() async {
    if (_going || !isHost) return;
    _going = true;
    _fakeT?.cancel();
    setState(() {});
    // صبر تا اتصال همهٔ بازیکن‌های واقعی برقرار شود: مستقیم (WebRTC) یا از مسیر جایگزین ورکر (بعد از ۶ ثانیه خودکار)
    final w = _ow;
    final t0 = DateTime.now().millisecondsSinceEpoch;
    while (w != null && mounted && DateTime.now().millisecondsSinceEpoch - t0 < 12000 && w.members.any((m) => m.slot != 0 && !w.peerReady(m.slot))) {
      await Future<void>.delayed(const Duration(milliseconds: 400));
    }
    if (!mounted) return;
    final slots = <int>[0, if (w != null) for (final m in w.members) if (m.slot != 0 && w.peerReady(m.slot)) m.slot];
    _guest = false;
    var err = await w?.closeRoom(slots);
    if (!mounted) return;
    // بدون حریف واقعی: خطا نده، بازی مهمان ادامه پیدا کند
    if (err != null && err != 'no_coins' && !(err == 'kicked' && _goTries < 2) && slots.length == 1) {
      _guest = true;
      err = null;
      w?.leave();
      _guestSnack();
    }
    if (err != null) {
      final fa = GameT.fa;
      if (err == 'kicked' && _goTries < 2 && w != null) {
        // بازیکنی که سکهٔ کافی نداشت از اتاق بیرون شد؛ سکهٔ بقیه برگشته است. دوباره تلاش می‌کنیم.
        _goTries++;
        for (final s in w.lastKicked) {
          final k = ids.indexOf('p$s');
          if (k >= 0) {
            ids.removeAt(k);
            if (k < pnames.length) pnames.removeAt(k);
          }
        }
        _going = false;
        _lobbyEnd = DateTime.now().millisecondsSinceEpoch + 4000;
        _sendRoster();
        setState(() {});
        return;
      }
      setState(() {
        _going = false;
        _bootErr = err == 'need_players'
            ? (fa ? 'بازیکن واقعی دیگری برای بازی سکه‌ای پیدا نشد. سکه‌ای از شما کم نشد؛ دوباره تلاش کنید یا بازی رایگان را انتخاب کنید.' : 'No other real player was found for a coin game. No coins were deducted. Try again or play a free game.')
            : err == 'no_coins'
                ? (fa ? 'سکهٔ شما برای شروع این بازی کافی نیست.' : 'You do not have enough coins to start this game.')
                : (fa ? 'شروع بازی انجام نشد. اینترنت را بررسی و دوباره تلاش کنید.' : 'Could not start the game. Check your connection and try again.');
        stage = 'boot';
      });
      return;
    }
    if (!_guest && (w?.stake ?? 0) > 0) GameWallet.instance.refresh(); // موجودی بعد از کسر ورودی
    // کسی که وصل نشد از لیست بیرون می‌رود تا بازی منتظرش نماند
    for (var k = ids.length - 1; k >= 0; k--) {
      final id = ids[k];
      if (id != 'p0' && id.startsWith('p') && w != null && (_guest || !w.peerReady(int.tryParse(id.substring(1)) ?? -1))) {
        ids.removeAt(k);
        if (k < pnames.length) pnames.removeAt(k);
      }
    }
    _hostStart();
    _startIdleChat();
    final bots = <int>[for (var k = 0; k < ids.length; k++) if (_isBotId(ids[k])) k];
    if (bots.isNotEmpty) LudoTalk.botSay(pnames[bots[_rnd.nextInt(bots.length)]], 'greet', onSay: _botOnSay);
  }

  void _startIdleChat() {
    _idleT?.cancel();
    _idleT = Timer.periodic(const Duration(seconds: 25), (_) {
      if (!mounted || !isHost || stage != 'play' || winner >= 0 || _rnd.nextInt(100) > 45) return;
      final bots = <int>[for (var k = 0; k < ids.length; k++) if (_isBotId(ids[k])) k];
      if (bots.isEmpty) return;
      LudoTalk.botSay(pnames[bots[_rnd.nextInt(bots.length)]], 'idle', onSay: _botOnSay);
    });
  }

  /// یکی از بازیکن‌های همراه گاهی به پیام آدم‌ها جواب می‌دهد.
  void _botReplyTo(String t) {
    if (!widget.online || !isHost || !LudoAdv.botChat.value || _rnd.nextInt(100) > 55) return;
    final bots = <int>[for (var k = 0; k < ids.length; k++) if (_isBotId(ids[k])) k];
    final r = LudoTalk.reply(t);
    if (bots.isEmpty || r == null) return;
    final nm = pnames[bots[_rnd.nextInt(bots.length)]];
    Future<void>.delayed(Duration(milliseconds: 1500 + _rnd.nextInt(2500)), () {
      if (!mounted) return;
      LudoTalk.show(nm, r);
      _botOnSay(nm, r);
    });
  }

  Widget _onlineBody() {
    final fa = GameT.fa;
    if (stage == 'mode') return _modeBody();
    if (stage == 'boot') {
      return Column(
        children: [
          const SizedBox(height: 70),
          if (_bootErr.isEmpty) const Center(child: CircularProgressIndicator(color: gGold)),
          const SizedBox(height: 18),
          Text(_bootErr.isEmpty ? (fa ? 'در حال پیدا کردن بازیکن…' : 'Finding players…') : _bootErr, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, height: 1.8)),
          if (_bootErr.isNotEmpty) ...[
            const SizedBox(height: 14),
            _bigButton(Icons.refresh_rounded, fa ? 'تلاش دوباره' : 'Try again', () {
              _ow?.dispose();
              _ow = null;
              Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => const LudoNearbyPage(online: true)));
            }),
          ],
        ],
      );
    }
    final left = isHost ? max(0, ((_lobbyEnd - DateTime.now().millisecondsSinceEpoch) / 1000).ceil()) : 0;
    final linked = isHost || (_ow?.hostLinked ?? false);
    final rows = <Widget>[];
    for (var k = 0; k < 4; k++) {
      if (k < ids.length) {
        rows.add(Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(16), border: Border.all(color: gLine)),
          child: Row(
            children: [
              HokmAvatar(avatar: ids[k] == _mesh.myUid ? LudoPrefs.avatar.value : (avOf[ids[k]] ?? ''), size: 34),
              const SizedBox(width: 10),
              Expanded(child: Text(k < pnames.length ? pnames[k] : '', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800))),
              if (ids[k] == _mesh.myUid) Text(fa ? 'شما' : 'You', style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 12)),
              if (isHost && ids[k] != _mesh.myUid && ids[k].startsWith('p') && _ow != null)
                (_ow!.peerReady(int.tryParse(ids[k].substring(1)) ?? -1)
                    ? const Icon(Icons.check_circle_rounded, color: Color(0xff3ddc84), size: 20)
                    : const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: gGold))),
            ],
          ),
        ));
      } else {
        rows.add(_row(fa ? 'در حال جستجوی بازیکن…' : 'Searching for a player…', trailing: const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: gGold))));
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 6),
        if ((_ow?.stake ?? _stake) > 0)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
            decoration: BoxDecoration(color: const Color(0x22ffd23f), borderRadius: BorderRadius.circular(14), border: Border.all(color: gGold.withOpacity(0.6))),
            child: Text(
              fa ? '🪙 بازی با سکه · ورودی ${ludoFmt(_ow?.stake ?? _stake)} (هنگام شروع از موجودی کم می‌شود)' : '🪙 Coin game · entry ${ludoFmt(_ow?.stake ?? _stake)} (deducted at start)',
              textAlign: TextAlign.center,
              style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 13, height: 1.7),
            ),
          ),
        Text(
          isHost ? (_going ? (fa ? 'در حال وصل کردن بازیکن‌ها…' : 'Connecting players…') : (fa ? 'شروع بازی تا $left ثانیه دیگر' : 'Game starts in $left s')) : (linked ? (fa ? 'منتظر شروع بازی…' : 'Waiting for the game to start…') : (fa ? 'در حال اتصال به بازیکن‌ها…' : 'Connecting to the players…')),
          textAlign: TextAlign.center,
          style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 15, height: 1.8),
        ),
        const SizedBox(height: 10),
        ...rows,
        if (isHost) _bigButton(Icons.play_arrow_rounded, fa ? 'شروع همین حالا' : 'Start now', _going ? null : _onlineGo),
        const SizedBox(height: 4),
        _chatBox(),
      ],
    );
  }

  // ---------------------------------------------------------------- زمان نوبت

  void _updateDeadline() {
    final waiting = winner < 0 && !busy && (ph == 'roll' || ph == 'pick');
    final key = waiting ? '$ph|$turn' : '';
    if (key.isEmpty) {
      dlMs = 0;
      _dlKey = '';
      return;
    }
    if (key != _dlKey) {
      _dlKey = key;
      dlMs = DateTime.now().millisecondsSinceEpoch + (ph == 'pick' ? 40 : 35) * 1000;
    }
  }

  int _tlNow() => dlMs == 0 ? 0 : max(0, ((dlMs - DateTime.now().millisecondsSinceEpoch) / 1000).ceil());

  int _secsLeft() {
    if (isHost) return _tlNow();
    if (tl <= 0) return 0;
    return max(0, tl - ((DateTime.now().millisecondsSinceEpoch - tlAt) / 1000).floor());
  }

  void _clockTick() {
    if (widget.online && stage == 'host') _lobbyTick();
    if (!mounted || stage != 'play') return;
    if (isHost && winner < 0 && dlMs > 0 && !_inSettings && DateTime.now().millisecondsSinceEpoch > dlMs && !busy) {
      _autoPlay();
      return;
    }
    setState(() {});
  }

  /// پایان مهلت: میزبان به‌جای بازیکن تاس می‌اندازد یا یک مهره را انتخاب می‌کند.
  void _autoPlay() {
    final pl = turn;
    if (pl >= ids.length) return;
    _timeouts[pl] = (_timeouts[pl] ?? 0) + 1;
    dlMs = 0;
    _dlKey = '';
    if (_loseLife(pl)) {
      _afterElimination(pl);
      return;
    }
    _noteLife(pl);
    if (ph == 'roll') {
      _hostRoll(pl);
    } else if (ph == 'pick') {
      _hostPick(_Ludo.botPick(toks, seats, turn, die, BotLevel.normal, _rnd));
    }
  }

  Future<void> _toggleNet() async {
    if (_starting) return;
    if (_mesh.running) {
      await _mesh.stop();
      return;
    }
    setState(() => _starting = true);
    final ok = await _mesh.start();
    if (!mounted) return;
    setState(() => _starting = false);
    if (!ok) gToast(context, _mesh.lastError.isEmpty ? GameT.t('nearby_perm') : '${GameT.t('nearby_perm')}\n(${_mesh.lastError.length > 70 ? _mesh.lastError.substring(0, 70) : _mesh.lastError})');
  }

  // ---------------------------------------------------------------- پیام‌ها

  void _onEvent(Map<String, dynamic> m) {
    if (!mounted) return;
    final g = '${m['g']}';
    if (!g.startsWith('lu_')) return;
    final from = '${m['u']}';
    final fromName = _lname(m['nm'] ?? m['n']);
    final toMe = '${m['to']}' == _mesh.myUid;
    if (g == 'lu_join' && toMe) {
      final av = '${m['av'] ?? ''}';
      if (av.length <= 12000) avOf[from] = av;
    }
    switch (g) {
      case 'lu_open':
        if (stage == 'join') {
          final c = '${m['code']}';
          final back = m['back'] == true;
          // اتاقِ در حال بازی فقط به اعضای خودش نشان داده می‌شود
          if (back && !((m['ids'] is List) && (m['ids'] as List<dynamic>).any((e) => '$e' == _mesh.myUid))) break;
          setState(() {
            rooms[from] = _OpenRoom(c, from, fromName, (m['cnt'] as num?)?.toInt() ?? 1, DateTime.now().millisecondsSinceEpoch, back: back);
          });
        }
        break;
      case 'lu_join':
        if (stage == 'host' && toMe && '${m['code']}' == code && !ids.contains(from) && ids.length < 4) {
          setState(() {
            ids.add(from);
            pnames.add(fromName);
          });
          _sendRoster();
        } else if ((stage == 'host' || stage == 'play') && isHost && toMe && ids.contains(from)) {
          _sendRoster();
          if (stage == 'play') _push();
        }
        break;
      case 'lu_prof':
        if (isHost && toMe && '${m['code']}' == code && ids.contains(from)) {
          final k = ids.indexOf(from);
          final nm = _lname(m['nm']);
          final av = '${m['av'] ?? ''}';
          setState(() {
            if (nm.isNotEmpty && k < pnames.length) pnames[k] = nm;
          });
          if (av.length <= 12000) avOf[from] = av;
          if (stage == 'play') {
            _push();
          } else {
            _sendRoster();
          }
        }
        break;
      case 'lu_leave':
        if (stage == 'host' && toMe && '${m['code']}' == code && ids.contains(from) && from != _mesh.myUid) {
          final k = ids.indexOf(from);
          setState(() {
            ids.removeAt(k);
            pnames.removeAt(k);
          });
          _sendRoster();
        }
        break;
      case 'lu_ros':
        if ((stage == 'join' || stage == 'play') && '${m['code']}' == code && from == hostUid) {
          final l = (m['ids'] as List<dynamic>).map((e) => '$e').toList();
          final n = (m['names'] as List<dynamic>).map((e) => '$e').toList();
          if (l.contains(_mesh.myUid)) {
            setState(() {
              ids
                ..clear()
                ..addAll(l);
              pnames
                ..clear()
                ..addAll(n);
              joined = true;
              _takeAvs(m, l);
            });
          }
        }
        break;
      case 'lu_s':
        if (!isHost && from == hostUid && '${m['code']}' == code && (stage == 'join' || stage == 'play')) _applySnap(m);
        break;
      case 'lu_rm':
        if (isHost && stage == 'play' && toMe && '${m['code']}' == code && ids.contains(from) && winner >= 0) {
          setState(() => rmVotes.add(from));
        }
        break;
      case 'lu_chat':
        if (chatOn && '${m['code']}' == code && ids.contains(from) && from != _mesh.myUid) {
          final t = '${m['t']}';
          if (t.isNotEmpty && t.length <= 80) {
            setState(() {
              chat.add(_ChatMsg(fromName, t, false));
              if (chat.length > 30) chat.removeAt(0);
            });
            LudoTalk.show(fromName, t);
            _botReplyTo(t);
          }
        }
        break;
      case 'lu_roll':
        if (isHost && stage == 'play' && toMe && '${m['code']}' == code && turn < ids.length && ids[turn] == from && !_isOut(turn)) {
          final rt = (m['rt'] as num?)?.toInt();
          if (rt != null && rt != _rollTicket) break; // کلیک تکراری/کهنه: تاس دوباره نمی‌افتد
          _timeouts[turn] = 0;
          _hostRoll(turn, manual: m['man'] == true);
        }
        break;
      case 'lu_pick':
        if (isHost && stage == 'play' && toMe && '${m['code']}' == code && turn < ids.length && ids[turn] == from) {
          _timeouts[turn] = 0;
          _hostPick((m['i'] as num?)?.toInt() ?? -1);
        }
        break;
    }
  }

  void _takeAvs(Map<String, dynamic> m, List<String> l) {
    final a = m['avs'];
    if (a is! List) return;
    for (var i = 0; i < l.length && i < a.length; i++) {
      avOf[l[i]] = '${a[i]}';
    }
  }

  /// تغییر نام یا عکس در تنظیمات: بازیکن از بازی بیرون انداخته نمی‌شود؛ فقط برای بقیه به‌روز می‌شود.
  void _profChanged() {
    _profT?.cancel();
    _profT = Timer(const Duration(milliseconds: 700), () {
      if (!mounted) return;
      final nm = LudoPrefs.display(_mesh.myName);
      final av = LudoPrefs.avatarForNet;
      if (isHost) {
        final k = ids.indexOf(_mesh.myUid);
        if (k >= 0 && k < pnames.length) setState(() => pnames[k] = nm);
        if (stage == 'play') {
          _push();
        } else if (stage == 'host') {
          _sendRoster();
        }
      } else if (joined && hostUid.isNotEmpty) {
        _send(<String, dynamic>{'g': 'lu_prof', 'to': hostUid, 'code': code, 'nm': nm, 'av': av});
      }
    });
  }

  void _sendRoster() {
    _send(<String, dynamic>{'g': 'lu_ros', 'code': code, 'ids': ids, 'names': pnames, 'avs': <String>[for (final id in ids) id == _mesh.myUid ? LudoPrefs.avatarForNet : (avOf[id] ?? '')]});
  }

  Map<String, dynamic> _snap() => <String, dynamic>{
        'g': 'lu_s',
        'code': code,
        'ids': ids,
        'names': pnames,
        'seats': seats,
        'toks': toks,
        'turn': turn,
        'die': die,
        'ph': ph,
        'mov': movable,
        'msg': msgKey,
        'win': winner,
        'ord': order,
        'seq': seq,
        'bd': _Ludo.layout.id,
        'tl': _tlNow(),
        'lv': lives,
        'out': outOrder,
        'rt': _rollTicket,
      };

  void _push() {
    seq++;
    _updateDeadline();
    _send(_snap());
    if (mounted) setState(() {});
  }

  void _applySnap(Map<String, dynamic> m) {
    final sq = (m['seq'] as num?)?.toInt() ?? 0;
    if (stage == 'play' && sq <= seq) {
      _lastSnap = DateTime.now().millisecondsSinceEpoch;
      if (lost) setState(() => lost = false);
      return;
    }
    final l = (m['ids'] as List<dynamic>).map((e) => '$e').toList();
    if (!l.contains(_mesh.myUid)) return;
    final prevMsg = msgKey;
    final prevSeq = seq;
    final prevLife = (me >= 0 && me < lives.length) ? lives[me] : -1;
    if (widget.online) _ow?.quiet();
    setState(() {
      seq = sq;
      stage = 'play';
      lost = false;
      tl = (m['tl'] as num?)?.toInt() ?? 0;
      if (m['bd'] != null) _Ludo.layout = LudoLayouts.byId(m['bd']);
      tlAt = DateTime.now().millisecondsSinceEpoch;
      _lastSnap = DateTime.now().millisecondsSinceEpoch;
      ids
        ..clear()
        ..addAll(l);
      pnames
        ..clear()
        ..addAll((m['names'] as List<dynamic>).map((e) => '$e'));
      seats = (m['seats'] as List<dynamic>).map((e) => (e as num).toInt()).toList();
      toks = <List<int>>[
        for (final r in (m['toks'] as List<dynamic>)) <int>[for (final x in (r as List<dynamic>)) (x as num).toInt()],
      ];
      turn = (m['turn'] as num).toInt();
      die = (m['die'] as num).toInt();
      ph = '${m['ph']}';
      movable = (m['mov'] as List<dynamic>).map((e) => (e as num).toInt()).toList();
      msgKey = '${m['msg']}';
      winner = (m['win'] as num).toInt();
      order
        ..clear()
        ..addAll(((m['ord'] as List<dynamic>?) ?? const <dynamic>[]).map((e) => (e as num).toInt()));
      lives = ((m['lv'] as List<dynamic>?) ?? const <dynamic>[]).map((e) => (e as num).toInt()).toList();
      outOrder
        ..clear()
        ..addAll(((m['out'] as List<dynamic>?) ?? const <dynamic>[]).map((e) => (e as num).toInt()));
      _rollTk = (m['rt'] as num?)?.toInt() ?? 0;
      if (_rollSentTk >= 0 && (_rollTk != _rollSentTk || ph != 'roll')) _rollSentTk = -1;
      if (winner < 0) {
        reported = false;
        resultReady = false;
        gained = 0;
        rmSent = false;
        if (!order.contains(me)) _bannerClosed = false;
      }
    });
    if (sq != prevSeq) {
      if (msgKey == 'captured' && prevMsg != 'captured') {
        GameFx.hit();
      } else if (ph == 'roll' || ph == 'pick') {
        GameFx.move();
      }
    }
    if (prevLife > 0 && me >= 0 && me < lives.length && lives[me] > 0 && lives[me] < prevLife) _flashLife(lives[me]);
    if (winner >= 0) {
      GameFx.win();
      _report();
    }
  }

  // ---------------------------------------------------------------- میزبان

  void _createGame() {
    if (!_mesh.running) return;
    code = _mesh.freshRoomCode();
    isHost = true;
    joined = true;
    ids
      ..clear()
      ..add(_mesh.myUid);
    pnames
      ..clear()
      ..add(LudoPrefs.display(_mesh.myName));
    setState(() => stage = 'host');
    _send(<String, dynamic>{'g': 'lu_open', 'code': code, 'cnt': 1});
  }

  void _openJoin() {
    isHost = false;
    joined = false;
    code = '';
    ids.clear();
    pnames.clear();
    setState(() => stage = 'join');
  }

  void _joinRoom(_OpenRoom r) {
    setState(() {
      code = r.code;
      hostUid = r.hostUid;
      joined = false;
    });
    _send(<String, dynamic>{'g': 'lu_join', 'to': hostUid, 'code': code, 'nm': LudoPrefs.display(_mesh.myName), 'av': LudoPrefs.avatarForNet});
    _mesh.retryUntil(<String, dynamic>{'g': 'lu_join', 'to': hostUid, 'code': code, 'nm': LudoPrefs.display(_mesh.myName), 'av': LudoPrefs.avatarForNet}, () => mounted && stage == 'join' && !joined);
  }

  void _hostStart() {
    if (ids.length < (widget.online ? 1 : 2)) return;
    _gen++;
    _Ludo.layout = LudoLayouts.byId(LudoPrefs.board.value);
    _fillBots();
    LudoTalk.reset();
    seats = _ludoSeats(ids.length);
    toks = <List<int>>[for (var i = 0; i < seats.length; i++) <int>[0, 0, 0, 0]];
    turn = 0;
    die = 1;
    ph = 'roll';
    movable = <int>[];
    msgKey = '';
    winner = -1;
    order.clear();
    lives = List<int>.filled(ids.length, _maxLives);
    outOrder.clear();
    _dropAt.clear();
    _outBannerClosed = false;
    _rollTicket++;
    yardTries = 0;
    busy = false;
    reported = false;
    resultReady = false;
    gained = 0;
    rmVotes.clear();
    _timeouts.clear();
    dlMs = 0;
    _dlKey = '';
    _myPlace = 0;
    _paid = 0;
    _coinDone = false;
    _refunded = false;
    _bannerClosed = false;
    stage = 'play';
    _lastSnap = DateTime.now().millisecondsSinceEpoch;
    _sendRoster();
    _push();
    _maybeAuto();
  }

  bool _isBotId(String id) => LudoAdv.isBotId(id);

  /// میزبان: جای خالی را با ربات پر می‌کند (تا ۴ نفر). ربات‌ها مثل آدم فکر می‌کنند و پیام می‌دهند.
  void _fillBots() {
    if (widget.online) {
      while (ids.length < 4) {
        _addFakeBot();
      }
      return;
    }
    for (var k = ids.length - 1; k >= 0; k--) {
      if (_isBotId(ids[k])) {
        ids.removeAt(k);
        if (k < pnames.length) pnames.removeAt(k);
      }
    }
    if (!LudoAdv.fillBots.value || ids.length >= 4) return;
    final bots = _pickBots(4 - ids.length, _rnd);
    for (var k = 0; k < bots.length; k++) {
      final id = 'bot:${_rnd.nextInt(1 << 30)}-$k';
      ids.add(id);
      pnames.add(LudoTalk.tag(bots[k]));
      avOf[id] = bots[k][2];
    }
  }

  /// پیام ربات برای همهٔ بازیکن‌ها (از طرف میزبان فرستاده می‌شود)
  void _botOnSay(String nm, String t) {
    if (!mounted || !isHost) return;
    _send(<String, dynamic>{'g': 'lu_chat', 'code': code, 't': t, 'nm': nm});
    setState(() {
      chat.add(_ChatMsg(nm, t, false));
      if (chat.length > 30) chat.removeAt(0);
    });
  }

  void _botReact(int who, List<List<int>> before, int r, int cap) {
    if (!isHost) return;
    LudoTalk.afterMove(
      who: who,
      roll: r,
      cap: cap,
      fin: _Ludo.fin,
      before: before,
      after: toks,
      n: seats.length,
      isBot: (pl) => pl < ids.length && _isBotId(ids[pl]),
      nameOf: (pl) => pnames[pl],
      onSay: _botOnSay,
    );
  }

  void _botEnd() {
    if (!isHost) return;
    LudoTalk.afterGame(
      winner: winner,
      n: seats.length,
      isBot: (pl) => pl < ids.length && _isBotId(ids[pl]),
      nameOf: (pl) => pnames[pl],
      onSay: _botOnSay,
    );
  }

  bool _gone(int pl) => pl != 0 && !_mesh.isReachable(ids[pl]);

  bool _isOut(int pl) => outOrder.contains(pl);
  bool _humanSeat(int pl) => pl >= 0 && pl < ids.length && !_isBotId(ids[pl]);

  /// میزبان: نوبت بعدی؛ بازیکن‌های تمام‌شده و اخراج‌شده رد می‌شوند.
  int _nextTurn(int cur) {
    var k = cur;
    for (var s = 0; s < seats.length; s++) {
      k = (k + 1) % seats.length;
      if (!_Ludo.done(toks, k) && !_isOut(k)) return k;
    }
    return cur;
  }

  List<int> _alive() => <int>[for (var k = 0; k < seats.length; k++) if (!_Ludo.done(toks, k) && !_isOut(k)) k];

  /// میزبان: یک جان کم می‌شود. true = جان‌ها تمام شد و بازیکن از بازی بیرون رفت (مهره‌هایش برداشته می‌شود).
  bool _loseLife(int pl) {
    if (!_humanSeat(pl) || _isOut(pl) || pl >= lives.length || winner >= 0) return false;
    lives[pl] = max(0, lives[pl] - 1);
    if (lives[pl] > 0) return false;
    outOrder.add(pl);
    toks[pl] = <int>[0, 0, 0, 0];
    return true;
  }

  /// هشدار برای خودِ بازیکن وقتی یک جانش کم شد.
  void _noteLife(int pl) {
    if (pl != me || pl < 0 || pl >= lives.length) return;
    _flashLife(lives[pl]);
  }

  void _flashLife(int left) {
    GameFx.hit();
    _lifeTm?.cancel();
    setState(() => _lifeLeft = left);
    _lifeTm = Timer(const Duration(milliseconds: 3600), () {
      if (mounted) setState(() => _lifeLeft = -1);
    });
  }

  void _finishAll(List<int> alive) {
    for (final a in alive) {
      if (!order.contains(a)) order.add(a);
    }
    for (final o in outOrder.reversed) {
      if (!order.contains(o)) order.add(o);
    }
    winner = order.first;
    ph = 'over';
    movable = <int>[];
    busy = false;
    _push();
    _botEnd();
    _report();
  }

  /// میزبان: بعد از اخراج یک بازیکن، بازی ادامه می‌یابد یا (اگر کسی برای ادامه نماند) تمام می‌شود.
  void _afterElimination(int pl) {
    final alive = _alive();
    if (alive.length <= 1) {
      _finishAll(alive);
      return;
    }
    if (turn == pl || _isOut(turn)) turn = _nextTurn(turn);
    yardTries = 0;
    ph = 'roll';
    movable = <int>[];
    msgKey = '';
    busy = false;
    _push();
    _maybeAuto();
  }

  void _maybeAuto() {
    if (!isHost || stage != 'play' || winner >= 0 || busy || ph != 'roll' || turn >= ids.length) return;
    if (!_gone(turn)) return;
    if (_humanSeat(turn)) {
      // بازیکن واقعیِ قطع‌شده: هر ۹ ثانیه یک جان کم می‌شود
      final now = DateTime.now().millisecondsSinceEpoch;
      if (now - (_dropAt[turn] ?? 0) > 9000) {
        _dropAt[turn] = now;
        final pl0 = turn;
        if (_loseLife(pl0)) {
          _afterElimination(pl0);
          return;
        }
        _noteLife(pl0);
        _push();
      }
    }
    final gen = _gen;
    final pl = turn;
    Future<void>.delayed(Duration(milliseconds: _isBotId(ids[pl]) ? LudoAdv.think(1500, _rnd) : 900), () {
      if (!mounted || gen != _gen) return;
      _hostRoll(pl);
    });
  }

  Future<void> _hostRoll(int pl, {bool manual = false}) async {
    if (!isHost || busy || ph != 'roll' || turn != pl || winner >= 0 || _isOut(pl)) return;
    final gen = _gen;
    _rollTicket++;
    busy = true;
    ph = 'rolling';
    msgKey = '';
    _push();
    await Future<void>.delayed(Duration(milliseconds: LudoPrefs.ms(700)));
    if (!mounted || gen != _gen) return;
    final r = _rnd.nextInt(6) + 1;
    die = r;
    GameFx.roll();
    final opts = _Ludo.legal(toks, turn, r);
    if (opts.isEmpty) {
      final allYard = toks[turn].every((p) => p == 0);
      final again = allYard && yardTries < 2;
      msgKey = allYard ? 'need_six' : 'no_move';
      ph = 'shown';
      _push();
      await Future<void>.delayed(const Duration(milliseconds: 900));
      if (!mounted || gen != _gen) return;
      if (again) {
        yardTries++;
      } else {
        yardTries = 0;
        turn = _nextTurn(turn);
      }
      ph = 'roll';
      msgKey = '';
      busy = false;
      _push();
      _maybeAuto();
      return;
    }
    if (_gone(turn)) {
      ph = 'shown';
      _push();
      final botSeat = _isBotId(ids[turn]);
      await Future<void>.delayed(Duration(milliseconds: botSeat ? LudoAdv.think(900, _rnd) : 500));
      if (!mounted || gen != _gen) return;
      final i = _Ludo.botPick(toks, seats, turn, r, botSeat ? LudoAdv.level : BotLevel.normal, _rnd);
      await _hostMove(i, r, gen);
      return;
    }
    if (opts.length == 1 && !manual) {
      ph = 'shown';
      _push();
      await Future<void>.delayed(const Duration(milliseconds: 400));
      if (!mounted || gen != _gen) return;
      await _hostMove(opts.first, r, gen);
      return;
    }
    ph = 'pick';
    movable = opts;
    msgKey = 'pick';
    busy = false;
    _push();
  }

  void _hostPick(int i) {
    if (!isHost || ph != 'pick' || !movable.contains(i)) return;
    final gen = _gen;
    ph = 'shown';
    movable = <int>[];
    msgKey = '';
    busy = true;
    _hostMove(i, die, gen);
  }

  Future<void> _hostMove(int i, int r, int gen) async {
    final who = turn;
    final before = LudoTalk.copy(toks);
    final cap = _Ludo.move(toks, seats, who, i, r);
    msgKey = cap > 0 ? 'captured' : '';
    if (cap > 0) {
      GameFx.hit();
    } else {
      GameFx.move();
    }
    _botReact(who, before, r, cap);
    ph = 'shown';
    _push();
    await Future<void>.delayed(const Duration(milliseconds: 650));
    if (!mounted || gen != _gen) return;
    if (toks[who].every((p) => p == _Ludo.fin)) {
      // ADMIN 90: بازی با اولین برنده تمام می‌شود؛ بقیه به ترتیب پیشرفت و در آخر اخراجی‌ها رتبه می‌گیرند
      order.add(who);
      int prog(int k) => toks[k].fold<int>(0, (a, b) => a + b);
      final alive = _alive()..sort((a, b) => prog(b).compareTo(prog(a)));
      GameFx.win();
      _finishAll(alive);
      return;
    }
    final extra = r == 6 || cap > 0 || toks[who][i] == _Ludo.fin;
    if (!extra) turn = _nextTurn(turn);
    yardTries = 0;
    ph = 'roll';
    msgKey = extra ? 'extra' : '';
    busy = false;
    _push();
    _maybeAuto();
  }

  // ---------------------------------------------------------------- بازیکن

  void _myRoll() {
    if (ph != 'roll' || turn != me || _isOut(me)) return;
    _timeouts[me] = 0;
    if (isHost) {
      _hostRoll(me, manual: LudoPrefs.manual.value);
      return;
    }
    // مهمان: یک بلیت فقط یک بار فرستاده می‌شود (کلیک‌های پشت‌سرهم نادیده گرفته می‌شود)
    final now = DateTime.now().millisecondsSinceEpoch;
    if (_rollSentTk == _rollTk && now - _rollSentAt < 2500) return;
    _rollSentTk = _rollTk;
    _rollSentAt = now;
    final tk = _rollTk;
    final seq0 = seq;
    setState(() {
      ph = 'rolling'; // چرخش تاس همان لحظه روی گوشی خودش دیده می‌شود
      msgKey = '';
    });
    _sendRollMsg(tk);
    Future<void>.delayed(const Duration(milliseconds: 700), () {
      if (!mounted || _rollSentTk != tk || seq != seq0) return;
      _sendRollMsg(tk); // اگر پیام گم شده باشد یک بار دیگر (میزبان با همان بلیت فقط یک بار می‌پذیرد)
    });
    Future<void>.delayed(const Duration(milliseconds: 2800), () {
      if (!mounted || _rollSentTk != tk || seq != seq0) return;
      setState(() {
        _rollSentTk = -1;
        if (ph == 'rolling') ph = 'roll'; // پاسخی نیامد؛ دوباره می‌شود تاس انداخت
      });
    });
  }

  void _sendRollMsg(int tk) => _send(<String, dynamic>{'g': 'lu_roll', 'to': hostUid, 'code': code, 'man': LudoPrefs.manual.value, 'rt': tk});

  /// «بازی دوباره» با همان بازیکنان (فقط روی اتصال مستقیم؛ بدون ورکر)
  void _rematch() {
    if (isHost) {
      _hostStart();
    } else if (!rmSent) {
      _send(<String, dynamic>{'g': 'lu_rm', 'to': hostUid, 'code': code});
      setState(() => rmSent = true);
    }
  }

  void _myPick(int pl, int i) {
    if (ph != 'pick' || turn != me || pl != me || !movable.contains(i)) return;
    _timeouts[me] = 0;
    if (isHost) {
      _hostPick(i);
    } else {
      _send(<String, dynamic>{'g': 'lu_pick', 'to': hostUid, 'code': code, 'i': i});
    }
  }

  Future<void> _report() async {
    if (reported) return;
    reported = true;
    if (_guest) {
      setState(() {
        _myPlace = order.indexOf(me) >= 0 ? order.indexOf(me) + 1 : 4;
        _paid = 0;
        gained = 0;
        _coinDone = true;
        resultReady = true;
      });
      if (_myPlace != 1) _guestSnack();
      return;
    }
    if (widget.online) {
      // منچ آنلاین: رتبهٔ من ثبت می‌شود؛ در بازی سکه‌ای ورکر جایزهٔ رتبه (۷۰٪ / ۴۰٪ / ۲۰٪ سود) را می‌پردازد
      final idx = order.indexOf(me);
      final place = idx >= 0 ? idx + 1 : 4;
      final stakeNow = _feeNow;
      setState(() {
        _myPlace = place;
        _stake = stakeNow;
        _coinDone = stakeNow <= 0;
      });
      Map<String, dynamic>? j;
      for (var n = 0; n < 16 && mounted; n++) {
        j = await _ow?.reportPlace(place, out: outOrder.contains(me));
        if (j != null && (stakeNow <= 0 || j['final'] == true || j['success'] != true)) break;
        await Future<void>.delayed(const Duration(seconds: 3));
      }
      if (!mounted) return;
      final paid = (j?['paid'] as num?)?.toInt() ?? 0;
      setState(() {
        gained = paid;
        _paid = paid;
        _refunded = j?['refunded'] == true;
        _coinDone = stakeNow <= 0 || j?['final'] == true;
        resultReady = true;
      });
      if (stakeNow > 0) GameWallet.instance.refresh();
      return;
    }
    final g = await _w.reportOffline(winner == me ? 'win' : 'loss', 'nearby', game: 'ludo');
    if (!mounted) return;
    setState(() {
      gained = g;
      resultReady = true;
    });
  }

  void _sendChat(String raw) {
    final t = raw.trim();
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!chatOn || t.isEmpty || t.length > 60 || now - _lastChatMs < 1000) return;
    _lastChatMs = now;
    _send(<String, dynamic>{'g': 'lu_chat', 'code': code, 't': t});
    setState(() {
      chat.add(_ChatMsg(_mesh.myName, t, true));
      if (chat.length > 30) chat.removeAt(0);
    });
    _botReplyTo(t);
  }

  Widget _chatBox() {
    if (!chatOn) return const SizedBox.shrink();
    return GameChatPanel(lines: <ChatLine>[for (final m in chat) ChatLine(m.name, m.text, m.mine)], onSend: _sendChat);
  }

  // ---------------------------------------------------------------- رابط

  String _status() {
    if (winner >= 0) return winner == me ? GameT.t('you_win') : GameT.t('wins', <String, String>{'n': pnames[winner]});
    if (turn == me) return GameT.t('your_turn');
    return GameT.t('turn_of', <String, String>{'n': pnames[turn]});
  }

  Widget _netCard() {
    final on = _mesh.running;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: on ? gPanel : gGold,
          foregroundColor: on ? gGold : gBg,
          padding: const EdgeInsets.symmetric(vertical: 14),
        ),
        onPressed: _toggleNet,
        icon: _starting
            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
            : Icon(on ? Icons.wifi_tethering_off_rounded : Icons.wifi_tethering_rounded),
        label: Text(
          on ? '${GameT.t('nearby_stop')} · ${_mesh.peerCount}' : GameT.t('nearby_start'),
          style: const TextStyle(fontWeight: FontWeight.w900),
        ),
      ),
    );
  }

  Widget _bigButton(IconData icon, String text, VoidCallback? onTap) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: gGold,
          foregroundColor: gBg,
          disabledBackgroundColor: gLine,
          padding: const EdgeInsets.symmetric(vertical: 16),
        ),
        onPressed: onTap,
        icon: Icon(icon),
        label: Text(text, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
      ),
    );
  }

  Widget _row(String name, {Widget? trailing}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(16), border: Border.all(color: gLine)),
      child: Row(
        children: [
          const Icon(Icons.phone_android_rounded, color: gTeal),
          const SizedBox(width: 10),
          Expanded(child: Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800))),
          if (trailing != null) trailing,
        ],
      ),
    );
  }

  Widget _menuBody() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _netCard(),
        if (_mesh.running) ...[
          _bigButton(Icons.add_circle_rounded, _dt('lu_host'), _createGame),
          _bigButton(Icons.login_rounded, _dt('lu_join'), _openJoin),
        ],
        const SizedBox(height: 10),
        Text(_dt('lu_note'), textAlign: TextAlign.center, style: const TextStyle(color: gMuted, fontSize: 12, height: 1.8)),
      ],
    );
  }

  Widget _hostBody() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _netCard(),
        Text(_dt('lu_players', <String, String>{'n': '${ids.length}'}), style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 15)),
        const SizedBox(height: 8),
        for (final n in pnames) _row(n),
        const SizedBox(height: 6),
        Text(_dt('lu_code', <String, String>{'c': code}), textAlign: TextAlign.center, style: const TextStyle(color: gMuted, fontSize: 12)),
        const SizedBox(height: 10),
        const LudoFillBotsTile(),
        _bigButton(Icons.play_arrow_rounded, ids.length < 2 ? _dt('lu_needmin') : _dt('lu_start'), ids.length < 2 ? null : _hostStart),
      ],
    );
  }

  Widget _joinBody() {
    final list = rooms.values.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _netCard(),
        if (code.isNotEmpty && joined) ...[
          Text(_dt('lu_wait_host'), textAlign: TextAlign.center, style: const TextStyle(color: gGold, fontWeight: FontWeight.w800, height: 1.8)),
          const SizedBox(height: 10),
          for (final n in pnames) _row(n),
        ] else ...[
          if (list.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 20), child: Text(_dt('lu_none'), textAlign: TextAlign.center, style: const TextStyle(color: gMuted, height: 1.9))),
          for (final r in list)
            _row(
              r.hostName,
              trailing: code == r.code
                  ? Text(GameT.t('nearby_wait'), style: const TextStyle(color: gMuted, fontSize: 12))
                  : FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: gGold, foregroundColor: gBg),
                      onPressed: () => _joinRoom(r),
                      child: Text(r.back ? (GameT.fa ? 'بازگشت به بازی' : 'Back to game') : _dt('lu_join_short', <String, String>{'n': '${r.count}'}), style: const TextStyle(fontWeight: FontWeight.w900)),
                    ),
            ),
        ],
      ],
    );
  }

  bool _inSettings = false;

  Future<void> _openLudoSettings() async {
    _inSettings = true; // میزبان: تا وقتی تنظیمات باز است نوبت رد نمی‌شود
    await _showLudoSettings(
      context,
      onBoard: () => showSkinSheet(context, game: 'ludo', title: 'طرح صفحه منچ', names: <String>[for (final k in kLudoSkins) k.name], prices: <int>[for (final k in kLudoSkins) k.price], preview: ludoPreview, onChanged: () => setState(() {})),
      onChat: () => setState(() => chatOn = !chatOn),
    );
    _inSettings = false;
    if (!mounted) return;
    _dlKey = ''; // مهلت نوبت از نو
    _updateDeadline();
    final next = LudoLayouts.byId(LudoPrefs.board.value);
    final cur = _Ludo.layout;
    final fits = (next.n == cur.n && next.laneLen == cur.laneLen) || toks.every((r) => r.every((p) => p == 0));
    if (isHost && next.id != cur.id && fits) {
      setState(() => _Ludo.layout = next);
      _push();
    }
  }

  Widget _playStage(BuildContext context) {
    final canRoll = ph == 'roll' && turn == me && winner < 0 && !lost;
    final pickable = ph == 'pick' && turn == me && !lost ? movable : const <int>[];
    final shownDie = ph == 'rolling' ? 1 + (DateTime.now().millisecond ~/ 170) % 6 : die;
    final waiting = winner < 0 && (ph == 'roll' || ph == 'pick');
    final secs = waiting ? _secsLeft() : (ph == 'pick' ? 30 : 25);
    final ms = lost ? _dt('lu_lost') : (msgKey.isEmpty ? '' : _dt(msgKey));
    final avs = <String>[for (final id in ids) avOf[id] ?? ''];
    return _ludoStage(
      context: context,
      status: _status(),
      msg: ms,
      ranks: _ludoRanksLine(order, pnames),
      tl: secs,
      tlTotal: ph == 'pick' ? 40 : 35,
      onSettings: _openLudoSettings,
      onChat: () => setState(() {
        chatOn = true;
        _chatUp = !_chatUp;
      }),
      extra: (chatOn && _chatUp)
          ? ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 200),
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: SingleChildScrollView(child: _chatBox())),
            )
          : null,
      boardBuilder: (w, h) => _ludoArena(
        w: w,
        h: h,
        seats: seats,
        names: pnames,
        home: <int>[for (var k = 0; k < seats.length; k++) toks[k].where((p) => p == _Ludo.fin).length],
        turn: turn,
        over: winner >= 0,
        timeLeft: waiting ? _secsLeft() : 0,
        timeTotal: ph == 'pick' ? 30 : 25,
        yard: <int>[for (var k = 0; k < seats.length; k++) toks[k].where((p) => p == 0).length],
        mine: turn == me,
        meIndex: me,
        avatars: avs,
        lives: lives,
        out: outOrder,
        onMyPieces: () => _showPieceShop(context),
        board: _buildLudoBoard(w: w, h: h, seats: seats, toks: toks, turn: turn, movable: pickable, onTap: _myPick, die: shownDie, rolling: ph == 'rolling', canRoll: canRoll, onRoll: _myRoll, over: winner >= 0, meIndex: me, hide: outOrder),
      ),
      overlay: winner < 0 && me >= 0 && outOrder.contains(me) && !_outBannerClosed
          ? LudoOutBanner(stake: _feeNow, onClose: () => setState(() => _outBannerClosed = true))
          : winner < 0 && widget.online && me >= 0 && order.contains(me) && !_bannerClosed
          ? Stack(
              children: [
                const Positioned.fill(child: IgnorePointer(child: _LudoConfetti())),
                LudoFinishBanner(place: order.indexOf(me) + 1, stake: _feeNow, onClose: () => setState(() => _bannerClosed = true)),
              ],
            )
          : winner >= 0
          ? _LudoPodium(
              resultCard: widget.online ? LudoResultCard(place: _myPlace > 0 ? _myPlace : (order.indexOf(me) + 1).clamp(1, 4), stake: _feeNow, paid: _paid, done: _coinDone, refunded: _refunded) : null,
              showAgain: !(widget.online && (_feeNow > 0)),
              order: order.isEmpty ? <int>[winner] : order,
              names: pnames,
              colors: <Color>[for (final s in seats) _ludoSeatColors[s]],
              avatars: avs,
              meIndex: me,
              gained: gained,
              onAgain: _rematch,
              onBack: () => Navigator.of(context).pop(),
              footer: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  isHost
                      ? (rmVotes.isEmpty ? '' : (GameT.fa ? '${rmVotes.length} نفر بازی دوباره می‌خواهند' : '${rmVotes.length} want a rematch'))
                      : (rmSent ? (GameT.fa ? 'درخواست بازی دوباره ارسال شد؛ منتظر میزبان…' : 'Rematch requested; waiting for the host…') : ''),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: gSky, fontSize: 12.5),
                ),
              ),
            )
          : (_lifeLeft >= 0 ? LudoLifeAlert(left: _lifeLeft) : null),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (stage == 'play') {
      return _LudoExitGuard(
        active: winner < 0,
        multi: true,
        host: isHost,
        child: Directionality(textDirection: gDir, child: Scaffold(backgroundColor: gBg, body: _playStage(context))),
      );
    }
    Widget body;
    switch (stage) {
      case 'boot':
        body = _onlineBody();
        break;
      case 'host':
        body = widget.online ? _onlineBody() : _hostBody();
        break;
      case 'join':
        body = widget.online ? _onlineBody() : _joinBody();
        break;
      case 'play':
        body = const SizedBox.shrink();
        break;
      default:
        body = widget.online ? _onlineBody() : _menuBody();
    }
    return Directionality(
      textDirection: gDir,
      child: Scaffold(
        backgroundColor: gBg,
        appBar: AppBar(
          backgroundColor: gBg,
          elevation: 0,
          centerTitle: true,
          iconTheme: const IconThemeData(color: gGold),
          title: Text(widget.online ? (GameT.fa ? 'منچ · آنلاین ۴ نفره' : 'Ludo · Online 4 players') : '${GameT.t('ludo')} · ${GameT.t('nearby_title')}', style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 16)),
          actions: [
            IconButton(
              tooltip: GameT.fa ? 'تنظیمات' : 'Settings',
              onPressed: () => _showLudoSettings(
                context,
                onBoard: () => showSkinSheet(context, game: 'ludo', title: 'طرح صفحه منچ', names: <String>[for (final k in kLudoSkins) k.name], prices: <int>[for (final k in kLudoSkins) k.price], preview: ludoPreview, onChanged: () => setState(() {})),
                onChat: () => setState(() => chatOn = !chatOn),
              ),
              icon: const Icon(Icons.settings_rounded, color: gGold),
            ),
          ],
        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (ctx, cons) {
              final w = min(cons.maxWidth - 8, 640.0);
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(4, 8, 4, 24),
                child: Center(
                  child: SizedBox(
                    width: w,
                    child: body,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// منچ ستاره‌ای ۳ بعدی بین ۲ تا ۶ گوشی نزدیک (Nearby، بدون اینترنت، رایگان).
/// مثل منچ جمعی: میزبان قوانین و تاس را اجرا می‌کند و وضعیت را به بقیه می‌فرستد. پیام‌ها با پیشوند sl_ جدا از منچ معمولی‌اند.
class StarLudoNearbyPage extends StatefulWidget {
  const StarLudoNearbyPage({super.key});

  @override
  State<StarLudoNearbyPage> createState() => _StarLudoNearbyPageState();
}

class _StarLudoNearbyPageState extends State<StarLudoNearbyPage> {
  final OfflineMeshService _mesh = OfflineMeshService.instance;
  final GameWallet _w = GameWallet.instance;
  final Random _rnd = Random();
  StreamSubscription<Map<String, dynamic>>? _sub;
  Timer? _tick;
  bool _starting = false;

  // لابی
  String stage = 'menu'; // menu | host | join | play
  bool isHost = false;
  bool joined = false;
  String code = '';
  String hostUid = '';
  final List<String> ids = <String>[];
  final List<String> pnames = <String>[];
  final Map<String, String> avOf = <String, String>{}; // uid → آواتار
  int _rosTick = 0;
  Timer? _profT;
  final Map<String, _OpenRoom> rooms = <String, _OpenRoom>{};

  // چت بین بازیکنان
  bool chatOn = true;
  final List<_ChatMsg> chat = <_ChatMsg>[];
  int _lastChatMs = 0;

  // بازی
  List<int> seats = <int>[0, 2];
  List<List<int>> toks = <List<int>>[];
  int turn = 0;
  int die = 1;
  String ph = 'roll'; // roll | rolling | shown | pick | over
  List<int> movable = <int>[];
  String msgKey = '';
  int winner = -1;
  int seq = 0;
  int yardTries = 0;
  bool busy = false;
  int gained = 0;
  bool reported = false;
  bool resultReady = false;
  bool lost = false;
  bool view3d = true;
  bool chatOpen = false;
  int _gen = 0;
  int _lastSnap = 0;

  // زمان نوبت (روی میزبان اجرا می‌شود؛ به بقیه «ثانیه‌ی باقی‌مانده» فرستاده می‌شود)
  int dlMs = 0;
  String _dlKey = '';
  int tl = 0;
  int tlAt = 0;
  Timer? _clock;
  final Map<int, int> _timeouts = <int, int>{};

  // بازی دوباره
  final Set<String> rmVotes = <String>{};
  bool rmSent = false;

  int get me => ids.indexOf(_mesh.myUid);

  @override
  void initState() {
    super.initState();
    LudoPrefs.load();
    LudoTalk.reset();
    _lookLoad().then((_) {
      if (mounted) setState(() {});
    });
    LudoPrefs.name.addListener(_profChanged);
    LudoPrefs.avatar.addListener(_profChanged);
    NearbyGameLink.instance.attach();
    _sub = NearbyGameLink.instance.events.stream.listen(_onEvent);
    _mesh.addListener(_onMesh);
    _tick = Timer.periodic(const Duration(seconds: 2), (_) => _onTick());
    _clock = Timer.periodic(const Duration(seconds: 1), (_) => _clockTick());
  }

  @override
  void dispose() {
    _gen++;
    _profT?.cancel();
    LudoPrefs.name.removeListener(_profChanged);
    LudoPrefs.avatar.removeListener(_profChanged);
    _clock?.cancel();
    if (stage == 'join' && joined && code.isNotEmpty) {
      _send(<String, dynamic>{'g': 'sl_leave', 'to': hostUid, 'code': code});
    }
    _tick?.cancel();
    _sub?.cancel();
    _mesh.removeListener(_onMesh);
    NearbyGameLink.instance.detach();
    super.dispose();
  }

  void _send(Map<String, dynamic> m) => NearbyGameLink.instance.send(m);

  void _onMesh() {
    if (!mounted) return;
    setState(() {});
    if (stage == 'play' && isHost) _maybeAuto();
  }

  void _onTick() {
    if (!mounted || !_mesh.running) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (stage == 'host') {
      _send(<String, dynamic>{'g': 'sl_open', 'code': code, 'cnt': ids.length});
    } else if (stage == 'join') {
      rooms.removeWhere((k, v) => now - v.ts > 7000);
      if (code.isNotEmpty && !joined) {
        _send(<String, dynamic>{'g': 'sl_join', 'to': hostUid, 'code': code, 'nm': LudoPrefs.display(_mesh.myName), 'av': LudoPrefs.avatarForNet});
      }
      setState(() {});
    } else if (stage == 'play') {
      if (isHost) {
        _send(_snap());
        _send(<String, dynamic>{'g': 'sl_open', 'code': code, 'cnt': ids.length, 'back': true, 'ids': ids});
        if (++_rosTick % 5 == 0) _sendRoster();
      } else if (!lost && now - _lastSnap > 15000 && ph != 'over') {
        setState(() => lost = true);
      }
    }
  }

  // ---------------------------------------------------------------- زمان نوبت

  void _updateDeadline() {
    final waiting = winner < 0 && !busy && (ph == 'roll' || ph == 'pick');
    final key = waiting ? '$ph|$turn' : '';
    if (key.isEmpty) {
      dlMs = 0;
      _dlKey = '';
      return;
    }
    if (key != _dlKey) {
      _dlKey = key;
      dlMs = DateTime.now().millisecondsSinceEpoch + (ph == 'pick' ? 30 : 25) * 1000;
    }
  }

  int _tlNow() => dlMs == 0 ? 0 : max(0, ((dlMs - DateTime.now().millisecondsSinceEpoch) / 1000).ceil());

  int _secsLeft() {
    if (isHost) return _tlNow();
    if (tl <= 0) return 0;
    return max(0, tl - ((DateTime.now().millisecondsSinceEpoch - tlAt) / 1000).floor());
  }

  void _clockTick() {
    if (!mounted || stage != 'play') return;
    if (isHost && winner < 0 && dlMs > 0 && DateTime.now().millisecondsSinceEpoch > dlMs && !busy) {
      _autoPlay();
      return;
    }
    setState(() {});
  }

  /// پایان مهلت: میزبان به‌جای بازیکن تاس می‌اندازد یا یک مهره را انتخاب می‌کند.
  void _autoPlay() {
    final pl = turn;
    if (pl >= ids.length) return;
    _timeouts[pl] = (_timeouts[pl] ?? 0) + 1;
    dlMs = 0;
    _dlKey = '';
    if (ph == 'roll') {
      _hostRoll(pl);
    } else if (ph == 'pick') {
      _hostPick(_Star.botPick(toks, seats, turn, die, BotLevel.normal, _rnd));
    }
  }

  Future<void> _toggleNet() async {
    if (_starting) return;
    if (_mesh.running) {
      await _mesh.stop();
      return;
    }
    setState(() => _starting = true);
    final ok = await _mesh.start();
    if (!mounted) return;
    setState(() => _starting = false);
    if (!ok) gToast(context, _mesh.lastError.isEmpty ? GameT.t('nearby_perm') : '${GameT.t('nearby_perm')}\n(${_mesh.lastError.length > 70 ? _mesh.lastError.substring(0, 70) : _mesh.lastError})');
  }

  // ---------------------------------------------------------------- پیام‌ها

  void _onEvent(Map<String, dynamic> m) {
    if (!mounted) return;
    final g = '${m['g']}';
    if (!g.startsWith('sl_')) return;
    final from = '${m['u']}';
    final fromName = _lname(m['nm'] ?? m['n']);
    final toMe = '${m['to']}' == _mesh.myUid;
    if (g == 'sl_join' && toMe) {
      final av = '${m['av'] ?? ''}';
      if (av.length <= 12000) avOf[from] = av;
    }
    switch (g) {
      case 'sl_open':
        if (stage == 'join') {
          final c = '${m['code']}';
          final back = m['back'] == true;
          // اتاقِ در حال بازی فقط به اعضای خودش نشان داده می‌شود
          if (back && !((m['ids'] is List) && (m['ids'] as List<dynamic>).any((e) => '$e' == _mesh.myUid))) break;
          setState(() {
            rooms[from] = _OpenRoom(c, from, fromName, (m['cnt'] as num?)?.toInt() ?? 1, DateTime.now().millisecondsSinceEpoch, back: back);
          });
        }
        break;
      case 'sl_join':
        if (stage == 'host' && toMe && '${m['code']}' == code && !ids.contains(from) && ids.length < 6) {
          setState(() {
            ids.add(from);
            pnames.add(fromName);
          });
          _sendRoster();
        } else if ((stage == 'host' || stage == 'play') && isHost && toMe && ids.contains(from)) {
          _sendRoster();
          if (stage == 'play') _push();
        }
        break;
      case 'sl_prof':
        if (isHost && toMe && '${m['code']}' == code && ids.contains(from)) {
          final k = ids.indexOf(from);
          final nm = _lname(m['nm']);
          final av = '${m['av'] ?? ''}';
          setState(() {
            if (nm.isNotEmpty && k < pnames.length) pnames[k] = nm;
          });
          if (av.length <= 12000) avOf[from] = av;
          if (stage == 'play') {
            _push();
          } else {
            _sendRoster();
          }
        }
        break;
      case 'sl_leave':
        if (stage == 'host' && toMe && '${m['code']}' == code && ids.contains(from) && from != _mesh.myUid) {
          final k = ids.indexOf(from);
          setState(() {
            ids.removeAt(k);
            pnames.removeAt(k);
          });
          _sendRoster();
        }
        break;
      case 'sl_ros':
        if ((stage == 'join' || stage == 'play') && '${m['code']}' == code && from == hostUid) {
          final l = (m['ids'] as List<dynamic>).map((e) => '$e').toList();
          final n = (m['names'] as List<dynamic>).map((e) => '$e').toList();
          if (l.contains(_mesh.myUid)) {
            setState(() {
              ids
                ..clear()
                ..addAll(l);
              pnames
                ..clear()
                ..addAll(n);
              joined = true;
              _takeAvs(m, l);
            });
          }
        }
        break;
      case 'sl_s':
        if (!isHost && from == hostUid && '${m['code']}' == code && (stage == 'join' || stage == 'play')) _applySnap(m);
        break;
      case 'sl_rm':
        if (isHost && stage == 'play' && toMe && '${m['code']}' == code && ids.contains(from) && winner >= 0) {
          setState(() => rmVotes.add(from));
        }
        break;
      case 'sl_chat':
        if (chatOn && '${m['code']}' == code && ids.contains(from) && from != _mesh.myUid) {
          final t = '${m['t']}';
          if (t.isNotEmpty && t.length <= 80) {
            setState(() {
              chat.add(_ChatMsg(fromName, t, false));
              if (chat.length > 30) chat.removeAt(0);
            });
            LudoTalk.show(fromName, t);
          }
        }
        break;
      case 'sl_roll':
        if (isHost && stage == 'play' && toMe && '${m['code']}' == code && turn < ids.length && ids[turn] == from) {
          _timeouts[turn] = 0;
          _hostRoll(turn, manual: m['man'] == true);
        }
        break;
      case 'sl_pick':
        if (isHost && stage == 'play' && toMe && '${m['code']}' == code && turn < ids.length && ids[turn] == from) {
          _timeouts[turn] = 0;
          _hostPick((m['i'] as num?)?.toInt() ?? -1);
        }
        break;
    }
  }

  void _takeAvs(Map<String, dynamic> m, List<String> l) {
    final a = m['avs'];
    if (a is! List) return;
    for (var i = 0; i < l.length && i < a.length; i++) {
      avOf[l[i]] = '${a[i]}';
    }
  }

  /// تغییر نام یا عکس در تنظیمات: بازیکن از بازی بیرون انداخته نمی‌شود؛ فقط برای بقیه به‌روز می‌شود.
  void _profChanged() {
    _profT?.cancel();
    _profT = Timer(const Duration(milliseconds: 700), () {
      if (!mounted) return;
      final nm = LudoPrefs.display(_mesh.myName);
      final av = LudoPrefs.avatarForNet;
      if (isHost) {
        final k = ids.indexOf(_mesh.myUid);
        if (k >= 0 && k < pnames.length) setState(() => pnames[k] = nm);
        if (stage == 'play') {
          _push();
        } else if (stage == 'host') {
          _sendRoster();
        }
      } else if (joined && hostUid.isNotEmpty) {
        _send(<String, dynamic>{'g': 'sl_prof', 'to': hostUid, 'code': code, 'nm': nm, 'av': av});
      }
    });
  }

  void _sendRoster() {
    _send(<String, dynamic>{'g': 'sl_ros', 'code': code, 'ids': ids, 'names': pnames, 'avs': <String>[for (final id in ids) id == _mesh.myUid ? LudoPrefs.avatarForNet : (avOf[id] ?? '')]});
  }

  Map<String, dynamic> _snap() => <String, dynamic>{
        'g': 'sl_s',
        'code': code,
        'ids': ids,
        'names': pnames,
        'seats': seats,
        'toks': toks,
        'turn': turn,
        'die': die,
        'ph': ph,
        'mov': movable,
        'msg': msgKey,
        'win': winner,
        'seq': seq,
        'tl': _tlNow(),
      };

  void _push() {
    seq++;
    _updateDeadline();
    _send(_snap());
    if (mounted) setState(() {});
  }

  void _applySnap(Map<String, dynamic> m) {
    final sq = (m['seq'] as num?)?.toInt() ?? 0;
    if (stage == 'play' && sq <= seq) {
      _lastSnap = DateTime.now().millisecondsSinceEpoch;
      if (lost) setState(() => lost = false);
      return;
    }
    final l = (m['ids'] as List<dynamic>).map((e) => '$e').toList();
    if (!l.contains(_mesh.myUid)) return;
    final prevMsg = msgKey;
    final prevSeq = seq;
    setState(() {
      seq = sq;
      stage = 'play';
      lost = false;
      tl = (m['tl'] as num?)?.toInt() ?? 0;
      tlAt = DateTime.now().millisecondsSinceEpoch;
      _lastSnap = DateTime.now().millisecondsSinceEpoch;
      ids
        ..clear()
        ..addAll(l);
      pnames
        ..clear()
        ..addAll((m['names'] as List<dynamic>).map((e) => '$e'));
      seats = (m['seats'] as List<dynamic>).map((e) => (e as num).toInt()).toList();
      toks = <List<int>>[
        for (final r in (m['toks'] as List<dynamic>)) <int>[for (final x in (r as List<dynamic>)) (x as num).toInt()],
      ];
      turn = (m['turn'] as num).toInt();
      die = (m['die'] as num).toInt();
      ph = '${m['ph']}';
      movable = (m['mov'] as List<dynamic>).map((e) => (e as num).toInt()).toList();
      msgKey = '${m['msg']}';
      winner = (m['win'] as num).toInt();
      if (winner < 0) {
        reported = false;
        resultReady = false;
        gained = 0;
        rmSent = false;
      }
    });
    if (sq != prevSeq) {
      if (msgKey == 'captured' && prevMsg != 'captured') {
        GameFx.hit();
      } else if (ph == 'roll' || ph == 'pick') {
        GameFx.move();
      }
    }
    if (winner >= 0) {
      GameFx.win();
      _report();
    }
  }

  // ---------------------------------------------------------------- میزبان

  void _createGame() {
    if (!_mesh.running) return;
    code = OfflineMeshService.instance.freshRoomCode();
    isHost = true;
    joined = true;
    ids
      ..clear()
      ..add(_mesh.myUid);
    pnames
      ..clear()
      ..add(LudoPrefs.display(_mesh.myName));
    setState(() => stage = 'host');
    _send(<String, dynamic>{'g': 'sl_open', 'code': code, 'cnt': 1});
  }

  void _openJoin() {
    isHost = false;
    joined = false;
    code = '';
    ids.clear();
    pnames.clear();
    setState(() => stage = 'join');
  }

  void _joinRoom(_OpenRoom r) {
    setState(() {
      code = r.code;
      hostUid = r.hostUid;
      joined = false;
    });
    _send(<String, dynamic>{'g': 'sl_join', 'to': hostUid, 'code': code, 'nm': LudoPrefs.display(_mesh.myName), 'av': LudoPrefs.avatarForNet});
    NearbyGameLink.instance.retryUntil(<String, dynamic>{'g': 'sl_join', 'to': hostUid, 'code': code, 'nm': LudoPrefs.display(_mesh.myName), 'av': LudoPrefs.avatarForNet}, () => mounted && stage == 'join' && !joined);
  }

  void _hostStart() {
    if (ids.length < 2) return;
    _gen++;
    _fillBots();
    LudoTalk.reset();
    seats = _starSeats(ids.length);
    toks = <List<int>>[for (var i = 0; i < seats.length; i++) <int>[0, 0, 0, 0]];
    turn = 0;
    die = 1;
    ph = 'roll';
    movable = <int>[];
    msgKey = '';
    winner = -1;
    yardTries = 0;
    busy = false;
    reported = false;
    resultReady = false;
    gained = 0;
    rmVotes.clear();
    _timeouts.clear();
    dlMs = 0;
    _dlKey = '';
    stage = 'play';
    _lastSnap = DateTime.now().millisecondsSinceEpoch;
    _sendRoster();
    _push();
    _maybeAuto();
  }

  bool _isBotId(String id) => LudoAdv.isBotId(id);

  /// میزبان: جای خالی را با ربات پر می‌کند (تا ۴ نفر). ربات‌ها مثل آدم فکر می‌کنند و پیام می‌دهند.
  void _fillBots() {
    for (var k = ids.length - 1; k >= 0; k--) {
      if (_isBotId(ids[k])) {
        ids.removeAt(k);
        if (k < pnames.length) pnames.removeAt(k);
      }
    }
    if (!LudoAdv.fillBots.value || ids.length >= 4) return;
    final bots = _pickBots(4 - ids.length, _rnd);
    for (var k = 0; k < bots.length; k++) {
      final id = 'bot:${_rnd.nextInt(1 << 30)}-$k';
      ids.add(id);
      pnames.add(LudoTalk.tag(bots[k]));
      avOf[id] = bots[k][2];
    }
  }

  /// پیام ربات برای همهٔ بازیکن‌ها (از طرف میزبان فرستاده می‌شود)
  void _botOnSay(String nm, String t) {
    if (!mounted || !isHost) return;
    _send(<String, dynamic>{'g': 'sl_chat', 'code': code, 't': t, 'nm': nm});
    setState(() {
      chat.add(_ChatMsg(nm, t, false));
      if (chat.length > 30) chat.removeAt(0);
    });
  }

  void _botReact(int who, List<List<int>> before, int r, int cap) {
    if (!isHost) return;
    LudoTalk.afterMove(
      who: who,
      roll: r,
      cap: cap,
      fin: _sFin,
      before: before,
      after: toks,
      n: seats.length,
      isBot: (pl) => pl < ids.length && _isBotId(ids[pl]),
      nameOf: (pl) => pnames[pl],
      onSay: _botOnSay,
    );
  }

  void _botEnd() {
    if (!isHost) return;
    LudoTalk.afterGame(
      winner: winner,
      n: seats.length,
      isBot: (pl) => pl < ids.length && _isBotId(ids[pl]),
      nameOf: (pl) => pnames[pl],
      onSay: _botOnSay,
    );
  }

  bool _gone(int pl) => (pl != 0 && !_mesh.isReachable(ids[pl])) || (_timeouts[pl] ?? 0) >= 2;

  void _maybeAuto() {
    if (!isHost || stage != 'play' || winner >= 0 || busy || ph != 'roll' || turn >= ids.length) return;
    if (!_gone(turn)) return;
    final gen = _gen;
    final pl = turn;
    Future<void>.delayed(Duration(milliseconds: _isBotId(ids[pl]) ? LudoAdv.think(1500, _rnd) : 900), () {
      if (!mounted || gen != _gen) return;
      _hostRoll(pl);
    });
  }

  Future<void> _hostRoll(int pl, {bool manual = false}) async {
    if (!isHost || busy || ph != 'roll' || turn != pl || winner >= 0) return;
    final gen = _gen;
    busy = true;
    ph = 'rolling';
    msgKey = '';
    _push();
    await Future<void>.delayed(Duration(milliseconds: LudoPrefs.ms(700)));
    if (!mounted || gen != _gen) return;
    final r = _rnd.nextInt(6) + 1;
    die = r;
    GameFx.roll();
    final opts = _Star.legal(toks, turn, r);
    if (opts.isEmpty) {
      final allYard = toks[turn].every((p) => p == 0);
      final again = allYard && yardTries < 2;
      msgKey = allYard ? 'need_six' : 'no_move';
      ph = 'shown';
      _push();
      await Future<void>.delayed(const Duration(milliseconds: 900));
      if (!mounted || gen != _gen) return;
      if (again) {
        yardTries++;
      } else {
        yardTries = 0;
        turn = (turn + 1) % seats.length;
      }
      ph = 'roll';
      msgKey = '';
      busy = false;
      _push();
      _maybeAuto();
      return;
    }
    if (_gone(turn)) {
      ph = 'shown';
      _push();
      final botSeat = _isBotId(ids[turn]);
      await Future<void>.delayed(Duration(milliseconds: botSeat ? LudoAdv.think(900, _rnd) : 500));
      if (!mounted || gen != _gen) return;
      final i = _Star.botPick(toks, seats, turn, r, botSeat ? LudoAdv.level : BotLevel.normal, _rnd);
      await _hostMove(i, r, gen);
      return;
    }
    if (opts.length == 1 && !manual) {
      ph = 'shown';
      _push();
      await Future<void>.delayed(const Duration(milliseconds: 400));
      if (!mounted || gen != _gen) return;
      await _hostMove(opts.first, r, gen);
      return;
    }
    ph = 'pick';
    movable = opts;
    msgKey = 'pick';
    busy = false;
    _push();
  }

  void _hostPick(int i) {
    if (!isHost || ph != 'pick' || !movable.contains(i)) return;
    final gen = _gen;
    ph = 'shown';
    movable = <int>[];
    msgKey = '';
    busy = true;
    _hostMove(i, die, gen);
  }

  Future<void> _hostMove(int i, int r, int gen) async {
    final who = turn;
    final steps = toks[who][i] == 0 ? 1 : r;
    final before = LudoTalk.copy(toks);
    final cap = _Star.move(toks, seats, who, i, r);
    msgKey = cap > 0 ? 'captured' : '';
    if (cap > 0) {
      GameFx.hit();
    } else {
      GameFx.move();
    }
    _botReact(who, before, r, cap);
    ph = 'shown';
    _push();
    await Future<void>.delayed(Duration(milliseconds: 450 + steps * 140 + (cap > 0 ? 450 : 0)));
    if (!mounted || gen != _gen) return;
    if (toks[who].every((p) => p == _sFin)) {
      winner = who;
      ph = 'over';
      busy = false;
      GameFx.win();
      _push();
      _botEnd();
      _report();
      return;
    }
    final extra = r == 6 || cap > 0 || toks[who][i] == _sFin;
    if (!extra) turn = (turn + 1) % seats.length;
    yardTries = 0;
    ph = 'roll';
    msgKey = extra ? 'extra' : '';
    busy = false;
    _push();
    _maybeAuto();
  }

  // ---------------------------------------------------------------- بازیکن

  void _myRoll() {
    if (ph != 'roll' || turn != me) return;
    _timeouts[me] = 0;
    if (isHost) {
      _hostRoll(me, manual: LudoPrefs.manual.value);
    } else {
      _send(<String, dynamic>{'g': 'sl_roll', 'to': hostUid, 'code': code, 'man': LudoPrefs.manual.value});
    }
  }

  /// «بازی دوباره» با همان بازیکنان (فقط روی اتصال مستقیم؛ بدون ورکر)
  void _rematch() {
    if (isHost) {
      _hostStart();
    } else if (!rmSent) {
      _send(<String, dynamic>{'g': 'sl_rm', 'to': hostUid, 'code': code});
      setState(() => rmSent = true);
    }
  }

  void _myPick(int pl, int i) {
    if (ph != 'pick' || turn != me || pl != me || !movable.contains(i)) return;
    _timeouts[me] = 0;
    if (isHost) {
      _hostPick(i);
    } else {
      _send(<String, dynamic>{'g': 'sl_pick', 'to': hostUid, 'code': code, 'i': i});
    }
  }

  Future<void> _report() async {
    if (reported) return;
    reported = true;
    final g = await _w.reportOffline(winner == me ? 'win' : 'loss', 'nearby', game: 'ludo');
    if (!mounted) return;
    setState(() {
      gained = g;
      resultReady = true;
    });
  }

  void _sendChat(String raw) {
    final t = raw.trim();
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!chatOn || t.isEmpty || t.length > 60 || now - _lastChatMs < 1000) return;
    _lastChatMs = now;
    _send(<String, dynamic>{'g': 'sl_chat', 'code': code, 't': t});
    setState(() {
      chat.add(_ChatMsg(_mesh.myName, t, true));
      if (chat.length > 30) chat.removeAt(0);
    });
  }

  Widget _chatBox() {
    if (!chatOn) return const SizedBox.shrink();
    return GameChatPanel(lines: <ChatLine>[for (final m in chat) ChatLine(m.name, m.text, m.mine)], onSend: _sendChat);
  }

  // ---------------------------------------------------------------- رابط

  String _status() {
    if (winner >= 0) return winner == me ? GameT.t('you_win') : GameT.t('wins', <String, String>{'n': pnames[winner]});
    if (turn == me) return GameT.t('your_turn');
    return GameT.t('turn_of', <String, String>{'n': pnames[turn]});
  }

  Widget _netCard() {
    final on = _mesh.running;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: on ? gPanel : gGold,
          foregroundColor: on ? gGold : gBg,
          padding: const EdgeInsets.symmetric(vertical: 14),
        ),
        onPressed: _toggleNet,
        icon: _starting
            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
            : Icon(on ? Icons.wifi_tethering_off_rounded : Icons.wifi_tethering_rounded),
        label: Text(
          on ? '${GameT.t('nearby_stop')} · ${_mesh.peers.length}' : GameT.t('nearby_start'),
          style: const TextStyle(fontWeight: FontWeight.w900),
        ),
      ),
    );
  }

  Widget _bigButton(IconData icon, String text, VoidCallback? onTap) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: gGold,
          foregroundColor: gBg,
          disabledBackgroundColor: gLine,
          padding: const EdgeInsets.symmetric(vertical: 16),
        ),
        onPressed: onTap,
        icon: Icon(icon),
        label: Text(text, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
      ),
    );
  }

  Widget _row(String name, {Widget? trailing}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(16), border: Border.all(color: gLine)),
      child: Row(
        children: [
          const Icon(Icons.phone_android_rounded, color: gTeal),
          const SizedBox(width: 10),
          Expanded(child: Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800))),
          if (trailing != null) trailing,
        ],
      ),
    );
  }

  Widget _menuBody() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _netCard(),
        if (_mesh.running) ...[
          _bigButton(Icons.add_circle_rounded, _dt('lu_host'), _createGame),
          _bigButton(Icons.login_rounded, _dt('lu_join'), _openJoin),
        ],
        const SizedBox(height: 10),
        Text(_dt('sl_note'), textAlign: TextAlign.center, style: const TextStyle(color: gMuted, fontSize: 12, height: 1.8)),
      ],
    );
  }

  Widget _hostBody() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _netCard(),
        Text(_dt('sl_players', <String, String>{'n': '${ids.length}'}), style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 15)),
        const SizedBox(height: 8),
        for (final n in pnames) _row(n),
        const SizedBox(height: 6),
        Text(_dt('lu_code', <String, String>{'c': code}), textAlign: TextAlign.center, style: const TextStyle(color: gMuted, fontSize: 12)),
        const SizedBox(height: 10),
        const LudoFillBotsTile(),
        _bigButton(Icons.play_arrow_rounded, ids.length < 2 ? _dt('lu_needmin') : _dt('lu_start'), ids.length < 2 ? null : _hostStart),
      ],
    );
  }

  Widget _joinBody() {
    final list = rooms.values.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _netCard(),
        if (code.isNotEmpty && joined) ...[
          Text(_dt('lu_wait_host'), textAlign: TextAlign.center, style: const TextStyle(color: gGold, fontWeight: FontWeight.w800, height: 1.8)),
          const SizedBox(height: 10),
          for (final n in pnames) _row(n),
        ] else ...[
          if (list.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 20), child: Text(_dt('lu_none'), textAlign: TextAlign.center, style: const TextStyle(color: gMuted, height: 1.9))),
          for (final r in list)
            _row(
              r.hostName,
              trailing: code == r.code
                  ? Text(GameT.t('nearby_wait'), style: const TextStyle(color: gMuted, fontSize: 12))
                  : FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: gGold, foregroundColor: gBg),
                      onPressed: () => _joinRoom(r),
                      child: Text(r.back ? (GameT.fa ? 'بازگشت به بازی' : 'Back to game') : _dt('lu_join_short', <String, String>{'n': '${r.count}'}), style: const TextStyle(fontWeight: FontWeight.w900)),
                    ),
            ),
        ],
      ],
    );
  }

  Widget _playBody(double w) {
    final canRoll = ph == 'roll' && turn == me && winner < 0 && !lost;
    final pickable = ph == 'pick' && turn == me && !lost ? movable : const <int>[];
    final shownDie = ph == 'rolling' ? 1 + (DateTime.now().millisecond ~/ 170) % 6 : die;
    return Column(
      children: [
        _starChips(
          meIndex: me,
          seats: seats,
          names: pnames,
          home: <int>[for (var k = 0; k < seats.length; k++) toks[k].where((p) => p == _sFin).length],
          turn: turn,
          over: winner >= 0,
        ),
        const SizedBox(height: 6),
        Text(_status(), style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 16)),
        SizedBox(
          height: 20,
          child: Text(lost ? _dt('lu_lost') : (msgKey.isEmpty ? '' : _dt(msgKey)), style: const TextStyle(color: gSky, fontSize: 12.5, fontWeight: FontWeight.w700)),
        ),
        const SizedBox(height: 30, child: LudoBubbleLine()),
        Expanded(
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0.55, end: view3d ? 0.55 : 0.0),
            duration: const Duration(milliseconds: 600),
            curve: Curves.easeInOut,
            builder: (ctx2, tilt, _) => _StarBoard(seats: seats, toks: toks, turn: turn, movable: pickable, onTap: _myPick, tilt: tilt, roll: pickable.isEmpty ? 0 : die, die: shownDie, rolling: ph == 'rolling', canRoll: canRoll, onRoll: _myRoll),
          ),
        ),
        const SizedBox(height: 6),
        if (winner < 0 && (ph == 'roll' || ph == 'pick') && _secsLeft() > 0) GameTimerBar(left: _secsLeft(), total: ph == 'pick' ? 30 : 25),
        if (chatOpen) ConstrainedBox(constraints: const BoxConstraints(maxHeight: 210), child: SingleChildScrollView(child: _chatBox())),
        if (winner >= 0 && resultReady) ...<Widget>[
          _diceResultCard(
            title: _status(),
            gained: gained,
            onAgain: _rematch,
            onBack: () => Navigator.of(context).pop(),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              isHost
                  ? (rmVotes.isEmpty ? '' : (GameT.fa ? '${rmVotes.length} نفر بازی دوباره می‌خواهند' : '${rmVotes.length} want a rematch'))
                  : (rmSent ? (GameT.fa ? 'درخواست بازی دوباره ارسال شد؛ منتظر میزبان…' : 'Rematch requested; waiting for the host…') : ''),
              textAlign: TextAlign.center,
              style: const TextStyle(color: gSky, fontSize: 12.5),
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    switch (stage) {
      case 'host':
        body = _hostBody();
        break;
      case 'join':
        body = _joinBody();
        break;
      case 'play':
        body = const SizedBox.shrink();
        break;
      default:
        body = _menuBody();
    }
    return _LudoExitGuard(
      active: stage == 'play' && winner < 0,
      multi: true,
      host: isHost,
      child: Directionality(
      textDirection: gDir,
      child: Scaffold(
        backgroundColor: gBg,
        appBar: AppBar(
          backgroundColor: gBg,
          elevation: 0,
          centerTitle: true,
          iconTheme: const IconThemeData(color: gGold),
          title: Text('${_dt('star_title')} · ${GameT.t('nearby_title')}', style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 15)),
          actions: [
            IconButton(
              tooltip: GameT.fa ? 'تنظیمات' : 'Settings',
              onPressed: () => _showStarSettings(
                context,
                view3d: view3d,
                onView: (v) => setState(() => view3d = v),
                onChat: () => setState(() => chatOpen = !chatOpen),
              ),
              icon: const Icon(Icons.settings_rounded, color: gGold),
            ),
          ],
        ),
        body: SafeArea(
          child: stage == 'play'
              ? Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: Padding(padding: const EdgeInsets.fromLTRB(6, 2, 6, 8), child: _playBody(560))))
              : LayoutBuilder(
            builder: (ctx, cons) {
              final w = min(cons.maxWidth - 8, 640.0);
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(4, 8, 4, 24),
                child: Center(
                  child: SizedBox(
                    width: w,
                    child: stage == 'play' ? _playBody(w) : body,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    ),
    );
  }
}

// ================================================================= ابزارهای مشترک برای بازی‌های دیگر (تخته‌نرد)

/// کارت بازیکن (باید داخل Row باشد)
Widget sharedDiceChip(String name, Color color, String sub, bool active) => _diceChip(name, color, sub, active);

/// تاس با نقطه‌ها؛ [dim] یعنی این تاس مصرف شده است.
Widget sharedDie(int v, {double size = 44, bool dim = false}) {
  return Opacity(
    opacity: dim ? 0.3 : 1,
    child: SizedBox(
      width: size,
      height: size,
      child: ValueListenableBuilder<String>(
        valueListenable: DiceSkins.current,
        builder: (_, __, ___) => CustomPaint(painter: _DiePainter(v)),
      ),
    ),
  );
}

/// کارت نتیجهٔ بازی (برنده/بازنده، سکه، دکمه‌ها)
Widget sharedResultCard({
  required String title,
  required int gained,
  required VoidCallback onAgain,
  required VoidCallback onBack,
}) =>
    _diceResultCard(title: title, gained: gained, onAgain: onAgain, onBack: onBack);

/// پیش‌نمایش یک تاس با ظاهر مشخص (فروشگاه)
Widget sharedDieSkin(String code, {double size = 40, int v = 5}) {
  return SizedBox(width: size, height: size, child: CustomPaint(painter: _DiePainter(v, DiceSkins.byCode(code))));
}

// ================================================================= مار و پله با گوشی‌های نزدیک (۲ نفره، بدون اینترنت)

class _SnRoom {
  _SnRoom(this.code, this.hostUid, this.hostName, this.ts);
  final String code;
  final String hostUid;
  final String hostName;
  int ts;
}

/// گوشی میزبان تاس و قوانین را اجرا می‌کند و وضعیت را برای حریف می‌فرستد (مثل تخته‌نرد نزدیک).
class SnakesNearbyPage extends StatefulWidget {
  const SnakesNearbyPage({super.key});

  @override
  State<SnakesNearbyPage> createState() => _SnakesNearbyPageState();
}

class _SnakesNearbyPageState extends State<SnakesNearbyPage> {
  final GameWallet _w = GameWallet.instance;
  final OfflineMeshService _mesh = OfflineMeshService.instance;
  final Random _rnd = Random();
  StreamSubscription<Map<String, dynamic>>? _sub;
  Timer? _tick;

  String stage = 'menu'; // menu | host | join | play
  String code = '';
  String peerUid = '';
  bool isHost = true;
  bool started = false;
  bool lost = false;
  bool _starting = false;
  final Map<String, _SnRoom> rooms = <String, _SnRoom>{};
  List<String> pnames = <String>['', ''];

  final List<int> pos = <int>[0, 0];
  int turn = 0;
  int die = 1;
  bool rolling = false;
  bool busy = false;
  int winner = -1;
  String msg = '';
  int gained = 0;
  bool resultReady = false;
  bool reported = false;
  int _gen = 0;
  int _lastSnap = 0;
  int seq = 0;
  bool rmMine = false;
  bool rmPeer = false;
  bool chatOn = true;
  final List<ChatLine> chat = <ChatLine>[];
  int _lastChat = 0;

  int get myIdx => isHost ? 0 : 1;
  bool get myTurn => started && !lost && winner < 0 && turn == myIdx && !busy;

  @override
  void initState() {
    super.initState();
    SkinStore.load().then((_) {
      if (mounted) setState(() {});
    });
    NearbyGameLink.instance.attach();
    _sub = NearbyGameLink.instance.events.stream.listen(_onEvent);
    _mesh.addListener(_onMesh);
    _tick = Timer.periodic(const Duration(seconds: 2), (_) => _onTick());
  }

  @override
  void dispose() {
    _gen++;
    _tick?.cancel();
    _sub?.cancel();
    _mesh.removeListener(_onMesh);
    NearbyGameLink.instance.detach();
    super.dispose();
  }

  void _onMesh() {
    if (mounted) setState(() {});
  }

  void _send(Map<String, dynamic> m) => NearbyGameLink.instance.send(<String, dynamic>{...m, 'to': peerUid, 'code': code});

  Map<String, dynamic> _snap() => <String, dynamic>{'g': 'sn_s', 'pos': pos, 'turn': turn, 'die': die, 'rolling': rolling, 'busy': busy, 'win': winner, 'msg': msg, 'seq': seq, 'names': pnames};

  void _sync() {
    if (!mounted) return;
    if (isHost && started) {
      seq++;
      _send(_snap());
    }
    setState(() {});
  }

  // ---------------------------------------------------------------- منطق (روی گوشی میزبان)

  void _newGame() {
    _gen++;
    pos[0] = 0;
    pos[1] = 0;
    turn = _rnd.nextInt(2);
    die = 1;
    rolling = false;
    busy = false;
    winner = -1;
    msg = '';
    gained = 0;
    resultReady = false;
    reported = false;
    rmMine = false;
    rmPeer = false;
    started = true;
    lost = false;
    _sync();
  }

  Future<void> _hostRoll(int who) async {
    if (!isHost || busy || winner >= 0 || turn != who || !started) return;
    final gen = _gen;
    busy = true;
    rolling = true;
    msg = '';
    _sync();
    await Future<void>.delayed(const Duration(milliseconds: 650));
    if (!mounted || gen != _gen) return;
    final r = _rnd.nextInt(6) + 1;
    die = r;
    rolling = false;
    GameFx.roll();
    _sync();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!mounted || gen != _gen) return;
    await _hostMove(who, r, gen);
  }

  Future<void> _hostMove(int who, int r, int gen) async {
    var note = '';
    final target = pos[who] + r;
    if (target > 100) {
      note = _dt('exact');
    } else {
      GameFx.move();
      pos[who] = target;
      _sync();
      await Future<void>.delayed(const Duration(milliseconds: 550));
      if (!mounted || gen != _gen) return;
      final j = _kJumps[target];
      if (j != null) {
        note = j > target ? _dt('ladder') : _dt('snake');
        if (j > target) {
          GameFx.move();
        } else {
          GameFx.hit();
        }
        pos[who] = j;
        msg = note;
        _sync();
        await Future<void>.delayed(const Duration(milliseconds: 650));
        if (!mounted || gen != _gen) return;
      }
      if (pos[who] == 100) {
        GameFx.win();
        winner = who;
        busy = false;
        _sync();
        _finish();
        return;
      }
    }
    final again = r == 6;
    if (again) note = note.isEmpty ? _dt('extra') : '$note · ${_dt('extra')}';
    msg = note;
    if (!again) turn = 1 - turn;
    busy = false;
    _sync();
  }

  Future<void> _finish() async {
    if (reported) return;
    reported = true;
    final g = await _w.reportOffline(winner == myIdx ? 'win' : 'loss', 'nearby');
    if (!mounted) return;
    setState(() {
      gained = g;
      resultReady = true;
    });
  }

  void _myRoll() {
    if (!myTurn) return;
    if (isHost) {
      _hostRoll(0);
    } else {
      _send(<String, dynamic>{'g': 'sn_roll'});
    }
  }

  // ---------------------------------------------------------------- شبکه

  void _onTick() {
    if (!mounted || !_mesh.running) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (stage == 'host') {
      NearbyGameLink.instance.send(<String, dynamic>{'g': 'sn_open', 'code': code});
    } else if (stage == 'join') {
      rooms.removeWhere((k, v) => now - v.ts > 7000);
      if (code.isNotEmpty && !started) NearbyGameLink.instance.send(<String, dynamic>{'g': 'sn_join', 'to': peerUid, 'code': code});
      setState(() {});
    } else if (stage == 'play' && started) {
      if (isHost) {
        _send(_snap());
        if (!lost && peerUid.isNotEmpty && !_mesh.isReachable(peerUid) && winner < 0) setState(() => lost = true);
      } else if (!lost && now - _lastSnap > 20000 && winner < 0) {
        setState(() => lost = true);
      }
    }
  }

  void _onEvent(Map<String, dynamic> m) {
    if (!mounted) return;
    final g = '${m['g']}';
    if (!g.startsWith('sn_')) return;
    final from = '${m['u']}';
    final toMe = '${m['to']}' == _mesh.myUid;
    switch (g) {
      case 'sn_open':
        if (stage == 'join') {
          final c = '${m['code']}';
          setState(() => rooms[from] = _SnRoom(c, from, '${m['n']}', DateTime.now().millisecondsSinceEpoch));
        }
        break;
      case 'sn_join':
        if (stage == 'host' && toMe && '${m['code']}' == code) {
          peerUid = from;
          pnames = <String>[_mesh.myName, '${m['n']}'];
          stage = 'play';
          _newGame();
        }
        break;
      default:
        if (!(toMe && '${m['code']}' == code && from == peerUid && stage != 'menu')) return;
        switch (g) {
          case 'sn_s':
            if (isHost) return;
            final sq = (m['seq'] as num?)?.toInt() ?? 0;
            if (started && sq <= seq) return;
            final p = m['pos'];
            if (p is! List || p.length != 2) return;
            final prevRolling = rolling;
            setState(() {
              seq = sq;
              started = true;
              stage = 'play';
              lost = false;
              _lastSnap = DateTime.now().millisecondsSinceEpoch;
              pos[0] = (p[0] as num).toInt();
              pos[1] = (p[1] as num).toInt();
              turn = (m['turn'] as num).toInt();
              die = (m['die'] as num).toInt();
              rolling = m['rolling'] == true;
              busy = m['busy'] == true;
              winner = (m['win'] as num).toInt();
              msg = '${m['msg']}';
              final nm = m['names'];
              if (nm is List && nm.length == 2) pnames = <String>['${nm[0]}', '${nm[1]}'];
              if (winner < 0) {
                reported = false;
                resultReady = false;
                gained = 0;
                rmMine = false;
                rmPeer = false;
              }
            });
            if (rolling && !prevRolling) GameFx.roll();
            if (winner >= 0) {
              GameFx.win();
              _finish();
            }
            break;
          case 'sn_roll':
            if (isHost && turn == 1) _hostRoll(1);
            break;
          case 'sn_chat':
            final t = '${m['t']}';
            if (chatOn && t.isNotEmpty && t.length <= 80) {
              setState(() {
                chat.add(ChatLine(pnames[1 - myIdx], t, false));
                if (chat.length > 30) chat.removeAt(0);
              });
            }
            break;
          case 'sn_rm':
            rmPeer = true;
            if (isHost && rmMine && winner >= 0) {
              _newGame();
            } else {
              setState(() {});
            }
            break;
        }
    }
  }

  Future<void> _toggleNet() async {
    if (_starting) return;
    if (_mesh.running) {
      await _mesh.stop();
      return;
    }
    setState(() => _starting = true);
    final ok = await _mesh.start();
    if (!mounted) return;
    setState(() => _starting = false);
    if (!ok) gToast(context, _mesh.lastError.isEmpty ? GameT.t('nearby_perm') : '${GameT.t('nearby_perm')}\n(${_mesh.lastError.length > 70 ? _mesh.lastError.substring(0, 70) : _mesh.lastError})');
  }

  void _createRoom() {
    if (!_mesh.running) return;
    code = OfflineMeshService.instance.freshRoomCode();
    isHost = true;
    started = false;
    setState(() => stage = 'host');
    NearbyGameLink.instance.send(<String, dynamic>{'g': 'sn_open', 'code': code});
  }

  void _openJoin() {
    isHost = false;
    started = false;
    code = '';
    setState(() => stage = 'join');
  }

  void _joinRoom(_SnRoom r) {
    setState(() {
      code = r.code;
      peerUid = r.hostUid;
    });
    NearbyGameLink.instance.send(<String, dynamic>{'g': 'sn_join', 'to': peerUid, 'code': code});
    NearbyGameLink.instance.retryUntil(<String, dynamic>{'g': 'sn_join', 'to': peerUid, 'code': code}, () => mounted && stage == 'join' && !started);
  }

  void _sendChat(String raw) {
    final t = raw.trim();
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!chatOn || t.isEmpty || t.length > 60 || now - _lastChat < 1000) return;
    _lastChat = now;
    _send(<String, dynamic>{'g': 'sn_chat', 't': t});
    setState(() {
      chat.add(ChatLine(pnames[myIdx], t, true));
      if (chat.length > 30) chat.removeAt(0);
    });
  }

  void _rematch() {
    if (rmMine) return;
    rmMine = true;
    _send(<String, dynamic>{'g': 'sn_rm'});
    if (isHost && rmPeer) {
      _newGame();
      return;
    }
    setState(() {});
  }

  // ---------------------------------------------------------------- رابط

  String _status() {
    if (winner >= 0) return winner == myIdx ? GameT.t('you_win') : GameT.t('you_lose');
    if (lost) return _dt('lu_lost');
    return turn == myIdx ? GameT.t('your_turn') : GameT.t('turn_of', <String, String>{'n': pnames[turn]});
  }

  Widget _netCard() {
    final on = _mesh.running;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: on ? gPanel : gGold, foregroundColor: on ? gGold : gBg, padding: const EdgeInsets.symmetric(vertical: 14)),
        onPressed: _toggleNet,
        icon: _starting ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Icon(on ? Icons.wifi_tethering_off_rounded : Icons.wifi_tethering_rounded),
        label: Text(on ? '${GameT.t('nearby_stop')} · ${_mesh.peers.length}' : GameT.t('nearby_start'), style: const TextStyle(fontWeight: FontWeight.w900)),
      ),
    );
  }

  Widget _big(IconData icon, String text, VoidCallback? onTap) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: gGold, foregroundColor: gBg, disabledBackgroundColor: gLine, padding: const EdgeInsets.symmetric(vertical: 16)),
          onPressed: onTap,
          icon: Icon(icon),
          label: Text(text, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
        ),
      );

  Widget _token(int p, double u) {
    final n = pos[p];
    final dx = (p == 0 ? -0.17 : 0.17) * u;
    final Offset c;
    if (n <= 0) {
      c = Offset((0.7 + p * 0.7) * u, 10 * u + 0.45 * u);
    } else {
      final base = _snakeCellCenter(n, u);
      c = Offset(base.dx + dx, base.dy);
    }
    final d = u * 0.46;
    return AnimatedPositioned(
      key: ValueKey<int>(p),
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeInOut,
      left: c.dx - d / 2,
      top: c.dy - d / 2,
      width: d,
      height: d,
      child: _tokenDot(_snakePlayerColors[p], d, glow: winner < 0 && turn == p),
    );
  }

  Widget _board(double w) {
    final u = w / 10;
    return SizedBox(
      width: w,
      height: w + u * 0.9,
      child: Stack(children: [Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _SnakesPainter(_dt('start'))))), _token(0, u), _token(1, u)]),
    );
  }

  Widget _playBody(double w) {
    if (!started) return Padding(padding: const EdgeInsets.only(top: 40), child: Column(children: [const CircularProgressIndicator(color: gGold), const SizedBox(height: 16), Text(GameT.t('connecting'), style: const TextStyle(color: gGold))]));
    return Column(
      children: [
        Row(children: [
          _diceChip(pnames[0], _snakePlayerColors[0], pos[0] == 0 ? '' : _dt('cell', <String, String>{'n': '${pos[0]}'}), winner < 0 && turn == 0),
          const SizedBox(width: 10),
          _diceChip(pnames[1], _snakePlayerColors[1], pos[1] == 0 ? '' : _dt('cell', <String, String>{'n': '${pos[1]}'}), winner < 0 && turn == 1),
        ]),
        const SizedBox(height: 10),
        Text(_status(), style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 16)),
        SizedBox(height: 20, child: Text(msg, style: const TextStyle(color: gSky, fontSize: 12.5, fontWeight: FontWeight.w700))),
        const SizedBox(height: 4),
        _board(w),
        const SizedBox(height: 14),
        _diceControls(die: die, rolling: rolling, enabled: myTurn, onRoll: _myRoll),
        if (chatOn) GameChatPanel(lines: chat, onSend: _sendChat),
        if (winner >= 0 && resultReady) ...<Widget>[
          _diceResultCard(title: _status(), gained: gained, onAgain: _rematch, onBack: () => Navigator.of(context).pop()),
          if (rmPeer || rmMine)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(rmMine ? 'درخواست بازی دوباره ارسال شد؛ منتظر حریف…' : 'حریف بازی دوباره می‌خواهد', textAlign: TextAlign.center, style: const TextStyle(color: gSky, fontSize: 12.5)),
            ),
        ],
        const SizedBox(height: 14),
        Text(_dt('snakes_rule'), textAlign: TextAlign.center, style: const TextStyle(color: gMuted, fontSize: 11.5, height: 1.7)),
      ],
    );
  }

  Widget _menuBody() {
    switch (stage) {
      case 'host':
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _netCard(),
          const SizedBox(height: 20),
          const Center(child: CircularProgressIndicator(color: gGold)),
          const SizedBox(height: 16),
          const Text('منتظر پیوستن حریف…\nحریف باید «پیوستن به بازی» را بزند.', textAlign: TextAlign.center, style: TextStyle(color: gGold, fontWeight: FontWeight.w800, height: 1.9)),
        ]);
      case 'join':
        final list = rooms.values.toList();
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _netCard(),
          if (code.isNotEmpty)
            const Text('پیوستید. منتظر شروع بازی…', textAlign: TextAlign.center, style: TextStyle(color: gGold, fontWeight: FontWeight.w800, height: 1.8))
          else if (list.isEmpty)
            Padding(padding: const EdgeInsets.symmetric(vertical: 20), child: Text('بازی‌ای در اطراف پیدا نشد.\nمیزبان باید «ساخت بازی» را بزند و کنار هم باشید.', textAlign: TextAlign.center, style: const TextStyle(color: gMuted, height: 1.9)))
          else
            for (final r in list)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(16), border: Border.all(color: gLine)),
                child: Row(children: [
                  const Icon(Icons.phone_android_rounded, color: gTeal),
                  const SizedBox(width: 10),
                  Expanded(child: Text(r.hostName, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800))),
                  FilledButton(style: FilledButton.styleFrom(backgroundColor: gGold, foregroundColor: gBg), onPressed: () => _joinRoom(r), child: const Text('پیوستن', style: TextStyle(fontWeight: FontWeight.w900))),
                ]),
              ),
        ]);
      default:
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _netCard(),
          if (_mesh.running) ...<Widget>[_big(Icons.add_circle_rounded, 'ساخت بازی (میزبان)', _createRoom), _big(Icons.login_rounded, 'پیوستن به بازی', _openJoin)],
          const SizedBox(height: 8),
          const Text('بدون اینترنت. هر دو گوشی باید شبکهٔ آفلاین را روشن کنند و نزدیک هم باشند.', textAlign: TextAlign.center, style: TextStyle(color: gMuted, fontSize: 12, height: 1.8)),
        ]);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: gDir,
      child: Scaffold(
        backgroundColor: gBg,
        appBar: AppBar(
          backgroundColor: gBg,
          elevation: 0,
          centerTitle: true,
          iconTheme: const IconThemeData(color: gGold),
          title: Text('${GameT.t('snakes')} · ${GameT.t('nearby_title')}', style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 16)),
          actions: [
            skinAction(() => showSkinSheet(context, game: 'snakes', title: 'طرح صفحه مار و پله', names: <String>[for (final s in kSnakesSkins) s.name], prices: <int>[for (final s in kSnakesSkins) s.price], preview: snakesPreview, onChanged: () => setState(() {}))),
            gameFxAction(() => setState(() {})),
            IconButton(
              tooltip: 'چت',
              onPressed: () => setState(() => chatOn = !chatOn),
              icon: Icon(chatOn ? Icons.chat_bubble_rounded : Icons.chat_bubble_outline_rounded, color: chatOn ? gGold : gMuted),
            ),
          ],
        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (ctx, cons) {
              final w = min(cons.maxWidth - 8, 600.0);
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(4, 8, 4, 24),
                child: Center(child: SizedBox(width: w, child: stage == 'play' ? _playBody(w) : _menuBody())),
              );
            },
          ),
        ),
      ),
    );
  }
}

// ================================================================= منچ ستاره‌ای ۳ بعدی (رایگان)
// صفحهٔ ۶ بازویی مثل منچ‌های چوبی، ۲ تا ۶ بازیکن (ربات یا چند نفره روی یک گوشی).
// قفل سکه‌ای و قیمت ندارد. نمای ۳ بعدی با دکمهٔ 3D/2D بالای صفحه عوض می‌شود.

const int _sR = 4;
const int _sArms = 6;
const int _sPer = 2 * _sR + 1;
const int _sN = _sArms * _sPer;
const int _sFin = _sN + _sR + 1;
const double _sH = 2.75;
const double _sYardR = _sH + _sR + 2.0;
const List<Color> _sColors = <Color>[
  Color(0xffff8f1f),
  Color(0xff2d2d33),
  Color(0xfff6c445),
  Color(0xff2f8fe8),
  Color(0xffe8453c),
  Color(0xff3fae49),
];

Color _smix(Color a, Color b, double t) => Color.lerp(a, b, t) ?? a;

List<int> _starSeats(int n) {
  if (n >= 6) return <int>[0, 1, 2, 3, 4, 5];
  if (n == 5) return <int>[0, 1, 2, 4, 5];
  if (n == 4) return <int>[0, 1, 3, 4];
  if (n == 3) return <int>[0, 2, 4];
  return <int>[0, 3];
}

final List<Offset> _kStarOutline = _starOutline();

List<Offset> _starOutline() {
  final pts = <Offset>[];
  for (var i = 0; i < 180; i++) {
    final phi = 2 * pi * i / 180;
    final psi = phi - pi / 2;
    final r = 9.6 + 0.7 * cos(6 * psi) + 0.16 * sin(7 * phi + 0.6) + 0.1 * sin(11 * phi);
    pts.add(Offset(r * cos(phi), r * sin(phi)));
  }
  return pts;
}

/// منطق و هندسهٔ منچ ستاره‌ای. پیشروی p: ۰ خانه، ۱.._sN مسیر (۱ = نوک بازوی خود)، بعد خط رنگی، _sFin = مرکز.
class _Star {
  _Star._();

  static final Set<int> safe = _buildSafe();
  static final List<Offset> track = _buildTrack();
  static const List<double> _yl = <double>[-1.35, -0.45, 0.45, 1.35];

  static Set<int> _buildSafe() {
    final s = <int>{};
    for (var a = 0; a < _sArms; a++) {
      s.add(a * _sPer + _sR);
      s.add(a * _sPer + _sR + 1 + (_sR - 1 - 2));
    }
    return s;
  }

  static Offset dir(int a) {
    final t = a * pi / 3;
    return Offset(-sin(t), cos(t));
  }

  static Offset side(int a) {
    final d = dir(a);
    return Offset(-d.dy, d.dx);
  }

  static Offset armPt(int a, double x, double r) => dir(a) * (_sH + r) + side(a) * x;

  static List<Offset> _buildTrack() {
    final t = <Offset>[];
    for (var a = 0; a < _sArms; a++) {
      for (var r = 0; r < _sR; r++) {
        t.add(armPt(a, -1, r.toDouble()));
      }
      t.add(armPt(a, 0, _sR.toDouble()));
      for (var r = _sR - 1; r >= 0; r--) {
        t.add(armPt(a, 1, r.toDouble()));
      }
    }
    return t;
  }

  static int trackIndex(int seat, int p) => (seat * _sPer + _sR + p - 1) % _sN;

  static Offset yardPt(int a, int i) {
    final l = _yl[i];
    return dir(a) * (_sYardR - 0.12 * l * l) + side(a) * l;
  }

  static Offset cell(List<int> seats, int pl, int i, int p) {
    final a = seats[pl];
    if (p == 0) return yardPt(a, i);
    if (p <= _sN) return track[trackIndex(a, p)];
    if (p < _sFin) return armPt(a, 0, (_sR - (p - _sN)).toDouble());
    return dir(a) * 0.95 + side(a) * ((i - 1.5) * 0.3);
  }

  static List<int> legal(List<List<int>> t, int pl, int roll) {
    final out = <int>[];
    for (var i = 0; i < 4; i++) {
      final p = t[pl][i];
      if (p == 0) {
        if (roll == 6) out.add(i);
      } else if (p + roll <= _sFin) {
        out.add(i);
      }
    }
    return out;
  }

  static int move(List<List<int>> t, List<int> seats, int pl, int i, int roll) {
    final p = t[pl][i];
    final np = p == 0 ? 1 : p + roll;
    t[pl][i] = np;
    var captured = 0;
    if (np >= 1 && np <= _sN) {
      final idx = trackIndex(seats[pl], np);
      if (!safe.contains(idx)) {
        for (var o = 0; o < t.length; o++) {
          if (o == pl) continue;
          for (var j = 0; j < 4; j++) {
            final q = t[o][j];
            if (q >= 1 && q <= _sN && trackIndex(seats[o], q) == idx) {
              t[o][j] = 0;
              captured++;
            }
          }
        }
      }
    }
    return captured;
  }

  static bool danger(List<List<int>> t, List<int> seats, int pl, int idx) {
    for (var o = 0; o < t.length; o++) {
      if (o == pl) continue;
      for (var j = 0; j < 4; j++) {
        final q = t[o][j];
        if (q < 1 || q > _sN) continue;
        final d = (idx - trackIndex(seats[o], q) + _sN) % _sN;
        if (d >= 1 && d <= 6) return true;
      }
    }
    return false;
  }

  static int botPick(List<List<int>> t, List<int> seats, int pl, int roll, BotLevel level, Random rnd) {
    final opts = legal(t, pl, roll);
    if (opts.isEmpty) return -1;
    if (level == BotLevel.easy || opts.length == 1) return opts[rnd.nextInt(opts.length)];
    if (level == BotLevel.normal && rnd.nextInt(100) < 25) return opts[rnd.nextInt(opts.length)];
    var best = -1e9;
    var bestI = opts.first;
    for (final i in opts) {
      final p = t[pl][i];
      final copy = <List<int>>[for (final row in t) List<int>.from(row)];
      final cap = move(copy, seats, pl, i, roll);
      final np = copy[pl][i];
      var s = cap * 100.0 + roll + np * 0.1;
      if (np == _sFin) s += 80;
      if (p == 0) s += 45;
      if (p <= _sN && np > _sN) s += 30;
      if (np >= 1 && np <= _sN) {
        final idx = trackIndex(seats[pl], np);
        if (safe.contains(idx)) {
          s += 18;
        } else if (level == BotLevel.hard && danger(copy, seats, pl, idx)) {
          s -= 25;
        }
      }
      if (level == BotLevel.hard && p >= 1 && p <= _sN) {
        final cur = trackIndex(seats[pl], p);
        if (!safe.contains(cur) && danger(t, seats, pl, cur)) s += 20;
      }
      s += rnd.nextDouble();
      if (s > best) {
        best = s;
        bestI = i;
      }
    }
    return bestI;
  }
}

/// دوربین ساده با پرسپکتیو: tilt = زاویهٔ خم شدن صفحه (۰ = از بالا).
class _SProj {
  _SProj(this.tilt, double width)
      : _cs = cos(tilt),
        _sn = sin(tilt) {
    var minX = 1e9;
    var maxX = -1e9;
    var minY = 1e9;
    var maxY = -1e9;
    for (final b in _kStarOutline) {
      for (final h in const <double>[-0.7, 2.8]) {
        final r = _raw(b, h);
        minX = min(minX, r.dx);
        maxX = max(maxX, r.dx);
        minY = min(minY, r.dy);
        maxY = max(maxY, r.dy);
      }
    }
    _minX = minX;
    _minY = minY;
    k = (width - 2 * _pad) / (maxX - minX);
    height = (maxY - minY) * k + 2 * _pad;
  }

  static const double _d = 42;
  static const double _pad = 4;
  final double tilt;
  final double _cs;
  final double _sn;
  late final double _minX;
  late final double _minY;
  late final double k;
  late final double height;

  Offset _raw(Offset b, double h) {
    final yc = b.dy * _cs - h * _sn;
    final zc = -b.dy * _sn - h * _cs;
    final w = _d / (_d + zc);
    return Offset(b.dx * w, yc * w);
  }

  Offset pt(Offset b, [double h = 0]) {
    final r = _raw(b, h);
    return Offset((r.dx - _minX) * k + _pad, (r.dy - _minY) * k + _pad);
  }

  double scaleAt(Offset b, [double h = 0]) {
    final zc = -b.dy * _sn - h * _cs;
    return k * _d / (_d + zc);
  }

  double squash(Offset b) {
    final dy = (pt(b + const Offset(0, 1)).dy - pt(b - const Offset(0, 1)).dy).abs();
    final dx = (pt(b + const Offset(1, 0)).dx - pt(b - const Offset(1, 0)).dx).abs();
    return dx <= 0 ? 1.0 : max(0.02, dy / dx);
  }
}

class _SPawn {
  const _SPawn({required this.pl, required this.i, required this.pos, required this.h, required this.color, required this.glow, required this.small});
  final int pl;
  final int i;
  final Offset pos;
  final double h;
  final Color color;
  final bool glow;
  final bool small;
}

class _SAnim {
  const _SAnim(this.pts, this.start, this.end);
  final List<Offset> pts;
  final double start;
  final double end;
}

class _SPos {
  const _SPos(this.o, this.h);
  final Offset o;
  final double h;
}

class _StarBoard extends StatefulWidget {
  const _StarBoard({
    required this.seats,
    required this.toks,
    required this.turn,
    required this.movable,
    required this.onTap,
    required this.tilt,
    this.roll = 0,
    this.die,
    this.rolling = false,
    this.canRoll = false,
    this.onRoll,
  });
  final int roll;
  final int? die;
  final bool rolling;
  final bool canRoll;
  final VoidCallback? onRoll;
  final List<int> seats;
  final List<List<int>> toks;
  final int turn;
  final List<int> movable;
  final void Function(int pl, int i) onTap;
  final double tilt;

  @override
  State<_StarBoard> createState() => _StarBoardState();
}

class _StarBoardState extends State<_StarBoard> with SingleTickerProviderStateMixin {
  late final AnimationController _ac;
  late List<List<int>> _prev;
  final Map<int, _SAnim> _anims = <int, _SAnim>{};

  @override
  void initState() {
    super.initState();
    _ac = AnimationController(vsync: this, duration: const Duration(milliseconds: 500));
    _prev = _copy(widget.toks);
    _starPawn.addListener(_onPawn);
    _starPawnLoad().then((_) {
      if (mounted) setState(() {});
    });
  }

  void _onPawn() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _starPawn.removeListener(_onPawn);
    _ac.dispose();
    super.dispose();
  }

  List<List<int>> _copy(List<List<int>> t) => <List<int>>[for (final r in t) List<int>.from(r)];

  @override
  void didUpdateWidget(covariant _StarBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _diff();
  }

  void _diff() {
    final toks = widget.toks;
    final seats = widget.seats;
    if (_prev.length != toks.length) {
      _prev = _copy(toks);
      _anims.clear();
      return;
    }
    final changed = <int>[];
    for (var pl = 0; pl < toks.length; pl++) {
      for (var i = 0; i < 4; i++) {
        if (_prev[pl][i] != toks[pl][i]) changed.add(pl * 4 + i);
      }
    }
    if (changed.isEmpty) return;
    if (changed.length > 6) {
      _prev = _copy(toks);
      _anims.clear();
      return;
    }
    final movers = <int, List<Offset>>{};
    final caught = <int, List<Offset>>{};
    for (final id in changed) {
      final pl = id ~/ 4;
      final i = id % 4;
      final o = _prev[pl][i];
      final n = toks[pl][i];
      if (n == 0) {
        caught[id] = <Offset>[_Star.cell(seats, pl, i, o), _Star.cell(seats, pl, i, 0)];
      } else {
        final pts = <Offset>[_Star.cell(seats, pl, i, o)];
        if (o == 0) {
          pts.add(_Star.cell(seats, pl, i, 1));
        } else {
          for (var q = o + 1; q <= n; q++) {
            pts.add(_Star.cell(seats, pl, i, q));
          }
        }
        movers[id] = pts;
      }
    }
    var moverMs = 0;
    movers.forEach((id, pts) {
      moverMs = max(moverMs, ((pts.length - 1) * 140).clamp(280, 1000).toInt());
    });
    final capMs = caught.isEmpty ? 0 : 450;
    final total = max(1, moverMs + capMs);
    _anims.clear();
    movers.forEach((id, pts) {
      _anims[id] = _SAnim(pts, 0, moverMs / total);
    });
    caught.forEach((id, pts) {
      _anims[id] = _SAnim(pts, moverMs / total, 1);
    });
    _ac.duration = Duration(milliseconds: total);
    _ac.forward(from: 0);
    _prev = _copy(toks);
  }

  _SPos _animPos(_SAnim a, double t) {
    if (t <= a.start || a.end <= a.start) return _SPos(a.pts.first, 0);
    if (t >= a.end) return _SPos(a.pts.last, 0);
    final local = (t - a.start) / (a.end - a.start);
    final segs = a.pts.length - 1;
    final s = local * segs;
    final i = min(s.floor(), segs - 1);
    final f = s - i;
    final e = Curves.easeInOut.transform(f);
    final from = a.pts[i];
    final to = a.pts[i + 1];
    final dist = (to - from).distance;
    final hop = sin(pi * f) * min(1.6, 0.45 + dist * 0.18);
    return _SPos(from + (to - from) * e, hop);
  }

  List<_SPawn> _pawns() {
    final toks = widget.toks;
    final seats = widget.seats;
    final t = _ac.value;
    final count = toks.length * 4;
    final keys = List<String>.filled(count, '');
    final groups = <String, List<int>>{};
    for (var pl = 0; pl < toks.length; pl++) {
      for (var i = 0; i < 4; i++) {
        final p = toks[pl][i];
        String key;
        if (p >= 1 && p <= _sN) {
          key = 't${_Star.trackIndex(seats[pl], p)}';
        } else if (p > _sN && p < _sFin) {
          key = 'h$pl-$p';
        } else {
          key = 'u$pl-$i-$p';
        }
        keys[pl * 4 + i] = key;
        groups.putIfAbsent(key, () => <int>[]).add(pl * 4 + i);
      }
    }
    final out = <_SPawn>[];
    for (var id = 0; id < count; id++) {
      final pl = id ~/ 4;
      final i = id % 4;
      final p = toks[pl][i];
      var pos = _Star.cell(seats, pl, i, p);
      var h = 0.0;
      final an = _anims[id];
      if (an != null) {
        final ap = _animPos(an, t);
        pos = ap.o;
        h = ap.h;
      }
      final grp = groups[keys[id]]!;
      if (grp.length > 1) {
        final a = 2 * pi * grp.indexOf(id) / grp.length;
        pos = pos + Offset(cos(a) * 0.26, sin(a) * 0.26);
      }
      out.add(_SPawn(
        pl: pl,
        i: i,
        pos: pos,
        h: h,
        color: _sColors[seats[pl]],
        glow: pl == widget.turn && widget.movable.contains(i),
        small: p >= _sFin,
      ));
    }
    return out;
  }

  void _tap(Offset local, _SProj proj) {
    _SPawn? best;
    var bd = 1e9;
    for (final p in _pawns()) {
      if (!p.glow) continue;
      final c = proj.pt(p.pos, p.h + 0.75);
      final dd = (c - local).distance;
      if (dd < bd) {
        bd = dd;
        best = p;
      }
    }
    if (best != null && bd <= max(28.0, proj.k * 1.6)) widget.onTap(best.pl, best.i);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (ctx, cons) {
        var bw = cons.maxWidth;
        var projV = _SProj(widget.tilt, bw);
        if (cons.hasBoundedHeight && cons.maxHeight > 60 && projV.height > cons.maxHeight) {
          final inner = projV.height - 2 * _SProj._pad;
          final want = cons.maxHeight - 2 * _SProj._pad;
          if (inner > 0 && want > 0) {
            bw = (bw - 2 * _SProj._pad) * want / inner + 2 * _SProj._pad;
            projV = _SProj(widget.tilt, bw);
          }
        }
        final proj = projV;
        final targets = <Offset>[];
        if (widget.roll > 0) {
          for (final i in widget.movable) {
            final p = widget.toks[widget.turn][i];
            final np = p == 0 ? 1 : p + widget.roll;
            if (np <= _sFin) targets.add(_Star.cell(widget.seats, widget.turn, i, np));
          }
        }
        final hubC = proj.pt(Offset.zero, 0.35);
        final hubS = 3.9 * proj.scaleAt(Offset.zero);
        final board = GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) => _tap(d.localPosition, proj),
              child: AnimatedBuilder(
                animation: _ac,
                builder: (_, __) => CustomPaint(
                  size: Size(bw, proj.height),
                  painter: _StarPainter(
                    proj: proj,
                    seats: widget.seats,
                    activeSeat: widget.seats[widget.turn],
                    pawns: _pawns(),
                    style: _starPawn.value,
                    targets: targets,
                  ),
                ),
              ),
            );
        return Center(
          child: SizedBox(
            width: bw,
            height: proj.height,
            child: Stack(
              children: [
                Positioned.fill(child: board),
                if (widget.die != null)
                  Positioned(
                    left: hubC.dx - hubS / 2 - _dieHitPad() * hubS,
                    top: hubC.dy - hubS / 2 - _dieHitPad() * hubS,
                    width: hubS * (1 + 2 * _dieHitPad()),
                    height: hubS * (1 + 2 * _dieHitPad()),
                    child: _CenterDie(
                      size: hubS,
                      die: widget.die!,
                      rolling: widget.rolling,
                      enabled: widget.canRoll && widget.onRoll != null,
                      onRoll: widget.onRoll ?? () {},
                      color: _sColors[widget.seats[widget.turn]],
                      pawns: _pawnStates(widget.toks[widget.turn], _sFin),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _StarPainter extends CustomPainter {
  _StarPainter({required this.proj, required this.seats, required this.activeSeat, required this.pawns, this.style = 0, this.targets = const <Offset>[]}) : super(repaint: LudoAdv.look);
  final int style;
  final List<Offset> targets;
  final _SProj proj;
  final List<int> seats;
  final int activeSeat;
  final List<_SPawn> pawns;

  Path _path(List<Offset> pts, [double h = 0]) {
    final path = Path();
    for (var i = 0; i < pts.length; i++) {
      final o = proj.pt(pts[i], h);
      if (i == 0) {
        path.moveTo(o.dx, o.dy);
      } else {
        path.lineTo(o.dx, o.dy);
      }
    }
    path.close();
    return path;
  }

  Rect _ell(Offset b, double r, [double h = 0]) {
    final c = proj.pt(b, h);
    final rx = (proj.pt(b + Offset(r, 0), h).dx - proj.pt(b - Offset(r, 0), h).dx).abs() / 2;
    final ry = (proj.pt(b + Offset(0, r), h).dy - proj.pt(b - Offset(0, r), h).dy).abs() / 2;
    return Rect.fromCenter(center: c, width: max(rx * 2, 0.5), height: max(ry * 2, 0.5));
  }

  void _disc(Canvas canvas, Offset b, double r, Color c, {Color? ring, bool star = false}) {
    final rect = _ell(b, r);
    canvas.drawOval(_ell(b, r * 1.14).shift(Offset(0, rect.height * 0.07)), Paint()..color = const Color(0x66000000));
    canvas.drawOval(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.3, -0.45),
          colors: <Color>[_smix(c, Colors.white, 0.35), c, _smix(c, Colors.black, 0.25)],
          stops: const <double>[0, 0.6, 1],
        ).createShader(rect),
    );
    if (ring != null) {
      canvas.drawOval(
        rect.deflate(rect.shortestSide * 0.13),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = max(1.0, rect.shortestSide * 0.16)
          ..color = ring,
      );
    }
    canvas.drawOval(
      rect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = const Color(0x88301808),
    );
    if (star) {
      final lv = LudoAdv.starLevel.value;
      canvas.save();
      canvas.translate(rect.center.dx, rect.center.dy);
      canvas.scale(1, rect.height / max(rect.width, 0.1));
      if (lv == 0) {
        final tp = TextPainter(
          text: TextSpan(text: '★', style: TextStyle(color: const Color(0xff7a3b22), fontSize: rect.width * 0.62)),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
      } else {
        ludoPaintStar(canvas, Offset.zero, rect.width * (lv >= 2 ? 0.4 : 0.37), const Color(0xff5a2412), level: lv);
      }
      canvas.restore();
    }
  }

  Color _arm(int a) {
    final c = _sColors[a];
    return seats.contains(a) ? c : _smix(c, const Color(0xff6b5a50), 0.72);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final ol = _kStarOutline;
    final th = LudoAdv.themeData;
    final disc = th?.disc ?? const Color(0xfff0dcae);

    // سایهٔ زیر صفحه
    canvas.drawPath(
      _path(ol, -0.9).shift(Offset(0, proj.k * 0.45)),
      Paint()
        ..color = const Color(0x88000000)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, proj.k * 0.5),
    );
    // ضخامت صفحه
    for (var i = 6; i >= 1; i--) {
      canvas.drawPath(_path(ol, -0.1 * i), Paint()..color = _smix(const Color(0xff3a1c0e), const Color(0xff1c0c06), i / 6));
    }
    // روی صفحه (چوب گردویی)
    final top = _path(ol, 0);
    canvas.drawPath(
      top,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: th == null ? const <Color>[Color(0xff7a4128), Color(0xff4a2415), Color(0xff6a3720)] : <Color>[th.w1, th.w2, th.w3],
          stops: const <double>[0, 0.55, 1],
        ).createShader(top.getBounds()),
    );
    canvas.save();
    canvas.clipPath(top);
    for (var g = 0; g < 18; g++) {
      final y0 = -11.0 + g * 1.25;
      final gp = Path();
      for (var s = 0; s <= 11; s++) {
        final x = -11.0 + s * 2.0;
        final o = proj.pt(Offset(x, y0 + 0.5 * sin(x * 0.45 + g * 1.3)));
        if (s == 0) {
          gp.moveTo(o.dx, o.dy);
        } else {
          gp.lineTo(o.dx, o.dy);
        }
      }
      canvas.drawPath(
        gp,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = max(0.8, proj.k * 0.06)
          ..color = g.isEven ? const Color(0x22000000) : const Color(0x16ffb070),
      );
    }
    canvas.restore();
    canvas.drawPath(
      top,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = max(1.0, proj.k * 0.1)
        ..color = const Color(0x55ffd9a0),
    );

    // جایگاه رنگی مهره‌ها
    for (var a = 0; a < _sArms; a++) {
      final c = _arm(a);
      final inn = <Offset>[];
      final out = <Offset>[];
      for (var j = 0; j <= 14; j++) {
        final l = -2.1 + j * 0.3;
        final r = _sYardR - 0.12 * l * l;
        inn.add(_Star.dir(a) * (r - 0.85) + _Star.side(a) * l);
        out.add(_Star.dir(a) * (r + 0.85) + _Star.side(a) * l);
      }
      final band = _path(<Offset>[...inn, ...out.reversed]);
      if (a == activeSeat) {
        canvas.drawPath(
          band,
          Paint()
            ..color = c.withAlpha(200)
            ..maskFilter = MaskFilter.blur(BlurStyle.outer, proj.k * 0.6),
        );
      }
      canvas.drawPath(
        band,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[_smix(c, Colors.white, 0.25), _smix(c, Colors.black, 0.25)],
          ).createShader(band.getBounds()),
      );
      for (var i = 0; i < 4; i++) {
        _disc(canvas, _Star.yardPt(a, i), 0.5, const Color(0xffdadada));
      }
    }

    // خانه‌های مسیر
    for (var i = 0; i < _sN; i++) {
      final a = i ~/ _sPer;
      if (i % _sPer == _sR) {
        _disc(canvas, _Star.track[i], 0.42, _smix(_arm(a), disc, 0.45), ring: _arm(a));
      } else {
        _disc(canvas, _Star.track[i], 0.42, disc, star: _Star.safe.contains(i));
      }
    }
    // خط رنگی پایانی
    for (var a = 0; a < _sArms; a++) {
      for (var k = 1; k <= _sR; k++) {
        _disc(canvas, _Star.armPt(a, 0, (_sR - k).toDouble()), 0.42, _arm(a));
      }
    }

    // مرکز ستاره
    canvas.drawOval(_ell(Offset.zero, 2.08), Paint()..color = const Color(0x66000000));
    for (var a = 0; a < _sArms; a++) {
      final d = _Star.dir(a);
      final ang = atan2(d.dy, d.dx);
      final pts = <Offset>[Offset.zero];
      for (var j = 0; j <= 8; j++) {
        final t = ang - pi / 6 + j * (pi / 3) / 8;
        pts.add(Offset(cos(t), sin(t)) * 1.95);
      }
      canvas.drawPath(_path(pts), Paint()..color = _arm(a));
    }
    canvas.drawOval(
      _ell(Offset.zero, 1.95),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = max(1.5, proj.k * 0.12)
        ..color = const Color(0xfff0c36a),
    );
    canvas.drawOval(_ell(Offset.zero, 0.5), Paint()..color = const Color(0xfffff3cf));
    canvas.drawOval(
      _ell(Offset.zero, 0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = max(1.0, proj.k * 0.08)
        ..color = const Color(0xffd9a441),
    );

    // مقصد مهره‌های قابل حرکت
    for (final t in targets) {
      final r = _ell(t, 0.62);
      canvas.drawOval(r, Paint()..color = gGold.withAlpha(60));
      canvas.drawOval(
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = max(1.5, proj.k * 0.1)
          ..color = gGold,
      );
    }

    // مهره‌ها: دورترها اول
    final sorted = List<_SPawn>.from(pawns)..sort((x, y) => proj.pt(x.pos).dy.compareTo(proj.pt(y.pos).dy));
    for (final p in sorted) {
      _drawPawn(canvas, p);
    }
  }

  void _drawPawn(Canvas canvas, _SPawn p) {
    final c = p.color;
    final hs = p.small ? 0.62 : 1.0;
    final sc = proj.scaleAt(p.pos);
    final sq = proj.squash(p.pos);
    final ground = proj.pt(p.pos);

    // سایه روی صفحه
    final shW = 1.05 * hs * sc;
    canvas.drawOval(
      Rect.fromCenter(center: ground + Offset(0.1 * hs * sc, 0.02 * hs * sc), width: shW, height: max(1.0, shW * sq)),
      Paint()
        ..color = const Color(0x77000000)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, max(1.0, sc * 0.1)),
    );
    if (p.glow) {
      final gw = 1.9 * hs * sc;
      final gr = Rect.fromCenter(center: ground, width: gw, height: max(2.0, gw * sq));
      canvas.drawOval(
        gr,
        Paint()
          ..color = gGold.withAlpha(150)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, max(2.0, sc * 0.35)),
      );
      canvas.drawOval(
        gr.deflate(gw * 0.05),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = max(1.5, sc * 0.1)
          ..color = gGold,
      );
    }
    _paintPawnShape(canvas, style, c, (z) => proj.pt(p.pos, p.h + z * hs), sc, sq, hs);
  }

  @override
  bool shouldRepaint(covariant _StarPainter old) => true;
}

// ---------------------------------------------------------------- شکل مهره‌ها (مثل طرح مهره‌های شطرنج) + تنظیمات

const int _kPawnCount = 8;
const List<String> _kPawnFa = <String>['کلاسیک', 'پیاده', 'شاه', 'وزیر', 'فیل', 'رخ', 'گوی', 'ستون تخت‌جمشید'];
const List<String> _kPawnEn = <String>['Classic', 'Pawn', 'King', 'Queen', 'Bishop', 'Rook', 'Orb', 'Persepolis column'];
const List<double> _kPawnScale = <double>[1.0, 1.15, 0.8, 0.82, 0.8, 0.88, 1.0, 0.92];

const List<List<double>> _kProfPawn = <List<double>>[
  <double>[0, 0.5], <double>[0.07, 0.5], <double>[0.13, 0.4], <double>[0.3, 0.2], <double>[0.5, 0.15], <double>[0.58, 0.3], <double>[0.68, 0.3], <double>[0.74, 0.15],
];
const List<List<double>> _kProfKing = <List<double>>[
  <double>[0, 0.5], <double>[0.08, 0.5], <double>[0.16, 0.4], <double>[0.5, 0.24], <double>[0.88, 0.2], <double>[0.98, 0.34], <double>[1.08, 0.34], <double>[1.15, 0.22], <double>[1.3, 0.32],
];
const List<List<double>> _kProfQueen = <List<double>>[
  <double>[0, 0.5], <double>[0.08, 0.5], <double>[0.16, 0.4], <double>[0.5, 0.22], <double>[0.85, 0.2], <double>[0.95, 0.34], <double>[1.05, 0.34], <double>[1.12, 0.24], <double>[1.3, 0.4],
];
const List<List<double>> _kProfBishop = <List<double>>[
  <double>[0, 0.5], <double>[0.08, 0.5], <double>[0.16, 0.38], <double>[0.5, 0.2], <double>[0.78, 0.18], <double>[0.86, 0.3], <double>[0.94, 0.3], <double>[1.0, 0.2], <double>[1.15, 0.32], <double>[1.38, 0.28], <double>[1.56, 0.1],
];
const List<List<double>> _kProfRook = <List<double>>[
  <double>[0, 0.5], <double>[0.08, 0.5], <double>[0.16, 0.4], <double>[0.35, 0.34], <double>[0.9, 0.3], <double>[0.98, 0.44], <double>[1.18, 0.44],
];

const List<List<double>> _kProfPersep = <List<double>>[
  <double>[0, 0.48], <double>[0.07, 0.48], <double>[0.11, 0.37], <double>[0.19, 0.36], <double>[0.23, 0.26], <double>[0.74, 0.21], <double>[0.8, 0.27], <double>[0.87, 0.34], <double>[0.99, 0.36], <double>[1.05, 0.24], <double>[1.15, 0.2],
];

/// شمارهٔ شکل مهره (روی گوشی ذخیره می‌شود و هر دو صفحهٔ منچ ستاره‌ای از آن می‌خوانند)
final ValueNotifier<int> _starPawn = ValueNotifier<int>(0);
bool _starPawnLoaded = false;

Future<void> _starPawnLoad() async {
  if (_starPawnLoaded) return;
  await SkinStore.load();
  _starPawn.value = SkinStore.idx('star_pawn', _kPawnCount);
  _starPawnLoaded = true;
}

double _bwClassic(double z) => 0.17 + 0.30 * exp(-pow(z / 0.55, 2).toDouble());

double _profW(List<List<double>> prof, double z) {
  for (var i = 1; i < prof.length; i++) {
    if (z <= prof[i][0]) {
      final z0 = prof[i - 1][0];
      final z1 = prof[i][0];
      final t = z1 <= z0 ? 1.0 : ((z - z0) / (z1 - z0)).clamp(0.0, 1.0);
      return prof[i - 1][1] + (prof[i][1] - prof[i - 1][1]) * t;
    }
  }
  return prof.last[1];
}

void _ball(Canvas canvas, Offset c, double r, Color col) {
  if (r <= 0.3) return;
  final rect = Rect.fromCircle(center: c, radius: r);
  canvas.drawCircle(
    c,
    r,
    Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.35, -0.4),
        radius: 0.95,
        colors: <Color>[_smix(col, Colors.white, 0.75), col, _smix(col, Colors.black, 0.5)],
        stops: const <double>[0, 0.5, 1],
      ).createShader(rect),
  );
  canvas.drawCircle(c + Offset(-r * 0.35, -r * 0.38), r * 0.14, Paint()..color = const Color(0x99ffffff));
}

/// بدنهٔ دوّار (مثل مهره‌های شطرنج): پروفایل (ارتفاع، نیم‌عرض)
void _lathe(Canvas canvas, List<List<double>> prof, Color c, Offset Function(double) zp, double u) {
  final zs = <double>{for (final p in prof) p[0]};
  final zMax = prof.last[0];
  for (var j = 1; j < 16; j++) {
    zs.add(zMax * j / 16);
  }
  final list = zs.toList()..sort();
  final left = <Offset>[];
  final right = <Offset>[];
  for (final z in list) {
    final w = _profW(prof, z) * u;
    final p = zp(z);
    left.add(Offset(p.dx - w, p.dy));
    right.add(Offset(p.dx + w, p.dy));
  }
  final body = Path()..moveTo(left.first.dx, left.first.dy);
  for (final o in left.skip(1)) {
    body.lineTo(o.dx, o.dy);
  }
  for (final o in right.reversed) {
    body.lineTo(o.dx, o.dy);
  }
  body.close();
  canvas.drawPath(
    body,
    Paint()
      ..shader = LinearGradient(
        colors: <Color>[_smix(c, Colors.white, 0.5), c, _smix(c, Colors.black, 0.45)],
        stops: const <double>[0, 0.45, 1],
      ).createShader(body.getBounds()),
  );
}

void _cap(Canvas canvas, List<List<double>> prof, Color c, Offset Function(double) zp, double u, double sq) {
  final z = prof.last[0];
  final tw = _profW(prof, z) * u;
  canvas.drawOval(Rect.fromCenter(center: zp(z), width: tw * 2, height: max(1.0, tw * 2 * sq)), Paint()..color = _smix(c, Colors.white, 0.3));
}

void _bar(Canvas canvas, Rect r, Color c) {
  canvas.drawRect(r, Paint()..color = _smix(c, Colors.white, 0.2));
  canvas.drawRect(
    r,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = _smix(c, Colors.black, 0.5),
  );
}

/// رسم یک مهره در فضای صفحه. zpt: نقطهٔ صفحه برای ارتفاع z، sc: اندازهٔ واحد، sq: فشردگی بیضی (دید از بالا = ۱)
void _paintPawnShape(Canvas canvas, int style, Color c, Offset Function(double z) zpt, double sc, double sq, double hs) {
  final st = (style < 0 || style >= _kPawnCount) ? 0 : style;
  final ps = _kPawnScale[st];
  final u = sc * hs * ps;
  Offset zp(double z) => zpt(z * ps);
  final foot = zpt(0);

  // پایه
  final w0 = st == 0 ? 0.47 : (st == 6 ? 0.38 : 0.5);
  final rx = w0 * u;
  canvas.drawOval(Rect.fromCenter(center: foot, width: rx * 2, height: max(1.0, rx * 2 * sq)), Paint()..color = _smix(c, Colors.black, 0.4));

  switch (st) {
    case 0:
      {
        final left = <Offset>[];
        final right = <Offset>[];
        for (var j = 0; j <= 12; j++) {
          final z = 0.95 * j / 12;
          final cz = zpt(z);
          final w = _bwClassic(z) * hs * sc;
          left.add(Offset(cz.dx - w, cz.dy));
          right.add(Offset(cz.dx + w, cz.dy));
        }
        final body = Path()..moveTo(left.first.dx, left.first.dy);
        for (final o in left.skip(1)) {
          body.lineTo(o.dx, o.dy);
        }
        for (final o in right.reversed) {
          body.lineTo(o.dx, o.dy);
        }
        body.close();
        canvas.drawPath(
          body,
          Paint()
            ..shader = LinearGradient(
              colors: <Color>[_smix(c, Colors.white, 0.5), c, _smix(c, Colors.black, 0.45)],
              stops: const <double>[0, 0.45, 1],
            ).createShader(body.getBounds()),
        );
        final collarC = zpt(0.95);
        final cw = 0.62 * hs * sc;
        canvas.drawOval(Rect.fromCenter(center: collarC, width: cw, height: max(1.0, cw * sq)), Paint()..color = _smix(c, Colors.white, 0.18));
        _ball(canvas, zpt(1.2), 0.34 * hs * sc, c);
        break;
      }
    case 1:
      _lathe(canvas, _kProfPawn, c, zp, u);
      _ball(canvas, zp(0.98), 0.3 * u, c);
      break;
    case 2:
      _lathe(canvas, _kProfKing, c, zp, u);
      _cap(canvas, _kProfKing, c, zp, u, sq);
      _bar(canvas, Rect.fromLTRB(zp(1.55).dx - 0.07 * u, zp(1.76).dy, zp(1.55).dx + 0.07 * u, zp(1.34).dy), c);
      _bar(canvas, Rect.fromLTRB(zp(1.56).dx - 0.22 * u, zp(1.62).dy, zp(1.56).dx + 0.22 * u, zp(1.52).dy), c);
      break;
    case 3:
      _lathe(canvas, _kProfQueen, c, zp, u);
      _cap(canvas, _kProfQueen, c, zp, u, sq);
      for (var k = -2; k <= 2; k++) {
        final p = zp(1.38 + (k.abs() == 1 ? 0.05 : (k == 0 ? 0.1 : 0.0)));
        _ball(canvas, Offset(p.dx + k * 0.17 * u, p.dy), 0.09 * u, c);
      }
      break;
    case 4:
      _lathe(canvas, _kProfBishop, c, zp, u);
      _ball(canvas, zp(1.66), 0.1 * u, c);
      canvas.drawLine(
        Offset(zp(1.28).dx + 0.12 * u, zp(1.28).dy),
        Offset(zp(1.48).dx - 0.02 * u, zp(1.48).dy),
        Paint()
          ..color = _smix(c, Colors.black, 0.6)
          ..strokeWidth = max(1.0, 0.07 * u)
          ..strokeCap = StrokeCap.round,
      );
      break;
    case 5:
      _lathe(canvas, _kProfRook, c, zp, u);
      _cap(canvas, _kProfRook, c, zp, u, sq);
      for (var k = -1; k <= 1; k++) {
        final x = zp(1.18).dx + k * 0.3 * u;
        _bar(canvas, Rect.fromLTRB(x - 0.1 * u, zp(1.4).dy, x + 0.1 * u, zp(1.18).dy), c);
      }
      break;
    case 7:
      {
        // ستون تخت‌جمشید: پایه، تنهٔ شیاردار، سرستون با دو پیچک و گوی طلایی
        const gold = Color(0xffe6b85c);
        _lathe(canvas, _kProfPersep, c, zp, u);
        final fl = Paint()
          ..color = const Color(0x55000000)
          ..strokeWidth = max(0.8, 0.028 * u)
          ..strokeCap = StrokeCap.round;
        for (var k = -2; k <= 2; k++) {
          final a = zp(0.26);
          final b = zp(0.74);
          canvas.drawLine(Offset(a.dx + k * 0.065 * u, a.dy), Offset(b.dx + k * 0.05 * u, b.dy), fl);
        }
        for (final z in const <double>[0.21, 0.8, 1.02]) {
          final p = zp(z);
          final w = _profW(_kProfPersep, z) * u;
          canvas.drawOval(
            Rect.fromCenter(center: p, width: w * 2, height: max(1.0, w * 2 * sq)),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = max(1.0, 0.05 * u)
              ..color = gold,
          );
        }
        final vp = zp(1.06);
        for (final sd in const <double>[-1, 1]) {
          final vc = Offset(vp.dx + sd * 0.3 * u, vp.dy);
          canvas.drawCircle(vc, 0.15 * u, Paint()..color = _smix(c, Colors.black, 0.25));
          canvas.drawCircle(
            vc,
            0.15 * u,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = max(1.0, 0.045 * u)
              ..color = gold,
          );
          canvas.drawCircle(vc, 0.05 * u, Paint()..color = gold);
        }
        _ball(canvas, zp(1.34), 0.17 * u, gold);
        break;
      }
    default:
      _ball(canvas, zp(0.46), 0.46 * u, c);
  }
}

class _PawnPreviewPainter extends CustomPainter {
  _PawnPreviewPainter(this.style, this.color);
  final int style;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final sc = size.height / 2.1;
    final base = Offset(size.width / 2, size.height * 0.9);
    _paintPawnShape(canvas, style, color, (z) => Offset(base.dx, base.dy - z * sc * 0.92), sc, 0.38, 1.0);
  }

  @override
  bool shouldRepaint(covariant _PawnPreviewPainter old) => old.style != style || old.color != color;
}

/// تنظیمات منچ ستاره‌ای: نما، شکل مهره‌ها، صدا، تاس، چت و راهنما
Future<void> _showStarSettings(
  BuildContext context, {
  required bool view3d,
  required void Function(bool v) onView,
  VoidCallback? onChat,
}) async {
  await _starPawnLoad();
  if (!context.mounted) return;
  var v3 = view3d;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: gPanel,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (sheetCtx) => Directionality(
      textDirection: gDir,
      child: StatefulBuilder(
        builder: (ctx, setS) {
          Widget label(String t) => Padding(
                padding: const EdgeInsets.fromLTRB(2, 14, 2, 8),
                child: Text(t, style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 15)),
              );
          Widget action(IconData ic, String t, VoidCallback f) => ListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                leading: Icon(ic, color: gGold),
                title: Text(t, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                trailing: const Icon(Icons.chevron_left_rounded, color: gMuted),
                onTap: f,
              );
          Widget viewChip(String t, bool is3) => ChoiceChip(
                label: Text(t, style: TextStyle(color: v3 == is3 ? gBg : Colors.white, fontWeight: FontWeight.w900)),
                selected: v3 == is3,
                selectedColor: gGold,
                backgroundColor: gBg,
                side: const BorderSide(color: gLine),
                onSelected: (_) {
                  v3 = is3;
                  onView(is3);
                  setS(() {});
                },
              );
          return ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.9),
            child: SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(child: Text(GameT.fa ? 'تنظیمات منچ' : 'Ludo settings', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17))),
                    const _WalletMarketBar(),
                    const _LudoMyPrefs(),
                    label(GameT.fa ? 'نمای صفحه' : 'Board view'),
                    Row(
                      children: [
                        viewChip(GameT.fa ? '۳ بعدی' : '3D', true),
                        const SizedBox(width: 8),
                        viewChip(GameT.fa ? '۲ بعدی' : '2D', false),
                      ],
                    ),
                    label(GameT.fa ? 'شکل مهره‌ها' : 'Pawn style'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        for (var i = 0; i < _kPawnCount; i++)
                          GestureDetector(
                            onTap: () {
                              _starPawn.value = i;
                              SkinStore.set('star_pawn', i);
                              setS(() {});
                            },
                            child: Container(
                              width: 76,
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              decoration: BoxDecoration(
                                color: gBg,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: _starPawn.value == i ? gTeal : gLine, width: _starPawn.value == i ? 2.2 : 1),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SizedBox(width: 54, height: 64, child: CustomPaint(painter: _PawnPreviewPainter(i, _sColors[0]))),
                                  const SizedBox(height: 4),
                                  Text(GameT.fa ? _kPawnFa[i] : _kPawnEn[i], style: TextStyle(color: _starPawn.value == i ? gTeal : Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5)),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    action(Icons.volume_up_rounded, GameT.fa ? 'صدا و لرزش' : 'Sound & vibration', () => showGameSoundSheet(ctx)),
                    action(Icons.palette_rounded, GameT.fa ? 'انتخاب تاس' : 'Choose dice', () => showDicePicker(ctx)),
                    if (onChat != null)
                      action(Icons.chat_bubble_rounded, GameT.fa ? 'چت با حریف' : 'Chat', () {
                        Navigator.of(sheetCtx).pop();
                        onChat();
                      }),
                    label(GameT.fa ? 'راهنمای بازی' : 'How to play'),
                    Text(_dt('star_rule'), style: const TextStyle(color: gMuted, fontSize: 12.5, height: 1.8)),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}

Widget _starChips({
  required List<int> seats,
  required List<String> names,
  required List<int> home,
  required int turn,
  required bool over,
  int meIndex = 0,
}) {
  final per = (seats.length == 2 || seats.length == 4) ? 2 : 3;
  final rows = <Widget>[];
  for (var s = 0; s < seats.length; s += per) {
    final row = <Widget>[];
    for (var k = s; k < s + per; k++) {
      if (row.isNotEmpty) row.add(const SizedBox(width: 8));
      row.add(k < seats.length ? _diceChip(names[k], _sColors[seats[k]], '${home[k]}/4', !over && turn == k, isMe: k == meIndex) : const Expanded(child: SizedBox()));
    }
    if (rows.isNotEmpty) rows.add(const SizedBox(height: 8));
    rows.add(Row(children: row));
  }
  return Column(children: rows);
}

/// صفحهٔ بازی منچ ستاره‌ای ۳ بعدی (رایگان): ۲ تا ۶ بازیکن
class StarLudoPage extends StatefulWidget {
  const StarLudoPage({super.key, required this.mode, this.level = BotLevel.normal, this.players = 2});
  final DiceMode mode;
  final BotLevel level;
  final int players;

  @override
  State<StarLudoPage> createState() => _StarLudoPageState();
}

class _StarLudoPageState extends State<StarLudoPage> {
  final GameWallet _w = GameWallet.instance;
  final Random _rnd = Random();
  late final List<int> seats = _starSeats(widget.players);
  late final List<List<int>> toks = <List<int>>[for (var i = 0; i < seats.length; i++) <int>[0, 0, 0, 0]];
  int turn = 0;
  int die = 1;
  bool rolling = false;
  bool busy = false;
  bool awaiting = false;
  int pendingRoll = 0;
  List<int> movable = <int>[];
  int yardTries = 0;
  int winner = -1;
  String msg = '';
  int gained = 0;
  bool resultReady = false;
  bool view3d = true;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    LudoPrefs.load();
    LudoTalk.reset();
    _lookLoad().then((_) {
      if (mounted) setState(() {});
    });
  }

  bool get isBot => widget.mode == DiceMode.bot;
  bool get finished => winner >= 0;
  bool isBotSeat(int pl) => isBot && pl != 0;
  bool get humanTurn => !finished && !isBotSeat(turn);

  List<String> get names {
    final n = seats.length;
    if (isBot) {
      return <String>[LudoPrefs.display(GameT.t('you')), for (final b in _bots) _botLabel(b)];
    }
    return <String>[for (var k = 1; k <= n; k++) _dt('player_n', <String, String>{'n': '$k'})];
  }

  late final List<List<String>> _bots = isBot ? _pickBots(seats.length - 1, Random()) : <List<String>>[];

  int _home(int pl) => toks[pl].where((p) => p == _sFin).length;

  void _restart() {
    _gen++;
    LudoTalk.reset();
    setState(() {
      for (final row in toks) {
        for (var i = 0; i < 4; i++) {
          row[i] = 0;
        }
      }
      turn = 0;
      die = 1;
      rolling = false;
      busy = false;
      awaiting = false;
      pendingRoll = 0;
      movable = <int>[];
      yardTries = 0;
      winner = -1;
      msg = '';
      gained = 0;
      resultReady = false;
    });
  }

  Future<void> _roll() async {
    if (busy || awaiting || finished) return;
    final gen = _gen;
    setState(() {
      busy = true;
      rolling = true;
      msg = '';
    });
    for (var i = 0; i < LudoPrefs.spinFrames; i++) {
      await Future<void>.delayed(Duration(milliseconds: LudoPrefs.ms(70)));
      if (!mounted || gen != _gen) return;
      setState(() => die = _rnd.nextInt(6) + 1);
    }
    final r = _rnd.nextInt(6) + 1;
    GameFx.roll();
    setState(() {
      die = r;
      rolling = false;
    });
    await Future<void>.delayed(Duration(milliseconds: LudoPrefs.ms(300)));
    if (!mounted || gen != _gen) return;
    await _afterRoll(r, gen);
  }

  Future<void> _afterRoll(int r, int gen) async {
    final opts = _Star.legal(toks, turn, r);
    if (opts.isEmpty) {
      final allYard = toks[turn].every((p) => p == 0);
      final again = allYard && yardTries < 2;
      setState(() => msg = allYard ? _dt('need_six') : _dt('no_move'));
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (!mounted || gen != _gen) return;
      setState(() {
        if (again) {
          yardTries++;
        } else {
          yardTries = 0;
          turn = (turn + 1) % seats.length;
        }
        busy = false;
        msg = '';
      });
      _maybeBot(gen);
      return;
    }
    if (isBotSeat(turn)) {
      await Future<void>.delayed(Duration(milliseconds: LudoAdv.think(500, _rnd)));
      if (!mounted || gen != _gen) return;
      final i = _Star.botPick(toks, seats, turn, r, widget.level, _rnd);
      await _doMove(i, r, gen);
      return;
    }
    if (opts.length == 1 && !LudoPrefs.manual.value) {
      await Future<void>.delayed(const Duration(milliseconds: 350));
      if (!mounted || gen != _gen) return;
      await _doMove(opts.first, r, gen);
      return;
    }
    setState(() {
      awaiting = true;
      pendingRoll = r;
      movable = opts;
      msg = _dt('pick');
    });
  }

  void _onTokenTap(int pl, int i) {
    if (!awaiting || pl != turn || !movable.contains(i) || finished) return;
    final r = pendingRoll;
    final gen = _gen;
    setState(() {
      awaiting = false;
      movable = <int>[];
      msg = '';
    });
    _doMove(i, r, gen);
  }

  /// ربات‌ها بر پایهٔ نتیجهٔ حرکت پیام می‌دهند (زدن، خوردن، شش، رسیدن به مرکز)
  void _botReact(int who, List<List<int>> before, int r, int cap) {
    if (!isBot) return;
    LudoTalk.afterMove(
      who: who,
      roll: r,
      cap: cap,
      fin: _sFin,
      before: before,
      after: toks,
      n: seats.length,
      isBot: isBotSeat,
      nameOf: (pl) => LudoTalk.tag(_bots[pl - 1]),
    );
  }

  Future<void> _doMove(int i, int r, int gen) async {
    final who = turn;
    var cap = 0;
    final before = LudoTalk.copy(toks);
    final steps = toks[who][i] == 0 ? 1 : r;
    setState(() {
      cap = _Star.move(toks, seats, who, i, r);
      msg = cap > 0 ? _dt('captured') : '';
    });
    if (cap > 0) {
      GameFx.hit();
    } else {
      GameFx.move();
    }
    _botReact(who, before, r, cap);
    await Future<void>.delayed(Duration(milliseconds: 450 + steps * 140 + (cap > 0 ? 450 : 0)));
    if (!mounted || gen != _gen) return;
    if (_home(who) == 4) {
      GameFx.win();
      setState(() {
        winner = who;
        busy = false;
      });
      _finish();
      return;
    }
    final extra = r == 6 || cap > 0 || toks[who][i] == _sFin;
    setState(() {
      if (!extra) turn = (turn + 1) % seats.length;
      yardTries = 0;
      busy = false;
      if (extra) msg = _dt('extra');
    });
    _maybeBot(gen);
  }

  void _maybeBot(int gen) {
    if (!isBotSeat(turn) || finished) return;
    Future<void>.delayed(Duration(milliseconds: LudoAdv.think(800, _rnd)), () {
      if (!mounted || gen != _gen || finished || !isBotSeat(turn) || busy || awaiting) return;
      _roll();
    });
  }

  Future<void> _finish() async {
    final String result;
    final String level;
    if (isBot) {
      result = winner == 0 ? 'win' : 'loss';
      level = widget.level.name;
    } else {
      result = 'win';
      level = 'local';
    }
    if (isBot) {
      LudoTalk.afterGame(winner: winner, n: seats.length, isBot: isBotSeat, nameOf: (pl) => LudoTalk.tag(_bots[pl - 1]));
    }
    final g = await _w.reportOffline(result, level, game: 'ludo');
    if (!mounted) return;
    setState(() {
      gained = g;
      resultReady = true;
    });
  }

  String _statusText() {
    final n = names;
    if (finished) {
      if (isBot) return winner == 0 ? GameT.t('you_win') : GameT.t('you_lose');
      return GameT.t('wins', <String, String>{'n': n[winner]});
    }
    if (isBot && turn == 0) return GameT.t('your_turn');
    if (isBot && seats.length == 2) return GameT.t('opp_turn');
    return GameT.t('turn_of', <String, String>{'n': n[turn]});
  }

  void _openChat() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: gPanel,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (c) => Directionality(
        textDirection: gDir,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(12, 4, 12, 12 + MediaQuery.of(c).viewInsets.bottom),
            child: BotChatBox(botName: GameT.t('robot'), useLudoLog: true),
          ),
        ),
      ),
    );
  }

  void _openSettings() {
    _showStarSettings(
      context,
      view3d: view3d,
      onView: (v) => setState(() => view3d = v),
      onChat: isBot ? _openChat : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final n = names;
    return _LudoExitGuard(
      active: !finished,
      multi: seats.length > 2,
      child: Directionality(
      textDirection: gDir,
      child: Scaffold(
        backgroundColor: gBg,
        appBar: AppBar(
          backgroundColor: gBg,
          elevation: 0,
          centerTitle: true,
          iconTheme: const IconThemeData(color: gGold),
          title: Text(_dt('star_title'), style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 16)),
          actions: [
            IconButton(
              tooltip: GameT.fa ? 'تنظیمات' : 'Settings',
              onPressed: _openSettings,
              icon: const Icon(Icons.settings_rounded, color: gGold),
            ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 2, 6, 8),
                child: Column(
                  children: [
                    _starChips(seats: seats, names: n, home: <int>[for (var k = 0; k < seats.length; k++) _home(k)], turn: turn, over: finished),
                    const SizedBox(height: 6),
                    Text(_statusText(), style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 16)),
                    SizedBox(
                      height: 20,
                      child: Text(msg, style: const TextStyle(color: gSky, fontSize: 12.5, fontWeight: FontWeight.w700)),
                    ),
                    const SizedBox(height: 30, child: LudoBubbleLine()),
                    Expanded(
                      child: TweenAnimationBuilder<double>(
                        tween: Tween<double>(begin: 0.55, end: view3d ? 0.55 : 0.0),
                        duration: const Duration(milliseconds: 600),
                        curve: Curves.easeInOut,
                        builder: (ctx2, tilt, _) => _StarBoard(
                          seats: seats,
                          toks: toks,
                          turn: turn,
                          movable: awaiting ? movable : const <int>[],
                          onTap: _onTokenTap,
                          tilt: tilt,
                          roll: awaiting ? pendingRoll : 0,
                          die: die,
                          rolling: rolling,
                          canRoll: humanTurn && !busy && !awaiting,
                          onRoll: _roll,
                        ),
                      ),
                    ),
                    if (finished && resultReady)
                      _diceResultCard(
                        title: _statusText(),
                        gained: gained,
                        onAgain: _restart,
                        onBack: () => Navigator.of(context).pop(),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
    );
  }
}
