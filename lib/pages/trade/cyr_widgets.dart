import 'package:flutter/material.dart';

import '../groups/group_ui.dart';
import 'cyr_coin_info_page.dart';
import 'cyr_market.dart';
import 'trade_texts.dart';

/// عکس رسمی سکه‌ی CYR (assets/images/cyr_coin.webp، ۲۵۶×۲۵۶ و حدود ۲۸ کیلوبایت).
/// اگر فایل عکس پیدا نشد، همان طرح گرادیانی قبلی نمایش داده می‌شود.
class CyrCoin extends StatelessWidget {
  const CyrCoin({super.key, this.size = 56});
  final double size;

  static const String asset = 'assets/images/cyr_coin.webp';

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final px = (size * dpr).round().clamp(32, 256);
    return SizedBox(
      width: size,
      height: size,
      child: Image.asset(
        asset,
        width: size,
        height: size,
        cacheWidth: px,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, __, ___) => _fallback(),
      ),
    );
  }

  Widget _fallback() {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const RadialGradient(center: Alignment(-0.35, -0.4), colors: [Color(0xfffff3a8), Color(0xfff5b82e), Color(0xffb9770e)], stops: [0, 0.55, 1]),
        border: Border.all(color: const Color(0xffffd978), width: size * 0.05),
        boxShadow: [BoxShadow(color: const Color(0xfff5b82e).withValues(alpha: 0.35), blurRadius: size * 0.25)],
      ),
      child: Container(
        width: size * 0.78,
        height: size * 0.78,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: const Color(0xffc68a1a), width: size * 0.02)),
        child: Text('CYR', style: TextStyle(color: const Color(0xff7a4a00), fontWeight: FontWeight.w900, fontSize: size * 0.27)),
      ),
    );
  }
}

/// کارت قیمت زنده‌ی CYR (بالای گردونه‌ی شانس): دلار و تومان.
class CyrPriceCard extends StatefulWidget {
  const CyrPriceCard({super.key});
  @override
  State<CyrPriceCard> createState() => _CyrPriceCardState();
}

class _CyrPriceCardState extends State<CyrPriceCard> {
  final CyrMarket m = CyrMarket.instance;

  @override
  void initState() {
    super.initState();
    m.addListener(_u);
    m.start();
  }

  void _u() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    m.removeListener(_u);
    m.stop();
    super.dispose();
  }

  Widget _analysisLine(CyrAnalysis a) {
    final up = a.trend > 0, down = a.trend < 0;
    final col = up ? gTeal : (down ? const Color(0xffff5b6e) : gMuted);
    final label = up ? 'صعودی' : (down ? 'نزولی' : 'ثابت');
    final arrow = up ? '▲' : (down ? '▼' : '■');
    final sign = a.changePct >= 0 ? '+' : '';
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Text('$arrow تحلیل سبک: $label · $sign${a.changePct.toStringAsFixed(2)}٪ · نوسان ${a.volPct.toStringAsFixed(2)}٪', style: TextStyle(color: col, fontSize: 11.5, fontWeight: FontWeight.w700)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CyrCoinInfoPage())),
      child: Container(
      margin: const EdgeInsets.only(top: 12, bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(20), border: Border.all(color: gLine, width: 1.4)),
      child: Row(
        children: [
          const CyrCoin(size: 38),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Text(TT.t('g_live'), style: TextStyle(color: gMuted, fontSize: 12.5)),
                  const SizedBox(width: 6),
                  Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: m.live ? gTeal : gMuted)),
                ]),
                const SizedBox(height: 2),
                Text(CyrMarket.usd(m.cyrUsd), textDirection: TextDirection.ltr, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
                Text('≈ ${CyrMarket.toman(m.cyrTomanEach)}', style: const TextStyle(color: gMuted, fontSize: 12.5)),
                if (m.analysis != null) _analysisLine(m.analysis!),
              ],
            ),
          ),
          Icon(gDir == TextDirection.rtl ? Icons.chevron_left_rounded : Icons.chevron_right_rounded, color: gMuted),
        ],
      ),
    ));
  }
}

/// خط ارزش دلاری و تومانی موجودی، زیر تعداد سکه در کارت اصلی.
class CyrBalanceFiat extends StatefulWidget {
  const CyrBalanceFiat({super.key, required this.coins});
  final int coins;
  @override
  State<CyrBalanceFiat> createState() => _CyrBalanceFiatState();
}

class _CyrBalanceFiatState extends State<CyrBalanceFiat> {
  final CyrMarket m = CyrMarket.instance;

  @override
  void initState() {
    super.initState();
    m.addListener(_u);
    m.start();
  }

  void _u() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    m.removeListener(_u);
    m.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Text('≈ ${CyrMarket.usd(m.usdOf(widget.coins))}  ·  ≈ ${CyrMarket.toman(m.tomanOf(widget.coins))}', style: const TextStyle(color: gMuted, fontSize: 12.5));
  }
}
