import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../services/referral_service.dart';
import '../games/game_wheel.dart';
import '../games/games_hub_page.dart';
import '../groups/group_ui.dart';
import '../support_online_chat_page.dart';
import 'trade_models.dart';
import 'trade_texts.dart';

/// وضعیت قفل ترید از سرور
class TradeLockInfo {
  const TradeLockInfo({required this.unlocked, required this.need, required this.coins, required this.days, required this.rateBp});
  final bool unlocked;
  final int need, coins, days, rateBp;
}

/// کارت قفل ترید: ۱۰۰۰ سکه یک‌بار استیک می‌شود، تیک سبز می‌آید و دسترسی ثبت معامله برای همیشه باز می‌ماند.
/// پایین کارت «راه‌های دریافت سکه CYR» است.
class TradeLockCard extends StatefulWidget {
  const TradeLockCard({super.key, required this.info, required this.busy, required this.onUnlock, required this.onRefresh});

  final TradeLockInfo info;
  final bool busy;
  final VoidCallback onUnlock;
  final Future<void> Function() onRefresh;

  @override
  State<TradeLockCard> createState() => _TradeLockCardState();
}

class _TradeLockCardState extends State<TradeLockCard> {
  @override
  void initState() {
    super.initState();
    ReferralService.instance.init().then((_) => ReferralService.instance.refresh());
    ReferralService.instance.addListener(_u);
  }

  @override
  void dispose() {
    ReferralService.instance.removeListener(_u);
    super.dispose();
  }

  void _u() {
    if (mounted) setState(() {});
  }

  Future<void> _open(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) await widget.onRefresh();
  }

  @override
  Widget build(BuildContext context) {
    final i = widget.info;
    final enough = i.coins >= i.need;
    final prog = i.need <= 0 ? 1.0 : (i.coins / i.need).clamp(0.0, 1.0).toDouble();
    final code = ReferralService.instance.code;
    final reward = ReferralService.instance.rewardInviter;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(18), border: Border.all(color: gGold.withValues(alpha: 0.6))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.lock_rounded, color: gGold),
            const SizedBox(width: 8),
            Expanded(child: Text(TT.t('lock_title'), style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 15.5))),
          ]),
          const SizedBox(height: 8),
          Text(
            TT.t('lock_body').replaceAll('{n}', fmtNum(i.need.toDouble(), 0)).replaceAll('{d}', '${i.days}').replaceAll('{p}', (i.rateBp / 100).toStringAsFixed(0)),
            style: const TextStyle(color: Colors.white, fontSize: 12.5, height: 1.7),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(value: prog, minHeight: 9, backgroundColor: gBg, color: enough ? gTeal : gGold),
          ),
          const SizedBox(height: 4),
          Text('${fmtNum(i.coins.toDouble(), 0)} / ${fmtNum(i.need.toDouble(), 0)} CYR', textDirection: TextDirection.ltr, style: const TextStyle(color: gMuted, fontSize: 12)),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: gTeal, foregroundColor: const Color(0xff04160f), disabledBackgroundColor: gLine),
              onPressed: enough && !widget.busy ? widget.onUnlock : null,
              child: widget.busy
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(enough ? TT.t('lock_go') : TT.t('lock_short'), style: const TextStyle(fontWeight: FontWeight.w900)),
            ),
          ),
          const Divider(height: 26, color: gLine),
          Text(TT.t('earn_title'), style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 15)),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: gBg, borderRadius: BorderRadius.circular(14), border: Border.all(color: gLine)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('👥 ${TT.t('earn_invite')}  +$reward CYR', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13.5)),
                const SizedBox(height: 4),
                Text(TT.t('earn_invite_sub'), style: const TextStyle(color: gMuted, fontSize: 12, height: 1.6)),
                const SizedBox(height: 8),
                Text(code.isEmpty ? '—' : code, textDirection: TextDirection.ltr, style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 20)),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(foregroundColor: gGold, side: const BorderSide(color: gGold)),
                      icon: const Icon(Icons.copy_rounded, size: 17),
                      label: Text(TT.t('earn_copy')),
                      onPressed: code.isEmpty
                          ? null
                          : () async {
                              await Clipboard.setData(ClipboardData(text: code));
                              if (mounted) gToast(context, TT.t('earn_copied'));
                            },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: gGold, foregroundColor: gBg),
                      icon: const Icon(Icons.share_rounded, size: 17),
                      label: Text(TT.t('earn_share'), style: const TextStyle(fontWeight: FontWeight.w900)),
                      onPressed: code.isEmpty
                          ? null
                          : () => Share.share(
                                'سایروس توریست را نصب کن؛ سفر، بازی و گروه‌های گردشگری در یک برنامه 🎲♟️\nhttp://cafebazaar.ir/app/?id=cyrustourist.ir.app&ref=$code\nکد معرف من: $code',
                                subject: 'سایروس توریست',
                              ),
                    ),
                  ),
                ]),
              ],
            ),
          ),
          const SizedBox(height: 8),
          _way('🎮', TT.t('earn_daily'), TT.t('earn_daily_sub'), () => _open(const GamesHubPage())),
          _way('🎡', TT.t('earn_wheel'), TT.t('earn_wheel_sub'), () => _open(const WheelPage())),
          _way('💬', TT.t('earn_support'), TT.t('earn_support_sub'), () => _open(const SupportOnlineChatPage())),
        ],
      ),
    );
  }

  Widget _way(String emoji, String title, String sub, VoidCallback f) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: f,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: gBg, borderRadius: BorderRadius.circular(14), border: Border.all(color: gLine)),
            child: Row(children: [
              Text(emoji, style: const TextStyle(fontSize: 22)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13.5)),
                  Text(sub, style: const TextStyle(color: gMuted, fontSize: 11.5)),
                ]),
              ),
              Icon(gDir == TextDirection.rtl ? Icons.chevron_left_rounded : Icons.chevron_right_rounded, color: gGold),
            ]),
          ),
        ),
      );
}
