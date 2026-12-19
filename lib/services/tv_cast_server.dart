import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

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

  // ───────── «دستهٔ تلویزیون»: تصویر خودِ بازی (بدون ضبط صفحه و بدون Miracast) ─────────
  // گوشی بازی را اجرا می‌کند و هر فریمِ JPEG را اینجا می‌دهد؛ مرورگر تلویزیون http://IP:8765/pad را باز می‌کند.
  final List<_PadClient> _padClients = <_PadClient>[];
  Uint8List? _padFrame;

  /// تعداد تلویزیون‌هایی که همین الان تصویر دسته را می‌بینند.
  int get padClients => _padClients.length;

  /// آدرس صفحهٔ تصویر برای مرورگر تلویزیون (سرور را هم روشن می‌کند)؛ بدون شبکه null.
  Future<String?> padUrl() async {
    final base = await start();
    return base == null ? null : '$base/pad';
  }

  /// یک فریم JPEG از بازی؛ برای همهٔ تلویزیون‌های وصل پخش می‌شود (فریم‌های عقب‌مانده دور ریخته می‌شوند).
  void pushPadFrame(Uint8List jpeg) {
    _padFrame = jpeg;
    if (_padClients.isEmpty) return;
    final head = Uint8List.fromList('--cyrusframe\r\nContent-Type: image/jpeg\r\nContent-Length: ${jpeg.length}\r\n\r\n'.codeUnits);
    for (final c in List<_PadClient>.from(_padClients)) {
      if (c.busy) continue;
      c.busy = true;
      try {
        c.res.add(head);
        c.res.add(jpeg);
        c.res.add(const <int>[13, 10]);
        c.res.flush().then((_) {
          c.busy = false;
        }, onError: (Object _) {
          _padGone(c);
        });
      } catch (_) {
        _padGone(c);
      }
    }
  }

  void _padGone(_PadClient c) {
    if (_padClients.remove(c)) {
      try {
        c.res.close();
      } catch (_) {}
      onPadCount?.call(_padClients.length);
    }
  }

  /// تعداد تلویزیون‌های «دسته» تغییر کرد.
  void Function(int count)? onPadCount;

  /// مرورگر تلویزیون نرخ تازه‌سازی واقعی خودش (هرتز) را گزارش کرد.
  void Function(int hz)? onPadHz;

  /// فقط پخش تصویر دسته را می‌بندد (سرور مسابقهٔ چندنفره می‌ماند).
  void padStop() {
    for (final c in List<_PadClient>.from(_padClients)) {
      _padGone(c);
    }
    _padFrame = null;
  }

  static const String _padPage = '''<!doctype html><html><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>CYRUS TOURIST</title>
<style>html,body{margin:0;height:100%;background:#000;overflow:hidden}
#v{position:absolute;left:0;top:0;width:100%;height:100%;object-fit:contain}
#m{position:absolute;left:0;right:0;top:42%;text-align:center;color:#ffd36a;font:700 30px sans-serif}</style></head>
<body><img id="v" alt=""><div id="m">CYRUS TOURIST<br><span style="font-size:20px;color:#fff">...</span></div>
<script>
var v=document.getElementById('v'),m=document.getElementById('m'),mode='mjpg',fails=0;
function start(){v.src='/pad.mjpg?t='+new Date().getTime()}
function poll(){v.src='/pad.jpg?t='+new Date().getTime();setTimeout(function(){if(mode==='snap')poll()},80)}
v.onload=function(){m.style.display='none';fails=0};
var best=0,tries=0;function snap(a){var STD=[24,25,30,48,50,60,72,75,90,100,120],b=STD[0];for(var i=0;i<STD.length;i++)if(Math.abs(STD[i]-a)<Math.abs(b-a))b=STD[i];return b}
function meas(){var n=0,t0=0,raf=window.requestAnimationFrame||function(f){return setTimeout(function(){f(new Date().getTime())},16)};
function tick(t){if(!t0)t0=t;n++;if(t-t0<1500)raf(tick);else{var h=snap(n*1000/(t-t0));if(h>best){best=h;(new Image()).src='/pad.hz?v='+h+'&t='+new Date().getTime()}if(++tries<3)setTimeout(meas,6000)}}raf(tick)}
setTimeout(meas,1500);
v.onerror=function(){if(mode==='mjpg'){fails++;if(fails>2){mode='snap';poll()}else setTimeout(start,800)}};
start();
</script></body></html>''';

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
    padStop();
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
      if (p == '/pad' || p == '/pad/') {
        r.response.headers.contentType = ContentType('text', 'html', charset: 'utf-8');
        r.response.headers.set('Cache-Control', 'no-store');
        r.response.write(_padPage);
        await r.response.close();
        return;
      }
      if (p == '/pad.hz') {
        final v = int.tryParse(r.uri.queryParameters['v'] ?? '');
        if (v != null && v >= 20 && v <= 240) onPadHz?.call(v);
        r.response.statusCode = HttpStatus.noContent;
        await r.response.close();
        return;
      }
      if (p == '/pad.jpg') {
        final f = _padFrame;
        if (f == null) {
          r.response.statusCode = HttpStatus.serviceUnavailable;
        } else {
          r.response.headers.contentType = ContentType('image', 'jpeg');
          r.response.headers.set('Cache-Control', 'no-store');
          r.response.add(f);
        }
        await r.response.close();
        return;
      }
      if (p == '/pad.mjpg') {
        final res = r.response;
        res.bufferOutput = false;
        res.headers.set('Content-Type', 'multipart/x-mixed-replace; boundary=cyrusframe');
        res.headers.set('Cache-Control', 'no-store');
        res.headers.set('Connection', 'close');
        final c = _PadClient(res);
        _padClients.add(c);
        onPadCount?.call(_padClients.length);
        // اگر فریمی هست، همین الان نشان بده
        final f = _padFrame;
        if (f != null) {
          c.busy = true;
          try {
            res.add(Uint8List.fromList('--cyrusframe\r\nContent-Type: image/jpeg\r\nContent-Length: ${f.length}\r\n\r\n'.codeUnits));
            res.add(f);
            res.add(const <int>[13, 10]);
            res.flush().then((_) {
          c.busy = false;
        }, onError: (Object _) {
          _padGone(c);
        });
          } catch (_) {
            _padGone(c);
          }
        }
        // وقتی تلویزیون بست، res.done کامل می‌شود
        res.done.then((_) {
          _padGone(c);
        }, onError: (Object _) {
          _padGone(c);
        });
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

class _PadClient {
  _PadClient(this.res);
  final HttpResponse res;
  bool busy = false;
}
