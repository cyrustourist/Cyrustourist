import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../groups/group_ui.dart';
import 'game_texts.dart';

/// کارت افقی «نمایش روی تلویزیون»: تنظیمات Cast / Smart View / Screen Mirroring گوشی را باز می‌کند.
class TvCastCard extends StatelessWidget {
  const TvCastCard({super.key});

  static const MethodChannel _sys = MethodChannel('cyrus/system');

  Future<void> _open(BuildContext context) async {
    String? r;
    try {
      r = await _sys.invokeMethod<String>('openCastSettings');
    } catch (_) {
      r = null;
    }
    if (!context.mounted) return;
    if (r != 'cast') {
      gToast(
        context,
        GameT.fa
            ? 'اگر صفحهٔ اتصال باز نشد، از پردهٔ بالای گوشی گزینهٔ Cast / Smart View / Screen Cast را بزنید.'
            : 'If the screen did not open, use Cast / Smart View / Screen Cast from the quick settings panel.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: gPanel,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => _open(context),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: gGold, width: 1.5),
          ),
          child: Row(
            children: [
              const SizedBox(width: 92, height: 70, child: CustomPaint(painter: TvCastIconPainter())),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      GameT.fa ? 'نمایش روی تلویزیون' : 'Show on TV',
                      style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 16),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      GameT.fa ? 'میرور / کست به تلویزیون‌های سازگار، با وای‌فای' : 'Mirror / Cast to compatible TVs over Wi-Fi',
                      style: const TextStyle(color: gMuted, fontSize: 12, height: 1.5),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_left_rounded, color: gGold),
            ],
          ),
        ),
      ),
    );
  }
}

/// آیکون تلویزیون سه‌بعدی با امواج Cast (کاملاً نقاشی‌شده، بدون فایل تصویر).
class TvCastIconPainter extends CustomPainter {
  const TvCastIconPainter();

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final body = Rect.fromLTWH(4, 4, w - 18, h - 24);
    final rr = RRect.fromRectAndRadius(body, const Radius.circular(9));

    // سایهٔ زیر تلویزیون
    canvas.drawOval(
      Rect.fromLTWH(10, h - 9, w - 26, 8),
      Paint()..color = Colors.black.withValues(alpha: .45)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );

    // پایه
    final stand = Path()
      ..moveTo(body.center.dx - 11, body.bottom + 5)
      ..lineTo(body.center.dx + 11, body.bottom + 5)
      ..lineTo(body.center.dx + 16, h - 6)
      ..lineTo(body.center.dx - 16, h - 6)
      ..close();
    canvas.drawPath(
      stand,
      Paint()..shader = const LinearGradient(colors: [Color(0xff8a97a3), Color(0xff3b4650)]).createShader(Rect.fromLTWH(body.center.dx - 16, body.bottom, 32, 16)),
    );

    // عمق (اکسترود) به سمت پایین-راست
    for (var i = 8; i >= 1; i--) {
      canvas.drawRRect(
        rr.shift(Offset(i * 0.9, i * 0.9)),
        Paint()..color = Color.lerp(const Color(0xff0c1822), const Color(0xff2a3d4d), i / 8)!,
      );
    }

    // بدنهٔ جلو
    canvas.drawRRect(
      rr,
      Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xff6f8294), Color(0xff1d2c39)]).createShader(body),
    );

    // صفحهٔ نمایش
    final scr = body.deflate(5);
    final srr = RRect.fromRectAndRadius(scr, const Radius.circular(5));
    canvas.drawRRect(
      srr,
      Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xff2fd6c0), Color(0xff1565c0), Color(0xff0a2a5e)]).createShader(scr),
    );

    // براقی صفحه
    canvas.save();
    canvas.clipRRect(srr);
    final gloss = Path()
      ..moveTo(scr.left, scr.top)
      ..lineTo(scr.left + scr.width * .62, scr.top)
      ..lineTo(scr.left, scr.top + scr.height * .72)
      ..close();
    canvas.drawPath(gloss, Paint()..color = Colors.white.withValues(alpha: .20));
    canvas.restore();

    // نماد Cast: نقطه و سه موج در گوشهٔ پایین-چپ صفحه
    final o = Offset(scr.left + 7, scr.bottom - 7);
    final glow = Paint()..color = gGold.withValues(alpha: .5)..style = PaintingStyle.stroke..strokeWidth = 5..strokeCap = StrokeCap.round..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    final line = Paint()..color = gGold..style = PaintingStyle.stroke..strokeWidth = 2.6..strokeCap = StrokeCap.round;
    for (final r in [10.0, 18.0, 26.0]) {
      final arc = Rect.fromCircle(center: o, radius: r);
      canvas.drawArc(arc, -1.5708, 1.5708, false, glow);
      canvas.drawArc(arc, -1.5708, 1.5708, false, line);
    }
    canvas.drawCircle(o, 3, Paint()..color = gGold);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
