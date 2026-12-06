import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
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
    'trim_title': {'fa': 'برش ویدیو', 'en': 'Trim video', 'ar': 'قصّ الفيديو', 'tr': 'Videoyu kırp'},
    'trim_ok': {'fa': 'تأیید', 'en': 'Done', 'ar': 'تم', 'tr': 'Tamam'},
    'trim_len': {'fa': 'مدت انتخاب‌شده: {s} از حداکثر {m} ثانیه', 'en': 'Selected: {s} s of max {m} s', 'ar': 'المدة المحددة: {s} من {m} ثانية', 'tr': 'Seçilen: {s} / en çok {m} sn'},
    'trim_hint': {'fa': 'دستگیره‌های دو طرف را بکشید؛ وسط نوار را بکشید تا بازه جابه‌جا شود.', 'en': 'Drag the side handles; drag the middle to move the window.', 'ar': 'اسحب المقبضين، واسحب الوسط لتحريك المقطع.', 'tr': 'Kenar tutamaçlarını sürükleyin; ortadan kaydırın.'},
    'advanced': {'fa': 'گزینه‌های پیشرفته', 'en': 'Advanced options', 'ar': 'خيارات متقدمة', 'tr': 'Gelişmiş seçenekler'},
    'mute': {'fa': 'بدون صدا (کم‌حجم‌تر)', 'en': 'No sound (smaller)', 'ar': 'بدون صوت (أصغر)', 'tr': 'Sessiz (daha küçük)'},
    'quality': {'fa': 'کیفیت / حجم', 'en': 'Quality / size', 'ar': 'الجودة / الحجم', 'tr': 'Kalite / boyut'},
    'q_auto': {'fa': 'خودکار', 'en': 'Auto', 'ar': 'تلقائي', 'tr': 'Otomatik'},
    'q_high': {'fa': 'کیفیت بالا', 'en': 'High quality', 'ar': 'جودة عالية', 'tr': 'Yüksek kalite'},
    'q_saver': {'fa': 'کم‌حجم', 'en': 'Small file', 'ar': 'حجم صغير', 'tr': 'Küçük dosya'},
    'est': {'fa': 'حجم تقریبی بعد از فشرده‌سازی: {k} کیلوبایت', 'en': 'Approx. size after compression: {k} KB', 'ar': 'الحجم التقريبي بعد الضغط: {k} كيلوبايت', 'tr': 'Sıkıştırma sonrası yaklaşık boyut: {k} KB'},
    'edit_video': {'fa': 'برش و تنظیمات ویدیو', 'en': 'Trim & video options', 'ar': 'قصّ وإعدادات الفيديو', 'tr': 'Kırp ve video ayarları'},
    'fail_big': {'fa': 'حجم ویدیو بعد از فشرده‌سازی هنوز زیاد است. بازهٔ کوتاه‌تری انتخاب کنید یا حالت «کم‌حجم» را بزنید.', 'en': 'The video is still too large after compression. Pick a shorter part or use “Small file”.', 'ar': 'الفيديو لا يزال كبيرًا بعد الضغط. اختر جزءًا أقصر أو «حجم صغير».', 'tr': 'Video sıkıştırmadan sonra hâlâ büyük. Daha kısa bir bölüm seçin veya “Küçük dosya”yı kullanın.'},
    'fail_enc': {'fa': 'گوشی نتوانست این ویدیو را فشرده کند. ویدیوی دیگری امتحان کنید.', 'en': 'This phone could not compress the video. Try another one.', 'ar': 'تعذّر على الهاتف ضغط الفيديو. جرّب فيديو آخر.', 'tr': 'Telefon videoyu sıkıştıramadı. Başka bir video deneyin.'},
    'mode_video': {'fa': 'ویدیو', 'en': 'Video', 'ar': 'فيديو', 'tr': 'Video'},
    'mode_gif': {'fa': 'GIF', 'en': 'GIF', 'ar': 'GIF', 'tr': 'GIF'},
    'gif_hint': {'fa': 'GIF: کوتاه (حداکثر {m} ثانیه)، خیلی سبک، بدون صدای اصلی؛ می‌توانید یک صدای سبک بگذارید.', 'en': 'GIF: short (max {m} s), very light, original sound removed; you can add a light sound.', 'ar': 'GIF: قصير (حتى {m} ثوانٍ)، خفيف جدًا، بدون الصوت الأصلي؛ يمكنك إضافة صوت خفيف.', 'tr': 'GIF: kısa (en çok {m} sn), çok hafif, orijinal ses yok; hafif bir ses ekleyebilirsiniz.'},
    'sound': {'fa': 'صدای زمینه', 'en': 'Background sound', 'ar': 'صوت الخلفية', 'tr': 'Arka plan sesi'},
    's_none': {'fa': 'بی‌صدا', 'en': 'Silent', 'ar': 'بدون صوت', 'tr': 'Sessiz'},
    's_calm': {'fa': 'آرام', 'en': 'Calm', 'ar': 'هادئ', 'tr': 'Sakin'},
    's_happy': {'fa': 'شاد', 'en': 'Happy', 'ar': 'مرح', 'tr': 'Neşeli'},
    's_chime': {'fa': 'زنگوله', 'en': 'Chimes', 'ar': 'أجراس', 'tr': 'Çanlar'},
    'loading': {'fa': 'در حال بارگذاری ویدیو…', 'en': 'Loading video…', 'ar': 'جارٍ تحميل الفيديو…', 'tr': 'Video yükleniyor…'},
    'preparing': {'fa': 'در حال آماده‌سازی پخش…', 'en': 'Preparing playback…', 'ar': 'جارٍ تجهيز التشغيل…', 'tr': 'Oynatma hazırlanıyor…'},
    'uploading': {'fa': 'در حال ارسال…', 'en': 'Uploading…', 'ar': 'جارٍ الإرسال…', 'tr': 'Yükleniyor…'},
    'processing': {'fa': 'در حال ثبت روی سرور…', 'en': 'Saving on the server…', 'ar': 'جارٍ الحفظ على الخادم…', 'tr': 'Sunucuda kaydediliyor…'},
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

class VideoProbe {
  const VideoProbe({required this.durationMs, required this.width, required this.height, required this.hevc});
  final int durationMs;
  final int width;
  final int height;
  final bool hevc;
}

/// کیفیت/حجم استوری ویدیویی (گزینهٔ پیشرفته)
enum StoryQuality { auto, high, saver }

/// آماده‌سازی ویدیو روی گوشی: برش، کوچک‌کردن، HEVC کم‌بیت‌ریت و پوستر برای اپ‌های قدیمی.
class StoryVideoService {
  StoryVideoService._();

  static const MethodChannel _ch = MethodChannel('cyrus/video');

  /// سقف حجم سمت اپ (سرور سقف سخت ۱۰۰۰۰۰۰ بایت دارد)
  static const int defaultMaxBytes = 900000;

  /// صدای کم‌حجم (AAC، ۳۲ کیلوبیت‌برثانیه)
  static const int audioBps = 32000;

  /// دلیل آخرین شکست: range | encode | too_big | poster  (+ جزئیات فنی برای عیب‌یابی)
  static String lastError = '';
  static String lastDetail = '';

  static Future<VideoProbe?> probe(String path) async {
    try {
      final r = await _ch.invokeMethod<Map>('probe', {'input': path});
      if (r == null) return null;
      return VideoProbe(
        durationMs: (r['durationMs'] as num?)?.toInt() ?? 0,
        width: (r['width'] as num?)?.toInt() ?? 0,
        height: (r['height'] as num?)?.toInt() ?? 0,
        hevc: r['hevc'] == true,
      );
    } catch (_) {
      return null;
    }
  }

  /// فریم‌های کوچک برای نوار فیلم؛ در صورت خطا فهرست خالی
  static Future<List<Uint8List>> thumbs(String path, {int count = 8, int width = 160}) async {
    try {
      final r = await _ch.invokeMethod<List>('thumbs', {'input': path, 'count': count, 'width': width});
      return (r ?? const []).map((e) => e is Uint8List ? e : Uint8List(0)).toList();
    } catch (_) {
      return const [];
    }
  }

  /// بیت‌ریت تصویر بر اساس «بودجهٔ حجم»: مدت بیشتر = بیت‌ریت کمتر، تا فایل همیشه زیر سقف بماند
  static int videoBps(int durMs, bool mute, StoryQuality q, int targetBytes) {
    final f = q == StoryQuality.high ? 0.95 : (q == StoryQuality.saver ? 0.55 : 0.88);
    final durS = (durMs < 1000 ? 1000 : durMs) / 1000.0;
    final bytes = targetBytes * f - (mute ? 0 : audioBps / 8 * durS) - 6000;
    return (bytes * 8 / durS).floor().clamp(60000, 1500000).toInt();
  }

  /// حالت GIF: کوتاه، خیلی سبک
  static const int gifMaxMs = 6000;
  static const int gifTargetBytes = 450000;
  static const List<String> sounds = ['calm', 'happy', 'chime'];

  /// صدای پیش‌فرض از assets به فایل موقت کپی می‌شود (کدک بومی فقط مسیر فایل می‌گیرد)
  static Future<String?> _soundFile(String id) async {
    if (id.isEmpty) return null;
    try {
      final data = await rootBundle.load('assets/sounds/story_$id.m4a');
      final tmp = await getTemporaryDirectory();
      final f = File('${tmp.path}/story_sound_$id.m4a');
      await f.writeAsBytes(data.buffer.asUint8List(), flush: true);
      return f.path;
    } catch (_) {
      return null;
    }
  }

  /// حجم تقریبی خروجی برای نمایش در صفحهٔ برش
  static int estimateBytes(int durMs, bool mute, StoryQuality q, int targetBytes) {
    final durS = (durMs < 1000 ? 1000 : durMs) / 1000.0;
    final bps = videoBps(durMs, mute, q, targetBytes) + (mute ? 0 : audioBps);
    return (bps / 8 * durS + 6000).round();
  }

  static int _side(int bps, int maxSide, bool hevc) {
    final b = hevc ? bps : (bps / 1.5).round(); // H.264 برای همان کیفیت بیت بیشتری می‌خواهد
    final s = b >= 420000 ? 540 : (b >= 260000 ? 480 : 360);
    return s > maxSide ? maxSide : s;
  }

  /// برش [startMs, endMs] + فشرده‌سازی. اگر بعد از اولین تلاش فایل بزرگ بود، بیت‌ریت
  /// بر اساس حجم واقعی خروجی دوباره محاسبه می‌شود (انکودرهای سخت‌افزاری گاهی بیت‌ریت را رعایت نمی‌کنند).
  /// null = شکست؛ دلیلش در [lastError].
  static Future<PreparedVideo?> prepare(
    String inputPath, {
    int startMs = 0,
    int? endMs,
    int maxMs = 15000,
    bool mute = false,
    List<List<int>> ladder = const [],
    int fps = 24,
    int targetBytes = defaultMaxBytes,
    StoryQuality quality = StoryQuality.auto,
    bool gif = false,
    String sound = '',
  }) async {
    lastError = '';
    lastDetail = '';
    if (gif) {
      // GIF: کوتاه، ۱۲ فریم، ضلع کوتاه ≤ ۳۶۰، صدای اصلی حذف (یا فقط صدای سبک پیش‌فرض)
      if (maxMs > gifMaxMs) maxMs = gifMaxMs;
      if (targetBytes > gifTargetBytes) targetBytes = gifTargetBytes;
      fps = 12;
      mute = sound.isEmpty;
    }
    String? soundPath = gif ? await _soundFile(sound) : null;
    if (gif && sound.isNotEmpty && soundPath == null) mute = true;
    final info = await probe(inputPath);
    final total = info?.durationMs ?? 0;
    final s = startMs < 0 ? 0 : startMs;
    var e = endMs ?? (s + maxMs);
    if (total > 0 && e > total) e = total;
    if (e - s > maxMs) e = s + maxMs;
    if (e - s < 300) {
      lastError = 'range';
      return null;
    }
    final hevc = info?.hevc ?? true;
    var maxSide = 540;
    if (ladder.isNotEmpty) {
      maxSide = ladder.map((x) => x[0]).reduce((a, b) => a > b ? a : b);
    }
    if (gif && maxSide > 360) maxSide = 360;
    var bps = videoBps(e - s, mute, quality, targetBytes);
    var cbr = true;
    var sideCap = maxSide; // اگر انکودر بیت‌ریت را رعایت نکرد، ابعاد کم می‌شود
    var curFps = fps;
    // بسیاری از گوشی‌ها انکودر سخت‌افزاری دارند که بیت‌ریت کم را نادیده می‌گیرد و فایل چند مگابایتی می‌سازد
    // (حتی برای ۱ ثانیه). در این حالت به انکودر نرم‌افزاری H.264 می‌رویم که بیت‌ریت را دقیق رعایت می‌کند.
    var soft = false;
    var useAvc = false;

    final tmp = await getTemporaryDirectory();
    final dir = Directory('${tmp.path}/story_prep');
    if (!await dir.exists()) await dir.create(recursive: true);
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final out = '${dir.path}/v$stamp.mp4';
    final poster = '${dir.path}/p$stamp.jpg';

    void switchToSoft() {
      soft = true;
      useAvc = true;
      bps = (videoBps(e - s, mute, quality, targetBytes) * 0.9).floor();
      if (sideCap > 480) sideCap = 480;
    }

    try {
      Map? done;
      for (var attempt = 0; attempt < 7; attempt++) {
        if (attempt == 6 && !gif) {
          // آخرین راه: بدون صدا، ابعاد کوچک، فریم کم (مثل حالت کم‌حجم واتساپ)
          mute = true;
          sideCap = 240;
          curFps = 15;
          if (!soft) soft = true;
          useAvc = true;
          bps = videoBps(e - s, true, StoryQuality.saver, targetBytes);
        }
        try {
          final r = await _ch.invokeMethod<Map>('compress', {
            'input': inputPath,
            'output': out,
            'startMs': s,
            'endMs': e,
            'maxMs': e - s,
            'shortSide': _side(bps, sideCap, hevc && !useAvc),
            'bitrate': bps,
            'exact': true,
            'cbr': cbr,
            'audioBitrate': audioBps,
            'fps': curFps,
            'mute': mute,
            'soft': soft,
            'codec': useAvc ? 'avc' : 'auto',
            if (soundPath != null) 'soundPath': soundPath,
          });
          if (r == null) {
            lastError = 'encode';
            return null;
          }
          final size = (r['size'] as num?)?.toInt() ?? 0;
          if (size <= 0) {
            lastError = 'encode';
            return null;
          }
          if (size <= targetBytes) {
            done = r;
            break;
          }
          final ratio = size / targetBytes;
          if (!soft && (ratio > 1.3 || attempt >= 1)) {
            // انکودر سخت‌افزاری بیت‌ریت را رعایت نکرد → انکودر نرم‌افزاری
            switchToSoft();
          } else {
            // بزرگ‌تر از سقف: بیت‌ریت را متناسب با اضافهٔ واقعی کم کن
            bps = (bps * (targetBytes * 0.88) / size).floor();
            if (sideCap > 240) sideCap = (sideCap * 0.8).round().clamp(240, 720).toInt();
          }
          if (gif && curFps > 8) curFps = 8;
          if (!gif && attempt >= 3 && curFps > 18) curFps = 18;
          final minBps = gif ? 30000 : 40000;
          if (bps < minBps) bps = minBps;
        } on PlatformException catch (ex) {
          lastDetail = '${ex.code}: ${ex.message ?? ''}';
          if (soundPath != null) {
            // ترکیب صدا روی این گوشی نشد: بدون صدا ادامه بده
            soundPath = null;
            mute = true;
            continue;
          }
          if (!soft) {
            // انکودر سخت‌افزاری خطا داد: انکودر نرم‌افزاری
            switchToSoft();
            continue;
          }
          if (attempt >= 4) {
            lastError = 'encode';
            return null;
          }
          // تلاش بعدی: حالت بیت‌ریت دیگر و کیفیت کمی کمتر
          cbr = !cbr;
          bps = (bps * 0.85).floor();
        }
      }
      if (done == null) {
        lastError = lastError.isEmpty ? 'too_big' : lastError;
        return null;
      }
      final p = await _ch.invokeMethod<Map>('poster', {
        'video': out,
        'output': poster,
        'width': 480,
        'maxBytes': 60000,
        'text1': 'برای دیدن ویدیو، برنامه را بروزرسانی کنید',
        'text2': 'Update the app to watch this video',
      });
      if (p == null) {
        lastError = 'poster';
        return null;
      }
      return PreparedVideo(
        path: out,
        posterPath: poster,
        bytes: (done['size'] as num).toInt(),
        durationMs: (done['durationMs'] as num).toInt(),
        width: (done['width'] as num?)?.toInt() ?? 0,
        height: (done['height'] as num?)?.toInt() ?? 0,
      );
    } on PlatformException catch (ex) {
      lastError = 'encode';
      lastDetail = '${ex.code}: ${ex.message ?? ''}';
      return null;
    } on MissingPluginException {
      lastError = 'encode';
      return null;
    }
  }

  /// پیام خطای مناسب برای کاربر
  static String failMessage() {
    final base = lastError == 'too_big' ? SV.t('fail_big') : (lastError == 'encode' ? SV.t('fail_enc') : SV.t('fail'));
    return lastDetail.isEmpty ? base : '$base\n($lastDetail)';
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

  /// پیشرفت دانلود هر ویدیو (۰ تا ۱)؛ صفحهٔ پخش به‌جای صفحهٔ سیاه درصد را نشان می‌دهد
  static final Map<int, ValueNotifier<double>> progress = {};
  static ValueNotifier<double> progressOf(int id) => progress.putIfAbsent(id, () => ValueNotifier<double>(0));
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

  static Uint8List _decodeB64(Uint8List text) => base64Decode(utf8.decode(text).trim());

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
      final total = res.contentLength; // ممکن است -1 باشد
      final pn = progressOf(id);
      await for (final chunk in res.timeout(const Duration(seconds: 20))) {
        b.add(chunk);
        if (b.length > 2000000) throw const FormatException('too big');
        // اگر طول معلوم نبود، برآورد بر اساس حجم معمول (~۱.۲ مگابایت)
        final denom = total > 0 ? total : 1200000;
        final v = b.length / denom;
        pn.value = v > 0.97 ? 0.97 : v;
      }
      // رمزگشایی base64 روی ایزوله‌ی جدا تا UI نپرد
      final raw = await compute(_decodeB64, b.takeBytes());
      if (raw.length < 2000) return null;
      await part.writeAsBytes(raw, flush: true);
      await part.rename(file.path);
      progressOf(id).value = 1;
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
