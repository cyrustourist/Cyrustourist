import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../groups/group_ui.dart';
import 'chess_engine.dart';
import 'chess_extras.dart';
import 'game_api.dart';
import 'game_economy.dart';
import 'game_fx.dart';
import 'game_texts.dart';
import 'game_widgets.dart';

/// شطرنج سه‌بعدی (نسبت ۹ به ۱۶):
///  - صفحهٔ شروع: انتخاب رنگ، سطح ۱ تا ۸ و بازی با ربات یا دو نفره روی یک گوشی
///  - صفحهٔ بازی: صفحهٔ سه‌بعدی، مهره‌های حجم‌دار، عکس و نام دو بازیکن (قابل ویرایش)، شروع دوباره / مدل / بازگشت / راهنما
/// نام پیش‌فرض: کوروش و بردیا. عکس هر بازیکن از گالری انتخاب می‌شود و روی گوشی می‌ماند.

String _pt(String fa, String en) => GameT.fa ? fa : en;

String _pn(int n) {
  if (!GameT.fa) return '$n';
  const d = <String>['۰', '۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹'];
  return '$n'.split('').map((c) {
    final i = int.tryParse(c);
    return i == null ? c : d[i];
  }).join();
}

Color _lt(Color c, double a) => Color.lerp(c, const Color(0xFFFFFFFF), a) ?? c;
Color _dk(Color c, double a) => Color.lerp(c, const Color(0xFF000000), a) ?? c;

// ------------------------------------------------------------------ پروفایل دو بازیکن (نام، عکس، مدل، سطح)

class ChessProProfile {
  ChessProProfile._();

  static const String _kN0 = 'cyrus_chessp_n0';
  static const String _kN1 = 'cyrus_chessp_n1';
  static const String _kP0 = 'cyrus_chessp_p0';
  static const String _kP1 = 'cyrus_chessp_p1';
  static const String _kTheme = 'cyrus_chessp_theme';
  static const String _kLevel = 'cyrus_chessp_level';
  static const String _kSide = 'cyrus_chessp_side';
  static const String _kPStyle = 'cyrus_chessp_pstyle';

  static final List<String> names = <String>['', ''];
  static final List<String> photos = <String>['', ''];
  static int theme = 0;
  static int pieceStyle = 0; // مدل مهره‌ها: ۰ کلاسیک، ۱ چوبی درشت، ۲ سلطنتی، ۳ فلزی، ۴ کریستال، ۵ تخت
  static int level = 2; // ۱ تا ۸
  static int side = 0; // ۰ سفید، ۱ تصادفی، ۲ سیاه
  static bool _loaded = false;

  static Future<void> load() async {
    if (_loaded) return;
    try {
      final p = await SharedPreferences.getInstance();
      names[0] = p.getString(_kN0) ?? '';
      names[1] = p.getString(_kN1) ?? '';
      photos[0] = p.getString(_kP0) ?? '';
      photos[1] = p.getString(_kP1) ?? '';
      theme = p.getInt(_kTheme) ?? 0;
      pieceStyle = (p.getInt(_kPStyle) ?? 0).clamp(0, 5);
      level = (p.getInt(_kLevel) ?? 2).clamp(1, 8);
      side = (p.getInt(_kSide) ?? 0).clamp(0, 2);
      _loaded = true;
    } catch (_) {}
  }

  /// نام نمایشی؛ اگر کاربر چیزی ننوشته باشد کوروش / بردیا
  static String name(int i) {
    final v = names[i].trim();
    if (v.isNotEmpty) return v;
    return i == 0 ? _pt('کوروش', 'Kourosh') : _pt('بردیا', 'Bardia');
  }

  static Future<void> setName(int i, String v) async {
    names[i] = v.trim();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(i == 0 ? _kN0 : _kN1, names[i]);
    } catch (_) {}
  }

  static Future<void> setPhoto(int i, String path) async {
    final old = photos[i];
    photos[i] = path;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(i == 0 ? _kP0 : _kP1, path);
      if (old.isNotEmpty && old != path) {
        final f = File(old);
        if (await f.exists()) await f.delete();
      }
    } catch (_) {}
  }

  static Future<void> setTheme(int t) async {
    theme = t;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setInt(_kTheme, t);
    } catch (_) {}
  }

  static Future<void> setPieceStyle(int v) async {
    pieceStyle = v;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setInt(_kPStyle, v);
    } catch (_) {}
  }

  static Future<void> setLevel(int v) async {
    level = v;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setInt(_kLevel, v);
    } catch (_) {}
  }

  static Future<void> setSide(int v) async {
    side = v;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setInt(_kSide, v);
    } catch (_) {}
  }
}

// ------------------------------------------------------------------ مدل‌های صفحه و مهره

class _PTheme {
  const _PTheme(this.fa, this.en, this.light, this.dark, this.frame, this.wMain, this.bMain);
  final String fa;
  final String en;
  final Color light;
  final Color dark;
  final Color frame;
  final Color wMain;
  final Color bMain;
  String get name => GameT.fa ? fa : en;
}

const List<_PTheme> _themes = <_PTheme>[
  _PTheme('عاج و آبنوس', 'Ivory & Ebony', Color(0xFFF3E3C3), Color(0xFF211F22), Color(0xFF8A4F20), Color(0xFFF1E7CF), Color(0xFF3B3B44)),
  _PTheme('گردو', 'Walnut', Color(0xFFE8C98F), Color(0xFF7A4B27), Color(0xFF4B2A12), Color(0xFFFBF1D8), Color(0xFF5A351B)),
  _PTheme('زمرد', 'Emerald', Color(0xFFEFE6CC), Color(0xFF2E7D5B), Color(0xFF2A4A3A), Color(0xFFF4F1E6), Color(0xFF1F3029)),
  _PTheme('طلا و یاقوت', 'Gold & Ruby', Color(0xFFEAD9B0), Color(0xFF8E2F2A), Color(0xFF5A2A12), Color(0xFFFFE6A0), Color(0xFF8A2420)),
  _PTheme('اقیانوس', 'Ocean', Color(0xFFDDEBF2), Color(0xFF2F6E92), Color(0xFF1B3A52), Color(0xFFF3F8FB), Color(0xFF1C3342)),
];

class _PStyle {
  const _PStyle(this.fa, this.en, this.scale);
  final String fa;
  final String en;
  final double scale; // اندازهٔ مهره نسبت به خانه
  String get name => GameT.fa ? fa : en;
}

const List<_PStyle> _pStyles = <_PStyle>[
  _PStyle('کلاسیک سه‌بعدی', 'Classic 3D', 1.0),
  _PStyle('چوبی درشت', 'Chunky wood', 1.16),
  _PStyle('سلطنتی', 'Royal', 1.0),
  _PStyle('فلزی', 'Metal', 1.0),
  _PStyle('کریستال', 'Crystal', 1.0),
  _PStyle('تخت و مدرن', 'Flat modern', 0.98),
];

Color _pieceMain(int style, bool white, _PTheme th) {
  switch (style) {
    case 1:
      return white ? const Color(0xFFE9C58C) : const Color(0xFF5B3418);
    case 2:
      return white ? const Color(0xFFF8EDD0) : const Color(0xFF4B2166);
    case 3:
      return white ? const Color(0xFFDDE3EC) : const Color(0xFF9A7240);
    case 4:
      return white ? const Color(0xFFBFE9FF) : const Color(0xFF3B4778);
    case 5:
      return white ? const Color(0xFFF4F1E8) : const Color(0xFF2B2B33);
    default:
      return white ? th.wMain : th.bMain;
  }
}

/// فاصلهٔ بالای صفحه (برحسب اندازهٔ خانه) تا مهره‌های بلند ردیف آخر بریده نشوند
double _topRatio() {
  final sc = _pStyles[ChessProProfile.pieceStyle % _pStyles.length].scale;
  return max(0.62, 0.94 * sc * 1.52 - 0.93 + 0.05);
}

/// ارتفاع هر مهره (در مقیاس عرض ۱۰۰): پیاده، اسب، فیل، رخ، وزیر، شاه
const List<double> kPieceH = <double>[100, 100, 124, 134, 108, 142, 152];

const List<String> _glyph = <String>['', '♟︎', '♞︎', '♝︎', '♜︎', '♛︎', '♚︎'];
const List<int> _init = <int>[0, 8, 2, 2, 2, 1, 1];

Path _rr(double l, double t, double r, double b, double rad) => Path()..addRRect(RRect.fromLTRBR(l, t, r, b, Radius.circular(rad)));

/// مهرهٔ سه‌بعدی با سایه‌روشن استوانه‌ای؛ [style] ظاهر را عوض می‌کند (چوبی، سلطنتی، فلزی، کریستال، تخت)
class _Piece3dPainter extends CustomPainter {
  const _Piece3dPainter(this.type, this.white, this.main, this.style);
  final int type;
  final bool white;
  final Color main;
  final int style;

  List<Color> _colsOf(Color m) => <Color>[m, _lt(m, white ? 0.5 : 0.35), _dk(m, white ? 0.36 : 0.55), _dk(m, 0.66)];

  void _fillWith(Canvas c, Path p, Color m, {bool sphere = false, bool gold = false}) {
    final cols = _colsOf(m);
    final b = p.getBounds();
    final paint = Paint()..isAntiAlias = true;
    var outline = cols[3];
    var outW = 1.1;
    final flat = style == 5 && !gold;
    final glass = style == 4 && !gold;
    if (flat) {
      paint.color = m;
      outline = _dk(m, white ? 0.45 : 0.7);
      outW = 1.5;
    } else if (sphere) {
      final k = glass ? 205 : 255;
      paint.shader = ui.Gradient.radial(
        Offset(b.left + b.width * 0.36, b.top + b.height * 0.30),
        b.longestSide * 0.8,
        <Color>[cols[1].withAlpha(k), cols[0].withAlpha(k), cols[2].withAlpha(k)],
        <double>[0.0, 0.5, 1.0],
      );
    } else if (style == 3 && !gold) {
      paint.shader = ui.Gradient.linear(
        Offset(b.left, 0),
        Offset(b.right, 0),
        <Color>[cols[3], _lt(m, 0.55), m, _lt(m, 0.85), cols[2], cols[3]],
        <double>[0.0, 0.2, 0.42, 0.58, 0.86, 1.0],
      );
    } else {
      final k = glass ? 205 : 255;
      paint.shader = ui.Gradient.linear(
        Offset(b.left, 0),
        Offset(b.right, 0),
        <Color>[cols[2].withAlpha(k), cols[0].withAlpha(k), cols[1].withAlpha(k), cols[0].withAlpha(k), cols[2].withAlpha(k)],
        <double>[0.0, 0.2, 0.36, 0.66, 1.0],
      );
    }
    if (style == 2) {
      outline = gold ? const Color(0xFF8A5E00) : const Color(0xFFC99A1E);
      outW = gold ? 1.2 : 1.5;
    }
    c.drawPath(p, paint);
    if (style == 1 && !gold) {
      // رگهٔ چوب
      c.save();
      c.clipPath(p);
      final rnd = Random(b.left.round() * 7 + b.top.round() * 13 + type);
      final g = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = Color.fromRGBO(60, 30, 5, white ? 0.16 : 0.32);
      for (var i = 0; i < 7; i++) {
        final x = b.left + b.width * (0.08 + 0.84 * i / 6) + rnd.nextDouble() * 3;
        c.drawPath(
          Path()
            ..moveTo(x, b.top)
            ..cubicTo(x + 4 + rnd.nextDouble() * 3, b.top + b.height * 0.33, x - 4 - rnd.nextDouble() * 3, b.top + b.height * 0.66, x + rnd.nextDouble() * 2, b.bottom),
          g,
        );
      }
      c.restore();
    }
    if (glass) {
      c.save();
      c.clipPath(p);
      c.drawRect(Rect.fromLTWH(b.left + b.width * 0.16, b.top, b.width * 0.16, b.height), Paint()..color = const Color(0x44FFFFFF));
      c.restore();
    }
    c.drawPath(
      p,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = outW
        ..color = outline,
    );
    if (sphere && !flat) {
      c.drawOval(
        Rect.fromLTWH(b.left + b.width * 0.2, b.top + b.height * 0.14, b.width * 0.26, b.height * 0.17),
        Paint()..color = const Color(0x66FFFFFF),
      );
    }
  }

  void _fill(Canvas c, Path p, {bool sphere = false}) => _fillWith(c, p, main, sphere: sphere);

  /// تزئین: در مدل سلطنتی طلایی، در بقیه هم‌رنگ مهره
  void _trim(Canvas c, Path p) {
    if (style == 2) {
      _fillWith(c, p, const Color(0xFFE6B83C), gold: true);
    } else {
      _fill(c, p);
    }
  }

  /// نگین: در مدل سلطنتی یاقوت یا یاقوت کبود، در بقیه هم‌رنگ مهره
  void _gem(Canvas c, Path p, Color gem) {
    if (style == 2) {
      _fillWith(c, p, gem, sphere: true, gold: true);
    } else {
      _fill(c, p, sphere: true);
    }
  }

  void _royalBody(Canvas c, double bt) {
    final body = Path()
      ..moveTo(30, bt - 16)
      ..quadraticBezierTo(37, bt - 60, 43, bt - 84)
      ..lineTo(57, bt - 84)
      ..quadraticBezierTo(63, bt - 60, 70, bt - 16)
      ..close();
    _fill(c, body);
    _trim(c, _rr(34, bt - 92, 66, bt - 82, 3.5));
  }

  @override
  void paint(Canvas canvas, Size size) {
    const ruby = Color(0xFFD0213B);
    const sapphire = Color(0xFF2A5FD0);
    final k = size.width / 100;
    final h = kPieceH[type];
    final bt = h - 4;
    canvas.save();
    canvas.scale(k, k);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(50, h - 3), width: 76, height: 11),
      Paint()
        ..color = const Color(0x77000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    _fill(canvas, _rr(21, bt - 10, 79, bt, 4.5));
    _fill(canvas, _rr(26, bt - 17, 74, bt - 8, 3.5));
    if (style == 2) _trim(canvas, _rr(29, bt - 20, 71, bt - 15, 2));
    switch (type) {
      case kPawn:
        final pawnBody = Path()
          ..moveTo(33, bt - 16)
          ..quadraticBezierTo(38, bt - 42, 44, bt - 52)
          ..lineTo(56, bt - 52)
          ..quadraticBezierTo(62, bt - 42, 67, bt - 16)
          ..close();
        _fill(canvas, pawnBody);
        _trim(canvas, _rr(36, bt - 59, 64, bt - 50, 3));
        _fill(canvas, Path()..addOval(Rect.fromCircle(center: Offset(50, bt - 71), radius: 15)), sphere: true);
        break;
      case kRook:
        final rookBody = Path()
          ..moveTo(32, bt - 16)
          ..lineTo(37, bt - 58)
          ..lineTo(63, bt - 58)
          ..lineTo(68, bt - 16)
          ..close();
        _fill(canvas, rookBody);
        _trim(canvas, _rr(30, bt - 66, 70, bt - 56, 3));
        _fill(canvas, _rr(31, bt - 84, 69, bt - 64, 3));
        _fill(canvas, _rr(31, bt - 92, 42, bt - 80, 2));
        _fill(canvas, _rr(44.5, bt - 92, 55.5, bt - 80, 2));
        _fill(canvas, _rr(58, bt - 92, 69, bt - 80, 2));
        break;
      case kKnight:
        canvas.save();
        canvas.translate(0, bt - 16 - 108);
        final horse = Path()
          ..moveTo(30, 108)
          ..cubicTo(30, 88, 36, 80, 42, 70)
          ..cubicTo(36, 68, 28, 66, 22, 62)
          ..lineTo(20, 52)
          ..cubicTo(24, 40, 36, 30, 46, 26)
          ..lineTo(48, 12)
          ..lineTo(56, 22)
          ..cubicTo(70, 30, 78, 60, 74, 108)
          ..close();
        _fill(canvas, horse);
        final dark = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round
          ..color = _dk(main, 0.6);
        for (var i = 0; i < 4; i++) {
          final y = 34.0 + i * 12;
          canvas.drawPath(
            Path()
              ..moveTo(60 + i * 2.0, y)
              ..quadraticBezierTo(68, y + 4, 72 - i * 0.5, y + 10),
            dark,
          );
        }
        canvas.drawCircle(const Offset(39, 38), 2.6, Paint()..color = _dk(main, 0.75));
        canvas.drawCircle(const Offset(23, 55), 1.5, Paint()..color = _dk(main, 0.7));
        canvas.restore();
        break;
      case kBishop:
        final bishopBody = Path()
          ..moveTo(32, bt - 16)
          ..quadraticBezierTo(38, bt - 50, 45, bt - 72)
          ..lineTo(55, bt - 72)
          ..quadraticBezierTo(62, bt - 50, 68, bt - 16)
          ..close();
        _fill(canvas, bishopBody);
        _trim(canvas, _rr(36, bt - 80, 64, bt - 70, 3.5));
        _fill(canvas, Path()..addOval(Rect.fromCenter(center: Offset(50, bt - 98), width: 27, height: 39)), sphere: true);
        _gem(canvas, Path()..addOval(Rect.fromCircle(center: Offset(50, bt - 121), radius: 5)), ruby);
        canvas.drawLine(
          Offset(45, bt - 96),
          Offset(58, bt - 111),
          Paint()
            ..strokeWidth = 2.6
            ..strokeCap = StrokeCap.round
            ..color = _dk(main, 0.7),
        );
        break;
      case kQueen:
        _royalBody(canvas, bt);
        final crown = Path()
          ..moveTo(36, bt - 92)
          ..lineTo(29, bt - 118)
          ..lineTo(40, bt - 106)
          ..lineTo(44, bt - 124)
          ..lineTo(50, bt - 108)
          ..lineTo(56, bt - 124)
          ..lineTo(60, bt - 106)
          ..lineTo(71, bt - 118)
          ..lineTo(64, bt - 92)
          ..close();
        _trim(canvas, crown);
        var gi = 0;
        for (final o in const <Offset>[Offset(29, 120), Offset(44, 127), Offset(56, 127), Offset(71, 120)]) {
          _gem(canvas, Path()..addOval(Rect.fromCircle(center: Offset(o.dx, bt - o.dy), radius: 4.2)), gi.isEven ? ruby : sapphire);
          gi++;
        }
        break;
      case kKing:
        _royalBody(canvas, bt);
        _fill(canvas, _rr(34, bt - 110, 66, bt - 90, 7));
        _trim(canvas, _rr(46, bt - 138, 54, bt - 108, 2.5));
        _trim(canvas, _rr(38, bt - 130, 62, bt - 122, 2.5));
        _gem(canvas, Path()..addOval(Rect.fromCircle(center: Offset(50, bt - 100), radius: 4.6)), sapphire);
        break;
      default:
        break;
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Piece3dPainter old) => old.type != type || old.white != white || old.main != main || old.style != style;
}

class _PieceView extends StatelessWidget {
  const _PieceView(this.type, this.white, this.theme, this.width, {this.style = -1});
  final int type;
  final bool white;
  final _PTheme theme;
  final double width;
  final int style; // -1 = مدل انتخاب‌شده در تنظیمات

  @override
  Widget build(BuildContext context) {
    final st = (style >= 0 ? style : ChessProProfile.pieceStyle) % _pStyles.length;
    return SizedBox(
      width: width,
      height: width * kPieceH[type] / 100,
      child: CustomPaint(painter: _Piece3dPainter(type, white, _pieceMain(st, white, theme), st)),
    );
  }
}

// ------------------------------------------------------------------ چوب و صفحه

class _WoodPainter extends CustomPainter {
  const _WoodPainter(this.seed, this.a, this.b);
  final int seed;
  final Color a;
  final Color b;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromLTWH(0, 0, size.width, size.height);
    canvas.drawRect(r, Paint()..shader = ui.Gradient.linear(r.topCenter, r.bottomCenter, <Color>[a, b]));
    final rnd = Random(seed);
    final n = (size.width * size.height / 2400).round().clamp(16, 170);
    for (var i = 0; i < n; i++) {
      final x = rnd.nextDouble() * size.width;
      final y = rnd.nextDouble() * size.height;
      final l = 30 + rnd.nextDouble() * size.width * 0.5;
      final dark = rnd.nextBool();
      final p = Path()
        ..moveTo(x, y)
        ..cubicTo(x + l * 0.3, y + rnd.nextDouble() * 6 - 3, x + l * 0.7, y + rnd.nextDouble() * 6 - 3, x + l, y + rnd.nextDouble() * 4 - 2);
      canvas.drawPath(
        p,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.7 + rnd.nextDouble() * 1.6
          ..color = dark ? Color.fromRGBO(0, 0, 0, 0.05 + rnd.nextDouble() * 0.09) : Color.fromRGBO(255, 217, 160, 0.04 + rnd.nextDouble() * 0.07),
      );
    }
  }

  @override
  bool shouldRepaint(_WoodPainter old) => old.seed != seed || old.a != a || old.b != b;
}

class _BoardPainter extends CustomPainter {
  const _BoardPainter({
    required this.theme,
    required this.flip,
    required this.board,
    required this.sel,
    required this.lastFrom,
    required this.lastTo,
    required this.hintFrom,
    required this.hintTo,
    required this.kingSq,
    required this.dests,
  });

  final _PTheme theme;
  final bool flip;
  final List<int> board;
  final int sel;
  final int lastFrom;
  final int lastTo;
  final int hintFrom;
  final int hintTo;
  final int kingSq;
  final Set<int> dests;

  @override
  void paint(Canvas canvas, Size size) {
    final sz = size.width / 8;
    for (var rr = 0; rr < 8; rr++) {
      for (var cc = 0; cc < 8; cc++) {
        final r = flip ? 7 - rr : rr;
        final f = flip ? 7 - cc : cc;
        final idx = r * 8 + f;
        final dark = (f + r) % 2 == 1;
        final rect = Rect.fromLTWH(cc * sz, rr * sz, sz, sz);
        final base = dark ? theme.dark : theme.light;
        canvas.drawRect(
          rect,
          Paint()..shader = ui.Gradient.linear(rect.topLeft, rect.bottomRight, <Color>[_lt(base, dark ? 0.1 : 0.28), _dk(base, dark ? 0.2 : 0.07)]),
        );
        final rnd = Random(idx * 13 + 5);
        for (var i = 0; i < 4; i++) {
          final y0 = rect.top + rnd.nextDouble() * sz;
          final p = Path()
            ..moveTo(rect.left, y0)
            ..quadraticBezierTo(rect.left + sz * 0.5, y0 + rnd.nextDouble() * 6 - 3, rect.right, y0 + rnd.nextDouble() * 4 - 2);
          canvas.drawPath(
            p,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 0.8
              ..color = dark ? Color.fromRGBO(255, 255, 255, 0.05 + rnd.nextDouble() * 0.04) : Color.fromRGBO(120, 70, 20, 0.06 + rnd.nextDouble() * 0.05),
          );
        }
        if (idx == lastFrom || idx == lastTo) canvas.drawRect(rect, Paint()..color = const Color(0x66FFE066));
        if (idx == hintFrom || idx == hintTo) canvas.drawRect(rect, Paint()..color = const Color(0x8800E676));
        if (idx == sel) canvas.drawRect(rect, Paint()..color = const Color(0x99FFC83A));
        if (idx == kingSq) {
          canvas.drawRect(
            rect,
            Paint()..shader = ui.Gradient.radial(rect.center, sz * 0.7, const <Color>[Color(0xEEFF2D2D), Color(0x22FF2D2D)]),
          );
        }
        if (dests.contains(idx)) {
          if (board[idx] == 0) {
            canvas.drawCircle(rect.center, sz * 0.15, Paint()..color = const Color(0xAA00E676));
          } else {
            canvas.drawCircle(
              rect.center,
              sz * 0.44,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 3.2
                ..color = const Color(0xCC00E676),
            );
          }
        }
        final lbl = dark ? theme.light : theme.dark;
        if (cc == 0) _label(canvas, '${8 - r}', Offset(rect.left + 2, rect.top + 1), sz * 0.2, lbl);
        if (rr == 7) _label(canvas, 'abcdefgh'[f], Offset(rect.right - sz * 0.17, rect.bottom - sz * 0.27), sz * 0.2, lbl);
      }
    }
  }

  void _label(Canvas canvas, String t, Offset at, double fs, Color col) {
    final tp = TextPainter(
      text: TextSpan(text: t, style: TextStyle(fontSize: fs, fontWeight: FontWeight.w800, color: col)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, at);
  }

  @override
  bool shouldRepaint(_BoardPainter old) => true;
}

// ------------------------------------------------------------------ عکس بازیکن

class ChessAvatar extends StatelessWidget {
  const ChessAvatar({super.key, required this.idx, required this.size, this.active = false, this.onTap, this.editBadge = false});
  final int idx;
  final double size;
  final bool active;
  final VoidCallback? onTap;
  final bool editBadge;

  @override
  Widget build(BuildContext context) {
    final photo = ChessProProfile.photos[idx];
    final Widget face = photo.isNotEmpty
        ? Image.file(
            File(photo),
            fit: BoxFit.cover,
            width: size,
            height: size,
            errorBuilder: (c, e, s) => CustomPaint(size: Size(size, size), painter: _FacePainter(idx)),
          )
        : CustomPaint(size: Size(size, size), painter: _FacePainter(idx));
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            padding: EdgeInsets.all(size * 0.06),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: <Color>[Color(0xFFFFE082), Color(0xFFC98A12), Color(0xFFFFD54F)]),
              boxShadow: <BoxShadow>[
                const BoxShadow(color: Color(0x99000000), blurRadius: 8, offset: Offset(0, 3)),
                if (active) const BoxShadow(color: Color(0xCCFFD54F), blurRadius: 16, spreadRadius: 2),
              ],
            ),
            child: ClipOval(child: face),
          ),
          if (editBadge)
            Positioned(
              right: -2,
              bottom: -2,
              child: Container(
                width: size * 0.34,
                height: size * 0.34,
                decoration: BoxDecoration(color: const Color(0xFF1B8F4B), shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 1.5)),
                child: Icon(Icons.edit_rounded, size: size * 0.2, color: Colors.white),
              ),
            ),
        ],
      ),
    );
  }
}

class _FacePainter extends CustomPainter {
  const _FacePainter(this.idx);
  final int idx;

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width;
    final h = s.height;
    final r = Rect.fromLTWH(0, 0, w, h);
    final bg = idx == 0 ? const <Color>[Color(0xFF5DB1FF), Color(0xFF16397E)] : const <Color>[Color(0xFFFF9A62), Color(0xFF7C1F2E)];
    canvas.drawRect(r, Paint()..shader = ui.Gradient.linear(r.topCenter, r.bottomCenter, bg));
    final suit = Paint()..color = idx == 0 ? const Color(0xFF1B2540) : const Color(0xFF3A1B1B);
    canvas.drawOval(Rect.fromCenter(center: Offset(w * 0.5, h * 1.02), width: w * 0.9, height: h * 0.62), suit);
    final skin = Paint()..color = const Color(0xFFF0C59C);
    canvas.drawRect(Rect.fromLTWH(w * 0.43, h * 0.55, w * 0.14, h * 0.14), Paint()..color = const Color(0xFFD9A57C));
    final c = Offset(w * 0.5, h * 0.42);
    final hr = w * 0.2;
    canvas.drawCircle(c, hr, skin);
    final hair = Paint()..color = idx == 0 ? const Color(0xFF3A2414) : const Color(0xFF14110F);
    canvas.drawArc(Rect.fromCircle(center: c, radius: hr * 1.06), pi, pi, true, hair);
    canvas.drawOval(Rect.fromCenter(center: Offset(c.dx, c.dy - hr * 0.85), width: hr * 2.1, height: hr * 0.7), hair);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = max(1.2, w * 0.022)
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFF2A1A10);
    if (idx == 0) {
      // عینک
      canvas.drawCircle(Offset(c.dx - hr * 0.42, c.dy + hr * 0.05), hr * 0.3, line);
      canvas.drawCircle(Offset(c.dx + hr * 0.42, c.dy + hr * 0.05), hr * 0.3, line);
      canvas.drawLine(Offset(c.dx - hr * 0.12, c.dy + hr * 0.05), Offset(c.dx + hr * 0.12, c.dy + hr * 0.05), line);
    } else {
      canvas.drawCircle(Offset(c.dx - hr * 0.38, c.dy + hr * 0.05), hr * 0.07, Paint()..color = const Color(0xFF2A1A10));
      canvas.drawCircle(Offset(c.dx + hr * 0.38, c.dy + hr * 0.05), hr * 0.07, Paint()..color = const Color(0xFF2A1A10));
      // ریش کوتاه
      canvas.drawArc(Rect.fromCenter(center: Offset(c.dx, c.dy + hr * 0.5), width: hr * 1.5, height: hr * 1.1), 0.1, pi - 0.2, false, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = hr * 0.22
        ..color = const Color(0xFF14110F));
    }
    canvas.drawArc(Rect.fromCenter(center: Offset(c.dx, c.dy + hr * 0.42), width: hr * 0.7, height: hr * 0.4), 0.2, pi - 0.4, false, line);
  }

  @override
  bool shouldRepaint(_FacePainter old) => old.idx != idx;
}

/// ویرایش نام و عکس بازیکن
Future<void> showChessProfileSheet(BuildContext context, int idx) async {
  final ctl = TextEditingController(text: ChessProProfile.name(idx));
  Future<bool> pick() async {
    try {
      final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 512, maxHeight: 512, imageQuality: 85);
      if (x == null) return false;
      final dir = await getApplicationDocumentsDirectory();
      final dest = '${dir.path}/chessp_a${idx}_${DateTime.now().millisecondsSinceEpoch}.jpg';
      await File(x.path).copy(dest);
      await ChessProProfile.setPhoto(idx, dest);
      return true;
    } catch (_) {
      return false;
    }
  }

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF2B1A0E),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => Directionality(
        textDirection: gDir,
        child: Padding(
          padding: EdgeInsets.fromLTRB(18, 18, 18, 18 + MediaQuery.of(ctx).viewInsets.bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ChessAvatar(idx: idx, size: 104),
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                children: [
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFFFE08A), side: const BorderSide(color: Color(0xFFC98A12))),
                    onPressed: () async {
                      if (await pick()) setS(() {});
                    },
                    icon: const Icon(Icons.photo_library_rounded, size: 18),
                    label: Text(_pt('انتخاب عکس', 'Choose photo')),
                  ),
                  if (ChessProProfile.photos[idx].isNotEmpty)
                    TextButton(
                      onPressed: () async {
                        await ChessProProfile.setPhoto(idx, '');
                        setS(() {});
                      },
                      child: Text(_pt('حذف عکس', 'Remove'), style: const TextStyle(color: Colors.white70)),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: ctl,
                maxLength: 14,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18),
                decoration: InputDecoration(
                  counterText: '',
                  filled: true,
                  fillColor: const Color(0x33000000),
                  hintText: _pt('نام بازیکن', 'Player name'),
                  hintStyle: const TextStyle(color: Colors.white38),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFFC98A12))),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFFC98A12))),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFF2EA84A), foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 13)),
                  onPressed: () async {
                    await ChessProProfile.setName(idx, ctl.text);
                    if (ctx.mounted) Navigator.of(ctx).pop();
                  },
                  child: Text(_pt('ذخیره', 'Save'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  ctl.dispose();
}

// ------------------------------------------------------------------ اجزای مشترک رابط

const List<String> _levelFa = <String>['مبتدی', 'آسان', 'ملایم', 'معمولی', 'ماهر', 'سخت', 'حرفه‌ای', 'استاد'];
const List<String> _levelEn = <String>['BEGINNER', 'EASY', 'CASUAL', 'NORMAL', 'SKILLED', 'HARD', 'EXPERT', 'MASTER'];

String _levelName(int l) => (GameT.fa ? _levelFa : _levelEn)[(l - 1).clamp(0, 7)];

/// سطح ۱ تا ۸ → (سطح موتور، احتمال حرکت تصادفی)
({int engine, double rnd}) _levelCfg(int l) {
  switch (l) {
    case 1:
      return (engine: 0, rnd: 0.35);
    case 2:
      return (engine: 0, rnd: 0.0);
    case 3:
      return (engine: 1, rnd: 0.22);
    case 4:
      return (engine: 1, rnd: 0.08);
    case 5:
      return (engine: 1, rnd: 0.0);
    case 6:
      return (engine: 2, rnd: 0.12);
    case 7:
      return (engine: 2, rnd: 0.04);
    default:
      return (engine: 2, rnd: 0.0);
  }
}

String _tier(int l) => l <= 2 ? 'easy' : (l <= 5 ? 'normal' : 'hard');

Widget _woodPanel({required Widget child, EdgeInsets padding = const EdgeInsets.all(12), int seed = 1}) {
  return Container(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(0xFFE2A93B), width: 2.5),
      boxShadow: const <BoxShadow>[BoxShadow(color: Color(0x88000000), blurRadius: 8, offset: Offset(0, 4))],
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(13),
      child: CustomPaint(
        painter: _WoodPainter(seed, const Color(0xFF9A4F1E), const Color(0xFF6A3010)),
        child: Padding(padding: padding, child: child),
      ),
    ),
  );
}

BoxDecoration _screenBg() => const BoxDecoration(
      gradient: RadialGradient(center: Alignment(0, -0.2), radius: 1.1, colors: <Color>[Color(0xFF0A5A58), Color(0xFF03212A), Color(0xFF020B12)], stops: <double>[0.0, 0.55, 1.0]),
    );

Widget _headerBar({required double height, required Widget child}) {
  return Container(
    height: height,
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: Color(0xFFFFC83A), width: 3)),
      boxShadow: <BoxShadow>[BoxShadow(color: Color(0x99000000), blurRadius: 10, offset: Offset(0, 4))],
    ),
    child: CustomPaint(painter: const _WoodPainter(7, Color(0xFF9B4E1B), Color(0xFF63300F)), child: child),
  );
}

/// تنظیمات ظاهر: مدل مهره‌ها و رنگ صفحه
Future<void> showChessLookSheet(BuildContext context) async {
  await ChessProProfile.load();
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Directionality(
      textDirection: gDir,
      child: StatefulBuilder(
        builder: (ctx, setS) {
          final th = _themes[ChessProProfile.theme % _themes.length];
          const gold = Color(0xFFFFC83A);
          return SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
              child: _woodPanel(
                seed: 5,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_pt('⚙️ تنظیمات ظاهر', '⚙️ Look settings'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18)),
                      const SizedBox(height: 10),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(_pt('مدل مهره‌ها', 'Piece style'), style: const TextStyle(color: Color(0xFFFFE08A), fontWeight: FontWeight.w900, fontSize: 14)),
                      ),
                      const SizedBox(height: 6),
                      GridView.count(
                        crossAxisCount: 3,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                        childAspectRatio: 0.92,
                        children: [
                          for (var i = 0; i < _pStyles.length; i++)
                            GestureDetector(
                              onTap: () async {
                                await ChessProProfile.setPieceStyle(i);
                                setS(() {});
                              },
                              child: Container(
                                decoration: BoxDecoration(
                                  color: const Color(0x66000000),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: ChessProProfile.pieceStyle == i ? gold : const Color(0x33FFFFFF), width: ChessProProfile.pieceStyle == i ? 3 : 1.5),
                                ),
                                padding: const EdgeInsets.fromLTRB(4, 6, 4, 4),
                                child: Column(
                                  children: [
                                    Expanded(
                                      child: Center(
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          crossAxisAlignment: CrossAxisAlignment.end,
                                          children: [
                                            _PieceView(kKing, true, th, 26, style: i),
                                            const SizedBox(width: 2),
                                            _PieceView(kKnight, false, th, 26, style: i),
                                          ],
                                        ),
                                      ),
                                    ),
                                    Text(_pStyles[i].name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: ChessProProfile.pieceStyle == i ? const Color(0xFFFFE08A) : Colors.white70, fontWeight: FontWeight.w900, fontSize: 12)),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(_pt('رنگ صفحه', 'Board colours'), style: const TextStyle(color: Color(0xFFFFE08A), fontWeight: FontWeight.w900, fontSize: 14)),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          for (var i = 0; i < _themes.length; i++)
                            Expanded(
                              child: GestureDetector(
                                onTap: () async {
                                  await ChessProProfile.setTheme(i);
                                  setS(() {});
                                },
                                child: Container(
                                  margin: const EdgeInsets.symmetric(horizontal: 3),
                                  padding: const EdgeInsets.all(4),
                                  decoration: BoxDecoration(
                                    color: const Color(0x55000000),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: ChessProProfile.theme == i ? gold : const Color(0x33FFFFFF), width: ChessProProfile.theme == i ? 3 : 1.2),
                                  ),
                                  child: Column(
                                    children: [
                                      AspectRatio(
                                        aspectRatio: 1,
                                        child: Directionality(
                                          textDirection: TextDirection.ltr,
                                          child: Column(
                                            children: [
                                              for (var r = 0; r < 2; r++)
                                                Expanded(
                                                  child: Row(
                                                    children: [
                                                      for (var c = 0; c < 2; c++) Expanded(child: Container(color: (r + c).isEven ? _themes[i].light : _themes[i].dark)),
                                                    ],
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(_themes[i].name, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: TextStyle(color: ChessProProfile.theme == i ? const Color(0xFFFFE08A) : Colors.white70, fontWeight: FontWeight.w800, fontSize: 9.5, height: 1.2)),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFFC83A), foregroundColor: const Color(0xFF3A2000), padding: const EdgeInsets.symmetric(vertical: 12)),
                          onPressed: () => Navigator.of(ctx).pop(),
                          child: Text(_pt('تأیید', 'Done'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}

// ------------------------------------------------------------------ صفحهٔ شروع

class ChessProSetupPage extends StatefulWidget {
  const ChessProSetupPage({super.key, this.friend = false});
  final bool friend;

  @override
  State<ChessProSetupPage> createState() => _ChessProSetupPageState();
}

class _ChessProSetupPageState extends State<ChessProSetupPage> {
  late bool friend = widget.friend;
  bool ready = false;

  @override
  void initState() {
    super.initState();
    Future.wait<void>(<Future<void>>[ChessProProfile.load(), ChessStats.load(), GameFx.load(), GameEconomy.load()]).then((_) {
      if (mounted) setState(() => ready = true);
    });
  }

  Future<void> _edit(int i) async {
    await showChessProfileSheet(context, i);
    if (mounted) setState(() {});
  }

  void _play() {
    var humanWhite = ChessProProfile.side == 0;
    if (ChessProProfile.side == 1) humanWhite = Random().nextBool();
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => ChessProGamePage(vsBot: !friend, level: ChessProProfile.level, humanWhite: humanWhite)),
    );
  }

  Widget _sideTile(int v, Widget icon, String label) {
    final on = ChessProProfile.side == v;
    return Expanded(
      child: GestureDetector(
        onTap: () async {
          await ChessProProfile.setSide(v);
          if (mounted) setState(() {});
        },
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 5),
          padding: const EdgeInsets.fromLTRB(6, 8, 6, 6),
          decoration: BoxDecoration(
            color: const Color(0x55000000),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: on ? const Color(0xFFFFC83A) : const Color(0x33FFFFFF), width: on ? 3 : 1.5),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(height: 64, child: Center(child: icon)),
              const SizedBox(height: 4),
              Text(label, style: TextStyle(color: on ? const Color(0xFFFFE08A) : Colors.white70, fontWeight: FontWeight.w900, fontSize: 13)),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final th = _themes[ChessProProfile.theme % _themes.length];
    final lv = ChessProProfile.level;
    final games = ChessStats.wins + ChessStats.draws + ChessStats.losses;
    final rate = games == 0 ? 0 : (ChessStats.wins * 100 / games).round();
    return Directionality(
      textDirection: gDir,
      child: Scaffold(
        backgroundColor: const Color(0xFF03161C),
        body: Container(
          decoration: _screenBg(),
          child: SafeArea(
            child: LayoutBuilder(
              builder: (ctx, cons) {
                final w = min(cons.maxWidth, cons.maxHeight * 9 / 16);
                return Center(
                  child: SizedBox(
                    width: w,
                    height: cons.maxHeight,
                    child: Column(
                      children: [
                        _headerBar(
                          height: 128,
                          child: Stack(
                            children: [
                              Positioned(
                                top: 2,
                                left: 2,
                                child: IconButton(onPressed: () => Navigator.of(context).maybePop(), icon: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 26)),
                              ),
                              Positioned(top: 2, right: 2, child: gameFxAction(() {
                                if (mounted) setState(() {});
                              })),
                              Align(
                                alignment: Alignment.bottomCenter,
                                child: Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      _avatarBox(0),
                                      const Padding(
                                        padding: EdgeInsets.only(bottom: 26, left: 14, right: 14),
                                        child: Text('VS', style: TextStyle(color: Color(0xFFFFE08A), fontWeight: FontWeight.w900, fontSize: 22, shadows: <Shadow>[Shadow(color: Colors.black87, blurRadius: 6)])),
                                      ),
                                      _avatarBox(1),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                            child: Column(
                              children: [
                                Text(
                                  friend ? _pt('دو نفره روی یک گوشی', 'TWO PLAYERS') : _pt('بازی با ربات', 'PLAY VS COMPUTER'),
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 21, shadows: <Shadow>[Shadow(color: Colors.black87, blurRadius: 6)]),
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    _modeChip(false, Icons.smart_toy_rounded, _pt('ربات', 'Robot')),
                                    const SizedBox(width: 10),
                                    _modeChip(true, Icons.people_alt_rounded, _pt('دو نفره', '2 players')),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                _woodPanel(
                                  seed: 3,
                                  child: Column(
                                    children: [
                                      Text(friend ? _pt('رنگ ' + ChessProProfile.name(0), ChessProProfile.name(0) + ' plays') : _pt('بازی با رنگ', 'Play as'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
                                      const SizedBox(height: 8),
                                      Row(
                                        children: [
                                          _sideTile(0, _PieceView(kPawn, true, th, 44), _pt('سفید', 'White')),
                                          _sideTile(
                                            1,
                                            Row(mainAxisSize: MainAxisSize.min, children: [_PieceView(kPawn, true, th, 30), _PieceView(kPawn, false, th, 30)]),
                                            _pt('تصادفی', 'Random'),
                                          ),
                                          _sideTile(2, _PieceView(kPawn, false, th, 44), _pt('سیاه', 'Black')),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                if (!friend) ...<Widget>[
                                  const SizedBox(height: 12),
                                  _woodPanel(
                                    seed: 9,
                                    child: Column(
                                      children: [
                                        Text(_pt('سطح دشواری', 'Difficulty level'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
                                        const SizedBox(height: 6),
                                        Text('${_pn(lv)} - ${_levelName(lv)}', style: const TextStyle(color: Color(0xFFFFC83A), fontWeight: FontWeight.w900, fontSize: 20)),
                                        SliderTheme(
                                          data: SliderTheme.of(context).copyWith(
                                            activeTrackColor: const Color(0xFFFFC83A),
                                            inactiveTrackColor: const Color(0x66000000),
                                            thumbColor: const Color(0xFFFFB300),
                                            overlayColor: const Color(0x33FFC83A),
                                            trackHeight: 6,
                                          ),
                                          child: Directionality(
                                            textDirection: TextDirection.ltr,
                                            child: Slider(
                                              min: 1,
                                              max: 8,
                                              divisions: 7,
                                              value: lv.toDouble(),
                                              onChanged: (v) {
                                                ChessProProfile.setLevel(v.round());
                                                setState(() {});
                                              },
                                            ),
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
                                          decoration: BoxDecoration(color: const Color(0x55000000), borderRadius: BorderRadius.circular(8)),
                                          child: Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                                            children: [
                                              _stat(_pt('برد', 'Won'), '${_pn(ChessStats.wins)}'),
                                              _stat(_pt('مساوی', 'Draw'), '${_pn(ChessStats.draws)}'),
                                              _stat(_pt('باخت', 'Lost'), '${_pn(ChessStats.losses)}'),
                                              _stat(_pt('درصد برد', 'Win rate'), '${_pn(rate)}%'),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 12),
                                GestureDetector(
                                  onTap: () async {
                                    await showChessLookSheet(context);
                                    if (mounted) setState(() {});
                                  },
                                  child: _woodPanel(
                                    seed: 5,
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                    child: Row(
                                      children: [
                                        const Icon(Icons.palette_rounded, color: Color(0xFFFFE08A)),
                                        const SizedBox(width: 10),
                                        Expanded(child: Text(_pt('مدل مهره‌ها و رنگ صفحه', 'Piece style & board colours'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15))),
                                        Text(_pStyles[ChessProProfile.pieceStyle % _pStyles.length].name, style: const TextStyle(color: Color(0xFFFFC83A), fontWeight: FontWeight.w900, fontSize: 13)),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                GestureDetector(
                                  onTap: ready ? _play : null,
                                  child: Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.symmetric(vertical: 14),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(14),
                                      gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: <Color>[Color(0xFF7BE35A), Color(0xFF1F9A2A)]),
                                      border: Border.all(color: const Color(0xFFC6FFB0), width: 2),
                                      boxShadow: const <BoxShadow>[BoxShadow(color: Color(0x99000000), blurRadius: 8, offset: Offset(0, 4))],
                                    ),
                                    child: Center(
                                      child: Text(_pt('شروع بازی', 'PLAY NOW'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 24, shadows: <Shadow>[Shadow(color: Color(0xAA0B4A10), blurRadius: 4, offset: Offset(0, 2))])),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(_pt('روی عکس بازیکن‌ها بزنید تا نام و عکس را ویرایش کنید.', 'Tap a player photo to edit the name and picture.'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white54, fontSize: 12)),
                              ],
                            ),
                          ),
                        ),
                      ],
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

  Widget _avatarBox(int i) {
    return SizedBox(
      width: 96,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ChessAvatar(idx: i, size: 62, editBadge: true, onTap: () => _edit(i)),
          const SizedBox(height: 4),
          Text(ChessProProfile.name(i), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13, shadows: <Shadow>[Shadow(color: Colors.black87, blurRadius: 4)])),
        ],
      ),
    );
  }

  Widget _modeChip(bool isFriend, IconData icon, String label) {
    final on = friend == isFriend;
    return GestureDetector(
      onTap: () => setState(() => friend = isFriend),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: on ? const Color(0xFFFFC83A) : const Color(0x55000000),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFFFC83A), width: 1.5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: on ? const Color(0xFF3A2000) : const Color(0xFFFFE08A)),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(color: on ? const Color(0xFF3A2000) : const Color(0xFFFFE08A), fontWeight: FontWeight.w900, fontSize: 14)),
          ],
        ),
      ),
    );
  }

  Widget _stat(String k, String v) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(v, style: const TextStyle(color: Color(0xFFFFE08A), fontWeight: FontWeight.w900, fontSize: 15)),
        Text(k, style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w700)),
      ],
    );
  }
}

// ------------------------------------------------------------------ صفحهٔ بازی

Future<String?> _runBotPro(List<String> list, int level, int seed) => Isolate.run(() => chessBotPick(list, level, seed));

class ChessProGamePage extends StatefulWidget {
  const ChessProGamePage({super.key, required this.vsBot, required this.level, required this.humanWhite});
  final bool vsBot;
  final int level;
  final bool humanWhite;

  @override
  State<ChessProGamePage> createState() => _ChessProGamePageState();
}

class _ChessProGamePageState extends State<ChessProGamePage> {
  final Random _rnd = Random();
  ChessPos pos = ChessPos.start();
  List<String> mvs = <String>[];
  List<String> keys = <String>[];
  List<CMove> legal = <CMove>[];
  int? sel;
  int lastFrom = -1;
  int lastTo = -1;
  int hintFrom = -1;
  int hintTo = -1;
  int winner = -1; // ۰ سفید، ۱ سیاه، ۲ مساوی
  String endKey = '';
  bool thinking = false;
  bool reported = false;
  int gen = 0;
  late bool humanWhite = widget.humanWhite;

  bool get _flip => widget.vsBot && !humanWhite;
  int get _turnPlayer => (pos.white == humanWhite) ? 0 : 1;
  bool get _canAct => winner < 0 && !thinking && (!widget.vsBot || _turnPlayer == 0);
  bool _white(int player) => player == 0 ? humanWhite : !humanWhite;

  @override
  void initState() {
    super.initState();
    Future.wait<void>(<Future<void>>[ChessProProfile.load(), GameFx.load(), GameEconomy.load(), ChessStats.load()]).then((_) {
      if (mounted) setState(() {});
    });
    _newGame(first: true);
  }

  @override
  void dispose() {
    gen++;
    super.dispose();
  }

  void _newGame({bool first = false}) {
    gen++;
    pos = ChessPos.start();
    mvs = <String>[];
    keys = <String>[pos.key];
    legal = chLegal(pos);
    sel = null;
    lastFrom = -1;
    lastTo = -1;
    hintFrom = -1;
    hintTo = -1;
    winner = -1;
    endKey = '';
    thinking = false;
    reported = false;
    if (!first) setState(() {});
    if (widget.vsBot && !humanWhite) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _botMove();
      });
    }
  }

  Future<void> _restart() async {
    final ok = mvs.isEmpty || winner >= 0 || await _confirm(_pt('بازی از اول شروع شود؟', 'Restart the game?'));
    if (ok && mounted) _newGame();
  }

  Future<bool> _confirm(String text) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: gDir,
        child: AlertDialog(
          backgroundColor: const Color(0xFF3A2312),
          content: Text(text, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(_pt('خیر', 'No'), style: const TextStyle(color: Colors.white70))),
            FilledButton(style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFFC83A), foregroundColor: const Color(0xFF3A2000)), onPressed: () => Navigator.of(ctx).pop(true), child: Text(_pt('بله', 'Yes'), style: const TextStyle(fontWeight: FontWeight.w900))),
          ],
        ),
      ),
    );
    return r == true;
  }

  void _playMove(CMove m) {
    final capture = pos.b[m.to] != 0 || m.ep;
    pos = chApply(pos, m);
    mvs.add(m.uci);
    keys.add(pos.key);
    lastFrom = m.from;
    lastTo = m.to;
    hintFrom = -1;
    hintTo = -1;
    sel = null;
    if (capture) {
      GameFx.hit();
    } else {
      GameFx.move();
    }
    _checkEnd();
    setState(() {});
    if (widget.vsBot && winner < 0 && _turnPlayer == 1) _botMove();
  }

  void _checkEnd() {
    if (winner >= 0) return;
    legal = chLegal(pos);
    var w = -1;
    var k = '';
    if (legal.isEmpty) {
      if (chInCheck(pos)) {
        w = pos.white ? 1 : 0;
        k = 'mate';
      } else {
        w = 2;
        k = 'stalemate';
      }
    } else if (chInsufficient(pos)) {
      w = 2;
      k = 'insuff';
    } else if (pos.half >= 100) {
      w = 2;
      k = 'fifty';
    } else if (keys.where((x) => x == pos.key).length >= 3) {
      w = 2;
      k = 'rep';
    }
    if (w >= 0) {
      winner = w;
      endKey = k;
      sel = null;
      thinking = false;
      gen++;
      GameFx.win();
      _finish();
    }
  }

  String _endText() {
    switch (endKey) {
      case 'mate':
        return _pt('کیش و مات', 'Checkmate');
      case 'stalemate':
        return _pt('پات (مساوی)', 'Stalemate');
      case 'insuff':
        return _pt('مهرهٔ کافی برای مات نیست', 'Insufficient material');
      case 'fifty':
        return _pt('قانون ۵۰ حرکت', '50-move rule');
      case 'rep':
        return _pt('تکرار سه‌باره', 'Threefold repetition');
    }
    return '';
  }

  int get _humanColor => humanWhite ? 0 : 1;

  Future<void> _finish() async {
    if (reported) return;
    reported = true;
    int gained = 0;
    int delta = 0;
    try {
      if (widget.vsBot) {
        final res = winner == 2 ? 'draw' : (winner == _humanColor ? 'win' : 'loss');
        delta = await ChessStats.record(mode: 'bot_${_tier(widget.level)}', opp: '', result: res, moves: mvs.length);
        gained = await GameWallet.instance.reportOffline(res, _tier(widget.level));
      } else {
        await ChessStats.record(mode: 'local', opp: '', result: winner == 2 ? 'draw' : 'win', moves: mvs.length);
        gained = await GameWallet.instance.reportOffline('win', 'local');
      }
    } catch (_) {}
    if (!mounted) return;
    await Future<void>.delayed(const Duration(milliseconds: 700));
    if (!mounted) return;
    _showEnd(gained, delta);
  }

  void _showEnd(int gained, int delta) {
    String title;
    if (winner == 2) {
      title = _pt('مساوی', 'Draw');
    } else {
      final p = _white(0) == (winner == 0) ? 0 : 1;
      if (widget.vsBot) {
        title = p == 0 ? _pt('${ChessProProfile.name(0)} برد! 🏆', '${ChessProProfile.name(0)} wins! 🏆') : _pt('${ChessProProfile.name(1)} برد', '${ChessProProfile.name(1)} wins');
      } else {
        title = _pt('${ChessProProfile.name(p)} برد! 🏆', '${ChessProProfile.name(p)} wins! 🏆');
      }
    }
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Directionality(
        textDirection: gDir,
        child: AlertDialog(
          backgroundColor: const Color(0xFF3A2312),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: Color(0xFFFFC83A), width: 2)),
          title: Text(title, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFFFE08A), fontWeight: FontWeight.w900, fontSize: 22)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_endText(), style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
              if (gained > 0) Padding(padding: const EdgeInsets.only(top: 8), child: Text('+${_pn(gained)} 🪙', style: const TextStyle(color: Color(0xFFFFC83A), fontWeight: FontWeight.w900, fontSize: 20))),
              if (widget.vsBot && delta != 0) Padding(padding: const EdgeInsets.only(top: 6), child: Text('${_pt('امتیاز', 'Rating')}: ${ChessStats.rating} (${delta > 0 ? '+' : ''}$delta)', style: TextStyle(color: delta < 0 ? const Color(0xFFFF8A80) : const Color(0xFF69F0AE), fontWeight: FontWeight.w800))),
            ],
          ),
          actionsAlignment: MainAxisAlignment.center,
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                Navigator.of(context).maybePop();
              },
              child: Text(_pt('بازگشت', 'Back'), style: const TextStyle(color: Colors.white70)),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF2EA84A), foregroundColor: Colors.white),
              onPressed: () {
                Navigator.of(ctx).pop();
                _newGame();
              },
              child: Text(_pt('بازی دوباره', 'Play again'), style: const TextStyle(fontWeight: FontWeight.w900)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _botMove() async {
    if (thinking || winner >= 0) return;
    final g = gen;
    thinking = true;
    if (mounted) setState(() {});
    final list = List<String>.of(mvs);
    final cfg = _levelCfg(widget.level);
    final t0 = DateTime.now().millisecondsSinceEpoch;
    String? u;
    if (cfg.rnd > 0 && _rnd.nextDouble() < cfg.rnd && legal.isNotEmpty) {
      u = legal[_rnd.nextInt(legal.length)].uci;
    } else {
      try {
        u = await _runBotPro(list, cfg.engine, _rnd.nextInt(1 << 30));
      } catch (_) {
        u = chessBotPick(list, cfg.engine, _rnd.nextInt(1 << 30));
      }
    }
    final wait = 600 - (DateTime.now().millisecondsSinceEpoch - t0);
    if (wait > 0) await Future<void>.delayed(Duration(milliseconds: wait));
    if (!mounted || g != gen) return;
    thinking = false;
    final m = u == null ? null : chFind(pos, u);
    if (m == null) {
      setState(() {});
      return;
    }
    _playMove(m);
  }

  Future<int?> _askPromo() {
    final th = _themes[ChessProProfile.theme % _themes.length];
    final white = pos.white;
    return showDialog<int>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: gDir,
        child: AlertDialog(
          backgroundColor: const Color(0xFF3A2312),
          title: Text(_pt('ارتقای پیاده به…', 'Promote to…'), style: const TextStyle(color: Color(0xFFFFE08A), fontWeight: FontWeight.w900)),
          content: Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            children: [
              for (final t in const <int>[kQueen, kRook, kBishop, kKnight])
                GestureDetector(
                  onTap: () => Navigator.of(ctx).pop(t),
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(color: const Color(0x44000000), borderRadius: BorderRadius.circular(10)),
                    child: _PieceView(t, white, th, 44),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _tap(int idx) async {
    if (!_canAct) return;
    final p = pos.b[idx];
    final own = pos.white ? p > 0 : p < 0;
    final s0 = sel;
    if (s0 != null) {
      final cand = legal.where((m) => m.from == s0 && m.to == idx).toList();
      if (cand.isNotEmpty) {
        var m = cand.first;
        if (cand.length > 1) {
          final pc = await _askPromo();
          if (pc == null || !mounted) return;
          m = cand.firstWhere((x) => x.promo == pc, orElse: () => cand.first);
        }
        if (!_canAct) return;
        _playMove(m);
        return;
      }
    }
    setState(() => sel = (own && sel != idx && legal.any((m) => m.from == idx)) ? idx : null);
  }

  bool get _canUndo => winner < 0 && !thinking && mvs.length >= (widget.vsBot ? 2 : 1);

  Future<void> _undo() async {
    if (!_canUndo) return;
    if (!await GameEconomy.pay(context, GameEconomy.undoCost, _pt('بازگشت به حرکت قبل', 'Undo move'))) return;
    if (!mounted || !_canUndo) return;
    final n = widget.vsBot ? 2 : 1;
    final nm = List<String>.of(mvs)..removeRange(mvs.length - n, mvs.length);
    final nk = <String>[];
    final np = chReplay(nm, keys: nk);
    if (np == null) return;
    setState(() {
      gen++;
      mvs = nm;
      keys = nk;
      pos = np;
      legal = chLegal(pos);
      sel = null;
      lastFrom = -1;
      lastTo = -1;
      hintFrom = -1;
      hintTo = -1;
    });
  }

  Future<void> _hint() async {
    if (!_canAct) return;
    if (!await GameEconomy.pay(context, GameEconomy.hintCost, _pt('راهنمای بهترین حرکت', 'Best move hint'))) return;
    final list = List<String>.of(mvs);
    String? u;
    try {
      u = await _runBotPro(list, 2, _rnd.nextInt(1 << 30));
    } catch (_) {
      u = chessBotPick(list, 2, _rnd.nextInt(1 << 30));
    }
    if (!mounted || u == null || list.length != mvs.length) return;
    final m = chFind(pos, u);
    if (m == null) return;
    setState(() {
      hintFrom = m.from;
      hintTo = m.to;
      sel = m.from;
    });
  }

  Future<void> _openLook() async {
    await showChessLookSheet(context);
    if (mounted) setState(() {});
  }

  Future<void> _edit(int i) async {
    await showChessProfileSheet(context, i);
    if (mounted) setState(() {});
  }

  String _capText(bool byWhite) {
    final counts = List<int>.filled(7, 0);
    for (final v in pos.b) {
      if (v != 0 && ((v > 0) != byWhite)) counts[v.abs()]++;
    }
    final sb = StringBuffer();
    for (final t in const <int>[kQueen, kRook, kBishop, kKnight, kPawn]) {
      for (var i = 0; i < _init[t] - counts[t]; i++) {
        sb.write(_glyph[t]);
      }
    }
    return sb.toString();
  }

  String _status() {
    if (winner >= 0) {
      if (winner == 2) return '${_pt('مساوی', 'Draw')} · ${_endText()}';
      final p = _white(0) == (winner == 0) ? 0 : 1;
      return '${ChessProProfile.name(p)} ${_pt('برد', 'wins')} · ${_endText()}';
    }
    final name = ChessProProfile.name(_turnPlayer);
    if (thinking) return _pt('$name فکر می‌کند…', '$name is thinking…');
    final chk = chInCheck(pos) ? ' · ${_pt('کیش!', 'Check!')}' : '';
    return '${_pt('نوبت', 'Turn:')} $name$chk';
  }

  Widget _playerBox(int i) {
    final active = winner < 0 && _turnPlayer == i;
    final white = _white(i);
    final cap = _capText(white);
    return SizedBox(
      width: 98,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ChessAvatar(idx: i, size: 58, active: active, editBadge: true, onTap: () => _edit(i)),
          const SizedBox(height: 3),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 10, height: 10, decoration: BoxDecoration(color: white ? Colors.white : const Color(0xFF1B1B1B), shape: BoxShape.circle, border: Border.all(color: Colors.white70, width: 1))),
              const SizedBox(width: 4),
              Flexible(child: Text(ChessProProfile.name(i), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13, shadows: <Shadow>[Shadow(color: Colors.black87, blurRadius: 4)]))),
            ],
          ),
          SizedBox(
            height: 16,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Text(cap, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFFFFE9B0), fontSize: 12, height: 1.2)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _roundBtn(IconData icon, String label, VoidCallback? onTap, {int cost = 0, double d = 56}) {
    final on = onTap != null;
    return GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: on ? 1 : 0.45,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: d,
              height: d,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const RadialGradient(center: Alignment(-0.3, -0.4), colors: <Color>[Color(0xFFE79A45), Color(0xFF8A4310)]),
                border: Border.all(color: const Color(0xFFFFC74D), width: 3),
                boxShadow: const <BoxShadow>[BoxShadow(color: Color(0x99000000), blurRadius: 8, offset: Offset(0, 4))],
              ),
              child: Icon(icon, color: const Color(0xFFFFE9A8), size: d * 0.5),
            ),
            const SizedBox(height: 3),
            Text(cost > 0 ? '$label · ${_pn(cost)}🪙' : label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 11.5)),
          ],
        ),
      ),
    );
  }

  Widget _matBar() {
    const vals = <int>[0, 1, 3, 3, 5, 9, 0];
    var wm = 0;
    var bm = 0;
    for (final v in pos.b) {
      if (v == 0) continue;
      if (v > 0) {
        wm += vals[v.abs()];
      } else {
        bm += vals[v.abs()];
      }
    }
    final diff = wm - bm;
    final txt = diff == 0 ? _pt('مساوی', 'Equal') : '${diff > 0 ? _pt('سفید', 'White') : _pt('سیاه', 'Black')} +${_pn(diff.abs())}';
    return SizedBox(
      height: 40,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Container(
                    height: 12,
                    decoration: BoxDecoration(border: Border.all(color: const Color(0x66FFC83A), width: 1), borderRadius: BorderRadius.circular(8)),
                    child: Row(
                      children: [
                        Expanded(flex: max(1, wm), child: Container(color: const Color(0xFFF3E3C3))),
                        Expanded(flex: max(1, bm), child: Container(color: const Color(0xFF2B2B33))),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text('⚖ $txt', style: const TextStyle(color: Color(0xFFFFE9B0), fontWeight: FontWeight.w900, fontSize: 13)),
          ],
        ),
      ),
    );
  }

  Widget _moveStrip() {
    final items = mvs.reversed.toList();
    return SizedBox(
      height: 48,
      child: items.isEmpty
          ? Center(child: Text(_pt('اولین حرکت را انجام دهید', 'Make your first move'), style: const TextStyle(color: Colors.white54, fontWeight: FontWeight.w700, fontSize: 13)))
          : Directionality(
              textDirection: TextDirection.ltr,
              child: ListView.builder(
                reverse: true,
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: items.length,
                itemBuilder: (c, i) {
                  final u = items[i];
                  final n = mvs.length - i;
                  final txt = u.length >= 4 ? '${u.substring(0, 2)}→${u.substring(2, 4)}' : u;
                  return Container(
                    margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: i == 0 ? const Color(0xFFFFC83A) : const Color(0x44000000),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0x66FFC83A), width: 1),
                    ),
                    child: Center(child: Text('$n. $txt', style: TextStyle(color: i == 0 ? const Color(0xFF3A2000) : Colors.white70, fontWeight: FontWeight.w900, fontSize: 12.5))),
                  );
                },
              ),
            ),
    );
  }

  Widget _board(double bw) {
    final th = _themes[ChessProProfile.theme % _themes.length];
    final sz = bw / 8;
    final frame = bw * 0.035;
    final topPad = sz * _topRatio();
    final dests = <int>{};
    final s0 = sel;
    if (s0 != null && _canAct) {
      for (final m in legal) {
        if (m.from == s0) dests.add(m.to);
      }
    }
    final kingSq = chInCheck(pos) ? chKingSq(pos.b, pos.white) : -1;
    final flip = _flip;
    final pw = sz * 0.94 * _pStyles[ChessProProfile.pieceStyle % _pStyles.length].scale;
    final pieces = <Widget>[];
    for (var rr = 0; rr < 8; rr++) {
      for (var cc = 0; cc < 8; cc++) {
        final r = flip ? 7 - rr : rr;
        final f = flip ? 7 - cc : cc;
        final idx = r * 8 + f;
        final v = pos.b[idx];
        if (v == 0) continue;
        final type = v.abs();
        final ph = pw * kPieceH[type] / 100;
        Widget pv = _PieceView(type, v > 0, th, pw);
        if (idx == lastTo && lastFrom >= 0) {
          final fr = flip ? 7 - lastFrom ~/ 8 : lastFrom ~/ 8;
          final fc = flip ? 7 - lastFrom % 8 : lastFrom % 8;
          final dx = (fc - cc) * sz;
          final dy = (fr - rr) * sz;
          pv = TweenAnimationBuilder<double>(
            key: ValueKey<int>(mvs.length),
            tween: Tween<double>(begin: 1, end: 0),
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            builder: (c, t, child) => Transform.translate(offset: Offset(dx * t, dy * t - sin(t * pi) * sz * 0.25), child: child),
            child: pv,
          );
        }
        pieces.add(Positioned(left: cc * sz + (sz - pw) / 2, top: rr * sz + sz * 0.93 - ph, width: pw, height: ph, child: pv));
      }
    }
    final side = bw + 2 * frame;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: SizedBox(
        width: side,
        height: side + topPad,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 0,
              top: topPad,
              width: side,
              height: side,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: _lt(th.frame, 0.3), width: 1.5),
                  boxShadow: const <BoxShadow>[BoxShadow(color: Color(0xAA000000), blurRadius: 14, offset: Offset(0, 8))],
                ),
                child: ClipRRect(borderRadius: BorderRadius.circular(7), child: CustomPaint(painter: _WoodPainter(21, _lt(th.frame, 0.12), _dk(th.frame, 0.25)))),
              ),
            ),
            Positioned(
              left: frame,
              top: topPad + frame,
              width: bw,
              height: bw,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) {
                  final c = (d.localPosition.dx / sz).floor().clamp(0, 7);
                  final r = (d.localPosition.dy / sz).floor().clamp(0, 7);
                  _tap((flip ? 7 - r : r) * 8 + (flip ? 7 - c : c));
                },
                child: CustomPaint(
                  painter: _BoardPainter(
                    theme: th,
                    flip: flip,
                    board: pos.b,
                    sel: sel ?? -1,
                    lastFrom: lastFrom,
                    lastTo: lastTo,
                    hintFrom: hintFrom,
                    hintTo: hintTo,
                    kingSq: kingSq,
                    dests: dests,
                  ),
                ),
              ),
            ),
            Positioned(
              left: frame,
              top: topPad + frame,
              width: bw,
              height: bw,
              child: IgnorePointer(child: Stack(clipBehavior: Clip.none, children: pieces)),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lv = widget.level;
    final topIn = MediaQuery.of(context).padding.top;
    return Directionality(
      textDirection: gDir,
      child: Scaffold(
        backgroundColor: const Color(0xFF03161C),
        body: Container(
          decoration: _screenBg(),
          child: SafeArea(
            top: false,
            child: LayoutBuilder(
              builder: (ctx, cons) {
                final w = min(cons.maxWidth, cons.maxHeight * 9 / 16);
                final h = cons.maxHeight;
                final hh = max(112.0, min(160.0, (h - topIn) * 0.19));
                final bottomH = max(92.0, min(116.0, h * 0.115));
                const statusH = 34.0;
                final hk = 1.07 + _topRatio() / 8;
                final avail = h - hh - topIn - bottomH - statusH - 6;
                final bwW = (w - 16) / 1.07;
                final leftover = avail - bwW * hk;
                final showMat = leftover >= 100;
                final showStrip = leftover >= 52;
                final extra = (showMat ? 40.0 : 0.0) + (showStrip ? 48.0 : 0.0);
                final bw = max(120.0, min(bwW, (avail - extra) / hk));
                final btnD = bottomH >= 104 ? 62.0 : 56.0;
                return Center(
                  child: SizedBox(
                    width: w,
                    height: h,
                    child: Column(
                      children: [
                        _headerBar(
                          height: hh + topIn,
                          child: Padding(
                            padding: EdgeInsets.only(top: topIn),
                            child: Stack(
                              children: [
                                Positioned(
                                  top: 0,
                                  left: 0,
                                  child: IconButton(onPressed: () => Navigator.of(context).maybePop(), icon: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 26)),
                                ),
                                Positioned(top: 0, right: 0, child: gameFxAction(() {
                                  if (mounted) setState(() {});
                                })),
                                Align(
                                  alignment: Alignment.bottomCenter,
                                  child: Padding(
                                    padding: const EdgeInsets.only(bottom: 6),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        _playerBox(0),
                                        Expanded(
                                          child: Padding(
                                            padding: const EdgeInsets.only(bottom: 22),
                                            child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                if (widget.vsBot) ...<Widget>[
                                                  Text('${_pt('سطح', 'LEVEL')} ${_pn(lv)}', style: const TextStyle(color: Color(0xFFFFC83A), fontWeight: FontWeight.w900, fontSize: 16, shadows: <Shadow>[Shadow(color: Colors.black87, blurRadius: 4)])),
                                                  Text(_levelName(lv), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 14, shadows: <Shadow>[Shadow(color: Colors.black87, blurRadius: 4)])),
                                                ] else
                                                  Text(_pt('دو نفره', 'TWO PLAYERS'), style: const TextStyle(color: Color(0xFFFFC83A), fontWeight: FontWeight.w900, fontSize: 15, shadows: <Shadow>[Shadow(color: Colors.black87, blurRadius: 4)])),
                                                const SizedBox(height: 2),
                                                const Text('VS', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w900, fontSize: 13)),
                                              ],
                                            ),
                                          ),
                                        ),
                                        _playerBox(1),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        SizedBox(
                          height: statusH,
                          child: Center(child: Text(_status(), maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFFFE08A), fontWeight: FontWeight.w900, fontSize: 15))),
                        ),
                        if (showMat) _matBar(),
                        Expanded(child: Center(child: _board(bw))),
                        if (showStrip) _moveStrip(),
                        SizedBox(
                          height: bottomH,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              _roundBtn(Icons.refresh_rounded, _pt('شروع دوباره', 'RESTART'), _restart, d: btnD),
                              _roundBtn(Icons.palette_rounded, _pt('تنظیمات', 'SETTINGS'), _openLook, d: btnD),
                              _roundBtn(Icons.undo_rounded, _pt('بازگشت', 'UNDO'), _canUndo ? _undo : null, cost: GameEconomy.undoCost, d: btnD),
                              _roundBtn(Icons.lightbulb_rounded, _pt('راهنما', 'HINT'), _canAct ? _hint : null, cost: GameEconomy.hintCost, d: btnD),
                            ],
                          ),
                        ),
                      ],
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
