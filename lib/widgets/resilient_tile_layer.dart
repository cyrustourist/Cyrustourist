import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import '../services/safe_prefs.dart';

import '../config/carto_config.dart';
import '../core/language/menu_translations.dart';
import '../services/offline_tiles.dart';
import '../services/tile_cache.dart';

/// آدرس کاشی ماهواره (خالی = گزینه‌های ماهواره در دکمهٔ لایه‌ها نمایش داده نمی‌شود).
/// Esri از ایران مسدود است. نمونه با Mapbox (توکن خودتان):
/// 'https://api.mapbox.com/styles/v1/mapbox/satellite-v9/tiles/256/{z}/{x}/{y}?access_token=TOKEN'
/// هر سرویس دیگری که کاشی {z}/{x}/{y} بدهد و از ایران باز شود هم همین‌جا گذاشته می‌شود.
const String kSatelliteUrlTemplate = '';

bool get kHasSatellite => kSatelliteUrlTemplate.isNotEmpty;

/// نوع لایهٔ نقشه (انتخاب کاربر، ماندگار)
/// ترتیب مقادیر را عوض نکنید (اندیس در حافظه ذخیره می‌شود)؛ گزینه‌های جدید فقط به انتها اضافه شوند.
/// cyclo / sentinel / sentinelHybrid رایگان‌اند و به توکن نیاز ندارند.
enum MapLayerKind { standard, terrain, satellite, hybrid, cyclo, sentinel, sentinelHybrid }

class MapLayerPref {
  MapLayerPref._();

  static const String _key = 'cyrus_map_layer_kind';
  static final ValueNotifier<MapLayerKind> kind =
      ValueNotifier<MapLayerKind>(MapLayerKind.standard);
  static bool _loaded = false;

  static Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final p = await SharedPreferences.getInstance();
      final i = p.getInt(_key) ?? 0;
      if (i >= 0 && i < MapLayerKind.values.length) {
        final k = MapLayerKind.values[i];
        final needsSat = k == MapLayerKind.satellite || k == MapLayerKind.hybrid;
        kind.value = (needsSat && !kHasSatellite) ? MapLayerKind.standard : k;
      }
    } catch (_) {}
  }

  static Future<void> set(MapLayerKind k) async {
    kind.value = k;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setInt(_key, k.index);
    } catch (_) {}
  }
}

String _lt(String fa, String en, String ar) {
  switch (MenuLanguage.current) {
    case 'en':
      return en;
    case 'ar':
      return ar;
    default:
      return fa;
  }
}

/// کاشی‌های رایگان با کش دیسکی
const Duration _kStdAge = Duration(days: 8); // سیاست OSM: حداقل ۷ روز نگه‌داری
const Duration _kSatAge = Duration(days: 90);

/// برای هر لایه فقط یک TileProvider ساخته می‌شود؛ با هر بازسازی ویجت، کاشی‌ها از نو بارگذاری نشوند
final Map<String, CachedTileProvider> _providers = <String, CachedTileProvider>{};

TileLayer _cachedLayer({
  required String id,
  required String url,
  required Duration age,
  required double maxZoom,
  required int nativeZoom,
  void Function(TileImage, Object, StackTrace?)? onError,
}) {
  return TileLayer(
    key: ValueKey('tile-$id'),
    urlTemplate: url,
    tileProvider: _providers.putIfAbsent(id, () => CachedTileProvider(layerId: id, maxAge: age)),
    maxNativeZoom: nativeZoom,
    maxZoom: maxZoom,
    // سرعت هنگام زوم/جابه‌جایی: کاشی‌های بیشتری آماده نگه داشته و پیش‌بارگذاری می‌شود
    // پیش‌بارگذاری کمتر = باز شدن اولیه و اسکرول سریع‌تر (هر حلقه‌ی اضافه چندین برابر کاشی می‌خواست)
    keepBuffer: 3,
    panBuffer: 1,
    // بدون محو شدن؛ لایه آفلاین زیر آن است و صفحه سفید دیده نمی‌شود
    tileDisplay: const TileDisplay.instantaneous(),
    // کاشی‌ای که خطا داد، با جابه‌جایی بعدی دوباره تلاش می‌شود (به‌جای ماندن خالی)
    evictErrorTileStrategy: EvictErrorTileStrategy.notVisibleRespectMargin,
    errorTileCallback: onError ?? (_, __, ___) {},
  );
}

/// نمایش نام منبع نقشه (الزام حق نشر منابع رایگان)
class _MapAttribution extends StatelessWidget {
  const _MapAttribution(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 6,
      bottom: 2,
      child: IgnorePointer(
        child: Text(
          text,
          style: const TextStyle(
            color: Colors.black87,
            fontSize: 9,
            shadows: [Shadow(color: Colors.white, blurRadius: 3)],
          ),
        ),
      ),
    );
  }
}

/// نوار هشدار: وقتی کاشی‌های آنلاین نمی‌آیند و کاربر روی شهر زوم کرده، به‌جای صفحهٔ یکنواخت توضیح می‌دهد.
class _OnlineTilesNotice extends StatelessWidget {
  const _OnlineTilesNotice({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: TileDiskCache.failing,
      builder: (ctx, failing, _) {
        if (!failing) return const SizedBox.shrink();
        double zoom = 0;
        try {
          zoom = MapCamera.maybeOf(ctx)?.zoom ?? 0;
        } catch (_) {}
        if (zoom <= OfflineBaseTileLayer.nativeMaxZoom + 0.5) return const SizedBox.shrink();
        final rtl = MenuLanguage.current != 'en';
        return Positioned(
          left: 10,
          right: 10,
          bottom: 22,
          child: Directionality(
            textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
            child: Material(
              color: const Color(0xee0e2433),
              elevation: 6,
              borderRadius: BorderRadius.circular(14),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                child: Row(
                  children: [
                    const Icon(Icons.cloud_off_rounded, color: Color(0xffffd36a), size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _lt(
                          'نقشهٔ این شهر بارگذاری نشد. اینترنت را بررسی کنید؛ برای دیدن بدون اینترنت، یک بار با اینترنت این محدوده را از دکمهٔ لایه‌ها دانلود کنید.',
                          'City map could not load. Check your connection; to use it offline, download this area once from the layers button.',
                          'تعذر تحميل خريطة المدينة. تحقق من الاتصال؛ ولاستخدامها بدون إنترنت حمّل هذه المنطقة مرة واحدة من زر الطبقات.',
                        ),
                        style: const TextStyle(color: Colors.white, fontSize: 12, height: 1.5),
                      ),
                    ),
                    TextButton(
                      onPressed: onRetry,
                      child: Text(_lt('تلاش دوباره', 'Retry', 'إعادة'), style: const TextStyle(color: Color(0xff22e0ad), fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// دکمهٔ تغییر لایهٔ نقشه (استاندارد / عوارض زمین / ماهواره / ماهواره + نام‌ها)
class MapLayerButton extends StatelessWidget {
  const MapLayerButton({super.key, this.mini = false});
  final bool mini;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xff0e2433),
      elevation: 4,
      shape: const CircleBorder(),
      child: IconButton(
        tooltip: _lt('لایه‌های نقشه', 'Map layers', 'طبقات الخريطة'),
        onPressed: () => showMapLayerSheet(context),
        icon: const Icon(Icons.layers_rounded, color: Color(0xffffd36a)),
      ),
    );
  }
}

/// آخرین محدودهٔ دیده‌شدهٔ نقشه (برای دانلود نقشهٔ آفلاین)
class MapViewport {
  MapViewport._();
  static double south = 0, west = 0, north = 0, east = 0, zoom = -1;
  static bool get has => zoom >= 0;
}

class _ViewportReporter extends StatelessWidget {
  const _ViewportReporter();

  @override
  Widget build(BuildContext context) {
    try {
      final cam = MapCamera.maybeOf(context);
      if (cam != null) {
        final b = cam.visibleBounds;
        MapViewport.south = b.south;
        MapViewport.west = b.west;
        MapViewport.north = b.north;
        MapViewport.east = b.east;
        MapViewport.zoom = cam.zoom;
      }
    } catch (_) {}
    return const SizedBox.shrink();
  }
}

void _snack(BuildContext context, String text) {
  final m = ScaffoldMessenger.maybeOf(context);
  m?.showSnackBar(SnackBar(content: Text(text)));
}

/// دانلود نقشهٔ محدودهٔ فعلی برای استفاده بدون اینترنت
Future<void> offlineDownloadFlow(BuildContext context) async {
  if (!MapViewport.has || MapViewport.zoom < 9) {
    _snack(context, _lt('برای دانلود، نقشه را روی شهر یا منطقهٔ موردنظر زوم کنید (حداقل زوم ۹).',
        'To download, zoom the map to your city or area (zoom 9 or more).', 'للتحميل، قرّب الخريطة إلى مدينتك أو منطقتك.'));
    return;
  }
  if (OfflineTiles.running) {
    _snack(context, _lt('یک دانلود در حال انجام است.', 'A download is already running.', 'هناك تحميل قيد التنفيذ.'));
    return;
  }
  final z0 = MapViewport.zoom.floor().clamp(9, 16);
  var z1 = (z0 + 4).clamp(z0, 16);
  int cnt(int zz) => OfflineTiles.count(MapViewport.south, MapViewport.west, MapViewport.north, MapViewport.east, z0, zz);
  while (z1 > z0 && cnt(z1) > OfflineTiles.maxTilesPerDownload) {
    z1--;
  }
  final tiles = cnt(z1);
  if (tiles > OfflineTiles.maxTilesPerDownload) {
    _snack(context, _lt('محدوده بزرگ است؛ بیشتر زوم کنید.', 'Area is too large; zoom in more.', 'المنطقة كبيرة، قرّب أكثر.'));
    return;
  }
  final mb = (tiles * OfflineTiles.approxTileBytes / (1024 * 1024)).ceil();
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(_lt('دانلود نقشهٔ آفلاین', 'Download offline map', 'تحميل خريطة بدون إنترنت')),
      content: Text(_lt(
        'نقشهٔ همین محدوده (زوم $z0 تا $z1، حدود $tiles کاشی، نزدیک $mb مگابایت) روی گوشی ذخیره می‌شود تا بدون آنتن هم نمایش داده شود.',
        'This area (zoom $z0-$z1, about $tiles tiles, ~$mb MB) will be saved on your phone so it works without signal.',
        'سيتم حفظ هذه المنطقة (تقريباً $mb ميغابايت) على هاتفك لتعمل بدون إشارة.',
      )),
      actions: [
        TextButton(onPressed: () => Navigator.of(c).pop(false), child: Text(_lt('انصراف', 'Cancel', 'إلغاء'))),
        TextButton(onPressed: () => Navigator.of(c).pop(true), child: Text(_lt('دانلود', 'Download', 'تحميل'))),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;

  final snapshot = [MapViewport.south, MapViewport.west, MapViewport.north, MapViewport.east];
  final fut = OfflineTiles.download(south: snapshot[0], west: snapshot[1], north: snapshot[2], east: snapshot[3], z0: z0, z1: z1);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (c) => ValueListenableBuilder<OfflineProgress?>(
      valueListenable: OfflineTiles.progress,
      builder: (_, p, __) {
        final finished = p == null || p.finished || p.failed;
        if (finished && Navigator.of(c).canPop()) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (c.mounted && Navigator.of(c).canPop()) Navigator.of(c).pop();
          });
        }
        final frac = (p == null || p.total == 0) ? null : p.done / p.total;
        return AlertDialog(
          title: Text(_lt('در حال دانلود نقشه…', 'Downloading map…', 'جارٍ تحميل الخريطة…')),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            LinearProgressIndicator(value: frac),
            const SizedBox(height: 10),
            Text(p == null ? '' : '${p.done} / ${p.total}'),
          ]),
          actions: [TextButton(onPressed: OfflineTiles.cancel, child: Text(_lt('توقف', 'Stop', 'إيقاف')))],
        );
      },
    ),
  );
  final done = await fut;
  if (context.mounted) {
    _snack(context, done
        ? _lt('نقشه ذخیره شد؛ حالا بدون اینترنت هم کار می‌کند.', 'Map saved; it now works offline.', 'تم الحفظ، تعمل الخريطة الآن بدون إنترنت.')
        : (OfflineTiles.lastMissing > 0
            ? _lt('${OfflineTiles.lastMissing} کاشی دانلود نشد. دوباره «دانلود» را بزنید؛ فقط کاشی‌های جاافتاده گرفته می‌شود.',
                '${OfflineTiles.lastMissing} tiles failed. Tap Download again to fetch only the missing ones.', 'فشل تحميل ${OfflineTiles.lastMissing} بلاطة. اضغط تحميل مرة أخرى لتحميل الناقص فقط.')
            : _lt('دانلود کامل نشد (اینترنت قطع یا متوقف شد). هرچه دانلود شده بود ذخیره ماند.', 'Download incomplete. What was downloaded is kept.', 'لم يكتمل التحميل. تم الاحتفاظ بما تم تحميله.')));
  }
}

Future<void> showMapLayerSheet(BuildContext context) {
  final items = <List<Object>>[
    [MapLayerKind.standard, Icons.map_rounded, _lt('نقشه استاندارد', 'Standard map', 'خريطة عادية'), _lt('جاده‌ها و نام مکان‌ها، سریع‌ترین', 'Roads and place names, fastest', 'الطرق وأسماء الأماكن')],
    [MapLayerKind.terrain, Icons.terrain_rounded, _lt('عوارض زمین', 'Terrain', 'التضاريس'), _lt('کوه، دره، خطوط ارتفاع و مسیرهای پیاده', 'Mountains, contours and trails', 'الجبال وخطوط الارتفاع')],
    [MapLayerKind.satellite, Icons.satellite_alt_rounded, _lt('ماهواره (دیدن خانه‌ها)', 'Satellite (see buildings)', 'القمر الصناعي'), _lt('عکس هوایی خانه‌ها و روستاها', 'Aerial imagery of houses and villages', 'صور جوية للمنازل والقرى')],
    [MapLayerKind.cyclo, Icons.terrain_rounded, _lt('عوارض زمین ۲ (دوچرخه/پیاده)', 'Terrain 2 (cycling/hiking)', 'التضاريس ٢ (دراجات/مشي)'), _lt('خطوط ارتفاع، مسیرهای پیاده‌روی و کوهستان', 'Contours, hiking paths and mountains', 'خطوط الارتفاع ومسارات المشي والجبال')],
    [MapLayerKind.sentinel, Icons.satellite_rounded, _lt('ماهواره رایگان (عوارض طبیعی)', 'Free satellite (natural features)', 'قمر صناعي مجاني'), _lt('کوه، دشت، کویر، جنگل و دریا (دقت کم، بدون جزئیات خانه‌ها)', 'Mountains, deserts, forests and sea (low detail)', 'الجبال والصحراء والغابات والبحر')],
    [MapLayerKind.sentinelHybrid, Icons.layers_rounded, _lt('ماهواره رایگان + نام‌ها', 'Free satellite + labels', 'قمر صناعي مجاني + أسماء'), _lt('عوارض طبیعی همراه با نام جاده و مکان‌ها', 'Natural features with road and place names', 'التضاريس مع أسماء الطرق والأماكن')],
    [MapLayerKind.hybrid, Icons.layers_rounded, _lt('ماهواره + نام جاده‌ها', 'Satellite + labels', 'قمر صناعي + أسماء'), _lt('بهترین حالت برای پیدا کردن اقامتگاه', 'Best for locating a stay', 'الأفضل لتحديد الإقامة')],
  ];
  if (!kHasSatellite) {
    items.removeWhere((e) => e[0] == MapLayerKind.satellite || e[0] == MapLayerKind.hybrid);
  }
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: const Color(0xff0e2433),
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (ctx) {
      final rtl = MenuLanguage.current != 'en';
      return Directionality(
        textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
        child: SafeArea(
          child: ValueListenableBuilder<MapLayerKind>(
            valueListenable: MapLayerPref.kind,
            builder: (_, cur, __) => Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(_lt('لایه‌های نقشه', 'Map layers', 'طبقات الخريطة'),
                      style: const TextStyle(color: Color(0xffffe39a), fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 10),
                  for (final it in items)
                    InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        MapLayerPref.set(it[0] as MapLayerKind);
                        Navigator.of(ctx).pop();
                      },
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: cur == it[0] ? const Color(0x3322e0ad) : const Color(0x14ffffff),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: cur == it[0] ? const Color(0xff22e0ad) : Colors.white12),
                        ),
                        child: Row(children: [
                          Icon(it[1] as IconData, color: const Color(0xffffd36a)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(it[2] as String, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                              Text(it[3] as String, style: const TextStyle(color: Colors.white60, fontSize: 12)),
                            ]),
                          ),
                          if (cur == it[0]) const Icon(Icons.check_circle_rounded, color: Color(0xff22e0ad)),
                        ]),
                      ),
                    ),
                  InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () {
                      Navigator.of(ctx).pop();
                      offlineDownloadFlow(context);
                    },
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0x1422e0ad),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xff22e0ad)),
                      ),
                      child: Row(children: [
                        const Icon(Icons.download_for_offline_rounded, color: Color(0xff22e0ad)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(_lt('دانلود نقشهٔ این محدوده (بدون اینترنت)', 'Download this area (offline)', 'تحميل هذه المنطقة (بدون إنترنت)'),
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                            Text(_lt('برای جاهایی که آنتن نیست', 'For places without signal', 'للأماكن بدون إشارة'),
                                style: const TextStyle(color: Colors.white60, fontSize: 12)),
                          ]),
                        ),
                      ]),
                    ),
                  ),
                  Center(
                    child: TextButton(
                      onPressed: () async {
                        await OfflineTiles.clearAll();
                        if (ctx.mounted) Navigator.of(ctx).pop();
                        if (context.mounted) _snack(context, _lt('نقشه‌های دانلودشده پاک شد.', 'Downloaded maps removed.', 'تم حذف الخرائط.'));
                      },
                      child: Text(_lt('حذف نقشه‌های دانلودشده', 'Remove downloaded maps', 'حذف الخرائط المحمّلة'), style: const TextStyle(fontSize: 12)),
                    ),
                  ),
                  Text('© OpenStreetMap · OpenTopoMap · CyclOSM · EOX · CARTO',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.45), fontSize: 10)),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// لایهٔ پایهٔ آفلاین: کاشی‌های کم‌زوم ایران که داخل خود اپ هستند
/// (assets/tiles/{z}_{x}_{y}.webp ، زوم ۰ تا ۷؛ WebP با کیفیت ۷۵ تا ۸۰٪ کم‌حجم‌تر از PNG).
/// فوری نمایش داده می‌شود تا صفحهٔ سفید/خاکستری دیده نشود؛ کاشی‌های آنلاین روی آن می‌نشینند.
/// اگر فایل کاشی‌ای در assets نباشد، همان نقطه خالی می‌ماند و خطایی به کاربر نشان داده نمی‌شود.
class OfflineBaseTileLayer extends StatelessWidget {
  const OfflineBaseTileLayer({super.key, this.maxZoom = 18});

  /// آخرین زومی که کاشی آفلاین دارد (بالاتر از آن، کاشی زوم ۷ کشیده می‌شود)
  static const int nativeMaxZoom = 7;

  final double maxZoom;

  @override
  Widget build(BuildContext context) {
    OfflineTiles.init();
    return Stack(
      fit: StackFit.expand,
      children: [
        TileLayer(
          key: const ValueKey('tile-offline-base'),
          urlTemplate: 'assets/tiles/{z}_{x}_{y}.webp',
          tileProvider: AssetTileProvider(),
          maxNativeZoom: nativeMaxZoom,
          maxZoom: maxZoom,
          keepBuffer: 4,
          panBuffer: 2,
          tileDisplay: const TileDisplay.instantaneous(),
          errorTileCallback: (_, __, ___) {},
        ),
        // نقشهٔ دانلودشدهٔ کاربر: همیشه و بلافاصله زیر لایه‌های آنلاین (برای همهٔ لایه‌ها، نه فقط استاندارد)
        TileLayer(
          key: const ValueKey('tile-offline-downloaded'),
          urlTemplate: 'offline://{z}/{x}/{y}',
          tileProvider: OfflineFileTileProvider(),
          maxNativeZoom: 16,
          maxZoom: maxZoom,
          keepBuffer: 3,
          panBuffer: 1,
          tileDisplay: const TileDisplay.instantaneous(),
          errorTileCallback: (_, __, ___) {},
        ),
      ],
    );
  }
}

/// لایهٔ کاشی نقشه: پایهٔ آفلاین + آنلاین با جایگزین خودکار (بدون نیاز به کلید یا تمدید).
/// ترتیب آنلاین: ۰ = OpenStreetMap ، ۱ = CARTO.
/// اگر چند کاشی پیاپی خطا بدهد (فیلتر شدن یا قطعی سرویس)، خودکار به لایهٔ بعدی می‌رود.
class ResilientTileLayer extends StatefulWidget {
  const ResilientTileLayer({
    super.key,
    this.maxZoom = 18,
    this.userAgentPackageName = 'com.cyrustourist.app',
  });

  final double maxZoom;
  final String userAgentPackageName;

  @override
  State<ResilientTileLayer> createState() => _ResilientTileLayerState();
}

class _ResilientTileLayerState extends State<ResilientTileLayer> {
  static const int _steps = 2;
  int _step = 0;
  int _errors = 0;
  int _switches = 0;
  int _gen = 0;
  Timer? _backToOsm;

  /// بعد از رفتن به CARTO، چند دقیقه بعد دوباره OpenStreetMap امتحان می‌شود (قبلاً تا بستن صفحه روی CARTO می‌ماند)
  void _scheduleBackToOsm() {
    _backToOsm?.cancel();
    _backToOsm = Timer(const Duration(minutes: 3), () {
      if (!mounted) return;
      setState(() {
        _step = 0;
        _errors = 0;
        _switches = 0;
      });
    });
  }

  void _retry() {
    _backToOsm?.cancel();
    TileDiskCache.resetNet();
    setState(() {
      _step = 0;
      _errors = 0;
      _switches = 0;
      _gen++; // همهٔ لایه‌ها از نو ساخته و کاشی‌ها دوباره درخواست می‌شوند
    });
  }

  @override
  void dispose() {
    _backToOsm?.cancel();
    super.dispose();
  }

  void _onError(int step) {
    if (!mounted || step != _step) return;
    // وقتی کل اینترنت قطع است، عوض کردن سرویس بی‌فایده است
    if (TileDiskCache.isDown) return;
    _errors++;
    if (_errors >= 4 && _switches < _steps - 1) {
      _switches++;
      // خارج از فاز ساخت ویجت تغییر وضعیت می‌دهیم
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {
          _step = (_step + 1) % _steps;
          _errors = 0;
        });
        _scheduleBackToOsm();
      });
    }
  }

  @override
  void initState() {
    super.initState();
    MapLayerPref.ensureLoaded();
    OfflineTiles.init();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<MapLayerKind>(
      valueListenable: MapLayerPref.kind,
      builder: (_, kind, __) => Stack(
        fit: StackFit.expand,
        children: [
          KeyedSubtree(key: ValueKey<int>(_gen), child: _buildFor(kind)),
          const _ViewportReporter(),
          _OnlineTilesNotice(onRetry: _retry),
        ],
      ),
    );
  }

  Widget _labels() => _cachedLayer(
        id: 'carto-labels',
        url: 'https://basemaps.cartocdn.com/rastertiles/voyager_only_labels/{z}/{x}/{y}.png?key=${CartoConfig.apiKey}',
        age: _kStdAge,
        maxZoom: widget.maxZoom,
        nativeZoom: 19,
      );

  Widget _satellite() => _cachedLayer(
        id: 'sat',
        url: kSatelliteUrlTemplate,
        age: _kSatAge,
        maxZoom: widget.maxZoom,
        nativeZoom: 18,
      );

  Widget _sentinel() => _cachedLayer(
        id: 'sentinel',
        url: 'https://tiles.maps.eox.at/wmts/1.0.0/s2cloudless-2020_3857/default/g/{z}/{y}/{x}.jpg',
        age: _kSatAge,
        maxZoom: widget.maxZoom,
        nativeZoom: 13,
      );

  Widget _buildFor(MapLayerKind kind) {
    switch (kind) {
      case MapLayerKind.cyclo:
        return Stack(fit: StackFit.expand, children: [
          OfflineBaseTileLayer(maxZoom: widget.maxZoom),
          _cachedLayer(
            id: 'cyclosm',
            url: 'https://a.tile-cyclosm.openstreetmap.fr/cyclosm/{z}/{x}/{y}.png',
            age: _kSatAge,
            maxZoom: widget.maxZoom,
            nativeZoom: 17,
          ),
          const _MapAttribution('© OpenStreetMap contributors | CyclOSM'),
        ]);
      case MapLayerKind.sentinel:
        return Stack(fit: StackFit.expand, children: [
          OfflineBaseTileLayer(maxZoom: widget.maxZoom),
          _sentinel(),
          const _MapAttribution('Sentinel-2 cloudless © EOX IT Services GmbH (contains modified Copernicus Sentinel data 2020)'),
        ]);
      case MapLayerKind.sentinelHybrid:
        return Stack(fit: StackFit.expand, children: [
          OfflineBaseTileLayer(maxZoom: widget.maxZoom),
          _sentinel(),
          _labels(),
          const _MapAttribution('Sentinel-2 cloudless © EOX | Labels © CARTO, OpenStreetMap'),
        ]);
      case MapLayerKind.terrain:
        return Stack(fit: StackFit.expand, children: [
          OfflineBaseTileLayer(maxZoom: widget.maxZoom),
          _cachedLayer(
            id: 'topo',
            url: 'https://tile.opentopomap.org/{z}/{x}/{y}.png',
            age: _kSatAge,
            maxZoom: widget.maxZoom,
            nativeZoom: 17,
          ),
          const _MapAttribution('© OpenStreetMap, SRTM | © OpenTopoMap (CC-BY-SA)'),
        ]);
      case MapLayerKind.satellite:
        if (!kHasSatellite) break;
        return Stack(fit: StackFit.expand, children: [
          _satellite(),
          const _MapAttribution('Satellite imagery'),
        ]);
      case MapLayerKind.hybrid:
        if (!kHasSatellite) break;
        return Stack(fit: StackFit.expand, children: [
          _satellite(),
          _labels(),
          const _MapAttribution('Satellite imagery | Labels © CARTO, OpenStreetMap'),
        ]);
      case MapLayerKind.standard:
        break;
    }
    final Widget online = _step == 1
        ? _cachedLayer(
            id: 'carto',
            url: CartoConfig.tileUrlWithKey,
            age: _kStdAge,
            maxZoom: widget.maxZoom,
            nativeZoom: 19,
            onError: (_, __, ___) => _onError(1),
          )
        : _cachedLayer(
            id: 'osm',
            url: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            age: _kStdAge,
            maxZoom: widget.maxZoom,
            nativeZoom: 19,
            onError: (_, __, ___) => _onError(0),
          );
    return Stack(
      fit: StackFit.expand,
      children: [
        OfflineBaseTileLayer(maxZoom: widget.maxZoom),
        online,
        const _MapAttribution('© OpenStreetMap contributors'),
      ],
    );
  }
}
