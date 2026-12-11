import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

import 'lan_info.dart';
import 'tv_brand_profiles.dart';
import 'tv_discovery_service.dart';

/// نتیجهٔ تلاش برای اتصال.
class TvConnectResult {
  const TvConnectResult(this.ok, this.message, {this.needsManual = false});

  final bool ok;
  final String message;

  /// true یعنی برنامه نتوانست خودش وصل کند و باید از راه Cast / میرکست یا آدرس دستی ادامه داد.
  final bool needsManual;
}

typedef TvStatus = void Function(String text);
typedef TvPinAsk = Future<String?> Function();

/// جارو کردن شبکهٔ محلی برای پورت‌های کنترل تلویزیون‌ها (مستقل از نام دستگاه).
class TvProbe {
  TvProbe._();

  static const List<int> allPorts = [3000, 3001, 8001, 8002, 8009, 8060, 6466, 6467, 55000, 9197, 1925, 36669];

  static Future<bool> _open(String ip, int port) async {
    try {
      final s = await Socket.connect(ip, port, timeout: const Duration(milliseconds: 700));
      s.destroy();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// همهٔ آدرس‌های /24 شبکه‌ای که گوشی روی آن است را امتحان می‌کند.
  static Future<List<FoundTv>> sweep({List<int> ports = allPorts, void Function(List<FoundTv> found)? onFound}) async {
    // همهٔ شبکه‌های محلی گوشی (وای‌فای و هات‌اسپات هم‌زمان ممکن است روشن باشند)
    final mine = (await LanInfo.read()).ips;
    if (mine.isEmpty) return const [];
    final bases = {for (final ip in mine) ip.substring(0, ip.lastIndexOf('.'))}.take(3);
    final found = <String, List<int>>{};
    final out = <FoundTv>[];

    Future<void> one(String base, int host) async {
      final ip = '$base.$host';
      if (mine.contains(ip)) return;
      final open = <int>[];
      final rs = await Future.wait(ports.map((p) => _open(ip, p)));
      for (var i = 0; i < ports.length; i++) {
        if (rs[i]) open.add(ports[i]);
      }
      if (open.isEmpty) return;
      found[ip] = open;
      final kind = _kindFor(open);
      var name = ip;
      if (open.contains(8001)) {
        final n = await _samsungName(ip);
        if (n != null && n.isNotEmpty) name = n;
      }
      out.add(FoundTv(name: name, kind: kind, ip: ip, ports: open));
      onFound?.call(List<FoundTv>.from(out));
    }

    for (final base in bases) {
      for (var start = 1; start <= 254; start += 40) {
        final end = (start + 40).clamp(1, 255);
        await Future.wait([for (var h = start; h < end; h++) one(base, h)]);
      }
    }
    return out;
  }

  static String _kindFor(List<int> p) {
    if (p.contains(3000) || p.contains(3001)) return 'lg';
    if (p.contains(8001) || p.contains(8002)) return 'samsung';
    if (p.contains(8060)) return 'roku';
    if (p.contains(6466) || p.contains(6467)) return 'androidtv';
    if (p.contains(8009)) return 'chromecast';
    return 'other';
  }

  static Future<String?> _samsungName(String ip) async {
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 2);
    try {
      final req = await c.getUrl(Uri.parse('http://$ip:8001/api/v2/')).timeout(const Duration(seconds: 2));
      final res = await req.close().timeout(const Duration(seconds: 3));
      final body = await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 3));
      final j = jsonDecode(body);
      final d = (j is Map ? j['device'] : null) as Map?;
      return (d?['name'] ?? j['name'])?.toString();
    } catch (_) {
      return null;
    } finally {
      c.close(force: true);
    }
  }
}

/// اتصال خودکار به تلویزیون: به‌جای اینکه کاربر آدرس را در مرورگر تلویزیون تایپ کند،
/// برنامه با پروتکل خود برند (LG webOS، Samsung Tizen، Sony Bravia) مرورگر تلویزیون را روی [url] باز می‌کند.
class TvConnectService {
  TvConnectService._();
  static final TvConnectService instance = TvConnectService._();

  static const String _appName = 'Cyrus Tourist';

  // ------------------------------------------------------------------ جستجو

  /// جستجوی کامل: SSDP + mDNS + میرکست + جاروی پورت‌ها. اگر [brand] بدهید فقط همان برند برمی‌گردد.
  Future<List<FoundTv>> search({TvBrand? brand, bool miracast = true, void Function(List<FoundTv> all)? onFound}) async {
    final merged = <String, FoundTv>{};
    void put(Iterable<FoundTv> list) {
      for (final t in list) {
        final k = t.ip ?? t.name;
        final old = merged[k];
        if (old == null || (old.name == old.ip && t.name != t.ip) || (old.ports.isEmpty && t.ports.isNotEmpty)) {
          merged[k] = FoundTv(
            name: (t.name != t.ip || old == null) ? t.name : old.name,
            kind: t.kind == 'other' && old != null ? old.kind : t.kind,
            ip: t.ip,
            server: t.server ?? old?.server,
            ports: t.ports.isNotEmpty ? t.ports : (old?.ports ?? const []),
          );
        }
      }
    }

    List<FoundTv> view() {
      final all = merged.values.toList();
      if (brand == null) return all;
      return all.where((t) => TvBrands.belongs(t, brand)).toList();
    }

    void emit() => onFound?.call(view());

    final a = TvDiscoveryService.instance.scan(miracast: miracast, duration: Duration(seconds: miracast ? 8 : 6), onFound: (l) {
      put(l);
      emit();
    }).then((l) => put(l));
    final ports = brand == null || brand.id == 'other' ? TvProbe.allPorts : brand.ports;
    final b = TvProbe.sweep(ports: ports, onFound: (l) {
      put(l);
      emit();
    }).then((l) => put(l));
    await Future.wait([a, b]);
    return view();
  }

  // ------------------------------------------------------------------ اتصال

  /// اتصال به یک تلویزیون مشخص.
  Future<TvConnectResult> connect(FoundTv tv, String url, {TvStatus? status, TvPinAsk? askPin}) async {
    final ip = tv.ip;
    if (ip == null) {
      return const TvConnectResult(false, '', needsManual: true);
    }
    final brand = TvBrands.detect(tv);
    final order = <String>[];
    void add(String p) {
      if (!order.contains(p)) order.add(p);
    }

    if (brand.protocol == 'lg' || tv.ports.contains(3000) || tv.ports.contains(3001)) add('lg');
    if (brand.protocol == 'samsung' || tv.ports.contains(8001) || tv.ports.contains(8002)) add('samsung');
    if (brand.protocol == 'sony') add('sony');
    if (order.isEmpty) {
      // برند ناشناخته: همه را امتحان می‌کنیم (پورت بازِ هرکدام اول)
      add('lg');
      add('samsung');
    }

    TvConnectResult? last;
    for (final p in order) {
      try {
        switch (p) {
          case 'lg':
            last = await _lg(ip, url, status);
            break;
          case 'samsung':
            last = await _samsung(ip, url, status);
            break;
          case 'sony':
            last = await _sony(ip, url, status, askPin);
            break;
        }
      } catch (e) {
        last = TvConnectResult(false, '$e');
      }
      if (last != null && last.ok) return last;
    }
    return last ?? const TvConnectResult(false, '', needsManual: true);
  }

  /// «کلید همگانی»: هر تلویزیونی با هر نامی پیدا شد، یکی‌یکی امتحان می‌شود تا یکی وصل شود.
  Future<TvConnectResult> connectAny(
    String url, {
    TvStatus? status,
    TvPinAsk? askPin,
    void Function(List<FoundTv> all)? onFound,
    void Function(FoundTv tv)? onTrying,
  }) async {
    status?.call('در حال جستجوی همهٔ تلویزیون‌ها…');
    final all = await search(onFound: onFound);
    if (all.isEmpty) {
      return const TvConnectResult(false, '', needsManual: true);
    }
    // اول آن‌هایی که پورت کنترل مستقیم دارند
    all.sort((a, b) => b.ports.length.compareTo(a.ports.length));
    for (final t in all) {
      if (t.ip == null || t.kind == 'miracast') continue;
      onTrying?.call(t);
      status?.call('تلاش برای اتصال به ${t.name}…');
      final r = await connect(t, url, status: status, askPin: askPin);
      if (r.ok) return r;
    }
    return const TvConnectResult(false, '', needsManual: true);
  }

  // ------------------------------------------------------------------ ابزار

  static Future<WebSocket> _ws(String u) {
    final c = HttpClient()
      ..badCertificateCallback = ((_, __, ___) => true)
      ..connectionTimeout = const Duration(seconds: 3);
    return WebSocket.connect(u, customClient: c).timeout(const Duration(seconds: 5));
  }

  // ------------------------------------------------------------------ LG webOS (SSAP)

  Future<TvConnectResult> _lg(String ip, String url, TvStatus? status) async {
    final prefs = await SharedPreferences.getInstance();
    final keyName = 'tvkey_lg_$ip';
    WebSocket? ws;
    for (final u in ['ws://$ip:3000', 'wss://$ip:3001']) {
      try {
        ws = await _ws(u);
        break;
      } catch (_) {}
    }
    if (ws == null) return const TvConnectResult(false, 'پورت کنترل ال‌جی باز نیست');
    final socket = ws;

    final registered = Completer<bool>();
    final waits = <String, Completer<Map<String, dynamic>>>{};
    socket.listen((d) {
      try {
        final m = jsonDecode(d as String) as Map<String, dynamic>;
        final type = '${m['type']}';
        final id = '${m['id']}';
        final payload = (m['payload'] is Map) ? Map<String, dynamic>.from(m['payload'] as Map) : <String, dynamic>{};
        if (type == 'registered') {
          final k = payload['client-key'];
          if (k != null) prefs.setString(keyName, '$k');
          if (!registered.isCompleted) registered.complete(true);
        } else if (type == 'response' && payload['pairingType'] == 'PROMPT') {
          status?.call('روی تلویزیون پیام تأیید ظاهر شد؛ با کنترل «بله / OK» را بزنید.');
        } else if (type == 'error' && id == 'register_0') {
          if (!registered.isCompleted) registered.complete(false);
        } else if (waits.containsKey(id)) {
          waits.remove(id)!.complete(<String, dynamic>{'type': type, ...payload});
        }
      } catch (_) {}
    }, onDone: () {
      if (!registered.isCompleted) registered.complete(false);
    }, onError: (Object _) {
      if (!registered.isCompleted) registered.complete(false);
    });

    final reg = <String, dynamic>{
      'type': 'register',
      'id': 'register_0',
      'payload': {
        'forcePairing': false,
        'pairingType': 'PROMPT',
        if (prefs.getString(keyName) != null) 'client-key': prefs.getString(keyName),
        'manifest': {
          'manifestVersion': 1,
          'appVersion': '1.1',
          'permissions': [
            'LAUNCH',
            'LAUNCH_WEBAPP',
            'APP_TO_APP',
            'CLOSE',
            'CONTROL_AUDIO',
            'CONTROL_DISPLAY',
            'CONTROL_POWER',
            'READ_APP_STATUS',
            'READ_RUNNING_APPS',
            'WRITE_NOTIFICATION_TOAST',
          ],
        },
      },
    };
    status?.call('در حال ارتباط با تلویزیون ال‌جی…');
    socket.add(jsonEncode(reg));
    final ok = await registered.future.timeout(const Duration(seconds: 40), onTimeout: () => false);
    if (!ok) {
      await socket.close();
      return const TvConnectResult(false, 'تلویزیون ال‌جی اجازه نداد (روی تلویزیون «بله» را بزنید و دوباره امتحان کنید)');
    }

    Future<Map<String, dynamic>> req(String id, String uri, Map<String, dynamic> payload) {
      final c = Completer<Map<String, dynamic>>();
      waits[id] = c;
      socket.add(jsonEncode({'type': 'request', 'id': id, 'uri': uri, 'payload': payload}));
      return c.future.timeout(const Duration(seconds: 6), onTimeout: () => <String, dynamic>{'type': 'timeout'});
    }

    status?.call('در حال باز کردن مرورگر تلویزیون…');
    var r = await req('open_1', 'ssap://system.launcher/open', {'target': url});
    var good = r['type'] == 'response' && r['returnValue'] != false;
    if (!good) {
      r = await req('launch_1', 'ssap://system.launcher/launch', {
        'id': 'com.webos.app.browser',
        'params': {'target': url},
      });
      good = r['type'] == 'response' && r['returnValue'] != false;
    }
    if (good) {
      unawaited(req('toast_1', 'ssap://system.notifications/createToast', {'message': 'CYRUS TOURIST ✓'}));
    }
    await Future<void>.delayed(const Duration(milliseconds: 600));
    await socket.close();
    return good
        ? const TvConnectResult(true, 'مرورگر تلویزیون ال‌جی باز شد.')
        : const TvConnectResult(false, 'ال‌جی وصل شد اما مرورگر باز نشد');
  }

  // ------------------------------------------------------------------ Samsung Tizen

  Future<TvConnectResult> _samsung(String ip, String url, TvStatus? status) async {
    final prefs = await SharedPreferences.getInstance();
    final keyName = 'tvkey_samsung_$ip';
    final name = base64.encode(utf8.encode(_appName));
    final token = prefs.getString(keyName);
    WebSocket? ws;
    for (final u in [
      'wss://$ip:8002/api/v2/channels/samsung.remote.control?name=$name${token != null ? '&token=$token' : ''}',
      'ws://$ip:8001/api/v2/channels/samsung.remote.control?name=$name',
    ]) {
      try {
        ws = await _ws(u);
        break;
      } catch (_) {}
    }
    if (ws == null) return const TvConnectResult(false, 'پورت کنترل سامسونگ باز نیست');
    final socket = ws;

    final connected = Completer<bool>();
    socket.listen((d) {
      try {
        final m = jsonDecode(d as String) as Map<String, dynamic>;
        final ev = '${m['event']}';
        if (ev == 'ms.channel.connect') {
          final data = m['data'];
          if (data is Map && data['token'] != null) prefs.setString(keyName, '${data['token']}');
          if (!connected.isCompleted) connected.complete(true);
        } else if (ev == 'ms.channel.unauthorized' || ev == 'ms.error') {
          if (!connected.isCompleted) connected.complete(false);
        }
      } catch (_) {}
    }, onDone: () {
      if (!connected.isCompleted) connected.complete(false);
    }, onError: (Object _) {
      if (!connected.isCompleted) connected.complete(false);
    });

    status?.call('اگر روی تلویزیون سامسونگ پیام «اجازه» آمد، آن را تأیید کنید.');
    final ok = await connected.future.timeout(const Duration(seconds: 40), onTimeout: () => false);
    if (!ok) {
      await socket.close();
      return const TvConnectResult(false, 'تلویزیون سامسونگ اجازه نداد');
    }
    status?.call('در حال باز کردن مرورگر تلویزیون…');
    socket.add(jsonEncode({
      'method': 'ms.channel.emit',
      'params': {
        'event': 'ed.apps.launch',
        'to': 'host',
        'data': {'appId': 'org.tizen.browser', 'action_type': 'NATIVE_LAUNCH', 'metaTag': url},
      },
    }));
    await Future<void>.delayed(const Duration(seconds: 1));
    await socket.close();
    return const TvConnectResult(true, 'مرورگر تلویزیون سامسونگ باز شد.');
  }

  // ------------------------------------------------------------------ Sony Bravia

  Future<TvConnectResult> _sony(String ip, String url, TvStatus? status, TvPinAsk? askPin) async {
    final prefs = await SharedPreferences.getInstance();
    final keyName = 'tvkey_sony_$ip';
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);

    Future<(int, String, String?)> post(String path, Map<String, dynamic> body, {String? cookie, String? basic}) async {
      final r = await client.postUrl(Uri.parse('http://$ip$path')).timeout(const Duration(seconds: 5));
      r.headers.contentType = ContentType('application', 'json', charset: 'utf-8');
      if (cookie != null) r.headers.set('Cookie', cookie);
      if (basic != null) r.headers.set('Authorization', 'Basic ${base64.encode(utf8.encode(basic))}');
      r.add(utf8.encode(jsonEncode(body)));
      final res = await r.close().timeout(const Duration(seconds: 8));
      final text = await res.transform(utf8.decoder).join();
      final setCookie = res.headers[HttpHeaders.setCookieHeader]?.map((c) => c.split(';').first).join('; ');
      return (res.statusCode, text, setCookie);
    }

    try {
      var cookie = prefs.getString(keyName);
      final regBody = {
        'method': 'actRegister',
        'id': 8,
        'version': '1.0',
        'params': [
          {'clientid': 'cyrustourist:1', 'nickname': _appName, 'level': 'private'},
          [
            {'value': 'yes', 'function': 'WOL'}
          ],
        ],
      };
      if (cookie == null) {
        status?.call('در حال ثبت دستگاه در تلویزیون سونی…');
        var r = await post('/sony/accessControl', regBody);
        if (r.$1 == 401) {
          final pin = askPin == null ? null : await askPin();
          if (pin == null || pin.isEmpty) return const TvConnectResult(false, 'کد PIN وارد نشد');
          r = await post('/sony/accessControl', regBody, basic: ':$pin');
        }
        if (r.$1 != 200 || r.$3 == null) return const TvConnectResult(false, 'سونی ثبت را نپذیرفت');
        cookie = r.$3;
        await prefs.setString(keyName, cookie!);
      }
      status?.call('در حال باز کردن مرورگر تلویزیون…');
      final open = await post(
        '/sony/appControl',
        {
          'method': 'setActiveApp',
          'id': 601,
          'version': '1.0',
          'params': [
            {'uri': 'localapp://webappruntime?url=${Uri.encodeComponent(url)}'}
          ],
        },
        cookie: cookie,
      );
      if (open.$1 == 401 || open.$1 == 403) {
        await prefs.remove(keyName);
        return const TvConnectResult(false, 'سونی دسترسی را رد کرد؛ دوباره امتحان کنید');
      }
      return open.$1 == 200 && !open.$2.contains('"error"')
          ? const TvConnectResult(true, 'مرورگر تلویزیون سونی باز شد.')
          : const TvConnectResult(false, 'سونی وصل شد اما مرورگر باز نشد');
    } finally {
      client.close(force: true);
    }
  }
}
