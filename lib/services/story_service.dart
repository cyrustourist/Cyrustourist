import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'safe_prefs.dart';

import '../core/language/menu_translations.dart';
import 'badge_service.dart';

class Story {
  Story({
    required this.id,
    required this.kind,
    required this.text,
    required this.bg,
    required this.at,
    required this.hasImage,
    this.likes = 0,
    this.views,
    this.liked = false,
    this.featured = false,
    this.durationMs = 0,
  });

  final int id;
  final String kind; // image | text | video
  final String text;
  final int bg;
  final DateTime? at;
  final bool hasImage;
  int likes;
  int? views; // تعداد بازدید (برای همه نمایش داده می‌شود)
  bool liked;
  final bool featured;
  final int durationMs; // فقط برای ویدیو

  bool get isText => kind == 'text';
  bool get isVideo => kind == 'video';

  /// نوع‌های ناشناخته (که در آینده فقط از سرور اضافه شوند) خراب نمی‌شوند؛ پوستر + پیام بروزرسانی نشان داده می‌شود
  bool get isKnown => kind == 'image' || kind == 'text' || kind == 'video';
}

class StoryGroup {
  StoryGroup({required this.uid, required this.name, required this.badge, required this.hasPhoto, required this.mine, required this.stories});

  final String uid;
  final String name;
  final String? badge;
  final bool hasPhoto;
  final bool mine;
  final List<Story> stories;
}

class StoryMe {
  const StoryMe({
    required this.canPost,
    this.badge,
    this.dailyLimit = 0,
    this.storiesToday = 0,
    this.remaining = 0,
    this.storyEnabled = true,
    this.videoLimit = 0,
    this.videosToday = 0,
    this.videoRemaining = 0,
    this.videoMaxMs = 15000,
    this.videoTargetBytes = 900000,
    this.videoFps = 24,
    this.videoLadder = const [],
  });
  final int videoLimit;
  final int videosToday;
  final int videoRemaining;
  final int videoMaxMs;
  final int videoTargetBytes;
  final int videoFps;
  final List<List<int>> videoLadder; // [[ضلع کوتاه, بیت‌ریت], ...] از سرور
  final bool canPost;
  final String? badge;
  final int dailyLimit;
  final int storiesToday;
  final int remaining;
  final bool storyEnabled;
}

class AudiencePerson {
  const AudiencePerson({required this.uid, required this.name, required this.hasPhoto, required this.at, required this.liked});
  final String uid;
  final String name;
  final bool hasPhoto;
  final DateTime? at;
  final bool liked;
}

class StoryAudience {
  const StoryAudience({required this.views, required this.likes, required this.people});
  final int views;
  final int likes;
  final List<AudiencePerson> people;
}

class StoryActionResult {
  const StoryActionResult({required this.ok, this.message = '', this.code = ''});
  final bool ok;
  final String message;
  final String code;
}

/// استوری ۲۴ ساعته. دیدن برای همه؛ گذاشتن فقط برای دارندگان تیک آبی/طلایی (سرور بررسی می‌کند).
class StoryService {
  StoryService._();

  static String imageUrl(int id) => '${BadgeService.baseUrl}/api/stories/image?id=$id';
  static String videoUrl(int id) => '${BadgeService.baseUrl}/api/stories/video?id=$id';
  static String photoUrl(String uid) => '${BadgeService.baseUrl}/api/users/photo?uid=$uid';

  /// null = خطای ارتباط
  static Future<List<StoryGroup>?> fetch() async {
    final me = await BadgeService.userUid();
    final j = await BadgeService.call('GET', '/api/stories', query: {'viewer': me});
    if (j == null || j['success'] != true) return null;
    final list = j['groups'];
    if (list is! List) return const [];
    return list.whereType<Map>().map((g) {
      final stories = (g['stories'] is List ? g['stories'] as List : const [])
          .whereType<Map>()
          .map((x) => Story(
                id: int.tryParse('${x['id']}') ?? 0,
                kind: '${x['kind'] ?? 'image'}',
                text: '${x['text'] ?? ''}',
                bg: int.tryParse('${x['bg']}') ?? 0,
                at: DateTime.tryParse('${x['at'] ?? ''}'.replaceFirst(' ', 'T') + 'Z')?.toLocal(),
                hasImage: x['has_image'] == true,
                likes: int.tryParse('${x['likes']}') ?? 0,
                views: x['views'] == null ? null : int.tryParse('${x['views']}'),
                liked: x['liked'] == true,
                featured: x['featured'] == true,
                durationMs: int.tryParse('${x['dur']}') ?? 0,
              ))
          .toList();
      return StoryGroup(
        uid: '${g['uid']}',
        name: '${g['name'] ?? ''}',
        badge: g['badge'] == null ? null : '${g['badge']}',
        hasPhoto: g['has_photo'] == true,
        mine: g['mine'] == true,
        stories: stories,
      );
    }).where((g) => g.stories.isNotEmpty).toList();
  }

  static Future<StoryMe?> me() async {
    final uid = await BadgeService.userUid();
    final j = await BadgeService.call('GET', '/api/stories/me', query: {'user_uid': uid});
    if (j == null || j['success'] != true) return null;
    return StoryMe(
      canPost: j['can_post'] == true,
      badge: j['badge'] == null ? null : '${j['badge']}',
      dailyLimit: int.tryParse('${j['daily_limit']}') ?? 0,
      storiesToday: int.tryParse('${j['stories_today']}') ?? 0,
      remaining: int.tryParse('${j['remaining']}') ?? 0,
      storyEnabled: j['story_enabled'] != false,
      videoLimit: int.tryParse('${j['video_limit']}') ?? 0,
      videosToday: int.tryParse('${j['videos_today']}') ?? 0,
      videoRemaining: int.tryParse('${j['video_remaining']}') ?? 0,
      videoMaxMs: int.tryParse('${j['video_max_ms']}') ?? 15000,
      videoTargetBytes: int.tryParse('${j['video_target_bytes']}') ?? 900000,
      videoFps: int.tryParse('${j['video_fps']}') ?? 24,
      videoLadder: _parseLadder(j['video_ladder']),
    );
  }

  static Future<StoryActionResult> create({required String kind, String text = '', int bg = 0, String imageBase64 = '', void Function(double)? onProgress}) async {
    await BadgeService.registerUser();
    final uid = await BadgeService.userUid();
    final body = <String, dynamic>{
      'user_uid': uid,
      'kind': kind,
      'text': text,
      'bg': bg,
      if (kind == 'image') 'image_data': imageBase64,
      'lang': MenuLanguage.current,
    };
    final j = await _upload('/api/stories/create', 'application/json; charset=utf-8', Uint8List.fromList(utf8.encode(jsonEncode(body))), onProgress: onProgress);
    if (j == null) return const StoryActionResult(ok: false, code: 'net');
    if (j['success'] == true) return const StoryActionResult(ok: true);
    return StoryActionResult(ok: false, code: '${j['error'] ?? ''}', message: '${j['message'] ?? ''}');
  }

  /// ارسال با گزارش پیشرفت (۰ تا ۱ = بایت‌های ارسال‌شده). null = خطای ارتباط/زمان.
  /// بعد از رسیدن به ۱، منتظر پاسخ سرور می‌ماند.
  static Future<Map<String, dynamic>?> _upload(String path, String contentType, Uint8List bytes, {void Function(double)? onProgress}) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    try {
      final req = await client.postUrl(Uri.parse('${BadgeService.baseUrl}$path')).timeout(const Duration(seconds: 15));
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      req.headers.set('X-Cyrus-Token', await BadgeService.deviceToken());
      req.headers.set('X-Cyrus-Caps', 'story-video.1');
      req.headers.set(HttpHeaders.contentTypeHeader, contentType);
      req.contentLength = bytes.length;
      onProgress?.call(0);
      const chunk = 32 * 1024;
      for (var i = 0; i < bytes.length; i += chunk) {
        final end = math.min(i + chunk, bytes.length);
        req.add(Uint8List.sublistView(bytes, i, end));
        // flush تا ارسال واقعی روی سوکت منتظر می‌ماند؛ اگر شبکه قطع/کند شود Timeout می‌خورد
        await req.flush().timeout(const Duration(seconds: 40));
        onProgress?.call(end / bytes.length);
      }
      final res = await req.close().timeout(const Duration(seconds: 90));
      final text = await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 30));
      final j = jsonDecode(text);
      return j is Map<String, dynamic> ? j : null;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  /// انتشار استوری ویدیویی (multipart: فایل ویدیو + پوستر برای اپ‌های قدیمی)
  static Future<StoryActionResult> createVideo({
    required String videoPath,
    required String posterPath,
    required int durationMs,
    int width = 0,
    int height = 0,
    String text = '',
    void Function(double)? onProgress,
  }) async {
    await BadgeService.registerUser();
    final uid = await BadgeService.userUid();
    final boundary = '----cyrus${DateTime.now().microsecondsSinceEpoch}';
    final body = BytesBuilder(copy: false);
    void field(String name, String value) {
      body.add(utf8.encode('--$boundary\r\nContent-Disposition: form-data; name="$name"\r\n\r\n$value\r\n'));
    }

    void file(String name, String filename, String mime, List<int> bytes) {
      body.add(utf8.encode('--$boundary\r\nContent-Disposition: form-data; name="$name"; filename="$filename"\r\nContent-Type: $mime\r\n\r\n'));
      body.add(bytes);
      body.add(utf8.encode('\r\n'));
    }

    field('user_uid', uid);
    field('duration_ms', '$durationMs');
    field('width', '$width');
    field('height', '$height');
    field('lang', MenuLanguage.current);
    if (text.isNotEmpty) field('text', text);
    file('poster', 'poster.jpg', 'image/jpeg', await File(posterPath).readAsBytes());
    // ویدیو به‌صورت base64 می‌رود تا ورکر برای رمزگذاری CPU مصرف نکند
    field('video_b64', base64Encode(await File(videoPath).readAsBytes()));
    body.add(utf8.encode('--$boundary--\r\n'));
    final bytes = body.takeBytes();

    final j = await _upload('/api/stories/create-video', 'multipart/form-data; boundary=$boundary', bytes, onProgress: onProgress);
    if (j == null) return const StoryActionResult(ok: false, code: 'net');
    if (j['success'] == true) return const StoryActionResult(ok: true);
    return StoryActionResult(ok: false, code: '${j['error'] ?? ''}', message: '${j['message'] ?? ''}');
  }

  static List<List<int>> _parseLadder(Object? v) {
    if (v is! List) return const [];
    final out = <List<int>>[];
    for (final e in v) {
      if (e is List && e.length >= 2) {
        final a = int.tryParse('${e[0]}') ?? 0;
        final b = int.tryParse('${e[1]}') ?? 0;
        if (a >= 240 && b >= 100000) out.add([a, b]);
      }
    }
    return out;
  }

  static bool _registered = false;

  /// بعد از تأیید جی‌میل/شماره (شناسهٔ کاربر ممکن است عوض شود) ثبت دوباره انجام می‌شود.
  static void resetSession() => _registered = false;

  /// سرور بازدید/لایک را فقط برای کاربرِ ثبت‌شده می‌پذیرد؛ بیننده‌ای که هیچ‌وقت
  /// استوری نگذاشته هنوز ثبت نشده بود و بازدید/لایکش بی‌صدا رد می‌شد.
  static Future<void> _ensureRegistered() async {
    if (_registered) return;
    final r = await BadgeService.registerUser();
    if (r.ok) _registered = true;
  }

  /// ثبت بازدید (هر کاربر برای هر استوری فقط یک‌بار شمرده می‌شود)
  static Future<void> view(int id) async {
    await _ensureRegistered();
    final uid = await BadgeService.userUid();
    await BadgeService.call('POST', '/api/stories/view', body: {'user_uid': uid, 'story_id': id});
  }

  /// null = خطا
  static Future<int?> like(int id, bool like) async {
    await _ensureRegistered();
    final uid = await BadgeService.userUid();
    final j = await BadgeService.call('POST', '/api/stories/like', body: {'user_uid': uid, 'story_id': id, 'like': like});
    if (j == null || j['success'] != true) return null;
    return int.tryParse('${j['likes']}') ?? 0;
  }

  static Future<StoryAudience?> audience(int id, {required bool likers}) async {
    final uid = await BadgeService.userUid();
    final j = await BadgeService.call('GET', likers ? '/api/stories/likers' : '/api/stories/viewers', query: {'user_uid': uid, 'story_id': '$id'});
    if (j == null || j['success'] != true) return null;
    final list = j['data'] is List ? j['data'] as List : const [];
    return StoryAudience(
      views: int.tryParse('${j['views']}') ?? 0,
      likes: int.tryParse('${j['likes']}') ?? 0,
      people: list
          .whereType<Map>()
          .map((x) => AudiencePerson(
                uid: '${x['uid']}',
                name: '${x['name'] ?? ''}',
                hasPhoto: x['has_photo'] == true,
                at: DateTime.tryParse('${x['at'] ?? ''}'.replaceFirst(' ', 'T') + 'Z')?.toLocal(),
                liked: x['liked'] == true,
              ))
          .toList(),
    );
  }

  /// پیام سرور (به زبان کاربر) برمی‌گرداند؛ خطای ارتباط = ''
  static Future<String> report(int id, String reason) async {
    final uid = await BadgeService.userUid();
    final j = await BadgeService.call('POST', '/api/stories/report', body: {'user_uid': uid, 'story_id': id, 'reason': reason});
    if (j == null) return '';
    return '${j['message'] ?? ''}';
  }

  static Future<bool> delete(int id) async {
    final uid = await BadgeService.userUid();
    final j = await BadgeService.call('POST', '/api/stories/delete', body: {'user_uid': uid, 'story_id': id});
    return j != null && j['success'] == true;
  }

  // ---- دیده‌شده‌ها (فقط روی همین گوشی) ----
  static const String _seenKey = 'cyrus_seen_stories_v1';

  static Future<Set<int>> seen() async {
    final p = await SharedPreferences.getInstance();
    return (p.getStringList(_seenKey) ?? const <String>[]).map((e) => int.tryParse(e) ?? 0).toSet();
  }

  static Future<void> markSeen(int id) async {
    final p = await SharedPreferences.getInstance();
    final l = p.getStringList(_seenKey) ?? <String>[];
    if (l.contains('$id')) return;
    l.add('$id');
    if (l.length > 400) l.removeRange(0, l.length - 400);
    await p.setStringList(_seenKey, l);
  }
}

/// پس‌زمینهٔ استوری‌های متنی (اندیس bg از سرور)
const List<List<int>> kStoryGradients = [
  [0xff173246, 0xff0b5d78],
  [0xff7b2ff7, 0xfff107a3],
  [0xffff8a3d, 0xffffc233],
  [0xff0f9b8e, 0xff29e0ad],
  [0xff2a8cff, 0xff66d9ff],
  [0xff3a1c71, 0xffd76d77],
];
