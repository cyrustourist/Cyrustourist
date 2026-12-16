import 'dart:math';
import 'dart:ui' show Offset;

/// شکل‌های مختلف تختهٔ منچ.
///
/// همهٔ مختصات روی شبکهٔ ۱۵×۱۵ (واحد خانه) هستند و تخته می‌تواند روی صفحهٔ ۹:۱۶ کشیده شود.
/// منطق بازی فقط به این‌ها نیاز دارد: تعداد خانه‌های مسیر [n] (مضرب ۴)، طول ستون پایانی [laneLen]
/// و جای هر خانه. پیشروی مهره: ۰ = در خانه، ۱..n-1 = مسیر اصلی، n..fin-1 = ستون پایانی، fin = رسیده.
///
/// تخته‌ی کلاسیک همان صلیب ۵۲ خانه‌ای قبلی است (n = 52، laneLen = 5، fin = 57).
class LudoLayout {
  LudoLayout({
    required this.id,
    required this.fa,
    required this.en,
    required this.price,
    required this.track,
    required this.lane,
    required this.safe,
    required this.cellR,
    required this.laneR,
    this.yardK = 1.0,
    this.cross = false,
    this.crossHalf = 7.15,
    this.outline = const <Offset>[],
    this.plateW = 1.0,
    this.vk = 1.0,
    this.scene = 0,
  });

  final String id;
  final String fa;
  final String en;
  final int price;

  /// جای خانه‌های مسیر اصلی؛ خانهٔ شروعِ صندلی k شمارهٔ k*quarter است.
  final List<Offset> track;

  /// چهار ستون پایانی (برای صندلی ۰ تا ۳)، هر کدام laneLen خانه از بیرون به مرکز.
  final List<List<Offset>> lane;

  /// خانه‌های امن (شمارهٔ خانه در مسیر).
  final Set<int> safe;

  /// شعاع خانه‌های مسیر و ستون پایانی (واحد خانه).
  final double cellR;
  final double laneR;

  /// اندازهٔ خانهٔ شروع نسبت به حالت کلاسیک (۱ = مربع ۶×۶ گوشه).
  final double yardK;

  /// true = صفحهٔ روشنِ صلیبی؛ وگرنه چندضلعیِ [outline] با ضخامت [plateW] کشیده می‌شود.
  final bool cross;
  final double crossHalf;
  final List<Offset> outline;
  final double plateW;

  /// فشردگی عمودی مسیر روی صفحه (فقط ظاهر) تا بالا و پایین برای منظره جا باز شود.
  final double vk;

  /// ۰ = بدون منظره، ۱ = دریا و جنگل، ۲ = جنگل و کوه.
  final int scene;

  int get n => track.length;
  int get quarter => track.length ~/ 4;
  int get laneLen => lane[0].length;
  int get fin => n + laneLen;

  /// گوشهٔ بالا-چپِ مربعِ خانهٔ شروع برای جایگاه pos روی صفحه (۰ بالا-چپ، ۱ بالا-راست، ۲ پایین-راست، ۳ پایین-چپ).
  Offset yardOrigin(int pos) {
    final e = 15 - 6 * yardK;
    switch (pos) {
      case 0:
        return Offset.zero;
      case 1:
        return Offset(e, 0);
      case 2:
        return Offset(e, e);
      default:
        return Offset(0, e);
    }
  }
}

class LudoLayouts {
  LudoLayouts._();

  static const List<int> prices = <int>[0, 80, 250, 450, 600, 0, 0];

  static final LudoLayout classic = _cross(
    id: 'classic', fa: 'کلاسیک صلیبی', en: 'Classic cross', price: 0, arm: 6,
  );
  static final LudoLayout shortCross = _cross(
    id: 'short', fa: 'مسیر کوتاه', en: 'Short track', price: 80, arm: 4,
  );
  static final LudoLayout star = _radial(
    id: 'star', fa: 'ستاره‌ای', en: 'Star', price: 250, curve: _starCurve(),
  );
  static final LudoLayout mountain = _radial(
    id: 'mountain', fa: 'مسیر کوه', en: 'Mountain path', price: 450, curve: _polar(_mountainR),
  );
  static final LudoLayout jungle = _radial(
    id: 'jungle', fa: 'مسیر جنگل', en: 'Jungle trail', price: 600, curve: _polar(_jungleR),
  );

  static final LudoLayout beach = _radial(
    id: 'beach', fa: 'ساحل و دریا', en: 'Beach and sea', price: 0, curve: _polar(_roundR), scene: 1,
  );
  static final LudoLayout woods = _radial(
    id: 'woods', fa: 'جنگل سبز', en: 'Green forest', price: 0, curve: _polar(_roundR), scene: 2,
  );

  /// ترتیب نمایش در فروشگاه.
  static final List<LudoLayout> all = <LudoLayout>[classic, shortCross, star, mountain, jungle, beach, woods];

  static LudoLayout byId(String id) {
    for (final l in all) {
      if (l.id == id) return l;
    }
    return classic;
  }

  // ------------------------------------------------------------ صلیبی (کلاسیک و کوتاه)

  static LudoLayout _cross({required String id, required String fa, required String en, required int price, required int arm}) {
    final g = 2 * arm + 3; // اندازهٔ شبکه
    final m = arm + 1; // ردیف/ستون میانی
    final s = (15 - g) ~/ 2; // جابه‌جایی تا مرکز روی (۷٫۵، ۷٫۵) بماند
    // یک چهارم مسیر (برای صندلی ۰): [ردیف، ستون]
    final base = <List<int>>[];
    for (var c = 1; c <= arm - 1; c++) {
      base.add(<int>[m - 1, c]);
    }
    for (var r = arm - 1; r >= 0; r--) {
      base.add(<int>[r, m - 1]);
    }
    base.add(<int>[0, m]);
    base.add(<int>[0, m + 1]);
    List<int> rot(List<int> p) => <int>[p[1], g - 1 - p[0]]; // ۹۰ درجه ساعتگرد
    final track = <Offset>[];
    for (var k = 0; k < 4; k++) {
      for (final b in base) {
        var p = b;
        for (var t = 0; t < k; t++) {
          p = rot(p);
        }
        track.add(Offset(p[1] + s + 0.5, p[0] + s + 0.5));
      }
    }
    final lane = <List<Offset>>[];
    for (var k = 0; k < 4; k++) {
      final row = <Offset>[];
      for (var c = 1; c <= arm - 1; c++) {
        var p = <int>[m, c];
        for (var t = 0; t < k; t++) {
          p = rot(p);
        }
        row.add(Offset(p[1] + s + 0.5, p[0] + s + 0.5));
      }
      lane.add(row);
    }
    final q = track.length ~/ 4;
    return LudoLayout(
      id: id, fa: fa, en: en, price: price,
      track: track, lane: lane,
      safe: _safeSet(track.length, q),
      cellR: 0.4, laneR: 0.4, yardK: 1.0,
      cross: true, crossHalf: 7.5 - (s + 0.35),
    );
  }

  static Set<int> _safeSet(int n, int q) {
    final extra = (q * 8 / 13).round();
    return <int>{for (var k = 0; k < 4; k++) ...<int>[k * q, (k * q + extra) % n]};
  }

  // ------------------------------------------------------------ ستاره‌ای و حلقه‌های ارگانیک

  static const double _tip = 6.8;

  /// چندضلعیِ ستارهٔ چهارپر؛ از نوک چپ ساعتگرد.
  static List<Offset> _starCurve() {
    const c = 7.5;
    final notch = 4.4 / sqrt2; // فاصلهٔ فرورفتگی‌های قطری از مرکز در هر محور
    return <Offset>[
      Offset(c - _tip, c),
      Offset(c - notch, c - notch),
      Offset(c, c - _tip),
      Offset(c + notch, c - notch),
      Offset(c + _tip, c),
      Offset(c + notch, c + notch),
      Offset(c, c + _tip),
      Offset(c - notch, c + notch),
    ];
  }

  /// منحنی قطبی r(θ) که از نوک چپ (θ = π) ساعتگرد نمونه‌برداری می‌شود.
  static List<Offset> _polar(double Function(double th) r) {
    const steps = 720;
    final out = <Offset>[];
    for (var j = 0; j < steps; j++) {
      final th = pi + 2 * pi * j / steps;
      final rr = r(th);
      out.add(Offset(7.5 + rr * cos(th), 7.5 + rr * sin(th)));
    }
    return out;
  }

  /// فاصلهٔ زاویه‌ای از نزدیک‌ترین محور (۰ تا ۴۵ درجه).
  static double _axisDist(double th) {
    final quarter = pi / 2;
    var a = th % quarter;
    if (a < 0) a += quarter;
    return min(a, quarter - a);
  }

  static double _interp(List<List<double>> pts, double deg) {
    for (var i = 0; i < pts.length - 1; i++) {
      if (deg <= pts[i + 1][0]) {
        final t = (deg - pts[i][0]) / (pts[i + 1][0] - pts[i][0]);
        return pts[i][1] + (pts[i + 1][1] - pts[i][1]) * t;
      }
    }
    return pts.last[1];
  }

  /// قله‌های دندانه‌دار کوه: نوک روی محور، فرورفتگی روی قطر.
  static double _mountainR(double th) {
    const prof = <List<double>>[
      <double>[0, 6.8],
      <double>[7, 5.2],
      <double>[14, 6.1],
      <double>[22, 4.9],
      <double>[30, 5.5],
      <double>[38, 4.5],
      <double>[45, 4.4],
    ];
    return _interp(prof, _axisDist(th) * 180 / pi);
  }

  /// برگ‌های نرم جنگل.
  static double _jungleR(double th) => 5.5 + 1.1 * cos(4 * th) + 0.2 * cos(8 * th);

  /// حلقهٔ گرد برای تخته‌های منظره‌دار.
  static double _roundR(double th) => 5.7 + 1.0 * cos(4 * th);

  static LudoLayout _radial({required String id, required String fa, required String en, required int price, required List<Offset> curve, int n = 52, int scene = 0}) {
    final m = curve.length;
    final cum = <double>[0];
    for (var i = 0; i < m; i++) {
      cum.add(cum.last + (curve[(i + 1) % m] - curve[i]).distance);
    }
    final total = cum.last;
    // خانهٔ n-2 روی نوک چپ می‌افتد (همان جایی که ستون پایانیِ صندلی ۰ شروع می‌شود)
    final track = <Offset>[];
    for (var i = 0; i < n; i++) {
      final target = ((i + 2) % n) * total / n;
      var s = 0;
      while (s < m - 1 && cum[s + 1] < target) {
        s++;
      }
      final len = cum[s + 1] - cum[s];
      final t = len <= 0 ? 0.0 : (target - cum[s]) / len;
      final a = curve[s];
      final b = curve[(s + 1) % m];
      track.add(Offset(a.dx + (b.dx - a.dx) * t, a.dy + (b.dy - a.dy) * t));
    }
    final q = n ~/ 4;
    const c = Offset(7.5, 7.5);
    final lane = <List<Offset>>[];
    for (var k = 0; k < 4; k++) {
      final tip = track[(k * q - 2 + n) % n];
      final d = (c - tip).distance;
      final ux = (c.dx - tip.dx) / d;
      final uy = (c.dy - tip.dy) / d;
      lane.add(<Offset>[for (var i = 1; i <= 5; i++) Offset(tip.dx + ux * 0.95 * i, tip.dy + uy * 0.95 * i)]);
    }
    final spacing = total / n;
    return LudoLayout(
      id: id, fa: fa, en: en, price: price,
      track: track, lane: lane,
      safe: _safeSet(n, q),
      cellR: spacing * 0.42, laneR: min(0.42, spacing * 0.5),
      yardK: 0.62,
      outline: curve, plateW: spacing * 1.25,
      vk: scene == 0 ? 1.0 : 0.65, scene: scene,
    );
  }
}
