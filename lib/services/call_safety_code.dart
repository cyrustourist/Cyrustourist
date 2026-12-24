import 'dart:convert';

import 'package:crypto/crypto.dart';

/// کد ایموجی تماس: از اثر انگشت DTLS هر دو طرف ساخته می‌شود.
/// اگر کسی وسط راه کلیدها را عوض کند، کد دو گوشی یکی نمی‌شود.
class CallSafetyCode {
  CallSafetyCode._();

  // ۶۴ شکلک متمایز. ترتیب را عوض نکنید؛ دو طرف تماس باید فهرست یکسان داشته باشند.
  static const List<String> _emojis = [
    '🐶', '🐱', '🐭', '🐰', '🐻', '🐼', '🐯', '🐮', //
    '🐷', '🐸', '🐵', '🐔', '🐧', '🐝', '🐢', '🐍',
    '🐙', '🐠', '🐳', '🐘', '🐪', '🌵', '🌲', '🌴',
    '🍀', '🌹', '🌻', '🍄', '🌙', '🌟', '🔥', '🌈',
    '🍎', '🍌', '🍇', '🍉', '🍓', '🍒', '🍋', '🥕',
    '🌽', '🍞', '🍕', '🎂', '⚽', '🏀', '🎾', '🎲',
    '🎸', '🎺', '🚗', '🚌', '🚲', '🚀', '🚁', '⛵',
    '🏠', '⏰', '🔑', '🔔', '🎁', '🎈', '📌', '💡',
  ];

  static const int length = 8; // ۴۸ بیت

  static Iterable<String> _fingerprints(String sdp) => RegExp(
        r'^a=fingerprint:(\S+)[ \t]+([0-9A-Fa-f:]+)',
        multiLine: true,
      ).allMatches(sdp).map((m) => '${m[1]!.toLowerCase()} ${m[2]!.toUpperCase()}');

  /// ترتیب دو ورودی مهم نیست، پس تماس‌گیرنده و گیرنده کد یکسان می‌بینند.
  /// اگر یکی از دو طرف اثر انگشت نداشت null برمی‌گردد.
  static String? fromSdp(String? localSdp, String? remoteSdp) {
    String side(String? sdp) => (_fingerprints(sdp ?? '').toSet().toList()..sort()).join(',');
    final sides = [side(localSdp), side(remoteSdp)]..sort();
    if (sides.first.isEmpty) return null;
    final hash = sha256.convert(utf8.encode('cyrus-call-v1|${sides.join('|')}')).bytes;
    return List.generate(length, (i) => _emojis[hash[i] & 63]).join();
  }

  /// دو ردیف چهارتایی برای خواندن راحت‌تر.
  static String display(String code) {
    final e = code.runes.map(String.fromCharCode).toList();
    return '${e.take(4).join('  ')}\n${e.skip(4).join('  ')}';
  }
}
