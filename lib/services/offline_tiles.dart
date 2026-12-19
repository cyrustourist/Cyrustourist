import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

import '../config/carto_config.dart';

/// پیشرفت دانلود نقشهٔ آفلاین
class OfflineProgress {
  const OfflineProgress(this.done, this.total, {this.finished = false, this.failed = false, this.missing = 0});

  final int done;
  final int total;
  final bool finished;
  final bool failed;

  /// کاشی‌هایی که بعد از چند بار تلاش هم دانلود نشدند (جای خالی در نقشهٔ آفلاین)
  final int missing;
}

/// نقشهٔ آفلاین دانلودی: کاربر یک محدوده را یک‌بار دانلود می‌کند و بعد بدون آنتن هم نمایش داده می‌شود.
/// کاشی‌ها در پوشهٔ دائمی داده‌های اپ ذخیره می‌شوند (نه پوشهٔ کش که سیستم یا اپ پاکش کند).
/// ترتیب نمایش هر کاشی: ۱) دانلود آفلاین  ۲) کش خودکار  ۳) OpenStreetMap  ۴) CARTO
class OfflineTiles {
  OfflineTiles._();

  /// سقف تعداد کاشی در هر دانلود (حدود ۷۰ مگابایت)؛ برای احترام به سرویس نقشه و حجم گوشی
  static const int maxTilesPerDownload = 4000;
  static const int approxTileBytes = 7 * 1024; // بعد از فشرده‌سازی JPEG (قبلاً حدود ۱۸ کیلوبایت PNG)

  /// کاشی PNG سرور را به JPEG (کیفیت ۷۲) تبدیل می‌کند؛ حدود ۶۰٪ کم‌حجم‌تر و نقشه آفلاین همان‌قدر خوانا.
  /// اگر چیزی خراب شد، بایت‌های اصلی دست‌نخورده برمی‌گردد. در isolate جدا اجرا می‌شود تا برنامه کند نشود.
  static Uint8List _shrinkSync(Uint8List b) {
    try {
      final im = img.decodeImage(b);
      if (im == null) return b;
      final out = Uint8List.fromList(img.encodeJpg(im, quality: 72));
      return out.length < b.length * 0.9 ? out : b;
    } catch (_) {
      return b;
    }
  }

  static Directory? _root;
  static Future<void>? _initF;

  static Future<void> init() => _initF ??= _doInit();

  static Future<void> _doInit() async {
    try {
      final d = await getApplicationSupportDirectory();
      final r = Directory('${d.path}/offline_tiles');
      await r.create(recursive: true);
      _root = r;
    } catch (_) {
      _root = null;
      _initF = null; // دفعهٔ بعد دوباره تلاش شود
    }
  }

  /// فایل کاشی (بدون بررسی وجود)؛ null اگر هنوز آماده نیست
  static File? fileFor(int z, int x, int y) {
    final r = _root;
    if (r == null) return null;
    return File('${r.path}/$z/${x}_$y.t');
  }

  /// مثل fileFor، ولی اگر پوشه هنوز آماده نیست صبر می‌کند (برای نمایش فوری نقشهٔ آفلاین)
  static Future<File?> fileForAsync(int z, int x, int y) async {
    await init();
    return fileFor(z, x, y);
  }

  static final ValueNotifier<OfflineProgress?> progress = ValueNotifier<OfflineProgress?>(null);
  static bool _cancel = false;

  /// تعداد کاشی‌های جاافتادهٔ آخرین دانلود (بعد از پایان دانلود خوانده می‌شود)
  static int lastMissing = 0;
  static bool get running => progress.value != null && !(progress.value!.finished || progress.value!.failed);

  static void cancel() => _cancel = true;

  // ---------- محاسبهٔ کاشی‌ها ----------
  static int _tx(double lon, int z) {
    final n = 1 << z;
    return (((lon + 180) / 360) * n).floor().clamp(0, n - 1);
  }

  static int _ty(double lat, int z) {
    final n = 1 << z;
    final l = lat.clamp(-85.0511, 85.0511) * math.pi / 180;
    final v = (1 - math.log(math.tan(l) + 1 / math.cos(l)) / math.pi) / 2 * n;
    return v.floor().clamp(0, n - 1);
  }

  static int count(double south, double west, double north, double east, int z0, int z1) {
    var total = 0;
    for (var z = z0; z <= z1; z++) {
      final x0 = _tx(west, z), x1 = _tx(east, z);
      final y0 = _ty(north, z), y1 = _ty(south, z);
      total += (x1 - x0 + 1) * (y1 - y0 + 1);
    }
    return total;
  }

  /// حجم فعلی نقشه‌های دانلودشده (بایت)
  static Future<int> usedBytes() async {
    await init();
    final r = _root;
    if (r == null || !await r.exists()) return 0;
    var total = 0;
    try {
      await for (final e in r.list(recursive: true, followLinks: false)) {
        if (e is File) total += await e.length();
      }
    } catch (_) {}
    return total;
  }

  static Future<void> clearAll() async {
    await init();
    final r = _root;
    if (r == null) return;
    try {
      if (await r.exists()) await r.delete(recursive: true);
      await r.create(recursive: true);
    } catch (_) {}
  }

  // ---------- دانلود ----------
  static Future<bool> download({
    required double south,
    required double west,
    required double north,
    required double east,
    required int z0,
    required int z1,
  }) async {
    if (running) return false;
    progress.value = const OfflineProgress(0, 0); // دیالوگ پیشرفت بلافاصله باز بماند
    await init();
    final root = _root;
    if (root == null) {
      progress.value = null;
      return false;
    }

    final todo = <List<int>>[];
    for (var z = z0; z <= z1; z++) {
      final x0 = _tx(west, z), x1 = _tx(east, z);
      final y0 = _ty(north, z), y1 = _ty(south, z);
      for (var x = x0; x <= x1; x++) {
        for (var y = y0; y <= y1; y++) {
          final f = fileFor(z, x, y)!;
          if (!await f.exists()) todo.add([z, x, y]);
        }
      }
    }

    _cancel = false;
    lastMissing = 0;
    final total = todo.length;
    var done = 0;
    var consecutiveFails = 0;
    var aborted = false;
    final failedTiles = <List<int>>[];
    progress.value = OfflineProgress(0, total);

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 6)
      ..userAgent = 'CyrusTourist/1.0 (cyrustourist.ir)';

    /// یک کاشی را تا ۳ بار امتحان می‌کند. true = ذخیره شد یا سرور می‌گوید کاشی ندارد (مثلاً وسط دریا).
    Future<bool> fetchTile(List<int> t) async {
      final f = fileFor(t[0], t[1], t[2])!;
      final url = CartoConfig.tileUrlWithKey
          .replaceAll('{z}', '${t[0]}')
          .replaceAll('{x}', '${t[1]}')
          .replaceAll('{y}', '${t[2]}');
      for (var attempt = 1; attempt <= 3 && !_cancel; attempt++) {
        try {
          final req = await client.getUrl(Uri.parse(url)).timeout(const Duration(seconds: 8));
          final res = await req.close().timeout(const Duration(seconds: 8));
          if (res.statusCode == 404 || res.statusCode == 204) {
            await res.drain<void>();
            return true; // کاشی وجود ندارد؛ تکرار فایده ندارد
          }
          final ct = res.headers.contentType?.mimeType ?? '';
          if (res.statusCode == 200 && ct.startsWith('image/')) {
            final b = BytesBuilder(copy: false);
            await for (final c in res.timeout(const Duration(seconds: 8))) {
              b.add(c);
            }
            var bytes = b.takeBytes();
            if (bytes.length > 80) {
              bytes = await compute(_shrinkSync, bytes);
              await f.parent.create(recursive: true);
              final tmp = File('${f.path}.tmp');
              await tmp.writeAsBytes(bytes, flush: false);
              await tmp.rename(f.path);
              return true;
            }
          } else {
            await res.drain<void>(); // 429 / 5xx: بعد از کمی صبر دوباره
          }
        } catch (_) {}
        if (attempt < 3) await Future<void>.delayed(Duration(milliseconds: 400 * attempt));
      }
      return false;
    }

    var next = 0;
    Future<void> worker() async {
      while (!_cancel && !aborted) {
        if (next >= todo.length) return;
        final t = todo[next++];
        final ok = await fetchTile(t);
        if (_cancel) return;
        if (ok) {
          consecutiveFails = 0;
        } else {
          failedTiles.add(t);
          // ۱۲ کاشی پشت‌سرهم بعد از چند تلاش هم نیامد: اینترنت یا سرویس در دسترس نیست
          if (++consecutiveFails >= 12) aborted = true;
        }
        done++;
        progress.value = OfflineProgress(done, total);
      }
    }

    try {
      await Future.wait([for (var i = 0; i < 4; i++) worker()]);
      // دور دوم: کاشی‌های جاافتاده یک‌بار دیگر (با سرعت کمتر)، تا نقشهٔ آفلاین جای خالی نداشته باشد
      if (!_cancel && !aborted && failedTiles.isNotEmpty) {
        final retry = List<List<int>>.of(failedTiles);
        failedTiles.clear();
        var ri = 0;
        Future<void> retryWorker() async {
          while (!_cancel) {
            if (ri >= retry.length) return;
            final t = retry[ri++];
            if (!await fetchTile(t)) failedTiles.add(t);
            if (_cancel) return;
          }
        }

        await Future.wait([for (var i = 0; i < 2; i++) retryWorker()]);
      }
    } finally {
      client.close(force: true);
    }

    lastMissing = failedTiles.length;
    final okAll = !aborted && !_cancel && failedTiles.isEmpty;
    progress.value = OfflineProgress(done, total, finished: okAll, failed: !okAll, missing: lastMissing);
    // فقط اگر در این فاصله دانلود تازه‌ای شروع نشده باشد پیشرفت پاک شود (وگرنه پنجرهٔ دانلود جدید زود بسته می‌شد)
    Timer(const Duration(seconds: 2), () {
      final p = progress.value;
      if (p != null && (p.finished || p.failed)) progress.value = null;
    });
    return okAll;
  }
}
