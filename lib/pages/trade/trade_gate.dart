import 'package:flutter/material.dart';

import '../../services/user_profile_service.dart';
import '../groups/group_ui.dart';
import '../profile/my_profile_page.dart';
import 'trade_hub_page.dart';
import 'trade_texts.dart';

/// ورود به «بازار زنده/ترید»: اگر شناسه کاربری پر نیست مستقیم به پروفایل می‌رود؛
/// بعد از پر شدن، همان‌جا صفحه ترید باز می‌شود. اگر از قبل پر بوده، صفحه فوری باز می‌شود.
Future<void> openTradeWithProfile(BuildContext context) async {
  var p = await UserProfileService.load();
  if (p.username.trim().isEmpty) {
    if (!context.mounted) return;
    gToast(context, TT.t('need_username'));
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MyProfilePage()));
    if (!context.mounted) return;
    p = await UserProfileService.load();
    if (p.username.trim().isEmpty) return;
  }
  if (!context.mounted) return;
  await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const TradeHubPage()));
}
