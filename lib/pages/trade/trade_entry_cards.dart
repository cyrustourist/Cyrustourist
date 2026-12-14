import 'package:flutter/material.dart';

import '../groups/group_ui.dart';
import 'cyr_hub_sheet.dart';
import 'cyr_widgets.dart';

/// کارت ورودی «بازی سکه دیجیتال ترید» در صفحه‌ی «بازی و سرگرمی» (جایگزین دو کارت استیک و ترید آزمایشی).
/// نام کلاس عوض نشده تا games_hub_page.dart همان یک خط قبلی را نگه دارد.
class TradeEntryCards extends StatelessWidget {
  const TradeEntryCards({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Material(
          color: gPanel,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => showCyrHub(context),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), border: Border.all(color: gGold, width: 1.5)),
              child: Row(
                children: [
                  const CyrCoin(size: 60),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('بازی سکه دیجیتال ترید', style: TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 16)),
                        SizedBox(height: 4),
                        Text('کیف پول، بازار زنده و آموزش', style: TextStyle(color: gMuted, fontSize: 12, height: 1.5)),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_left_rounded, color: gGold),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}
