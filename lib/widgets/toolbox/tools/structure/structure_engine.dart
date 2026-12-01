import 'dart:math' as math;

/// ===============================================================
/// موتور محاسبهٔ برآورد مصالح سازهٔ فلزی و بتنی (بدون وابستگی به Flutter)
///
/// • فقط «برآورد مقادیر مصالح» (وزن، حجم، متراژ، قیمت) است؛
///   طراحی و کنترل ایمنی سازه نیست و باید مهندس محاسب تأیید کند.
/// • هیچ ضریب طراحی یا بارگذاری در این فایل فرض نشده است.
/// • چگالی فولاد ۷۸۵۰ kg/m³؛ جدول وزن مقاطع: مقادیر اسمی استاندارد.
/// • همهٔ فرمول‌ها در توضیح هر تابع آمده و با تست واحد کنترل می‌شوند.
/// ===============================================================

const double kSteelDensity = 7850.0; // kg/m³

/// وزن هر متر میلگرد گرد (kg/m) = π/4 · d² · 7850 / 10⁶  (d بر حسب mm)
double rebarKgPerM(double dMm) => math.pi / 4.0 * dMm * dMm * kSteelDensity / 1e6;

/// وزن هر متر برای هر mm² سطح مقطع فولاد (kg/m) = 0.00785
const double kKgPerMPerMm2 = kSteelDensity / 1e6;

// ------------------------------------------------------------------ جدول مقاطع

class SectionRow {
  const SectionRow(this.label, this.kgm);
  final String label;
  final double kgm;
}

const Map<String, List<SectionRow>> kSectionTables = <String, List<SectionRow>>{
  'IPE': <SectionRow>[SectionRow('80', 6.0), SectionRow('100', 8.1), SectionRow('120', 10.4), SectionRow('140', 12.9), SectionRow('160', 15.8), SectionRow('180', 18.8), SectionRow('200', 22.4), SectionRow('220', 26.2), SectionRow('240', 30.7), SectionRow('270', 36.1), SectionRow('300', 42.2), SectionRow('330', 49.1), SectionRow('360', 57.1), SectionRow('400', 66.3), SectionRow('450', 77.6), SectionRow('500', 90.7), SectionRow('550', 106), SectionRow('600', 122)],
  'INP': <SectionRow>[SectionRow('80', 5.94), SectionRow('100', 8.34), SectionRow('120', 11.1), SectionRow('140', 14.3), SectionRow('160', 17.9), SectionRow('180', 21.9), SectionRow('200', 26.2), SectionRow('220', 31.1), SectionRow('240', 36.2), SectionRow('260', 41.9), SectionRow('280', 47.9), SectionRow('300', 54.2)],
  'UPN': <SectionRow>[SectionRow('80', 8.64), SectionRow('100', 10.6), SectionRow('120', 13.4), SectionRow('140', 16.0), SectionRow('160', 18.8), SectionRow('180', 22.0), SectionRow('200', 25.3), SectionRow('220', 29.4), SectionRow('240', 33.2), SectionRow('260', 37.9), SectionRow('280', 41.8), SectionRow('300', 46.2)],
  'HEA': <SectionRow>[SectionRow('100', 16.7), SectionRow('120', 19.9), SectionRow('140', 24.7), SectionRow('160', 30.4), SectionRow('180', 35.5), SectionRow('200', 42.3), SectionRow('220', 50.5), SectionRow('240', 60.3), SectionRow('260', 68.2), SectionRow('280', 76.4), SectionRow('300', 88.3), SectionRow('320', 97.6), SectionRow('340', 105), SectionRow('360', 112), SectionRow('400', 125)],
  'HEB': <SectionRow>[SectionRow('100', 20.4), SectionRow('120', 26.7), SectionRow('140', 33.7), SectionRow('160', 42.6), SectionRow('180', 51.2), SectionRow('200', 61.3), SectionRow('220', 71.5), SectionRow('240', 83.2), SectionRow('260', 93.0), SectionRow('280', 103), SectionRow('300', 117), SectionRow('320', 127), SectionRow('340', 134), SectionRow('360', 142), SectionRow('400', 155)],
};

double? sectionKgm(String family, String label) {
  final t = kSectionTables[family];
  if (t == null) return null;
  for (final r in t) {
    if (r.label == label) return r.kgm;
  }
  return null;
}

// ------------------------------------------------------------------ اعضای فلزی

enum SteelGroup {
  column,
  mainBeam,
  secBeam,
  brace,
  truss,
  purlin,
  plate,
  stiffener,
  basePlate,
  bolt,
  weld,
  stair,
  other,
}

const Map<SteelGroup, String> kSteelGroupFa = <SteelGroup, String>{
  SteelGroup.column: 'ستون',
  SteelGroup.mainBeam: 'تیر اصلی',
  SteelGroup.secBeam: 'تیر فرعی / تیرچه سقف',
  SteelGroup.brace: 'بادبند',
  SteelGroup.truss: 'خرپا',
  SteelGroup.purlin: 'لاپه',
  SteelGroup.plate: 'ورق اتصال',
  SteelGroup.stiffener: 'سخت‌کننده',
  SteelGroup.basePlate: 'صفحه ستون',
  SteelGroup.bolt: 'پیچ و مهره',
  SteelGroup.weld: 'جوش',
  SteelGroup.stair: 'پلهٔ فلزی',
  SteelGroup.other: 'سایر قطعات',
};

enum SteelKind { table, box, pipe, angle, flat, round, square, custom, plate, bolt, weld }

const Map<SteelKind, String> kSteelKindFa = <SteelKind, String>{
  SteelKind.table: 'مقطع جدولی (IPE، HEA، ...)',
  SteelKind.box: 'قوطی',
  SteelKind.pipe: 'لوله',
  SteelKind.angle: 'نبشی',
  SteelKind.flat: 'تسمه',
  SteelKind.round: 'میلگرد گرد',
  SteelKind.square: 'میلگرد چهارگوش',
  SteelKind.custom: 'وزن هر متر دلخواه',
  SteelKind.plate: 'ورق (ضخامت×عرض×طول)',
  SteelKind.bolt: 'پیچ و مهره (وزن هر عدد)',
  SteelKind.weld: 'جوش گوشه',
};

class SteelMember {
  SteelMember({
    required this.id,
    required this.name,
    required this.group,
    required this.kind,
    this.family = 'IPE',
    this.label = '200',
    Map<String, double>? dims,
    this.count = 1,
    this.lengthM = 0,
    this.unitKg = 0,
  }) : dims = dims ?? <String, double>{};

  String id;
  String name;
  SteelGroup group;
  SteelKind kind;
  String family;
  String label;

  /// ابعاد بر حسب mm. کلیدها: a, b, t, D, w, l, d, kgm
  Map<String, double> dims;
  int count;

  /// طول هر قطعه (متر) برای مقاطع خطی و جوش
  double lengthM;

  /// وزن هر عدد پیچ و مهره (kg)
  double unitKg;

  double _d(String k) => dims[k] ?? 0;

  bool get isLinear =>
      kind != SteelKind.plate && kind != SteelKind.bolt && kind != SteelKind.weld;

  /// وزن هر متر (kg/m) برای مقاطع خطی؛ در صورت نامعتبر بودن null
  double? kgPerM() {
    switch (kind) {
      case SteelKind.table:
        return sectionKgm(family, label);
      case SteelKind.box:
        // A = 2t(a+b-2t)
        return (2 * (_d('a') + _d('b')) - 4 * _d('t')) * _d('t') * kKgPerMPerMm2;
      case SteelKind.pipe:
        // A = π (D-t) t
        return math.pi * (_d('D') - _d('t')) * _d('t') * kKgPerMPerMm2;
      case SteelKind.angle:
        // A = t (a+b-t)  (بدون گردی گوشه)
        return _d('t') * (_d('a') + _d('b') - _d('t')) * kKgPerMPerMm2;
      case SteelKind.flat:
        return _d('w') * _d('t') * kKgPerMPerMm2;
      case SteelKind.round:
        return rebarKgPerM(_d('d'));
      case SteelKind.square:
        return _d('a') * _d('a') * kKgPerMPerMm2;
      case SteelKind.custom:
        return _d('kgm');
      case SteelKind.plate:
      case SteelKind.bolt:
      case SteelKind.weld:
        return null;
    }
  }

  /// وزن جوش گوشه هر متر (kg/m) = a²/2 · 10⁻⁶ · 7850 ، a ساق جوش بر حسب mm
  double weldKgPerM() => _d('a') * _d('a') / 2.0 * kKgPerMPerMm2;

  /// مجموع طول (m) مقاطع خطی؛ برای ورق و پیچ صفر
  double get totalLengthM => isLinear ? count * lengthM : 0;

  /// مجموع طول جوش (m)
  double get weldLengthM => kind == SteelKind.weld ? count * lengthM : 0;

  /// مساحت کل ورق (m²)
  double get plateAreaM2 =>
      kind == SteelKind.plate ? count * _d('w') * _d('l') / 1e6 : 0;

  /// وزن خالص (kg)
  double get netKg {
    switch (kind) {
      case SteelKind.plate:
        // t·w·l (mm³) · 7850 kg/m³ · 10⁻⁹
        return count * _d('t') * _d('w') * _d('l') * kSteelDensity / 1e9;
      case SteelKind.bolt:
        return count * unitKg;
      case SteelKind.weld:
        return count * lengthM * weldKgPerM();
      default:
        return totalLengthM * (kgPerM() ?? 0);
    }
  }

  /// کلید گروه‌بندی برای برنامهٔ برش (فقط مقاطع خطی با مشخصات یکسان)
  String get sectionKey {
    switch (kind) {
      case SteelKind.table:
        return '$family $label';
      case SteelKind.custom:
        return 'دلخواه ${_fmt(_d('kgm'))} kg/m';
      case SteelKind.box:
        return 'قوطی ${_fmt(_d('a'))}×${_fmt(_d('b'))}×${_fmt(_d('t'))}';
      case SteelKind.pipe:
        return 'لوله ${_fmt(_d('D'))}×${_fmt(_d('t'))}';
      case SteelKind.angle:
        return 'نبشی ${_fmt(_d('a'))}×${_fmt(_d('b'))}×${_fmt(_d('t'))}';
      case SteelKind.flat:
        return 'تسمه ${_fmt(_d('w'))}×${_fmt(_d('t'))}';
      case SteelKind.round:
        return 'میلگرد Ø${_fmt(_d('d'))}';
      case SteelKind.square:
        return 'چهارگوش ${_fmt(_d('a'))}';
      case SteelKind.plate:
        return 'ورق ${_fmt(_d('t'))}×${_fmt(_d('w'))}×${_fmt(_d('l'))}';
      case SteelKind.bolt:
        return 'پیچ و مهره';
      case SteelKind.weld:
        return 'جوش گوشه ${_fmt(_d('a'))} mm';
    }
  }

  /// پیام خطا در صورت ناقص یا نامعتبر بودن ورودی؛ null یعنی درست
  String? validate() {
    if (count <= 0) return 'تعداد باید بزرگ‌تر از صفر باشد';
    switch (kind) {
      case SteelKind.plate:
        if (_d('t') <= 0 || _d('w') <= 0 || _d('l') <= 0) {
          return 'ضخامت، عرض و طول ورق را وارد کنید';
        }
        return null;
      case SteelKind.bolt:
        if (unitKg <= 0) return 'وزن هر عدد پیچ و مهره را وارد کنید';
        return null;
      case SteelKind.weld:
        if (_d('a') <= 0) return 'اندازهٔ ساق جوش را وارد کنید';
        if (lengthM <= 0) return 'طول جوش را وارد کنید';
        return null;
      default:
        break;
    }
    if (lengthM <= 0) return 'طول هر قطعه را وارد کنید';
    final k = kgPerM();
    if (k == null) return 'مقطع در جدول یافت نشد';
    if (k <= 0) return 'ابعاد مقطع را کامل وارد کنید';
    if (kind == SteelKind.box && 2 * _d('t') >= math.min(_d('a'), _d('b'))) {
      return 'ضخامت قوطی نسبت به ابعاد بیش از حد است';
    }
    if (kind == SteelKind.pipe && 2 * _d('t') >= _d('D')) {
      return 'ضخامت لوله نسبت به قطر بیش از حد است';
    }
    return null;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'group': group.name,
        'kind': kind.name,
        'family': family,
        'label': label,
        'dims': dims,
        'count': count,
        'len': lengthM,
        'unitKg': unitKg,
      };

  factory SteelMember.fromJson(Map<String, dynamic> j) {
    final dm = <String, double>{};
    final raw = j['dims'];
    if (raw is Map) {
      raw.forEach((k, v) {
        if (v is num) dm['$k'] = v.toDouble();
      });
    }
    return SteelMember(
      id: '${j['id']}',
      name: '${j['name'] ?? ''}',
      group: SteelGroup.values.firstWhere((e) => e.name == j['group'], orElse: () => SteelGroup.other),
      kind: SteelKind.values.firstWhere((e) => e.name == j['kind'], orElse: () => SteelKind.custom),
      family: '${j['family'] ?? 'IPE'}',
      label: '${j['label'] ?? ''}',
      dims: dm,
      count: (j['count'] as num?)?.toInt() ?? 1,
      lengthM: (j['len'] as num?)?.toDouble() ?? 0,
      unitKg: (j['unitKg'] as num?)?.toDouble() ?? 0,
    );
  }
}

String _fmt(double v) {
  var s = v.toStringAsFixed(2);
  if (s.contains('.')) {
    while (s.endsWith('0')) {
      s = s.substring(0, s.length - 1);
    }
    if (s.endsWith('.')) s = s.substring(0, s.length - 1);
  }
  return s;
}

// ------------------------------------------------------------------ تنظیمات

class StructSettings {
  StructSettings();

  int dec = 2;
  String currency = 'تومان';

  // قیمت‌ها (پیش‌فرض صفر؛ کاربر باید قیمت روز را وارد کند)
  double steelPrice = 0; // هر kg فولاد ساختمانی
  double readyMixPrice = 0; // هر m³ بتن آماده
  double pumpPrice = 0; // هر m³ پمپ/ریختن
  double rebarPrice = 0; // هر kg میلگرد
  double formworkPrice = 0; // هر m² قالب‌بندی
  double transportCost = 0; // کل حمل (یک‌جا)
  double steelWage = 0; // دستمزد نصب هر kg سازهٔ فلزی
  double concWage = 0; // دستمزد بتن‌ریزی هر m³
  double rebarWage = 0; // دستمزد آرماتوربندی هر kg

  // درصد پرت (٪)
  double wasteSteelPct = 0; // برای ورق/پیچ/جوش (مقاطع خطی با برنامهٔ برش)
  double wasteConcPct = 0;
  double wasteRebarPct = 0;

  // برنامهٔ برش مقاطع
  double stockM = 12;
  double kerfMm = 0;

  // جزئیات آرماتوربندی
  double coverMm = 40;
  double hookFactor = 10; // طول قلاب خاموت = hookFactor × قطر (برای هر دو سر مجموعاً ×۲)

  // طرح اختلاط (kg در هر m³ بتن)؛ صفر یعنی تعریف نشده
  double mixCement = 0;
  double mixSand = 0;
  double mixGravel = 0;
  double mixWater = 0;

  String standard = '';

  Map<String, dynamic> toJson() => <String, dynamic>{
        'dec': dec,
        'cur': currency,
        'steelPrice': steelPrice,
        'readyMixPrice': readyMixPrice,
        'pumpPrice': pumpPrice,
        'rebarPrice': rebarPrice,
        'formworkPrice': formworkPrice,
        'transportCost': transportCost,
        'steelWage': steelWage,
        'concWage': concWage,
        'rebarWage': rebarWage,
        'wSteel': wasteSteelPct,
        'wConc': wasteConcPct,
        'wRebar': wasteRebarPct,
        'stockM': stockM,
        'kerfMm': kerfMm,
        'coverMm': coverMm,
        'hook': hookFactor,
        'mixCement': mixCement,
        'mixSand': mixSand,
        'mixGravel': mixGravel,
        'mixWater': mixWater,
        'standard': standard,
      };

  factory StructSettings.fromJson(Map<String, dynamic>? j) {
    final s = StructSettings();
    if (j == null) return s;
    double d(String k, double def) => (j[k] as num?)?.toDouble() ?? def;
    s.dec = (j['dec'] as num?)?.toInt() ?? 2;
    s.currency = '${j['cur'] ?? 'تومان'}';
    s.steelPrice = d('steelPrice', 0);
    s.readyMixPrice = d('readyMixPrice', 0);
    s.pumpPrice = d('pumpPrice', 0);
    s.rebarPrice = d('rebarPrice', 0);
    s.formworkPrice = d('formworkPrice', 0);
    s.transportCost = d('transportCost', 0);
    s.steelWage = d('steelWage', 0);
    s.concWage = d('concWage', 0);
    s.rebarWage = d('rebarWage', 0);
    s.wasteSteelPct = d('wSteel', 0);
    s.wasteConcPct = d('wConc', 0);
    s.wasteRebarPct = d('wRebar', 0);
    s.stockM = d('stockM', 12);
    s.kerfMm = d('kerfMm', 0);
    s.coverMm = d('coverMm', 40);
    s.hookFactor = d('hook', 10);
    s.mixCement = d('mixCement', 0);
    s.mixSand = d('mixSand', 0);
    s.mixGravel = d('mixGravel', 0);
    s.mixWater = d('mixWater', 0);
    s.standard = '${j['standard'] ?? ''}';
    return s;
  }
}

// ------------------------------------------------------------------ خلاصهٔ فلزی

class CutLine {
  CutLine(this.key, this.pieces, this.netKg, this.bars, this.orderKg, this.joints);
  final String key;
  final int pieces;
  final double netKg;
  final int bars;
  final double orderKg;
  final int joints;
}

class SteelSummary {
  final Map<SteelGroup, double> kgByGroup = <SteelGroup, double>{};
  final Map<SteelGroup, double> lenByGroup = <SteelGroup, double>{};
  final Map<SteelGroup, int> piecesByGroup = <SteelGroup, int>{};
  final List<CutLine> cuts = <CutLine>[];
  final List<String> errors = <String>[];
  double netKg = 0;
  double linearLenM = 0;
  double plateAreaM2 = 0;
  double weldLenM = 0;
  int pieces = 0;
  double orderKg = 0;
  double wasteKg = 0;
  double materialCostNet = 0;
  double materialCostOrder = 0;
  double wageCost = 0;
  double transport = 0;
  double get totalCost => materialCostOrder + wageCost + transport;
  double get netTon => netKg / 1000.0;
  double get orderTon => orderKg / 1000.0;
}

/// برنامهٔ برش ساده (First-Fit-Decreasing) روی شاخه‌های با طول ثابت.
/// قطعهٔ بلندتر از شاخه به شاخه‌های کامل + باقی‌مانده تقسیم می‌شود (هر برش = یک وصله).
class CutResult {
  CutResult(this.bars, this.joints);
  final int bars;
  final int joints;
}

CutResult cutPlan(List<double> piecesM, double stockM, double kerfM) {
  var fullBars = 0;
  var joints = 0;
  final rest = <double>[];
  for (final p in piecesM) {
    if (p <= 0) continue;
    if (p > stockM + 1e-9) {
      final n = (p / stockM).floor();
      final rem = p - n * stockM;
      fullBars += n;
      if (rem > 1e-9) {
        rest.add(rem);
        joints += n;
      } else {
        joints += n - 1;
      }
    } else {
      rest.add(p);
    }
  }
  rest.sort((a, b) => b.compareTo(a));
  final cap = <double>[];
  for (final p in rest) {
    var placed = false;
    for (var i = 0; i < cap.length; i++) {
      if (cap[i] + 1e-9 >= p) {
        cap[i] = math.max(0.0, cap[i] - p - kerfM);
        placed = true;
        break;
      }
    }
    if (!placed) {
      cap.add(math.max(0.0, stockM - p - kerfM));
    }
  }
  return CutResult(fullBars + cap.length, joints);
}

SteelSummary summarizeSteel(List<SteelMember> members, StructSettings s) {
  final r = SteelSummary();
  final lin = <String, List<SteelMember>>{};
  for (final m in members) {
    final err = m.validate();
    if (err != null) {
      r.errors.add('${m.name}: $err');
      continue;
    }
    r.kgByGroup[m.group] = (r.kgByGroup[m.group] ?? 0) + m.netKg;
    r.lenByGroup[m.group] = (r.lenByGroup[m.group] ?? 0) + m.totalLengthM;
    r.piecesByGroup[m.group] = (r.piecesByGroup[m.group] ?? 0) + m.count;
    r.netKg += m.netKg;
    r.linearLenM += m.totalLengthM;
    r.plateAreaM2 += m.plateAreaM2;
    r.weldLenM += m.weldLengthM;
    r.pieces += m.count;
    if (m.isLinear) {
      lin.putIfAbsent(m.sectionKey, () => <SteelMember>[]).add(m);
    } else {
      final w = m.netKg * (1 + s.wasteSteelPct / 100.0);
      r.orderKg += w;
    }
  }
  lin.forEach((key, list) {
    final pcs = <double>[];
    var net = 0.0;
    var cnt = 0;
    for (final m in list) {
      net += m.netKg;
      cnt += m.count;
      for (var i = 0; i < m.count; i++) {
        pcs.add(m.lengthM);
      }
    }
    final kgm = list.first.kgPerM() ?? 0;
    final c = cutPlan(pcs, s.stockM, s.kerfMm / 1000.0);
    final order = c.bars * s.stockM * kgm;
    r.cuts.add(CutLine(key, cnt, net, c.bars, order, c.joints));
    r.orderKg += order;
  });
  r.wasteKg = r.orderKg - r.netKg;
  r.materialCostNet = r.netKg * s.steelPrice;
  r.materialCostOrder = r.orderKg * s.steelPrice;
  r.wageCost = r.netKg * s.steelWage;
  r.transport = r.netKg > 0 ? s.transportCost : 0;
  return r;
}

// ------------------------------------------------------------------ اعضای بتنی

enum ConcKind { footing, column, circColumn, beam, slab, other }

const Map<ConcKind, String> kConcKindFa = <ConcKind, String>{
  ConcKind.footing: 'فونداسیون',
  ConcKind.column: 'ستون مستطیلی',
  ConcKind.circColumn: 'ستون دایره‌ای',
  ConcKind.beam: 'تیر',
  ConcKind.slab: 'سقف / دال',
  ConcKind.other: 'پله و سایر اجزا',
};

/// گروه گزارش: فونداسیون، ستون، تیر، سقف، سایر
const Map<ConcKind, String> kConcGroupFa = <ConcKind, String>{
  ConcKind.footing: 'فونداسیون',
  ConcKind.column: 'ستون‌ها',
  ConcKind.circColumn: 'ستون‌ها',
  ConcKind.beam: 'تیرها',
  ConcKind.slab: 'سقف‌ها',
  ConcKind.other: 'پله و سایر',
};

class ConcElement {
  ConcElement({
    required this.id,
    required this.name,
    required this.kind,
    Map<String, double>? p,
    this.count = 1,
  }) : p = p ?? <String, double>{};

  String id;
  String name;
  ConcKind kind;
  int count;

  /// پارامترها (بسته به نوع):
  /// footing: L,W,H (m) | mDia, mSp (mm), mLayers, mExtra (m)
  /// column: b,h (mm), H (m) | nBar, dBar (mm), extra (m) | dTie, spTie (mm)
  /// circColumn: D (mm), H (m) | nBar, dBar, extra | dTie, spTie
  /// beam: b,h (mm), L (m) | nTop,dTop,nBot,dBot, extra (m) | dStir, spStir (mm), slabT (mm)
  /// slab: L,W (m), t (mm) | mDia, mSp (mm), mLayers, mExtra (m)
  /// other: V (m³), form (m²), rebarPerM3 (kg/m³)
  Map<String, double> p;

  double _v(String k) => p[k] ?? 0;

  String? validate(StructSettings s) {
    if (count <= 0) return 'تعداد باید بزرگ‌تر از صفر باشد';
    final c = s.coverMm;
    switch (kind) {
      case ConcKind.footing:
        if (_v('L') <= 0 || _v('W') <= 0 || _v('H') <= 0) return 'طول، عرض و ارتفاع را وارد کنید';
        if (_v('mDia') > 0 && _v('mSp') <= 0) return 'فاصلهٔ میلگردها را وارد کنید';
        if (_v('mDia') > 0 && math.min(_v('L'), _v('W')) * 1000 <= 2 * c) {
          return 'پوشش بتن نسبت به ابعاد بیش از حد است';
        }
        return null;
      case ConcKind.column:
        if (_v('b') <= 0 || _v('h') <= 0 || _v('H') <= 0) return 'ابعاد مقطع و ارتفاع را وارد کنید';
        if (_v('dTie') > 0 && math.min(_v('b'), _v('h')) <= 2 * c) return 'پوشش بتن نسبت به مقطع بیش از حد است';
        if (_v('dTie') > 0 && _v('spTie') <= 0) return 'فاصلهٔ خاموت را وارد کنید';
        return null;
      case ConcKind.circColumn:
        if (_v('D') <= 0 || _v('H') <= 0) return 'قطر و ارتفاع را وارد کنید';
        if (_v('dTie') > 0 && _v('D') <= 2 * c) return 'پوشش بتن نسبت به قطر بیش از حد است';
        if (_v('dTie') > 0 && _v('spTie') <= 0) return 'فاصلهٔ دورپیچ/خاموت را وارد کنید';
        return null;
      case ConcKind.beam:
        if (_v('b') <= 0 || _v('h') <= 0 || _v('L') <= 0) return 'ابعاد مقطع و طول تیر را وارد کنید';
        if (_v('dStir') > 0 && math.min(_v('b'), _v('h')) <= 2 * c) return 'پوشش بتن نسبت به مقطع بیش از حد است';
        if (_v('dStir') > 0 && _v('spStir') <= 0) return 'فاصلهٔ خاموت را وارد کنید';
        if (_v('slabT') >= _v('h')) return 'ضخامت سقف باید کمتر از ارتفاع تیر باشد';
        return null;
      case ConcKind.slab:
        if (_v('L') <= 0 || _v('W') <= 0 || _v('t') <= 0) return 'طول، عرض و ضخامت را وارد کنید';
        if (_v('mDia') > 0 && _v('mSp') <= 0) return 'فاصلهٔ میلگردها را وارد کنید';
        if (_v('mDia') > 0 && math.min(_v('L'), _v('W')) * 1000 <= 2 * c) {
          return 'پوشش بتن نسبت به ابعاد بیش از حد است';
        }
        return null;
      case ConcKind.other:
        if (_v('V') <= 0) return 'حجم بتن را وارد کنید';
        return null;
    }
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'kind': kind.name,
        'count': count,
        'p': p,
      };

  factory ConcElement.fromJson(Map<String, dynamic> j) {
    final pm = <String, double>{};
    final raw = j['p'];
    if (raw is Map) {
      raw.forEach((k, v) {
        if (v is num) pm['$k'] = v.toDouble();
      });
    }
    return ConcElement(
      id: '${j['id']}',
      name: '${j['name'] ?? ''}',
      kind: ConcKind.values.firstWhere((e) => e.name == j['kind'], orElse: () => ConcKind.other),
      p: pm,
      count: (j['count'] as num?)?.toInt() ?? 1,
    );
  }
}

class ElemResult {
  ElemResult(this.el);
  final ConcElement el;
  double volEach = 0; // m³
  double volTotal = 0; // m³
  double formTotal = 0; // m²
  double rebarKg = 0; // kg (کل)
  final Map<int, double> lenByDia = <int, double>{}; // قطر (mm) → طول کل (m)
  final List<String> notes = <String>[];

  void addBars(double dMm, double lenM) {
    if (dMm <= 0 || lenM <= 0) return;
    final key = dMm.round();
    lenByDia[key] = (lenByDia[key] ?? 0) + lenM;
    rebarKg += lenM * rebarKgPerM(dMm);
  }
}

double _stirrupCount(double lenMm, double spMm, double coverMm) {
  if (spMm <= 0) return 0;
  final eff = lenMm - 2 * coverMm;
  if (eff < 0) return 0;
  return (eff / spMm).floor() + 1.0;
}

/// محاسبهٔ یک عضو بتنی (همهٔ مقادیر برای «تعداد» عضو ضرب می‌شوند)
ElemResult computeElement(ConcElement e, StructSettings s) {
  final r = ElemResult(e);
  final c = s.coverMm;
  final n = e.count.toDouble();
  double v(String k) => e.p[k] ?? 0;

  switch (e.kind) {
    case ConcKind.footing:
      r.volEach = v('L') * v('W') * v('H');
      r.formTotal = 2 * (v('L') + v('W')) * v('H') * n;
      _mesh(r, v('L'), v('W'), v('mDia'), v('mSp'), v('mLayers'), v('mExtra'), c, n);
      break;
    case ConcKind.column:
      r.volEach = v('b') * v('h') * v('H') / 1e6;
      r.formTotal = 2 * (v('b') + v('h')) / 1000.0 * v('H') * n;
      r.addBars(v('dBar'), v('nBar') * (v('H') + v('extra')) * n);
      if (v('dTie') > 0) {
        final cnt = _stirrupCount(v('H') * 1000, v('spTie'), c);
        final lenEach = (2 * ((v('b') - 2 * c) + (v('h') - 2 * c)) + 2 * s.hookFactor * v('dTie')) / 1000.0;
        r.addBars(v('dTie'), cnt * lenEach * n);
      }
      break;
    case ConcKind.circColumn:
      r.volEach = math.pi * v('D') * v('D') / 4.0 * v('H') / 1e6;
      r.formTotal = math.pi * v('D') / 1000.0 * v('H') * n;
      r.addBars(v('dBar'), v('nBar') * (v('H') + v('extra')) * n);
      if (v('dTie') > 0) {
        final cnt = _stirrupCount(v('H') * 1000, v('spTie'), c);
        final lenEach = (math.pi * (v('D') - 2 * c) + 2 * s.hookFactor * v('dTie')) / 1000.0;
        r.addBars(v('dTie'), cnt * lenEach * n);
      }
      break;
    case ConcKind.beam:
      r.volEach = v('b') * v('h') * v('L') / 1e6;
      // کف + دو بغل (در صورت تعریف ضخامت سقف، از ارتفاع بغل کسر می‌شود)
      r.formTotal = (v('b') + 2 * (v('h') - v('slabT'))) / 1000.0 * v('L') * n;
      r.addBars(v('dTop'), v('nTop') * (v('L') + v('extra')) * n);
      r.addBars(v('dBot'), v('nBot') * (v('L') + v('extra')) * n);
      if (v('dStir') > 0) {
        final cnt = _stirrupCount(v('L') * 1000, v('spStir'), c);
        final lenEach = (2 * ((v('b') - 2 * c) + (v('h') - 2 * c)) + 2 * s.hookFactor * v('dStir')) / 1000.0;
        r.addBars(v('dStir'), cnt * lenEach * n);
      }
      break;
    case ConcKind.slab:
      r.volEach = v('L') * v('W') * v('t') / 1000.0;
      // قالب کف + قالب لبه‌ها
      r.formTotal = (v('L') * v('W') + 2 * (v('L') + v('W')) * v('t') / 1000.0) * n;
      _mesh(r, v('L'), v('W'), v('mDia'), v('mSp'), v('mLayers'), v('mExtra'), c, n);
      break;
    case ConcKind.other:
      r.volEach = v('V');
      r.formTotal = v('form') * n;
      final kg = v('rebarPerM3') * v('V') * n;
      r.rebarKg += kg;
      if (kg > 0) r.notes.add('آرماتور بر اساس نسبت kg/m³ واردشده');
      break;
  }
  r.volTotal = r.volEach * n;
  return r;
}

/// شبکهٔ میلگرد دو‌جهته (فونداسیون و دال)
/// تعداد میلگرد موازی L = ⌊(W−2c)/s⌋+1 ، طول هر کدام = L−2c (+extra)
void _mesh(ElemResult r, double lM, double wM, double d, double sp, double layers,
    double extra, double coverMm, double n) {
  if (d <= 0 || sp <= 0) return;
  final lay = layers <= 0 ? 1.0 : layers;
  final cM = coverMm / 1000.0;
  final nAlongL = ((wM * 1000 - 2 * coverMm) / sp).floor() + 1;
  final nAlongW = ((lM * 1000 - 2 * coverMm) / sp).floor() + 1;
  final lenL = lM - 2 * cM + extra;
  final lenW = wM - 2 * cM + extra;
  r.addBars(d, (nAlongL * lenL + nAlongW * lenW) * lay * n);
}

class ConcSummary {
  final List<ElemResult> items = <ElemResult>[];
  final List<String> errors = <String>[];
  final Map<String, double> volByGroup = <String, double>{};
  final Map<String, double> kgByGroup = <String, double>{};
  final Map<String, double> formByGroup = <String, double>{};
  final Map<int, double> lenByDia = <int, double>{};
  final Map<int, double> kgByDia = <int, double>{};
  double volume = 0;
  double orderVolume = 0;
  double rebarKg = 0;
  double rebarOrderKg = 0;
  double formwork = 0;
  double cement = 0;
  double sand = 0;
  double gravel = 0;
  double water = 0;
  double concreteCost = 0;
  double rebarCost = 0;
  double formworkCost = 0;
  double wageCost = 0;
  double transport = 0;
  double get totalCost => concreteCost + rebarCost + formworkCost + wageCost + transport;
  double get rebarTon => rebarKg / 1000.0;
}

ConcSummary summarizeConcrete(List<ConcElement> els, StructSettings s) {
  final r = ConcSummary();
  for (final e in els) {
    final err = e.validate(s);
    if (err != null) {
      r.errors.add('${e.name}: $err');
      continue;
    }
    final x = computeElement(e, s);
    r.items.add(x);
    final g = kConcGroupFa[e.kind]!;
    r.volByGroup[g] = (r.volByGroup[g] ?? 0) + x.volTotal;
    r.kgByGroup[g] = (r.kgByGroup[g] ?? 0) + x.rebarKg;
    r.formByGroup[g] = (r.formByGroup[g] ?? 0) + x.formTotal;
    r.volume += x.volTotal;
    r.rebarKg += x.rebarKg;
    r.formwork += x.formTotal;
    x.lenByDia.forEach((d, len) {
      r.lenByDia[d] = (r.lenByDia[d] ?? 0) + len;
      r.kgByDia[d] = (r.kgByDia[d] ?? 0) + len * rebarKgPerM(d.toDouble());
    });
  }
  r.orderVolume = r.volume * (1 + s.wasteConcPct / 100.0);
  r.rebarOrderKg = r.rebarKg * (1 + s.wasteRebarPct / 100.0);
  r.cement = r.orderVolume * s.mixCement;
  r.sand = r.orderVolume * s.mixSand;
  r.gravel = r.orderVolume * s.mixGravel;
  r.water = r.orderVolume * s.mixWater;
  r.concreteCost = r.orderVolume * (s.readyMixPrice + s.pumpPrice);
  r.rebarCost = r.rebarOrderKg * s.rebarPrice;
  r.formworkCost = r.formwork * s.formworkPrice;
  r.wageCost = r.volume * s.concWage + r.rebarKg * s.rebarWage;
  r.transport = r.volume > 0 ? s.transportCost : 0;
  return r;
}

// ------------------------------------------------------------------ پروژه و مراحل

class StageRecord {
  StageRecord({required this.title, required this.section, required this.dateIso, required this.lines, required this.total});
  final String title;
  final String section; // steel | concrete
  final String dateIso;
  final List<String> lines;
  final double total;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'title': title,
        'section': section,
        'date': dateIso,
        'lines': lines,
        'total': total,
      };

  factory StageRecord.fromJson(Map<String, dynamic> j) => StageRecord(
        title: '${j['title'] ?? ''}',
        section: '${j['section'] ?? ''}',
        dateIso: '${j['date'] ?? ''}',
        lines: (j['lines'] as List?)?.map((e) => '$e').toList() ?? <String>[],
        total: (j['total'] as num?)?.toDouble() ?? 0,
      );
}

class StructProject {
  StructProject({required this.id, this.name = 'پروژهٔ جدید'});
  String id;
  String name;
  String location = '';
  String usage = '';
  String floors = '';
  String owner = '';
  String company = '';
  String engineer = '';
  StructSettings settings = StructSettings();
  List<SteelMember> steel = <SteelMember>[];
  List<ConcElement> concrete = <ConcElement>[];
  List<StageRecord> stages = <StageRecord>[];

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'location': location,
        'usage': usage,
        'floors': floors,
        'owner': owner,
        'company': company,
        'engineer': engineer,
        'settings': settings.toJson(),
        'steel': steel.map((e) => e.toJson()).toList(),
        'concrete': concrete.map((e) => e.toJson()).toList(),
        'stages': stages.map((e) => e.toJson()).toList(),
      };

  factory StructProject.fromJson(Map<String, dynamic> j) {
    final p = StructProject(id: '${j['id']}', name: '${j['name'] ?? 'پروژه'}');
    p.location = '${j['location'] ?? ''}';
    p.usage = '${j['usage'] ?? ''}';
    p.floors = '${j['floors'] ?? ''}';
    p.owner = '${j['owner'] ?? ''}';
    p.company = '${j['company'] ?? ''}';
    p.engineer = '${j['engineer'] ?? ''}';
    final st = j['settings'];
    p.settings = StructSettings.fromJson(st is Map ? Map<String, dynamic>.from(st) : null);
    List<Map<String, dynamic>> lst(String k) {
      final raw = j[k];
      if (raw is! List) return <Map<String, dynamic>>[];
      return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }

    p.steel = lst('steel').map(SteelMember.fromJson).toList();
    p.concrete = lst('concrete').map(ConcElement.fromJson).toList();
    p.stages = lst('stages').map(StageRecord.fromJson).toList();
    return p;
  }
}

// ------------------------------------------------------------------ تاریخ شمسی

/// تبدیل میلادی به شمسی (الگوریتم JDF؛ معتبر برای سال‌های ۱۱۷۸ تا ۱۶۳۳ شمسی)
List<int> gregorianToJalali(int gy, int gm, int gd) {
  const gdm = <int>[0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334];
  final gy2 = gm > 2 ? gy + 1 : gy;
  var days = 355666 +
      (365 * gy) +
      ((gy2 + 3) ~/ 4) -
      ((gy2 + 99) ~/ 100) +
      ((gy2 + 399) ~/ 400) +
      gd +
      gdm[gm - 1];
  var jy = -1595 + (33 * (days ~/ 12053));
  days %= 12053;
  jy += 4 * (days ~/ 1461);
  days %= 1461;
  if (days > 365) {
    jy += (days - 1) ~/ 365;
    days = (days - 1) % 365;
  }
  final jm = days < 186 ? 1 + (days ~/ 31) : 7 + ((days - 186) ~/ 30);
  final jd = 1 + (days < 186 ? days % 31 : (days - 186) % 30);
  return <int>[jy, jm, jd];
}

String jalaliDateText(DateTime d) {
  final j = gregorianToJalali(d.year, d.month, d.day);
  String two(int x) => x.toString().padLeft(2, '0');
  return '${j[0]}/${two(j[1])}/${two(j[2])}';
}

String gregorianDateText(DateTime d) {
  String two(int x) => x.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)}';
}

// ------------------------------------------------------------------ قالب‌بندی عدد

String fmtNum(double v, int dec) {
  final s = v.toStringAsFixed(dec);
  final parts = s.split('.');
  parts[0] = parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => ',');
  return parts.join('.');
}

String fmtMoney(double v) => fmtNum(v.roundToDouble(), 0);

// ------------------------------------------------------------------ گزارش متنی

const String kDisclaimer =
    'این گزارش فقط «برآورد مقادیر مصالح» است و طراحی یا تأیید ایمنی سازه نیست. '
    'هیچ ضریب طراحی یا بارگذاری در آن اعمال نشده و استفاده از آن برای اجرا '
    'منوط به بررسی و تأیید مهندس محاسب دارای صلاحیت است.';

String buildSteelReport(StructProject p, {DateTime? now}) {
  final s = p.settings;
  final d = s.dec;
  final t = now ?? DateTime.now();
  final sm = summarizeSteel(p.steel, s);
  final b = StringBuffer();
  b.writeln('گزارش برآورد سازهٔ فلزی');
  _header(b, p, t);
  b.writeln('');
  b.writeln('— جدول اعضا —');
  for (final m in p.steel) {
    final err = m.validate();
    if (err != null) {
      b.writeln('• ${m.name}: ⚠ $err');
      continue;
    }
    final kgm = m.kgPerM();
    final head = '• ${m.name} [${kSteelGroupFa[m.group]}] ${m.sectionKey} | تعداد ${m.count}';
    if (m.isLinear) {
      b.writeln('$head | طول هر قطعه ${fmtNum(m.lengthM, d)} m | طول کل ${fmtNum(m.totalLengthM, d)} m '
          '| وزن واحد ${fmtNum(kgm!, 3)} kg/m | وزن کل ${fmtNum(m.netKg, d)} kg = ${fmtNum(m.netKg / 1000, d + 1)} t'
          '${s.steelPrice > 0 ? ' | قیمت ${fmtMoney(m.netKg * s.steelPrice)} ${s.currency}' : ''}');
    } else {
      b.writeln('$head | وزن کل ${fmtNum(m.netKg, d)} kg = ${fmtNum(m.netKg / 1000, d + 1)} t'
          '${s.steelPrice > 0 ? ' | قیمت ${fmtMoney(m.netKg * s.steelPrice)} ${s.currency}' : ''}');
    }
  }
  if (sm.errors.isNotEmpty) {
    b.writeln('');
    b.writeln('ردیف‌های ناقص (در جمع نیامده‌اند):');
    for (final e in sm.errors) {
      b.writeln('⚠ $e');
    }
  }
  b.writeln('');
  b.writeln('— وزن به تفکیک —');
  for (final g in SteelGroup.values) {
    final kg = sm.kgByGroup[g];
    if (kg == null) continue;
    b.writeln('${kSteelGroupFa[g]}: ${fmtNum(kg, d)} kg (${fmtNum(kg / 1000, d + 1)} t)'
        ' | تعداد ${sm.piecesByGroup[g]} | طول ${fmtNum(sm.lenByGroup[g] ?? 0, d)} m'
        '${s.steelPrice > 0 ? ' | قیمت ${fmtMoney(kg * s.steelPrice)} ${s.currency}' : ''}');
  }
  b.writeln('');
  b.writeln('— برنامهٔ برش و سفارش (شاخهٔ ${fmtNum(s.stockM, 2)} m) —');
  for (final c in sm.cuts) {
    b.writeln('${c.key}: ${c.pieces} قطعه | وزن خالص ${fmtNum(c.netKg, d)} kg | '
        '${c.bars} شاخه | وزن سفارش ${fmtNum(c.orderKg, d)} kg | وصله ${c.joints}');
  }
  b.writeln('');
  b.writeln('— جمع نهایی —');
  b.writeln('وزن خالص: ${fmtNum(sm.netKg, d)} kg = ${fmtNum(sm.netTon, d + 1)} t');
  b.writeln('وزن قابل سفارش: ${fmtNum(sm.orderKg, d)} kg = ${fmtNum(sm.orderTon, d + 1)} t');
  b.writeln('پرت/باقی‌مانده: ${fmtNum(sm.wasteKg, d)} kg'
      '${sm.netKg > 0 ? ' (${fmtNum(sm.wasteKg / sm.netKg * 100, 1)}٪ وزن خالص)' : ''}');
  b.writeln('متراژ کل پروفیل‌ها: ${fmtNum(sm.linearLenM, d)} m | مساحت ورق: ${fmtNum(sm.plateAreaM2, d)} m² | طول جوش: ${fmtNum(sm.weldLenM, d)} m');
  b.writeln('تعداد قطعات: ${sm.pieces}');
  if (s.steelPrice > 0 || s.steelWage > 0 || s.transportCost > 0) {
    b.writeln('قیمت مصالح (وزن خالص): ${fmtMoney(sm.materialCostNet)} ${s.currency}');
    b.writeln('قیمت مصالح (وزن سفارش): ${fmtMoney(sm.materialCostOrder)} ${s.currency}');
    b.writeln('دستمزد: ${fmtMoney(sm.wageCost)} ${s.currency}');
    b.writeln('حمل: ${fmtMoney(sm.transport)} ${s.currency}');
    b.writeln('جمع کل: ${fmtMoney(sm.totalCost)} ${s.currency}');
  } else {
    b.writeln('قیمت‌ها در تنظیمات وارد نشده است؛ هزینه محاسبه نشد.');
  }
  _footer(b, p);
  return b.toString();
}

String buildConcreteReport(StructProject p, {DateTime? now}) {
  final s = p.settings;
  final d = s.dec;
  final t = now ?? DateTime.now();
  final sm = summarizeConcrete(p.concrete, s);
  final b = StringBuffer();
  b.writeln('گزارش برآورد سازهٔ بتنی');
  _header(b, p, t);
  b.writeln('پوشش بتن: ${fmtNum(s.coverMm, 0)} mm | قلاب خاموت: ${fmtNum(s.hookFactor, 1)}d برای هر سر');
  b.writeln('');
  b.writeln('— جدول اعضا —');
  for (final e in p.concrete) {
    final err = e.validate(s);
    if (err != null) {
      b.writeln('• ${e.name}: ⚠ $err');
      continue;
    }
    final x = computeElement(e, s);
    b.writeln('• ${e.name} [${kConcKindFa[e.kind]}] | تعداد ${e.count} | حجم هر عدد ${fmtNum(x.volEach, d + 1)} m³'
        ' | حجم کل ${fmtNum(x.volTotal, d + 1)} m³ | قالب ${fmtNum(x.formTotal, d)} m²'
        ' | آرماتور ${fmtNum(x.rebarKg, d)} kg');
  }
  if (sm.errors.isNotEmpty) {
    b.writeln('');
    b.writeln('ردیف‌های ناقص (در جمع نیامده‌اند):');
    for (final e in sm.errors) {
      b.writeln('⚠ $e');
    }
  }
  b.writeln('');
  b.writeln('— حجم بتن و آرماتور به تفکیک —');
  for (final g in <String>['فونداسیون', 'ستون‌ها', 'تیرها', 'سقف‌ها', 'پله و سایر']) {
    if (!sm.volByGroup.containsKey(g)) continue;
    b.writeln('$g: بتن ${fmtNum(sm.volByGroup[g]!, d + 1)} m³ | آرماتور ${fmtNum(sm.kgByGroup[g] ?? 0, d)} kg'
        ' | قالب ${fmtNum(sm.formByGroup[g] ?? 0, d)} m²');
  }
  b.writeln('');
  b.writeln('— آرماتور به تفکیک قطر —');
  final dias = sm.lenByDia.keys.toList()..sort();
  for (final k in dias) {
    b.writeln('Ø$k: طول ${fmtNum(sm.lenByDia[k]!, d)} m | وزن ${fmtNum(sm.kgByDia[k]!, d)} kg');
  }
  b.writeln('');
  b.writeln('— جمع نهایی —');
  b.writeln('حجم کل بتن: ${fmtNum(sm.volume, d + 1)} m³ | با پرت: ${fmtNum(sm.orderVolume, d + 1)} m³');
  b.writeln('میلگرد: ${fmtNum(sm.rebarKg, d)} kg = ${fmtNum(sm.rebarTon, d + 2)} t | با پرت: ${fmtNum(sm.rebarOrderKg, d)} kg');
  b.writeln('قالب‌بندی: ${fmtNum(sm.formwork, d)} m²');
  if (s.mixCement > 0 || s.mixSand > 0 || s.mixGravel > 0) {
    b.writeln('طرح اختلاط (kg/m³): سیمان ${fmtNum(s.mixCement, 0)}، ماسه ${fmtNum(s.mixSand, 0)}، شن ${fmtNum(s.mixGravel, 0)}، آب ${fmtNum(s.mixWater, 0)}');
    b.writeln('سیمان ${fmtNum(sm.cement, d)} kg | ماسه ${fmtNum(sm.sand, d)} kg | شن ${fmtNum(sm.gravel, d)} kg | آب ${fmtNum(sm.water, d)} kg');
  } else {
    b.writeln('طرح اختلاط تعریف نشده؛ مقدار سیمان، ماسه و شن محاسبه نشد.');
  }
  if (s.readyMixPrice > 0 || s.rebarPrice > 0 || s.formworkPrice > 0 || s.concWage > 0 || s.rebarWage > 0) {
    b.writeln('هزینهٔ بتن: ${fmtMoney(sm.concreteCost)} ${s.currency}');
    b.writeln('هزینهٔ میلگرد: ${fmtMoney(sm.rebarCost)} ${s.currency}');
    b.writeln('هزینهٔ قالب‌بندی: ${fmtMoney(sm.formworkCost)} ${s.currency}');
    b.writeln('دستمزد: ${fmtMoney(sm.wageCost)} ${s.currency}');
    b.writeln('حمل: ${fmtMoney(sm.transport)} ${s.currency}');
    b.writeln('جمع کل: ${fmtMoney(sm.totalCost)} ${s.currency}');
  } else {
    b.writeln('قیمت‌ها در تنظیمات وارد نشده است؛ هزینه محاسبه نشد.');
  }
  _footer(b, p);
  return b.toString();
}

String buildStagesReport(StructProject p, {DateTime? now}) {
  final s = p.settings;
  final t = now ?? DateTime.now();
  final b = StringBuffer();
  b.writeln('صورت‌وضعیت مراحل محاسبه');
  _header(b, p, t);
  b.writeln('');
  var sum = 0.0;
  var i = 0;
  for (final st in p.stages) {
    i++;
    b.writeln('$i) ${st.title} (${st.section == 'steel' ? 'فلزی' : 'بتنی'}) — ${st.dateIso}');
    for (final l in st.lines) {
      b.writeln('   $l');
    }
    if (st.total > 0) b.writeln('   مبلغ مرحله: ${fmtMoney(st.total)} ${s.currency}');
    sum += st.total;
  }
  b.writeln('');
  b.writeln('جمع کل مراحل: ${fmtMoney(sum)} ${s.currency}');
  _footer(b, p);
  return b.toString();
}

void _header(StringBuffer b, StructProject p, DateTime t) {
  b.writeln('پروژه: ${p.name}${p.location.isEmpty ? '' : ' | محل: ${p.location}'}');
  if (p.usage.isNotEmpty || p.floors.isNotEmpty) {
    b.writeln('کاربری: ${p.usage} | تعداد طبقات: ${p.floors}');
  }
  if (p.owner.isNotEmpty) b.writeln('کارفرما: ${p.owner}');
  b.writeln('تاریخ شمسی: ${jalaliDateText(t)} | تاریخ میلادی: ${gregorianDateText(t)}');
  if (p.settings.standard.isNotEmpty) {
    b.writeln('مرجع/استاندارد انتخابی کاربر: ${p.settings.standard}');
  }
}

void _footer(StringBuffer b, StructProject p) {
  b.writeln('');
  if (p.company.isNotEmpty || p.engineer.isNotEmpty) {
    b.writeln('${p.company}${p.company.isNotEmpty && p.engineer.isNotEmpty ? ' — ' : ''}${p.engineer}');
  }
  b.writeln('⚠ $kDisclaimer');
}
