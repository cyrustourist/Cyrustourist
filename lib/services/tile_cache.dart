// کش خودکار کاشی‌های نقشه روی حافظهٔ گوشی (بدون وابستگی جدید).
//
// ترتیب کار برای هر کاشی:
//   ۱) اگر در کش بود، فوراً از روی دیسک نمایش داده می‌شود (حتی بدون اینترنت)
//   ۲) اگر کش از «maxAge» قدیمی‌تر بود، همان لحظه نمایش داده می‌شود و در پس‌زمینه
//      با «درخواست شرطی» (If-None-Match / ETag، طبق سیاست OpenStreetMap) بررسی می‌شود:
//      اگر سرور 304 بدهد فقط تاریخ کش تمدید می‌شود (بدون دانلود دوباره)،
//      اگر 200 بدهد کاشی جدید جایگزین می‌شود و دفعهٔ بعد تازه دیده می‌شود
//   ۳) اگر در کش نبود، از اینترنت گرفته، ذخیره و نمایش داده می‌شود
// کش در پوشهٔ دائمی داده‌های اپ است (نه پوشهٔ cache که اندروید یا «پاک کردن کش» حذفش کند)؛
// سقف حجم حدود ۴۰۰ مگابایت و فقط قدیمی‌ترین‌ها حذف می‌شوند.
// وقتی اینترنت قطع است، به‌جای منتظر ماندن برای هر کاشی، چند ثانیه حالت «آفلاین» فعال می‌شود.

import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:path_provider/path_provider.dart';

import 'offline_tiles.dart';

class TileDiskCache {
  TileDiskCache._();

  static const int maxBytes = 400 * 1024 * 1024;
  static const int trimTo = 300 * 1024 * 1024;
  static bool _trimScheduled = false;

  static final HttpClient _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 3)
    ..idleTimeout = const Duration(seconds: 30)
    ..maxConnectionsPerHost = 8;

  // ---------- پوشهٔ دائمی ----------
  static Directory? _root;
  static Future<void>? _initF;

  static Future<void> init() => _initF ??= _doInit();

  static Future<void> _doInit() async {
    try {
      final d = await getApplicationSupportDirectory();
      final r = Directory('${d.path}/tilecache');
      await r.create(recursive: true);
      _root = r;
    } catch (_) {
      _root = Directory('${Directory.systemTemp.path}/tilecache');
    }
  }

  /// مسیر کاشی بدون انتظار (اگر پوشه آماده باشد)؛ بعد از اولین بار همیشه آماده است
  static File? fileForSync(String layerId, int z, int x, int y) {
    final r = _root;
    return r == null ? null : File('${r.path}/$layerId/${z}_${x}_$y.t');
  }

  /// خواندن سریع یک فایل کوچک (کاشی ~۲۰ کیلوبایت). خواندن هم‌زمان برای فایل‌های کوچک
  /// از چند رفت‌وبرگشت async سریع‌تر است؛ فایل نبود یعنی null (بدون exists جداگانه).
  static Uint8List? readSync(File f) {
    try {
      final b = f.readAsBytesSync();
      return b.isEmpty ? null : b;
    } catch (_) {
      return null;
    }
  }

  static Future<File> fileFor(String layerId, int z, int x, int y) async {
    await init();
    return File('${_root!.path}/$layerId/${z}_${x}_$y.t');
  }

  // ---------- حالت آفلاین سریع ----------
  // سه خطای شبکه‌ی پیاپی = اینترنت نیست؛ ۳۰ ثانیه درخواست شبکه نمی‌فرستیم
  // تا کاشی‌های ذخیره‌شده بدون معطلی (۵ تا ۸ ثانیه برای هر کاشی) نمایش داده شوند.
  static int _fails = 0;
  static DateTime _downUntil = DateTime.fromMillisecondsSinceEpoch(0);
  static bool get isDown => DateTime.now().isBefore(_downUntil);

  static void _netOk() {
    _fails = 0;
    _downUntil = DateTime.fromMillisecondsSinceEpoch(0);
  }

  static void _netBad() {
    if (++_fails >= 3) {
      _fails = 0;
      // کوتاه نگه داشته می‌شود تا با برگشت اینترنت/VPN نقشه سریع دوباره بارگذاری شود
      _downUntil = DateTime.now().add(const Duration(seconds: 10));
    }
  }

  /// برای دکمهٔ «تلاش دوباره»: وضعیت قطعی پاک می‌شود و درخواست‌ها دوباره فرستاده می‌شوند
  static void resetNet() {
    _fails = 0;
    _tileFails = 0;
    _downUntil = DateTime.fromMillisecondsSinceEpoch(0);
    failing.value = false;
  }

  /// true = چند کاشی آنلاین پشت‌سرهم بارگذاری نشد (اینترنت قطع یا سرور کاشی فیلتر است)
  static final ValueNotifier<bool> failing = ValueNotifier<bool>(false);
  static int _tileFails = 0;

  static void noteTileFail() {
    if (++_tileFails >= 6 && !failing.value) failing.value = true;
  }

  static void noteTileOk() {
    _tileFails = 0;
    if (failing.value) failing.value = false;
  }

  /// دانلود یک کاشی؛ در صورت هر مشکلی null (هیچ‌وقت صفحهٔ خطا در کش ذخیره نمی‌شود)
  static File _etagFile(File file) => File('${file.path}.etag');

  static Future<String?> readEtag(File file) async {
    try {
      final f = _etagFile(file);
      if (await f.exists()) {
        final t = (await f.readAsString()).trim();
        return t.isEmpty ? null : t;
      }
    } catch (_) {}
    return null;
  }

  /// [etag] داده شود: درخواست شرطی؛ 304 یعنی بدون تغییر (تاریخ کش تمدید می‌شود و null برمی‌گردد)
  static Future<Uint8List?> download(
      String url, Map<String, String> headers, File file,
      {String? etag}) async {
    if (isDown) return null;
    try {
      final req = await _client.getUrl(Uri.parse(url));
      headers.forEach(req.headers.set);
      if (etag != null && etag.isNotEmpty) {
        req.headers.set(HttpHeaders.ifNoneMatchHeader, etag);
      }
      final res = await req.close().timeout(const Duration(seconds: 8));
      _netOk(); // سرور جواب داد = اینترنت هست
      if (res.statusCode == 304) {
        await res.drain<void>();
        try {
          await file.setLastModified(DateTime.now());
        } catch (_) {}
        return null;
      }
      if (res.statusCode != 200) {
        await res.drain<void>();
        return null;
      }
      final newEtag = res.headers.value(HttpHeaders.etagHeader);
      final ct = res.headers.contentType?.mimeType ?? '';
      if (ct.isNotEmpty && !ct.startsWith('image/')) {
        await res.drain<void>();
        return null;
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in res.timeout(const Duration(seconds: 8))) {
        builder.add(chunk);
      }
      final bytes = builder.takeBytes();
      if (bytes.length < 80) return null;
      try {
        await file.parent.create(recursive: true);
        final tmp = File('${file.path}.tmp');
        await tmp.writeAsBytes(bytes, flush: false);
        await tmp.rename(file.path);
        final ef = _etagFile(file);
        if (newEtag != null && newEtag.isNotEmpty) {
          await ef.writeAsString(newEtag);
        } else if (await ef.exists()) {
          await ef.delete();
        }
      } catch (_) {}
      return bytes;
    } catch (_) {
      _netBad();
      return null;
    }
  }

  /// یک بار در هر اجرا (با تأخیر) حجم کش را کنترل می‌کند
  static void scheduleTrim() {
    if (_trimScheduled) return;
    _trimScheduled = true;
    Timer(const Duration(seconds: 25), () async {
      try {
        await init();
        final path = _root!.path;
        // شمارش و پاک‌سازی در isolate جدا تا نقشه و اسکرول هیچ‌وقت نلغزد
        await Isolate.run(() => _trimSync(path, maxBytes, trimTo));
      } catch (_) {}
    });
  }

  static void _trimSync(String path, int maxBytes, int trimTo) {
    final root = Directory(path);
    if (!root.existsSync()) return;
    final files = <File>[];
    final sizes = <int>[];
    final times = <DateTime>[];
    var total = 0;
    for (final e in root.listSync(recursive: true, followLinks: false)) {
      if (e is File) {
        final st = e.statSync();
        files.add(e);
        sizes.add(st.size);
        times.add(st.modified);
        total += st.size;
      }
    }
    if (total <= maxBytes) return;
    final order = List<int>.generate(files.length, (i) => i)..sort((a, b) => times[a].compareTo(times[b]));
    for (final i in order) {
      if (total <= trimTo) break;
      try {
        files[i].deleteSync();
        total -= sizes[i];
      } catch (_) {}
    }
  }
}

/// فقط کاشی‌های «نقشهٔ آفلاین دانلودشده» را از حافظهٔ گوشی می‌خواند (بدون هیچ درخواست اینترنتی).
/// کاشی‌ای که دانلود نشده باشد شفاف می‌ماند تا لایه‌های زیرین (پایهٔ ایران) و آنلاین دیده شوند.
class OfflineFileTileProvider extends TileProvider {
  OfflineFileTileProvider() {
    OfflineTiles.init();
  }

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      _OfflineFileImage(coordinates.z, coordinates.x, coordinates.y);
}

// PNG شفاف ۱×۱
final Uint8List _kClearPng = Uint8List.fromList(<int>[
  0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d, 0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01,
  0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0x1f, 0x15, 0xc4, 0x89, 0x00, 0x00, 0x00, 0x0d, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9c, 0x63, 0x00, 0x01, 0x00, 0x00, 0x05, 0x00, 0x01, 0x0d, 0x0a, 0x2d, 0xb4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4e, 0x44, 0xae, 0x42, 0x60, 0x82,
]);

class _OfflineFileImage extends ImageProvider<_OfflineFileImage> {
  const _OfflineFileImage(this.z, this.x, this.y);
  final int z, x, y;

  @override
  Future<_OfflineFileImage> obtainKey(ImageConfiguration configuration) => SynchronousFuture<_OfflineFileImage>(this);

  @override
  ImageStreamCompleter loadImage(_OfflineFileImage key, ImageDecoderCallback decode) {
    return MultiFrameImageStreamCompleter(codec: _load(decode), scale: 1.0, debugLabel: 'offline $z/$x/$y');
  }

  Future<ui.Codec> _load(ImageDecoderCallback decode) async {
    Uint8List? b;
    try {
      final f = OfflineTiles.fileFor(z, x, y) ?? await OfflineTiles.fileForAsync(z, x, y);
      b = f == null ? null : TileDiskCache.readSync(f);
    } catch (_) {}
    return decode(await ui.ImmutableBuffer.fromUint8List(b ?? _kClearPng));
  }

  @override
  bool operator ==(Object other) => other is _OfflineFileImage && other.z == z && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(z, x, y);
}

/// TileProvider با کش دیسکی (جایگزین NetworkTileProvider)
class CachedTileProvider extends TileProvider {
  CachedTileProvider({
    required this.layerId,
    required this.maxAge,
    String userAgent = 'CyrusTourist/1.0 (cyrustourist.ir)',
  }) : super(headers: {'User-Agent': userAgent}) {
    TileDiskCache.scheduleTrim();
    OfflineTiles.init();
    TileDiskCache.init();
    _bumpImageCache();
  }

  static bool _cacheBumped = false;

  /// کاشی‌های بیشتری در حافظه می‌مانند؛ برگشتن به جاهای دیده‌شده بدون خواندن دوباره‌ی دیسک
  static void _bumpImageCache() {
    if (_cacheBumped) return;
    _cacheBumped = true;
    try {
      final c = PaintingBinding.instance.imageCache;
      if (c.maximumSize < 1500) c.maximumSize = 1500;
      if (c.maximumSizeBytes < 200 * 1024 * 1024) c.maximumSizeBytes = 200 * 1024 * 1024;
    } catch (_) {}
  }

  final String layerId;
  final Duration maxAge;

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    final url = getTileUrl(coordinates, options);
    return _CachedTileImage(url, layerId, coordinates.z, coordinates.x, coordinates.y,
        Map<String, String>.of(headers), maxAge);
  }
}

class _CachedTileImage extends ImageProvider<_CachedTileImage> {
  const _CachedTileImage(this.url, this.layerId, this.z, this.x, this.y, this.headers, this.maxAge);

  final String url;
  final String layerId;
  final int z, x, y;
  final Map<String, String> headers;
  final Duration maxAge;

  @override
  Future<_CachedTileImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<_CachedTileImage>(this);

  @override
  ImageStreamCompleter loadImage(
      _CachedTileImage key, ImageDecoderCallback decode) {
    return MultiFrameImageStreamCompleter(
      codec: _load(key, decode),
      scale: 1.0,
      debugLabel: key.url,
    );
  }

  Future<ui.Codec> _load(_CachedTileImage key, ImageDecoderCallback decode) async {
    // ۱) نقشهٔ آفلاینِ دانلودشده (بدون اینترنت، بدون صفحهٔ سفید).
    //    قبلاً اگر پوشه هنوز آماده نشده بود این مرحله رد می‌شد؛ حالا صبر می‌کنیم تا آماده شود.
    if (key.layerId == 'osm' || key.layerId == 'carto') {
      try {
        final off = OfflineTiles.fileFor(key.z, key.x, key.y) ?? await OfflineTiles.fileForAsync(key.z, key.x, key.y);
        final ob = off == null ? null : TileDiskCache.readSync(off);
        if (ob != null) {
          return await decode(await ui.ImmutableBuffer.fromUint8List(ob));
        }
      } catch (_) {}
    }

    // ۲) کش دائمی (کاشی‌هایی که قبلاً دیده شده‌اند؛ برای همهٔ لایه‌ها)
    final file = TileDiskCache.fileForSync(key.layerId, key.z, key.x, key.y) ??
        await TileDiskCache.fileFor(key.layerId, key.z, key.x, key.y);
    Uint8List? bytes = TileDiskCache.readSync(file);
    var stale = false;
    if (bytes != null) {
      try {
        stale = DateTime.now().difference(file.lastModifiedSync()) > key.maxAge;
      } catch (_) {}
    }

    // اگر کش همین لایه خالی بود، کش لایهٔ هم‌خانواده (osm ↔ carto) را امتحان می‌کنیم؛
    // وقتی اینترنت قطع است و برنامه از OSM به CARTO سوئیچ کرده، کاشی‌های قبلاً دیده‌شده خالی نمانند.
    if ((bytes == null || bytes.isEmpty) && TileDiskCache.isDown &&
        (key.layerId == 'osm' || key.layerId == 'carto')) {
      try {
        final other = key.layerId == 'osm' ? 'carto' : 'osm';
        final of = await TileDiskCache.fileFor(other, key.z, key.x, key.y);
        final ob = TileDiskCache.readSync(of);
        if (ob != null) {
          return await decode(await ui.ImmutableBuffer.fromUint8List(ob));
        }
      } catch (_) {}
    }

    if (bytes != null && bytes.isNotEmpty) {
      try {
        final codec = await decode(await ui.ImmutableBuffer.fromUint8List(bytes));
        if (stale && !TileDiskCache.isDown) {
          // نمایش فوری نسخهٔ قبلی؛ نسخهٔ تازه در پس‌زمینه جایگزین می‌شود
          final et = await TileDiskCache.readEtag(file);
          unawaited(TileDiskCache.download(key.url, key.headers, file, etag: et));
        }
        return codec;
      } catch (_) {
        try {
          await file.delete();
        } catch (_) {}
      }
    }

    // ۳) اینترنت
    final fresh = await TileDiskCache.download(key.url, key.headers, file);
    if (fresh != null) {
      TileDiskCache.noteTileOk();
    } else {
      TileDiskCache.noteTileFail();
    }
    if (fresh == null) {
      // لایه‌های دیگر (عوارض، دوچرخه، ماهواره): اگر کاشی خودشان نبود و اینترنت هم نیست،
      // نقشهٔ آفلاینِ دانلودشده نشان داده می‌شود تا به‌جای جای خالی، نقشهٔ پایه دیده شود.
      // (این کاشی‌ها روی حافظهٔ گوشی‌اند؛ حجم APK تغییری نمی‌کند.) لایهٔ نام‌ها شفاف است و استثناست.
      if (key.layerId != 'carto-labels') {
        try {
          final off = OfflineTiles.fileFor(key.z, key.x, key.y) ?? await OfflineTiles.fileForAsync(key.z, key.x, key.y);
          final ob = off == null ? null : TileDiskCache.readSync(off);
          if (ob != null) {
            return await decode(await ui.ImmutableBuffer.fromUint8List(ob));
          }
        } catch (_) {}
      }
      throw StateError('tile unavailable: ${key.url}');
    }
    return decode(await ui.ImmutableBuffer.fromUint8List(fresh));
  }

  @override
  bool operator ==(Object other) =>
      other is _CachedTileImage && other.url == url;

  @override
  int get hashCode => url.hashCode;
}
