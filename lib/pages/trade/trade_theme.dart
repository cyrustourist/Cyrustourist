import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../groups/group_ui.dart';
import 'trade_texts.dart';

/// رنگ‌های زنده‌ی کلیدها: سبز، فیروزه‌ای، قرمز، زرد پررنگ
const List<Color> kKeyColors = <Color>[
  Color(0xff00e676),
  Color(0xff00e5ff),
  Color(0xffff1744),
  Color(0xffffd600),
];
const List<String> kKeyNames = <String>['th_green', 'th_turq', 'th_red', 'th_yellow'];

/// ست‌های رنگ شمع: [صعودی، نزولی]
const List<List<Color>> kCandleSets = <List<Color>>[
  <Color>[Color(0xff00e676), Color(0xffff1744)],
  <Color>[Color(0xff00e5ff), Color(0xffff1744)],
  <Color>[Color(0xff00e676), Color(0xffffd600)],
  <Color>[Color(0xff00e5ff), Color(0xffffd600)],
  <Color>[Color(0xff29e0ad), Color(0xffff5b6e)],
];
const List<String> kCandleNames = <String>['th_set_gr', 'th_set_tr', 'th_set_gy', 'th_set_ty', 'th_set_old'];

const List<double> _kFactor = <double>[0.46, 0.60, 0.72];
const List<double> _kMin = <double>[320, 420, 480];
const List<double> _kMax = <double>[480, 640, 780];

/// تنظیمات ظاهر صفحه‌ی ترید (رنگ کلیدها، رنگ شمع‌ها، فونت، اندازه‌ی نمودار). ذخیره می‌شود.
class TradeTheme extends ChangeNotifier {
  TradeTheme._();
  static final TradeTheme i = TradeTheme._();
  static const String _pref = 'cyrus_trade_theme_v1';

  int keyIdx = 0;
  int candleIdx = 0;
  bool bigFont = true;
  int sizeIdx = 1;
  bool _loaded = false;

  Color get key => kKeyColors[keyIdx];
  Color get onKey => key.computeLuminance() > 0.35 ? const Color(0xff04160f) : Colors.white;
  Color get up => kCandleSets[candleIdx][0];
  Color get down => kCandleSets[candleIdx][1];
  double get chipFont => bigFont ? 15.0 : 12.5;
  FontWeight get chipWeight => bigFont ? FontWeight.w900 : FontWeight.w700;
  double get chartFactor => _kFactor[sizeIdx];
  double get chartMin => _kMin[sizeIdx];
  double get chartMax => _kMax[sizeIdx];

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final p = await SharedPreferences.getInstance();
      final s = p.getString(_pref);
      if (s == null) return;
      final a = s.split(',');
      if (a.length < 4) return;
      final k = int.tryParse(a[0]) ?? 0;
      final c = int.tryParse(a[1]) ?? 0;
      final z = int.tryParse(a[3]) ?? 1;
      keyIdx = k.clamp(0, kKeyColors.length - 1).toInt();
      candleIdx = c.clamp(0, kCandleSets.length - 1).toInt();
      bigFont = a[2] == '1';
      sizeIdx = z.clamp(0, _kFactor.length - 1).toInt();
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _save() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_pref, '$keyIdx,$candleIdx,${bigFont ? 1 : 0},$sizeIdx');
    } catch (_) {}
  }

  void _apply() {
    notifyListeners();
    _save();
  }

  void setKey(int v) {
    keyIdx = v;
    _apply();
  }

  void setCandles(int v) {
    candleIdx = v;
    _apply();
  }

  void setBigFont(bool v) {
    bigFont = v;
    _apply();
  }

  void setSize(int v) {
    sizeIdx = v;
    _apply();
  }

  void reset() {
    keyIdx = 0;
    candleIdx = 0;
    bigFont = true;
    sizeIdx = 1;
    _apply();
  }
}

/// کلید انتخابی صفحه‌ی ترید: رنگ زنده و پُر وقتی روشن است، متن درشت و خوانا.
Widget tradeChip(String label, bool on, VoidCallback f) {
  final t = TradeTheme.i;
  return GestureDetector(
    onTap: f,
    behavior: HitTestBehavior.opaque,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      padding: EdgeInsets.symmetric(horizontal: t.bigFont ? 14 : 11, vertical: t.bigFont ? 9 : 7),
      decoration: BoxDecoration(
        color: on ? t.key : const Color(0xff10303f),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: on ? t.key : const Color(0xff3d7391), width: 1.2),
        boxShadow: on ? <BoxShadow>[BoxShadow(color: t.key.withValues(alpha: 0.45), blurRadius: 8)] : null,
      ),
      child: Text(
        label,
        style: TextStyle(color: on ? t.onKey : Colors.white, fontWeight: t.chipWeight, fontSize: t.chipFont, height: 1.1),
      ),
    ),
  );
}

/// برگه‌ی تنظیمات رنگ و اندازه (با پیش‌نمایش زنده)
Future<void> showTradeThemeSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: gPanel,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (_) => const _ThemeSheet(),
  );
}

class _ThemeSheet extends StatelessWidget {
  const _ThemeSheet();

  Widget _sec(String s) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Text(s, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w900)),
      );

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: gDir,
      child: AnimatedBuilder(
        animation: TradeTheme.i,
        builder: (context, _) {
          final t = TradeTheme.i;
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(children: [
                    Icon(Icons.palette_rounded, color: t.key, size: 24),
                    const SizedBox(width: 8),
                    Expanded(child: Text(TT.t('th_title'), style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900))),
                  ]),
                  const SizedBox(height: 12),
                  // پیش‌نمایش زنده
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: gBg, borderRadius: BorderRadius.circular(14), border: Border.all(color: gLine)),
                    child: Row(children: [
                      Expanded(
                        child: Wrap(spacing: 8, runSpacing: 8, children: [
                          tradeChip(TT.t('th_sample_on'), true, () {}),
                          tradeChip(TT.t('th_sample_off'), false, () {}),
                        ]),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(width: 96, height: 56, child: CustomPaint(painter: _MiniCandles(t.up, t.down))),
                    ]),
                  ),
                  _sec(TT.t('th_keys')),
                  Wrap(spacing: 10, runSpacing: 10, children: [
                    for (var i = 0; i < kKeyColors.length; i++)
                      GestureDetector(
                        onTap: () => t.setKey(i),
                        child: Container(
                          width: 84,
                          height: 48,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: kKeyColors[i],
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: t.keyIdx == i ? Colors.white : Colors.transparent, width: 3),
                          ),
                          child: Text(
                            TT.t(kKeyNames[i]),
                            style: TextStyle(
                              color: kKeyColors[i].computeLuminance() > 0.35 ? const Color(0xff04160f) : Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                  ]),
                  _sec(TT.t('th_candles')),
                  Wrap(spacing: 10, runSpacing: 10, children: [
                    for (var i = 0; i < kCandleSets.length; i++)
                      GestureDetector(
                        onTap: () => t.setCandles(i),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: const Color(0xff10303f),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: t.candleIdx == i ? t.key : const Color(0xff3d7391), width: t.candleIdx == i ? 2.4 : 1.2),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Container(width: 12, height: 22, decoration: BoxDecoration(color: kCandleSets[i][0], borderRadius: BorderRadius.circular(3))),
                            const SizedBox(width: 4),
                            Container(width: 12, height: 22, decoration: BoxDecoration(color: kCandleSets[i][1], borderRadius: BorderRadius.circular(3))),
                            const SizedBox(width: 8),
                            Text(TT.t(kCandleNames[i]), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13)),
                          ]),
                        ),
                      ),
                  ]),
                  _sec(TT.t('th_font')),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    tradeChip(TT.t('th_font_on'), t.bigFont, () => t.setBigFont(true)),
                    tradeChip(TT.t('th_font_off'), !t.bigFont, () => t.setBigFont(false)),
                  ]),
                  _sec(TT.t('th_size')),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    tradeChip(TT.t('th_s0'), t.sizeIdx == 0, () => t.setSize(0)),
                    tradeChip(TT.t('th_s1'), t.sizeIdx == 1, () => t.setSize(1)),
                    tradeChip(TT.t('th_s2'), t.sizeIdx == 2, () => t.setSize(2)),
                  ]),
                  const SizedBox(height: 18),
                  Center(
                    child: TextButton(
                      onPressed: t.reset,
                      child: Text(TT.t('th_reset'), style: const TextStyle(color: gMuted, fontWeight: FontWeight.w800)),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _MiniCandles extends CustomPainter {
  _MiniCandles(this.up, this.down);
  final Color up, down;

  // (باز، بالا، پایین، بسته) در بازه‌ی ۰..۱
  static const List<List<double>> _k = <List<double>>[
    <double>[0.55, 0.62, 0.40, 0.45],
    <double>[0.45, 0.52, 0.30, 0.34],
    <double>[0.34, 0.50, 0.30, 0.46],
    <double>[0.46, 0.66, 0.44, 0.62],
    <double>[0.62, 0.72, 0.52, 0.56],
    <double>[0.56, 0.84, 0.54, 0.80],
    <double>[0.80, 0.92, 0.70, 0.74],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final step = size.width / _k.length;
    double y(double v) => size.height - v * size.height;
    for (var i = 0; i < _k.length; i++) {
      final k = _k[i];
      final isUp = k[3] >= k[0];
      final col = isUp ? up : down;
      final x = step * i + step / 2;
      canvas.drawLine(Offset(x, y(k[1])), Offset(x, y(k[2])), Paint()..color = col..strokeWidth = 1.4);
      final top = y(isUp ? k[3] : k[0]);
      final bot = y(isUp ? k[0] : k[3]);
      canvas.drawRect(Rect.fromLTRB(x - step * 0.3, top, x + step * 0.3, bot < top + 1 ? top + 1 : bot), Paint()..color = col);
    }
  }

  @override
  bool shouldRepaint(covariant _MiniCandles o) => o.up != up || o.down != down;
}
