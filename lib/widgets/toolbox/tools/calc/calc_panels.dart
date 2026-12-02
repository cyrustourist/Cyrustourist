import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../tool_ui.dart';
import 'calc_data.dart';
import 'calc_engine.dart';
import 'calc_ui.dart';

const EdgeInsets _kPad = EdgeInsets.fromLTRB(12, 8, 12, 28);
const SizedBox _g8 = SizedBox(height: 8);
const SizedBox _g12 = SizedBox(height: 12);

String _fm(double v) => fmtNum(v);

/// عدد برای درج در عبارت ماشین‌حساب
String numForExpr(double v) {
  final s = v.toString().replaceAll('e', 'E');
  return v < 0 ? '($s)' : s;
}

String _sub(int n) {
  const s = '₀₁₂₃₄₅₆₇₈₉';
  return s[n];
}

// ================================================================ معادلات

class EquationPanel extends StatefulWidget {
  const EquationPanel({super.key});

  @override
  State<EquationPanel> createState() => _EquationPanelState();
}

class _EquationPanelState extends State<EquationPanel> {
  static const List<String> _kinds = <String>['درجه ۲', 'درجه ۳', 'درجه ۴', '۲ مجهول', '۳ مجهول', '۴ مجهول'];
  static const List<String> _sup = <String>['', 'x', 'x²', 'x³', 'x⁴'];
  static const List<String> _vars = <String>['x', 'y', 'z', 'w'];

  int _kind = 0;
  final List<TextEditingController> _c = List<TextEditingController>.generate(30, (_) => TextEditingController());
  List<Widget> _res = <Widget>[];
  String? _err;

  @override
  void dispose() {
    for (final c in _c) {
      c.dispose();
    }
    super.dispose();
  }

  void _setKind(int k) {
    for (final c in _c) {
      c.clear();
    }
    setState(() {
      _kind = k;
      _res = <Widget>[];
      _err = null;
    });
  }

  double? _read(int i) {
    final t = _c[i].text.trim();
    if (t.isEmpty) return 0.0;
    return evalRealExpr(t);
  }

  void _fail(String m) {
    setState(() {
      _err = m;
      _res = <Widget>[];
    });
  }

  void _solve() {
    FocusScope.of(context).unfocus();
    final out = <Widget>[];
    try {
      if (_kind < 3) {
        final deg = _kind + 2;
        final co = <double>[];
        for (var i = 0; i <= deg; i++) {
          final v = _read(i);
          if (v == null) {
            _fail('ورودی نامعتبر است؛ فقط عدد یا عبارت ریاضی وارد کنید');
            return;
          }
          co.add(v);
        }
        if (co[0] == 0) {
          _fail('ضریب بالاترین توان نباید صفر باشد');
          return;
        }
        final roots = polyRoots(co);
        if (deg == 2) {
          final d = co[1] * co[1] - 4 * co[0] * co[2];
          out.add(ResultRow(label: 'دلتا (Δ)', value: _fm(d)));
        }
        for (var i = 0; i < roots.length; i++) {
          out.add(ResultRow(label: 'x${_sub(i + 1)}', value: fmtCx(roots[i]), big: true));
        }
      } else {
        final n = _kind - 1;
        final aug = <List<double>>[];
        for (var r = 0; r < n; r++) {
          final row = <double>[];
          for (var k = 0; k <= n; k++) {
            final v = _read(r * (n + 1) + k);
            if (v == null) {
              _fail('ورودی نامعتبر است؛ فقط عدد یا عبارت ریاضی وارد کنید');
              return;
            }
            row.add(v);
          }
          aug.add(row);
        }
        final sol = solveLinear(aug);
        if (sol == null) {
          _fail('دستگاه جواب یکتا ندارد (بی‌شمار جواب یا بدون جواب)');
          return;
        }
        for (var i = 0; i < n; i++) {
          out.add(ResultRow(label: _vars[i], value: _fm(sol[i]), big: true));
        }
      }
      setState(() {
        _res = out;
        _err = null;
      });
    } on CalcError {
      _fail('محاسبه ممکن نشد؛ ضرایب را بررسی کنید');
    }
  }

  String _title(int deg) {
    switch (deg) {
      case 2:
        return 'ax² + bx + c = 0';
      case 3:
        return 'ax³ + bx² + cx + d = 0';
    }
    return 'ax⁴ + bx³ + cx² + dx + e = 0';
  }

  List<Widget> _inputs() {
    if (_kind < 3) {
      final deg = _kind + 2;
      return <Widget>[
        Text(_title(deg), textDirection: TextDirection.ltr, style: const TextStyle(color: kTeal, fontSize: 16, fontWeight: FontWeight.w800)),
        _g8,
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            for (var i = 0; i <= deg; i++)
              SizedBox(
                width: 96,
                child: CalcField(
                  controller: _c[i],
                  label: i == deg ? 'عدد ثابت' : 'ضریب ${_sup[deg - i]}',
                  hint: '0',
                  expr: true,
                  dense: true,
                ),
              ),
          ],
        ),
      ];
    }
    final n = _kind - 1;
    return <Widget>[
      Text('دستگاه خطی $n×$n', style: const TextStyle(color: kTeal, fontSize: 15, fontWeight: FontWeight.w800)),
      for (var r = 0; r < n; r++)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            children: <Widget>[
              for (var k = 0; k <= n; k++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: CalcField(
                      controller: _c[r * (n + 1) + k],
                      label: k < n ? _vars[k] : '=',
                      hint: '0',
                      expr: true,
                      dense: true,
                    ),
                  ),
                ),
            ],
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: _kPad,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: <Widget>[
        ChoiceRow(items: _kinds, index: _kind, onChanged: _setKind),
        _g8,
        Card3D(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _inputs()),
        ),
        _g12,
        ActionKey(label: 'حل کن', onTap: _solve),
        if (_err != null) ErrorNote(_err!),
        if (_res.isNotEmpty) ...<Widget>[
          const SectionTitle('نتیجه'),
          Card3D(child: Column(children: _res)),
        ],
      ],
    );
  }
}

// ================================================================ ماتریس و بردار

class MatrixPanel extends StatefulWidget {
  const MatrixPanel({super.key});

  @override
  State<MatrixPanel> createState() => _MatrixPanelState();
}

class _MatrixPanelState extends State<MatrixPanel> {
  static const List<String> _ops = <String>['A + B', 'A − B', 'A × B', 'det A', 'A⁻¹', 'Aᵀ', 'tr A', 'rank A', 'k · A'];

  int _tab = 0;
  int _ar = 2;
  int _ac = 2;
  int _br = 2;
  int _bc = 2;
  int _op = 0;
  final List<TextEditingController> _a = List<TextEditingController>.generate(16, (_) => TextEditingController());
  final List<TextEditingController> _b = List<TextEditingController>.generate(16, (_) => TextEditingController());
  final TextEditingController _k = TextEditingController();
  final List<TextEditingController> _va = List<TextEditingController>.generate(3, (_) => TextEditingController());
  final List<TextEditingController> _vb = List<TextEditingController>.generate(3, (_) => TextEditingController());
  Mat? _resMat;
  List<Widget> _resRows = <Widget>[];
  String? _err;

  @override
  void dispose() {
    for (final c in _a) {
      c.dispose();
    }
    for (final c in _b) {
      c.dispose();
    }
    for (final c in _va) {
      c.dispose();
    }
    for (final c in _vb) {
      c.dispose();
    }
    _k.dispose();
    super.dispose();
  }

  void _fail(String m) {
    setState(() {
      _err = m;
      _resMat = null;
      _resRows = <Widget>[];
    });
  }

  Mat? _readMat(List<TextEditingController> c, int r, int cols) {
    final m = matZeros(r, cols);
    for (var i = 0; i < r; i++) {
      for (var j = 0; j < cols; j++) {
        final t = c[i * 4 + j].text.trim();
        final v = t.isEmpty ? 0.0 : evalRealExpr(t);
        if (v == null) return null;
        m[i][j] = v;
      }
    }
    return m;
  }

  List<double>? _readVec(List<TextEditingController> c) {
    final out = <double>[];
    for (final x in c) {
      final t = x.text.trim();
      final v = t.isEmpty ? 0.0 : evalRealExpr(t);
      if (v == null) return null;
      out.add(v);
    }
    return out;
  }

  void _calc() {
    FocusScope.of(context).unfocus();
    final a = _readMat(_a, _ar, _ac);
    if (a == null) {
      _fail('درایه‌های ماتریس A نامعتبر است');
      return;
    }
    Mat? b;
    if (_op <= 2) {
      b = _readMat(_b, _br, _bc);
      if (b == null) {
        _fail('درایه‌های ماتریس B نامعتبر است');
        return;
      }
    }
    double? k;
    if (_op == 8) {
      k = evalRealExpr(_k.text.trim().isEmpty ? '1' : _k.text);
      if (k == null) {
        _fail('مقدار k نامعتبر است');
        return;
      }
    }
    try {
      Mat? m;
      final rows = <Widget>[];
      switch (_op) {
        case 0:
          m = matAdd(a, b!);
          break;
        case 1:
          m = matAdd(a, b!, sign: -1.0);
          break;
        case 2:
          m = matMul(a, b!);
          break;
        case 3:
          rows.add(ResultRow(label: 'دترمینان A', value: _fm(matDet(a)), big: true));
          break;
        case 4:
          final inv = matInverse(a);
          if (inv == null) {
            _fail('ماتریس وارون‌ناپذیر است (دترمینان صفر)');
            return;
          }
          m = inv;
          break;
        case 5:
          m = matTranspose(a);
          break;
        case 6:
          rows.add(ResultRow(label: 'اثر ماتریس (tr A)', value: _fm(matTrace(a)), big: true));
          break;
        case 7:
          rows.add(ResultRow(label: 'رتبه A', value: '${matRank(a)}', big: true));
          break;
        default:
          m = matScale(a, k!);
          break;
      }
      setState(() {
        _resMat = m;
        _resRows = rows;
        _err = null;
      });
    } on CalcError {
      _fail('ابعاد ماتریس‌ها برای این عملیات مناسب نیست (مثلاً دترمینان و وارون فقط برای ماتریس مربعی است)');
    }
  }

  String _vec(List<double> v) => '(${_fm(v[0])}, ${_fm(v[1])}, ${_fm(v[2])})';

  void _calcVec() {
    FocusScope.of(context).unfocus();
    final a = _readVec(_va);
    final b = _readVec(_vb);
    if (a == null || b == null) {
      _fail('مؤلفه‌های بردار نامعتبر است');
      return;
    }
    final na = vecNorm(a);
    final nb = vecNorm(b);
    final dot = vecDot(a, b);
    final cr = vecCross(a, b);
    final rows = <Widget>[
      ResultRow(label: 'ضرب داخلی A·B', value: _fm(dot), big: true),
      ResultRow(label: 'ضرب خارجی A×B', value: _vec(cr)),
      ResultRow(label: 'اندازه |A|', value: _fm(na)),
      ResultRow(label: 'اندازه |B|', value: _fm(nb)),
      ResultRow(label: 'مساحت متوازی‌الاضلاع |A×B|', value: _fm(vecNorm(cr))),
    ];
    if (na > 0 && nb > 0) {
      final c = math.max(-1.0, math.min(1.0, dot / (na * nb)));
      rows.add(ResultRow(label: 'زاویه بین دو بردار', value: '${_fm(math.acos(c) * 180 / math.pi)}°'));
      rows.add(ResultRow(label: 'تصویر A روی B', value: _fm(dot / nb)));
      rows.add(ResultRow(label: 'بردار یکه A', value: _vec(<double>[a[0] / na, a[1] / na, a[2] / na])));
    }
    setState(() {
      _resMat = null;
      _resRows = rows;
      _err = null;
    });
  }

  Widget _grid(List<TextEditingController> c, int rows, int cols) {
    return Column(
      children: <Widget>[
        for (var i = 0; i < rows; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: <Widget>[
                for (var j = 0; j < cols; j++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: CalcField(controller: c[i * 4 + j], label: '', hint: '0', expr: true, dense: true),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _matView(Mat m) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Column(
        children: <Widget>[
          for (final row in m)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  for (final v in row)
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(_fm(v), style: const TextStyle(color: kToolGold, fontSize: 17, fontWeight: FontWeight.w800)),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _vecInputs(String name, List<TextEditingController> c) {
    const axes = <String>['x', 'y', 'z'];
    return Row(
      children: <Widget>[
        SizedBox(width: 26, child: Text(name, style: const TextStyle(color: kTeal, fontWeight: FontWeight.w900, fontSize: 17))),
        for (var i = 0; i < 3; i++)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: CalcField(controller: c[i], label: axes[i], hint: '0', expr: true, dense: true),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[
      ChoiceRow(
        items: const <String>['ماتریس', 'بردار ۳بعدی'],
        index: _tab,
        small: false,
        onChanged: (i) => setState(() {
          _tab = i;
          _resMat = null;
          _resRows = <Widget>[];
          _err = null;
        }),
      ),
      _g8,
    ];
    if (_tab == 0) {
      children.addAll(<Widget>[
        ChoiceRow(items: _ops, index: _op, onChanged: (i) => setState(() => _op = i)),
        _g8,
        Card3D(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Wrap(
                spacing: 14,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  const Text('ماتریس A', style: TextStyle(color: kTeal, fontWeight: FontWeight.w900, fontSize: 15)),
                  Stepper3D(label: 'سطر', value: _ar, min: 1, max: 4, onChanged: (v) => setState(() => _ar = v)),
                  Stepper3D(label: 'ستون', value: _ac, min: 1, max: 4, onChanged: (v) => setState(() => _ac = v)),
                ],
              ),
              _g8,
              _grid(_a, _ar, _ac),
              if (_op <= 2) ...<Widget>[
                const Divider(color: Colors.white12, height: 22),
                Wrap(
                  spacing: 14,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    const Text('ماتریس B', style: TextStyle(color: kViolet, fontWeight: FontWeight.w900, fontSize: 15)),
                    Stepper3D(label: 'سطر', value: _br, min: 1, max: 4, onChanged: (v) => setState(() => _br = v)),
                    Stepper3D(label: 'ستون', value: _bc, min: 1, max: 4, onChanged: (v) => setState(() => _bc = v)),
                  ],
                ),
                _g8,
                _grid(_b, _br, _bc),
              ],
              if (_op == 8) ...<Widget>[
                const Divider(color: Colors.white12, height: 22),
                CalcField(controller: _k, label: 'عدد k', hint: '2', expr: true),
              ],
            ],
          ),
        ),
        _g12,
        ActionKey(label: 'محاسبه', onTap: _calc),
      ]);
    } else {
      children.addAll(<Widget>[
        Card3D(
          child: Column(
            children: <Widget>[
              _vecInputs('A', _va),
              _g12,
              _vecInputs('B', _vb),
            ],
          ),
        ),
        _g12,
        ActionKey(label: 'محاسبه', onTap: _calcVec),
      ]);
    }
    if (_err != null) children.add(ErrorNote(_err!));
    final rm = _resMat;
    if (rm != null || _resRows.isNotEmpty) {
      children.add(const SectionTitle('نتیجه'));
      children.add(
        Card3D(
          child: Column(
            children: <Widget>[
              if (rm != null) _matView(rm),
              ..._resRows,
            ],
          ),
        ),
      );
    }
    return ListView(
      padding: _kPad,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: children,
    );
  }
}

// ================================================================ مبناها

class BasePanel extends StatefulWidget {
  const BasePanel({super.key});

  @override
  State<BasePanel> createState() => _BasePanelState();
}

class _BasePanelState extends State<BasePanel> {
  static const List<int> _bitsList = <int>[8, 16, 32, 64];
  static const List<int> _baseList = <int>[2, 8, 10, 16];
  static const List<String> _ops = <String>[
    'تبدیل', '+', '−', '×', '÷', 'AND', 'OR', 'XOR', 'NAND', 'NOR', 'XNOR', 'NOT A', 'A << B', 'A >> B', //
  ];

  int _bits = 2;
  int _base = 2;
  int _op = 0;
  final TextEditingController _a = TextEditingController();
  final TextEditingController _b = TextEditingController();
  List<Widget> _res = <Widget>[];
  String? _err;

  @override
  void dispose() {
    _a.dispose();
    _b.dispose();
    super.dispose();
  }

  void _fail(String m) {
    setState(() {
      _err = m;
      _res = <Widget>[];
    });
  }

  String _group4(String s) {
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 4 == 0) b.write(' ');
      b.write(s[i]);
    }
    return b.toString();
  }

  void _setBase(int nb) {
    final bits = _bitsList[_bits];
    final old = _baseList[_base];
    final nw = _baseList[nb];
    for (final c in <TextEditingController>[_a, _b]) {
      final v = parseInBase(c.text, old, bits);
      if (v != null) c.text = toBase(v, nw, bits);
    }
    setState(() {
      _base = nb;
      _res = <Widget>[];
      _err = null;
    });
  }

  void _calc() {
    FocusScope.of(context).unfocus();
    final bits = _bitsList[_bits];
    final base = _baseList[_base];
    final a = parseInBase(_a.text, base, bits);
    if (a == null) {
      _fail('عدد A در این مبنا و عرض $bits بیت معتبر نیست');
      return;
    }
    var b = 0;
    final needB = _op != 0 && _op != 11;
    if (needB) {
      final pb = parseInBase(_b.text, base, bits);
      if (pb == null) {
        _fail('عدد B در این مبنا و عرض $bits بیت معتبر نیست');
        return;
      }
      b = pb;
    }
    int r;
    switch (_op) {
      case 0:
        r = a;
        break;
      case 1:
        r = a + b;
        break;
      case 2:
        r = a - b;
        break;
      case 3:
        r = a * b;
        break;
      case 4:
        if (b == 0) {
          _fail('تقسیم بر صفر');
          return;
        }
        r = a ~/ b;
        break;
      case 5:
        r = a & b;
        break;
      case 6:
        r = a | b;
        break;
      case 7:
        r = a ^ b;
        break;
      case 8:
        r = ~(a & b);
        break;
      case 9:
        r = ~(a | b);
        break;
      case 10:
        r = ~(a ^ b);
        break;
      case 11:
        r = ~a;
        break;
      case 12:
        if (b < 0 || b > 63) {
          _fail('مقدار جابه‌جایی باید بین ۰ تا ۶۳ باشد');
          return;
        }
        r = a << b;
        break;
      default:
        if (b < 0 || b > 63) {
          _fail('مقدار جابه‌جایی باید بین ۰ تا ۶۳ باشد');
          return;
        }
        r = a >> b;
        break;
    }
    final res = wrapBits(r, bits);
    final rows = <Widget>[
      ResultRow(label: 'دودویی (BIN)', value: _group4(toBase(res, 2, bits))),
      ResultRow(label: 'هشت‌هشتی (OCT)', value: toBase(res, 8, bits)),
      ResultRow(label: 'ده‌دهی (DEC)', value: '$res', big: true),
      ResultRow(label: 'شانزده‌شانزدهی (HEX)', value: toBase(res, 16, bits)),
    ];
    if (res < 0) {
      rows.add(ResultRow(label: 'DEC بدون علامت', value: BigInt.from(res).toUnsigned(bits).toString()));
    }
    setState(() {
      _res = rows;
      _err = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final needB = _op != 0 && _op != 11;
    return ListView(
      padding: _kPad,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: <Widget>[
        const Text('مبنای ورودی', style: TextStyle(color: Colors.white70, fontSize: 13)),
        ChoiceRow(
          items: const <String>['BIN ۲', 'OCT ۸', 'DEC ۱۰', 'HEX ۱۶'],
          index: _base,
          onChanged: _setBase,
        ),
        const Text('عرض کلمه', style: TextStyle(color: Colors.white70, fontSize: 13)),
        ChoiceRow(
          items: const <String>['۸ بیت', '۱۶ بیت', '۳۲ بیت', '۶۴ بیت'],
          index: _bits,
          onChanged: (i) => setState(() {
            _bits = i;
            _res = <Widget>[];
          }),
        ),
        const Text('عملیات', style: TextStyle(color: Colors.white70, fontSize: 13)),
        ChoiceRow(items: _ops, index: _op, onChanged: (i) => setState(() => _op = i)),
        _g8,
        Card3D(
          child: Column(
            children: <Widget>[
              CalcField(controller: _a, label: 'عدد A', hint: '0', upper: true),
              if (needB) ...<Widget>[
                _g8,
                CalcField(controller: _b, label: 'عدد B', hint: '0', upper: true),
              ],
            ],
          ),
        ),
        _g12,
        ActionKey(label: 'محاسبه', onTap: _calc),
        if (_err != null) ErrorNote(_err!),
        if (_res.isNotEmpty) ...<Widget>[
          const SectionTitle('نتیجه'),
          Card3D(child: Column(children: _res)),
        ],
      ],
    );
  }
}

// ================================================================ مشتق و انتگرال

class CalculusPanel extends StatefulWidget {
  const CalculusPanel({super.key});

  @override
  State<CalculusPanel> createState() => _CalculusPanelState();
}

class _CalculusPanelState extends State<CalculusPanel> {
  static const List<String> _ins = <String>[
    'x', '^', '(', ')', '+', '−', '×', '÷', 'sin(', 'cos(', 'tan(', 'ln(', 'e^(', '√(', 'π', 'abs(', //
  ];

  int _mode = 0;
  final TextEditingController _f = TextEditingController();
  final TextEditingController _x0 = TextEditingController();
  final TextEditingController _lo = TextEditingController();
  final TextEditingController _hi = TextEditingController();
  List<Widget> _res = <Widget>[];
  String? _err;

  @override
  void dispose() {
    _f.dispose();
    _x0.dispose();
    _lo.dispose();
    _hi.dispose();
    super.dispose();
  }

  void _fail(String m) {
    setState(() {
      _err = m;
      _res = <Widget>[];
    });
  }

  void _insert(String s) {
    final t = _f.text;
    final sel = _f.selection;
    final start = sel.start >= 0 ? sel.start : t.length;
    final end = sel.end >= 0 ? sel.end : t.length;
    _f.value = TextEditingValue(
      text: t.replaceRange(start, end, s),
      selection: TextSelection.collapsed(offset: start + s.length),
    );
  }

  double Function(double)? _makeFn() {
    final text = normDigits(_f.text).trim();
    if (text.isEmpty) return null;
    final vars = <String, Cx>{'x': Cx.zero};
    CalcParser? p;
    try {
      p = CalcParser(closeParens(text), deg: false, vars: vars);
    } on CalcError {
      return null;
    }
    final parser = p;
    return (double x) {
      vars['x'] = Cx(x);
      try {
        final r = parser.parse();
        return r.isReal ? r.re : double.nan;
      } on CalcError {
        return double.nan;
      }
    };
  }

  String _sig(double v, double scale) {
    if (v.abs() < 1e-11 * math.max(1.0, scale.abs())) return '0';
    return _fm(double.parse(v.toStringAsPrecision(10)));
  }

  void _calc() {
    FocusScope.of(context).unfocus();
    final fn = _makeFn();
    if (fn == null) {
      _fail('تابع نامعتبر است. مثال: sin(x)*x^2');
      return;
    }
    try {
      final out = <Widget>[];
      if (_mode == 0) {
        final x0 = evalRealExpr(_x0.text.trim().isEmpty ? '0' : _x0.text);
        if (x0 == null) {
          _fail('مقدار x₀ نامعتبر است');
          return;
        }
        final fx = fn(x0);
        if (!fx.isFinite) {
          _fail('تابع در این نقطه تعریف نشده است');
          return;
        }
        final d = numDerivative(fn, x0);
        final dd = double.parse(d.toStringAsPrecision(10));
        out.add(ResultRow(label: "f'(x₀) مشتق", value: _sig(d, fx), big: true));
        out.add(ResultRow(label: 'f(x₀)', value: _fm(fx)));
        out.add(ResultRow(label: 'شیب خط مماس', value: _sig(d, fx)));
        final c = fx - dd * x0;
        out.add(ResultRow(label: 'خط مماس', value: 'y = ${_fm(dd)}·x ${c < 0 ? '−' : '+'} ${_fm(c.abs())}'));
      } else {
        final lo = evalRealExpr(_lo.text.trim().isEmpty ? '0' : _lo.text);
        final hi = evalRealExpr(_hi.text.trim().isEmpty ? '1' : _hi.text);
        if (lo == null || hi == null) {
          _fail('حدود انتگرال نامعتبر است');
          return;
        }
        final v = numIntegrate(fn, lo, hi);
        out.add(ResultRow(label: 'مقدار انتگرال', value: _fm(double.parse(v.toStringAsPrecision(11))), big: true));
        if (hi != lo) {
          out.add(ResultRow(label: 'مقدار میانگین تابع', value: _fm(double.parse((v / (hi - lo)).toStringAsPrecision(11)))));
        }
      }
      setState(() {
        _res = out;
        _err = null;
      });
    } on CalcError {
      _fail('محاسبه ممکن نشد؛ تابع در این بازه یا نقطه تعریف‌نشده یا واگراست');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: _kPad,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: <Widget>[
        ChoiceRow(
          items: const <String>['مشتق f′(x)', 'انتگرال معین ∫f(x)dx'],
          index: _mode,
          small: false,
          onChanged: (i) => setState(() {
            _mode = i;
            _res = <Widget>[];
            _err = null;
          }),
        ),
        _g8,
        Card3D(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              CalcField(controller: _f, label: 'تابع f(x)', hint: 'sin(x)*x^2', expr: true),
              const SizedBox(height: 6),
              Wrap(
                children: <Widget>[
                  for (final s in _ins) Pill3D(label: s, small: true, onTap: () => _insert(s)),
                ],
              ),
              _g8,
              if (_mode == 0)
                CalcField(controller: _x0, label: 'نقطه x₀', hint: '0', expr: true)
              else
                Row(
                  children: <Widget>[
                    Expanded(child: CalcField(controller: _lo, label: 'حد پایین a', hint: '0', expr: true)),
                    const SizedBox(width: 8),
                    Expanded(child: CalcField(controller: _hi, label: 'حد بالا b', hint: 'pi', expr: true)),
                  ],
                ),
              const SizedBox(height: 8),
              const Text(
                'متغیر تابع x است و زاویه‌ها به رادیان محاسبه می‌شوند. ضرب را با * بنویسید: 2*x',
                style: TextStyle(color: Colors.white54, fontSize: 12),
              ),
            ],
          ),
        ),
        _g12,
        ActionKey(label: _mode == 0 ? 'مشتق بگیر' : 'انتگرال بگیر', onTap: _calc),
        if (_err != null) ErrorNote(_err!),
        if (_res.isNotEmpty) ...<Widget>[
          const SectionTitle('نتیجه'),
          Card3D(child: Column(children: _res)),
        ],
      ],
    );
  }
}

// ================================================================ آمار

class StatsPanel extends StatefulWidget {
  const StatsPanel({super.key});

  @override
  State<StatsPanel> createState() => _StatsPanelState();
}

class _StatsPanelState extends State<StatsPanel> {
  static const List<String> _models = <String>['خطی', 'درجه ۲', 'نمایی', 'توانی', 'لگاریتمی'];
  static const List<String> _dists = <String>['نرمال', 'دوجمله‌ای', 'پواسون'];

  int _tab = 0;
  int _model = 0;
  int _dist = 0;
  final TextEditingController _x = TextEditingController();
  final TextEditingController _y = TextEditingController();
  final TextEditingController _pred = TextEditingController();
  final List<TextEditingController> _d = List<TextEditingController>.generate(4, (_) => TextEditingController());
  List<Widget> _res = <Widget>[];
  String? _err;

  @override
  void dispose() {
    _x.dispose();
    _y.dispose();
    _pred.dispose();
    for (final c in _d) {
      c.dispose();
    }
    super.dispose();
  }

  void _fail(String m) {
    setState(() {
      _err = m;
      _res = <Widget>[];
    });
  }

  String _show(double v) => v.isNaN ? '—' : _fm(v);

  void _describe() {
    FocusScope.of(context).unfocus();
    final x = parseNumberList(_x.text);
    if (x == null || x.isEmpty) {
      _fail('داده‌ها را با فاصله، ویرگول یا خط جدید وارد کنید (فقط عدد)');
      return;
    }
    final items = describeData(x);
    setState(() {
      _res = <Widget>[for (final it in items) ResultRow(label: it.label, value: _show(it.value))];
      _err = null;
    });
  }

  void _regression() {
    FocusScope.of(context).unfocus();
    final x = parseNumberList(_x.text);
    final y = parseNumberList(_y.text);
    if (x == null || y == null || x.length < 2) {
      _fail('دو فهرست عددی X و Y را وارد کنید (حداقل ۲ جفت داده)');
      return;
    }
    if (x.length != y.length) {
      _fail('تعداد داده‌های X (${x.length}) و Y (${y.length}) برابر نیست');
      return;
    }
    try {
      final r = regress(x, y, _model);
      const names = <String>['a', 'b', 'c'];
      final rows = <Widget>[
        ResultRow(label: 'معادله', value: r.formula, big: true),
      ];
      for (var i = 0; i < r.coef.length; i++) {
        rows.add(ResultRow(label: 'ضریب ${names[i]}', value: _fm(r.coef[i])));
      }
      rows.add(ResultRow(label: 'ضریب همبستگی (r)', value: _fm(r.r)));
      rows.add(ResultRow(label: 'ضریب تعیین (R²)', value: _fm(r.r2)));
      final px = _pred.text.trim().isEmpty ? null : evalRealExpr(_pred.text);
      if (px != null) {
        final py = r.predict(px);
        rows.add(ResultRow(label: 'پیش‌بینی ŷ در x = ${_fm(px)}', value: py.isFinite ? _fm(py) : 'تعریف‌نشده'));
      }
      setState(() {
        _res = rows;
        _err = null;
      });
    } on CalcError {
      _fail('این مدل برای داده‌ها قابل محاسبه نیست (نمایی/توانی/لگاریتمی به مقدار مثبت نیاز دارند، و X نباید ثابت باشد)');
    }
  }

  double? _num(int i) => evalRealExpr(_d[i].text);

  int? _int(int i, int lo, int hi) {
    final v = _num(i);
    if (v == null || v != v.roundToDouble() || v < lo || v > hi) return null;
    return v.toInt();
  }

  void _distribution() {
    FocusScope.of(context).unfocus();
    final rows = <Widget>[];
    if (_dist == 0) {
      final mu = _num(0);
      final sg = _num(1);
      final x = _num(2);
      if (mu == null || sg == null || x == null || sg <= 0) {
        _fail('μ، σ (بزرگ‌تر از صفر) و x را وارد کنید');
        return;
      }
      rows.add(ResultRow(label: 'چگالی f(x)', value: _fm(normalPdf(x, mu, sg))));
      final c = normalCdf(x, mu, sg);
      rows.add(ResultRow(label: 'P(X ≤ x)', value: _fm(c), big: true));
      rows.add(ResultRow(label: 'P(X > x)', value: _fm(1 - c)));
      rows.add(ResultRow(label: 'z-score', value: _fm((x - mu) / sg)));
      final x2 = _d[3].text.trim().isEmpty ? null : _num(3);
      if (x2 != null) {
        rows.add(ResultRow(label: 'P(x ≤ X ≤ x دوم)', value: _fm((normalCdf(x2, mu, sg) - c).abs())));
      }
    } else if (_dist == 1) {
      final n = _int(0, 0, 200000);
      final p = _num(1);
      final k = _int(2, 0, 200000);
      if (n == null || p == null || k == null || p < 0 || p > 1) {
        _fail('n و k عدد صحیح و p بین ۰ و ۱ باشد');
        return;
      }
      rows.add(ResultRow(label: 'P(X = k)', value: _fm(binomPmf(n, p, k)), big: true));
      rows.add(ResultRow(label: 'P(X ≤ k)', value: _fm(binomCdf(n, p, k))));
      rows.add(ResultRow(label: 'P(X ≥ k)', value: _fm(k == 0 ? 1.0 : 1 - binomCdf(n, p, k - 1))));
      rows.add(ResultRow(label: 'میانگین (np)', value: _fm(n * p)));
      rows.add(ResultRow(label: 'واریانس (npq)', value: _fm(n * p * (1 - p))));
    } else {
      final lam = _num(0);
      final k = _int(1, 0, 200000);
      if (lam == null || lam < 0 || k == null) {
        _fail('λ نامنفی و k عدد صحیح نامنفی باشد');
        return;
      }
      rows.add(ResultRow(label: 'P(X = k)', value: _fm(poissonPmf(lam, k)), big: true));
      rows.add(ResultRow(label: 'P(X ≤ k)', value: _fm(poissonCdf(lam, k))));
      rows.add(ResultRow(label: 'P(X ≥ k)', value: _fm(k == 0 ? 1.0 : 1 - poissonCdf(lam, k - 1))));
      rows.add(ResultRow(label: 'میانگین و واریانس (λ)', value: _fm(lam)));
    }
    setState(() {
      _res = rows;
      _err = null;
    });
  }

  List<String> _distLabels() {
    if (_dist == 0) return const <String>['میانگین μ', 'انحراف معیار σ', 'x', 'x دوم (اختیاری)'];
    if (_dist == 1) return const <String>['n (تعداد آزمایش)', 'p (احتمال موفقیت)', 'k (تعداد موفقیت)'];
    return const <String>['λ (میانگین)', 'k (تعداد وقوع)'];
  }

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[
      ChoiceRow(
        items: const <String>['آمار توصیفی', 'رگرسیون', 'توزیع‌ها'],
        index: _tab,
        small: false,
        onChanged: (i) => setState(() {
          _tab = i;
          _res = <Widget>[];
          _err = null;
        }),
      ),
      _g8,
    ];
    if (_tab == 2) {
      final labels = _distLabels();
      children.add(ChoiceRow(
        items: _dists,
        index: _dist,
        onChanged: (i) => setState(() {
          _dist = i;
          _res = <Widget>[];
          _err = null;
          for (final c in _d) {
            c.clear();
          }
        }),
      ));
      children.add(_g8);
      children.add(
        Card3D(
          child: Column(
            children: <Widget>[
              for (var i = 0; i < labels.length; i++)
                Padding(
                  padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
                  child: CalcField(controller: _d[i], label: labels[i], expr: true),
                ),
            ],
          ),
        ),
      );
      children.add(_g12);
      children.add(ActionKey(label: 'محاسبه', onTap: _distribution));
    } else {
      children.add(
        Card3D(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              CalcField(controller: _x, label: _tab == 0 ? 'داده‌ها' : 'مقادیر X', hint: '12 15 9 20 15', lines: 3),
              if (_tab == 1) ...<Widget>[
                _g8,
                CalcField(controller: _y, label: 'مقادیر Y', hint: '30 41 22 55 40', lines: 3),
                _g8,
                const Text('مدل رگرسیون', style: TextStyle(color: Colors.white70, fontSize: 13)),
                ChoiceRow(items: _models, index: _model, onChanged: (i) => setState(() => _model = i)),
                CalcField(controller: _pred, label: 'پیش‌بینی ŷ برای x = (اختیاری)', expr: true),
              ],
            ],
          ),
        ),
      );
      children.add(_g12);
      children.add(ActionKey(label: _tab == 0 ? 'محاسبه آمار' : 'برازش', onTap: _tab == 0 ? _describe : _regression));
    }
    if (_err != null) children.add(ErrorNote(_err!));
    if (_res.isNotEmpty) {
      children.add(const SectionTitle('نتیجه'));
      children.add(Card3D(child: Column(children: _res)));
    }
    return ListView(
      padding: _kPad,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: children,
    );
  }
}

// ================================================================ واحدها

class UnitsPanel extends StatefulWidget {
  const UnitsPanel({super.key});

  @override
  State<UnitsPanel> createState() => _UnitsPanelState();
}

class _UnitsPanelState extends State<UnitsPanel> {
  int _cat = 0;
  int _from = 3;
  int _to = 4;
  final TextEditingController _v = TextEditingController(text: '1');

  @override
  void dispose() {
    _v.dispose();
    super.dispose();
  }

  void _setCat(int i) {
    setState(() {
      _cat = i;
      _from = 0;
      _to = math.min(1, kUnitCats[i].units.length - 1);
    });
  }

  Widget _drop(int value, UnitCat cat, ValueChanged<int> onChanged) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: const Color(0xff0b202c),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kToolGold.withValues(alpha: 0.3)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          isExpanded: true,
          value: value,
          dropdownColor: kToolCard,
          iconEnabledColor: kToolGold,
          style: const TextStyle(color: Colors.white, fontSize: 14.5),
          items: <DropdownMenuItem<int>>[
            for (var i = 0; i < cat.units.length; i++)
              DropdownMenuItem<int>(
                value: i,
                child: Text('${cat.units[i].name} (${cat.units[i].symbol})', overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cat = kUnitCats[_cat];
    final v = evalRealExpr(_v.text);
    final mainText = v == null ? '—' : _fm(convertUnits(cat, _from, _to, v));
    return ListView(
      padding: _kPad,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: <Widget>[
        Wrap(
          children: <Widget>[
            for (var i = 0; i < kUnitCats.length; i++)
              Pill3D(label: kUnitCats[i].name, icon: kUnitCats[i].icon, small: true, selected: i == _cat, onTap: () => _setCat(i)),
          ],
        ),
        _g8,
        Card3D(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              CalcField(controller: _v, label: 'مقدار', expr: true, onChanged: (_) => setState(() {})),
              _g8,
              _drop(_from, cat, (i) => setState(() => _from = i)),
              Center(
                child: IconButton(
                  tooltip: 'جابه‌جایی',
                  onPressed: () => setState(() {
                    final t = _from;
                    _from = _to;
                    _to = t;
                  }),
                  icon: const Icon(Icons.swap_vert_rounded, color: kToolGold, size: 28),
                ),
              ),
              _drop(_to, cat, (i) => setState(() => _to = i)),
              _g12,
              ResultRow(label: 'نتیجه', value: mainText, big: true),
            ],
          ),
        ),
        const SectionTitle('همه‌ی واحدها'),
        Card3D(
          child: Column(
            children: <Widget>[
              for (var i = 0; i < cat.units.length; i++)
                ResultRow(
                  label: '${cat.units[i].name} (${cat.units[i].symbol})',
                  value: v == null ? '—' : _fm(convertUnits(cat, _from, i, v)),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

// ================================================================ ثابت‌ها

class ConstantsPanel extends StatefulWidget {
  const ConstantsPanel({super.key, required this.onInsert});

  final void Function(String) onInsert;

  @override
  State<ConstantsPanel> createState() => _ConstantsPanelState();
}

class _ConstantsPanelState extends State<ConstantsPanel> {
  final TextEditingController _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _q.text.trim().toLowerCase();
    final list = <PhysConst>[
      for (final c in kConstants)
        if (q.isEmpty || c.name.contains(q) || c.symbol.toLowerCase().contains(q)) c,
    ];
    return ListView(
      padding: _kPad,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: <Widget>[
        CalcField(controller: _q, label: 'جستجوی ثابت (نام یا نماد)', expr: true, onChanged: (_) => setState(() {})),
        _g8,
        if (list.isEmpty) const ErrorNote('موردی پیدا نشد'),
        for (final c in list)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card3D(
              padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(c.name, style: const TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            '${c.symbol} = ${_fm(c.value)} ${c.unit}',
                            style: const TextStyle(color: kToolGold, fontSize: 14, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'کپی',
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: numForExpr(c.value)));
                      showToolSnack(context, 'کپی شد');
                    },
                    icon: const Icon(Icons.copy_rounded, color: Colors.white60, size: 20),
                  ),
                  IconButton(
                    tooltip: 'درج در ماشین‌حساب',
                    onPressed: () => widget.onInsert(numForExpr(c.value)),
                    icon: const Icon(Icons.input_rounded, color: kTeal, size: 22),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
