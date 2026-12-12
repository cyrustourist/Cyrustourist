import 'dart:async';
import 'dart:convert';
import 'dart:io' show HttpClient;
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'services/safe_prefs.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import 'services/notification_service.dart';
import 'services/call_service.dart';
import 'services/group_service.dart';
import 'services/connection_status_service.dart';
import 'services/pending_queue_service.dart';
import 'core/network/api_service.dart';
import 'widgets/resilient_tile_layer.dart';
import 'widgets/map_tools/map_tools.dart';
import 'config/carto_config.dart';

import 'map_place.dart';
import 'core/language/app_language.dart';
import 'core/language/menu_translations.dart';
import 'services/map_places_service.dart';
import 'services/local_gazetteer.dart';
import 'services/local_poi_service.dart';
import 'services/offline_tiles.dart';
import 'services/location_manager.dart';
import 'pages/map/map_places_service.dart' as poi;
import 'pages/category_explorer_page.dart';


// ============================================================
// NEW PAGES
// ============================================================

import 'models/showcase_item.dart';
import 'pages/showcase/showcase_gallery_page.dart';
import 'pages/travel/travel_guide_page.dart' as travel_guide;

// ------------------------------------------------------------
// فایل‌های هدر و کلیدهای ۷/۸/۹ (اتصال نهایی)
// ------------------------------------------------------------
import 'widgets/cyrus_language_button.dart';
import 'widgets/cyrus_header_account_button.dart';
import 'pages/tourism_tour_page.dart';
import 'widgets/account/cyrus_account_screen.dart';
import 'widgets/search/cyrus_smart_search.dart';
import 'widgets/voice_search_sheet.dart';
import 'widgets/settings/cyrus_settings_screen.dart';
import 'pages/favorites_page.dart';
import 'services/deep_link_service.dart';
import 'widgets/gift_celebration.dart';
import 'widgets/home/cyrus_home_view.dart';
import 'widgets/home/cyrus_home_style.dart';
import 'pages/registration_hub_page.dart';

// ============================================================
// MAIN
// ============================================================

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  // تماس ورودی / پیام رد تماس (data-only): اعلان تمام‌صفحه یا اعلان پیام می‌سازد
  final type = message.data['type'];
  if (type == 'call' || type == 'call_msg') {
    await CallService.handleBackgroundData(Map<String, dynamic>.from(message.data));
  } else if (type == 'dm_msg' || type == 'group_msg' || type == 'group_added') {
    // پیام شخصی: اعلان کوتاه (بدون متن پیام)؛ بیدارباش گروه فقط وقتی صفحه باز است مصرف می‌شود
    await GroupPush.handleBackground(Map<String, dynamic>.from(message.data));
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await Firebase.initializeApp();
    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
  } catch (e) {
    debugPrint('Firebase init ignored on web/unsupported platforms: $e');
  }

  await CyrusHomeStyle.instance.load();

  // اگر اپ با اعلان تماس باز شده، اسپلش ۳ثانیه‌ای حذف و مستقیم به تماس می‌رویم
  await CallService.detectLaunch();

  runApp(const CyrusTouristApp());

  // پایگاه آفلاین جاذبه‌ها/اقامتگاه‌ها/مراکز سلامت را پیش‌هنگام بارگذاری می‌کنیم
  // تا اولین جستجو بدون اینترنت منتظر باز و رمزگشایی فایل نماند.
  unawaited(LocalPoiService.instance.warmUp());

  // پوشهٔ نقشهٔ آفلاین از ابتدا آماده شود تا اولین کاشی‌ها بدون تأخیر از حافظه بیایند
  unawaited(OfflineTiles.init());

  // اعلان‌ها/FCM به اینترنت نیاز دارند (توکن، عضویت در Topic)؛ اگر قبل از runApp
  // منتظرشان بمانیم، با اینترنت قطع برنامه روی اسپلش اولیهٔ اندروید گیر می‌کند.
  // پس بعد از بالا آمدن برنامه و در پس‌زمینه راه‌اندازی می‌شوند.
  unawaited(
    NotificationService.instance.initialize().catchError((Object e) {
      debugPrint('Notification init failed (offline?): $e');
    }),
  );

  // اشتراک topic گروه‌های من (هر اجرا یک‌بار، سبک)
  unawaited(GroupPush.syncTopics());

  // تماس صوتی: ثبت توکن FCM و کانال اعلان تماس (بعد از بالا آمدن برنامه)
  unawaited(
    CallService.instance.init().catchError((Object e) {
      debugPrint('Call init failed (offline?): $e');
    }),
  );

  // لینک‌های عمومی (https://cyrustourist.ir/<نوع>/<شناسه>) مستقیم در برنامه باز می‌شوند
  DeepLinkService.init();
}

// ============================================================
// APP
// ============================================================

class CyrusTouristApp extends StatelessWidget {
  const CyrusTouristApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey,
      debugShowCheckedModeBanner: false,
      title: 'Cyrus Tourist',
      theme: ThemeData(
        useMaterial3: true,
      ),
      home: const SplashPage(),
    );
  }
}

// ============================================================
// TEXT & MULTI-LANGUAGE MANAGEMENT
// ============================================================

class AppText {
  static String map() {
    switch (LanguageManager.current) {
      case AppLanguage.persian:
        return 'نقشه';
      case AppLanguage.arabic:
        return 'الخريطة';
      case AppLanguage.english:
        return 'Map';
      case AppLanguage.german:
        return 'Karte';
      case AppLanguage.spanish:
        return 'Mapa';
      case AppLanguage.french:
        return 'Carte';
      case AppLanguage.italian:
        return 'Mappa';
      case AppLanguage.russian:
        return 'Карта';
      case AppLanguage.turkish:
        return 'Harita';
      case AppLanguage.chinese:
        return '地图';
    }
  }

  static bool get rtl =>
      LanguageManager.current == AppLanguage.persian ||
      LanguageManager.current == AppLanguage.arabic;

  static String title() {
    switch (LanguageManager.current) {
      case AppLanguage.persian:
        return 'سایروس توریست';
      case AppLanguage.arabic:
        return 'سايروس توريست';
      case AppLanguage.english:
      case AppLanguage.german:
      case AppLanguage.spanish:
      case AppLanguage.french:
      case AppLanguage.italian:
      case AppLanguage.russian:
      case AppLanguage.turkish:
      case AppLanguage.chinese:
        return 'Cyrus Tourist';
    }
  }

  static String languageName() {
    return LanguageManager.languageName(LanguageManager.current);
  }
}

// ============================================================
// SPLASH PAGE
// ============================================================

class SplashPage extends StatefulWidget {
  const SplashPage({super.key});

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> {
  @override
  void initState() {
    super.initState();

    if (CallService.launchedByCall) {
      unawaited(_initLanguages());
      _launchFromCall();
      return;
    }

    unawaited(_boot());
  }

  /// حداقل زمان نمایش اسپلش (برای جلوگیری از چشمک‌زدن) و سقف انتظار برای آماده‌شدن زبان‌ها.
  /// قبلاً همیشه ۳ ثانیه ثابت منتظر می‌ماند؛ حالا به‌محض آماده بودن زبان‌ها وارد صفحهٔ اصلی می‌شود.
  static const Duration _minShow = Duration(milliseconds: 700);
  static const Duration _maxWait = Duration(seconds: 2);

  Future<void> _boot() async {
    final t0 = DateTime.now();
    try {
      await _initLanguages().timeout(_maxWait);
    } catch (_) {
      // زبان‌ها دیر شدند یا خطا دادند؛ با زبان پیش‌فرض ادامه می‌دهیم
    }
    final left = _minShow - DateTime.now().difference(t0);
    if (left > Duration.zero) await Future<void>.delayed(left);
    if (mounted) _goHome();
  }

  /// صفحهٔ اصلی را جایگزین اسپلش می‌کند؛ اگر در این فاصله صفحهٔ تماس جلو آمده، زیر آن قرار می‌گیرد
  /// (قبلاً pushReplacement خودِ صفحهٔ تماس را برمی‌داشت).
  void _goHome() {
    final nav = Navigator.of(context);
    final home = MaterialPageRoute<void>(builder: (_) => const HomePage());
    if (ModalRoute.of(context)?.isCurrent ?? true) {
      nav.pushReplacement(home);
    } else {
      Route<dynamic>? top;
      nav.popUntil((r) {
        top = r;
        return true;
      });
      if (top == null) {
        nav.pushReplacement(home);
      } else {
        nav.replaceRouteBelow(anchorRoute: top!, newRoute: home);
      }
    }
    // از این لحظه لینک‌های عمومی می‌توانند روی صفحه‌ی اصلی باز شوند
    DeepLinkService.markReady();
  }

  /// باز شدن با اعلان تماس: ابتدا صفحهٔ تماس، سپس صفحهٔ اصلی زیر آن.
  Future<void> _launchFromCall() async {
    var done = false;
    unawaited(CallService.instance.openLaunchedCall().whenComplete(() => done = true));
    final t0 = DateTime.now();
    while (mounted && !done && !CallService.instance.pageOpen && DateTime.now().difference(t0) < const Duration(seconds: 10)) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    if (mounted) _goHome();
  }

  /// زبان کلیدهای صفحه اصلی (MenuLanguage) منبع اصلی است؛
  /// زبان کلی برنامه (LanguageManager) با آن همگام می‌شود.
  Future<void> _initLanguages() async {
    await MenuLanguage.load();
    await LanguageManager.load();
    LanguageManager.current = _appLanguageFromCode(MenuLanguage.current);
    await MenuTranslations.preloadAll();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SizedBox.expand(
        child: Image.asset(
          'assets/images/splash.jpg',
          fit: BoxFit.contain,
          errorBuilder: (context, error, stackTrace) {
            return const Center(
              child: Text(
                'Cyrus Tourist',
                style: TextStyle(
                  color: Color(0xffffd36a),
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

// ============================================================
// HOME PAGE
// ============================================================

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

/// تبدیل کد زبان (fa/en/ar/...) به AppLanguage؛ برای همگام‌سازی
/// زبان کلیدهای صفحه اصلی (MenuLanguage) با زبان کلی برنامه (LanguageManager).
AppLanguage _appLanguageFromCode(String code) {
  switch (code.toLowerCase()) {
    case 'en':
      return AppLanguage.english;
    case 'ar':
      return AppLanguage.arabic;
    case 'de':
      return AppLanguage.german;
    case 'es':
      return AppLanguage.spanish;
    case 'fr':
      return AppLanguage.french;
    case 'it':
      return AppLanguage.italian;
    case 'ru':
      return AppLanguage.russian;
    case 'tr':
      return AppLanguage.turkish;
    case 'zh':
      return AppLanguage.chinese;
    case 'fa':
    default:
      return AppLanguage.persian;
  }
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  int _headerBadgeTick = 0;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // برگشت به برنامه: فوراً هدیه‌های تازه را بررسی کن؛ در پس‌زمینه بررسی دوره‌ای متوقف است
    if (state == AppLifecycleState.resumed) {
      GiftCelebration.checkNow(() => mounted ? context : null);
      GiftCelebration.startWatching(() => mounted ? context : null);
    } else if (state == AppLifecycleState.paused) {
      GiftCelebration.stopWatching();
    }
  }

  @override
  void initState() {
    super.initState();
    NotificationService.instance.maybePlayNewAnnouncementSound();
    // هدیه‌های منتظر (پاداش معرفی، هدیهٔ مدیر): آتش‌بازی + نمایش سکه + ادامه
    GiftCelebration.checkOnOpen(() => mounted ? context : null);
    WidgetsBinding.instance.addObserver(this);
    GiftCelebration.startWatching(() => mounted ? context : null);
    // بررسی سلامت سرور در پس‌زمینه (بدون قفل‌کردن UI) طبق دستور کار Android:
    // اگر API در دسترس نبود، بقیه‌ی سرویس‌ها (که خودشان API → Cache → محلی
    // را مدیریت می‌کنند) بدون تغییر رفتار عادی ادامه می‌دهند.
    ApiService.isHealthy();
    ConnectionStatusService.startWatching(
      onReconnected: () {
        // TODO: وقتی Endpointهای نوشتنی سرور مشخص شد، اینجا هر PendingAction
        // را واقعاً با ApiService بفرستید و true/false واقعی برگردانید.
        PendingQueueService.instance.trySync((action) async => false);
      },
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    GiftCelebration.stopWatching(dispose: true);
    ConnectionStatusService.stopWatching();
    super.dispose();
  }

  String buttonTitle(int number) {
    switch (number) {
      case 1:
        return 'نقشه گردشگری';
      case 2:
        return 'گردشگری سلامت';
      case 3:
        return 'جاذبه‌ها';
      case 4:
        return 'اقامتگاه‌ها';
      case 5:
        return 'راهنمای سفر';
      case 6:
        return 'فیلم‌های ویژه';
      case 7:
        return 'جستجوی هوشمند';
      case 8:
        return 'تور گردشگری';
      default:
        return 'Cyrus Tourist';
    }
  }

  /// شماره‌ی کلید در اپ: ۱ نقشه، ۲ سلامت، ۳ جاذبه‌ها، ۴ اقامتگاه‌ها،
  /// ۵ راهنمای سفر، ۶ فیلم‌های ویژه، ۷ جستجوی هوشمند، ۸ تور گردشگری.
  /// (ترتیب نمایش روی صفحه در kHomeButtonOrder تعیین می‌شود.)
  void tap(int number) {
    if (number == 1) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const SmartMapPage()));
      return;
    }

    if (number == 2) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => const CategoryExplorerPage(initialCategory: PlaceCategory.health),
        ),
      );
      return;
    }

    if (number == 3) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => const CategoryExplorerPage(initialCategory: PlaceCategory.attraction),
        ),
      );
      return;
    }

    if (number == 4) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => const CategoryExplorerPage(initialCategory: PlaceCategory.accommodation),
        ),
      );
      return;
    }

    if (number == 5) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => travel_guide.TravelGuidePage()));
      return;
    }

    if (number == 6) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => const ShowcaseGalleryPage(kind: ShowcaseKind.video, showHubBanner: true),
        ),
      );
      return;
    }

    if (number == 7) {
      _openSmartSearch();
      return;
    }

    if (number == 8) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => TourismTourPage(languageCode: MenuLanguage.current),
        ),
      );
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => WorkInProgressPage(number: number, title: buttonTitle(number)),
      ),
    );
  }

  void _openSmartSearch() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CyrusSmartSearch(languageCode: MenuLanguage.current),
      ),
    );
  }

  void _openFavorites() {
    Navigator.push(context, MaterialPageRoute(builder: (_) => const FavoritesPage()));
  }

  void _openResidenceRegister() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const RegistrationHubPage()),
    );
  }

  /// لمس عکس‌های چرخشی تبلیغات ← ثبت‌نام همان دسته (مزایا و قوانین ← فرم ثبت)
  void _openRegisterCategory(String category) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RegistrationHubPage(initialCategory: category),
      ),
    );
  }

  Future<void> _openAccount() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CyrusAccountScreen(languageCode: MenuLanguage.current),
      ),
    );
    if (mounted) {
      setState(() {
        _headerBadgeTick++;
      });
    }
  }

  // ------------------------------------------------------------
  // هدر: همبرگری (چپ) ، زبان و حساب کاربری (راست)
  // ------------------------------------------------------------

  Widget _menuButton() {
    return HeaderGlassPress(
      child: Tooltip(
        message: MenuTranslations.tooltip(MenuLanguage.current, 'menu'),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const CyrusSettingsScreen()),
          ),
          child: Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xff173246), Color(0xff081722)],
              ),
              border: Border.all(color: const Color(0xffffd36a), width: 2),
            ),
            child: const Icon(
              Icons.menu_rounded,
              color: Color(0xffffd36a),
              size: 24,
            ),
          ),
        ),
      ),
    );
  }

  Widget _languageButton() {
    return HeaderGlassPress(
      shape: BoxShape.rectangle,
      borderRadius: BorderRadius.circular(16),
      child: CyrusLanguageButton(
        currentLanguage: MenuLanguage.current,
        width: 92,
        height: 44,
        onLanguageChanged: (code) async {
          await MenuLanguage.setLanguage(code);
          await LanguageManager.setLanguage(_appLanguageFromCode(code));
          if (mounted) setState(() {});
        },
      ),
    );
  }

  Widget _accountButton() {
    return HeaderGlassPress(
      shape: BoxShape.rectangle,
      borderRadius: BorderRadius.circular(16),
      child: CyrusHeaderAccountButton(
        currentLanguage: MenuLanguage.current,
        refreshToken: _headerBadgeTick,
        width: 62,
        height: 44,
        onAccountPressed: _openAccount,
      ),
    );
  }

  Widget _buildHeader() {
    return SizedBox(
      height: 48,
      child: Row(
        children: [
          _menuButton(),
          const Spacer(),
          _languageButton(),
          const SizedBox(width: 8),
          _accountButton(),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      drawer: _buildMenuDrawer(),
      body: CyrusHomeView(
        header: _buildHeader(),
        onButtonTap: tap,
        onOpenSearch: _openSmartSearch,
        onOpenFavorites: _openFavorites,
        onOpenRegister: _openResidenceRegister,
        onOpenRegisterCategory: _openRegisterCategory,
      ),
    );
  }

  Widget _buildMenuDrawer() {
    return Drawer(
      backgroundColor: const Color(0xff071722),
      child: SafeArea(
        child: Directionality(
          textDirection: MenuLanguage.isRtl ? TextDirection.rtl : TextDirection.ltr,
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: Color(0x33ffd36a))),
                ),
                child: const Text(
                  'Cyrus Tourist',
                  style: TextStyle(
                    color: Color(0xffffd36a),
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
              ),
              for (var number = 1; number <= 8; number++) _drawerItem(number),
            ],
          ),
        ),
      ),
    );
  }

  Widget _drawerItem(int number) {
    final text = MenuTranslations.title(MenuLanguage.current, number);
    final label = text.isNotEmpty ? text : buttonTitle(number);

    return ListTile(
      leading: CircleAvatar(
        backgroundColor: const Color(0xff0b506b),
        foregroundColor: const Color(0xffffd36a),
        child: Text('$number', style: const TextStyle(fontWeight: FontWeight.bold)),
      ),
      title: Text(
        label,
        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
      ),
      onTap: () {
        Navigator.of(context).pop();
        tap(number);
      },
    );
  }
}

// ============================================================
// WORK IN PROGRESS PAGE
// ============================================================

// ================================================================
// آیکون‌های بالای کلیدها (منو، زبان، حساب کاربری، علاقه‌مندی‌ها):
// پوسته شیشه‌ای (بلور) + درخشش طلایی هنگام لمس.
// ================================================================
class HeaderGlassPress extends StatefulWidget {
  const HeaderGlassPress({
    super.key,
    required this.child,
    this.shape = BoxShape.circle,
    this.borderRadius,
  });

  final Widget child;
  final BoxShape shape;
  final BorderRadius? borderRadius;

  @override
  State<HeaderGlassPress> createState() => _HeaderGlassPressState();
}

class _HeaderGlassPressState extends State<HeaderGlassPress> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final isCircle = widget.shape == BoxShape.circle;
    final radius = widget.borderRadius ?? BorderRadius.circular(999);

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => setState(() => _pressed = true),
      onPointerUp: (_) => setState(() => _pressed = false),
      onPointerCancel: (_) => setState(() => _pressed = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          shape: widget.shape,
          borderRadius: isCircle ? null : radius,
          boxShadow: _pressed
              ? [
                  BoxShadow(
                    color: const Color(0xffffd36a).withValues(alpha: 0.9),
                    blurRadius: 20,
                    spreadRadius: 2,
                  ),
                ]
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.25),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
        ),
        child: ClipRRect(
          borderRadius: isCircle ? BorderRadius.circular(999) : radius,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

class WorkInProgressPage extends StatelessWidget {
  final int number;
  final String title;

  const WorkInProgressPage({
    super.key,
    required this.number,
    required this.title,
  });

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: AppText.rtl ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: const Color(0xff071722),
        appBar: AppBar(
          backgroundColor: const Color(0xff071722),
          foregroundColor: Colors.white,
          centerTitle: true,
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        ),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.construction, color: Color(0xffffd36a), size: 70),
              const SizedBox(height: 25),
              Text(
                title,
                style: const TextStyle(
                  color: Color(0xffffd36a),
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              const Text('در حال ساخت و بروزرسانی', style: TextStyle(color: Colors.white, fontSize: 18)),
              const SizedBox(height: 12),
              Text(
                'کلید شماره $number',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 14),
              ),
              const SizedBox(height: 30),
              ElevatedButton.icon(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.arrow_back),
                label: const Text('بازگشت'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// SMART MAP PAGE
// ============================================================

class _QuickServiceTool {
  final IconData icon;
  final String title;
  final String amenityTag;

  const _QuickServiceTool({
    required this.icon,
    required this.title,
    required this.amenityTag,
  });
}

class SmartMapPage extends StatefulWidget {
  const SmartMapPage({super.key});

  @override
  State<SmartMapPage> createState() => _SmartMapPageState();
}

class _SmartMapPageState extends State<SmartMapPage> with SingleTickerProviderStateMixin {
  final MapController mapController = MapController();
  final MapMeasureController measure = MapMeasureController();
  static const LatLng iranCenter = LatLng(32.4279, 53.6880);

  LatLng? userLocation;
  bool routingInProgress = false;

  static const String currentLocationLabel = 'موقعیت فعلی من';

  final TextEditingController originController = TextEditingController(text: currentLocationLabel);
  final TextEditingController destinationController = TextEditingController();

  final FocusNode originFocusNode = FocusNode();
  final FocusNode destinationFocusNode = FocusNode();

  final LayerLink originLayerLink = LayerLink();
  final LayerLink destinationLayerLink = LayerLink();

  OverlayEntry? _suggestionsOverlay;
  Timer? _suggestionsDebounce;

  bool loading = true;
  bool mapReady = false;
  bool locationLoading = false;

  String? locationWarning;

  late AnimationController animationController;
  late Animation<double> scaleAnimation;
  late Animation<double> rotationAnimation;
  late Animation<double> glowAnimation;

  @override
  void initState() {
    super.initState();

    SavedPinsService.load();

    animationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat();

    scaleAnimation = Tween<double>(begin: 0.94, end: 1.06).animate(
      CurvedAnimation(parent: animationController, curve: Curves.easeInOut),
    );

    rotationAnimation = Tween<double>(begin: 0, end: 6.283).animate(
      CurvedAnimation(parent: animationController, curve: Curves.linear),
    );

    glowAnimation = Tween<double>(begin: 0.25, end: 0.85).animate(
      CurvedAnimation(parent: animationController, curve: Curves.easeInOut),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      prepareMap();
    });

    originFocusNode.addListener(() {
      if (!originFocusNode.hasFocus) {
        Future.delayed(const Duration(milliseconds: 150), _removeSuggestionsOverlay);
      }
    });

    destinationFocusNode.addListener(() {
      if (!destinationFocusNode.hasFocus) {
        Future.delayed(const Duration(milliseconds: 150), _removeSuggestionsOverlay);
      }
    });
  }

  @override
  void dispose() {
    _suggestionsDebounce?.cancel();
    _removeSuggestionsOverlay();

    measure.dispose();
    animationController.dispose();
    originController.dispose();
    destinationController.dispose();
    originFocusNode.dispose();
    destinationFocusNode.dispose();

    super.dispose();
  }

  Future<void> prepareMap() async {
    if (!mounted) return;

    setState(() {
      mapReady = true;
      loading = false;
    });
    // انیمیشن فقط برای صفحهٔ بارگذاری بود؛ بعد از آن بی‌دلیل هر فریم را بیدار نگه می‌داشت (باتری و روانی نقشه)
    animationController.stop();

    await loadLastLocation();
    await getLocation();
  }

  Future<void> loadLastLocation() async {
    try {
      final pref = await SharedPreferences.getInstance();
      final lat = pref.getDouble('last_lat');
      final lng = pref.getDouble('last_lng');

      if (lat == null || lng == null) return;

      final point = LatLng(lat, lng);

      if (!mounted) return;

      setState(() {
        userLocation = point;
      });

      mapController.move(point, 13);
    } catch (_) {}
  }

  bool get _originIsCurrentLocation {
    final text = originController.text.trim();
    return text.isEmpty || text == currentLocationLabel;
  }

  Future<LatLng?> _resolveOrigin() async {
    // اگر هنوز GPS جواب نداده، به‌جای جستجو دور مرکز ایران، موقعیت واقعی گرفته می‌شود.
    if (_originIsCurrentLocation && userLocation == null) {
      final fresh = await LocationManager.getCurrentLocation() ??
          await LocationManager.getLastKnownLocation();
      if (fresh != null) {
        userLocation = fresh;
        if (mounted) setState(() {});
      }
    }

    final referencePoint = userLocation ?? iranCenter;

    if (_originIsCurrentLocation) {
      return userLocation;
    }

    final text = originController.text.trim();

    // مبدأ از پیشنهادها انتخاب شده بود: بدون جستجوی دوباره
    if (originPoint != null && text == _selectedOriginName) {
      return originPoint;
    }

    return _resolvePoint(text, referencePoint);
  }

  /// ابتدا فهرست آفلاین (فوری)، سپس جستجوی آنلاین با timeout
  Future<LatLng?> _resolvePoint(String text, LatLng reference) async {
    final local = LocalGazetteer.search(text, limit: 1);
    if (local.isNotEmpty) return local.first.point;

    try {
      final results = await MapPlacesService().searchPlaces(
        query: text,
        userLocation: reference,
      );
      if (results.isNotEmpty) return results.first.location;
    } catch (_) {}

    return null;
  }

  Future<void> _openDirections(LatLng origin, LatLng destination) async {
    final url = 'https://www.google.com/maps/dir/?api=1'
        '&origin=${origin.latitude},${origin.longitude}'
        '&destination=${destination.latitude},${destination.longitude}';

    final uri = Uri.parse(url);

    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);

      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _localize(
                'امکان باز کردن مسیریاب وجود ندارد.',
                'Could not open navigation.',
                'تعذر فتح تطبيق المسار.',
              ),
            ),
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _localize(
              'خطا در باز کردن مسیریاب.',
              'Error opening navigation.',
              'حدث خطأ أثناء فتح المسار.',
            ),
          ),
        ),
      );
    }
  }

  Future<void> _startRouting() async {
    final destinationText = destinationController.text.trim();

    if (destinationText.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _localize(
              'لطفاً هدف سفر را وارد کنید.',
              'Please enter a destination.',
              'يرجى إدخال وجهة الرحلة.',
            ),
          ),
        ),
      );
      return;
    }

    setState(() {
      routingInProgress = true;
    });

    final destSelected =
        destinationPoint != null && destinationText == _selectedDestinationName;

    // مبدأ و مقصد هم‌زمان پیدا می‌شوند
    final originFuture = _resolveOrigin();
    final destFuture = destSelected
        ? Future<LatLng?>.value(destinationPoint)
        : _resolvePoint(destinationText, userLocation ?? iranCenter);

    final origin = await originFuture;
    final destination = await destFuture;

    if (!mounted) return;

    if (origin == null) {
      setState(() {
        routingInProgress = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _localize(
              _originIsCurrentLocation
                  ? 'موقعیت شما پیدا نشد. GPS را روشن کنید یا روی نقشه ثبت دستی بزنید.'
                  : 'مبدأ پیدا نشد. لطفاً نام دقیق‌تری وارد کنید.',
              _originIsCurrentLocation
                  ? 'Your location was not found. Turn on GPS or pick it on the map.'
                  : 'Origin not found. Please enter a more exact name.',
              _originIsCurrentLocation
                  ? 'لم يتم العثور على موقعك. فعّل GPS أو اختر الموقع على الخريطة.'
                  : 'لم يتم العثور على نقطة البداية. يرجى إدخال اسم أدق.',
            ),
          ),
        ),
      );
      return;
    }

    setState(() {
      routingInProgress = false;
    });

    if (destination == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _localize(
              'هدف سفر پیدا نشد. لطفاً نام دقیق‌تری وارد کنید.',
              'Destination not found. Please enter a more exact name.',
              'لم يتم العثور على الوجهة. يرجى إدخال اسم أدق.',
            ),
          ),
        ),
      );
      return;
    }

    await _openDirections(origin, destination);
  }

  String _localize(String fa, String en, String ar) {
    if (LanguageManager.current == AppLanguage.english) return en;
    if (LanguageManager.current == AppLanguage.arabic) return ar;
    return fa;
  }

  String lastLocationError = '';
  bool pickManual = false;

  /// وقتی GPS جواب نمی‌دهد: کاربر مکان خودش را روی نقشه می‌زند و برای دفعهٔ بعد هم ذخیره می‌شود
  Future<void> _setManualLocation(LatLng point) async {
    setState(() {
      pickManual = false;
      userLocation = point;
      locationWarning = null;
    });
    mapController.move(point, 15);
    try {
      final pref = await SharedPreferences.getInstance();
      await pref.setDouble('last_lat', point.latitude);
      await pref.setDouble('last_lng', point.longitude);
    } catch (_) {}
  }
  LatLng? destinationPoint;
  LatLng? originPoint;
  String? _selectedOriginName;
  String? _selectedDestinationName;

  /// اولین موقعیت را از جریان موقعیت می‌گیرد؛ اول با سرویس گوگل، بعد با LocationManager اندروید.
  Future<Position?> _waitForFix() async {
    for (final force in [false, true]) {
      try {
        final stream = Geolocator.getPositionStream(
          locationSettings: AndroidSettings(
            accuracy: LocationAccuracy.low,
            distanceFilter: 0,
            forceLocationManager: force,
          ),
        );
        return await stream.first.timeout(Duration(seconds: force ? 20 : 30));
      } catch (_) {}
    }
    return null;
  }

  Future<void> getLocation() async {
    if (locationLoading) return;
    locationLoading = true;

    try {
      final enabled = await Geolocator.isLocationServiceEnabled();

      if (!enabled) {
        if (mounted) {
          setState(() {
            locationWarning = _localize(
              'موقعیت‌یاب دستگاه خاموش است',
              'Device location is turned off',
              'خدمة تحديد الموقع في الجهاز متوقفة',
            );
          });
        }
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) {
          setState(() {
            locationWarning = _localize(
              'دسترسی موقعیت فعال نیست',
              'Location access is not granted',
              'الوصول إلى الموقع غير مفعّل',
            );
          });
        }
        return;
      }

      // سریع: ۱) آخرین موقعیت (دستگاه یا ذخیره‌شدهٔ قبلی) همان لحظه نمایش داده می‌شود
      //       ۲) موقعیت تازه در ادامه می‌آید و نقشه را اصلاح می‌کند (۳) اگر سرویس گوگل نبود، LocationManager اندروید
      final pref = await SharedPreferences.getInstance();
      Position? position;
      try {
        position = await Geolocator.getLastKnownPosition();
      } catch (_) {}

      LatLng? quick;
      if (position != null) {
        quick = LatLng(position.latitude, position.longitude);
      } else {
        final sl = pref.getDouble('last_lat');
        final sg = pref.getDouble('last_lng');
        if (sl != null && sg != null) quick = LatLng(sl, sg);
      }
      if (quick != null && mounted) {
        setState(() {
          userLocation = quick;
          locationWarning = null;
        });
        mapController.move(quick, 15);
      }

      Position? fresh;
      try {
        fresh = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.medium,
          timeLimit: const Duration(seconds: 10),
        );
      } catch (_) {
        // دریافت مستقیم زمان‌بر شد (مثلاً داخل ساختمان): تا ۵۰ ثانیه منتظر اولین موقعیت می‌مانیم
        fresh = await _waitForFix();
        if (fresh == null && quick == null) {
          lastLocationError = 'timeout';
          throw Exception('no-fix');
        }
      }

      final point = fresh != null ? LatLng(fresh.latitude, fresh.longitude) : quick!;

      await pref.setDouble('last_lat', point.latitude);
      await pref.setDouble('last_lng', point.longitude);

      if (!mounted) return;

      setState(() {
        userLocation = point;
        locationWarning = null;
      });

      mapController.move(point, 15);
    } catch (e) {
      if (lastLocationError.isEmpty) lastLocationError = e.runtimeType.toString();
      if (mounted) {
        setState(() {
          locationWarning = _localize(
            'موقعیت پیدا نشد. GPS را روشن کنید و به فضای باز بروید، یا مکان را دستی روی نقشه انتخاب کنید.',
            'Location not found. Turn on GPS and go outdoors, or pick your place on the map.',
            'لم يتم العثور على الموقع. فعّل GPS أو اختر مكانك على الخريطة.',
          );
        });
      }
    } finally {
      locationLoading = false;
    }
  }

  List<Marker> markers() {
    final items = <Marker>[];

    if (userLocation != null) {
      items.add(
        Marker(
          point: userLocation!,
          width: 65,
          height: 65,
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.blue.withValues(alpha: 0.25),
              border: Border.all(color: Colors.blue, width: 2),
            ),
            child: const Icon(Icons.my_location, color: Colors.blue, size: 35),
          ),
        ),
      );
    }

    if (destinationPoint != null) {
      items.add(
        Marker(
          point: destinationPoint!,
          width: 50,
          height: 50,
          alignment: Alignment.topCenter,
          child: const Icon(Icons.location_on, color: Colors.red, size: 46),
        ),
      );
    }

    return items;
  }

  String get loadingTitle {
    switch (LanguageManager.current) {
      case AppLanguage.persian:
        return 'در حال آماده‌سازی نقشه گردشگری...';
      case AppLanguage.arabic:
        return 'جارٍ إعداد الخريطة السياحية...';
      case AppLanguage.english:
        return 'Preparing Tourism Map...';
      case AppLanguage.german:
        return 'Reisekarte wird vorbereitet...';
      case AppLanguage.spanish:
        return 'Preparando el mapa turístico...';
      case AppLanguage.french:
        return 'Préparation de la carte touristique...';
      case AppLanguage.italian:
        return 'Preparazione della mappa turistica...';
      case AppLanguage.russian:
        return 'Подготовка туристической карты...';
      case AppLanguage.turkish:
        return 'Turizm haritası hazırlanıyor...';
      case AppLanguage.chinese:
        return '正在准备旅游地图...';
    }
  }

  String get loadingSubtitle {
    switch (LanguageManager.current) {
      case AppLanguage.persian:
        return 'لطفاً چند لحظه صبر کنید';
      case AppLanguage.arabic:
        return 'يرجى الانتظار لحظة';
      case AppLanguage.english:
        return 'Please wait a moment';
      case AppLanguage.german:
        return 'Bitte einen Moment warten';
      case AppLanguage.spanish:
        return 'Por favor, espera un momento';
      case AppLanguage.french:
        return 'Veuillez patienter un instant';
      case AppLanguage.italian:
        return 'Attendere un momento, per favore';
      case AppLanguage.russian:
        return 'Пожалуйста, подождите немного';
      case AppLanguage.turkish:
        return 'Lütfen bir an bekleyin';
      case AppLanguage.chinese:
        return '请稍候';
    }
  }

  Widget loadingScreen() {
    return Container(
      color: const Color(0xff071722),
      child: Center(
        child: AnimatedBuilder(
          animation: animationController,
          builder: (context, child) {
            return Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  width: 210,
                  height: 210,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Transform.rotate(
                        angle: rotationAnimation.value,
                        child: Container(
                          width: 190,
                          height: 190,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: const Color(0xffffd36a).withValues(
                                alpha: glowAnimation.value,
                              ),
                              width: 2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xffffd36a).withValues(
                                  alpha: glowAnimation.value * .5,
                                ),
                                blurRadius: 25,
                              ),
                            ],
                          ),
                        ),
                      ),
                      Transform.scale(
                        scale: scaleAnimation.value,
                        child: Container(
                          width: 115,
                          height: 115,
                          padding: const EdgeInsets.all(8),
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                          child: ClipOval(
                            child: Image.asset(
                              'assets/images/logo-new.jpg',
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) =>
                                  const Icon(Icons.map, size: 50, color: Color(0xff071722)),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 30),
                Text(
                  AppText.title(),
                  style: const TextStyle(
                    color: Color(0xffffd36a),
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 15),
                Text(loadingTitle, style: const TextStyle(color: Colors.white, fontSize: 15)),
                const SizedBox(height: 8),
                Text(
                  loadingSubtitle,
                  style: TextStyle(color: Colors.white.withValues(alpha: .7)),
                ),
                const SizedBox(height: 25),
                const SizedBox(
                  width: 180,
                  child: LinearProgressIndicator(
                    minHeight: 4,
                    backgroundColor: Color(0xff183746),
                    valueColor: AlwaysStoppedAnimation(Color(0xffffd36a)),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget mapSearchBox() {
    return Positioned(
      top: 12,
      left: 12,
      right: 12,
      child: Column(
        children: [
          _searchField(
            controller: originController,
            icon: Icons.my_location,
            hint: 'مبدا',
            focusNode: originFocusNode,
            layerLink: originLayerLink,
            isOrigin: true,
          ),
          const SizedBox(height: 8),
          _searchField(
            controller: destinationController,
            icon: Icons.place,
            hint: 'هدف سفر',
            focusNode: destinationFocusNode,
            layerLink: destinationLayerLink,
            isOrigin: false,
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton.icon(
              onPressed: routingInProgress ? null : _startRouting,
              icon: routingInProgress
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: Color(0xff071722),
                      ),
                    )
                  : const Icon(Icons.directions_rounded, size: 24),
              label: Text(
                routingInProgress ? 'در حال جستجو...' : 'مسیریابی',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xffffe39a),
                foregroundColor: const Color(0xff071722),
                elevation: 6,
                shadowColor: const Color(0xffffd36a).withValues(alpha: 0.6),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _searchField({
    required TextEditingController controller,
    required IconData icon,
    required String hint,
    required FocusNode focusNode,
    required LayerLink layerLink,
    required bool isOrigin,
  }) {
    return CompositedTransformTarget(
      link: layerLink,
      child: Material(
        elevation: 8,
        borderRadius: BorderRadius.circular(18),
        child: TextField(
          controller: controller,
          focusNode: focusNode,
          onChanged: (text) => _onSearchTextChanged(text, isOrigin: isOrigin),
          decoration: InputDecoration(
            prefixIcon: isOrigin
                ? IconButton(
                    icon: Icon(icon),
                    tooltip: _localize('استفاده از موقعیت فعلی', 'Use current location', 'استخدام الموقع الحالي'),
                    onPressed: () {
                      setState(() {
                        originController.text = currentLocationLabel;
                      });
                      _removeSuggestionsOverlay();
                      FocusScope.of(context).unfocus();
                    },
                  )
                : Icon(icon),
            suffixIcon: IconButton(
              icon: const Icon(Icons.mic_rounded),
              tooltip: _localize('جستجوی صوتی', 'Voice search', 'البحث الصوتي'),
              onPressed: () => _voiceFill(controller, isOrigin: isOrigin),
            ),
            hintText: hint,
            filled: true,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(18),
              borderSide: BorderSide.none,
            ),
          ),
        ),
      ),
    );
  }

  /// جستجوی صوتی مبدا/هدف: متن گفته‌شده در کادر قرار می‌گیرد و فهرست
  /// پیشنهادها (مثل تایپ کردن) نمایش داده می‌شود. زبان = زبان برنامه.
  Future<void> _voiceFill(
    TextEditingController controller, {
    required bool isOrigin,
  }) async {
    _removeSuggestionsOverlay();
    FocusScope.of(context).unfocus();

    final text = await showVoiceSearchSheet(
      context,
      languageCode: MenuLanguage.current,
    );

    if (!mounted || text == null || text.trim().isEmpty) return;

    setState(() => controller.text = text);
    _onSearchTextChanged(text, isOrigin: isOrigin);
  }

  void _onSearchTextChanged(String text, {required bool isOrigin}) {
    _suggestionsDebounce?.cancel();

    final query = text.trim();

    if (query.length < 2) {
      _removeSuggestionsOverlay();
      return;
    }

    _suggestionsDebounce = Timer(
      const Duration(milliseconds: 450),
      () => _fetchSuggestions(query, isOrigin: isOrigin),
    );
  }

  Future<void> _fetchSuggestions(String query, {required bool isOrigin}) async {
    final referencePoint = userLocation ?? iranCenter;

    List<MapPlace> results = [];

    try {
      results = await MapPlacesService().searchPlaces(
        query: query,
        userLocation: referencePoint,
      );
    } catch (_) {
      results = [];
    }

    if (results.isEmpty) {
      results = LocalGazetteer.search(query)
          .map((p) => MapPlace(
                id: '${p.lat},${p.lng}',
                name: p.fa,
                location: p.point,
                category: PlaceCategory.other,
                source: 'offline',
              ))
          .toList();
    }

    if (!mounted) return;

    final currentText = isOrigin ? originController.text.trim() : destinationController.text.trim();

    if (currentText != query) return;

    _showSuggestionsOverlay(results.take(6).toList(), isOrigin: isOrigin);
  }

  void _showSuggestionsOverlay(List<MapPlace> results, {required bool isOrigin}) {
    _removeSuggestionsOverlay();

    if (results.isEmpty || !mounted) return;

    final layerLink = isOrigin ? originLayerLink : destinationLayerLink;
    final width = MediaQuery.of(context).size.width - 24;

    _suggestionsOverlay = OverlayEntry(
      builder: (context) => Positioned(
        width: width,
        child: CompositedTransformFollower(
          link: layerLink,
          showWhenUnlinked: false,
          offset: const Offset(0, 56),
          child: Material(
            elevation: 8,
            borderRadius: BorderRadius.circular(14),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 240),
              child: ListView.separated(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                itemCount: results.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final place = results[index];

                  return ListTile(
                    dense: true,
                    leading: const Icon(Icons.place_outlined),
                    title: Text(place.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: place.address != null
                        ? Text(place.address!, maxLines: 1, overflow: TextOverflow.ellipsis)
                        : null,
                    onTap: () => _selectSuggestion(place, isOrigin: isOrigin),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );

    Overlay.of(context).insert(_suggestionsOverlay!);
  }

  void _selectSuggestion(MapPlace place, {required bool isOrigin}) {
    if (isOrigin) {
      originController.text = place.name;
      originPoint = place.location;
      _selectedOriginName = place.name;
    } else {
      destinationController.text = place.name;
      _selectedDestinationName = place.name;
      setState(() => destinationPoint = place.location);
    }
    try {
      mapController.move(place.location, 14);
    } catch (_) {}

    _removeSuggestionsOverlay();
    FocusScope.of(context).unfocus();
  }

  void _removeSuggestionsOverlay() {
    _suggestionsOverlay?.remove();
    _suggestionsOverlay = null;
  }

  poi.MapPlaceType _quickTypeFor(String amenityTag) {
    switch (amenityTag) {
      case 'fuel':
        return poi.MapPlaceType.fuel;
      case 'restaurant':
        return poi.MapPlaceType.restaurant;
      case 'atm':
        return poi.MapPlaceType.atm;
      case 'parking':
        return poi.MapPlaceType.parking;
      case 'pharmacy':
        return poi.MapPlaceType.pharmacy;
      case 'taxi':
        return poi.MapPlaceType.taxi;
      case 'toilets':
        return poi.MapPlaceType.restroom;
      case 'hospital':
      default:
        return poi.MapPlaceType.hospital;
    }
  }

  /// نزدیک‌ترین مکان با موتور مشترک نقشه (چند سرور هم‌زمان + کش + تلاش مجدد).
  /// شعاع به‌تدریج بزرگ می‌شود: ۳ ← ۱۰ ← ۳۰ کیلومتر.
  Future<LatLng?> _findNearestAmenity(
    String amenityTag,
    LatLng center,
  ) async {
    final type = _quickTypeFor(amenityTag);
    const distanceCalculator = Distance();
    final lang = LanguageManager.current == AppLanguage.english
        ? 'en'
        : (LanguageManager.current == AppLanguage.arabic ? 'ar' : 'fa');

    for (final radius in const [3000.0, 10000.0, 30000.0]) {
      try {
        final places = await poi.MapPlacesService.instance.searchNearby(
          center: center,
          type: type,
          radiusMeters: radius,
          language: lang,
        );
        if (places.isEmpty) continue;

        LatLng? nearest;
        var best = double.infinity;
        for (final place in places) {
          final d = distanceCalculator(center, place.point);
          if (d < best) {
            best = d;
            nearest = place.point;
          }
        }
        if (nearest != null) return nearest;
      } catch (_) {
        // خطای شبکه: همان شعاع بعدی (و سرورهای دیگر) امتحان می‌شود.
      }
    }
    return null;
  }

  Future<void> _quickService(_QuickServiceTool tool) async {
    setState(() {
      routingInProgress = true;
    });

    final origin = await _resolveOrigin();

    if (!mounted) return;

    if (origin == null) {
      setState(() {
        routingInProgress = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _localize(
              _originIsCurrentLocation
                  ? 'موقعیت شما پیدا نشد. GPS را روشن کنید یا روی نقشه ثبت دستی بزنید.'
                  : 'مبدأ پیدا نشد. لطفاً نام دقیق‌تری وارد کنید.',
              _originIsCurrentLocation
                  ? 'Your location was not found. Turn on GPS or pick it on the map.'
                  : 'Origin not found. Please enter a more exact name.',
              _originIsCurrentLocation
                  ? 'لم يتم العثور على موقعك. فعّل GPS أو اختر الموقع على الخريطة.'
                  : 'لم يتم العثور على نقطة البداية. يرجى إدخال اسم أدق.',
            ),
          ),
        ),
      );
      return;
    }

    final nearest = await _findNearestAmenity(tool.amenityTag, origin);

    if (!mounted) return;

    setState(() {
      routingInProgress = false;
    });

    if (nearest == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _localize(
              '${tool.title} نزدیکی پیدا نشد.',
              'No nearby ${tool.title} found.',
              'لم يتم العثور على ${tool.title} قريب.',
            ),
          ),
        ),
      );
      return;
    }

    await _openDirections(origin, nearest);
  }

  Widget mapServiceButton(_QuickServiceTool tool) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: InkWell(
        onTap: () => _quickService(tool),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 78,
          height: 68,
          decoration: BoxDecoration(
            color: const Color(0xff0b506b),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xffffd36a).withValues(alpha: 0.65)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(tool.icon, color: const Color(0xffffd36a), size: 22),
              const SizedBox(height: 3),
              Text(
                tool.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _mapSideButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: const Color(0xff0b506b),
        shape: const CircleBorder(),
        elevation: 4,
        child: IconButton(
          tooltip: tooltip,
          icon: Icon(icon, color: const Color(0xffffd36a)),
          onPressed: onPressed,
        ),
      ),
    );
  }

  Widget _mapSideControls() {
    return Positioned(
      right: 12,
      bottom: 110,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _mapSideButton(
            icon: Icons.layers_rounded,
            tooltip: _localize('لایه‌های نقشه (عوارض زمین و ...)', 'Map layers (terrain, ...)', 'طبقات الخريطة (التضاريس ...)'),
            onPressed: () => showMapLayerSheet(context),
          ),
          _mapSideButton(
            icon: Icons.straighten_rounded,
            tooltip: _localize('ابزارهای نقشه (خط‌کش، مساحت، ...)', 'Map tools (ruler, area, ...)', 'أدوات الخريطة (المسطرة، المساحة ...)'),
            onPressed: () => showMapToolsSheet(
              context,
              controller: measure,
              onGoTo: (p) => mapController.move(p, 15),
            ),
          ),
          _mapSideButton(
            icon: Icons.add,
            tooltip: _localize('بزرگ‌نمایی', 'Zoom in', 'تكبير'),
            onPressed: () {
              final camera = mapController.camera;
              mapController.move(camera.center, camera.zoom + 1);
            },
          ),
          _mapSideButton(
            icon: Icons.remove,
            tooltip: _localize('کوچک‌نمایی', 'Zoom out', 'تصغير'),
            onPressed: () {
              final camera = mapController.camera;
              mapController.move(camera.center, camera.zoom - 1);
            },
          ),
          _mapSideButton(
            icon: Icons.explore_outlined,
            tooltip: _localize('قطب‌نما (بازگشت به شمال)', 'Compass (reset to north)', 'البوصلة (إعادة للشمال)'),
            onPressed: () {
              mapController.rotate(0);
            },
          ),
          _mapSideButton(
            icon: Icons.my_location,
            tooltip: _localize('موقعیت من', 'My location', 'موقعي الحالي'),
            onPressed: getLocation,
          ),
        ],
      ),
    );
  }

  Widget mapTools() {
    final tools = <_QuickServiceTool>[
      _QuickServiceTool(icon: Icons.local_gas_station_rounded, title: _localize('پمپ بنزین', 'Fuel', 'محطة وقود'), amenityTag: 'fuel'),
      _QuickServiceTool(icon: Icons.restaurant_rounded, title: _localize('رستوران', 'Food', 'مطعم'), amenityTag: 'restaurant'),
      _QuickServiceTool(icon: Icons.atm_rounded, title: _localize('خودپرداز', 'ATM', 'صراف آلي'), amenityTag: 'atm'),
      _QuickServiceTool(icon: Icons.local_parking_rounded, title: _localize('پارکینگ', 'Parking', 'موقف سيارات'), amenityTag: 'parking'),
      _QuickServiceTool(icon: Icons.local_pharmacy_rounded, title: _localize('داروخانه', 'Pharmacy', 'صيدلية'), amenityTag: 'pharmacy'),
      _QuickServiceTool(icon: Icons.local_taxi_rounded, title: _localize('تاکسی', 'Taxi', 'سيارة أجرة'), amenityTag: 'taxi'),
      _QuickServiceTool(icon: Icons.wc_rounded, title: _localize('سرویس', 'Restroom', 'دورة مياه'), amenityTag: 'toilets'),
      _QuickServiceTool(icon: Icons.emergency_rounded, title: _localize('اورژانس', 'Emergency', 'طوارئ'), amenityTag: 'hospital'),
    ];

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      color: const Color(0xff071722),
      child: SizedBox(
        height: 78,
        child: ListView.builder(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          itemCount: tools.length,
          itemBuilder: (context, index) {
            return mapServiceButton(tools[index]);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xff071722),
      appBar: AppBar(
        backgroundColor: const Color(0xff071722),
        foregroundColor: Colors.white,
        centerTitle: true,
        title: Text(AppText.map(), style: const TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            tooltip: _localize('موقعیت من', 'My location', 'موقعي'),
            onPressed: getLocation,
            icon: const Icon(Icons.my_location),
          ),
        ],
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: mapController,
            options: MapOptions(
              initialCenter: iranCenter,
              initialZoom: 5.2,
              minZoom: 3,
              maxZoom: 18,
              onTap: (_, point) {
                if (pickManual) {
                  _setManualLocation(point);
                  return;
                }
                if (measure.active) measure.add(point);
              },
              onLongPress: (_, point) => showCoordinateSheet(context, point),
            ),
            children: [
              const ResilientTileLayer(maxZoom: 18),
              MarkerLayer(markers: markers()),
              MapMeasureLayers(
                controller: measure,
                onPinTap: (pin) => showCoordinateSheet(
                  context,
                  LatLng(pin.lat, pin.lng),
                  pin: pin,
                ),
              ),
            ],
          ),

          mapSearchBox(),

          if (!loading) _mapSideControls(),

          if (locationWarning != null)
            Positioned(
              left: 16,
              right: 16,
              bottom: 90,
              child: Material(
                color: Colors.transparent,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xff071722).withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xffffd36a)),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        locationWarning!,
                        textAlign: TextAlign.center,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontSize: 12, height: 1.5),
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          TextButton(
                            onPressed: getLocation,
                            child: Text(_localize('تلاش دوباره', 'Retry', 'إعادة المحاولة'), style: const TextStyle(fontSize: 12)),
                          ),
                          TextButton(
                            onPressed: () => setState(() {
                              pickManual = true;
                              locationWarning = _localize(
                                'روی نقشه بزنید تا مکان شما ثبت شود.',
                                'Tap the map to set your place.',
                                'اضغط على الخريطة لتحديد مكانك.',
                              );
                            }),
                            child: Text(_localize('انتخاب روی نقشه', 'Pick on map', 'اختيار على الخريطة'), style: const TextStyle(fontSize: 12)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),

          Positioned(
            left: 12,
            right: 72,
            bottom: 104,
            child: MapMeasurePanel(controller: measure),
          ),

          if (loading) Positioned.fill(child: loadingScreen()),

          if (!loading) Positioned(left: 0, right: 0, bottom: 0, child: mapTools()),
        ],
      ),
    );
  }
}
