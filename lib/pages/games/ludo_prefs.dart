import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// تنظیمات شخصی منچ؛ فقط روی همین گوشی ذخیره می‌شود.
class LudoPrefs {
  LudoPrefs._();

  static const String _kManual = 'cyrus_ludo_manual';
  static const String _kAvatar = 'cyrus_ludo_avatar';

  /// حرکت دستی: وقتی فقط یک مهره قابل حرکت است، بازیکن باید خودش آن را لمس کند.
  static final ValueNotifier<bool> manual = ValueNotifier<bool>(false);

  /// خالی = حرف اول نام؛ عدد = ایموجی آماده؛ متن بلند = عکس base64
  static final ValueNotifier<String> avatar = ValueNotifier<String>('');

  static Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      manual.value = p.getBool(_kManual) ?? false;
      avatar.value = p.getString(_kAvatar) ?? '';
    } catch (_) {}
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
