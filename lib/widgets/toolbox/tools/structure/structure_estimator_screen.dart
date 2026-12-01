import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../tool_ui.dart';
import 'structure_engine.dart';

/// ===============================================================
/// بررسی و برآورد سازهٔ فلزی و بتنی
///
/// • فقط برآورد مقادیر مصالح (وزن، حجم، متراژ، قیمت) — نه طراحی سازه.
/// • همهٔ تصاویر با کد رسم می‌شوند (CustomPainter)؛ هیچ عکسی به برنامه اضافه نمی‌شود.
/// • موتور محاسبه: structure_engine.dart (قابل تست، بدون وابستگی به UI).
/// ===============================================================

const Color _kSteel = Color(0xff6fb7ff);
const Color _kConc = Color(0xffffa56a);
const Color _kOk = Color(0xff73e0a0);
const Color _kBad = Color(0xffff8585);
const Color _kField = Color(0xff0b202c);

// ---------------------------------------------------------------- ذخیره‌سازی

class _Store extends ChangeNotifier {
  static const String _key = 'cyrus_struct_v1';
  final List<StructProject> projects = <StructProject>[];
  String curId = '';
  bool pro = false;
  bool loaded = false;

  StructProject get cur {
    for (final p in projects) {
      if (p.id == curId) return p;
    }
    return projects.first;
  }

  String _newId() => DateTime.now().microsecondsSinceEpoch.toString();

  Future<void> load() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final raw = sp.getString(_key);
      if (raw != null && raw.isNotEmpty) {
        final j = jsonDecode(raw);
        if (j is Map) {
          pro = j['pro'] == true;
          curId = '${j['cur'] ?? ''}';
          final list = j['projects'];
          if (list is List) {
            for (final e in list) {
              if (e is Map) projects.add(StructProject.fromJson(Map<String, dynamic>.from(e)));
            }
          }
        }
      }
    } catch (_) {
      // دادهٔ خراب: با پروژهٔ خالی شروع می‌کنیم
    }
    if (projects.isEmpty) {
      final p = StructProject(id: _newId(), name: 'پروژهٔ من');
      projects.add(p);
      curId = p.id;
    }
    if (!projects.any((p) => p.id == curId)) curId = projects.first.id;
    loaded = true;
    notifyListeners();
  }

  Future<void> save() async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(
        _key,
        jsonEncode(<String, dynamic>{
          'cur': curId,
          'pro': pro,
          'projects': projects.map((e) => e.toJson()).toList(),
        }),
      );
    } catch (_) {}
  }

  void changed() {
    notifyListeners();
    save();
  }

  void addProject(String name) {
    final p = StructProject(id: _newId(), name: name.trim().isEmpty ? 'پروژهٔ جدید' : name.trim());
    projects.add(p);
    curId = p.id;
    changed();
  }

  void deleteProject(String id) {
    if (projects.length <= 1) return;
    projects.removeWhere((p) => p.id == id);
    if (curId == id) curId = projects.first.id;
    changed();
  }

  String exportAll() => jsonEncode(<String, dynamic>{
        'app': 'cyrus_structure',
        'v': 1,
        'projects': projects.map((e) => e.toJson()).toList(),
      });

  /// بازیابی: پروژه‌ها به فهرست اضافه می‌شوند (چیزی حذف نمی‌شود)
  int importAll(String text) {
    final j = jsonDecode(text);
    if (j is! Map || j['app'] != 'cyrus_structure' || j['projects'] is! List) {
      throw const FormatException('bad');
    }
    var n = 0;
    for (final e in (j['projects'] as List)) {
      if (e is Map) {
        final p = StructProject.fromJson(Map<String, dynamic>.from(e));
        p.id = _newId() + n.toString();
        if (projects.any((x) => x.name == p.name)) p.name = '${p.name} (بازیابی)';
        projects.add(p);
        n++;
      }
    }
    if (n > 0) changed();
    return n;
  }
}

// ---------------------------------------------------------------- راهنمای ورودی‌ها

class _Help {
  const _Help(this.title, this.meaning, this.unit, this.formula, this.example);
  final String title;
  final String meaning;
  final String unit;
  final String formula;
  final String example;
}

const _Help _hCount = _Help('تعداد', 'تعداد قطعه یا عضو هم‌شکل و هم‌اندازه.', 'عدد', 'مجموع = تعداد × مقدار هر قطعه', '۸ ستون هم‌اندازه → تعداد = ۸');
const _Help _hLen = _Help('طول هر قطعه', 'طول برش‌خورده و واقعی هر قطعه (نه طول اسمی نقشه).', 'متر', 'طول کل = تعداد × طول هر قطعه', '۸ ستون ۳٫۵ متری → ۲۸ متر');
const _Help _hPlate = _Help('ورق', 'ضخامت، عرض و طول ورق مستطیلی.', 'میلی‌متر', 'وزن = t × w × l × 7850 ÷ 10⁹ (kg)', '۲۰×۳۰۰×۳۰۰ → ۱۴٫۱۳ کیلوگرم');
const _Help _hWeld = _Help('جوش گوشه', 'اندازهٔ ساق جوش گوشه و طول جوش.', 'میلی‌متر / متر', 'وزن هر متر = a² ÷ 2 × 7850 ÷ 10⁶', 'ساق ۶ mm → ۰٫۱۴۱ kg/m');
const _Help _hBolt = _Help('وزن هر پیچ و مهره', 'وزن یک عدد پیچ به‌همراه مهره و واشر (از کاتالوگ تأمین‌کننده).', 'کیلوگرم', 'وزن کل = تعداد × وزن هر عدد', '۳۲ عدد × ۰٫۲۵ = ۸ کیلوگرم');
const _Help _hCover = _Help('پوشش بتن', 'فاصلهٔ سطح بتن تا سطح میلگرد.', 'میلی‌متر', 'طول خاموت = 2×((b−2c)+(h−2c)) + قلاب‌ها', 'مقطع ۴۰۰ و پوشش ۴۰ → ضلع خاموت ۳۲۰');
const _Help _hSecDim = _Help('ابعاد مقطع', 'عرض و ارتفاع مقطع بتنی.', 'میلی‌متر', 'حجم = b × h × طول', '۴۰۰×۴۰۰ و ارتفاع ۳٫۲ → ۰٫۵۱۲ m³');
const _Help _hLong = _Help('میلگرد طولی', 'تعداد و قطر میلگردهای طولی.', 'عدد / میلی‌متر', 'وزن = تعداد × (طول + طول اضافه) × d² × 0.0061654', '۸Ø18 در ستون ۳٫۲ متری → ۵۱٫۲ m ≈ ۵۱۱٫۴ kg');
const _Help _hExtra = _Help('طول اضافه هر میلگرد', 'طول وصله، مهار یا قلاب که به طول هر میلگرد اضافه می‌شود. اگر نمی‌دانید صفر بگذارید؛ مقدار آیین‌نامه‌ای را مهندس محاسب تعیین می‌کند.', 'متر', 'طول هر میلگرد = طول عضو + این مقدار', '۰٫۶ متر وصله → هر میلگرد ۰٫۶ متر بلندتر');
const _Help _hStir = _Help('خاموت', 'قطر و فاصلهٔ خاموت‌ها.', 'میلی‌متر', 'تعداد = ⌊(طول − 2c) ÷ s⌋ + 1', 'ستون ۳٫۲ متر، s=150، c=40 → ۲۱ خاموت');
const _Help _hMesh = _Help('شبکهٔ میلگرد', 'قطر و فاصلهٔ محور تا محور میلگردها در هر دو جهت؛ تعداد لایه (۱ یا ۲).', 'میلی‌متر', 'تعداد = ⌊(بعد − 2c) ÷ s⌋ + 1', 'دال ۵×۵، Ø10@200، ۲ لایه → ۲×۲×۲۵ میلگرد ۴٫۹۲ متری');
const _Help _hSlabT = _Help('ضخامت سقف کنار تیر', 'برای کم‌کردن ارتفاع بغل قالب تیر که داخل سقف است. صفر = کسر نشود.', 'میلی‌متر', 'قالب تیر = (b + 2(h − t)) × طول', 'تیر ۳۰۰×۵۰۰ و سقف ۱۵۰ → ۱٫۰ m² در هر متر');
const _Help _hSlab = _Help('ضخامت دال', 'ضخامت بتن‌ریزی سقف.', 'میلی‌متر', 'حجم = L × W × t', '۵×۵ و ضخامت ۱۵۰ → ۳٫۷۵ m³');
const _Help _hOther = _Help('پله و سایر اجزا', 'حجم بتن و قالب را مستقیم وارد کنید؛ آرماتور به‌صورت نسبت kg در هر m³.', 'm³ / m² / kg/m³', 'آرماتور = حجم × نسبت', 'پله ۱٫۲ m³ و نسبت ۸۰ → ۹۶ kg');
const _Help _hFoot = _Help('ابعاد فونداسیون', 'طول، عرض و ارتفاع هر پی.', 'متر', 'حجم = L × W × H', '۱٫۵×۱٫۵×۰٫۵ → ۱٫۱۲۵ m³');
const _Help _hCircD = _Help('قطر ستون دایره‌ای', 'قطر مقطع.', 'میلی‌متر', 'حجم = π × D² ÷ 4 × H', 'D=500، H=3 → ۰٫۵۸۹ m³');
const _Help _hKgm = _Help('وزن هر متر', 'وزن هر متر مقطع از جدول سازنده.', 'kg/m', 'وزن = طول کل × وزن هر متر', '۴۲٫۲ kg/m × ۶۰ m = ۲۵۳۲ kg');
const _Help _hSect = _Help('ابعاد مقطع', 'ابعاد بر حسب میلی‌متر؛ وزن از فرمول سطح مقطع تئوری (چگالی ۷۸۵۰).', 'میلی‌متر', 'وزن هر متر = سطح مقطع (mm²) × 0.00785', 'قوطی ۴۰×۴۰×۲ → ۲٫۳۶ kg/m');

void _showHelp(BuildContext context, _Help h) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: kToolCard,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (_) => Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(h.title, style: const TextStyle(color: kToolGold, fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            Text(h.meaning, style: const TextStyle(color: Colors.white, height: 1.6)),
            const SizedBox(height: 8),
            Text('واحد: ${h.unit}', style: const TextStyle(color: Colors.white70)),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: _kField, borderRadius: BorderRadius.circular(10)),
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Text(h.formula, style: const TextStyle(color: _kOk, fontFamily: 'monospace')),
              ),
            ),
            const SizedBox(height: 8),
            Text('مثال: ${h.example}', style: const TextStyle(color: Colors.white70, height: 1.5)),
          ],
        ),
      ),
    ),
  );
}

// ---------------------------------------------------------------- ابزارهای فرم

class _Fields {
  final Map<String, TextEditingController> _c = <String, TextEditingController>{};

  TextEditingController of(String k, [String init = '']) =>
      _c.putIfAbsent(k, () => TextEditingController(text: init));

  double v(String k) => parseNumber(_c[k]?.text ?? '') ?? 0;

  String t(String k) => (_c[k]?.text ?? '').trim();

  /// فیلدهای غیر از کلیدهای داده‌شده را از فهرست حذف می‌کند (هنگام تغییر نوع مقطع)
  void dropExcept(Set<String> keep) => _c.removeWhere((k, _) => !keep.contains(k));

  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
  }
}

String _plain(double v) {
  if (v == 0) return '';
  var s = v.toStringAsFixed(4);
  while (s.endsWith('0')) {
    s = s.substring(0, s.length - 1);
  }
  if (s.endsWith('.')) s = s.substring(0, s.length - 1);
  return s;
}

Widget _numField(
  BuildContext ctx,
  _Fields f,
  String k,
  String label, {
  String? suffix,
  _Help? help,
  double init = 0,
  VoidCallback? onChanged,
}) {
  return TextField(
    controller: f.of(k, _plain(init)),
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    style: const TextStyle(color: Colors.white),
    onChanged: (_) => onChanged?.call(),
    decoration: toolInputDecoration(label, suffix: suffix).copyWith(
      suffixIcon: help == null
          ? null
          : IconButton(
              icon: const Icon(Icons.help_outline_rounded, color: kToolGold, size: 20),
              onPressed: () => _showHelp(ctx, help),
            ),
    ),
  );
}

Widget _textField(_Fields f, String k, String label, {String init = '', VoidCallback? onChanged}) {
  return TextField(
    controller: f.of(k, init),
    style: const TextStyle(color: Colors.white),
    onChanged: (_) => onChanged?.call(),
    decoration: toolInputDecoration(label),
  );
}

Widget _gap([double h = 10]) => SizedBox(height: h);

Widget _row2(Widget a, Widget b) => Row(
      children: <Widget>[
        Expanded(child: a),
        const SizedBox(width: 10),
        Expanded(child: b),
      ],
    );

Widget _dropdown<T>({
  required String label,
  required T value,
  required List<DropdownMenuItem<T>> items,
  required ValueChanged<T?> onChanged,
}) {
  return DropdownButtonFormField<T>(
    value: value,
    items: items,
    onChanged: onChanged,
    isExpanded: true,
    dropdownColor: kToolCard,
    style: const TextStyle(color: Colors.white),
    decoration: toolInputDecoration(label),
  );
}

Widget _card({required Widget child, Color? border, EdgeInsets? pad}) => Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: pad ?? const EdgeInsets.all(14),
      decoration: toolCardDecoration(border: border),
      child: child,
    );

Widget _title(String t, {Color color = kToolGold}) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(t, style: TextStyle(color: color, fontSize: 16, fontWeight: FontWeight.bold)),
    );

Widget _kv(String k, String v, {Color? vc}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: <Widget>[
          Expanded(child: Text(k, style: const TextStyle(color: Colors.white70))),
          Flexible(
            child: Text(v,
                textAlign: TextAlign.left,
                textDirection: TextDirection.ltr,
                style: TextStyle(color: vc ?? Colors.white, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );

class _BarItem {
  const _BarItem(this.label, this.value, this.text);
  final String label;
  final double value;
  final String text;
}

Widget _bars(List<_BarItem> items, Color color) {
  final mx = items.fold<double>(0, (a, b) => math.max(a, b.value));
  return Column(
    children: <Widget>[
      for (final it in items)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            children: <Widget>[
              SizedBox(width: 92, child: Text(it.label, style: const TextStyle(color: Colors.white70, fontSize: 12))),
              Expanded(
                child: Container(
                  height: 14,
                  decoration: BoxDecoration(color: _kField, borderRadius: BorderRadius.circular(7)),
                  alignment: Alignment.centerRight,
                  child: FractionallySizedBox(
                    widthFactor: mx <= 0 ? 0 : (it.value / mx).clamp(0.02, 1.0),
                    child: Container(decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(7))),
                  ),
                ),
              ),
              SizedBox(
                width: 78,
                child: Text(it.text,
                    textAlign: TextAlign.left,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(color: Colors.white, fontSize: 11)),
              ),
            ],
          ),
        ),
    ],
  );
}

Widget _warnBox(String text, {Color color = _kBad}) => Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(text, style: TextStyle(color: color, height: 1.5, fontSize: 12.5)),
    );

Future<String?> _askText(BuildContext context, String title, {String init = ''}) {
  final c = TextEditingController(text: init);
  return showDialog<String>(
    context: context,
    builder: (_) => Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        backgroundColor: kToolCard,
        title: Text(title, style: const TextStyle(color: kToolGold)),
        content: TextField(controller: c, autofocus: true, style: const TextStyle(color: Colors.white)),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
          TextButton(onPressed: () => Navigator.pop(context, c.text), child: const Text('تأیید')),
        ],
      ),
    ),
  );
}

Future<bool> _confirm(BuildContext context, String msg) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (_) => Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        backgroundColor: kToolCard,
        content: Text(msg, style: const TextStyle(color: Colors.white)),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('خیر')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('بله')),
        ],
      ),
    ),
  );
  return r == true;
}

// ---------------------------------------------------------------- ویرایشگر عضو فلزی

class _FD {
  const _FD(this.key, this.label, this.suffix, {this.pro = false, this.help});
  final String key;
  final String label;
  final String suffix;
  final bool pro;
  final _Help? help;
}

const Map<SteelKind, List<_FD>> _steelDims = <SteelKind, List<_FD>>{
  SteelKind.box: <_FD>[_FD('a', 'ضلع اول (a)', 'mm', help: _hSect), _FD('b', 'ضلع دوم (b)', 'mm'), _FD('t', 'ضخامت (t)', 'mm')],
  SteelKind.pipe: <_FD>[_FD('D', 'قطر خارجی (D)', 'mm', help: _hSect), _FD('t', 'ضخامت (t)', 'mm')],
  SteelKind.angle: <_FD>[_FD('a', 'بال اول (a)', 'mm', help: _hSect), _FD('b', 'بال دوم (b)', 'mm'), _FD('t', 'ضخامت (t)', 'mm')],
  SteelKind.flat: <_FD>[_FD('w', 'عرض (w)', 'mm', help: _hSect), _FD('t', 'ضخامت (t)', 'mm')],
  SteelKind.round: <_FD>[_FD('d', 'قطر (Ø)', 'mm', help: _hSect)],
  SteelKind.square: <_FD>[_FD('a', 'ضلع (a)', 'mm', help: _hSect)],
  SteelKind.custom: <_FD>[_FD('kgm', 'وزن هر متر', 'kg/m', help: _hKgm)],
  SteelKind.plate: <_FD>[_FD('t', 'ضخامت (t)', 'mm', help: _hPlate), _FD('w', 'عرض (w)', 'mm'), _FD('l', 'طول (l)', 'mm')],
  SteelKind.weld: <_FD>[_FD('a', 'اندازهٔ ساق جوش (a)', 'mm', help: _hWeld)],
};

class _SteelEditor extends StatefulWidget {
  const _SteelEditor({this.initial, required this.pro, required this.settings});
  final SteelMember? initial;
  final bool pro;
  final StructSettings settings;

  @override
  State<_SteelEditor> createState() => _SteelEditorState();
}

class _SteelEditorState extends State<_SteelEditor> {
  final _Fields f = _Fields();
  late SteelGroup group;
  late SteelKind kind;
  late String family;
  late String label;

  @override
  void initState() {
    super.initState();
    final m = widget.initial;
    group = m?.group ?? SteelGroup.column;
    kind = m?.kind ?? SteelKind.table;
    family = m?.family ?? 'IPE';
    label = m?.label ?? '200';
    if (sectionKgm(family, label) == null) label = kSectionTables[family]!.first.label;
  }

  @override
  void dispose() {
    f.dispose();
    super.dispose();
  }

  SteelMember _make() {
    final dims = <String, double>{};
    for (final d in _steelDims[kind] ?? const <_FD>[]) {
      dims[d.key] = f.v(d.key);
    }
    return SteelMember(
      id: widget.initial?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
      name: f.t('name').isEmpty ? kSteelGroupFa[group]! : f.t('name'),
      group: group,
      kind: kind,
      family: family,
      label: label,
      dims: dims,
      count: f.v('count').round(),
      lengthM: f.v('len'),
      unitKg: f.v('unitKg'),
    );
  }

  void _refresh() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final ini = widget.initial;
    final m = _make();
    final err = m.validate();
    final s = widget.settings;
    final isLin = m.isLinear;
    final fields = <Widget>[
      _textField(f, 'name', 'نام قطعه (مثلاً ستون C1)', init: ini?.name ?? '', onChanged: _refresh),
      _gap(),
      _dropdown<SteelGroup>(
        label: 'گروه',
        value: group,
        items: <DropdownMenuItem<SteelGroup>>[
          for (final g in SteelGroup.values) DropdownMenuItem<SteelGroup>(value: g, child: Text(kSteelGroupFa[g]!)),
        ],
        onChanged: (v) => setState(() {
          final oldKind = kind;
          group = v ?? group;
          // پیشنهاد نوع مناسب برای گروه‌های خاص
          if (group == SteelGroup.plate || group == SteelGroup.stiffener || group == SteelGroup.basePlate) {
            kind = SteelKind.plate;
          } else if (group == SteelGroup.bolt) {
            kind = SteelKind.bolt;
          } else if (group == SteelGroup.weld) {
            kind = SteelKind.weld;
          } else if (kind == SteelKind.plate || kind == SteelKind.bolt || kind == SteelKind.weld) {
            kind = SteelKind.table;
          }
          if (kind != oldKind) f.dropExcept(const <String>{'name', 'count', 'len'});
        }),
      ),
      _gap(),
      _dropdown<SteelKind>(
        label: 'نوع مقطع',
        value: kind,
        items: <DropdownMenuItem<SteelKind>>[
          for (final k in SteelKind.values) DropdownMenuItem<SteelKind>(value: k, child: Text(kSteelKindFa[k]!)),
        ],
        onChanged: (v) => setState(() {
          kind = v ?? kind;
          f.dropExcept(const <String>{'name', 'count', 'len'});
        }),
      ),
      _gap(),
    ];
    if (kind == SteelKind.table) {
      fields.add(_row2(
        _dropdown<String>(
          label: 'خانواده',
          value: family,
          items: <DropdownMenuItem<String>>[
            for (final k in kSectionTables.keys) DropdownMenuItem<String>(value: k, child: Text(k)),
          ],
          onChanged: (v) => setState(() {
            family = v ?? family;
            label = kSectionTables[family]!.first.label;
          }),
        ),
        _dropdown<String>(
          label: 'شماره',
          value: label,
          items: <DropdownMenuItem<String>>[
            for (final r in kSectionTables[family]!)
              DropdownMenuItem<String>(value: r.label, child: Text('${r.label}  (${r.kgm} kg/m)')),
          ],
          onChanged: (v) => setState(() => label = v ?? label),
        ),
      ));
      fields.add(_gap());
    }
    for (final d in _steelDims[kind] ?? const <_FD>[]) {
      fields.add(_numField(context, f, d.key, d.label,
          suffix: d.suffix, help: d.help, init: ini != null && ini.kind == kind ? (ini.dims[d.key] ?? 0) : 0, onChanged: _refresh));
      fields.add(_gap());
    }
    if (kind == SteelKind.bolt) {
      fields.add(_numField(context, f, 'unitKg', 'وزن هر عدد', suffix: 'kg', help: _hBolt, init: ini?.unitKg ?? 0, onChanged: _refresh));
      fields.add(_gap());
    }
    fields.add(_row2(
      _numField(context, f, 'count', 'تعداد', help: _hCount, init: (ini?.count ?? 1).toDouble(), onChanged: _refresh),
      kind == SteelKind.plate || kind == SteelKind.bolt
          ? const SizedBox.shrink()
          : _numField(context, f, 'len', kind == SteelKind.weld ? 'طول هر جوش' : 'طول هر قطعه',
              suffix: 'm', help: _hLen, init: ini?.lengthM ?? 0, onChanged: _refresh),
    ));
    final live = <Widget>[];
    if (err != null) {
      live.add(_warnBox(err));
    } else {
      final d = s.dec;
      if (isLin) {
        live.add(_kv('وزن هر متر', '${fmtNum(m.kgPerM() ?? 0, 3)} kg/m'));
        live.add(_kv('طول کل', '${fmtNum(m.totalLengthM, d)} m'));
      }
      live.add(_kv('وزن کل', '${fmtNum(m.netKg, d)} kg = ${fmtNum(m.netKg / 1000, d + 1)} t', vc: _kOk));
    }
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: DraggableScrollableSheet(
          initialChildSize: 0.92,
          maxChildSize: 0.95,
          expand: false,
          builder: (_, sc) => Container(
            decoration: const BoxDecoration(
              color: kToolBg,
              borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
            ),
            child: ListView(
              controller: sc,
              padding: const EdgeInsets.all(16),
              children: <Widget>[
                _title(ini == null ? 'افزودن قطعهٔ فلزی' : 'ویرایش قطعهٔ فلزی', color: _kSteel),
                ...fields,
                _gap(14),
                _card(child: Column(children: live), border: _kSteel),
                Row(
                  children: <Widget>[
                    Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف'))),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: err != null ? null : () => Navigator.pop(context, _make()),
                        child: const Text('ثبت'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- ویرایشگر عضو بتنی

const Map<ConcKind, List<_FD>> _concDefs = <ConcKind, List<_FD>>{
  ConcKind.footing: <_FD>[
    _FD('L', 'طول (L)', 'm', help: _hFoot),
    _FD('W', 'عرض (W)', 'm'),
    _FD('H', 'ارتفاع / ضخامت (H)', 'm'),
    _FD('mDia', 'قطر میلگرد شبکه', 'mm', help: _hMesh),
    _FD('mSp', 'فاصلهٔ میلگردها', 'mm'),
    _FD('mLayers', 'تعداد لایه (۱ یا ۲)', '', pro: true),
    _FD('mExtra', 'طول اضافه هر میلگرد', 'm', pro: true, help: _hExtra),
  ],
  ConcKind.column: <_FD>[
    _FD('b', 'عرض مقطع (b)', 'mm', help: _hSecDim),
    _FD('h', 'طول مقطع (h)', 'mm'),
    _FD('H', 'ارتفاع ستون', 'm'),
    _FD('nBar', 'تعداد میلگرد طولی', '', help: _hLong),
    _FD('dBar', 'قطر میلگرد طولی', 'mm'),
    _FD('extra', 'طول اضافه هر میلگرد', 'm', pro: true, help: _hExtra),
    _FD('dTie', 'قطر خاموت', 'mm', help: _hStir),
    _FD('spTie', 'فاصلهٔ خاموت', 'mm'),
  ],
  ConcKind.circColumn: <_FD>[
    _FD('D', 'قطر ستون (D)', 'mm', help: _hCircD),
    _FD('H', 'ارتفاع ستون', 'm'),
    _FD('nBar', 'تعداد میلگرد طولی', '', help: _hLong),
    _FD('dBar', 'قطر میلگرد طولی', 'mm'),
    _FD('extra', 'طول اضافه هر میلگرد', 'm', pro: true, help: _hExtra),
    _FD('dTie', 'قطر دورپیچ / خاموت', 'mm', help: _hStir),
    _FD('spTie', 'فاصله (گام)', 'mm'),
  ],
  ConcKind.beam: <_FD>[
    _FD('b', 'عرض تیر (b)', 'mm', help: _hSecDim),
    _FD('h', 'ارتفاع تیر (h)', 'mm'),
    _FD('L', 'طول تیر', 'm'),
    _FD('slabT', 'ضخامت سقف کنار تیر', 'mm', pro: true, help: _hSlabT),
    _FD('nTop', 'تعداد میلگرد بالا', '', help: _hLong),
    _FD('dTop', 'قطر میلگرد بالا', 'mm'),
    _FD('nBot', 'تعداد میلگرد پایین', ''),
    _FD('dBot', 'قطر میلگرد پایین', 'mm'),
    _FD('extra', 'طول اضافه هر میلگرد', 'm', pro: true, help: _hExtra),
    _FD('dStir', 'قطر خاموت', 'mm', help: _hStir),
    _FD('spStir', 'فاصلهٔ خاموت', 'mm'),
  ],
  ConcKind.slab: <_FD>[
    _FD('L', 'طول (L)', 'm', help: _hSlab),
    _FD('W', 'عرض (W)', 'm'),
    _FD('t', 'ضخامت (t)', 'mm'),
    _FD('mDia', 'قطر میلگرد شبکه', 'mm', help: _hMesh),
    _FD('mSp', 'فاصلهٔ میلگردها', 'mm'),
    _FD('mLayers', 'تعداد لایه (۱ یا ۲)', '', pro: true),
    _FD('mExtra', 'طول اضافه هر میلگرد', 'm', pro: true, help: _hExtra),
  ],
  ConcKind.other: <_FD>[
    _FD('V', 'حجم بتن هر عدد', 'm³', help: _hOther),
    _FD('form', 'قالب‌بندی هر عدد', 'm²'),
    _FD('rebarPerM3', 'آرماتور به‌ازای هر m³', 'kg/m³'),
  ],
};

class _ConcEditor extends StatefulWidget {
  const _ConcEditor({this.initial, required this.pro, required this.settings});
  final ConcElement? initial;
  final bool pro;
  final StructSettings settings;

  @override
  State<_ConcEditor> createState() => _ConcEditorState();
}

class _ConcEditorState extends State<_ConcEditor> {
  final _Fields f = _Fields();
  late ConcKind kind;

  @override
  void initState() {
    super.initState();
    kind = widget.initial?.kind ?? ConcKind.footing;
  }

  @override
  void dispose() {
    f.dispose();
    super.dispose();
  }

  ConcElement _make() {
    final p = <String, double>{};
    final ini = widget.initial;
    for (final d in _concDefs[kind]!) {
      if (d.pro && !widget.pro) {
        // فیلد حرفه‌ای که در حالت ساده دیده نمی‌شود: مقدار قبلی حفظ می‌شود
        p[d.key] = ini != null && ini.kind == kind ? (ini.p[d.key] ?? 0) : 0;
      } else {
        p[d.key] = f.v(d.key);
      }
    }
    return ConcElement(
      id: widget.initial?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
      name: f.t('name').isEmpty ? kConcKindFa[kind]! : f.t('name'),
      kind: kind,
      p: p,
      count: f.v('count').round(),
    );
  }

  void _refresh() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final ini = widget.initial;
    final s = widget.settings;
    final e = _make();
    final err = e.validate(s);
    final fields = <Widget>[
      _textField(f, 'name', 'نام عضو (مثلاً پی F1)', init: ini?.name ?? '', onChanged: _refresh),
      _gap(),
      _dropdown<ConcKind>(
        label: 'نوع عضو',
        value: kind,
        items: <DropdownMenuItem<ConcKind>>[
          for (final k in ConcKind.values) DropdownMenuItem<ConcKind>(value: k, child: Text(kConcKindFa[k]!)),
        ],
        onChanged: (v) => setState(() {
          kind = v ?? kind;
          f.dropExcept(const <String>{'name', 'count'});
        }),
      ),
      _gap(),
      _numField(context, f, 'count', 'تعداد (یا تعداد طبقات برای سقف)',
          help: _hCount, init: (ini?.count ?? 1).toDouble(), onChanged: _refresh),
      _gap(),
    ];
    for (final d in _concDefs[kind]!) {
      if (d.pro && !widget.pro) continue;
      final init = ini != null && ini.kind == kind ? (ini.p[d.key] ?? 0) : 0.0;
      fields.add(_numField(context, f, d.key, d.label,
          suffix: d.suffix.isEmpty ? null : d.suffix, help: d.help, init: init, onChanged: _refresh));
      fields.add(_gap());
    }
    final live = <Widget>[];
    if (err != null) {
      live.add(_warnBox(err));
    } else {
      final r = computeElement(e, s);
      final d = s.dec;
      live.add(_kv('حجم هر عدد', '${fmtNum(r.volEach, d + 2)} m³'));
      live.add(_kv('حجم کل بتن', '${fmtNum(r.volTotal, d + 2)} m³', vc: _kOk));
      live.add(_kv('قالب‌بندی', '${fmtNum(r.formTotal, d)} m²'));
      live.add(_kv('آرماتور', '${fmtNum(r.rebarKg, d)} kg'));
    }
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: DraggableScrollableSheet(
          initialChildSize: 0.92,
          maxChildSize: 0.95,
          expand: false,
          builder: (_, sc) => Container(
            decoration: const BoxDecoration(
              color: kToolBg,
              borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
            ),
            child: ListView(
              controller: sc,
              padding: const EdgeInsets.all(16),
              children: <Widget>[
                _title(ini == null ? 'افزودن عضو بتنی' : 'ویرایش عضو بتنی', color: _kConc),
                ...fields,
                _gap(4),
                _card(child: Column(children: live), border: _kConc),
                Row(
                  children: <Widget>[
                    Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف'))),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: err != null ? null : () => Navigator.pop(context, _make()),
                        child: const Text('ثبت'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- رسم سه‌بعدی با کد

class _IsoPainter extends CustomPainter {
  const _IsoPainter(this.steel);
  final bool steel;

  static const double _c30 = 0.8660254;
  static const double _s30 = 0.5;

  @override
  void paint(Canvas canvas, Size size) {
    // پس‌زمینهٔ شبکه‌دار
    final bg = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[Color(0xff06101f), Color(0xff14385e)],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, bg);
    final grid = Paint()
      ..color = const Color(0x2250a0ff)
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 24) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (double y = 0; y < size.height; y += 24) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    final nx = steel ? 3 : 3;
    final ny = steel ? 2 : 3;
    final sp = steel ? 2.4 : 2.6;
    final zMax = steel ? 4.6 : 4.4;
    final hUnits = (nx + ny) * sp * _s30 + zMax + 1.2;
    final k = size.height * 0.9 / hUnits;
    final ox = size.width / 2 - (nx * sp - ny * sp) / 2 * _c30 * k;
    final oy = size.height * 0.05 + (zMax + 0.4) * k;

    Offset pt(double x, double y, double z) =>
        Offset(ox + (x - y) * _c30 * k, oy + (x + y) * _s30 * k - z * k);

    final ops = <_Op>[];

    void box(double x, double y, double z, double dx, double dy, double dz, Color col, Color edge) {
      Color sh(double f) => Color.fromARGB(
            255,
            (col.r * 255 * f).clamp(0, 255).toInt(),
            (col.g * 255 * f).clamp(0, 255).toInt(),
            (col.b * 255 * f).clamp(0, 255).toInt(),
          );
      final x2 = x + dx, y2 = y + dy, z2 = z + dz;
      void face(List<Offset> p, Color c) {
        final path = Path()..addPolygon(p, true);
        canvas.drawPath(path, Paint()..color = c);
        canvas.drawPath(
          path,
          Paint()
            ..color = edge
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.8,
        );
      }

      face(<Offset>[pt(x, y2, z), pt(x2, y2, z), pt(x2, y2, z2), pt(x, y2, z2)], sh(0.62));
      face(<Offset>[pt(x2, y, z), pt(x2, y2, z), pt(x2, y2, z2), pt(x2, y, z2)], sh(0.82));
      face(<Offset>[pt(x, y, z2), pt(x2, y, z2), pt(x2, y2, z2), pt(x, y2, z2)], sh(1.12));
    }

    void line(double ax, double ay, double az, double bx, double by, double bz, Color c, double w) {
      canvas.drawLine(
        pt(ax, ay, az),
        pt(bx, by, bz),
        Paint()
          ..color = c
          ..strokeWidth = w
          ..strokeCap = StrokeCap.round,
      );
    }

    // زمین
    final ground = Path()
      ..addPolygon(<Offset>[
        pt(-1.2, -1.2, 0),
        pt(nx * sp + 1.2, -1.2, 0),
        pt(nx * sp + 1.2, ny * sp + 1.2, 0),
        pt(-1.2, ny * sp + 1.2, 0),
      ], true);
    canvas.drawPath(ground, Paint()..color = const Color(0xdd0a1e3a));
    canvas.drawPath(
      ground,
      Paint()
        ..color = const Color(0x8850a8ff)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    if (steel) {
      const t = 0.24;
      const hz = 2.2;
      const col = Color(0xff9bb4d2);
      const beam = Color(0xff7d9cc4);
      const edge = Color(0xff1b2b48);
      for (var i = 0; i <= nx; i++) {
        for (var j = 0; j <= ny; j++) {
          final x = i * sp, y = j * sp;
          ops.add(_Op(x + y, 0, () => box(x - 0.2, y - 0.2, 0, t + 0.4, t + 0.4, 0.07, const Color(0xffd0d4dc), edge)));
          for (var lv = 0; lv < 2; lv++) {
            ops.add(_Op(x + y + 0.3, lv * hz + 0.1, () => box(x, y, 0.07 + lv * hz, t, t, hz, col, edge)));
          }
        }
      }
      for (var lv = 1; lv <= 2; lv++) {
        final z = lv * hz + 0.07 - 0.26;
        for (var j = 0; j <= ny; j++) {
          for (var i = 0; i < nx; i++) {
            ops.add(_Op(i * sp + sp + j * sp + 0.2, z + 0.5, () => box(i * sp + t, j * sp - 0.07, z, sp - t, 0.14, 0.26, beam, edge)));
          }
        }
        for (var i = 0; i <= nx; i++) {
          for (var j = 0; j < ny; j++) {
            ops.add(_Op(i * sp + j * sp + sp + 0.2, z + 0.5, () => box(i * sp - 0.07, j * sp + t, z, 0.14, sp - t, 0.26, beam, edge)));
          }
        }
      }
      // بادبند ضربدری روی دهانهٔ جلو
      const brace = Color(0xffffb020);
      for (var i = 1; i < nx; i++) {
        for (var lv = 0; lv < 2; lv++) {
          final z0 = 0.07 + lv * hz, z1 = z0 + hz - 0.26;
          ops.add(_Op(i * sp + sp + ny * sp + 2, z0 + 1, () {
            line(i * sp + t, ny * sp + t / 2, z0, (i + 1) * sp, ny * sp + t / 2, z1, brace, 2.4);
            line((i + 1) * sp, ny * sp + t / 2, z0, i * sp + t, ny * sp + t / 2, z1, brace, 2.4);
          }));
        }
      }
    } else {
      const t = 0.36;
      const fh = 0.3;
      const colH = 2.6;
      const conc = Color(0xffa3a5a6);
      const concD = Color(0xff868a8d);
      const edge = Color(0xff2a3140);
      const rebar = Color(0xffffa028);
      final zTop = fh + 0.22 + colH;
      for (var i = 0; i <= nx; i++) {
        for (var j = 0; j <= ny; j++) {
          final x = i * sp, y = j * sp;
          ops.add(_Op(x + y + 1, 0, () {
            box(x - 0.6, y - 0.6, 0, 1.2 + t, 1.2 + t, fh, conc, edge);
            box(x - 0.3, y - 0.3, fh, 0.6 + t, 0.6 + t, 0.22, conc, edge);
          }));
          ops.add(_Op(x + y + 0.8, 0.6, () {
            box(x, y, fh + 0.22, t, t, colH, conc, edge);
            for (final o in <List<double>>[
              <double>[0.05, 0.05],
              <double>[t - 0.05, 0.05],
              <double>[0.05, t - 0.05],
              <double>[t - 0.05, t - 0.05],
            ]) {
              line(x + o[0], y + o[1], zTop - 0.2, x + o[0], y + o[1], zTop + 0.5, rebar, 2.2);
            }
          }));
        }
      }
      for (var j = 0; j <= ny; j++) {
        for (var i = 0; i < nx; i++) {
          ops.add(_Op(i * sp + sp + j * sp + 0.5, zTop, () => box(i * sp + t, j * sp + t / 2 - 0.15, zTop - 0.5, sp - t, 0.3, 0.5, concD, edge)));
        }
      }
      for (var i = 0; i <= nx; i++) {
        for (var j = 0; j < ny; j++) {
          ops.add(_Op(i * sp + j * sp + sp + 0.5, zTop, () => box(i * sp + t / 2 - 0.15, j * sp + t, zTop - 0.5, 0.3, sp - t, 0.5, concD, edge)));
        }
      }
      // دال بالا با برش و شبکهٔ میلگرد
      ops.add(_Op(999, 999, () {
        final x1 = nx * sp + t, y1 = ny * sp + t;
        const zs = 4.0;
        box(0, 0, zs, x1, y1 / 2, 0.26, conc, edge);
        box(0, y1 / 2, zs, x1 / 2, y1 / 2, 0.26, conc, edge);
        const n = 12;
        for (var m = 0; m <= n; m++) {
          final xx = x1 / 2 + m * (x1 / 2) / n;
          final yy = y1 / 2 + m * (y1 / 2) / n;
          line(xx, y1 / 2, zs + 0.2, xx, y1, zs + 0.2, rebar, 1.2);
          line(x1 / 2, yy, zs + 0.2, x1, yy, zs + 0.2, rebar, 1.2);
        }
      }));
    }

    ops.sort((a, b) {
      final c = a.key.compareTo(b.key);
      return c != 0 ? c : a.z.compareTo(b.z);
    });
    for (final o in ops) {
      o.draw();
    }

    // گوشه‌نمای مهندسی
    final cp = Paint()
      ..color = const Color(0xffffb020)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    const mg = 10.0, l = 18.0;
    canvas.drawPath(Path()..moveTo(mg, mg + l)..lineTo(mg, mg)..lineTo(mg + l, mg), cp);
    canvas.drawPath(Path()..moveTo(size.width - mg - l, size.height - mg)..lineTo(size.width - mg, size.height - mg)..lineTo(size.width - mg, size.height - mg - l), cp);
  }

  @override
  bool shouldRepaint(covariant _IsoPainter old) => old.steel != steel;
}

class _Op {
  _Op(this.key, this.z, this.draw);
  final double key;
  final double z;
  final VoidCallback draw;
}

// ---------------------------------------------------------------- صفحهٔ اصلی

class StructureEstimatorScreen extends StatefulWidget {
  const StructureEstimatorScreen({super.key});

  @override
  State<StructureEstimatorScreen> createState() => _StructureEstimatorScreenState();
}

class _StructureEstimatorScreenState extends State<StructureEstimatorScreen> {
  final _Store store = _Store();

  @override
  void initState() {
    super.initState();
    store.load();
  }

  @override
  void dispose() {
    store.dispose();
    super.dispose();
  }

  void _go(Widget page) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page)).then((_) => store.changed());
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        if (!store.loaded) {
          return const ToolScaffold(title: 'بررسی سازه فلزی و بتنی', body: Center(child: CircularProgressIndicator()));
        }
        final p = store.cur;
        final st = summarizeSteel(p.steel, p.settings);
        final cn = summarizeConcrete(p.concrete, p.settings);
        final d = p.settings.dec;
        return ToolScaffold(
          title: 'بررسی سازه فلزی و بتنی',
          actions: <Widget>[
            IconButton(
              tooltip: 'آموزش',
              icon: const Icon(Icons.school_outlined),
              onPressed: () => _go(const _GuidePage()),
            ),
            IconButton(
              tooltip: 'تنظیمات',
              icon: const Icon(Icons.settings_outlined),
              onPressed: () => _go(_SettingsPage(store: store)),
            ),
          ],
          body: ListView(
            padding: const EdgeInsets.all(14),
            children: <Widget>[
              _warnBox(
                'این بخش فقط «برآورد مقادیر مصالح» است، نه طراحی و تأیید ایمنی سازه. '
                'گزارش‌ها باید توسط مهندس محاسب دارای صلاحیت بررسی شود.',
                color: kToolGold,
              ),
              _card(
                child: Row(
                  children: <Widget>[
                    const Icon(Icons.folder_open_rounded, color: kToolGold),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(p.name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    ),
                    TextButton(onPressed: () => _go(_ProjectsPage(store: store)), child: const Text('پروژه‌ها')),
                  ],
                ),
              ),
              _entryCard(
                title: 'بررسی و برآورد سازه فلزی',
                color: _kSteel,
                steel: true,
                lines: <String>[
                  'وزن خالص: ${fmtNum(st.netTon, d + 1)} تن',
                  'وزن سفارش: ${fmtNum(st.orderTon, d + 1)} تن',
                  'قطعات: ${st.pieces}',
                ],
                onTap: () => _go(_SteelPage(store: store)),
              ),
              _entryCard(
                title: 'بررسی و برآورد سازه بتنی',
                color: _kConc,
                steel: false,
                lines: <String>[
                  'بتن: ${fmtNum(cn.volume, d)} متر مکعب',
                  'میلگرد: ${fmtNum(cn.rebarTon, d + 2)} تن',
                  'قالب: ${fmtNum(cn.formwork, d)} متر مربع',
                ],
                onTap: () => _go(_ConcretePage(store: store)),
              ),
              _card(
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => _go(_StagesPage(store: store)),
                        icon: const Icon(Icons.receipt_long_rounded),
                        label: Text('پروندهٔ محاسبات (${p.stages.length})'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      children: <Widget>[
                        const Text('حالت حرفه‌ای', style: TextStyle(color: Colors.white70, fontSize: 11)),
                        Switch(
                          value: store.pro,
                          onChanged: (v) {
                            store.pro = v;
                            store.changed();
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _entryCard({
    required String title,
    required Color color,
    required bool steel,
    required List<String> lines,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        decoration: toolCardDecoration(border: color),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              height: 190,
              width: double.infinity,
              child: CustomPaint(painter: _IsoPainter(steel)),
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Icon(steel ? Icons.view_in_ar_rounded : Icons.foundation_rounded, color: color),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(title, style: TextStyle(color: color, fontSize: 17, fontWeight: FontWeight.bold)),
                      ),
                      Icon(Icons.chevron_left_rounded, color: color),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 14,
                    runSpacing: 4,
                    children: <Widget>[
                      for (final l in lines) Text(l, style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- گزارش و اشتراک‌گذاری

class _ReportPage extends StatefulWidget {
  const _ReportPage({required this.title, required this.text});
  final String title;
  final String text;

  @override
  State<_ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<_ReportPage> {
  bool _busy = false;

  String get title => widget.title;
  String get text => widget.text;

  Future<void> _open(BuildContext ctx, String url) async {
    try {
      final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      if (!ok && ctx.mounted) showToolSnack(ctx, 'برنامهٔ موردنظر روی دستگاه پیدا نشد');
    } catch (_) {
      if (ctx.mounted) showToolSnack(ctx, 'برنامهٔ موردنظر روی دستگاه پیدا نشد');
    }
  }

  Future<void> _shareFile(BuildContext ctx) async {
    try {
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/cyrus_structure_report.txt');
      await f.writeAsString(text);
      await Share.shareXFiles(<XFile>[XFile(f.path)], text: title);
    } catch (_) {
      if (ctx.mounted) showToolSnack(ctx, 'ارسال فایل انجام نشد');
    }
  }

  Future<void> _sharePdf(BuildContext ctx) async {
    if (_busy) return;
    setState(() => _busy = true);
    showToolSnack(ctx, 'در حال ساخت PDF…');
    try {
      final bytes = await _ReportPdf(title, text, _stamp()).build();
      final dir = await getApplicationDocumentsDirectory();
      final folder = Directory('${dir.path}/cyrus_reports');
      if (!await folder.exists()) await folder.create(recursive: true);
      final f = File('${folder.path}/cyrus_report_${DateTime.now().millisecondsSinceEpoch}.pdf');
      await f.writeAsBytes(bytes, flush: true);
      await Share.shareXFiles(
        <XFile>[XFile(f.path, mimeType: 'application/pdf')],
        text: title,
      );
    } catch (_) {
      if (ctx.mounted) showToolSnack(ctx, 'ساخت یا ارسال PDF انجام نشد');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final short = text.length > 3500 ? '${text.substring(0, 3500)}…' : text;
    return ToolScaffold(
      title: title,
      body: Column(
        children: <Widget>[
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(14),
              child: _card(
                child: SelectableText(text, style: const TextStyle(color: Colors.white, height: 1.7, fontSize: 13)),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
            child: SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: kToolGold,
                  foregroundColor: const Color(0xff16242c),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                onPressed: _busy ? null : () => _sharePdf(context),
                icon: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xff16242c)),
                      )
                    : const Icon(Icons.picture_as_pdf_rounded),
                label: const Text('دریافت PDF (ذخیره / واتساپ / تلگرام)', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              alignment: WrapAlignment.center,
              children: <Widget>[
                ActionChip(
                  avatar: const Icon(Icons.copy_rounded, size: 18),
                  label: const Text('کپی خلاصه'),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: text));
                    showToolSnack(context, 'گزارش کپی شد');
                  },
                ),
                ActionChip(
                  avatar: const Icon(Icons.share_rounded, size: 18),
                  label: const Text('اشتراک متن'),
                  onPressed: () => Share.share(text),
                ),
                ActionChip(
                  avatar: const Icon(Icons.chat_rounded, size: 18),
                  label: const Text('واتساپ'),
                  onPressed: () => _open(context, 'https://wa.me/?text=${Uri.encodeComponent(short)}'),
                ),
                ActionChip(
                  avatar: const Icon(Icons.send_rounded, size: 18),
                  label: const Text('تلگرام'),
                  onPressed: () => _open(context, 'https://t.me/share/url?url=%20&text=${Uri.encodeComponent(short)}'),
                ),
                ActionChip(
                  avatar: const Icon(Icons.save_alt_rounded, size: 18),
                  label: const Text('فایل متنی'),
                  onPressed: () => _shareFile(context),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- ساخت PDF (A4، فارسی، راست‌به‌چپ)
//
// متن با موتور متن خود فلاتر چیده می‌شود (حروف فارسی درست به هم می‌چسبند)،
// هر صفحه به تصویر تبدیل می‌شود و در یک فایل PDF استاندارد قرار می‌گیرد.
// هیچ بستهٔ جدیدی لازم نیست.

class _PdfBlock {
  _PdfBlock(this.h, this.draw, {this.keepWithNext = false});
  final double h;
  final void Function(Canvas c, double y) draw;
  final bool keepWithNext;
}

class _Chip {
  _Chip(this.tp, this.dxRight, this.dy, this.w, this.h);
  final TextPainter tp;
  final double dxRight;
  final double dy;
  final double w;
  final double h;
}

class _ReportPdf {
  _ReportPdf(this.title, this.text, this.stamp);
  final String title;
  final String text;
  final String stamp;

  static const double pw = 1240;
  static const double ph = 1754;
  static const double pm = 64;
  static const double cw = pw - 2 * pm;
  static const double firstTop = 400;
  static const double nextTop = 190;
  static const double bottomLimit = ph - 120;

  static const Color ink = Color(0xff10202c);
  static const Color muted = Color(0xff62717d);
  static const Color navy = Color(0xff0b2230);
  static const Color navy2 = Color(0xff173747);
  static const Color gold = Color(0xffe0ac2c);
  static const Color paper = Color(0xfffbfaf6);
  static const Color hair = Color(0xffe3e0d6);

  Color get accent {
    if (title.contains('فلزی')) return const Color(0xff2f7fd1);
    if (title.contains('بتنی')) return const Color(0xffe07a2f);
    return const Color(0xffc9961a);
  }

  TextPainter _tp(String t, double size, Color c,
      {bool bold = false, double? w, double? maxW, TextAlign align = TextAlign.start, double h = 1.55}) {
    final tp = TextPainter(
      text: TextSpan(
        text: t,
        style: TextStyle(color: c, fontSize: size, fontWeight: bold ? FontWeight.w700 : FontWeight.w400, height: h),
      ),
      textDirection: TextDirection.rtl,
      textAlign: align,
    );
    if (w != null) {
      tp.layout(minWidth: w, maxWidth: w);
    } else {
      tp.layout(maxWidth: maxW ?? double.infinity);
    }
    return tp;
  }

  void _rrect(Canvas c, Rect r, double rad, {Color? fill, Color? stroke, double sw = 2}) {
    final rr = RRect.fromRectAndRadius(r, Radius.circular(rad));
    if (fill != null) c.drawRRect(rr, Paint()..color = fill);
    if (stroke != null) {
      c.drawRRect(rr, Paint()..color = stroke..style = PaintingStyle.stroke..strokeWidth = sw);
    }
  }

  // ------------------------------------------------ بلوک‌ها

  List<_PdfBlock> _blocks() {
    final lines = text.split('\n');
    final blocks = <_PdfBlock>[];
    var i = 1;
    final info = <List<String>>[];
    while (i < lines.length && lines[i].trim().isNotEmpty) {
      for (final part in lines[i].split(' | ')) {
        final k = part.indexOf(':');
        if (k > 0) {
          info.add(<String>[part.substring(0, k).trim(), part.substring(k + 1).trim()]);
        } else {
          info.add(<String>['', part.trim()]);
        }
      }
      i++;
    }
    if (info.isNotEmpty) blocks.add(_infoBlock(info));

    for (; i < lines.length; i++) {
      final raw = lines[i].replaceAll('\r', '');
      final l = raw.trimRight();
      final t = l.trim();
      if (t.isEmpty) {
        blocks.add(_PdfBlock(16, (c, y) {}));
      } else if (t.startsWith('— ') && t.endsWith(' —')) {
        blocks.add(_heading(t.substring(2, t.length - 2)));
      } else if (t.contains('⚠')) {
        blocks.add(_warning(t.replaceAll('• ', '').replaceAll('⚠', 'تذکر:')));
      } else if (t.startsWith('ردیف‌های ناقص') || t.startsWith('قیمت‌ها در تنظیمات') || t.startsWith('طرح اختلاط تعریف نشده')) {
        blocks.add(_warning(t));
      } else if (t.startsWith('•')) {
        final parts = t.substring(1).trim().split(' | ');
        blocks.add(_rowCard(parts.first, parts.skip(1).toList()));
      } else if (raw.startsWith(' ')) {
        blocks.add(_plain(t, 24, muted, indent: 40));
      } else if (t.contains(' | ')) {
        final parts = t.split(' | ');
        blocks.add(_rowCard(parts.first, parts.skip(1).toList()));
      } else if (t.contains(': ')) {
        final k = t.indexOf(': ');
        blocks.add(_kv(t.substring(0, k), t.substring(k + 2)));
      } else if (RegExp(r'^\d+\)').hasMatch(t)) {
        blocks.add(_plain(t, 28, ink, bold: true, top: 10));
      } else {
        blocks.add(_plain(t, 25, muted, center: true, top: 8));
      }
    }
    return blocks;
  }

  _PdfBlock _infoBlock(List<List<String>> info) {
    const gap = 16.0;
    const cellW = (cw - gap) / 2;
    final rows = <List<List<TextPainter>>>[];
    final rowH = <double>[];
    for (var k = 0; k < info.length; k += 2) {
      final cells = <List<TextPainter>>[];
      var mh = 0.0;
      for (var j = k; j < math.min(k + 2, info.length); j++) {
        final lab = _tp(info[j][0], 20, muted, w: cellW - 36);
        final val = _tp(info[j][1], 25, ink, bold: true, w: cellW - 36);
        cells.add(<TextPainter>[lab, val]);
        final h = (info[j][0].isEmpty ? 0 : lab.height) + val.height + 26;
        if (h > mh) mh = h;
      }
      rows.add(cells);
      rowH.add(mh);
    }
    final total = rowH.fold<double>(0, (a, b) => a + b) + gap * (rows.length - 1) + 24;
    return _PdfBlock(total, (c, y) {
      var yy = y;
      for (var r = 0; r < rows.length; r++) {
        for (var q = 0; q < rows[r].length; q++) {
          final left = q == 0 ? pm + cellW + gap : pm;
          final rect = Rect.fromLTWH(left, yy, cellW, rowH[r]);
          _rrect(c, rect, 16, fill: Colors.white, stroke: hair);
          _rrect(c, Rect.fromLTWH(left + cellW - 8, yy + 14, 5, rowH[r] - 28), 3, fill: accent);
          var ty = yy + 13;
          final lab = rows[r][q][0];
          final val = rows[r][q][1];
          if (info[r * 2 + q][0].isNotEmpty) {
            lab.paint(c, Offset(left + 12, ty));
            ty += lab.height;
          }
          val.paint(c, Offset(left + 12, ty));
        }
        yy += rowH[r] + gap;
      }
    });
  }

  _PdfBlock _heading(String t) {
    final tp = _tp(t, 33, ink, bold: true, maxW: cw - 60);
    return _PdfBlock(100, (c, y) {
      final top = y + 34;
      _rrect(c, Rect.fromLTWH(pm + cw - 12, top, 12, 46), 6, fill: accent);
      tp.paint(c, Offset(pm + cw - 28 - tp.width, top + (46 - tp.height) / 2));
      c.drawLine(Offset(pm, top + 56), Offset(pm + cw, top + 56), Paint()..color = hair..strokeWidth = 3);
    }, keepWithNext: true);
  }

  _PdfBlock _warning(String t) {
    final tp = _tp(t, 23, const Color(0xff5a4300), w: cw - 56, h: 1.6);
    final h = tp.height + 36;
    return _PdfBlock(h + 16, (c, y) {
      final r = Rect.fromLTWH(pm, y + 4, cw, h);
      _rrect(c, r, 16, fill: const Color(0xfffff4d6), stroke: const Color(0xffe8c15a));
      _rrect(c, Rect.fromLTWH(pm + cw - 8, y + 18, 5, h - 28), 3, fill: const Color(0xffe0a020));
      tp.paint(c, Offset(pm + 22, y + 22));
    });
  }

  _PdfBlock _plain(String t, double size, Color col,
      {bool bold = false, bool center = false, double indent = 0, double top = 4}) {
    final tp = _tp(t, size, col, bold: bold, w: cw - indent, align: center ? TextAlign.center : TextAlign.start);
    return _PdfBlock(tp.height + top + 6, (c, y) {
      tp.paint(c, Offset(pm, y + top));
    });
  }

  _PdfBlock _kv(String label, String value) {
    final big = label.startsWith('جمع کل');
    final lt = _tp(label, big ? 31 : 25, big ? gold : muted, bold: big, maxW: cw * 0.52);
    final vt = _tp(value, big ? 36 : 26, big ? Colors.white : ink, bold: true, maxW: cw * 0.44);
    final h = math.max(lt.height, vt.height) + (big ? 44 : 26);
    return _PdfBlock(h + (big ? 18 : 0), (c, y) {
      if (big) {
        final r = Rect.fromLTWH(pm, y + 8, cw, h);
        _rrect(c, r, 20, fill: navy);
        _rrect(c, Rect.fromLTWH(pm + cw - 10, y + 8, 10, h), 5, fill: gold);
        lt.paint(c, Offset(pm + cw - 34 - lt.width, y + 8 + (h - lt.height) / 2));
        vt.paint(c, Offset(pm + 30, y + 8 + (h - vt.height) / 2));
      } else {
        lt.paint(c, Offset(pm + cw - lt.width, y + (h - lt.height) / 2));
        vt.paint(c, Offset(pm, y + (h - vt.height) / 2));
        c.drawLine(Offset(pm, y + h), Offset(pm + cw, y + h), Paint()..color = hair..strokeWidth = 2);
      }
    });
  }

  _PdfBlock _rowCard(String title, List<String> chips) {
    const pad = 24.0;
    const innerW = cw - 2 * pad - 12;
    final tt = _tp(title, 27, ink, bold: true, w: innerW);
    final list = <_Chip>[];
    var x = 0.0;
    var row = 0;
    double chipH = 0;
    for (final ch in chips) {
      final tp = _tp(ch, 21, ink, maxW: innerW - 30);
      final w = tp.width + 30;
      chipH = tp.height + 14;
      if (x > 0 && x + w > innerW) {
        x = 0;
        row++;
      }
      list.add(_Chip(tp, x, row * (chipH + 12).toDouble(), w, chipH));
      x += w + 12;
    }
    final chipsH = list.isEmpty ? 0.0 : (row + 1) * chipH + row * 12;
    final h = pad + tt.height + (list.isEmpty ? 0 : 14 + chipsH) + pad - 4;
    return _PdfBlock(h + 16, (c, y) {
      final r = Rect.fromLTWH(pm, y + 4, cw, h);
      _rrect(c, r, 18, fill: Colors.white, stroke: hair);
      _rrect(c, Rect.fromLTWH(pm + cw - 9, y + 18, 5, h - 28), 3, fill: accent);
      tt.paint(c, Offset(pm + pad, y + 4 + pad - 4));
      final base = y + 4 + pad - 4 + tt.height + 14;
      for (final ch in list) {
        final left = pm + cw - pad - 12 - ch.dxRight - ch.w;
        final rr = Rect.fromLTWH(left, base + ch.dy, ch.w, ch.h);
        _rrect(c, rr, ch.h / 2, fill: accent.withValues(alpha: 0.10));
        ch.tp.paint(c, Offset(left + 15, base + ch.dy + 7));
      }
    });
  }

  // ------------------------------------------------ قاب صفحه

  void _frame(Canvas c, int index, int total) {
    c.drawRect(const Rect.fromLTWH(0, 0, pw, ph), Paint()..color = paper);
    final first = index == 0;
    final band = first ? 330.0 : 150.0;
    final shader = const LinearGradient(
      begin: Alignment.topRight,
      end: Alignment.bottomLeft,
      colors: <Color>[navy, navy2],
    ).createShader(Rect.fromLTWH(0, 0, pw, band));
    c.drawRect(Rect.fromLTWH(0, 0, pw, band), Paint()..shader = shader);
    c.drawRect(Rect.fromLTWH(0, band, pw, 10), Paint()..color = accent);
    c.drawRect(Rect.fromLTWH(pw * 0.62, band, pw * 0.38, 10), Paint()..color = gold);

    // نشان ساختمان
    final cx = pm + 52;
    final cy = band / 2;
    c.drawCircle(Offset(cx, cy), first ? 58 : 38, Paint()..color = gold);
    final s = first ? 1.0 : 0.66;
    final bp = Paint()..color = navy;
    c.drawRect(Rect.fromLTWH(cx - 26 * s, cy - 14 * s, 20 * s, 40 * s), bp);
    c.drawRect(Rect.fromLTWH(cx - 2 * s, cy - 30 * s, 24 * s, 56 * s), bp);
    final wp = Paint()..color = gold;
    for (var r = 0; r < 4; r++) {
      c.drawRect(Rect.fromLTWH(cx + 4 * s, cy - 24 * s + r * 12 * s, 6 * s, 6 * s), wp);
      c.drawRect(Rect.fromLTWH(cx + 13 * s, cy - 24 * s + r * 12 * s, 6 * s, 6 * s), wp);
    }

    final tt = _tp(title, first ? 62 : 40, gold, bold: true, maxW: pw - 2 * pm - 170);
    if (first) {
      final sub = _tp('برآورد مقادیر مصالح · جعبه ابزار سایروس', 27, Colors.white70, maxW: pw - 2 * pm - 170);
      final dt = _tp(stamp, 24, Colors.white, maxW: pw - 2 * pm - 170);
      final blockH = tt.height + sub.height + dt.height + 14;
      var y = (band - blockH) / 2;
      tt.paint(c, Offset(pw - pm - tt.width, y));
      y += tt.height + 6;
      sub.paint(c, Offset(pw - pm - sub.width, y));
      y += sub.height + 8;
      dt.paint(c, Offset(pw - pm - dt.width, y));
    } else {
      tt.paint(c, Offset(pw - pm - tt.width, (band - tt.height) / 2));
    }

    // پایین صفحه
    c.drawLine(const Offset(pm, ph - 96), const Offset(pw - pm, ph - 96), Paint()..color = hair..strokeWidth = 2);
    final pn = _tp('صفحه ${index + 1} از $total', 22, muted, maxW: 400);
    pn.paint(c, const Offset(pm, ph - 80));
    final ft = _tp('تهیه‌شده با ابزارهای حرفه‌ای سایروس · برآورد مصالح، نه طراحی سازه', 21, muted, maxW: 760);
    ft.paint(c, Offset(pw - pm - ft.width, ph - 80));
  }

  // ------------------------------------------------ ساخت فایل

  Future<Uint8List> build() async {
    final blocks = _blocks();
    final pages = <List<_PdfBlock>>[<_PdfBlock>[]];
    var y = firstTop;
    for (var i = 0; i < blocks.length; i++) {
      final b = blocks[i];
      var need = b.h;
      if (b.keepWithNext && i + 1 < blocks.length) need += blocks[i + 1].h;
      if (pages.last.isNotEmpty && y + need > bottomLimit) {
        pages.add(<_PdfBlock>[]);
        y = nextTop;
      }
      if (pages.last.isEmpty && b.h <= 20 && pages.length > 1) continue; // فاصلهٔ بالای صفحه
      pages.last.add(b);
      y += b.h;
    }

    final rgbPages = <Uint8List>[];
    for (var p = 0; p < pages.length; p++) {
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec, const Rect.fromLTWH(0, 0, pw, ph));
      _frame(canvas, p, pages.length);
      var yy = p == 0 ? firstTop : nextTop;
      for (final b in pages[p]) {
        b.draw(canvas, yy);
        yy += b.h;
      }
      final img = await rec.endRecording().toImage(pw.toInt(), ph.toInt());
      final bd = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      img.dispose();
      final rgba = bd!.buffer.asUint8List();
      final rgb = Uint8List((rgba.length ~/ 4) * 3);
      var o = 0;
      for (var k = 0; k < rgba.length; k += 4) {
        rgb[o++] = rgba[k];
        rgb[o++] = rgba[k + 1];
        rgb[o++] = rgba[k + 2];
      }
      rgbPages.add(rgb);
      await Future<void>.delayed(Duration.zero);
    }
    return _assemblePdf(rgbPages, pw.toInt(), ph.toInt());
  }

  Uint8List _assemblePdf(List<Uint8List> rgbPages, int w, int h) {
    final out = BytesBuilder();
    final n = 2 + rgbPages.length * 3;
    final offsets = List<int>.filled(n + 1, 0);
    void put(String s) => out.add(latin1.encode(s));

    put('%PDF-1.4\n');
    offsets[1] = out.length;
    put('1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n');
    offsets[2] = out.length;
    final kids = <String>[for (var i = 0; i < rgbPages.length; i++) '${3 + i * 3} 0 R'].join(' ');
    put('2 0 obj\n<< /Type /Pages /Kids [$kids] /Count ${rgbPages.length} >>\nendobj\n');

    for (var i = 0; i < rgbPages.length; i++) {
      final pid = 3 + i * 3;
      final cid = pid + 1;
      final iid = pid + 2;
      offsets[pid] = out.length;
      put('$pid 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595.28 841.89] '
          '/Resources << /XObject << /Im0 $iid 0 R >> >> /Contents $cid 0 R >>\nendobj\n');
      const content = 'q\n595.28 0 0 841.89 0 0 cm\n/Im0 Do\nQ\n';
      offsets[cid] = out.length;
      put('$cid 0 obj\n<< /Length ${content.length} >>\nstream\n$content' 'endstream\nendobj\n');
      final z = ZLibCodec(level: 6).encode(rgbPages[i]);
      offsets[iid] = out.length;
      put('$iid 0 obj\n<< /Type /XObject /Subtype /Image /Width $w /Height $h '
          '/ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /FlateDecode /Length ${z.length} >>\nstream\n');
      out.add(z);
      put('\nendstream\nendobj\n');
    }

    final xref = out.length;
    put('xref\n0 ${n + 1}\n0000000000 65535 f \n');
    for (var i = 1; i <= n; i++) {
      put('${offsets[i].toString().padLeft(10, '0')} 00000 n \n');
    }
    put('trailer\n<< /Size ${n + 1} /Root 1 0 R >>\nstartxref\n$xref\n%%EOF\n');
    return out.toBytes();
  }
}

String _stamp() {
  final n = DateTime.now();
  return '${jalaliDateText(n)} / ${gregorianDateText(n)}';
}

// ---------------------------------------------------------------- صفحهٔ سازهٔ فلزی

class _SteelPage extends StatefulWidget {
  const _SteelPage({required this.store});
  final _Store store;

  @override
  State<_SteelPage> createState() => _SteelPageState();
}

class _SteelPageState extends State<_SteelPage> {
  _Store get st => widget.store;

  Future<void> _edit([SteelMember? m]) async {
    final r = await showModalBottomSheet<SteelMember>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _SteelEditor(initial: m, pro: st.pro, settings: st.cur.settings),
    );
    if (r == null) return;
    final list = st.cur.steel;
    final i = list.indexWhere((e) => e.id == r.id);
    if (i >= 0) {
      list[i] = r;
    } else {
      list.add(r);
    }
    st.changed();
  }

  Future<void> _saveStage() async {
    final p = st.cur;
    final sm = summarizeSteel(p.steel, p.settings);
    if (sm.netKg <= 0) {
      showToolSnack(context, 'ابتدا حداقل یک قطعهٔ معتبر ثبت کنید');
      return;
    }
    final t = await _askText(context, 'عنوان مرحله', init: 'مرحلهٔ ${p.stages.length + 1} (فلزی)');
    if (t == null) return;
    final d = p.settings.dec;
    p.stages.add(StageRecord(
      title: t.trim().isEmpty ? 'مرحلهٔ ${p.stages.length + 1}' : t.trim(),
      section: 'steel',
      dateIso: _stamp(),
      lines: <String>[
        'وزن خالص: ${fmtNum(sm.netKg, d)} kg = ${fmtNum(sm.netTon, d + 1)} t',
        'وزن سفارش: ${fmtNum(sm.orderKg, d)} kg',
        'متراژ پروفیل: ${fmtNum(sm.linearLenM, d)} m | قطعات: ${sm.pieces}',
      ],
      total: sm.totalCost,
    ));
    st.changed();
    if (mounted) showToolSnack(context, 'به پروندهٔ محاسبات اضافه شد');
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final p = st.cur;
        final s = p.settings;
        final d = s.dec;
        final sm = summarizeSteel(p.steel, s);
        final groups = SteelGroup.values.where((g) => sm.kgByGroup.containsKey(g)).toList();
        return ToolScaffold(
          title: 'سازه فلزی',
          actions: <Widget>[
            IconButton(
              tooltip: 'گزارش',
              icon: const Icon(Icons.description_outlined),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => _ReportPage(title: 'گزارش سازه فلزی', text: buildSteelReport(p)),
              )),
            ),
          ],
          floatingActionButton: FloatingActionButton.extended(
            backgroundColor: _kSteel,
            foregroundColor: Colors.black,
            onPressed: () => _edit(),
            icon: const Icon(Icons.add_rounded),
            label: const Text('افزودن قطعه'),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 90),
            children: <Widget>[
              _card(
                border: _kSteel,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    _title('جمع نهایی', color: _kSteel),
                    _kv('وزن خالص', '${fmtNum(sm.netKg, d)} kg  =  ${fmtNum(sm.netTon, d + 1)} t', vc: _kOk),
                    _kv('وزن قابل سفارش', '${fmtNum(sm.orderKg, d)} kg  =  ${fmtNum(sm.orderTon, d + 1)} t'),
                    _kv('پرت / باقی‌مانده برش', '${fmtNum(sm.wasteKg, d)} kg'),
                    _kv('متراژ کل پروفیل‌ها', '${fmtNum(sm.linearLenM, d)} m'),
                    _kv('مساحت ورق‌ها', '${fmtNum(sm.plateAreaM2, d)} m²'),
                    _kv('طول جوش', '${fmtNum(sm.weldLenM, d)} m'),
                    _kv('تعداد قطعات', '${sm.pieces}'),
                    if (s.steelPrice > 0 || s.steelWage > 0) ...<Widget>[
                      const Divider(color: Colors.white24),
                      _kv('قیمت مصالح (وزن سفارش)', '${fmtMoney(sm.materialCostOrder)} ${s.currency}'),
                      _kv('دستمزد', '${fmtMoney(sm.wageCost)} ${s.currency}'),
                      _kv('حمل', '${fmtMoney(sm.transport)} ${s.currency}'),
                      _kv('جمع کل', '${fmtMoney(sm.totalCost)} ${s.currency}', vc: kToolGold),
                    ] else
                      const Padding(
                        padding: EdgeInsets.only(top: 6),
                        child: Text('برای محاسبهٔ قیمت، قیمت روز را در تنظیمات وارد کنید.', style: TextStyle(color: Colors.white54, fontSize: 12)),
                      ),
                  ],
                ),
              ),
              if (sm.errors.isNotEmpty) _warnBox('ردیف‌های ناقص در جمع نیامده‌اند:\n${sm.errors.join('\n')}'),
              if (groups.isNotEmpty)
                _card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      _title('وزن به تفکیک گروه'),
                      _bars(<_BarItem>[
                        for (final g in groups)
                          _BarItem(kSteelGroupFa[g]!, sm.kgByGroup[g]!, '${fmtNum(sm.kgByGroup[g]! / 1000, d + 2)} t'),
                      ], _kSteel),
                    ],
                  ),
                ),
              if (sm.cuts.isNotEmpty)
                _card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      _title('برنامهٔ برش و سفارش (شاخهٔ ${fmtNum(s.stockM, 1)} متری)'),
                      for (final c in sm.cuts)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text(
                            '${c.key}: ${c.pieces} قطعه ← ${c.bars} شاخه | خالص ${fmtNum(c.netKg, d)} kg | سفارش ${fmtNum(c.orderKg, d)} kg'
                            '${c.joints > 0 ? ' | ${c.joints} وصله' : ''}',
                            style: const TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.5),
                          ),
                        ),
                    ],
                  ),
                ),
              Row(
                children: <Widget>[
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _saveStage,
                      icon: const Icon(Icons.bookmark_add_outlined),
                      label: const Text('ذخیره برای محاسبه و گزارش'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (p.steel.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text('هنوز قطعه‌ای ثبت نشده است. با دکمهٔ «افزودن قطعه» شروع کنید.',
                      textAlign: TextAlign.center, style: TextStyle(color: Colors.white54)),
                ),
              for (final m in p.steel) _steelTile(m, p),
            ],
          ),
        );
      },
    );
  }

  Widget _steelTile(SteelMember m, StructProject p) {
    final err = m.validate();
    final d = p.settings.dec;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: toolCardDecoration(border: err == null ? _kSteel : _kBad, radius: 14),
      child: ListTile(
        onTap: () => _edit(m),
        title: Text('${m.name} — ${kSteelGroupFa[m.group]}', style: const TextStyle(color: Colors.white, fontSize: 14)),
        subtitle: Text(
          err ??
              '${m.sectionKey} | ×${m.count}'
                  '${m.isLinear ? ' | ${fmtNum(m.lengthM, d)} m | کل ${fmtNum(m.totalLengthM, d)} m' : ''}'
                  ' | ${fmtNum(m.netKg, d)} kg',
          style: TextStyle(color: err == null ? Colors.white60 : _kBad, fontSize: 12, height: 1.5),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            IconButton(
              tooltip: 'کپی ردیف',
              icon: const Icon(Icons.copy_rounded, size: 20),
              onPressed: () {
                final j = m.toJson();
                final c = SteelMember.fromJson(j)..id = DateTime.now().microsecondsSinceEpoch.toString();
                p.steel.insert(p.steel.indexOf(m) + 1, c);
                st.changed();
              },
            ),
            IconButton(
              tooltip: 'حذف',
              icon: const Icon(Icons.delete_outline_rounded, size: 20, color: _kBad),
              onPressed: () async {
                if (await _confirm(context, 'این ردیف حذف شود؟')) {
                  p.steel.remove(m);
                  st.changed();
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- صفحهٔ سازهٔ بتنی

class _ConcretePage extends StatefulWidget {
  const _ConcretePage({required this.store});
  final _Store store;

  @override
  State<_ConcretePage> createState() => _ConcretePageState();
}

class _ConcretePageState extends State<_ConcretePage> {
  _Store get st => widget.store;

  Future<void> _edit([ConcElement? m]) async {
    final r = await showModalBottomSheet<ConcElement>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ConcEditor(initial: m, pro: st.pro, settings: st.cur.settings),
    );
    if (r == null) return;
    final list = st.cur.concrete;
    final i = list.indexWhere((e) => e.id == r.id);
    if (i >= 0) {
      list[i] = r;
    } else {
      list.add(r);
    }
    st.changed();
  }

  Future<void> _saveStage() async {
    final p = st.cur;
    final sm = summarizeConcrete(p.concrete, p.settings);
    if (sm.volume <= 0) {
      showToolSnack(context, 'ابتدا حداقل یک عضو معتبر ثبت کنید');
      return;
    }
    final t = await _askText(context, 'عنوان مرحله', init: 'مرحلهٔ ${p.stages.length + 1} (بتنی)');
    if (t == null) return;
    final d = p.settings.dec;
    p.stages.add(StageRecord(
      title: t.trim().isEmpty ? 'مرحلهٔ ${p.stages.length + 1}' : t.trim(),
      section: 'concrete',
      dateIso: _stamp(),
      lines: <String>[
        'حجم بتن: ${fmtNum(sm.volume, d + 1)} m³ (با پرت ${fmtNum(sm.orderVolume, d + 1)})',
        'میلگرد: ${fmtNum(sm.rebarKg, d)} kg = ${fmtNum(sm.rebarTon, d + 2)} t',
        'قالب‌بندی: ${fmtNum(sm.formwork, d)} m²',
      ],
      total: sm.totalCost,
    ));
    st.changed();
    if (mounted) showToolSnack(context, 'به پروندهٔ محاسبات اضافه شد');
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final p = st.cur;
        final s = p.settings;
        final d = s.dec;
        final sm = summarizeConcrete(p.concrete, s);
        final groups = <String>['فونداسیون', 'ستون‌ها', 'تیرها', 'سقف‌ها', 'پله و سایر']
            .where((g) => sm.volByGroup.containsKey(g))
            .toList();
        final dias = sm.lenByDia.keys.toList()..sort();
        return ToolScaffold(
          title: 'سازه بتنی',
          actions: <Widget>[
            IconButton(
              tooltip: 'گزارش',
              icon: const Icon(Icons.description_outlined),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => _ReportPage(title: 'گزارش سازه بتنی', text: buildConcreteReport(p)),
              )),
            ),
          ],
          floatingActionButton: FloatingActionButton.extended(
            backgroundColor: _kConc,
            foregroundColor: Colors.black,
            onPressed: () => _edit(),
            icon: const Icon(Icons.add_rounded),
            label: const Text('افزودن عضو'),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 90),
            children: <Widget>[
              _card(
                border: _kConc,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    _title('جمع نهایی', color: _kConc),
                    _kv('حجم کل بتن', '${fmtNum(sm.volume, d + 1)} m³', vc: _kOk),
                    _kv('حجم بتن با پرت', '${fmtNum(sm.orderVolume, d + 1)} m³'),
                    _kv('میلگرد', '${fmtNum(sm.rebarKg, d)} kg = ${fmtNum(sm.rebarTon, d + 2)} t'),
                    _kv('میلگرد با پرت', '${fmtNum(sm.rebarOrderKg, d)} kg'),
                    _kv('قالب‌بندی', '${fmtNum(sm.formwork, d)} m²'),
                    if (s.mixCement > 0 || s.mixSand > 0 || s.mixGravel > 0) ...<Widget>[
                      const Divider(color: Colors.white24),
                      _kv('سیمان', '${fmtNum(sm.cement, d)} kg'),
                      _kv('ماسه', '${fmtNum(sm.sand, d)} kg'),
                      _kv('شن', '${fmtNum(sm.gravel, d)} kg'),
                    ] else
                      const Padding(
                        padding: EdgeInsets.only(top: 6),
                        child: Text('برای سیمان، ماسه و شن، طرح اختلاط را در تنظیمات تعریف کنید.', style: TextStyle(color: Colors.white54, fontSize: 12)),
                      ),
                    if (s.readyMixPrice > 0 || s.rebarPrice > 0 || s.formworkPrice > 0 || s.concWage > 0 || s.rebarWage > 0) ...<Widget>[
                      const Divider(color: Colors.white24),
                      _kv('هزینهٔ بتن', '${fmtMoney(sm.concreteCost)} ${s.currency}'),
                      _kv('هزینهٔ میلگرد', '${fmtMoney(sm.rebarCost)} ${s.currency}'),
                      _kv('هزینهٔ قالب', '${fmtMoney(sm.formworkCost)} ${s.currency}'),
                      _kv('دستمزد', '${fmtMoney(sm.wageCost)} ${s.currency}'),
                      _kv('حمل', '${fmtMoney(sm.transport)} ${s.currency}'),
                      _kv('جمع کل', '${fmtMoney(sm.totalCost)} ${s.currency}', vc: kToolGold),
                    ] else
                      const Padding(
                        padding: EdgeInsets.only(top: 6),
                        child: Text('برای محاسبهٔ هزینه، قیمت‌ها را در تنظیمات وارد کنید.', style: TextStyle(color: Colors.white54, fontSize: 12)),
                      ),
                  ],
                ),
              ),
              if (sm.errors.isNotEmpty) _warnBox('ردیف‌های ناقص در جمع نیامده‌اند:\n${sm.errors.join('\n')}'),
              if (groups.isNotEmpty)
                _card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      _title('حجم بتن به تفکیک'),
                      _bars(<_BarItem>[
                        for (final g in groups) _BarItem(g, sm.volByGroup[g]!, '${fmtNum(sm.volByGroup[g]!, d + 1)} m³'),
                      ], _kConc),
                      const SizedBox(height: 10),
                      _title('آرماتور به تفکیک'),
                      _bars(<_BarItem>[
                        for (final g in groups) _BarItem(g, sm.kgByGroup[g] ?? 0, '${fmtNum(sm.kgByGroup[g] ?? 0, d)} kg'),
                      ], _kSteel),
                    ],
                  ),
                ),
              if (dias.isNotEmpty)
                _card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      _title('آرماتور به تفکیک قطر'),
                      for (final k in dias) _kv('Ø$k', '${fmtNum(sm.lenByDia[k]!, d)} m  |  ${fmtNum(sm.kgByDia[k]!, d)} kg'),
                    ],
                  ),
                ),
              FilledButton.icon(
                onPressed: _saveStage,
                icon: const Icon(Icons.bookmark_add_outlined),
                label: const Text('ذخیره برای محاسبه و گزارش'),
              ),
              const SizedBox(height: 12),
              if (p.concrete.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text('هنوز عضوی ثبت نشده است. با دکمهٔ «افزودن عضو» شروع کنید.',
                      textAlign: TextAlign.center, style: TextStyle(color: Colors.white54)),
                ),
              for (final e in p.concrete) _concTile(e, p),
            ],
          ),
        );
      },
    );
  }

  Widget _concTile(ConcElement e, StructProject p) {
    final err = e.validate(p.settings);
    final d = p.settings.dec;
    String sub;
    if (err != null) {
      sub = err;
    } else {
      final r = computeElement(e, p.settings);
      sub = '×${e.count} | بتن ${fmtNum(r.volTotal, d + 2)} m³ | قالب ${fmtNum(r.formTotal, d)} m² | آرماتور ${fmtNum(r.rebarKg, d)} kg';
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: toolCardDecoration(border: err == null ? _kConc : _kBad, radius: 14),
      child: ListTile(
        onTap: () => _edit(e),
        title: Text('${e.name} — ${kConcKindFa[e.kind]}', style: const TextStyle(color: Colors.white, fontSize: 14)),
        subtitle: Text(sub, style: TextStyle(color: err == null ? Colors.white60 : _kBad, fontSize: 12, height: 1.5)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            IconButton(
              tooltip: 'کپی ردیف',
              icon: const Icon(Icons.copy_rounded, size: 20),
              onPressed: () {
                final c = ConcElement.fromJson(e.toJson())..id = DateTime.now().microsecondsSinceEpoch.toString();
                p.concrete.insert(p.concrete.indexOf(e) + 1, c);
                st.changed();
              },
            ),
            IconButton(
              tooltip: 'حذف',
              icon: const Icon(Icons.delete_outline_rounded, size: 20, color: _kBad),
              onPressed: () async {
                if (await _confirm(context, 'این ردیف حذف شود؟')) {
                  p.concrete.remove(e);
                  st.changed();
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- پروندهٔ محاسبات (مراحل)

class _StagesPage extends StatelessWidget {
  const _StagesPage({required this.store});
  final _Store store;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final p = store.cur;
        final s = p.settings;
        final total = p.stages.fold<double>(0, (a, b) => a + b.total);
        return ToolScaffold(
          title: 'پروندهٔ محاسبات',
          body: ListView(
            padding: const EdgeInsets.all(14),
            children: <Widget>[
              _card(
                border: kToolGold,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    _title('جمع کل مراحل'),
                    _kv('تعداد مراحل', '${p.stages.length}'),
                    _kv('مبلغ کل', '${fmtMoney(total)} ${s.currency}', vc: kToolGold),
                  ],
                ),
              ),
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => _ReportPage(title: 'صورت‌وضعیت', text: buildStagesReport(p)),
                      )),
                      child: const Text('صورت‌وضعیت'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => _ReportPage(title: 'گزارش فلزی', text: buildSteelReport(p)),
                      )),
                      child: const Text('گزارش فلزی'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => _ReportPage(title: 'گزارش بتنی', text: buildConcreteReport(p)),
                      )),
                      child: const Text('گزارش بتنی'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (p.stages.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'هنوز مرحله‌ای ذخیره نشده است. در صفحهٔ فلزی یا بتنی روی «ذخیره برای محاسبه و گزارش» بزنید.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white54, height: 1.6),
                  ),
                ),
              for (var i = 0; i < p.stages.length; i++)
                _card(
                  border: p.stages[i].section == 'steel' ? _kSteel : _kConc,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text('${i + 1}) ${p.stages[i].title}',
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline_rounded, color: _kBad),
                            onPressed: () async {
                              if (await _confirm(context, 'این مرحله حذف شود؟')) {
                                p.stages.removeAt(i);
                                store.changed();
                              }
                            },
                          ),
                        ],
                      ),
                      Text(p.stages[i].dateIso, style: const TextStyle(color: Colors.white54, fontSize: 12)),
                      const SizedBox(height: 4),
                      for (final l in p.stages[i].lines) Text(l, style: const TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.6)),
                      if (p.stages[i].total > 0) _kv('مبلغ مرحله', '${fmtMoney(p.stages[i].total)} ${s.currency}'),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------- پروژه‌ها و پشتیبان‌گیری

class _ProjectsPage extends StatelessWidget {
  const _ProjectsPage({required this.store});
  final _Store store;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        return ToolScaffold(
          title: 'پروژه‌ها',
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () async {
              final n = await _askText(context, 'نام پروژهٔ جدید');
              if (n != null) store.addProject(n);
            },
            icon: const Icon(Icons.add_rounded),
            label: const Text('پروژهٔ جدید'),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 90),
            children: <Widget>[
              for (final p in store.projects)
                _card(
                  border: p.id == store.curId ? kToolGold : null,
                  child: Row(
                    children: <Widget>[
                      Icon(p.id == store.curId ? Icons.radio_button_checked : Icons.radio_button_off, color: kToolGold),
                      const SizedBox(width: 10),
                      Expanded(
                        child: InkWell(
                          onTap: () {
                            store.curId = p.id;
                            store.changed();
                          },
                          child: Text(
                            '${p.name}\n${p.steel.length} قطعه فلزی | ${p.concrete.length} عضو بتنی | ${p.stages.length} مرحله',
                            style: const TextStyle(color: Colors.white, height: 1.6, fontSize: 13),
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () async {
                          final n = await _askText(context, 'نام پروژه', init: p.name);
                          if (n != null && n.trim().isNotEmpty) {
                            p.name = n.trim();
                            store.changed();
                          }
                        },
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline_rounded, color: _kBad),
                        onPressed: store.projects.length <= 1
                            ? null
                            : () async {
                                if (await _confirm(context, 'پروژهٔ «${p.name}» با همهٔ اطلاعاتش حذف شود؟')) {
                                  store.deleteProject(p.id);
                                }
                              },
                      ),
                    ],
                  ),
                ),
              _card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    _title('پشتیبان‌گیری و بازیابی'),
                    const Text(
                      'پشتیبان همهٔ پروژه‌ها را کپی یا به‌صورت فایل ارسال کنید. در بازیابی، پروژه‌ها به فهرست فعلی اضافه می‌شوند و چیزی پاک نمی‌شود.',
                      style: TextStyle(color: Colors.white60, height: 1.6, fontSize: 12.5),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: <Widget>[
                        OutlinedButton(
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: store.exportAll()));
                            showToolSnack(context, 'پشتیبان کپی شد');
                          },
                          child: const Text('کپی پشتیبان'),
                        ),
                        OutlinedButton(
                          onPressed: () async {
                            try {
                              final dir = await getTemporaryDirectory();
                              final f = File('${dir.path}/cyrus_structure_backup.json');
                              await f.writeAsString(store.exportAll());
                              await Share.shareXFiles(<XFile>[XFile(f.path)]);
                            } catch (_) {
                              if (context.mounted) showToolSnack(context, 'ارسال فایل انجام نشد');
                            }
                          },
                          child: const Text('ارسال فایل'),
                        ),
                        OutlinedButton(
                          onPressed: () async {
                            final data = await Clipboard.getData('text/plain');
                            final txt = data?.text ?? '';
                            try {
                              final n = store.importAll(txt);
                              if (context.mounted) showToolSnack(context, '$n پروژه بازیابی شد');
                            } catch (_) {
                              if (context.mounted) {
                                showToolSnack(context, 'ابتدا متن پشتیبان را کپی کنید؛ محتوای کلیپ‌بورد پشتیبان معتبر نیست');
                              }
                            }
                          },
                          child: const Text('بازیابی از کلیپ‌بورد'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------- تنظیمات

class _SettingsPage extends StatefulWidget {
  const _SettingsPage({required this.store});
  final _Store store;

  @override
  State<_SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<_SettingsPage> {
  final _Fields f = _Fields();

  @override
  void dispose() {
    f.dispose();
    super.dispose();
  }

  Widget _n(String key, String label, double Function() get, void Function(double) set, {String? suffix, _Help? help}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: _numField(context, f, key, label, suffix: suffix, help: help, init: get(), onChanged: () {
        set(f.v(key));
        widget.store.save();
      }),
    );
  }

  Widget _t(String key, String label, String Function() get, void Function(String) set) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: _textField(f, key, label, init: get(), onChanged: () {
        set(f.t(key));
        widget.store.save();
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.store.cur;
    final s = p.settings;
    const wasteHelp = _Help('درصد پرت', 'پرت اضافه بر مقدار خالص. برای مقاطع خطی فلزی پرت از برنامهٔ برش به‌دست می‌آید و این درصد فقط برای ورق، پیچ و جوش اعمال می‌شود.', 'درصد', 'مقدار سفارش = مقدار خالص × (1 + پرت/100)', '۵٪ روی ۱۰۰ kg ورق → ۱۰۵ kg');
    const stockHelp = _Help('طول شاخهٔ استاندارد', 'طول شاخه‌ای که از بازار تهیه می‌شود؛ قطعات به‌صورت First-Fit-Decreasing روی شاخه‌ها چیده می‌شوند.', 'متر', 'وزن سفارش = تعداد شاخه × طول شاخه × وزن هر متر', '۱۰ تیر ۶ متری → ۵ شاخه ۱۲ متری');
    const hookHelp = _Help('قلاب خاموت', 'طول قلاب هر سر خاموت بر حسب مضرب قطر. مقدار آیین‌نامه‌ای را مهندس محاسب تعیین می‌کند؛ این عدد را خودتان وارد کنید.', 'ضریب × قطر', 'طول خاموت = محیط + 2 × ضریب × d', 'ضریب ۱۰ و d=8 → ۱۶۰ mm');
    const mixHelp = _Help('طرح اختلاط', 'مقدار مصالح در هر مترمکعب بتن طبق طرح اختلاط آزمایشگاه. اگر تعریف نشود، سیمان/ماسه/شن محاسبه نمی‌شود.', 'kg در m³', 'مقدار = حجم سفارش × مقدار در m³', '۳۵۰ kg سیمان × ۲۰ m³ = ۷۰۰۰ kg');
    return ToolScaffold(
      title: 'تنظیمات',
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: <Widget>[
          _card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _title('مشخصات پروژه'),
                _t('pname', 'نام پروژه', () => p.name, (v) => p.name = v),
                _t('ploc', 'محل اجرا', () => p.location, (v) => p.location = v),
                _t('puse', 'کاربری ساختمان', () => p.usage, (v) => p.usage = v),
                _t('pfl', 'تعداد طبقات', () => p.floors, (v) => p.floors = v),
                _t('pown', 'کارفرما', () => p.owner, (v) => p.owner = v),
                _t('pcom', 'نام شرکت', () => p.company, (v) => p.company = v),
                _t('peng', 'مهندس محاسب', () => p.engineer, (v) => p.engineer = v),
                _t('pstd', 'مرجع/استاندارد مورد استفاده (فقط برای درج در گزارش)', () => s.standard, (v) => s.standard = v),
                const Text(
                  'این برنامه هیچ ضریب طراحی یا بارگذاری اعمال نمی‌کند؛ مرجع واردشده فقط در گزارش چاپ می‌شود.',
                  style: TextStyle(color: Colors.white54, fontSize: 12, height: 1.5),
                ),
              ],
            ),
          ),
          _card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _title('نمایش'),
                _dropdown<int>(
                  label: 'تعداد ارقام اعشار',
                  value: s.dec.clamp(0, 4).toInt(),
                  items: <DropdownMenuItem<int>>[
                    for (var i = 0; i <= 4; i++) DropdownMenuItem<int>(value: i, child: Text('$i')),
                  ],
                  onChanged: (v) {
                    setState(() => s.dec = v ?? 2);
                    widget.store.save();
                  },
                ),
                _gap(),
                _t('cur', 'واحد پول', () => s.currency, (v) => s.currency = v.isEmpty ? 'تومان' : v),
                const Text('واحدهای محاسبه: متر، میلی‌متر، کیلوگرم، مترمکعب (متریک).',
                    style: TextStyle(color: Colors.white54, fontSize: 12)),
              ],
            ),
          ),
          _card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _title('قیمت‌ها (قیمت روز را خودتان وارد کنید)'),
                _n('steelPrice', 'قیمت هر کیلو آهن‌آلات', () => s.steelPrice, (v) => s.steelPrice = v, suffix: s.currency),
                _n('readyMixPrice', 'قیمت بتن آماده (هر m³)', () => s.readyMixPrice, (v) => s.readyMixPrice = v, suffix: s.currency),
                _n('pumpPrice', 'هزینهٔ پمپ/ریختن (هر m³)', () => s.pumpPrice, (v) => s.pumpPrice = v, suffix: s.currency),
                _n('rebarPrice', 'قیمت هر کیلو میلگرد', () => s.rebarPrice, (v) => s.rebarPrice = v, suffix: s.currency),
                _n('formworkPrice', 'قیمت قالب‌بندی (هر m²)', () => s.formworkPrice, (v) => s.formworkPrice = v, suffix: s.currency),
                _n('transportCost', 'هزینهٔ حمل (کل)', () => s.transportCost, (v) => s.transportCost = v, suffix: s.currency),
                _n('steelWage', 'دستمزد نصب سازهٔ فلزی (هر کیلو)', () => s.steelWage, (v) => s.steelWage = v, suffix: s.currency),
                _n('concWage', 'دستمزد بتن‌ریزی (هر m³)', () => s.concWage, (v) => s.concWage = v, suffix: s.currency),
                _n('rebarWage', 'دستمزد آرماتوربندی (هر کیلو)', () => s.rebarWage, (v) => s.rebarWage = v, suffix: s.currency),
              ],
            ),
          ),
          _card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _title('پرت و برش'),
                _n('wSteel', 'پرت ورق، پیچ و جوش', () => s.wasteSteelPct, (v) => s.wasteSteelPct = v, suffix: '٪', help: wasteHelp),
                _n('stockM', 'طول شاخهٔ پروفیل', () => s.stockM, (v) => s.stockM = v <= 0 ? 12 : v, suffix: 'm', help: stockHelp),
                _n('kerfMm', 'ضخامت برش هر قطعه', () => s.kerfMm, (v) => s.kerfMm = v, suffix: 'mm'),
                _n('wConc', 'پرت بتن', () => s.wasteConcPct, (v) => s.wasteConcPct = v, suffix: '٪', help: wasteHelp),
                _n('wRebar', 'پرت میلگرد', () => s.wasteRebarPct, (v) => s.wasteRebarPct = v, suffix: '٪', help: wasteHelp),
              ],
            ),
          ),
          _card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _title('آرماتوربندی'),
                _n('cover', 'پوشش بتن', () => s.coverMm, (v) => s.coverMm = v, suffix: 'mm', help: _hCover),
                _n('hook', 'قلاب خاموت (ضریب × قطر برای هر سر)', () => s.hookFactor, (v) => s.hookFactor = v, help: hookHelp),
              ],
            ),
          ),
          _card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _title('طرح اختلاط (kg در هر m³ بتن)'),
                _n('mixC', 'سیمان', () => s.mixCement, (v) => s.mixCement = v, suffix: 'kg/m³', help: mixHelp),
                _n('mixS', 'ماسه', () => s.mixSand, (v) => s.mixSand = v, suffix: 'kg/m³'),
                _n('mixG', 'شن', () => s.mixGravel, (v) => s.mixGravel = v, suffix: 'kg/m³'),
                _n('mixW', 'آب', () => s.mixWater, (v) => s.mixWater = v, suffix: 'kg/m³'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- آموزش

class _GuidePage extends StatelessWidget {
  const _GuidePage();

  static const List<List<String>> _items = <List<String>>[
    <String>[
      'ثبت پروژه',
      'از «پروژه‌ها» پروژهٔ جدید بسازید و در «تنظیمات» نام، محل، کاربری، کارفرما و مهندس محاسب را وارد کنید. هر پروژه جدا ذخیره می‌شود.',
    ],
    <String>[
      'محاسبهٔ سازهٔ فلزی',
      'وارد «سازه فلزی» شوید، دکمهٔ «افزودن قطعه» را بزنید، گروه (ستون، تیر، بادبند، ...) و نوع مقطع را انتخاب کنید و تعداد و طول هر قطعه را بنویسید. وزن همان لحظه نمایش داده می‌شود.',
    ],
    <String>[
      'وزن مقاطع',
      'وزن = طول کل × وزن هر متر. وزن هر متر برای IPE، INP، UPN، HEA و HEB از جدول است و برای قوطی، لوله، نبشی و تسمه از سطح مقطع (چگالی ۷۸۵۰). ورق: t×w×l×7850÷10⁹. جوش گوشه: a²÷2×7850÷10⁶ در هر متر.',
    ],
    <String>[
      'برنامهٔ برش و وزن سفارش',
      'قطعات هم‌مقطع روی شاخه‌های ۱۲ متری (قابل تغییر در تنظیمات) چیده می‌شوند و وزن سفارش = تعداد شاخه × طول شاخه × وزن هر متر. اختلاف آن با وزن خالص، پرت برش است.',
    ],
    <String>[
      'محاسبهٔ سازهٔ بتنی',
      'در «سازه بتنی» عضو (فونداسیون، ستون، تیر، سقف، پله) را اضافه کنید. ابعاد را واقعی وارد کنید؛ ردیفی که ناقص باشد در جمع نمی‌آید و خطا نشان داده می‌شود.',
    ],
    <String>[
      'حجم بتن',
      'فونداسیون: L×W×H | ستون: b×h×H | ستون دایره‌ای: π×D²÷4×H | تیر: b×h×L | سقف: L×W×t. همه در «تعداد» ضرب می‌شوند.',
    ],
    <String>[
      'برآورد میلگرد',
      'وزن هر متر = d²×0.0061654. تعداد خاموت = ⌊(طول−2c)÷فاصله⌋+1 و طول هر خاموت از ابعاد مقطع، پوشش و قلاب حساب می‌شود. شبکهٔ دال و فونداسیون: ⌊(بعد−2c)÷فاصله⌋+1 در هر جهت. پوشش و قلاب را در تنظیمات ببینید.',
    ],
    <String>[
      'تنظیم قیمت مصالح',
      'در «تنظیمات» قیمت روز آهن، بتن، میلگرد، قالب، حمل و دستمزد را بنویسید. تا قیمت وارد نشود، هزینه محاسبه نمی‌شود (قیمتی فرض نمی‌شود).',
    ],
    <String>[
      'ذخیره و دریافت گزارش',
      'با «ذخیره برای محاسبه و گزارش» وضعیت فعلی به‌عنوان یک مرحله در «پروندهٔ محاسبات» ثبت می‌شود. گزارش‌ها با تاریخ شمسی و میلادی ساخته می‌شوند. اطلاعات همیشه خودکار ذخیره می‌شوند و ردیف‌ها قابل ویرایش، کپی و حذف‌اند.',
    ],
    <String>[
      'اشتراک‌گذاری',
      'در صفحهٔ گزارش: دکمهٔ «دریافت PDF» یک گزارش A4 طراحی‌شده می‌سازد و از منوی اشتراک سیستم می‌توانید آن را در دستگاه ذخیره یا در واتساپ و تلگرام بفرستید. کپی خلاصه، اشتراک متن و فایل متنی هم موجود است.',
    ],
    <String>[
      'حالت ساده و حرفه‌ای',
      'حالت ساده فیلدهای اصلی را نشان می‌دهد. در حالت حرفه‌ای (کلید صفحهٔ اول) فیلدهای طول اضافهٔ میلگرد (وصله و مهار)، تعداد لایهٔ شبکه و ضخامت سقف کنار تیر هم فعال می‌شود.',
    ],
    <String>[
      'محدودیت مهم',
      'این ابزار برآورد مقدار مصالح است. تحلیل بار، کمانش، خیز، اتصالات و کنترل ایمنی را انجام نمی‌دهد و جایگزین مهندس محاسب نیست.',
    ],
  ];

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      title: 'آموزش',
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: <Widget>[
          for (final it in _items)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: toolCardDecoration(radius: 14),
              child: Theme(
                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  iconColor: kToolGold,
                  collapsedIconColor: kToolGold,
                  title: Text(it[0], style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                  expandedCrossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[Text(it[1], style: const TextStyle(color: Colors.white70, height: 1.8, fontSize: 13))],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
