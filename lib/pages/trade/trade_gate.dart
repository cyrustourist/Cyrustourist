import 'package:flutter/material.dart';

import 'trade_hub_page.dart';

/// ورود به «بازار زنده»: بدون هیچ شرطی باز می‌شود تا همهٔ امکانات و نمودارها دیده شود.
/// تأیید شناسه کاربری و ۱۰۰۰ سکه فقط هنگام «ثبت سفارش» از کاربر خواسته می‌شود
/// (بررسی در TradeHubPage._orderGate).
Future<void> openTradeWithProfile(BuildContext context) async {
  await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const TradeHubPage()));
}
