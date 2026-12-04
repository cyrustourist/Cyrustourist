import 'package:shared_preferences/shared_preferences.dart';

/// آخرین اتاقِ بازی چهارنفره‌ی نزدیک (حکم، هاکی، بیلیارد، گلف…).
/// اگر کسی اشتباهی از بازی بیرون رفت، با همین کد می‌تواند دوباره به همان بازی برگردد.
class LastRoom {
  LastRoom._();

  static const int _maxAgeMs = 3 * 60 * 60 * 1000; // سه ساعت

  static Future<void> save(String kind, String code) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('last_room_$kind', '$code|${DateTime.now().millisecondsSinceEpoch}');
    } catch (_) {}
  }

  /// کد آخرین اتاق، اگر هنوز تازه باشد؛ وگرنه null.
  static Future<String?> get(String kind) async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString('last_room_$kind');
      if (raw == null) return null;
      final parts = raw.split('|');
      if (parts.length != 2 || !RegExp(r'^\d{4}$').hasMatch(parts[0])) return null;
      final ts = int.tryParse(parts[1]) ?? 0;
      if (DateTime.now().millisecondsSinceEpoch - ts > _maxAgeMs) return null;
      return parts[0];
    } catch (_) {
      return null;
    }
  }

  static Future<void> clear(String kind) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.remove('last_room_$kind');
    } catch (_) {}
  }
}
