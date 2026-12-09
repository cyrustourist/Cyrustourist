import 'tv_discovery_service.dart';

/// پروفایل هر برند تلویزیون: نام‌هایی که روی شبکه/وای‌فای دایرکت اعلام می‌کند، پورت‌های کنترل
/// و باند وای‌فای. (فرکانس وای‌فای همهٔ برندها ۲٫۴ و ۵ گیگاهرتز است؛ آنچه برند را از هم جدا می‌کند
/// نام، پورت و پروتکل است و برنامه با همین‌ها جستجو و وصل می‌شود.)
class TvBrand {
  const TvBrand({
    required this.id,
    required this.fa,
    required this.en,
    required this.keywords,
    required this.protocol,
    required this.ports,
    required this.bandsFa,
    required this.bandsEn,
    this.miracastNames = const [],
  });

  final String id;
  final String fa;
  final String en;

  /// کلیدواژه‌هایی که در نام دستگاه / هدر SSDP / نام میرکست می‌آیند (حروف کوچک).
  final List<String> keywords;

  /// lg | samsung | sony | android | generic
  final String protocol;

  /// پورت‌های کنترل که برنامه روی شبکه امتحان می‌کند.
  final List<int> ports;
  final String bandsFa;
  final String bandsEn;

  /// الگوی نام در Wi‑Fi Direct / میرکست (برای راهنمای انتخاب در صفحهٔ Cast گوشی).
  final List<String> miracastNames;

  bool matches(String text) {
    final t = text.toLowerCase();
    for (final k in keywords) {
      if (k.length <= 3) {
        if (RegExp('(?<![a-z0-9])${RegExp.escape(k)}(?![a-z0-9])').hasMatch(t)) return true;
      } else if (t.contains(k)) {
        return true;
      }
    }
    return false;
  }
}

class TvBrands {
  TvBrands._();

  static const TvBrand samsung = TvBrand(
    id: 'samsung',
    fa: 'سامسونگ',
    en: 'Samsung',
    keywords: ['samsung', 'tizen', 'سامسونگ', '[tv] samsung', 'smart view'],
    protocol: 'samsung',
    ports: [8001, 8002, 55000, 9197],
    bandsFa: '۲٫۴ و ۵ گیگاهرتز · پورت‌های 8001/8002',
    bandsEn: '2.4 & 5 GHz · ports 8001/8002',
    miracastNames: ['[TV] Samsung', 'Samsung', '[Samsung]'],
  );

  static const TvBrand lg = TvBrand(
    id: 'lg',
    fa: 'ال‌جی',
    en: 'LG',
    keywords: ['lg', 'webos', 'lge', 'ال جی', 'الجی', 'ال‌جی', 'lg smart tv'],
    protocol: 'lg',
    ports: [3000, 3001],
    bandsFa: '۲٫۴ و ۵ گیگاهرتز (ال‌جی ۵ گیگاهرتز را توصیه می‌کند) · پورت‌های 3000/3001',
    bandsEn: '2.4 & 5 GHz (LG recommends 5 GHz) · ports 3000/3001',
    miracastNames: ['LG Smart TV', '[LG] webOS TV', '[LG]'],
  );

  static const TvBrand sony = TvBrand(
    id: 'sony',
    fa: 'سونی',
    en: 'Sony',
    keywords: ['sony', 'bravia', 'kdl-', 'kd-', 'xr-', 'سونی'],
    protocol: 'sony',
    ports: [80, 50002],
    bandsFa: '۲٫۴ و ۵ گیگاهرتز · پورت 80 (Bravia) · نیاز به کد PIN روی تلویزیون',
    bandsEn: '2.4 & 5 GHz · port 80 (Bravia) · PIN shown on the TV',
    miracastNames: ['BRAVIA', 'Sony', 'KD-'],
  );

  static const TvBrand snowa = TvBrand(
    id: 'snowa',
    fa: 'اسنوا',
    en: 'Snowa',
    keywords: ['snowa', 'اسنوا'],
    protocol: 'android',
    ports: [8009, 6466, 6467],
    bandsFa: 'معمولاً ۲٫۴ گیگاهرتز (بعضی مدل‌ها ۵ هم دارند) · اندروید تی‌وی / میرکست',
    bandsEn: 'Usually 2.4 GHz (some models also 5) · Android TV / Miracast',
    miracastNames: ['Snowa', 'SNOWA', 'Android TV'],
  );

  static const TvBrand daewoo = TvBrand(
    id: 'daewoo',
    fa: 'دوو',
    en: 'Daewoo',
    keywords: ['daewoo', 'دوو', 'dw-', 'dwl'],
    protocol: 'android',
    ports: [8009, 6466, 6467],
    bandsFa: 'معمولاً ۲٫۴ گیگاهرتز (بعضی مدل‌ها ۵ هم دارند) · اندروید تی‌وی / میرکست',
    bandsEn: 'Usually 2.4 GHz (some models also 5) · Android TV / Miracast',
    miracastNames: ['Daewoo', 'DAEWOO', 'SMART TV_', 'Android TV'],
  );

  static const TvBrand xvision = TvBrand(
    id: 'xvision',
    fa: 'ایکس‌ویژن',
    en: 'X.Vision',
    keywords: ['x.vision', 'xvision', 'x-vision', 'ایکس ویژن', 'ایکس‌ویژن'],
    protocol: 'android',
    ports: [8009, 6466, 6467],
    bandsFa: 'معمولاً ۲٫۴ گیگاهرتز · اندروید تی‌وی / میرکست',
    bandsEn: 'Usually 2.4 GHz · Android TV / Miracast',
    miracastNames: ['X.Vision', 'XVision', 'Android TV'],
  );

  static const TvBrand hisense = TvBrand(
    id: 'hisense',
    fa: 'هایسنس',
    en: 'Hisense',
    keywords: ['hisense', 'vidaa', 'هایسنس'],
    protocol: 'android',
    ports: [8009, 6466, 36669],
    bandsFa: '۲٫۴ و ۵ گیگاهرتز',
    bandsEn: '2.4 & 5 GHz',
    miracastNames: ['Hisense', 'VIDAA'],
  );

  static const TvBrand tcl = TvBrand(
    id: 'tcl',
    fa: 'تی‌سی‌ال',
    en: 'TCL',
    keywords: ['tcl', 'تی سی ال'],
    protocol: 'android',
    ports: [8009, 6466, 8060],
    bandsFa: '۲٫۴ و ۵ گیگاهرتز',
    bandsEn: '2.4 & 5 GHz',
    miracastNames: ['TCL'],
  );

  static const TvBrand philips = TvBrand(
    id: 'philips',
    fa: 'فیلیپس',
    en: 'Philips',
    keywords: ['philips', 'فیلیپس'],
    protocol: 'android',
    ports: [8009, 6466, 1925, 1926],
    bandsFa: '۲٫۴ و ۵ گیگاهرتز',
    bandsEn: '2.4 & 5 GHz',
    miracastNames: ['Philips'],
  );

  static const TvBrand panasonic = TvBrand(
    id: 'panasonic',
    fa: 'پاناسونیک',
    en: 'Panasonic',
    keywords: ['panasonic', 'viera', 'پاناسونیک'],
    protocol: 'generic',
    ports: [55000, 55001],
    bandsFa: '۲٫۴ و ۵ گیگاهرتز',
    bandsEn: '2.4 & 5 GHz',
    miracastNames: ['Panasonic', 'VIERA'],
  );

  static const TvBrand xiaomi = TvBrand(
    id: 'xiaomi',
    fa: 'شیائومی',
    en: 'Xiaomi',
    keywords: ['xiaomi', 'mi tv', 'mitv', 'شیائومی'],
    protocol: 'android',
    ports: [8009, 6466, 6467],
    bandsFa: '۲٫۴ و ۵ گیگاهرتز',
    bandsEn: '2.4 & 5 GHz',
    miracastNames: ['Mi TV', 'Xiaomi'],
  );

  static const TvBrand other = TvBrand(
    id: 'other',
    fa: 'سایر برندها',
    en: 'Other brands',
    keywords: [],
    protocol: 'generic',
    ports: [8009, 6466, 6467, 8060, 55000, 9197],
    bandsFa: 'همهٔ باندها · امتحان همهٔ پورت‌ها',
    bandsEn: 'All bands · every port is probed',
  );

  /// ترتیب نمایش چیپ‌ها.
  static const List<TvBrand> all = [samsung, lg, sony, snowa, daewoo, xvision, hisense, tcl, philips, panasonic, xiaomi, other];

  static TvBrand? byId(String id) {
    for (final b in all) {
      if (b.id == id) return b;
    }
    return null;
  }

  /// برند یک دستگاه پیداشده (از نام، هدر سرور و نوع پروتکل).
  static TvBrand detect(FoundTv t) {
    final text = '${t.name} ${t.server ?? ''}';
    for (final b in all) {
      if (b.keywords.isNotEmpty && b.matches(text)) return b;
    }
    switch (t.kind) {
      case 'lg':
        return lg;
      case 'samsung':
        return samsung;
    }
    if (t.ports.any((p) => p == 3000 || p == 3001)) return lg;
    if (t.ports.any((p) => p == 8001 || p == 8002)) return samsung;
    return other;
  }

  /// آیا دستگاه برای برند انتخاب‌شده نمایش داده شود؟
  static bool belongs(FoundTv t, TvBrand b) {
    final d = detect(t);
    if (b.id == 'other') return d.id == 'other';
    return d.id == b.id;
  }
}
