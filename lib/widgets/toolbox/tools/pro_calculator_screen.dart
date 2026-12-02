import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'calc/calc_engine.dart';
import 'calc/calc_panels.dart';
import 'calc/calc_ui.dart';
import 'tool_ui.dart';

/// ===============================================================
/// ماشین حساب مهندسی پیشرفته — جعبه ابزار سایروس توریست
///
/// • بدون هیچ پکیج اضافه (موتور اختصاصی در پوشه‌ی calc)
/// • علمی: مثلثاتی و هیپربولیک (و معکوس‌ها)، ln، log، توان، ریشه، فاکتوریل
/// • اعداد مختلط (i)، nCr، nPr، ب.م.م، ک.م.م، mod، کسر، نمایش SCI و ENG
/// • معادلات تا درجه ۴ و دستگاه ۲ تا ۴ مجهول، ماتریس و بردار
/// • مبناهای ۲/۸/۱۰/۱۶ و عملیات بیتی، مشتق و انتگرال، آمار و رگرسیون
/// • تبدیل واحد، ثابت‌های فیزیکی، حافظه، Ans و تاریخچه‌ی ماندگار
/// • دکمه‌های سه‌بعدی، چیدمان عمودی و افقی
/// ===============================================================

class ProCalculatorScreen extends StatefulWidget {
  const ProCalculatorScreen({super.key});

  @override
  State<ProCalculatorScreen> createState() => _ProCalculatorScreenState();
}

class _ProCalculatorScreenState extends State<ProCalculatorScreen> {
  static const String _kHistKey = 'pro_calc_history';
  static const String _kMemKey = 'pro_calc_mem';
  static const String _kMemImKey = 'pro_calc_mem_im';
  static const String _kDegKey = 'pro_calc_deg';
  static const String _kFmtKey = 'pro_calc_fmt';
  static const String _kPolarKey = 'pro_calc_polar';

  static const List<String> _fmtNames = <String>['AUTO', 'SCI', 'ENG'];
  static const List<String> _modeNames = <String>[
    'ماشین‌حساب', 'معادله', 'ماتریس', 'مبنا', 'مشتق و انتگرال', 'آمار', 'واحدها', 'ثابت‌ها', //
  ];
  static const List<IconData> _modeIcons = <IconData>[
    Icons.calculate,
    Icons.superscript,
    Icons.grid_on,
    Icons.memory,
    Icons.show_chart,
    Icons.bar_chart,
    Icons.swap_horiz,
    Icons.science,
  ];

  String _expr = '';
  String _pv = '0';
  String? _frac;
  bool _justEvaluated = false;
  bool _isError = false;
  Cx _ans = Cx.zero;
  Cx _mem = Cx.zero;
  bool _hasMem = false;
  bool _deg = true;
  bool _sci = true;
  bool _inv = false;
  bool _polar = false;
  int _fmt = 0;
  int _page = 0;
  int _mode = 0;
  bool _land = false;
  List<String> _history = <String>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final h = p.getStringList(_kHistKey);
      final m = p.getDouble(_kMemKey);
      final mi = p.getDouble(_kMemImKey);
      final d = p.getBool(_kDegKey);
      final f = p.getInt(_kFmtKey);
      final pl = p.getBool(_kPolarKey);
      if (!mounted) return;
      setState(() {
        if (h != null) _history = h;
        if (m != null) {
          _mem = Cx(m, mi ?? 0.0);
          _hasMem = true;
        }
        if (d != null) _deg = d;
        if (f != null && f >= 0 && f < 3) _fmt = f;
        if (pl != null) _polar = pl;
      });
    } catch (_) {}
  }

  Future<void> _saveHistory() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setStringList(_kHistKey, _history);
    } catch (_) {}
  }

  Future<void> _saveMem() async {
    try {
      final p = await SharedPreferences.getInstance();
      if (_hasMem) {
        await p.setDouble(_kMemKey, _mem.re);
        await p.setDouble(_kMemImKey, _mem.im);
      } else {
        await p.remove(_kMemKey);
        await p.remove(_kMemImKey);
      }
    } catch (_) {}
  }

  Future<void> _saveSettings() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(_kDegKey, _deg);
      await p.setInt(_kFmtKey, _fmt);
      await p.setBool(_kPolarKey, _polar);
    } catch (_) {}
  }

  // ------------------------------------------------------------ محاسبه

  String _show(Cx v, {bool group = true}) => fmtCx(v, mode: _fmt, polar: _polar, deg: _deg, group: group);

  Cx _eval(String e) => CalcParser(closeParens(e), deg: _deg, ans: _ans).parse();

  void _recompute() {
    if (_justEvaluated) {
      if (!_isError) {
        _pv = _show(_ans);
        _frac = _ans.isReal ? toFraction(_ans.re) : null;
      }
      return;
    }
    if (_expr.isEmpty) {
      _pv = '0';
      _frac = null;
      _isError = false;
      return;
    }
    try {
      final r = _eval(_expr);
      _pv = _show(r);
      _frac = r.isReal ? toFraction(r.re) : null;
      _isError = false;
    } on CalcError catch (e) {
      if (!e.syntax) {
        _pv = 'خطا';
        _frac = null;
        _isError = true;
      }
      // عبارت ناقص → آخرین پیش‌نمایش معتبر می‌ماند
    }
  }

  void _apply(VoidCallback f) {
    setState(() {
      f();
      _recompute();
    });
  }

  // ------------------------------------------------------------ ورودی

  static const String _ops = '+-×÷^';

  void _startFresh() {
    if (_justEvaluated) {
      _expr = '';
      _justEvaluated = false;
    }
    _isError = false;
  }

  void _append(String s) {
    _startFresh();
    _expr += s;
  }

  void _digit(String d) {
    _startFresh();
    if (d == '.') {
      var i = _expr.length - 1;
      var seg = '';
      while (i >= 0 && (RegExp(r'[0-9.]').hasMatch(_expr[i]))) {
        seg = _expr[i] + seg;
        i--;
      }
      if (seg.contains('.')) return;
      _expr += seg.isEmpty ? '0.' : '.';
      return;
    }
    _expr += d;
  }

  void _operator(String op) {
    if (_justEvaluated) {
      if (_isError) return;
      _expr = plainCx(_ans);
      _justEvaluated = false;
    }
    if (_expr.isEmpty) {
      if (op == '-') _expr = '-';
      return;
    }
    final last = _expr[_expr.length - 1];
    if (last == '(' || last == ',') {
      if (op == '-') _expr += op;
      return;
    }
    if (_ops.contains(last)) {
      if (op == '-' && (last == '×' || last == '÷' || last == '^')) {
        _expr += op;
      } else if (_expr.length == 1) {
        if (op == '-') _expr = '-';
      } else {
        _expr = _expr.substring(0, _expr.length - 1) + op;
      }
      return;
    }
    _expr += op;
  }

  void _postfixKey(String s) {
    if (_justEvaluated && !_isError) {
      _expr = plainCx(_ans);
      _justEvaluated = false;
    }
    if (_expr.isEmpty) return;
    final last = _expr[_expr.length - 1];
    if (_ops.contains(last) || last == '(' || last == ',') return;
    _expr += s;
  }

  void _backspace() {
    _justEvaluated = false;
    _isError = false;
    if (_expr.isEmpty) return;
    final m = RegExp(r'([a-z]+|√)\($').firstMatch(_expr);
    if (m != null) {
      _expr = _expr.substring(0, m.start);
    } else if (_expr.endsWith('ans')) {
      _expr = _expr.substring(0, _expr.length - 3);
    } else {
      _expr = _expr.substring(0, _expr.length - 1);
    }
  }

  void _negate() {
    if (_justEvaluated && _isError) return;
    _justEvaluated = false;
    if (_expr.isEmpty) {
      _expr = '-';
      return;
    }
    if (_expr.startsWith('-(') && _expr.endsWith(')')) {
      _expr = _expr.substring(2, _expr.length - 1);
    } else {
      _expr = '-(${closeParens(_expr)})';
    }
  }

  void _equals() {
    if (_expr.isEmpty || _justEvaluated) return;
    try {
      final r = _eval(_expr);
      final text = _show(r);
      _history.insert(0, '${closeParens(_expr)}\t$text');
      if (_history.length > 60) _history = _history.sublist(0, 60);
      _ans = r;
      _pv = text;
      _isError = false;
      _justEvaluated = true;
      _saveHistory();
    } on CalcError {
      _pv = 'خطا';
      _isError = true;
      _justEvaluated = true;
    }
  }

  Cx _currentValue() {
    if (_justEvaluated) return _isError ? Cx.zero : _ans;
    if (_expr.isEmpty) return Cx.zero;
    try {
      return _eval(_expr);
    } on CalcError {
      return Cx.zero;
    }
  }

  void _key(String k) {
    HapticFeedback.selectionClick();
    _apply(() {
      switch (k) {
        case 'AC':
          _expr = '';
          _justEvaluated = false;
          _isError = false;
          return;
        case '⌫':
          _backspace();
          return;
        case '=':
          _equals();
          return;
        case '±':
          _negate();
          return;
        case '%':
        case '!':
          _postfixKey(k);
          return;
        case '+':
        case '-':
        case '×':
        case '÷':
        case '^':
          _operator(k);
          return;
        case 'MC':
          _hasMem = false;
          _mem = Cx.zero;
          _saveMem();
          return;
        case 'MR':
          if (_hasMem) _append(plainCx(_mem));
          return;
        case 'M+':
          _mem = (_hasMem ? _mem : Cx.zero) + _currentValue();
          _hasMem = true;
          _saveMem();
          return;
        case 'M−':
          _mem = (_hasMem ? _mem : Cx.zero) - _currentValue();
          _hasMem = true;
          _saveMem();
          return;
        case 'DEG':
          _deg = !_deg;
          _saveSettings();
          return;
        case 'INV':
          _inv = !_inv;
          return;
        case 'PAGE':
          _page = (_page + 1) % 3;
          return;
      }
      if (k == '.' || (k.length == 1 && RegExp(r'[0-9]').hasMatch(k))) {
        _digit(k);
      } else {
        _append(k); // توابع، ثابت‌ها، پرانتز
      }
    });
  }

  void _cycleFmt() {
    HapticFeedback.selectionClick();
    _apply(() {
      _fmt = (_fmt + 1) % 3;
      _saveSettings();
    });
  }

  void _togglePolar() {
    HapticFeedback.selectionClick();
    _apply(() {
      _polar = !_polar;
      _saveSettings();
    });
  }

  void _insertConstant(String t) {
    HapticFeedback.selectionClick();
    setState(() {
      _startFresh();
      if (_expr.isNotEmpty && RegExp(r'([0-9.)πei]|ans)$').hasMatch(_expr)) _expr += '×';
      _expr += t;
      _mode = 0;
      _recompute();
    });
  }

  // ------------------------------------------------------------ کپی و تاریخچه

  void _copyResult() {
    if (_isError) return;
    final v = _justEvaluated ? _ans : _currentValue();
    Clipboard.setData(ClipboardData(text: fmtCx(v, group: false)));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          duration: Duration(seconds: 1),
          content: Text('نتیجه کپی شد', textAlign: TextAlign.center),
        ),
      );
  }

  void _openHistory() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: kToolCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: StatefulBuilder(
            builder: (ctx, setS) {
              return ConstrainedBox(
                constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.75),
                child: SafeArea(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
                        child: Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'تاریخچهٔ محاسبات',
                                style: TextStyle(color: kToolGold, fontWeight: FontWeight.w900, fontSize: 17),
                              ),
                            ),
                            if (_history.isNotEmpty)
                              TextButton.icon(
                                onPressed: () {
                                  setState(() => _history = <String>[]);
                                  _saveHistory();
                                  setS(() {});
                                },
                                icon: const Icon(Icons.delete_outline_rounded, color: kRed, size: 20),
                                label: const Text('پاک کردن', style: TextStyle(color: kRed)),
                              ),
                          ],
                        ),
                      ),
                      if (_history.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(32),
                          child: Text('هنوز محاسبه‌ای ثبت نشده است', style: TextStyle(color: Colors.white54)),
                        )
                      else
                        Flexible(
                          child: ListView.separated(
                            shrinkWrap: true,
                            padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                            itemCount: _history.length,
                            separatorBuilder: (_, __) => const Divider(height: 1, color: Colors.white12),
                            itemBuilder: (_, i) {
                              final parts = _history[i].split('\t');
                              final e = parts.first;
                              final r = parts.length > 1 ? parts[1] : '';
                              return InkWell(
                                onTap: () {
                                  Navigator.of(sheetCtx).pop();
                                  _apply(() {
                                    _expr = e;
                                    _justEvaluated = false;
                                    _isError = false;
                                    _mode = 0;
                                  });
                                },
                                onLongPress: () {
                                  Clipboard.setData(ClipboardData(text: r.replaceAll(',', '')));
                                },
                                child: Directionality(
                                  textDirection: TextDirection.ltr,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        Text(e, style: const TextStyle(color: Colors.white60, fontSize: 14)),
                                        const SizedBox(height: 2),
                                        Text(
                                          '= $r',
                                          style: const TextStyle(color: kToolGold, fontSize: 20, fontWeight: FontWeight.w800),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  // ------------------------------------------------------------ نمایشگر

  Widget _badge(String t, Color c, VoidCallback? onTap) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.only(right: 6),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: c.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: c.withValues(alpha: 0.5)),
        ),
        child: Text(t, style: TextStyle(color: c, fontSize: 11, fontWeight: FontWeight.w800)),
      ),
    );
  }

  Widget _display() {
    return LayoutBuilder(
      builder: (context, c) {
        final h = c.maxHeight;
        final big = (h * 0.34).clamp(22.0, 42.0).toDouble();
        final compact = h < 92;
        return Container(
          padding: EdgeInsets.fromLTRB(14, compact ? 4 : 8, 14, compact ? 4 : 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xff10303f), Color(0xff08171f)],
            ),
            border: Border.all(color: kToolGold.withValues(alpha: 0.35), width: 1.2),
            boxShadow: const [
              BoxShadow(color: Color(0xaa000000), blurRadius: 16, offset: Offset(0, 8)),
              BoxShadow(color: Color(0x22ffd76a), blurRadius: 18),
            ],
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      gradient: const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.center,
                        colors: [Color(0x18ffffff), Color(0x00ffffff)],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Row(
                      children: [
                        _badge(_deg ? 'DEG' : 'RAD', kToolGold, () => _key('DEG')),
                        _badge(_fmtNames[_fmt], kTeal, _cycleFmt),
                        _badge(_polar ? 'r∠θ' : 'a+bi', kViolet, _togglePolar),
                        if (_hasMem) _badge('M', kViolet, null),
                        if (_inv) _badge('INV', kRed, null),
                      ],
                    ),
                    Expanded(
                      child: Align(
                        alignment: Alignment.bottomRight,
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          reverse: true,
                          child: Text(
                            _expr.isEmpty ? ' ' : _expr,
                            maxLines: 1,
                            style: const TextStyle(color: Colors.white70, fontSize: 19),
                          ),
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: _copyResult,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          _pv,
                          maxLines: 1,
                          style: TextStyle(
                            color: _isError ? kRed : kToolGold,
                            fontSize: big,
                            fontWeight: FontWeight.w900,
                            shadows: const [Shadow(color: Color(0x66ffd76a), blurRadius: 10)],
                          ),
                        ),
                      ),
                    ),
                    if (_frac != null && !compact)
                      Text(
                        '≈ $_frac',
                        style: const TextStyle(color: kTeal, fontSize: 13, fontWeight: FontWeight.w700),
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

  // ------------------------------------------------------------ کلیدها

  Widget _k(
    String label, {
    String? send,
    Color color = kKeyNum,
    Color fg = Colors.white,
    double size = 21,
    bool bold = false,
    bool active = false,
  }) {
    return Expanded(
      child: Key3D(
        label: label,
        color: color,
        fg: fg,
        size: size,
        bold: bold,
        active: active,
        depth: _land ? 3.5 : 5,
        onTap: () => _key(send ?? label),
      ),
    );
  }

  Widget _fn(String label, {String? send}) => _k(label, send: send, color: kKeyFn, fg: kTeal, size: 15, bold: true);

  Widget _row(List<Widget> kids) => Expanded(child: Row(children: kids));

  Widget _memRow() {
    return _row([
      _k('MC', color: kKeyMem, fg: kViolet, size: 15, bold: true),
      _k('MR', color: kKeyMem, fg: kViolet, size: 15, bold: true),
      _k('M+', color: kKeyMem, fg: kViolet, size: 15, bold: true),
      _k('M−', color: kKeyMem, fg: kViolet, size: 15, bold: true),
      _k(_deg ? 'DEG' : 'RAD', send: 'DEG', color: kKeyMem, fg: kToolGold, size: 15, bold: true),
      _k('${_page + 1}/3', send: 'PAGE', color: kKeyMem, fg: kToolGold, size: 14, bold: true),
    ]);
  }

  List<Widget> _sciRows() {
    final inv = _inv;
    final invKey = _k('INV', color: inv ? kKeyGold : kKeyFn, fg: inv ? kToolBg : kToolGold, size: 15, bold: true, active: inv);
    if (_page == 0) {
      return [
        _row([
          _fn(inv ? 'sin⁻¹' : 'sin', send: inv ? 'asin(' : 'sin('),
          _fn(inv ? 'cos⁻¹' : 'cos', send: inv ? 'acos(' : 'cos('),
          _fn(inv ? 'tan⁻¹' : 'tan', send: inv ? 'atan(' : 'tan('),
          _fn(inv ? 'eˣ' : 'ln', send: inv ? 'exp(' : 'ln('),
          _fn(inv ? '10ˣ' : 'log', send: inv ? '10^' : 'log('),
        ]),
        _row([
          _fn(inv ? '³√' : '√', send: inv ? 'cbrt(' : '√('),
          _fn(inv ? 'x³' : 'x²', send: inv ? '^3' : '^2'),
          inv ? _fn('|x|', send: 'abs(') : _fn('xʸ', send: '^'),
          _fn('n!', send: '!'),
          _fn('Ans', send: 'ans'),
        ]),
        _row([invKey, _fn('π'), _fn('e'), _fn('('), _fn(')'), _fn(',')]),
      ];
    }
    if (_page == 1) {
      return [
        _row([
          _fn(inv ? 'sinh⁻¹' : 'sinh', send: inv ? 'asinh(' : 'sinh('),
          _fn(inv ? 'cosh⁻¹' : 'cosh', send: inv ? 'acosh(' : 'cosh('),
          _fn(inv ? 'tanh⁻¹' : 'tanh', send: inv ? 'atanh(' : 'tanh('),
          _fn('abs', send: 'abs('),
          _fn('exp', send: 'exp('),
        ]),
        _row([
          _fn('nCr', send: 'ncr('),
          _fn('nPr', send: 'npr('),
          _fn('gcd', send: 'gcd('),
          _fn('lcm', send: 'lcm('),
          _fn('mod', send: 'mod('),
        ]),
        _row([invKey, _fn('i'), _fn('EXP', send: 'E'), _fn('('), _fn(')'), _fn(',')]),
      ];
    }
    return [
      _row([
        _fn('Re', send: 're('),
        _fn('Im', send: 'im('),
        _fn('arg', send: 'arg('),
        _fn('conj', send: 'conj('),
        _fn('⌊x⌋', send: 'floor('),
      ]),
      _row([
        _fn('⌈x⌉', send: 'ceil('),
        _fn('round', send: 'round('),
        _fn('atan2', send: 'atan2('),
        _fn('logb', send: 'logb('),
        _fn('x⁻¹', send: '^(-1)'),
      ]),
      _row([invKey, _fn('i'), _fn('EXP', send: 'E'), _fn('('), _fn(')'), _fn(',')]),
    ];
  }

  List<Widget> _padRows() {
    return [
      _row([
        _k('AC', color: kKeyAc, fg: kRed, bold: true),
        _k('⌫', color: kKeyOp, fg: kToolGold),
        _k('%', color: kKeyOp, fg: kToolGold),
        _k('÷', color: kKeyOp, fg: kToolGold, size: 26),
      ]),
      _row([_k('7'), _k('8'), _k('9'), _k('×', color: kKeyOp, fg: kToolGold, size: 26)]),
      _row([_k('4'), _k('5'), _k('6'), _k('−', send: '-', color: kKeyOp, fg: kToolGold, size: 26)]),
      _row([_k('1'), _k('2'), _k('3'), _k('+', color: kKeyOp, fg: kToolGold, size: 26)]),
      _row([
        _k('±', color: kKeyNum, fg: kToolGold),
        _k('0'),
        _k('.'),
        _k('=', color: kKeyGold, fg: kToolBg, size: 28, bold: true),
      ]),
    ];
  }

  Widget _calcView() {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 2, 10, 10),
        child: _land
            ? Row(
                children: [
                  Expanded(
                    flex: 6,
                    child: Column(
                      children: [
                        Expanded(flex: 2, child: _display()),
                        const SizedBox(height: 4),
                        _memRow(),
                        ..._sciRows(),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(flex: 4, child: Column(children: _padRows())),
                ],
              )
            : Column(
                children: [
                  Expanded(flex: 3, child: _display()),
                  const SizedBox(height: 6),
                  _memRow(),
                  if (_sci) ..._sciRows(),
                  ..._padRows(),
                ],
              ),
      ),
    );
  }

  Widget _modeBar() {
    return SizedBox(
      height: 50,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        children: [
          for (var i = 0; i < _modeNames.length; i++)
            Pill3D(
              label: _modeNames[i],
              icon: _modeIcons[i],
              selected: i == _mode,
              onTap: () {
                HapticFeedback.selectionClick();
                FocusManager.instance.primaryFocus?.unfocus();
                setState(() => _mode = i);
              },
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    _land = MediaQuery.of(context).orientation == Orientation.landscape;
    return ToolScaffold(
      title: 'ماشین حساب مهندسی پیشرفته',
      actions: [
        IconButton(
          tooltip: 'تاریخچه',
          icon: const Icon(Icons.history_rounded),
          onPressed: _openHistory,
        ),
        if (_mode == 0 && !_land)
          IconButton(
            tooltip: _sci ? 'حالت ساده' : 'حالت علمی',
            icon: Icon(_sci ? Icons.unfold_less_rounded : Icons.functions_rounded),
            onPressed: () => setState(() => _sci = !_sci),
          ),
      ],
      body: Column(
        children: [
          _modeBar(),
          Expanded(
            child: IndexedStack(
              index: _mode,
              sizing: StackFit.expand,
              children: [
                _calcView(),
                const EquationPanel(),
                const MatrixPanel(),
                const BasePanel(),
                const CalculusPanel(),
                const StatsPanel(),
                const UnitsPanel(),
                ConstantsPanel(onInsert: _insertConstant),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
