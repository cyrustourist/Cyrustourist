import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../main.dart' show navigatorKey;
import '../live/live_entry.dart';
import '../core/language/menu_translations.dart';
import '../models/cyrus_announcement.dart';
import '../pages/announcements_page.dart';
import 'cache_service.dart';
import 'call_service.dart';
import 'group_service.dart';
import '../widgets/gift_celebration.dart';
import '../pages/groups/group_invite.dart';

/// سرویس مرکزی اعلان‌های سایروس توریست.
class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  /// آدرس API اعلان‌های سایروس توریست.
  static const String _endpoint =
      'https://cyrus-tourist-api.cyrustourist.workers.dev/notifications';

  /// کلید ذخیره‌سازی آخرین شناسه‌ی دیده‌شده (برای شمارش خوانده‌نشده‌ها).
  static const String _lastSeenIdKey = 'cyrus_last_seen_notification_id';

  /// کلید ذخیره‌سازی شناسه‌ی پیام‌هایی که کاربر حذف کرده است.
  static const String _dismissedIdsKey = 'cyrus_dismissed_notification_ids';

  /// کلید ذخیره‌سازی آخرین تعداد خوانده‌نشده‌ای که برایش افکت صدا پخش شده.
  static const String _lastNotifiedCountKey =
      'cyrus_last_notified_unread_count';

  /// کلید ذخیره‌سازی روشن/خاموش بودن افکت صدای آگهی جدید.
  static const String _soundEnabledKey =
      'cyrus_announcement_sound_enabled';

  // ==========================================================
  // Topic اعلان‌های عمومی (برای ارسال Push از سمت دیتابیس/سرور)
  // ==========================================================

  /// نام Topic ای که همه‌ی دستگاه‌ها به‌صورت خودکار در آن عضو می‌شوند.
  /// سمت سرور باید پیام FCM را دقیقاً به همین Topic ارسال کند.
  static const String notificationTopic = 'cyrus_all_users';

  // ==========================================================
  // تنظیمات کانال اعلان اندروید
  // ==========================================================

  static const String _channelId = 'cyrus_alerts_v2';
  // کانال قدیمی (اهمیت آن در گوشی‌ها قابل تغییر نبود؛ حذف می‌شود)
  static const String _oldChannelId = 'cyrus_default_channel';
  static const String _channelName = 'Cyrus Tourist';
  static const String _channelDescription =
      'اعلان‌ها و پیام‌های سایروس توریست';

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  // ==========================================================
  // بخش ۱: دریافت اعلان‌ها از سرور
  // ==========================================================

  Future<List<CyrusAnnouncement>> fetchAnnouncements() async {
    final client = HttpClient();

    try {
      client.connectionTimeout = const Duration(seconds: 10);

      final uri = Uri.parse(_endpoint);
      final request = await client.getUrl(uri);
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');

      final response = await request.close();

      if (response.statusCode != 200) {
        return const [];
      }

      final body = await response.transform(const Utf8Decoder()).join();
      final decoded = jsonDecode(body);

      if (decoded is! Map<String, dynamic>) {
        return const [];
      }

      final rawList = decoded['data'];

      if (rawList is! List) {
        return const [];
      }

      final dismissedIds = await _getDismissedIds();

      final items = rawList
          .whereType<Map<String, dynamic>>()
          .map(CyrusAnnouncement.fromJson)
          .where((item) => item.isActive)
          .where((item) => !dismissedIds.contains(item.id))
          .toList();

      items.sort((a, b) => b.id.compareTo(a.id));

      return items;
    } catch (error) {
      debugPrint('Cyrus Tourist Notification fetch error: $error');
      return const [];
    } finally {
      client.close();
    }
  }

  Future<int> getUnreadCount() async {
    final items = await fetchAnnouncements();

    if (items.isEmpty) {
      return 0;
    }

    final lastSeenId = await CacheService.instance.getInt(_lastSeenIdKey) ?? 0;

    return items.where((item) => item.id > lastSeenId).length;
  }

  Future<void> markAllAsRead(List<CyrusAnnouncement> items) async {
    if (items.isEmpty) {
      return;
    }

    final maxId = items.map((item) => item.id).reduce(
          (a, b) => a > b ? a : b,
        );

    final currentLastSeen =
        await CacheService.instance.getInt(_lastSeenIdKey) ?? 0;

    if (maxId > currentLastSeen) {
      await CacheService.instance.setInt(_lastSeenIdKey, maxId);
    }

    await CacheService.instance.setInt(_lastNotifiedCountKey, 0);
  }

  // ==========================================================
  // افکت صدای آگهی جدید
  // ==========================================================

  // ==========================================================
  // روشن/خاموش بودن دریافت اعلان‌های برنامه (Push)
  // ==========================================================

  static const String _pushEnabledKey = 'cyrus_push_enabled';

  Future<bool> isPushEnabled() async {
    final value = await CacheService.instance.getInt(_pushEnabledKey);
    return value == null || value == 1;
  }

  /// خاموش کردن = لغو عضویت در Topic (اعلان حتی وقتی برنامه بسته است هم
  /// نمی‌رسد) و نمایش ندادن پیام‌های لحظه‌ای داخل برنامه.
  Future<void> setPushEnabled(bool enabled) async {
    await CacheService.instance.setInt(_pushEnabledKey, enabled ? 1 : 0);

    try {
      if (enabled) {
        await FirebaseMessaging.instance.subscribeToTopic(notificationTopic);
      } else {
        await FirebaseMessaging.instance.unsubscribeFromTopic(notificationTopic);
      }
    } catch (e) {
      debugPrint('FCM topic update error: $e');
    }
  }

  Future<bool> isAnnouncementSoundEnabled() async {
    final value = await CacheService.instance.getInt(_soundEnabledKey);
    return value == null || value == 1;
  }

  Future<void> setAnnouncementSoundEnabled(bool enabled) async {
    await CacheService.instance.setInt(_soundEnabledKey, enabled ? 1 : 0);
  }

  Future<void> maybePlayNewAnnouncementSound() async {
    final unread = await getUnreadCount();

    final lastNotified =
        await CacheService.instance.getInt(_lastNotifiedCountKey) ?? 0;

    if (unread > lastNotified) {
      await CacheService.instance.setInt(_lastNotifiedCountKey, unread);

      final soundOn = await isAnnouncementSoundEnabled();

      if (soundOn) {
        unawaited(SystemSound.play(SystemSoundType.alert));
      }
    } else if (unread < lastNotified) {
      await CacheService.instance.setInt(_lastNotifiedCountKey, unread);
    }
  }

  // ==========================================================
  // حذف محلی یک پیام
  // ==========================================================

  Future<void> dismiss(int id) async {
    final ids = await _getDismissedIds();

    if (ids.add(id)) {
      await _saveDismissedIds(ids);
    }
  }

  Future<Set<int>> _getDismissedIds() async {
    final raw = await CacheService.instance.getJson(_dismissedIdsKey);

    if (raw is! List) {
      return <int>{};
    }

    return raw.map((value) {
      if (value is int) return value;
      if (value is num) return value.toInt();
      return int.tryParse('$value') ?? -1;
    }).where((id) => id >= 0).toSet();
  }

  Future<void> _saveDismissedIds(Set<int> ids) async {
    await CacheService.instance.setJson(
      _dismissedIdsKey,
      ids.toList(),
    );
  }

  // ==========================================================
  // بخش ۲: نمایش اعلان واقعی سیستم + اتصال FCM
  // ==========================================================

  bool _initialized = false;

  bool get isInitialized => _initialized;

  /// آماده‌سازی سرویس اعلان‌ها
  Future<void> initialize() async {
    if (_initialized) {
      return;
    }

    // عضویت در Topic قبل از هر مرحلهٔ دیگر و مستقل از آن‌ها (اگر مجوز/کانال/نمایش
    // اعلان خطا بدهد یا گیر کند، عضویت Push از دست نرود) + تلاش مجدد.
    unawaited(_subscribeTopicWithRetry());

    const androidInit = AndroidInitializationSettings('@drawable/ic_stat_notify');
    const initSettings = InitializationSettings(android: androidInit);

    await _localNotifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (response) {
        // دکمه‌های «پاسخ» / «رد» اعلان تماس
        if (CallService.handleNotificationAction(response)) return;
        _handleTap(response.payload);
      },
      onDidReceiveBackgroundNotificationResponse: callNotificationBackgroundTap,
    );

    const channel = AndroidNotificationChannel(
      _channelId,
      _channelName,
      description: _channelDescription,
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
      showBadge: true,
    );

    final androidPlugin = _localNotifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();

    try {
      await androidPlugin?.deleteNotificationChannel(_oldChannelId);
    } catch (_) {}
    await androidPlugin?.createNotificationChannel(channel);
    await androidPlugin?.requestNotificationsPermission();

    await FirebaseMessaging.instance.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    // عضویت خودکار در Topic عمومی — از این پس سرور با ارسال پیام به
    // Topic زیر، بدون نیاز به ذخیره‌ی توکن هر دستگاه، به همه‌ی
    // کاربران Push واقعی (حتی وقتی اپ بسته یا در پس‌زمینه است) می‌فرستد.
    try {
      if (await isPushEnabled()) {
        await FirebaseMessaging.instance.subscribeToTopic(notificationTopic);
        debugPrint('Subscribed to FCM topic: $notificationTopic');
      }
    } catch (e) {
      debugPrint('FCM topic subscribe error: $e');
    }

    // چاپ توکن FCM در Terminal / Logcat بدون باز کردن دیالوگ مزاحم روی صفحه
    try {
      final token = await FirebaseMessaging.instance.getToken();
      // امنیت: توکن فقط در نسخهٔ دیباگ چاپ می‌شود؛ در Release هیچ‌چیز در Logcat نمی‌آید
      if (kDebugMode) {
        debugPrint('=== CYRUS TOURIST FCM TOKEN ===');
        debugPrint(token);
        debugPrint('================================');
      }
    } catch (e) {
      debugPrint('FCM Token Fetch Error: $e');
    }

    final initialMessage =
        await FirebaseMessaging.instance.getInitialMessage();

    if (initialMessage != null) {
      _handleTap(jsonEncode(initialMessage.data));
    }

    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      _handleTap(jsonEncode(message.data));
    });

    FirebaseMessaging.onMessage.listen(_onForegroundMessage);

    _initialized = true;
  }

  Future<void> _subscribeTopicWithRetry() async {
    const delays = [0, 5, 20, 60, 180];

    for (final seconds in delays) {
      if (seconds > 0) {
        await Future<void>.delayed(Duration(seconds: seconds));
      }

      try {
        if (!await isPushEnabled()) return;

        await FirebaseMessaging.instance.setAutoInitEnabled(true);
        await FirebaseMessaging.instance
            .subscribeToTopic(notificationTopic)
            .timeout(const Duration(seconds: 20));

        debugPrint('Subscribed to FCM topic: $notificationTopic');
        return;
      } catch (e) {
        debugPrint('FCM topic subscribe retry error: $e');
      }
    }
  }

  /// دریافت دستی توکن FCM (جهت استفاده در پنل تنظیمات یا دیباگ اختیاری)
  Future<String?> getFcmToken() async {
    try {
      return await FirebaseMessaging.instance.getToken();
    } catch (error) {
      debugPrint('FCM token error: $error');
      return null;
    }
  }

  /// متد نمایش پاپ‌آپ توکن به درخواست کاربر (اختیاری)
  Future<void> showDebugTokenDialog(BuildContext context) async {
    final token = await getFcmToken();

    if (!context.mounted) return;

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('FCM Token (تست نوتیفیکیشن)'),
        content: SingleChildScrollView(
          child: SelectableText(
            token ?? 'توکن دریافت نشد (اتصال اینترنت/Google Play Services را چک کنید)',
          ),
        ),
        actions: [
          if (token != null)
            TextButton(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: token));
                Navigator.pop(context);
              },
              child: const Text('کپی و بستن'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('بستن'),
          ),
        ],
      ),
    );
  }

  Future<void> _onForegroundMessage(RemoteMessage message) async {
    // هدیهٔ لحظه‌ای (data-only): یک ثانیه بعد هدیه گرفته و جشن نشان داده می‌شود
    if (message.data['type'] == 'gift') {
      GiftCelebration.wake();
      return;
    }

    // تماس صوتی ورودی: مستقیم صفحهٔ تماس را باز کن (وابسته به تنظیم اعلان‌های عمومی نیست)
    if (message.data['type'] == 'call' || message.data['type'] == 'call_msg') {
      unawaited(CallService.handleForegroundData(Map<String, dynamic>.from(message.data)));
      return;
    }

    // گروه‌ها و چت شخصی: بیدارباش data-only؛ صفحهٔ باز همان لحظه بروز می‌شود
    if (GroupPush.isGroupData(message.data)) {
      GroupPush.handleForeground(Map<String, dynamic>.from(message.data), notify: await isPushEnabled());
      return;
    }

    if (!await isPushEnabled()) {
      return;
    }

    final notification = message.notification;

    final title = notification?.title ?? 'Cyrus Tourist';
    final body = notification?.body ?? '';

    if (body.isEmpty) {
      return;
    }

    await _localNotifications.show(
      message.hashCode,
      title,
      body,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDescription,
          importance: Importance.max,
          priority: Priority.max,
          icon: '@drawable/ic_stat_notify',
          playSound: true,
          enableVibration: true,
        ),
      ),
      payload: jsonEncode(message.data),
    );
  }

  void _handleTap(String? payload) {
    if (payload == null || payload.isEmpty) {
      return;
    }

    try {
      final data = jsonDecode(payload);

      if (data is! Map<String, dynamic>) {
        return;
      }

      if (data['type'] == 'call' || data['type'] == 'call_msg') {
        unawaited(CallService.instance.handlePush(data));
        return;
      }

      // کلاس آنلاین: اعلان «کلاس شروع شد» → ورود مستقیم به کلاس
      if (data['type'] == 'live_class') {
        LiveEntry.openFromPush(data);
        return;
      }

      if (data['type'] == 'dm_msg' || data['type'] == 'group_msg' || data['type'] == 'group_added') {
        unawaited(GroupInvite.openById(int.tryParse('${data['group_id']}') ?? 0));
        return;
      }

      final screen = data['screen'];

      if (screen == 'announcements') {
        navigatorKey.currentState?.push(
          MaterialPageRoute(
            builder: (_) => AnnouncementsPage(
              languageCode: MenuLanguage.current,
            ),
          ),
        );
      }
    } catch (error) {
      debugPrint('Cyrus Tourist Notification tap parse error: $error');
    }
  }

  Future<void> show({
    required String title,
    required String body,
    String? payload,
  }) async {
    if (!_initialized) {
      await initialize();
    }

    await _localNotifications.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      title,
      body,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDescription,
          importance: Importance.max,
          priority: Priority.max,
          icon: '@drawable/ic_stat_notify',
          playSound: true,
          enableVibration: true,
        ),
      ),
      payload: payload,
    );
  }

  Future<void> showWelcome({
    String languageCode = 'fa',
  }) async {
    switch (languageCode) {
      case 'en':
        await show(
          title: 'Cyrus Tourist',
          body: 'Welcome to Cyrus Tourist.',
        );
        break;

      case 'ar':
        await show(
          title: 'Cyrus Tourist',
          body: 'مرحباً بكم في سايروس توريست.',
        );
        break;

      case 'fa':
      default:
        await show(
          title: 'سایروس توریست',
          body: 'به سایروس توریست خوش آمدید.',
        );
        break;
    }
  }

  Future<void> showTourismUpdate({
    required String title,
    required String body,
    String? itemId,
  }) async {
    await show(
      title: title,
      body: body,
      payload: itemId,
    );
  }

  Future<void> reset() async {
    _initialized = false;
  }
}
