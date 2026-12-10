import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';

/// یک تلویزیون / گیرندهٔ پیداشده روی شبکه.
class FoundTv {
  FoundTv({required this.name, required this.kind, this.ip, this.server, this.ports = const []});

  final String name;

  /// chromecast | airplay | dlna | roku | samsung | lg | androidtv | miracast | other
  final String kind;
  final String? ip;

  /// هدر Server در پاسخ SSDP (برای تشخیص برند) و پورت‌های بازِ کنترل (از جاروی شبکه).
  final String? server;
  final List<int> ports;

  String get key => '${ip ?? name}|$kind|$name';
}

/// جستجوی تلویزیون‌ها با چند پروتکل هم‌زمان:
/// Google Cast / Android TV / AirPlay (mDNS)، DLNA / UPnP / Samsung / LG / Roku (SSDP)، و Miracast (MediaRouter).
/// همه بدون اینترنت و فقط روی شبکهٔ محلی کار می‌کنند.
class TvDiscoveryService {
  TvDiscoveryService._();
  static final TvDiscoveryService instance = TvDiscoveryService._();

  static const MethodChannel _sys = MethodChannel('cyrus/system');

  static const _mdnsServices = <String, String>{
    '_googlecast._tcp.local': 'chromecast',
    '_androidtvremote2._tcp.local': 'androidtv',
    '_androidtvremote._tcp.local': 'androidtv',
    '_airplay._tcp.local': 'airplay',
    '_raop._tcp.local': 'airplay',
    '_samsungmsf._tcp.local': 'samsung',
    '_viziocast._tcp.local': 'other',
    '_amzn-wplay._tcp.local': 'other',
  };

  final Map<String, FoundTv> _found = {};
  bool _running = false;

  /// جستجو را شروع می‌کند؛ هر دستگاه تازه با [onFound] اعلام می‌شود. پس از [duration] تمام می‌شود.
  Future<List<FoundTv>> scan({
    void Function(List<FoundTv> all)? onFound,
    Duration duration = const Duration(seconds: 8),
    bool miracast = true,
  }) async {
    if (_running) return _found.values.toList();
    _running = true;
    _found.clear();
    void add(FoundTv t) {
      // یک دستگاه ممکن است با چند پروتکل پیدا شود؛ بر اساس IP یکی‌اش می‌کنیم
      final dup = _found.values.where((e) => e.ip != null && e.ip == t.ip).toList();
      if (dup.isNotEmpty) {
        final old = dup.first;
        // نام بهتر (غیر IP و بلندتر) و نوع دقیق‌تر را نگه می‌داریم
        final better = (t.kind == 'chromecast' || t.kind == 'samsung' || t.kind == 'lg' || t.kind == 'roku') && old.kind != t.kind;
        if (!better) return;
        _found.remove(old.key);
      }
      _found[t.key] = t;
      onFound?.call(_found.values.toList());
    }

    try {
      await _sys.invokeMethod('multicastLock', {'on': true});
    } catch (_) {}

    final sockets = <RawDatagramSocket>[];
    final subs = <StreamSubscription>[];
    final seenLocations = <String>{};

    try {
      // آدرس‌های محلی (وای‌فای / هات‌اسپات). روی هر کدام جداگانه سوکت می‌بندیم تا وقتی گوشی خودش
      // هات‌اسپات است پیام جستجو از اینترفیس هات‌اسپات برود، نه از اینترنت همراه.
      final addrs = await _localAddrs();
      final binds = addrs.isEmpty ? <InternetAddress>[InternetAddress.anyIPv4] : addrs;

      // ---------- SSDP ----------
      const targets = <String>[
        'urn:schemas-upnp-org:device:MediaRenderer:1',
        'urn:schemas-upnp-org:service:AVTransport:1',
        'urn:dial-multiscreen-org:service:dial:1',
        'roku:ecp',
        'urn:samsung.com:device:RemoteControlReceiver:1',
        'urn:lge-com:service:webos-second-screen:1',
        'ssdp:all',
      ];
      for (final bindAddr in binds) {
        try {
          final s = await RawDatagramSocket.bind(bindAddr, 0, reuseAddress: true);
          sockets.add(s);
          subs.add(s.listen((e) {
            if (e != RawSocketEvent.read) return;
            Datagram? d;
            while ((d = s.receive()) != null) {
              final text = utf8.decode(d!.data, allowMalformed: true);
              final ip = d.address.address;
              final loc = _hdr(text, 'location');
              final server = (_hdr(text, 'server') ?? '').toLowerCase();
              final st = (_hdr(text, 'st') ?? _hdr(text, 'nt') ?? '').toLowerCase();
              var kind = 'dlna';
              if (st.contains('roku') || server.contains('roku')) {
                kind = 'roku';
              } else if (server.contains('samsung') || st.contains('samsung')) {
                kind = 'samsung';
              } else if (server.contains('webos') || server.contains('lg ') || st.contains('lge')) {
                kind = 'lg';
              } else if (st.contains('dial') && server.contains('cast')) {
                kind = 'chromecast';
              }
              final isTvLike = st.contains('mediarenderer') ||
                  st.contains('dial') ||
                  st.contains('roku') ||
                  st.contains('screen') ||
                  kind != 'dlna';
              if (!isTvLike) continue;
              add(FoundTv(name: ip, kind: kind, ip: ip, server: server));
              if (loc != null && seenLocations.add(loc)) {
                _fetchName(loc).then((n) {
                  if (n == null || n.isEmpty) return;
                  _found.removeWhere((k, v) => v.ip == ip && v.name == ip);
                  add(FoundTv(name: n, kind: kind, ip: ip, server: server));
                });
              }
            }
          }));
          void send() {
            for (final t in targets) {
              final msg = 'M-SEARCH * HTTP/1.1\r\nHOST: 239.255.255.250:1900\r\nMAN: "ssdp:discover"\r\nMX: 2\r\nST: $t\r\n\r\n';
              try {
                s.send(utf8.encode(msg), InternetAddress('239.255.255.250'), 1900);
              } catch (_) {}
            }
          }

          send();
          Timer(const Duration(seconds: 2), send);
          Timer(const Duration(seconds: 4), send);
        } catch (_) {}
      }

      // ---------- mDNS ----------
      final hostIps = <String, String>{}; // hostname -> ip
      final pending = <_Svc>[];
      for (final bindAddr in binds) {
        try {
          final m = await RawDatagramSocket.bind(bindAddr, 0, reuseAddress: true);
          sockets.add(m);
          subs.add(m.listen((e) {
            if (e != RawSocketEvent.read) return;
            Datagram? d;
            while ((d = m.receive()) != null) {
              try {
                _parseMdns(d!.data, d.address.address, hostIps, pending);
              } catch (_) {}
            }
            for (final p in pending) {
              final ip = hostIps[p.host] ?? p.srcIp;
              add(FoundTv(name: p.name, kind: p.kind, ip: ip));
            }
          }));
          void ask() {
            for (final svc in _mdnsServices.keys) {
              try {
                m.send(_mdnsQuery(svc), InternetAddress('224.0.0.251'), 5353);
              } catch (_) {}
            }
          }

          ask();
          Timer(const Duration(seconds: 2), ask);
          Timer(const Duration(seconds: 4), ask);
        } catch (_) {}
      }

      // ---------- Miracast ----------
      // اسکن فعال MediaRouter از Wi‑Fi Direct استفاده می‌کند و با شبکهٔ مش بازی (Nearby) تداخل دارد؛
      // پس در حالت ساده ([miracast] = false) فقط روی شبکهٔ محلی (LAN) می‌گردیم.
      final miraMs = duration.inMilliseconds.clamp(3000, 9000);
      var spent = Duration.zero;
      if (miracast) {
        try {
          final r = await _sys.invokeMethod<List<dynamic>>('scanMiracast', {'ms': miraMs});
          for (final n in (r ?? const [])) {
            add(FoundTv(name: n.toString(), kind: 'miracast'));
          }
        } catch (_) {}
        spent = Duration(milliseconds: miraMs);
      }
      if (duration > spent) await Future<void>.delayed(duration - spent);
    } finally {
      for (final s in subs) {
        await s.cancel();
      }
      for (final s in sockets) {
        s.close();
      }
      try {
        await _sys.invokeMethod('multicastLock', {'on': false});
      } catch (_) {}
      _running = false;
    }
    return _found.values.toList();
  }

  /// آدرس‌های IPv4 خصوصی وای‌فای / هات‌اسپات گوشی (اینترنت همراه و تونل‌ها حذف می‌شوند).
  static Future<List<InternetAddress>> _localAddrs() async {
    final out = <InternetAddress>[];
    try {
      final ifs = await NetworkInterface.list(type: InternetAddressType.IPv4, includeLoopback: false);
      for (final i in ifs) {
        final n = i.name.toLowerCase();
        if (n.startsWith('rmnet') || n.startsWith('ccmni') || n.startsWith('pdp') || n.startsWith('v4-') || n.startsWith('dummy') || n.contains('tun')) continue;
        for (final a in i.addresses) {
          final ip = a.address;
          if (ip.startsWith('192.168.') || ip.startsWith('10.') || ip.startsWith('172.')) out.add(a);
        }
      }
    } catch (_) {}
    return out;
  }

  // ---------------------------------------------------------------- SSDP helpers

  static String? _hdr(String text, String name) {
    for (final line in const LineSplitter().convert(text)) {
      final i = line.indexOf(':');
      if (i <= 0) continue;
      if (line.substring(0, i).trim().toLowerCase() == name) return line.substring(i + 1).trim();
    }
    return null;
  }

  static Future<String?> _fetchName(String url) async {
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 2);
    try {
      final req = await c.getUrl(Uri.parse(url)).timeout(const Duration(seconds: 2));
      final res = await req.close().timeout(const Duration(seconds: 3));
      final body = await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 3));
      final m = RegExp(r'<friendlyName>([^<]+)</friendlyName>', caseSensitive: false).firstMatch(body);
      return m?.group(1)?.trim();
    } catch (_) {
      return null;
    } finally {
      c.close(force: true);
    }
  }

  // ---------------------------------------------------------------- mDNS helpers

  static Uint8List _mdnsQuery(String name) {
    final b = BytesBuilder();
    b.add([0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0]);
    for (final part in name.split('.')) {
      final u = utf8.encode(part);
      b.addByte(u.length);
      b.add(u);
    }
    b.addByte(0);
    b.add([0, 12, 0, 1]); // PTR, IN
    return b.toBytes();
  }

  static void _parseMdns(Uint8List d, String srcIp, Map<String, String> hostIps, List<_Svc> out) {
    if (d.length < 12) return;
    final bd = ByteData.sublistView(d);
    final qd = bd.getUint16(4);
    final total = bd.getUint16(6) + bd.getUint16(8) + bd.getUint16(10);
    var pos = 12;
    for (var i = 0; i < qd; i++) {
      pos = _skipName(d, pos) + 4;
    }
    final ptrs = <String, String>{}; // instance -> service
    final srv = <String, String>{}; // instance -> host
    final txtName = <String, String>{}; // instance -> fn
    for (var i = 0; i < total; i++) {
      if (pos >= d.length) break;
      final nameRes = _readName(d, pos);
      final name = nameRes.$1;
      pos = nameRes.$2;
      if (pos + 10 > d.length) break;
      final type = bd.getUint16(pos);
      final rdLen = bd.getUint16(pos + 8);
      final rd = pos + 10;
      if (rd + rdLen > d.length) break;
      if (type == 12) {
        ptrs[_readName(d, rd).$1] = name;
      } else if (type == 33 && rdLen > 6) {
        srv[name] = _readName(d, rd + 6).$1;
      } else if (type == 1 && rdLen == 4) {
        hostIps[name] = '${d[rd]}.${d[rd + 1]}.${d[rd + 2]}.${d[rd + 3]}';
      } else if (type == 16) {
        var p = rd;
        while (p < rd + rdLen) {
          final l = d[p];
          final s = utf8.decode(d.sublist(p + 1, (p + 1 + l).clamp(0, d.length)), allowMalformed: true);
          if (s.startsWith('fn=')) txtName[name] = s.substring(3);
          if (s.startsWith('md=') && !txtName.containsKey(name)) txtName[name] = s.substring(3);
          p += 1 + l;
        }
      }
      pos = rd + rdLen;
    }
    ptrs.forEach((inst, svc) {
      final kind = _mdnsServices[svc.toLowerCase()];
      if (kind == null) return;
      var label = txtName[inst] ?? inst.split('._').first;
      // AirPlay RAOP: «MAC@نام»
      if (label.contains('@')) label = label.split('@').last;
      out.add(_Svc(label, kind, srv[inst] ?? '', srcIp));
    });
  }

  static int _skipName(Uint8List d, int pos) => _readName(d, pos).$2;

  static (String, int) _readName(Uint8List d, int start) {
    final parts = <String>[];
    var pos = start;
    int? end;
    var guard = 0;
    while (pos < d.length && guard++ < 64) {
      final l = d[pos];
      if (l == 0) {
        pos++;
        break;
      }
      if (l & 0xC0 == 0xC0) {
        end ??= pos + 2;
        pos = ((l & 0x3F) << 8) | d[pos + 1];
        continue;
      }
      parts.add(utf8.decode(d.sublist(pos + 1, (pos + 1 + l).clamp(0, d.length)), allowMalformed: true));
      pos += 1 + l;
    }
    return (parts.join('.'), end ?? pos);
  }
}

class _Svc {
  _Svc(this.name, this.kind, this.host, this.srcIp);
  final String name;
  final String kind;
  final String host;
  final String srcIp;
}
