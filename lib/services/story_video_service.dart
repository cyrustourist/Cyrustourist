import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../core/language/menu_translations.dart';
import 'story_service.dart';

/// متن‌های استوری ویدیویی (fa/en/ar/tr؛ بقیهٔ زبان‌ها انگلیسی)
class SV {
  SV._();

  static const Map<String, Map<String, String>> _d = {
    'tab': {'fa': 'ویدیو', 'en': 'Video', 'ar': 'فيديو', 'tr': 'Video'},
    'gallery': {'fa': 'انتخاب ویدیو', 'en': 'Choose video', 'ar': 'اختيار فيديو', 'tr': 'Video seç'},
    'camera': {'fa': 'ضبط ویدیو', 'en': 'Record video', 'ar': 'تسجيل فيديو', 'tr': 'Video çek'},
    'working': {'fa': 'در حال کم‌حجم‌کردن ویدیو…', 'en': 'Optimizing video…', 'ar': 'جارٍ تصغير الفيديو…', 'tr': 'Video küçültülüyor…'},
    'ready': {'fa': 'آماده: {s} ثانیه، {k} کیلوبایت', 'en': 'Ready: {s} s, {k} KB', 'ar': 'جاهز: {s} ثانية، {k} كيلوبايت', 'tr': 'Hazır: {s} sn, {k} KB'},
    'fail': {'fa': 'آماده‌سازی ویدیو ناموفق بود. ویدیوی دیگری امتحان کنید.', 'en': 'Could not prepare the video. Try another one.', 'ar': 'تعذّر تجهيز الفيديو. جرّب فيديو آخر.', 'tr': 'Video hazırlanamadı. Başka bir video deneyin.'},
    'quota': {'fa': 'ویدیوی امروز {u} از {n}', 'en': 'Videos today {u} of {n}', 'ar': 'فيديوهات اليوم {u} من {n}', 'tr': 'Bugün {u} / {n} video'},
    'limit': {'fa': 'حداکثر {n} ثانیه؛ ویدیو روی گوشی شما کم‌حجم می‌شود.', 'en': 'Up to {n} seconds; the video is shrunk on your phone.', 'ar': 'حتى {n} ثانية؛ يُصغَّر الفيديو على هاتفك.', 'tr': 'En çok {n} sn; video telefonunuzda küçültülür.'},
    'update': {'fa': 'این نوع استوری در نسخه‌ی شما پشتیبانی نمی‌شود؛ برنامه را بروزرسانی کنید.', 'en': 'This story type is not supported in your version; please update the app.', 'ar': 'هذا النوع من القصص غير مدعوم في نسختك؛ حدّث التطبيق.', 'tr': 'Bu hikaye türü sürümünüzde desteklenmiyor; lütfen uygulamayı güncelleyin.'},
    'play_fail': {'fa': 'پخش ویدیو ممکن نشد.', 'en': 'Could not play the video.', 'ar': 'تعذّر تشغيل الفيديو.', 'tr': 'Video oynatılamadı.'},
  };

  static String t(String key) {
    final m = _d[key];
    if (m == null) return key;
    return m[MenuLanguage.current] ?? m['en']!;
  }
}

class PreparedVideo {
  const PreparedVideo({required this.path, required this.posterPath, required this.bytes, required this.durationMs, required this.width, required this.height});
  final String path;
  final String posterPath;
  final int bytes;
  final int durationMs;
  final int width;
  final int height;
}

/// آماده‌سازی ویدیو روی گوشی: برش، کوچک‌کردن، HEVC کم‌بیت‌ریت و پوستر برای اپ‌های قدیمی.
class StoryVideoService {
  StoryVideoService._();

  static const MethodChannel _ch = MethodChannel('cyrus/video');

  /// سقف حجم سمت اپ (سرور سقف سخت ۱۰۰۰۰۰۰ بایت دارد)
  static const int defaultMaxBytes = 900000;

  /// (ضلع کوتاه‌تر، بیت‌ریت): اگر فایل بزرگ بود با پله‌ی بعدی دوباره امتحان می‌شود
  static const List<List<int>> _defaultLadder = [
    [540, 380000],
    [480, 280000],
    [360, 200000],
  ];

  /// پروفایل (پله‌ها، fps، سقف حجم، مدت) از سرور می‌آید؛ اگر نبود پیش‌فرض داخلی استفاده می‌شود.
  static Future<PreparedVideo?> prepare(
    String inputPath, {
    int maxMs = 15000,
    bool mute = false,
    List<List<int>> ladder = const [],
    int fps = 24,
    int targetBytes = defaultMaxBytes,
  }) async {
    final steps = ladder.isEmpty ? _defaultLadder : ladder;
    final tmp = await getTemporaryDirectory();
    final dir = Directory('${tmp.path}/story_prep');
    if (!await dir.exists()) await dir.create(recursive: true);
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final out = '${dir.path}/v$stamp.mp4';
    final poster = '${dir.path}/p$stamp.jpg';
    try {
      Map? done;
      for (final step in steps) {
        final r = await _ch.invokeMethod<Map>('compress', {
          'input': inputPath,
          'output': out,
          'maxMs': maxMs,
          'shortSide': step[0],
          'bitrate': step[1],
          'fps': fps,
          'mute': mute,
        });
        if (r == null) return null;
        done = r;
        final size = (r['size'] as num?)?.toInt() ?? 0;
        if (size > 0 && size <= targetBytes) break;
        if (identical(step, steps.last)) return null; // حتی با کمترین کیفیت بزرگ است
      }
      if (done == null) return null;
      final p = await _ch.invokeMethod<Map>('poster', {
        'video': out,
        'output': poster,
        'width': 480,
        'maxBytes': 60000,
        'text1': 'برای دیدن ویدیو، برنامه را بروزرسانی کنید',
        'text2': 'Update the app to watch this video',
      });
      if (p == null) return null;
      return PreparedVideo(
        path: out,
        posterPath: poster,
        bytes: (done['size'] as num).toInt(),
        durationMs: (done['durationMs'] as num).toInt(),
        width: (done['width'] as num?)?.toInt() ?? 0,
        height: (done['height'] as num?)?.toInt() ?? 0,
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  static Future<void> cancel() async {
    try {
      await _ch.invokeMethod('cancel');
    } catch (_) {}
  }

  static Future<void> discard(PreparedVideo? v) async {
    if (v == null) return;
    for (final p in [v.path, v.posterPath]) {
      try {
        await File(p).delete();
      } catch (_) {}
    }
  }
}

/// کش دانلود ویدیوی استوری روی گوشی (هر ویدیو فقط یک‌بار دانلود می‌شود؛ حدود ۲ روز می‌ماند)
class StoryVideoCache {
  StoryVideoCache._();

  static final Map<int, Future<File?>> _inflight = {};
  static bool _pruned = false;

  static Future<Directory> _dir() async {
    final t = await getTemporaryDirectory();
    final d = Directory('${t.path}/story_videos');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  static Future<File?> get(int id) {
    final f = _inflight[id];
    if (f != null) return f;
    final fut = _fetch(id).whenComplete(() => _inflight.remove(id));
    _inflight[id] = fut;
    return fut;
  }

  /// پیش‌بارگذاری (نتیجه مهم نیست)
  static void prefetch(int id) {
    unawaited(get(id));
  }

  static Future<void> _prune(Directory d) async {
    if (_pruned) return;
    _pruned = true;
    try {
      final limit = DateTime.now().subtract(const Duration(hours: 40));
      await for (final e in d.list()) {
        if (e is File && (await e.lastModified()).isBefore(limit)) await e.delete();
      }
    } catch (_) {}
  }

  static Future<File?> _fetch(int id) async {
    final d = await _dir();
    unawaited(_prune(d));
    final file = File('${d.path}/$id.mp4');
    try {
      if (await file.exists() && await file.length() > 2000) return file;
    } catch (_) {}
    final part = File('${d.path}/$id.part');
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.getUrl(Uri.parse(StoryService.videoUrl(id))).timeout(const Duration(seconds: 12));
      final res = await req.close().timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) {
        await res.drain<void>();
        return null;
      }
      // سرور متن base64 می‌دهد؛ دیکد اینجا (روی گوشی) انجام می‌شود
      final b = BytesBuilder(copy: false);
      await for (final chunk in res.timeout(const Duration(seconds: 20))) {
        b.add(chunk);
        if (b.length > 2000000) throw const FormatException('too big');
      }
      final raw = base64Decode(utf8.decode(b.takeBytes()).trim());
      if (raw.length < 2000) return null;
      await part.writeAsBytes(raw, flush: true);
      await part.rename(file.path);
      return file;
    } catch (_) {
      try {
        if (await part.exists()) await part.delete();
      } catch (_) {}
      return null;
    } finally {
      client.close(force: true);
    }
  }
}
