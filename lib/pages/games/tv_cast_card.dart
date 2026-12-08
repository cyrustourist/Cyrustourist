import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/tv_discovery_service.dart';
import '../groups/group_ui.dart';
import 'game_texts.dart';

/// کارت افقی «نمایش روی تلویزیون»: تنظیمات Cast / Smart View / Screen Mirroring گوشی را باز می‌کند.
class TvCastCard extends StatelessWidget {
  const TvCastCard({super.key});

  static const MethodChannel _sys = MethodChannel('cyrus/system');

  Future<void> _open(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: gPanel,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => const _TvSearchSheet(),
    );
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
                      GameT.fa ? 'جستجوی تلویزیون‌ها: Cast، میرکست، DLNA، AirPlay، سامسونگ، ال‌جی و ...' : 'Search TVs: Cast, Miracast, DLNA, AirPlay, Samsung, LG and more',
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


/// برگهٔ جستجوی تلویزیون: دستگاه‌های پیداشده را نشان می‌دهد و اتصال را از طریق صفحهٔ Cast سیستم انجام می‌دهد.
class _TvSearchSheet extends StatefulWidget {
  const _TvSearchSheet();

  @override
  State<_TvSearchSheet> createState() => _TvSearchSheetState();
}

class _TvSearchSheetState extends State<_TvSearchSheet> {
  static const MethodChannel _sys = MethodChannel('cyrus/system');
  List<FoundTv> _tvs = const [];
  bool _scanning = false;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _scan();
  }

  Future<void> _scan() async {
    if (_scanning) return;
    setState(() {
      _scanning = true;
      _done = false;
      _tvs = const [];
    });
    final r = await TvDiscoveryService.instance.scan(onFound: (all) {
      if (mounted) setState(() => _tvs = all);
    });
    if (!mounted) return;
    setState(() {
      _tvs = r;
      _scanning = false;
      _done = true;
    });
  }

  Future<void> _openSystem() async {
    String? r;
    try {
      r = await _sys.invokeMethod<String>('openCastSettings');
    } catch (_) {
      r = null;
    }
    if (!mounted) return;
    if (r != 'cast') {
      gToast(
        context,
        GameT.fa
            ? 'اگر صفحهٔ اتصال باز نشد، از پردهٔ بالای گوشی گزینهٔ Cast / Smart View / Screen Cast را بزنید.'
            : 'If the screen did not open, use Cast / Smart View / Screen Cast from the quick settings panel.',
      );
    }
  }

  String _kindLabel(String k) {
    final fa = GameT.fa;
    switch (k) {
      case 'chromecast':
        return fa ? 'Google Cast / Chromecast' : 'Google Cast / Chromecast';
      case 'androidtv':
        return 'Android TV / Google TV';
      case 'airplay':
        return 'AirPlay';
      case 'miracast':
        return fa ? 'میرکست (Miracast / نمایش بی‌سیم)' : 'Miracast / Wireless display';
      case 'roku':
        return 'Roku';
      case 'samsung':
        return fa ? 'سامسونگ (Smart View)' : 'Samsung (Smart View)';
      case 'lg':
        return fa ? 'ال‌جی (webOS)' : 'LG (webOS)';
      case 'dlna':
        return 'DLNA / UPnP';
      default:
        return fa ? 'تلویزیون' : 'TV';
    }
  }

  IconData _kindIcon(String k) => k == 'miracast' ? Icons.cast_connected_rounded : Icons.tv_rounded;

  @override
  Widget build(BuildContext context) {
    final fa = GameT.fa;
    final maxH = MediaQuery.of(context).size.height * .82;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxH),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(width: 44, height: 4, decoration: BoxDecoration(color: gMuted.withValues(alpha: .5), borderRadius: BorderRadius.circular(4))),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      fa ? 'جستجوی تلویزیون' : 'Find a TV',
                      style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 18),
                    ),
                  ),
                  if (_scanning)
                    const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: gGold))
                  else
                    IconButton(onPressed: _scan, icon: const Icon(Icons.refresh_rounded, color: gGold), tooltip: fa ? 'جستجوی دوباره' : 'Search again'),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                fa
                    ? 'گوشی و تلویزیون باید به یک وای‌فای (یا هات‌اسپات گوشی) وصل باشند و تلویزیون روشن باشد. برای میرکست، گزینهٔ Screen Mirroring تلویزیون را هم روشن کنید.'
                    : 'Phone and TV must be on the same Wi-Fi (or phone hotspot) and the TV must be on. For Miracast, enable Screen Mirroring on the TV too.',
                style: const TextStyle(color: gMuted, fontSize: 12, height: 1.6),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: _tvs.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Center(
                          child: Text(
                            _scanning
                                ? (fa ? 'در حال جستجو…' : 'Searching…')
                                : (_done ? (fa ? 'تلویزیونی پیدا نشد. می‌توانید با دکمهٔ پایین، صفحهٔ اتصال گوشی را باز کنید.' : 'No TV found. Use the button below to open your phone\'s cast screen.') : ''),
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: gMuted, height: 1.6),
                          ),
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: _tvs.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final t = _tvs[i];
                          return Material(
                            color: Colors.white.withValues(alpha: .06),
                            borderRadius: BorderRadius.circular(14),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: _openSystem,
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Row(
                                  children: [
                                    Icon(_kindIcon(t.kind), color: gGold),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(t.name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                                          const SizedBox(height: 2),
                                          Text(
                                            _kindLabel(t.kind) + (t.ip != null ? '  •  ${t.ip}' : ''),
                                            style: const TextStyle(color: gMuted, fontSize: 11.5),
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
                        },
                      ),
              ),
              if (_tvs.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    fa ? 'با زدن روی تلویزیون، صفحهٔ اتصال گوشی باز می‌شود؛ همان نام را آنجا انتخاب کنید.' : 'Tapping a TV opens your phone\'s cast screen; pick the same name there.',
                    style: const TextStyle(color: gMuted, fontSize: 11.5, height: 1.5),
                  ),
                ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _openSystem,
                style: FilledButton.styleFrom(backgroundColor: gGold, foregroundColor: Colors.black, padding: const EdgeInsets.symmetric(vertical: 14)),
                icon: const Icon(Icons.cast_rounded),
                label: Text(fa ? 'باز کردن صفحهٔ Cast / Smart View گوشی' : 'Open phone Cast / Smart View', style: const TextStyle(fontWeight: FontWeight.w900)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
