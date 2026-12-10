import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;

import 'hotspot_service.dart';

/// سرور «بیلیارد روی تلویزیون» (GameCast) داخل خود برنامه؛ همان کاری که gamecast/server.js روی کامپیوتر می‌کرد.
/// گوشی میزبان دو صفحه را روی شبکهٔ محلی می‌دهد:
///  • http://IP:8766/billiards.html  ← در مرورگر تلویزیون (میز و فیزیک روی تلویزیون اجرا می‌شود)
///  • http://IP:8766/billiards-pad.html ← در مرورگر گوشی‌ها (دستهٔ بازی، تا ۴ نفر)
/// و پیام‌ها را با وب‌سوکت `/ws` بین تلویزیون و دسته‌ها رد و بدل می‌کند. بدون اینترنت و بدون سرور بیرونی.
class GameCastServer {
  GameCastServer._();
  static final GameCastServer instance = GameCastServer._();

  static const int port = 8766;
  static const int maxPlayers = 4;
  static const List<String> _colors = <String>['#ff4d4d', '#3da5ff', '#46d160', '#ffd23d'];
  static const Map<String, String> _pages = <String, String>{
    '/': 'gamecast/public/billiards.html',
    '/billiards.html': 'gamecast/public/billiards.html',
    '/billiards-pad.html': 'gamecast/public/billiards-pad.html',
  };

  HttpServer? _srv;
  WebSocket? _tv;
  final List<WebSocket?> _players = List<WebSocket?>.filled(maxPlayers, null);
  final Map<WebSocket, String> _names = <WebSocket, String>{};

  bool get running => _srv != null;

  /// آیا مرورگر تلویزیون صفحهٔ بیلیارد را باز کرده و وصل است؟
  bool get tvConnected => _tv != null;

  /// تعداد دسته‌های (گوشی‌های) واردشده.
  int get playerCount => _players.where((p) => p != null).length;

  /// سرور را روشن می‌کند و آدرس پایه را برمی‌گرداند (مثلاً http://192.168.1.20:8766)؛ بدون شبکه null.
  Future<String?> start() async {
    if (_srv == null) {
      try {
        _srv = await HttpServer.bind(InternetAddress.anyIPv4, port, shared: true);
        _srv!.listen(_onRequest, onError: (Object _) {});
      } catch (_) {
        _srv = null;
        return null;
      }
    }
    final ip = await HotspotService.localIp();
    if (ip == null || ip.isEmpty) return null;
    return 'http://$ip:$port';
  }

  Future<void> stop() async {
    final s = _srv;
    _srv = null;
    final all = <WebSocket>[
      if (_tv != null) _tv!,
      for (final p in _players)
        if (p != null) p,
    ];
    _tv = null;
    for (var i = 0; i < maxPlayers; i++) {
      _players[i] = null;
    }
    _names.clear();
    for (final w in all) {
      try {
        await w.close();
      } catch (_) {}
    }
    try {
      await s?.close(force: true);
    } catch (_) {}
  }

  void _send(WebSocket? w, Object? obj) {
    if (w == null) return;
    try {
      w.add(jsonEncode(obj));
    } catch (_) {}
  }

  Future<void> _onRequest(HttpRequest r) async {
    try {
      final p = r.uri.path;
      if (p == '/ws' && WebSocketTransformer.isUpgradeRequest(r)) {
        final ws = await WebSocketTransformer.upgrade(r);
        ws.pingInterval = const Duration(seconds: 15);
        _attach(ws);
        return;
      }
      final asset = _pages[p];
      if (asset == null) {
        r.response.statusCode = HttpStatus.notFound;
        await r.response.close();
        return;
      }
      final d = await rootBundle.load(asset);
      r.response.headers.contentType = ContentType('text', 'html', charset: 'utf-8');
      r.response.headers.set('Cache-Control', 'no-store');
      r.response.add(d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes));
      await r.response.close();
    } catch (_) {
      try {
        r.response.statusCode = HttpStatus.notFound;
        await r.response.close();
      } catch (_) {}
    }
  }

  int _int(Object? v) {
    final n = v is num ? v.toDouble() : double.tryParse('$v');
    if (n == null || !n.isFinite) return 0;
    return n.round();
  }

  String _cut(String s, int runes) => String.fromCharCodes(s.runes.take(runes));

  void _attach(WebSocket ws) {
    var slot = -1;
    var isTv = false;
    var winStart = DateTime.now().millisecondsSinceEpoch;
    var winCount = 0;

    void gone() {
      if (isTv && identical(_tv, ws)) _tv = null;
      if (slot >= 0 && identical(_players[slot], ws)) {
        _players[slot] = null;
        _names.remove(ws);
        _send(_tv, <String, Object?>{'t': 'left', 'slot': slot});
      }
    }

    ws.listen(
      (Object? data) {
        if (data is! String || data.length > 4000) return;
        // حداکثر ۱۵۰ پیام در ثانیه از هر اتصال (جلوگیری از سیل پیام)
        final now = DateTime.now().millisecondsSinceEpoch;
        if (now - winStart >= 1000) {
          winStart = now;
          winCount = 0;
        }
        if (++winCount > 150) return;
        Map<String, dynamic> m;
        try {
          final j = jsonDecode(data);
          if (j is! Map) return;
          m = Map<String, dynamic>.from(j);
        } catch (_) {
          return;
        }
        final t = m['t'];
        if (isTv) {
          if (t == 'to') {
            final s = _int(m['slot']);
            if (s >= 0 && s < maxPlayers) _send(_players[s], m['d']);
            return;
          }
          if (t == 'all') {
            for (final p in _players) {
              _send(p, m['d']);
            }
            return;
          }
        }
        if (t == 'tv') {
          if (slot >= 0) return; // دسته‌ای که وارد شده نمی‌تواند تلویزیون شود
          _tv = ws;
          isTv = true;
          for (var i = 0; i < maxPlayers; i++) {
            final p = _players[i];
            if (p != null) {
              _send(_tv, <String, Object?>{'t': 'joined', 'slot': i, 'name': _names[p] ?? '', 'color': _colors[i]});
            }
          }
          return;
        }
        if (t == 'join') {
          if (slot >= 0 || isTv) return;
          final i = _players.indexOf(null);
          if (i < 0) {
            _send(ws, <String, Object?>{'t': 'full'});
            return;
          }
          final raw = '${m['name'] ?? ''}'.trim();
          final name = raw.isEmpty ? 'بازیکن' : _cut(raw, 12);
          slot = i;
          _players[i] = ws;
          _names[ws] = name;
          _send(ws, <String, Object?>{'t': 'welcome', 'slot': i, 'color': _colors[i]});
          _send(_tv, <String, Object?>{'t': 'joined', 'slot': i, 'name': name, 'color': _colors[i]});
          return;
        }
        if (t == 'ping') {
          _send(ws, <String, Object?>{'t': 'pong', 'ts': m['ts']});
          return;
        }
        if (t == 'in' && slot >= 0) {
          final v = _int(m['v']).clamp(-10000, 10000);
          _send(_tv, <String, Object?>{'t': 'in', 'slot': slot, 'k': _cut('${m['k']}', 10), 'v': v});
        }
      },
      onDone: gone,
      onError: (Object _) => gone(),
      cancelOnError: true,
    );
  }
}
