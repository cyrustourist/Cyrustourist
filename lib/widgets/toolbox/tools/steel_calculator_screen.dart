import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'tool_ui.dart';

/// ===============================================================
/// محاسبهٔ وزن و قیمت آهن‌آلات + صورت وضعیت خرید (حالت پیشرفته، مثل اکسل)
///
/// • میلگرد، میلگرد چهارگوش، تسمه، ورق، لوله، قوطی، نبشی
/// • تیرآهن IPE / INP، ناودانی UPN، بال‌پهن HEA / HEB (از جدول استاندارد)
/// • نقشهٔ مقطع با ابعاد (رسم‌شده با کد، بدون عکس → حجم بسیار کم)
/// • قیمت روز هر کیلو، جمع وزن و مبلغ، تخفیف، ارزش افزوده، کرایه
/// • وزن‌ها «تئوری» هستند (چگالی فولاد ۷۸۵۰ کیلوگرم بر مترمکعب)
/// ===============================================================

const String _kCurrency = 'تومان';
const Color _kAccent = Color(0xffffa56a);
const Color _kGreen = Color(0xff73e0a0);
const Color _kRed = Color(0xffff8585);
const Color _kField = Color(0xff0b202c);

// ---------------------------------------------------------------- ابزارهای عددی

String _asciiDigits(String s) {
  final b = StringBuffer();
  for (final r in s.runes) {
    if (r >= 0x06F0 && r <= 0x06F9) {
      b.writeCharCode(r - 0x06F0 + 48);
    } else if (r >= 0x0660 && r <= 0x0669) {
      b.writeCharCode(r - 0x0660 + 48);
    } else if (r == 0x066B) {
      b.write('.');
    } else if (r == 0x066C) {
      // جداکنندهٔ هزارگان عربی
    } else {
      b.writeCharCode(r);
    }
  }
  return b.toString();
}

double? _num(String s) {
  final t = _asciiDigits(s).replaceAll(',', '').trim();
  if (t.isEmpty) return null;
  return double.tryParse(t);
}

String _n(double v, [int d = 2]) {
  var s = v.toStringAsFixed(d);
  if (s.contains('.')) {
    while (s.endsWith('0')) {
      s = s.substring(0, s.length - 1);
    }
    if (s.endsWith('.')) s = s.substring(0, s.length - 1);
  }
  return s;
}

String _grp(String s) {
  final p = s.split('.');
  p[0] = p[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => ',');
  return p.join('.');
}

String _g(double v, [int d = 2]) => _grp(_n(v, d));

String _money(double v) => _grp(v.round().toString());

class _ThousandsFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = _asciiDigits(newValue.text).replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return const TextEditingValue(text: '');
    final grouped = _grp(digits);
    return TextEditingValue(
      text: grouped,
      selection: TextSelection.collapsed(offset: grouped.length),
    );
  }
}

final List<TextInputFormatter> _decimalFormatters = <TextInputFormatter>[
  FilteringTextInputFormatter.allow(RegExp(r'[0-9.٠-٩۰-۹٫]')),
];

// ---------------------------------------------------------------- داده‌ها

class _Param {
  const _Param(this.key, this.label, this.presets, {this.unit = 'mm', this.def = 0});

  final String key;
  final String label;
  final List<double> presets;
  final String unit;
  final double def;
}

class _TblRow {
  const _TblRow(this.label, this.kg);

  final String label;
  final double kg;
}

class _Cat {
  _Cat({
    required this.id,
    required this.name,
    required this.icon,
    required this.title,
    this.params = const <_Param>[],
    this.table,
    this.kgm,
    this.tableLabel = 'سایز',
  });

  final String id;
  final String name;
  final IconData icon;
  final List<_Param> params;
  final List<_TblRow>? table;
  final String tableLabel;

  /// وزن هر متر (کیلوگرم) از روی ابعاد
  final double Function(Map<String, double> v)? kgm;

  /// عنوان ردیف در صورت وضعیت
  final String Function(Map<String, double> v, String tl) title;
}

const List<double> _sizesCommon = <double>[20, 25, 30, 40, 50, 60, 80, 100, 120, 150];

const List<_TblRow> _ipe = <_TblRow>[
  _TblRow('80', 6.0), _TblRow('100', 8.1), _TblRow('120', 10.4), _TblRow('140', 12.9),
  _TblRow('160', 15.8), _TblRow('180', 18.8), _TblRow('200', 22.4), _TblRow('220', 26.2),
  _TblRow('240', 30.7), _TblRow('270', 36.1), _TblRow('300', 42.2), _TblRow('330', 49.1),
  _TblRow('360', 57.1), _TblRow('400', 66.3), _TblRow('450', 77.6), _TblRow('500', 90.7),
  _TblRow('550', 106), _TblRow('600', 122),
];

const List<_TblRow> _inp = <_TblRow>[
  _TblRow('80', 5.94), _TblRow('100', 8.34), _TblRow('120', 11.1), _TblRow('140', 14.3),
  _TblRow('160', 17.9), _TblRow('180', 21.9), _TblRow('200', 26.2), _TblRow('220', 31.1),
  _TblRow('240', 36.2), _TblRow('260', 41.9), _TblRow('280', 47.9), _TblRow('300', 54.2),
];

const List<_TblRow> _upn = <_TblRow>[
  _TblRow('80', 8.64), _TblRow('100', 10.6), _TblRow('120', 13.4), _TblRow('140', 16.0),
  _TblRow('160', 18.8), _TblRow('180', 22.0), _TblRow('200', 25.3), _TblRow('220', 29.4),
  _TblRow('240', 33.2), _TblRow('260', 37.9), _TblRow('280', 41.8), _TblRow('300', 46.2),
];

const List<_TblRow> _hea = <_TblRow>[
  _TblRow('100', 16.7), _TblRow('120', 19.9), _TblRow('140', 24.7), _TblRow('160', 30.4),
  _TblRow('180', 35.5), _TblRow('200', 42.3), _TblRow('220', 50.5), _TblRow('240', 60.3),
  _TblRow('260', 68.2), _TblRow('280', 76.4), _TblRow('300', 88.3), _TblRow('320', 97.6),
  _TblRow('340', 105), _TblRow('360', 112), _TblRow('400', 125),
];

const List<_TblRow> _heb = <_TblRow>[
  _TblRow('100', 20.4), _TblRow('120', 26.7), _TblRow('140', 33.7), _TblRow('160', 42.6),
  _TblRow('180', 51.2), _TblRow('200', 61.3), _TblRow('220', 71.5), _TblRow('240', 83.2),
  _TblRow('260', 93.0), _TblRow('280', 103), _TblRow('300', 117), _TblRow('320', 127),
  _TblRow('340', 134), _TblRow('360', 142), _TblRow('400', 155),
];

String _dims(List<double> d) => d.map((e) => _n(e)).join('×');

final List<_Cat> _kCats = <_Cat>[
  _Cat(
    id: 'rebar',
    name: 'میلگرد',
    icon: Icons.horizontal_rule_rounded,
    params: const <_Param>[
      _Param('d', 'قطر (Ø)', <double>[6, 8, 10, 12, 14, 16, 18, 20, 22, 25, 28, 30, 32, 36, 40], def: 16),
    ],
    kgm: (v) => v['d']! * v['d']! * 0.0061654,
    title: (v, t) => 'میلگرد Ø${_n(v['d']!)}',
  ),
  _Cat(
    id: 'ibeam_ipe',
    name: 'تیرآهن IPE',
    icon: Icons.view_headline_rounded,
    table: _ipe,
    tableLabel: 'شمارهٔ IPE',
    title: (v, t) => 'تیرآهن IPE $t',
  ),
  _Cat(
    id: 'ibeam_inp',
    name: 'تیرآهن INP',
    icon: Icons.view_headline_rounded,
    table: _inp,
    tableLabel: 'شمارهٔ INP',
    title: (v, t) => 'تیرآهن INP $t',
  ),
  _Cat(
    id: 'sheet',
    name: 'ورق',
    icon: Icons.crop_landscape_rounded,
    params: const <_Param>[
      _Param('t', 'ضخامت', <double>[0.5, 0.7, 0.8, 1, 1.25, 1.5, 2, 2.5, 3, 4, 5, 6, 8, 10, 12, 15, 20, 25, 30, 40, 50], def: 5),
      _Param('w', 'عرض ورق', <double>[1000, 1250, 1500, 2000], def: 1250),
    ],
    kgm: (v) => v['t']! * (v['w']! / 1000) * 7.85,
    title: (v, t) => 'ورق ${_n(v['t']!)} (عرض ${_n(v['w']!)})',
  ),
  _Cat(
    id: 'box',
    name: 'قوطی',
    icon: Icons.crop_square_rounded,
    params: const <_Param>[
      _Param('a', 'ضلع اول (a)', <double>[20, 25, 30, 40, 50, 60, 80, 100, 120, 150, 200], def: 40),
      _Param('b', 'ضلع دوم (b)', <double>[20, 25, 30, 40, 50, 60, 80, 100, 120, 150, 200], def: 40),
      _Param('t', 'ضخامت (t)', <double>[1.5, 2, 2.5, 3, 4, 5, 6, 8], def: 2),
    ],
    kgm: (v) => (2 * (v['a']! + v['b']!) - 4 * v['t']!) * v['t']! * 0.00785,
    title: (v, t) => 'قوطی ${_dims([v['a']!, v['b']!, v['t']!])}',
  ),
  _Cat(
    id: 'pipe',
    name: 'لوله',
    icon: Icons.circle_outlined,
    params: const <_Param>[
      _Param('D', 'قطر خارجی (D)', <double>[21.3, 26.7, 33.4, 42.2, 48.3, 60.3, 73, 88.9, 114.3, 141.3, 168.3, 219.1], def: 60.3),
      _Param('t', 'ضخامت (t)', <double>[2, 2.5, 2.9, 3.2, 3.6, 4, 4.5, 5, 6, 8, 10], def: 3.6),
    ],
    kgm: (v) => (v['D']! - v['t']!) * v['t']! * 0.02466,
    title: (v, t) => 'لوله Ø${_n(v['D']!)}×${_n(v['t']!)}',
  ),
  _Cat(
    id: 'angle',
    name: 'نبشی',
    icon: Icons.turn_left_rounded,
    params: const <_Param>[
      _Param('a', 'بال عمودی (a)', <double>[20, 25, 30, 35, 40, 50, 60, 70, 80, 100, 120, 150], def: 40),
      _Param('b', 'بال افقی (b)', <double>[20, 25, 30, 35, 40, 50, 60, 70, 80, 100, 120, 150], def: 40),
      _Param('t', 'ضخامت (t)', <double>[3, 4, 5, 6, 8, 10, 12], def: 4),
    ],
    kgm: (v) => v['t']! * (v['a']! + v['b']! - v['t']!) * 0.00785,
    title: (v, t) => 'نبشی ${_dims([v['a']!, v['b']!, v['t']!])}',
  ),
  _Cat(
    id: 'flat',
    name: 'تسمه',
    icon: Icons.remove_rounded,
    params: const <_Param>[
      _Param('w', 'عرض (w)', <double>[20, 25, 30, 40, 50, 60, 80, 100, 120, 150, 200], def: 40),
      _Param('t', 'ضخامت (t)', <double>[3, 4, 5, 6, 8, 10, 12, 15, 20], def: 5),
    ],
    kgm: (v) => v['w']! * v['t']! * 0.00785,
    title: (v, t) => 'تسمه ${_dims([v['w']!, v['t']!])}',
  ),
  _Cat(
    id: 'square',
    name: 'میلگرد چهارگوش',
    icon: Icons.square_outlined,
    params: const <_Param>[
      _Param('a', 'ضلع (a)', <double>[8, 10, 12, 14, 16, 18, 20, 25, 30, 40, 50], def: 12),
    ],
    kgm: (v) => v['a']! * v['a']! * 0.00785,
    title: (v, t) => 'میلگرد چهارگوش ${_n(v['a']!)}',
  ),
  _Cat(
    id: 'channel',
    name: 'ناودانی UPN',
    icon: Icons.table_rows_rounded,
    table: _upn,
    tableLabel: 'شمارهٔ UPN',
    title: (v, t) => 'ناودانی UPN $t',
  ),
  _Cat(
    id: 'hea',
    name: 'بال‌پهن HEA',
    icon: Icons.view_headline_rounded,
    table: _hea,
    tableLabel: 'شمارهٔ HEA',
    title: (v, t) => 'بال‌پهن HEA $t',
  ),
  _Cat(
    id: 'heb',
    name: 'بال‌پهن HEB',
    icon: Icons.view_headline_rounded,
    table: _heb,
    tableLabel: 'شمارهٔ HEB',
    title: (v, t) => 'بال‌پهن HEB $t',
  ),
  _Cat(
    id: 'custom',
    name: 'سایر (وزن دلخواه)',
    icon: Icons.tune_rounded,
    params: const <_Param>[
      _Param('kg', 'وزن هر متر', <double>[], unit: 'kg/m', def: 5),
    ],
    kgm: (v) => v['kg']!,
    title: (v, t) => 'مقطع دلخواه (${_n(v['kg']!)} kg/m)',
  ),
];

// ---------------------------------------------------------------- ردیف صورت وضعیت

class _Row {
  _Row({
    required this.id,
    required this.name,
    required this.kgm,
    this.len = 0,
    this.cnt = 1,
    this.price = 0,
  });

  final int id;
  String name;
  double kgm;
  double len;
  double cnt;
  double price;

  double get weight => kgm * len * cnt;
  double get amount => weight * price;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'kgm': kgm,
        'len': len,
        'cnt': cnt,
        'price': price,
      };

  static _Row? fromJson(dynamic j) {
    if (j is! Map) return null;
    try {
      return _Row(
        id: (j['id'] as num).toInt(),
        name: j['name'] as String,
        kgm: (j['kgm'] as num).toDouble(),
        len: (j['len'] as num).toDouble(),
        cnt: (j['cnt'] as num).toDouble(),
        price: (j['price'] as num).toDouble(),
      );
    } catch (_) {
      return null;
    }
  }
}

// ---------------------------------------------------------------- صفحه

class SteelCalculatorScreen extends StatefulWidget {
  const SteelCalculatorScreen({super.key});

  @override
  State<SteelCalculatorScreen> createState() => _SteelCalculatorScreenState();
}

class _SteelCalculatorScreenState extends State<SteelCalculatorScreen> with SingleTickerProviderStateMixin {
  static const String _kStateKey = 'steel_calc_state_v1';
  static const String _kPricesKey = 'steel_calc_prices_v1';

  late final TabController _tabs;
  final Map<String, TextEditingController> _ctl = <String, TextEditingController>{};
  final TextEditingController _lenC = TextEditingController(text: '12');
  final TextEditingController _cntC = TextEditingController(text: '1');
  final TextEditingController _priceC = TextEditingController();
  final TextEditingController _titleC = TextEditingController();
  final TextEditingController _discC = TextEditingController();
  final TextEditingController _vatC = TextEditingController();
  final TextEditingController _freightC = TextEditingController();

  int _cat = 0;
  int _tblSel = 6;
  List<_Row> _rows = <_Row>[];
  Map<String, double> _prices = <String, double>{};
  Timer? _saveTimer;

  _Cat get _c => _kCats[_cat];

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _tabs.addListener(() {
      if (mounted) setState(() {});
    });
    for (final c in <TextEditingController>[_lenC, _cntC, _priceC]) {
      c.addListener(_onQuickChanged);
    }
    for (final c in <TextEditingController>[_titleC, _discC, _vatC, _freightC]) {
      c.addListener(() {
        if (mounted) setState(() {});
        _scheduleSave();
      });
    }
    _load();
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    _tabs.dispose();
    for (final c in _ctl.values) {
      c.dispose();
    }
    for (final c in <TextEditingController>[_lenC, _cntC, _priceC, _titleC, _discC, _vatC, _freightC]) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _pc(String catId, _Param p) {
    return _ctl.putIfAbsent('$catId.${p.key}', () {
      final c = TextEditingController(text: _n(p.def));
      c.addListener(() {
        if (mounted) setState(() {});
      });
      return c;
    });
  }

  void _onQuickChanged() {
    if (mounted) setState(() {});
  }

  // ------------------------------------------------------------ ذخیره / بازیابی

  Future<void> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_kStateKey);
      final pr = p.getString(_kPricesKey);
      if (pr != null) {
        final m = jsonDecode(pr);
        if (m is Map) {
          _prices = <String, double>{
            for (final e in m.entries)
              if (e.value is num) e.key.toString(): (e.value as num).toDouble(),
          };
        }
      }
      if (raw != null) {
        final m = jsonDecode(raw);
        if (m is Map) {
          final list = m['rows'];
          if (list is List) {
            _rows = <_Row>[
              for (final j in list)
                if (_Row.fromJson(j) != null) _Row.fromJson(j)!,
            ];
          }
          _titleC.text = (m['title'] ?? '').toString();
          _discC.text = (m['disc'] ?? '').toString();
          _vatC.text = (m['vat'] ?? '').toString();
          _freightC.text = (m['freight'] ?? '').toString();
        }
      }
      if (!mounted) return;
      _priceC.text = _prices[_c.id] != null ? _grp(_prices[_c.id]!.round().toString()) : '';
      setState(() {});
    } catch (_) {}
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 500), _save);
  }

  Future<void> _save() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(
        _kStateKey,
        jsonEncode(<String, dynamic>{
          'rows': _rows.map((r) => r.toJson()).toList(),
          'title': _titleC.text,
          'disc': _discC.text,
          'vat': _vatC.text,
          'freight': _freightC.text,
        }),
      );
      await p.setString(_kPricesKey, jsonEncode(_prices));
    } catch (_) {}
  }

  // ------------------------------------------------------------ محاسبهٔ سریع

  Map<String, double> _values() {
    final m = <String, double>{};
    for (final p in _c.params) {
      m[p.key] = _num(_pc(_c.id, p).text) ?? 0;
    }
    return m;
  }

  String _tblLabel() {
    final t = _c.table;
    if (t == null) return '';
    return t[_tblSel.clamp(0, t.length - 1)].label;
  }

  double? _kgPerM() {
    final t = _c.table;
    if (t != null) return t[_tblSel.clamp(0, t.length - 1)].kg;
    final v = _values();
    if (v.values.any((e) => e <= 0)) return null;
    final r = _c.kgm!(v);
    if (r.isNaN || r.isInfinite || r <= 0) return null;
    return r;
  }

  String _rowTitle() => _c.title(_values(), _tblLabel());

  void _selectCat(int i) {
    setState(() {
      _cat = i;
      final t = _c.table;
      if (t != null) _tblSel = t.length ~/ 2;
    });
    _priceC.text = _prices[_c.id] != null ? _grp(_prices[_c.id]!.round().toString()) : '';
  }

  void _addToStatement() {
    final kgm = _kgPerM();
    final len = _num(_lenC.text) ?? 0;
    final cnt = _num(_cntC.text) ?? 0;
    final price = _num(_priceC.text) ?? 0;
    if (kgm == null || len <= 0 || cnt <= 0) {
      _snack('ابعاد، طول و تعداد را کامل وارد کنید');
      return;
    }
    if (price > 0) _prices[_c.id] = price;
    setState(() {
      _rows.add(_Row(
        id: DateTime.now().microsecondsSinceEpoch,
        name: _rowTitle(),
        kgm: kgm,
        len: len,
        cnt: cnt,
        price: price,
      ));
    });
    _scheduleSave();
    HapticFeedback.mediumImpact();
    _snack('به صورت وضعیت اضافه شد');
    _tabs.animateTo(1);
  }

  void _snack(String t) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(duration: const Duration(seconds: 2), content: Text(t, textAlign: TextAlign.center)));
  }

  // ------------------------------------------------------------ جمع‌ها

  double get _sumKg => _rows.fold<double>(0, (s, r) => s + r.weight);
  double get _sumAmount => _rows.fold<double>(0, (s, r) => s + r.amount);
  double get _disc => (_num(_discC.text) ?? 0).clamp(0, 100).toDouble();
  double get _vatP => (_num(_vatC.text) ?? 0).clamp(0, 100).toDouble();
  double get _freight => _num(_freightC.text) ?? 0;
  double get _afterDisc => _sumAmount * (1 - _disc / 100);
  double get _vatAmount => _afterDisc * _vatP / 100;
  double get _finalAmount => _afterDisc + _vatAmount + _freight;

  // ------------------------------------------------------------ خروجی متنی

  String _statementText() {
    final b = StringBuffer();
    b.writeln('صورت وضعیت خرید آهن‌آلات');
    if (_titleC.text.trim().isNotEmpty) b.writeln(_titleC.text.trim());
    b.writeln('------------------------------');
    for (var i = 0; i < _rows.length; i++) {
      final r = _rows[i];
      b.writeln('${i + 1}) ${r.name}');
      b.writeln('   ${_g(r.len)} متر × ${_g(r.cnt, 0)} عدد = ${_g(r.weight)} کیلوگرم');
      if (r.price > 0) {
        b.writeln('   ${_money(r.price)} × ${_g(r.weight)} = ${_money(r.amount)} $_kCurrency');
      }
    }
    b.writeln('------------------------------');
    b.writeln('جمع وزن: ${_g(_sumKg)} کیلوگرم (${_g(_sumKg / 1000, 3)} تن)');
    b.writeln('جمع مبلغ: ${_money(_sumAmount)} $_kCurrency');
    if (_disc > 0) b.writeln('تخفیف ${_n(_disc)}٪: ${_money(_sumAmount - _afterDisc)}-');
    if (_vatP > 0) b.writeln('ارزش افزوده ${_n(_vatP)}٪: ${_money(_vatAmount)}');
    if (_freight > 0) b.writeln('کرایه حمل: ${_money(_freight)}');
    b.writeln('مبلغ نهایی: ${_money(_finalAmount)} $_kCurrency');
    b.writeln('* وزن‌ها تئوری هستند؛ وزن واقعی کارخانه ممکن است کمی متفاوت باشد.');
    return b.toString();
  }

  String _statementTsv() {
    final b = StringBuffer();
    b.writeln(['ردیف', 'شرح', 'طول (m)', 'تعداد', 'وزن واحد (kg/m)', 'وزن کل (kg)', 'قیمت هر کیلو', 'مبلغ'].join('\t'));
    for (var i = 0; i < _rows.length; i++) {
      final r = _rows[i];
      b.writeln([
        i + 1,
        r.name,
        _n(r.len),
        _n(r.cnt, 0),
        _n(r.kgm, 3),
        _n(r.weight),
        _n(r.price, 0),
        _n(r.amount, 0),
      ].join('\t'));
    }
    b.writeln(['', 'جمع', '', '', '', _n(_sumKg), '', _n(_sumAmount, 0)].join('\t'));
    if (_disc > 0) b.writeln(['', 'تخفیف ${_n(_disc)}٪', '', '', '', '', '', _n(_sumAmount - _afterDisc, 0)].join('\t'));
    if (_vatP > 0) b.writeln(['', 'ارزش افزوده ${_n(_vatP)}٪', '', '', '', '', '', _n(_vatAmount, 0)].join('\t'));
    if (_freight > 0) b.writeln(['', 'کرایه حمل', '', '', '', '', '', _n(_freight, 0)].join('\t'));
    b.writeln(['', 'مبلغ نهایی', '', '', '', '', '', _n(_finalAmount, 0)].join('\t'));
    return b.toString();
  }

  void _copy(String text, String msg) {
    Clipboard.setData(ClipboardData(text: text));
    _snack(msg);
  }

  Future<void> _confirmClear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: kToolCard,
          title: const Text('پاک کردن صورت وضعیت', style: TextStyle(color: kToolGold, fontWeight: FontWeight.w900)),
          content: const Text('همهٔ ردیف‌ها حذف شوند؟', style: TextStyle(color: Colors.white70)),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('انصراف')),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('حذف همه', style: TextStyle(color: _kRed)),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      setState(() => _rows = <_Row>[]);
      _scheduleSave();
    }
  }

  // ------------------------------------------------------------ ساختار

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: kToolBg,
        appBar: AppBar(
          backgroundColor: kToolBg,
          elevation: 0,
          centerTitle: true,
          iconTheme: const IconThemeData(color: kToolGold),
          title: const Text(
            'محاسبهٔ آهن‌آلات',
            style: TextStyle(color: kToolGold, fontWeight: FontWeight.bold, fontSize: 19),
          ),
          bottom: TabBar(
            controller: _tabs,
            indicatorColor: kToolGold,
            labelColor: kToolGold,
            unselectedLabelColor: Colors.white54,
            labelStyle: const TextStyle(fontWeight: FontWeight.w800),
            tabs: [
              const Tab(icon: Icon(Icons.calculate_rounded, size: 20), text: 'محاسبهٔ سریع'),
              Tab(icon: const Icon(Icons.receipt_long_rounded, size: 20), text: 'صورت وضعیت (${_rows.length})'),
            ],
          ),
        ),
        body: SafeArea(
          child: TabBarView(
            controller: _tabs,
            children: [_quickTab(), _statementTab()],
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------ تب ۱: محاسبهٔ سریع

  Widget _quickTab() {
    final kgm = _kgPerM();
    final len = _num(_lenC.text) ?? 0;
    final cnt = _num(_cntC.text) ?? 0;
    final price = _num(_priceC.text) ?? 0;
    final total = kgm == null ? 0.0 : kgm * len * cnt;
    final amount = total * price;
    final pr = _c.table != null ? null : _values();
    final dimLabel = _c.title(_values(), _tblLabel());

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
      children: [
        SizedBox(
          height: 44,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _kCats.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final sel = i == _cat;
              return GestureDetector(
                onTap: () => _selectCat(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: sel ? kToolGold : kToolCard,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: sel ? kToolGold : Colors.white24),
                  ),
                  child: Row(
                    children: [
                      Icon(_kCats[i].icon, size: 18, color: sel ? kToolBg : kToolGold),
                      const SizedBox(width: 6),
                      Text(
                        _kCats[i].name,
                        style: TextStyle(color: sel ? kToolBg : Colors.white, fontWeight: FontWeight.w800, fontSize: 13.5),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        Container(
          height: 178,
          decoration: toolCardDecoration(radius: 22),
          clipBehavior: Clip.antiAlias,
          child: CustomPaint(
            painter: _SectionPainter(
              id: _c.id,
              v: pr ?? <String, double>{},
              tbl: _tblLabel(),
              caption: dimLabel,
            ),
            child: const SizedBox.expand(),
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: toolCardDecoration(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_c.table != null) ...[
                Text(_c.tableLabel, style: const TextStyle(color: kToolGold, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    for (var i = 0; i < _c.table!.length; i++)
                      ChoiceChip(
                        label: Text(_c.table![i].label),
                        selected: i == _tblSel,
                        selectedColor: kToolGold,
                        backgroundColor: _kField,
                        side: BorderSide(color: i == _tblSel ? kToolGold : Colors.white24),
                        labelStyle: TextStyle(color: i == _tblSel ? kToolBg : Colors.white, fontWeight: FontWeight.w800),
                        onSelected: (_) => setState(() => _tblSel = i),
                      ),
                  ],
                ),
              ] else
                for (final p in _c.params) _paramField(p),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: _numField(_lenC, 'طول هر شاخه/قطعه', suffix: 'متر')),
                  const SizedBox(width: 10),
                  Expanded(child: _numField(_cntC, 'تعداد', suffix: 'عدد')),
                ],
              ),
              Wrap(
                spacing: 7,
                children: [
                  for (final m in <double>[1, 6, 12])
                    ActionChip(
                      label: Text('${_n(m)} متر'),
                      backgroundColor: _kField,
                      side: const BorderSide(color: Colors.white24),
                      labelStyle: const TextStyle(color: Colors.white70, fontSize: 12),
                      onPressed: () => _lenC.text = _n(m),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _priceC,
                keyboardType: TextInputType.number,
                inputFormatters: [_ThousandsFormatter()],
                textDirection: TextDirection.ltr,
                style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700),
                decoration: toolInputDecoration('قیمت روز هر کیلوگرم (اختیاری)', suffix: _kCurrency),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _resultCard(kgm, total, amount, price),
        const SizedBox(height: 14),
        SizedBox(
          height: 52,
          child: ElevatedButton.icon(
            onPressed: _addToStatement,
            icon: const Icon(Icons.playlist_add_rounded, color: kToolBg),
            label: const Text('افزودن به صورت وضعیت', style: TextStyle(color: kToolBg, fontWeight: FontWeight.w900, fontSize: 16)),
            style: ElevatedButton.styleFrom(
              backgroundColor: kToolGold,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'وزن‌ها تئوری‌اند (چگالی فولاد ۷۸۵۰ kg/m³). وزن واقعی کارخانه ممکن است چند درصد متفاوت باشد؛ '
          'برای محاسبهٔ سازه‌ای یا قرارداد، به مشخصات کارخانه و استاندارد مراجعه کنید.',
          style: TextStyle(color: Colors.white38, fontSize: 11.5, height: 1.7),
        ),
      ],
    );
  }

  Widget _numField(TextEditingController c, String label, {String? suffix}) {
    return TextField(
      controller: c,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: _decimalFormatters,
      textDirection: TextDirection.ltr,
      style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700),
      decoration: toolInputDecoration(label, suffix: suffix),
    );
  }

  Widget _paramField(_Param p) {
    final c = _pc(_c.id, p);
    final cur = _num(c.text);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _numField(c, p.label, suffix: p.unit),
          if (p.presets.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 0,
              children: [
                for (final v in p.presets)
                  ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    label: Text(_n(v)),
                    selected: cur == v,
                    selectedColor: kToolGold,
                    backgroundColor: _kField,
                    side: BorderSide(color: cur == v ? kToolGold : Colors.white24),
                    labelStyle: TextStyle(color: cur == v ? kToolBg : Colors.white70, fontSize: 12.5, fontWeight: FontWeight.w700),
                    onSelected: (_) => c.text = _n(v),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _resultCard(double? kgm, double total, double amount, double price) {
    final ok = kgm != null;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff1d4a3a), Color(0xff0c2a2f)],
        ),
        border: Border.all(color: _kGreen.withValues(alpha: 0.55)),
      ),
      child: Column(
        children: [
          _kv('وزن هر متر', ok ? '${_g(kgm, 3)} kg' : '—'),
          const Divider(color: Colors.white12, height: 18),
          const Text('وزن کل', style: TextStyle(color: Colors.white60, fontSize: 13)),
          const SizedBox(height: 2),
          Text(
            ok ? '${_g(total)} کیلوگرم' : '—',
            style: const TextStyle(color: _kGreen, fontSize: 30, fontWeight: FontWeight.w900),
          ),
          if (ok && total >= 1000)
            Text('= ${_g(total / 1000, 3)} تن', style: const TextStyle(color: Colors.white70, fontSize: 14)),
          if (ok && price > 0) ...[
            const Divider(color: Colors.white12, height: 22),
            const Text('مبلغ کل', style: TextStyle(color: Colors.white60, fontSize: 13)),
            const SizedBox(height: 2),
            Text(
              '${_money(amount)} $_kCurrency',
              style: const TextStyle(color: kToolGold, fontSize: 24, fontWeight: FontWeight.w900),
            ),
          ],
        ],
      ),
    );
  }

  Widget _kv(String k, String v, {Color? color, double size = 15, bool bold = false}) {
    return Row(
      children: [
        Expanded(child: Text(k, style: TextStyle(color: Colors.white70, fontSize: size))),
        Text(v, style: TextStyle(color: color ?? Colors.white, fontSize: size, fontWeight: bold ? FontWeight.w900 : FontWeight.w700)),
      ],
    );
  }

  // ------------------------------------------------------------ تب ۲: صورت وضعیت

  Widget _statementTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
      children: [
        TextField(
          controller: _titleC,
          style: const TextStyle(color: Colors.white),
          decoration: toolInputDecoration('عنوان (پروژه / فروشنده / تاریخ) — اختیاری'),
        ),
        const SizedBox(height: 12),
        if (_rows.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
            decoration: toolCardDecoration(),
            child: Column(
              children: [
                const Icon(Icons.receipt_long_rounded, size: 46, color: Colors.white24),
                const SizedBox(height: 10),
                const Text(
                  'هنوز ردیفی ندارید',
                  style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w800, fontSize: 16),
                ),
                const SizedBox(height: 6),
                const Text(
                  'در «محاسبهٔ سریع» مقطع و ابعاد را انتخاب کنید و با دکمهٔ «افزودن به صورت وضعیت» ردیف بسازید.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white54, height: 1.7),
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: () => _tabs.animateTo(0),
                  icon: const Icon(Icons.add_rounded, color: kToolGold),
                  label: const Text('افزودن ردیف', style: TextStyle(color: kToolGold)),
                  style: OutlinedButton.styleFrom(side: const BorderSide(color: kToolGold)),
                ),
              ],
            ),
          )
        else ...[
          for (var i = 0; i < _rows.length; i++)
            _RowCard(
              key: ValueKey<int>(_rows[i].id),
              index: i,
              row: _rows[i],
              onChanged: () {
                setState(() {});
                _scheduleSave();
              },
              onDelete: () {
                setState(() => _rows.removeAt(i));
                _scheduleSave();
              },
            ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => _tabs.animateTo(0),
              icon: const Icon(Icons.add_circle_outline_rounded, color: kToolGold),
              label: const Text('افزودن ردیف جدید', style: TextStyle(color: kToolGold, fontWeight: FontWeight.w800)),
            ),
          ),
          const SizedBox(height: 4),
          _summaryCard(),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _actionBtn(Icons.copy_rounded, 'کپی متن', () => _copy(_statementText(), 'متن صورت وضعیت کپی شد')),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _actionBtn(Icons.table_chart_rounded, 'کپی برای اکسل', () => _copy(_statementTsv(), 'در اکسل Paste کنید')),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Center(
            child: TextButton.icon(
              onPressed: _confirmClear,
              icon: const Icon(Icons.delete_outline_rounded, color: _kRed),
              label: const Text('پاک کردن همهٔ ردیف‌ها', style: TextStyle(color: _kRed)),
            ),
          ),
        ],
      ],
    );
  }

  Widget _actionBtn(IconData ic, String t, VoidCallback f) {
    return SizedBox(
      height: 48,
      child: OutlinedButton.icon(
        onPressed: f,
        icon: Icon(ic, color: kToolGold, size: 20),
        label: Text(t, style: const TextStyle(color: kToolGold, fontWeight: FontWeight.w800)),
        style: OutlinedButton.styleFrom(
          side: BorderSide(color: kToolGold.withValues(alpha: 0.6)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
    );
  }

  Widget _summaryCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff3a2f14), Color(0xff1a1a14)],
        ),
        border: Border.all(color: kToolGold.withValues(alpha: 0.6)),
      ),
      child: Column(
        children: [
          _kv('جمع وزن', '${_g(_sumKg)} kg  (${_g(_sumKg / 1000, 3)} تن)', color: _kGreen, bold: true),
          const SizedBox(height: 8),
          _kv('جمع مبلغ', '${_money(_sumAmount)} $_kCurrency', color: kToolGold, bold: true),
          const Divider(color: Colors.white12, height: 22),
          Row(
            children: [
              Expanded(child: _numField(_discC, 'تخفیف', suffix: '٪')),
              const SizedBox(width: 10),
              Expanded(child: _numField(_vatC, 'ارزش افزوده', suffix: '٪')),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _freightC,
            keyboardType: TextInputType.number,
            inputFormatters: [_ThousandsFormatter()],
            textDirection: TextDirection.ltr,
            style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700),
            decoration: toolInputDecoration('کرایه حمل / هزینهٔ اضافه', suffix: _kCurrency),
          ),
          const SizedBox(height: 12),
          if (_disc > 0) _kv('پس از تخفیف', _money(_afterDisc), size: 13.5),
          if (_vatP > 0) _kv('ارزش افزوده', _money(_vatAmount), size: 13.5),
          if (_freight > 0) _kv('کرایه حمل', _money(_freight), size: 13.5),
          const Divider(color: Colors.white12, height: 22),
          const Text('مبلغ نهایی', style: TextStyle(color: Colors.white60, fontSize: 13)),
          Text(
            '${_money(_finalAmount)} $_kCurrency',
            style: const TextStyle(color: kToolGold, fontSize: 28, fontWeight: FontWeight.w900),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- کارت یک ردیف (قابل ویرایش)

class _RowCard extends StatefulWidget {
  const _RowCard({
    super.key,
    required this.index,
    required this.row,
    required this.onChanged,
    required this.onDelete,
  });

  final int index;
  final _Row row;
  final VoidCallback onChanged;
  final VoidCallback onDelete;

  @override
  State<_RowCard> createState() => _RowCardState();
}

class _RowCardState extends State<_RowCard> {
  late final TextEditingController _l;
  late final TextEditingController _c;
  late final TextEditingController _p;

  @override
  void initState() {
    super.initState();
    _l = TextEditingController(text: _n(widget.row.len));
    _c = TextEditingController(text: _n(widget.row.cnt, 0));
    _p = TextEditingController(text: widget.row.price > 0 ? _money(widget.row.price) : '');
  }

  @override
  void dispose() {
    _l.dispose();
    _c.dispose();
    _p.dispose();
    super.dispose();
  }

  void _upd() {
    widget.row.len = _num(_l.text) ?? 0;
    widget.row.cnt = _num(_c.text) ?? 0;
    widget.row.price = _num(_p.text) ?? 0;
    widget.onChanged();
  }

  Widget _mini(TextEditingController c, String label, {List<TextInputFormatter>? fmt}) {
    return Expanded(
      child: TextField(
        controller: c,
        onChanged: (_) => _upd(),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: fmt ?? _decimalFormatters,
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
        decoration: InputDecoration(
          isDense: true,
          labelText: label,
          labelStyle: const TextStyle(color: Colors.white54, fontSize: 12),
          filled: true,
          fillColor: _kField,
          contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.row;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 12),
      decoration: toolCardDecoration(),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: kToolGold.withValues(alpha: 0.18), shape: BoxShape.circle),
                child: Text('${widget.index + 1}', style: const TextStyle(color: kToolGold, fontWeight: FontWeight.w900, fontSize: 12.5)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(r.name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: widget.onDelete,
                icon: const Icon(Icons.close_rounded, color: _kRed, size: 22),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              _mini(_l, 'طول (m)'),
              const SizedBox(width: 8),
              _mini(_c, 'تعداد'),
              const SizedBox(width: 8),
              _mini(_p, 'قیمت هر کیلو', fmt: <TextInputFormatter>[_ThousandsFormatter()]),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${_g(r.kgm, 3)} kg/m  ·  ${_g(r.weight)} kg',
                  style: const TextStyle(color: _kGreen, fontWeight: FontWeight.w800, fontSize: 13.5),
                ),
              ),
              Text(
                r.price > 0 ? '${_money(r.amount)} $_kCurrency' : '—',
                style: const TextStyle(color: kToolGold, fontWeight: FontWeight.w900, fontSize: 15),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- نقشهٔ مقطع (رسم با کد)

class _SectionPainter extends CustomPainter {
  _SectionPainter({required this.id, required this.v, required this.tbl, required this.caption});

  final String id;
  final Map<String, double> v;
  final String tbl;
  final String caption;

  double _v(String k, double d) {
    final x = v[k];
    return (x == null || x <= 0) ? d : x;
  }

  void _txt(Canvas c, String s, Offset p, {double size = 12, Color color = kToolGold, String anchor = 'c', FontWeight w = FontWeight.w700}) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: TextStyle(color: color, fontSize: size, fontWeight: w)),
      textDirection: TextDirection.ltr,
    )..layout();
    double dx = p.dx - tp.width / 2;
    if (anchor == 'l') dx = p.dx;
    if (anchor == 'r') dx = p.dx - tp.width;
    tp.paint(c, Offset(dx, p.dy - tp.height / 2));
  }

  void _dimH(Canvas c, double x1, double x2, double y, String s, Paint p) {
    c.drawLine(Offset(x1, y), Offset(x2, y), p);
    c.drawLine(Offset(x1, y - 4), Offset(x1, y + 4), p);
    c.drawLine(Offset(x2, y - 4), Offset(x2, y + 4), p);
    _txt(c, s, Offset((x1 + x2) / 2, y + 11), size: 11.5);
  }

  void _dimV(Canvas c, double x, double y1, double y2, String s, Paint p, {bool left = false}) {
    c.drawLine(Offset(x, y1), Offset(x, y2), p);
    c.drawLine(Offset(x - 4, y1), Offset(x + 4, y1), p);
    c.drawLine(Offset(x - 4, y2), Offset(x + 4, y2), p);
    _txt(c, s, Offset(left ? x - 7 : x + 7, (y1 + y2) / 2), size: 11.5, anchor: left ? 'r' : 'l');
  }

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final fill = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xffe3ebf1), Color(0xff7d93a3), Color(0xff55697a)],
      ).createShader(rect);
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..color = const Color(0xff2b3b47);
    final dim = Paint()
      ..strokeWidth = 1.2
      ..color = kToolGold.withValues(alpha: 0.85);

    // شبکهٔ ملایم پس‌زمینه (حس نقشه)
    final grid = Paint()
      ..strokeWidth = 0.6
      ..color = Colors.white.withValues(alpha: 0.04);
    for (double x = 0; x < size.width; x += 22) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (double y = 0; y < size.height; y += 22) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    final cx = size.width / 2;
    final cy = size.height / 2 - 12;
    final box = math.min(size.width * 0.5, size.height * 0.56);

    switch (id) {
      case 'rebar':
        {
          final d = _v('d', 16);
          final r = box / 2;
          final rib = Paint()
            ..color = const Color(0xff55697a)
            ..strokeWidth = 3
            ..strokeCap = StrokeCap.round;
          for (var i = 0; i < 20; i++) {
            final a = i * math.pi / 10;
            canvas.drawLine(
              Offset(cx + math.cos(a) * (r - 1), cy + math.sin(a) * (r - 1)),
              Offset(cx + math.cos(a) * (r + 5), cy + math.sin(a) * (r + 5)),
              rib,
            );
          }
          canvas.drawCircle(Offset(cx, cy), r, fill);
          canvas.drawCircle(Offset(cx, cy), r, edge);
          _dimH(canvas, cx - r, cx + r, cy + r + 16, 'Ø ${_n(d)}', dim);
        }
        break;
      case 'square':
        {
          final a = _v('a', 12);
          final s = box * 0.9;
          final r = Rect.fromCenter(center: Offset(cx, cy), width: s, height: s);
          canvas.drawRect(r, fill);
          canvas.drawRect(r, edge);
          _dimH(canvas, r.left, r.right, r.bottom + 14, _n(a), dim);
        }
        break;
      case 'flat':
        {
          final w = _v('w', 40);
          final t = _v('t', 5);
          final W = math.min(size.width * 0.55, box * 1.7);
          final H = (W * t / w).clamp(8.0, box * 0.8).toDouble();
          final r = Rect.fromCenter(center: Offset(cx, cy), width: W, height: H);
          canvas.drawRect(r, fill);
          canvas.drawRect(r, edge);
          _dimH(canvas, r.left, r.right, r.bottom + 14, 'w = ${_n(w)}', dim);
          _dimV(canvas, r.right + 12, r.top, r.bottom, 't = ${_n(t)}', dim);
        }
        break;
      case 'sheet':
        {
          final t = _v('t', 5);
          final w = _v('w', 1250);
          final W = math.min(size.width * 0.5, box * 1.6);
          final H = (t * 2.2).clamp(10.0, 34.0).toDouble();
          const skew = 34.0;
          final x0 = cx - W / 2 - skew / 2;
          final y0 = cy - H / 2 + 6;
          final front = Rect.fromLTWH(x0, y0, W, H);
          final top = Path()
            ..moveTo(front.left, front.top)
            ..lineTo(front.left + skew, front.top - 26)
            ..lineTo(front.right + skew, front.top - 26)
            ..lineTo(front.right, front.top)
            ..close();
          final side = Path()
            ..moveTo(front.right, front.top)
            ..lineTo(front.right + skew, front.top - 26)
            ..lineTo(front.right + skew, front.bottom - 26)
            ..lineTo(front.right, front.bottom)
            ..close();
          canvas.drawPath(top, Paint()..color = const Color(0xffc4d1da));
          canvas.drawPath(side, Paint()..color = const Color(0xff6b8091));
          canvas.drawRect(front, fill);
          canvas.drawPath(top, edge);
          canvas.drawPath(side, edge);
          canvas.drawRect(front, edge);
          _dimH(canvas, front.left, front.right, front.bottom + 14, 'عرض ${_n(w)}', dim);
          _dimV(canvas, front.right + skew + 10, front.top - 26, front.bottom - 26, 't = ${_n(t)}', dim);
        }
        break;
      case 'pipe':
        {
          final D = _v('D', 60.3);
          final t = _v('t', 3.6);
          final R = box / 2;
          final inner = (R * (D - 2 * t) / D).clamp(R * 0.2, R * 0.92).toDouble();
          final path = Path()
            ..fillType = PathFillType.evenOdd
            ..addOval(Rect.fromCircle(center: Offset(cx, cy), radius: R))
            ..addOval(Rect.fromCircle(center: Offset(cx, cy), radius: inner));
          canvas.drawPath(path, fill);
          canvas.drawCircle(Offset(cx, cy), R, edge);
          canvas.drawCircle(Offset(cx, cy), inner, edge);
          _dimH(canvas, cx - R, cx + R, cy + R + 16, 'D = ${_n(D)}', dim);
          _txt(canvas, 't = ${_n(t)}', Offset(cx + R + 12, cy), anchor: 'l', size: 11.5);
        }
        break;
      case 'box':
        {
          final a = _v('a', 40);
          final b = _v('b', 40);
          final t = _v('t', 2);
          final s = box * 1.15 / math.max(a, b);
          final W = a * s;
          final H = b * s;
          final tp = math.max(2.0, math.min(t * s, math.min(W, H) * 0.3));
          final outer = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(cx, cy), width: W, height: H), Radius.circular(tp * 1.4));
          final inn = RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(cx, cy), width: W - 2 * tp, height: H - 2 * tp),
            Radius.circular(tp * 0.5),
          );
          final path = Path()
            ..fillType = PathFillType.evenOdd
            ..addRRect(outer)
            ..addRRect(inn);
          canvas.drawPath(path, fill);
          canvas.drawRRect(outer, edge);
          canvas.drawRRect(inn, edge);
          _dimH(canvas, outer.left, outer.right, outer.bottom + 14, 'a = ${_n(a)}', dim);
          _dimV(canvas, outer.right + 12, outer.top, outer.bottom, 'b = ${_n(b)}   t = ${_n(t)}', dim);
        }
        break;
      case 'angle':
        {
          final a = _v('a', 40);
          final b = _v('b', 40);
          final t = _v('t', 4);
          final s = box * 1.1 / math.max(a, b);
          final W = b * s;
          final H = a * s;
          final tp = math.max(2.0, math.min(t * s, math.min(W, H) * 0.45));
          final x0 = cx - W / 2;
          final y0 = cy - H / 2;
          final path = Path()
            ..moveTo(x0, y0)
            ..lineTo(x0 + tp, y0)
            ..lineTo(x0 + tp, y0 + H - tp)
            ..lineTo(x0 + W, y0 + H - tp)
            ..lineTo(x0 + W, y0 + H)
            ..lineTo(x0, y0 + H)
            ..close();
          canvas.drawPath(path, fill);
          canvas.drawPath(path, edge);
          _dimH(canvas, x0, x0 + W, y0 + H + 14, 'b = ${_n(b)}', dim);
          _dimV(canvas, x0 - 12, y0, y0 + H, 'a = ${_n(a)}', dim, left: true);
          _txt(canvas, 't = ${_n(t)}', Offset(x0 + W + 10, y0 + H - tp / 2), anchor: 'l', size: 11.5);
        }
        break;
      case 'ibeam_ipe':
      case 'ibeam_inp':
      case 'hea':
      case 'heb':
        {
          final h = double.tryParse(tbl) ?? 200;
          final ratio = id == 'ibeam_ipe' ? 0.5 : (id == 'ibeam_inp' ? 0.45 : 1.0);
          final H = box * 1.05;
          final B = (H * ratio).clamp(H * 0.4, H * 1.0).toDouble();
          final tf = H * (id == 'heb' ? 0.1 : 0.075);
          final tw = H * (id == 'heb' ? 0.065 : 0.05);
          final x0 = cx - B / 2;
          final y0 = cy - H / 2;
          final path = Path()
            ..moveTo(x0, y0)
            ..lineTo(x0 + B, y0)
            ..lineTo(x0 + B, y0 + tf)
            ..lineTo(cx + tw / 2, y0 + tf)
            ..lineTo(cx + tw / 2, y0 + H - tf)
            ..lineTo(x0 + B, y0 + H - tf)
            ..lineTo(x0 + B, y0 + H)
            ..lineTo(x0, y0 + H)
            ..lineTo(x0, y0 + H - tf)
            ..lineTo(cx - tw / 2, y0 + H - tf)
            ..lineTo(cx - tw / 2, y0 + tf)
            ..lineTo(x0, y0 + tf)
            ..close();
          canvas.drawPath(path, fill);
          canvas.drawPath(path, edge);
          _dimV(canvas, x0 + B + 14, y0, y0 + H, 'h = ${_n(h)}', dim);
          _txt(canvas, 'طرح شماتیک', Offset(x0 - 12, cy), anchor: 'r', size: 10.5, color: Colors.white38);
        }
        break;
      case 'channel':
        {
          final h = double.tryParse(tbl) ?? 200;
          final H = box * 1.05;
          final B = H * 0.42;
          final tf = H * 0.08;
          final tw = H * 0.06;
          final x0 = cx - B / 2;
          final y0 = cy - H / 2;
          final path = Path()
            ..moveTo(x0, y0)
            ..lineTo(x0 + B, y0)
            ..lineTo(x0 + B, y0 + tf)
            ..lineTo(x0 + tw, y0 + tf)
            ..lineTo(x0 + tw, y0 + H - tf)
            ..lineTo(x0 + B, y0 + H - tf)
            ..lineTo(x0 + B, y0 + H)
            ..lineTo(x0, y0 + H)
            ..close();
          canvas.drawPath(path, fill);
          canvas.drawPath(path, edge);
          _dimV(canvas, x0 + B + 14, y0, y0 + H, 'h = ${_n(h)}', dim);
          _txt(canvas, 'طرح شماتیک', Offset(x0 - 12, cy), anchor: 'r', size: 10.5, color: Colors.white38);
        }
        break;
      default:
        {
          final r = RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(cx, cy), width: box * 1.4, height: box * 0.45),
            const Radius.circular(10),
          );
          canvas.drawRRect(r, fill);
          canvas.drawRRect(r, edge);
          _txt(canvas, '${_n(_v('kg', 5), 3)} kg/m', Offset(cx, cy), color: kToolBg, size: 14, w: FontWeight.w900);
        }
    }

    _txt(canvas, caption, Offset(cx, size.height - 14), size: 12.5, color: Colors.white70);
  }

  @override
  bool shouldRepaint(covariant _SectionPainter old) =>
      old.id != id || old.tbl != tbl || old.caption != caption || !_sameMap(old.v, v);

  bool _sameMap(Map<String, double> a, Map<String, double> b) {
    if (a.length != b.length) return false;
    for (final e in a.entries) {
      if (b[e.key] != e.value) return false;
    }
    return true;
  }
}
