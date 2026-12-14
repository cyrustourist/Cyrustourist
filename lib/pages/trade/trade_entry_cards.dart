import 'package:flutter/material.dart';

import '../groups/group_ui.dart';
import 'stake_page.dart';
import 'trade_hub_page.dart';
import 'trade_texts.dart';

/// دو کارت ورودی برای صفحه‌ی «بازی و سرگرمی»: استیک سکه و ترید آزمایشی.
/// تنها نقطه‌ی اتصال به بقیه‌ی اپ همین ویجت است (یک خط در games_hub_page.dart).
class TradeEntryCards extends StatelessWidget {
  const TradeEntryCards({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _card(context, Icons.savings_rounded, TT.t('c_stake'), TT.t('c_stake_sub'), const StakePage()),
        const SizedBox(height: 12),
        _card(context, Icons.candlestick_chart_rounded, TT.t('c_trade'), TT.t('c_trade_sub'), const TradeHubPage()),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _card(BuildContext context, IconData icon, String title, String sub, Widget page) {
    return Material(
      color: gPanel,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page)),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), border: Border.all(color: gGold, width: 1.5)),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(color: gGold.withValues(alpha: 0.14), shape: BoxShape.circle),
                child: Icon(icon, color: gGold, size: 30),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(children: [
                      Flexible(child: Text(title, style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 16))),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                        decoration: BoxDecoration(color: gTeal, borderRadius: BorderRadius.circular(7)),
                        child: Text(TT.t('new'), style: const TextStyle(color: Color(0xff04160f), fontSize: 10.5, fontWeight: FontWeight.w900)),
                      ),
                    ]),
                    const SizedBox(height: 4),
                    Text(sub, style: const TextStyle(color: gMuted, fontSize: 12, height: 1.5)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_left_rounded, color: gGold),
            ],
          ),
        ),
      ),
    );
  }
}
