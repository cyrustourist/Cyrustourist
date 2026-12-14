import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../groups/group_ui.dart';
import 'cyr_learn_page.dart';
import 'cyr_wallet_page.dart';
import 'cyr_widgets.dart';
import 'trade_gate.dart';
import 'trade_texts.dart';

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
                Icon(gDir == TextDirection.rtl ? Icons.chevron_left_rounded : Icons.chevron_right_rounded, color: gGold),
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
                Text(TT.t('g_game'), style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 17)),
                const SizedBox(height: 14),
                tile(Icons.account_balance_wallet_rounded, TT.t('h_wallet'), TT.t('h_wallet_sub'), const CyrWalletPage()),
                tile(Icons.candlestick_chart_rounded, TT.t('h_market'), TT.t('h_market_sub'), null, onTap: () {
                  Navigator.of(sheetCtx).pop();
                  openTradeWithProfile(context);
                }),
                tile(Icons.school_rounded, TT.t('h_learn'), TT.t('h_learn_sub'), const CyrLearnPage()),
                tile(Icons.public_rounded, TT.t('h_cmc'), TT.t('h_cmc_sub'), null, onTap: () async {
                  Navigator.of(sheetCtx).pop();
                  try {
                    final ok = await launchUrl(Uri.parse('https://coinmarketcap.com/'), mode: LaunchMode.externalApplication);
                    if (!ok && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(TT.t('h_link_fail'))));
                    }
                  } catch (_) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(TT.t('h_link_fail'))));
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
