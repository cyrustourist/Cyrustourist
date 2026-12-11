import 'dart:io';

/// آدرس‌های شبکهٔ محلی گوشی برای تلویزیون (وای‌فای یا هات‌اسپات).
/// به نام خاصی برای هات‌اسپات تکیه نمی‌کند، چون هر گوشی نام خودش را دارد (ap0 / swlan0 / wlan1 / wlan2 …).
class LanInfo {
  const LanInfo(this.ips, this.vpn);

  /// آدرس‌های IPv4 خصوصی؛ اول وای‌فای/هات‌اسپات.
  final List<String> ips;

  /// true یعنی یک VPN روشن است و ممکن است جلوی رسیدن به تلویزیون را بگیرد.
  final bool vpn;

  static const List<String> _skip = ['rmnet', 'ccmni', 'pdp', 'v4-', 'dummy', 'p2p', 'clat', 'wwan', 'seth'];

  static final RegExp _private = RegExp(r'^(192\.168\.|10\.|172\.(1[6-9]|2\d|3[01])\.)');

  static Future<LanInfo> read() async {
    final wifi = <String>[];
    final other = <String>[];
    var vpn = false;
    try {
      final ifs = await NetworkInterface.list(type: InternetAddressType.IPv4, includeLoopback: false);
      for (final i in ifs) {
        final n = i.name.toLowerCase();
        if (n.startsWith('tun') || n.startsWith('ppp') || n.startsWith('wg')) {
          vpn = true;
          continue;
        }
        if (_skip.any(n.startsWith)) continue;
        final isWifi = n.startsWith('wlan') || n.startsWith('ap') || n.contains('swlan') || n.contains('softap');
        for (final a in i.addresses) {
          if (!_private.hasMatch(a.address)) continue;
          (isWifi ? wifi : other).add(a.address);
        }
      }
    } catch (_) {}
    return LanInfo([...wifi, ...other], vpn);
  }

  /// آدرسی از گوشی که با تلویزیون [tvIp] در یک زیرشبکه است.
  String? ipFor(String? tvIp) {
    if (ips.isEmpty) return null;
    if (tvIp != null) {
      final prefix = tvIp.substring(0, tvIp.lastIndexOf('.') + 1);
      for (final ip in ips) {
        if (ip.startsWith(prefix)) return ip;
      }
    }
    return ips.first;
  }
}
