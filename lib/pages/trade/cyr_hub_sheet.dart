import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../groups/group_ui.dart';
import 'cyr_learn_page.dart';
import 'cyr_wallet_page.dart';
import 'cyr_widgets.dart';
import 'trade_hub_page.dart';

/// با زدن کارت «بازی سکه دیجیتال ترید» سه گزینه باز می‌شود: ولت، بازار زنده، آموزش.
Future<void> showCyrHub(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: gPanel,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
    builder: (sheetCtx) {
      void go(Widget page) {
        Navigator.of(sheetCtx).pop();
        Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
      }

      Widget tile(IconData icon, String title, String sub, Widget? page, {VoidCallback? onTap}) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap ?? () => go(page!),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: gBg, borderRadius: BorderRadius.circular(18), border: Border.all(color: gLine)),
              child: Row(children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(color: gGold.withValues(alpha: 0.14), shape: BoxShape.circle),
                  child: Icon(icon, color: gGold, size: 26),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15.5)),
                    const SizedBox(height: 2),
                    Text(sub, style: const TextStyle(color: gMuted, fontSize: 12)),
                  ]),
                ),
                const Icon(Icons.chevron_left_rounded, color: gGold),
              ]),
            ),
          ),
        );
      }

      return Directionality(
        textDirection: gDir,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CyrCoin(size: 64),
                const SizedBox(height: 8),
                const Text('بازی سکه دیجیتال ترید', style: TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 17)),
                const SizedBox(height: 14),
                tile(Icons.account_balance_wallet_rounded, 'ولت', 'ارسال، دریافت، سواپ دمو و استیک', const CyrWalletPage()),
                tile(Icons.candlestick_chart_rounded, 'بازار زنده', 'نمودار و ترید آزمایشی با موجودی مجازی', const TradeHubPage()),
                tile(Icons.school_rounded, 'آموزش', 'اصطلاحات بازار ارز دیجیتال', const CyrLearnPage()),
                tile(Icons.public_rounded, 'بررسی و پایش بازار زنده', 'باز شدن CoinMarketCap در مرورگر', null, onTap: () async {
                  Navigator.of(sheetCtx).pop();
                  try {
                    final ok = await launchUrl(Uri.parse('https://coinmarketcap.com/'), mode: LaunchMode.externalApplication);
                    if (!ok && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('باز کردن لینک ممکن نشد')));
                    }
                  } catch (_) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('باز کردن لینک ممکن نشد')));
                    }
                  }
                }),
              ],
            ),
          ),
        ),
      );
    },
  );
}
