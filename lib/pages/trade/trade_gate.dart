import 'package:flutter/material.dart';

import '../../services/account_service.dart';
import '../../services/badge_service.dart';
import '../groups/group_ui.dart';
import '../profile/my_profile_page.dart';
import 'trade_hub_page.dart';
import 'trade_texts.dart';

/// ورود به «بازار زنده/ترید»:
/// - اگر شناسه کاربری تأیید شده (جی‌میل یا شماره همراه) → مستقیم وارد می‌شود.
/// - اگر تأیید نشده → هشدار «شناسه را با جی‌میل یا شماره همراه تأیید کنید» و رفتن به صفحهٔ پروفایل.
/// - وضعیت تأیید از سرور خوانده می‌شود، نه از نام‌کاربریِ ذخیره‌شده روی گوشی؛
///   پس روی گوشی‌هایی که پروفایل محلی خالی است ولی حساب تأیید شده، صفحهٔ پروفایل بی‌جهت باز نمی‌شود.
/// null = ارتباط با سرور برقرار نشد.
Future<bool?> _isVerified() async {
  var info = await AccountService.me();
  if (info == null) {
    // کاربر تازه هنوز روی سرور ثبت نشده؛ یک‌بار ثبت و دوباره بررسی
    await BadgeService.registerUser();
    info = await AccountService.me();
  }
  if (info == null) return null;
  return info.phoneVerified || info.emailVerified;
}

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
