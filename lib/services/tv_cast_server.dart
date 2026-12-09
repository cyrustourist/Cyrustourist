import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;

import 'hotspot_service.dart';

/// سرور کوچک «نمایش روی تلویزیون» (کاربر پنجم مسابقه).
/// گوشی میزبان همین صفحهٔ مسابقه (traffic.html) را روی شبکهٔ محلی می‌دهد؛ مرورگر تلویزیون آدرس
/// http://IP:8765/tv را باز می‌کند و با وب‌سوکت `/ws` پیام‌های مسابقه را زنده می‌گیرد.
/// تلویزیون فقط نگاه می‌کند و هیچ فرمانی به بازی نمی‌دهد. بدون اینترنت و بدون سرور بیرونی.
class TvCastServer {
  TvCastServer._();
  static final TvCastServer instance = TvCastServer._();

  static const int port = 8765;

  HttpServer? _srv;
  final List<WebSocket> _tvs = <WebSocket>[];
  String? _cfg; // آخرین پیام «شروع مسابقه» تا تلویزیونِ دیرآمده هم وارد شود
  String? _lobby;

  /// تعداد تلویزیون‌های وصل‌شده تغییر کرد.
  void Function(int count)? onCount;

  /// سرور را روشن می‌کند و آدرس پایه را برمی‌گرداند (مثلاً http://192.168.1.20:8765)؛ بدون شبکه null.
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

  /// پیام بازی (همان متنی که به گوشی‌های دیگر می‌رود) را برای تلویزیون می‌فرستد.
  void push(String raw) {
    if (raw.startsWith('{"k":"tv"')) {
      if (raw.contains('"t":"cfg"')) {
        _cfg = raw;
      } else if (raw.contains('"t":"lobby"')) {
        _lobby = raw;
      } else if (raw.contains('"t":"reset"')) {
        _cfg = null;
        _lobby = null;
      }
    }
    if (_tvs.isEmpty) return;
    for (final w in List<WebSocket>.from(_tvs)) {
      try {
        w.add(raw);
      } catch (_) {}
    }
  }

  Future<void> stop() async {
    final s = _srv;
    _srv = null;
    _cfg = null;
    _lobby = null;
    for (final w in List<WebSocket>.from(_tvs)) {
      try {
        await w.close();
      } catch (_) {}
    }
    _tvs.clear();
    try {
      await s?.close(force: true);
    } catch (_) {}
  }

  void _gone(WebSocket w) {
    if (_tvs.remove(w)) onCount?.call(_tvs.length);
  }

  Future<void> _onRequest(HttpRequest r) async {
    try {
      final p = r.uri.path;
      if (p == '/ws') {
        final ws = await WebSocketTransformer.upgrade(r);
        _tvs.add(ws);
        onCount?.call(_tvs.length);
        final l = _lobby, c = _cfg;
        if (l != null) ws.add(l);
        if (c != null) ws.add(c);
        ws.listen((_) {}, onDone: () => _gone(ws), onError: (Object _) => _gone(ws), cancelOnError: true);
        return;
      }
      String? asset;
      var type = ContentType('text', 'html', charset: 'utf-8');
      if (p == '/tv' || p == '/tv/' || p == '/') {
        asset = 'assets/games/traffic.html';
      } else if (p.startsWith('/images/') && !p.contains('..')) {
        asset = 'assets/images/${p.substring(8)}';
        type = ContentType('image', 'jpeg');
      }
      if (asset == null) {
        r.response.statusCode = HttpStatus.notFound;
        await r.response.close();
        return;
      }
      final d = await rootBundle.load(asset);
      r.response.headers.contentType = type;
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
}
