import 'dart:math' as math;
import 'package:flutter/material.dart';

/// آیکون‌های کارت «ترافیک سایروس» (تصویر خودروی اسپرت آبی در شهر شب، assets/images/games/)
/// و «موتورسواری سایروس» (موتور اسپرت نارنجی نقاشی‌شده با کد)؛ جایگزین ایموجی 🚗 و 🏍️.
class TrafficCarIcon extends StatelessWidget {
  const TrafficCarIcon({super.key, this.width = 128, this.height, this.zoom = 1});
  final double width;

  /// اگر داده شود، به‌جای نسبت ثابت، همین ارتفاع را می‌گیرد.
  final double? height;

  /// بزرگ‌نمایی خودِ ماشین داخل قاب (برای دیده‌شدن بهتر در کارت کوچک).
  final double zoom;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height ?? width * .625,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        boxShadow: const <BoxShadow>[BoxShadow(color: Color(0x66000000), blurRadius: 8, offset: Offset(0, 3))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Transform.scale(
          scale: zoom,
          alignment: const Alignment(0, .45),
          child: Image.asset(
            'assets/images/games/traffic_car.jpg',
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
            cacheWidth: 768,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, __, ___) => const Center(child: Text('🚗', style: TextStyle(fontSize: 38))),
          ),
        ),
      ),
    );
  }
}

class MotoBikeIcon extends StatelessWidget {
  const MotoBikeIcon({super.key, this.width = 150});
  final double width;

  @override
  Widget build(BuildContext context) {
    return SizedBox(width: width, height: width * .6, child: const CustomPaint(painter: _BikePainter()));
  }
}

Paint _grad(Path p, List<Color> c, {List<double>? stops}) =>
    Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: c, stops: stops).createShader(p.getBounds());

void _bikeWheel(Canvas canvas, double x, double y) {
  final Offset o = Offset(x, y);
  canvas.drawCircle(o, 11.5, Paint()..style = PaintingStyle.stroke..strokeWidth = 4..color = const Color(0xFF111111));
  canvas.drawCircle(o, 9, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.3..color = const Color(0xFFCFD6DE));
  final Paint sp = Paint()..style = PaintingStyle.stroke..strokeWidth = .7..color = const Color(0xFF8A94A0);
  for (int i = 0; i < 4; i++) {
    final double a = i * 0.7853981634;
    final Offset d = Offset(9 * math.cos(a), 9 * math.sin(a));
    canvas.drawLine(o - d, o + d, sp);
  }
  canvas.drawCircle(o, 2, Paint()..color = const Color(0xFF9AA4B0));
}

class _BikePainter extends CustomPainter {
  const _BikePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final double k = size.width / 100;
    canvas.scale(k, k);
    canvas.drawOval(Rect.fromCenter(center: const Offset(50, 55.5), width: 84, height: 5.6), Paint()..color = const Color(0x59000000));
    _bikeWheel(canvas, 22, 44);
    _bikeWheel(canvas, 79, 44);
    final Paint fork = Paint()..style = PaintingStyle.stroke..strokeCap = StrokeCap.round..strokeWidth = 2.6..color = const Color(0xFFD5DBE3);
    canvas.drawLine(const Offset(79, 44), const Offset(70, 25), fork);
    canvas.drawLine(const Offset(22, 44), const Offset(44, 40), fork..color = const Color(0xFF8A94A0));
    canvas.drawPath(_bkExh(), Paint()..color = const Color(0xFFC8D0DA));
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(39, 33, 17, 11), const Radius.circular(3)), Paint()..color = const Color(0xFF2A3340));
    canvas.drawRect(const Rect.fromLTWH(42, 36, 11, 2.2), Paint()..color = const Color(0xFF4A5666));
    canvas.drawPath(_bkTail(), Paint()..color = const Color(0xFF161B24));
    const List<Color> orange = <Color>[Color(0xFFFFD23F), Color(0xFFFF8A00), Color(0xFFB34700)];
    final Path tank = _bkTank();
    canvas.drawPath(tank, _grad(tank, orange, stops: const <double>[0, .6, 1]));
    final Path fair = _bkFair();
    canvas.drawPath(fair, _grad(fair, orange, stops: const <double>[0, .6, 1]));
    canvas.drawPath(_bkShield(), Paint()..color = const Color(0xE69FDCFF));
    canvas.drawLine(const Offset(60, 24), const Offset(67, 21.5), Paint()..strokeWidth = 2..strokeCap = StrokeCap.round..color = const Color(0xFF222222));
    canvas.drawCircle(const Offset(76, 31.5), 2, Paint()..color = const Color(0xFFFFF6C8));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

Path _bkExh(){final Path p=Path();p.moveTo(34,41);p.lineTo(12,38.5);p.lineTo(12,36.6);p.lineTo(35,38.4);p.close();return p;}
Path _bkTail(){final Path p=Path();p.moveTo(14,31);p.cubicTo(22,27,32,27,41,29.5);p.lineTo(39,35);p.lineTo(13,35.5);p.close();return p;}
Path _bkTank(){final Path p=Path();p.moveTo(38,31);p.cubicTo(42,24.5,52,23.2,62,26);p.lineTo(57,34);p.lineTo(40,35);p.close();return p;}
Path _bkFair(){final Path p=Path();p.moveTo(60,26.5);p.cubicTo(66,24.2,73,27,78,34);p.lineTo(72,35.5);p.lineTo(58,34);p.close();return p;}
Path _bkShield(){final Path p=Path();p.moveTo(64,26);p.cubicTo(66,22,70,20.5,74,22.5);p.lineTo(73,27);p.close();return p;}

/// آیکون کارت «دنیای کوچولوی من»: پرتره‌ی گرد نوزاد بازی با حلقه‌ی رنگی، درخشش و ستاره
/// (assets/images/games/little_world_baby.jpg) به‌جای ایموجی 👶.
class LittleWorldIcon extends StatelessWidget {
  const LittleWorldIcon({super.key, this.size = 92});
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size + 12,
      height: size + 6,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: <Widget>[
          Container(
            width: size,
            height: size,
            padding: const EdgeInsets.all(3.5),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[Color(0xFFFFD6F0), Color(0xFFB074FF), Color(0xFFFFC83D)],
              ),
              boxShadow: <BoxShadow>[
                BoxShadow(color: Color(0x88B074FF), blurRadius: 16, spreadRadius: 1),
                BoxShadow(color: Color(0x66000000), blurRadius: 8, offset: Offset(0, 4)),
              ],
            ),
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
              child: ClipOval(
                child: Image.asset(
                  'assets/images/games/little_world_baby.jpg',
                  fit: BoxFit.cover,
                  width: double.infinity,
                  height: double.infinity,
                  cacheWidth: 360,
                  filterQuality: FilterQuality.medium,
                  errorBuilder: (_, __, ___) => const Center(child: Text('👶', style: TextStyle(fontSize: 40))),
                ),
              ),
            ),
          ),
          const Positioned(top: -2, right: 0, child: Text('✨', style: TextStyle(fontSize: 20))),
          const Positioned(bottom: 0, left: 2, child: Text('💗', style: TextStyle(fontSize: 18))),
        ],
      ),
    );
  }
}
