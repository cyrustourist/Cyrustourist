/// تنظیمات کلاس آنلاین که از پنل می‌آید (کیفیت ۱ تا ۴، سقف تعداد، کلیدها). اپ هیچ عدد ثابتی ندارد.
class LiveTier {
  const LiveTier({
    required this.id,
    required this.name,
    required this.video,
    required this.w,
    required this.h,
    required this.fps,
    required this.kbps,
    required this.scale,
    required this.sendFps,
    required this.recH,
    required this.recKbps,
  });

  final int id;
  final String name;
  final bool video;
  final int w; // ضبط/دوربین
  final int h;
  final int fps;
  final int kbps; // ارسال برای دانش‌آموز
  final double scale;
  final int sendFps;
  final int recH; // ذخیرهٔ فشرده روی گوشی استاد
  final int recKbps;

  static int _i(Object? v, int d) => v is num ? v.round() : (int.tryParse('${v ?? ''}') ?? d);
  static double _d(Object? v, double d) => v is num ? v.toDouble() : (double.tryParse('${v ?? ''}') ?? d);

  factory LiveTier.fromJson(Map j) => LiveTier(
        id: _i(j['id'], 1),
        name: '${j['name'] ?? ''}',
        video: j['video'] != false && j['video'] != 0,
        w: _i(j['w'], 640),
        h: _i(j['h'], 480),
        fps: _i(j['fps'], 20),
        kbps: _i(j['kbps'], 150),
        scale: _d(j['scale'], 2),
        sendFps: _i(j['send_fps'], 15),
        recH: _i(j['rec_h'], 480),
        recKbps: _i(j['rec_kbps'], 550),
      );

  static const List<LiveTier> defaults = [
    LiveTier(id: 1, name: 'فقط صدا + اسلاید', video: false, w: 0, h: 0, fps: 0, kbps: 0, scale: 1, sendFps: 0, recH: 0, recKbps: 0),
    LiveTier(id: 2, name: 'کم‌حجم (۲۴۰p)', video: true, w: 640, h: 480, fps: 20, kbps: 150, scale: 2, sendFps: 15, recH: 480, recKbps: 550),
    LiveTier(id: 3, name: 'متوسط (۳۶۰p)', video: true, w: 640, h: 480, fps: 24, kbps: 300, scale: 1.33, sendFps: 20, recH: 480, recKbps: 650),
    LiveTier(id: 4, name: 'بالا (۴۸۰p)', video: true, w: 1280, h: 720, fps: 24, kbps: 550, scale: 1.5, sendFps: 24, recH: 480, recKbps: 800),
  ];
}

class LiveConfig {
  const LiveConfig({
    required this.enabled,
    required this.message,
    required this.maxViewers,
    required this.guestMode,
    required this.tiers,
    required this.defaultTier,
    required this.roster,
    required this.rosterSide,
    required this.chatDefault,
    required this.transport,
    required this.relayUrl,
    required this.slideMax,
    this.recAudioKbps = 40,
    this.chatLines = 6,
    this.chatFadeSec = 12,
    this.msgPanel = true,
    this.coinCost = 0,
    this.balance = 0,
  });

  final bool enabled;
  final String message;
  final int maxViewers;
  final String guestMode; // off | approval
  final List<LiveTier> tiers;
  final int defaultTier;
  final bool roster;
  final String rosterSide; // right | left
  final String chatDefault; // closed | approval | open
  final String transport; // p2p | relay (آینده)
  final String relayUrl;
  final int slideMax;
  final int recAudioKbps; // کیفیت صدای فیلم ذخیره‌شده (kbps)
  final int chatLines; // حداکثر پیام هم‌زمان روی تصویر
  final int chatFadeSec; // مدت ماندن هر پیام روی تصویر
  final bool msgPanel; // باز شدن خودکار جدول پیام‌ها وقتی استاد پیام می‌دهد
  final int coinCost; // هزینهٔ این لایو برای این گروه (۰ = رایگان)
  final int balance; // موجودی سکهٔ این کاربر (فقط وقتی با groupId پرسیده شود)

  bool get unlimited => maxViewers <= 0;
  String get maxViewersLabel => unlimited ? 'نامحدود' : '$maxViewers';

  bool get guestAllowed => guestMode == 'approval';

  LiveTier tier(int id) {
    for (final t in tiers) {
      if (t.id == id) return t;
    }
    return tiers.isNotEmpty ? tiers.last : LiveTier.defaults[1];
  }

  static const LiveConfig fallback = LiveConfig(
    enabled: true,
    message: '',
    maxViewers: 10,
    guestMode: 'off',
    tiers: LiveTier.defaults,
    defaultTier: 2,
    roster: true,
    rosterSide: 'right',
    chatDefault: 'closed',
    transport: 'p2p',
    relayUrl: '',
    slideMax: 40,
  );

  factory LiveConfig.fromJson(Object? raw) {
    if (raw is! Map) return fallback;
    final tiers = <LiveTier>[];
    final l = raw['tiers'];
    if (l is List) {
      for (final e in l) {
        if (e is Map) tiers.add(LiveTier.fromJson(e));
      }
    }
    return LiveConfig(
      enabled: raw['enabled'] != false,
      message: '${raw['message'] ?? ''}',
      maxViewers: LiveTier._i(raw['max_viewers'], 10),
      guestMode: '${raw['guest_mode']}' == 'approval' ? 'approval' : 'off',
      tiers: tiers.isEmpty ? LiveTier.defaults : tiers,
      defaultTier: LiveTier._i(raw['default_tier'], 2),
      roster: raw['roster'] != false,
      rosterSide: '${raw['roster_side']}' == 'left' ? 'left' : 'right',
      chatDefault: '${raw['chat_default']}',
      transport: '${raw['transport']}' == 'relay' ? 'relay' : 'p2p',
      relayUrl: '${raw['relay_url'] ?? ''}',
      slideMax: LiveTier._i(raw['slide_max'], 40),
      recAudioKbps: LiveTier._i(raw['rec_audio_kbps'], 40).clamp(16, 128).toInt(),
      chatLines: LiveTier._i(raw['chat_lines'], 6).clamp(3, 12).toInt(),
      chatFadeSec: LiveTier._i(raw['chat_fade'], 12).clamp(4, 120).toInt(),
      msgPanel: raw['msg_panel'] != false && raw['msg_panel'] != 0,
      coinCost: LiveTier._i(raw['coin_cost'], 0),
      balance: LiveTier._i(raw['balance'], 0),
    );
  }
}
