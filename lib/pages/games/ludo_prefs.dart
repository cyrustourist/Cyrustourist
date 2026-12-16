import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ludo_extras.dart' show LudoAdv;

/// تنظیمات شخصی منچ؛ فقط روی همین گوشی ذخیره می‌شود.
class LudoPrefs {
  LudoPrefs._();

  static const String _kManual = 'cyrus_ludo_manual';
  static const String _kAvatar = 'cyrus_ludo_avatar';
  static const String _kName = 'cyrus_ludo_name';
  static const String _kDice = 'cyrus_ludo_dice_speed';
  static const String _kTouch = 'cyrus_ludo_touch_mode';
  static const String _kBoard = 'cyrus_ludo_board';

  /// حرکت دستی: وقتی فقط یک مهره قابل حرکت است، بازیکن باید خودش آن را لمس کند.
  static final ValueNotifier<bool> manual = ValueNotifier<bool>(false);

  /// خالی = حرف اول نام؛ عدد = ایموجی آماده؛ متن بلند = عکس base64
  static final ValueNotifier<String> avatar = ValueNotifier<String>('');

  /// نام نمایشی من در بازی چهارنفره؛ خالی = همان نام پروفایل شبکه
  static final ValueNotifier<String> name = ValueNotifier<String>('');

  /// سرعت تاس: ۰ کند، ۱ عادی، ۲ سریع، ۳ خیلی سریع، ۴ فوری (بدون چرخش).
  static final ValueNotifier<int> diceSpeed = ValueNotifier<int>(1);

  /// حساسیت لمس (برای گوشی‌هایی که تاچ ضعیف دارند):
  /// ۰ = عادی (لمس + رها کردن)، ۱ = فوری (با همان لحظهٔ فشردن کار می‌کند)،
  /// ۲ = فوری + ناحیهٔ لمس بزرگ‌تر برای تاس و مهره.
  static final ValueNotifier<int> touchMode = ValueNotifier<int>(0);

  /// شناسهٔ تختهٔ انتخاب‌شده («classic» پیش‌فرض)؛ فقط تخته‌های خریداری‌شده انتخاب می‌شوند.
  static final ValueNotifier<String> board = ValueNotifier<String>('classic');

  static const List<double> _diceFactor = <double>[1.6, 1.0, 0.55, 0.3, 0.0];

  /// مدت‌های انیمیشن تاس را با سرعت انتخابی تنظیم می‌کند.
  static int ms(int base) => (base * _diceFactor[diceSpeed.value.clamp(0, 4).toInt()]).round();

  /// تعداد تصویرهای چرخش تاس؛ در حالت فوری صفر است.
  static int get spinFrames => diceSpeed.value >= 4 ? 0 : 8;

  /// لمس با همان لحظهٔ فشردن (برای تاچ ضعیف).
  static bool get instantTouch => touchMode.value >= 1;

  /// ضریب بزرگ‌کردن ناحیهٔ لمس.
  static double get hitScale => touchMode.value >= 2 ? 1.5 : 1.0;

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
      diceSpeed.value = (p.getInt(_kDice) ?? 1).clamp(0, 4).toInt();
      touchMode.value = (p.getInt(_kTouch) ?? 0).clamp(0, 2).toInt();
      board.value = p.getString(_kBoard) ?? 'classic';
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

  static Future<void> setDiceSpeed(int v) async {
    diceSpeed.value = v.clamp(0, 4).toInt();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setInt(_kDice, diceSpeed.value);
    } catch (_) {}
  }

  static Future<void> setBoard(String id) async {
    board.value = id;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_kBoard, id);
    } catch (_) {}
  }

  static Future<void> setTouchMode(int v) async {
    touchMode.value = v.clamp(0, 2).toInt();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setInt(_kTouch, touchMode.value);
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
