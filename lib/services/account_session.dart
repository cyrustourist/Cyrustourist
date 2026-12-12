import 'dart:async';

import 'package:flutter/foundation.dart';

import '../pages/games/game_api.dart';
import '../pages/games/game_invite.dart';
import 'badge_service.dart';
import 'referral_service.dart';
import 'story_service.dart';
import 'user_profile_service.dart';

/// نشست حساب (لحظه‌ای): بعد از تأیید جی‌میل یا شماره، همهٔ بخش‌های برنامه
/// (استوری، پروفایل، تیک، سکه‌ها، کد معرف) بدون بستن و باز کردن اپ تازه می‌شوند.
class AccountSession {
  AccountSession._();

  /// با هر تازه‌سازی یک واحد زیاد می‌شود؛ صفحه‌ها با addListener خودشان را به‌روز می‌کنند.
  static final ValueNotifier<int> changes = ValueNotifier<int>(0);

  static bool _busy = false;

  /// بعد از تأیید موفق حساب صدا زده می‌شود (شناسهٔ کاربر ممکن است عوض شده باشد).
  static Future<void> refreshAll() async {
    if (_busy) return;
    _busy = true;
    try {
      StoryService.resetSession();
      // ثبت/همگام‌سازی کاربر با شناسهٔ تازه تا اجازهٔ استوری و تیک فوراً درست شود
      await BadgeService.registerUser();
      await UserProfileService.load();
      UserProfileService.changes.value++;
      // اول اعلان می‌دهیم تا استوری‌ها و تیک همین حالا تازه شوند
      changes.value++;
      // سکه‌ها و کد معرف (همان کد قبلی روی حساب اصلی می‌ماند)
      final rs = ReferralService.instance;
      rs.resetCache();
      await rs.refresh();
      await InviteStore.instance.refreshCode();
      await GameWallet.instance.refresh();
      changes.value++;
    } catch (_) {
    } finally {
      _busy = false;
    }
  }
}
