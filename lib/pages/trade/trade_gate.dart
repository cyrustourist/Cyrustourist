import 'package:flutter/material.dart';

import '../../services/account_service.dart';
import '../groups/group_ui.dart';
import '../profile/my_profile_page.dart';
import 'trade_hub_page.dart';
import 'trade_texts.dart';

/// ورود به «بازار زنده/ترید»:
/// - اگر شناسه کاربری تأیید شده (جی‌میل یا شماره همراه) → مستقیم وارد می‌شود.
/// - اگر تأیید نشده → هشدار «شناسه را با جی‌میل یا شماره همراه تأیید کنید» و رفتن به صفحهٔ پروفایل.
/// - فقط اگر سرور واقعاً جواب نداد پیام اتصال نشان داده می‌شود (null).
Future<bool?> _isVerified() => AccountService.isVerified();

Future<bool?> _askVerify(BuildContext context) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => Directionality(
      textDirection: gDir,
      child: AlertDialog(
        backgroundColor: gPanel,
        title: Text(
          TT.fa ? 'تأیید شناسه کاربری لازم است' : 'Verify your user ID',
          style: const TextStyle(color: gGold, fontWeight: FontWeight.w900),
        ),
        content: Text(
          TT.fa
              ? 'برای ورود به بازار زنده، شناسه کاربری را با جی‌میل یا شماره همراه تأیید کنید.'
              : 'To enter the live market, verify your user ID with Gmail or your mobile number.',
          style: const TextStyle(color: Colors.white, height: 1.8),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(TT.t('cancel'), style: const TextStyle(color: gMuted)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(TT.fa ? 'تأیید شناسه' : 'Verify ID', style: const TextStyle(color: gGold, fontWeight: FontWeight.w900)),
          ),
        ],
      ),
    ),
  );
}

Future<void> openTradeWithProfile(BuildContext context) async {
  var verified = await _isVerified();
  if (!context.mounted) return;
  if (verified == null) {
    gToast(context, TT.t('e_net'));
    return;
  }

  if (verified != true) {
    final go = await _askVerify(context);
    if (go != true || !context.mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MyProfilePage()));
    if (!context.mounted) return;
    verified = await _isVerified();
    if (!context.mounted) return;
    if (verified != true) {
      if (verified == null) gToast(context, TT.t('e_net'));
      return;
    }
  }

  await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const TradeHubPage()));
}
