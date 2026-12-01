import 'package:flutter_test/flutter_test.dart';
import 'package:cyrustourist_app3/widgets/toolbox/tools/structure/structure_engine.dart';

// مقادیر مورد انتظار با محاسبهٔ دستی/مستقل (پایتون، از فرمول‌های پایه) به‌دست آمده‌اند.
void main() {
  test('وزن هر متر میلگرد', () {
    expect(rebarKgPerM(8), closeTo(0.394584, 1e-5));
    expect(rebarKgPerM(14), closeTo(1.208414, 1e-5));
    expect(rebarKgPerM(18), closeTo(1.997582, 1e-5));
  });

  test('سازهٔ فلزی: وزن خالص و سفارش', () {
    final s = StructSettings(); // شاخه ۱۲ متر، پرت صفر
    final ms = <SteelMember>[
      SteelMember(id: '1', name: 'ستون', group: SteelGroup.column, kind: SteelKind.table, family: 'HEA', label: '200', count: 8, lengthM: 3.5),
      SteelMember(id: '2', name: 'تیر', group: SteelGroup.mainBeam, kind: SteelKind.table, family: 'IPE', label: '300', count: 10, lengthM: 6),
      SteelMember(id: '3', name: 'صفحه ستون', group: SteelGroup.basePlate, kind: SteelKind.plate, dims: <String, double>{'t': 20, 'w': 300, 'l': 300}, count: 8),
      SteelMember(id: '4', name: 'جوش', group: SteelGroup.weld, kind: SteelKind.weld, dims: <String, double>{'a': 6}, count: 8, lengthM: 2),
      SteelMember(id: '5', name: 'پیچ', group: SteelGroup.bolt, kind: SteelKind.bolt, count: 32, unitKg: 0.25),
    ];
    final r = summarizeSteel(ms, s);
    expect(r.errors, isEmpty);
    expect(r.netKg, closeTo(3839.7008, 1e-3));
    expect(r.orderKg, closeTo(4178.1008, 1e-3));
    expect(r.linearLenM, closeTo(88.0, 1e-9));
    expect(r.pieces, 58);
  });

  test('برنامهٔ برش', () {
    expect(cutPlan(List<double>.filled(10, 6), 12, 0).bars, 5);
    expect(cutPlan(List<double>.filled(8, 3.5), 12, 0).bars, 3);
    final big = cutPlan(<double>[13], 12, 0); // یک شاخه کامل + باقی‌مانده، یک وصله
    expect(big.bars, 2);
    expect(big.joints, 1);
  });

  test('سازهٔ بتنی: حجم، قالب و آرماتور', () {
    final s = StructSettings(); // پوشش ۴۰، قلاب ۱۰d
    final els = <ConcElement>[
      ConcElement(id: 'f', name: 'پی', kind: ConcKind.footing, count: 8,
          p: <String, double>{'L': 1.5, 'W': 1.5, 'H': 0.5, 'mDia': 14, 'mSp': 150, 'mLayers': 1}),
      ConcElement(id: 'c', name: 'ستون', kind: ConcKind.column, count: 8,
          p: <String, double>{'b': 400, 'h': 400, 'H': 3.2, 'nBar': 8, 'dBar': 18, 'dTie': 8, 'spTie': 150}),
      ConcElement(id: 'b', name: 'تیر', kind: ConcKind.beam, count: 4,
          p: <String, double>{'b': 300, 'h': 500, 'L': 5, 'slabT': 150, 'nTop': 2, 'dTop': 16, 'nBot': 3, 'dBot': 20, 'dStir': 10, 'spStir': 200}),
      ConcElement(id: 's', name: 'سقف', kind: ConcKind.slab, count: 2,
          p: <String, double>{'L': 5, 'W': 5, 't': 150, 'mDia': 10, 'mSp': 200, 'mLayers': 2}),
    ];
    final r = summarizeConcrete(els, s);
    expect(r.errors, isEmpty);
    expect(r.volByGroup['فونداسیون'], closeTo(9.0, 1e-9));
    expect(r.volByGroup['ستون‌ها'], closeTo(4.096, 1e-9));
    expect(r.volByGroup['تیرها'], closeTo(3.0, 1e-9));
    expect(r.volByGroup['سقف‌ها'], closeTo(7.5, 1e-9));
    expect(r.volume, closeTo(23.596, 1e-9));
    expect(r.formByGroup['فونداسیون'], closeTo(24.0, 1e-9));
    expect(r.formByGroup['ستون‌ها'], closeTo(40.96, 1e-9));
    expect(r.formByGroup['تیرها'], closeTo(20.0, 1e-9));
    expect(r.formByGroup['سقف‌ها'], closeTo(56.0, 1e-9));
    final foot = computeElement(els[0], s);
    expect(foot.rebarKg, closeTo(274.5516, 1e-3));
    final col = computeElement(els[1], s);
    expect(col.rebarKg, closeTo(409.1047 + 95.4578, 1e-3));
    final beam = computeElement(els[2], s);
    expect(beam.rebarKg, closeTo(63.1334 + 147.9690 + 91.2476, 1e-3));
    final slab = computeElement(els[3], s);
    expect(slab.rebarKg, closeTo(606.6730, 1e-3));
  });

  test('ورودی نامعتبر خطا می‌دهد و در جمع نمی‌آید', () {
    final s = StructSettings();
    final bad = ConcElement(id: 'x', name: 'ستون ناقص', kind: ConcKind.column, p: <String, double>{'b': 400});
    expect(summarizeConcrete(<ConcElement>[bad], s).volume, 0);
    expect(summarizeConcrete(<ConcElement>[bad], s).errors.length, 1);
  });

  test('تاریخ شمسی', () {
    expect(gregorianToJalali(2026, 3, 21), <int>[1405, 1, 1]);
    expect(gregorianToJalali(2026, 12, 1), <int>[1405, 9, 10]);
    expect(gregorianToJalali(2025, 3, 21), <int>[1404, 1, 1]);
  });
}
