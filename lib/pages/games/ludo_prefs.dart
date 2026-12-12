import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ludo_extras.dart' show LudoAdv;

/// تنظیمات شخصی منچ؛ فقط روی همین گوشی ذخیره می‌شود.
class LudoPrefs {
  LudoPrefs._();

  static const String _kManual = 'cyrus_ludo_manual';
  static const String _kAvatar = 'cyrus_ludo_avatar';
  static const String _kName = 'cyrus_ludo_name';

  /// حرکت دستی: وقتی فقط یک مهره قابل حرکت است، بازیکن باید خودش آن را لمس کند.
  static final ValueNotifier<bool> manual = ValueNotifier<bool>(false);

  /// خالی = حرف اول نام؛ عدد = ایموجی آماده؛ متن بلند = عکس base64
  static final ValueNotifier<String> avatar = ValueNotifier<String>('');

  /// نام نمایشی من در بازی چهارنفره؛ خالی = همان نام پروفایل شبکه
  static final ValueNotifier<String> name = ValueNotifier<String>('');

  static String display(String fallback) => name.value.trim().isEmpty ? fallback : name.value.trim();

  /// آواتار برای فرستادن به بقیه؛ عکس بزرگ فرستاده نمی‌شود (سقف ۴۵۰۰ نویسه).
  static String get avatarForNet => avatar.value.length > 4500 ? '' : avatar.value; // پیام Nearby حداکثر حدود ۳۲ کیلوبایت است؛ فهرست چند بازیکن با عکس باید زیر آن بماند

  static Future<void> setName(String v) async {
    final t = v.trim();
    name.value = t.length > 14 ? t.substring(0, 14) : t;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_kName, name.value);
    } catch (_) {}
  }

  static Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      manual.value = p.getBool(_kManual) ?? false;
      avatar.value = p.getString(_kAvatar) ?? '';
      name.value = p.getString(_kName) ?? '';
    } catch (_) {}
    await LudoAdv.load();
  }

  static Future<void> setManual(bool v) async {
    manual.value = v;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(_kManual, v);
    } catch (_) {}
  }

  static Future<void> setAvatar(String v) async {
    avatar.value = v;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_kAvatar, v);
    } catch (_) {}
  }
}
