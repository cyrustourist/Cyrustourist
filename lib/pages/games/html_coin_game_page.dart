import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/language/menu_translations.dart';
import '../../group_games/gg_lobby_page.dart';
import '../../group_games/gg_net.dart';
import '../../group_games/gg_types.dart';
import 'game_api.dart';
import 'game_economy.dart';
import 'game_shop_sheet.dart';
import 'game_texts.dart';
import 'ludo_layouts.dart';
import 'ludo_prefs.dart';
import 'game_wheel.dart';
import '../../services/tv_cast_server.dart';
import '../trade/cyr_wallet_page.dart';
import '../groups/group_ui.dart' show gPanel, gGold;
import 'tv_simple_sheet.dart' show TvSimpleSheet;
import 'pool_link.dart';
import 'pool_online_page.dart';

/// صفحهٔ مشترک بازی‌های HTML که با کیف سکهٔ برنامه کار می‌کنند (سودوکو، گنج معبد).
/// پل جاوااسکریپت: کانال «Eco» با پیام‌های bal / spend / add / vib / exit
/// جایزه‌ها به کیف سکهٔ برنامه (WheelStore) اضافه و خرج‌ها از همان (GameEconomy) کم می‌شود.
class HtmlCoinGamePage extends StatefulWidget {
  const HtmlCoinGamePage({
    super.key,
    required this.asset,
    required this.titleFa,
    required this.titleEn,
    required this.prefKey,
    this.startJs,
    this.bg = const Color(0xFF101826),
    this.barColor = const Color(0xFF1B2A4A),
    this.dailyCap = 400,
    this.net,
    this.cfg,
    this.me = 0,
    this.online,
  });

  /// مسیر فایل HTML، مثلاً assets/games/sudoku.html
  final String asset;
  final String titleFa;
  final String titleEn;

  /// پیشوند کلیدهای ذخیره‌ی سقف روزانه (برای هر بازی جدا)
  final String prefKey;

  /// کد اجرایی بعد از بارگذاری صفحه (مثلاً حالت موتور).
  final String? startJs;
  final Color bg;
  final Color barColor;

  /// سقف سکهٔ روزانه‌ای که این بازی می‌تواند بدهد
  final int dailyCap;

  /// فقط برای بازی چندنفره با گوشی‌های اطراف (بیلیارد): ارتباط، تنظیمات اتاق و شماره‌ی بازیکن این گوشی
  final GgNet? net;
  final GgConfig? cfg;
  final int me;

  /// بیلیارد آنلاین (یک‌به‌یک): کانال مستقیم گوشی‌به‌گوشی که صفحهٔ جفت‌یابی ساخته است
  final PoolLink? online;

  @override
  State<HtmlCoinGamePage> createState() => _HtmlCoinGamePageState();
}

class _HtmlCoinGamePageState extends State<HtmlCoinGamePage> with WidgetsBindingObserver {
  late final WebViewController _c;
  int _reloads = 0;

  /// صفحهٔ «در حال آماده‌سازی» با تایمر بزرگ (مسابقه/موتور): تا اولین فریم بازی و هنگام ساختن مسیر مسابقه دیده می‌شود.
  bool _loading = false;
  int _loadSec = 0;
  Timer? _loadT;
  Timer? _loadShowT;

  void _tickLoad() {
    _loadT?.cancel();
    _loadSec = 0;
    _loadT = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_loadSec >= 25) {
        t.cancel();
        setState(() => _loading = false);
        return;
      }
      setState(() => _loadSec++);
    });
  }

  void _setLoading(bool on, {bool delayed = false}) {
    _loadShowT?.cancel();
    if (!on) {
      _loadT?.cancel();
      if (_loading && mounted) setState(() => _loading = false);
      return;
    }
    void show() {
      if (!mounted) return;
      setState(() => _loading = true);
      _tickLoad();
    }

    if (delayed) {
      _loadShowT = Timer(const Duration(milliseconds: 400), show);
    } else {
      show();
    }
  }

  Widget _loadView() {
    const gold = Color(0xFFD4AF37);
    return Positioned.fill(
      child: AbsorbPointer(
        child: Container(
          color: widget.bg,
          alignment: Alignment.center,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(width: 56, height: 56, child: CircularProgressIndicator(strokeWidth: 5, color: gold)),
              const SizedBox(height: 12),
              Text(
                GameT.fa ? 'در حال آماده‌سازی بازی…' : 'Getting the game ready…',
                style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800, decoration: TextDecoration.none),
              ),
              Text(
                '$_loadSec',
                style: const TextStyle(color: gold, fontSize: 56, fontWeight: FontWeight.w900, height: 1.1, decoration: TextDecoration.none),
              ),
              Text(
                GameT.fa ? 'ثانیه' : 'sec',
                style: const TextStyle(color: Colors.white70, fontSize: 13, decoration: TextDecoration.none),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// اندروید می‌گوید حافظه کم است: کیفیت بازی پایین می‌آید و حافظهٔ میز دوباره ساخته می‌شود، تا برنامه بسته نشود.
  @override
  void didHaveMemoryPressure() {
    if (widget.asset.endsWith('/pool.html')) {
      _c.runJavaScript('window.__lowMem&&window.__lowMem()');
    }
  }

  /// بازگشت از پس‌زمینه: صفحه روشن می‌ماند و ارتباط بازی چندنفره فوری تازه می‌شود (تا «قطع‌شده» حساب نشود).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _keepAwake(true);
      widget.net?.kick();
      if (widget.asset.endsWith('/penalty.html')) {
        _c.runJavaScript("try{if(AC&&sound)AC.resume()}catch(e){}");
      }
    } else if (widget.asset.endsWith('/penalty.html')) {
      // رفتن به پس‌زمینه: صدای ورزشگاه متوقف می‌شود
      _c.runJavaScript('try{AC&&AC.suspend()}catch(e){}');
    } else if (widget.asset.endsWith('/traffic.html')) {
      // رفتن به پس‌زمینه: مسابقه خودکار متوقف می‌شود
      _c.runJavaScript('window.__bg&&window.__bg()');
    }
  }

  /// بیلیارد تمام‌صفحه اجرا می‌شود (بدون نوار عنوان و نوارهای سیستم) تا میز بزرگ‌تر دیده شود.
  bool get _full => widget.asset.endsWith('/pool.html') || widget.asset.endsWith('/penalty.html') || widget.asset.endsWith('/bowling.html') || widget.asset.endsWith('/archery.html') || widget.asset.endsWith('/darts.html') || widget.asset.endsWith('/traffic.html') || widget.asset.endsWith('/little_world.html') || widget.asset.endsWith('/ludo_boards.html') || widget.asset.endsWith('/shooter.html');

  bool get _isPool => widget.asset.endsWith('/pool.html');

  static const MethodChannel _screenCh = MethodChannel('cyrus/livecall');

  /// صفحه روشن می‌ماند تا گوشی مهمان در نوبت حریف قفل نشود و از بازی دونفره بیرون نیفتد.
  void _keepAwake(bool on) {
    if (!_isPool && !widget.asset.endsWith('/darts.html') && !widget.asset.endsWith('/penalty.html') && !widget.asset.endsWith('/shooter.html')) return;
    try {
      _screenCh.invokeMethod<dynamic>('screen', <String, dynamic>{'on': on});
    } catch (_) {}
  }

  /// بازی‌هایی که دکمهٔ بازگشت خودشان دارند: بازگشت سیستم به منوی داخل بازی می‌رود.
  bool get _inBack => widget.asset.endsWith('/traffic.html') || widget.asset.endsWith('/little_world.html');

  /// جهت صفحه از داخل بازی: ۰ = خودکار، ۱ = عمودی، ۲ = افقی
  void _orient(int mode) {
    if (!_full) return;
    SystemChrome.setPreferredOrientations(switch (mode) {
      1 => <DeviceOrientation>[DeviceOrientation.portraitUp],
      2 => <DeviceOrientation>[DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight],
      _ => <DeviceOrientation>[],
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.asset.endsWith('/traffic.html')) {
      _loading = true;
      _tickLoad();
    }
    if (_full) SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _keepAwake(true);
    GameEconomy.load();
    _c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(widget.bg)
      ..addJavaScriptChannel('Eco', onMessageReceived: (m) => _fromWeb(m.message))
      ..addJavaScriptChannel('NetCh', onMessageReceived: (m) => _fromNet(m.message))
      ..addJavaScriptChannel('TvF', onMessageReceived: (m) => _tvFrame(m.message))
      ..setNavigationDelegate(NavigationDelegate(onWebResourceError: (e) {
        // خرابی/ازبین‌رفتن صفحهٔ اصلی (مثلاً کمبود حافظه): به‌جای صفحهٔ سفید، حداکثر دو بار دوباره بارگذاری می‌شود
        if (e.isForMainFrame != true || !mounted || _reloads >= 2) return;
        _reloads++;
        _netStarted = false;
        _c.loadFlutterAsset(widget.asset);
      }, onPageFinished: (_) {
        if (!mounted) return; // صفحهٔ خالیِ هنگام خروج
        // باید پیش از شروع بازی نزدیک اجرا شود
        final js = widget.startJs;
        if (js != null) _c.runJavaScript(js);
        _psInject();
        _startNet();
        // زبان برنامه را به بازی‌های سه‌بعدی می‌دهد
        _c.runJavaScript("window.__setLang&&window.__setLang('${_lang()}')");
      }))
      ..loadFlutterAsset(widget.asset);
  }

  /// تنظیمات مسابقه (مدل/رنگ/جای کیلومتر، رنگ ماشین و ...) علاوه بر localStorage وب‌ویو
  /// در SharedPreferences هم نگه‌داری می‌شود تا با بسته‌شدن برنامه از بین نرود.
  Future<void> _psInject() async {
    if (!widget.asset.endsWith('/traffic.html')) return;
    try {
      final p = await SharedPreferences.getInstance();
      final m = <String, String>{};
      for (final k in const ['cx_rc2', 'cx_mt1']) {
        final v = p.getString('traffic_ps_$k');
        if (v != null && v.isNotEmpty) m[k] = v;
      }
      if (m.isEmpty || !mounted) return;
      await _c.runJavaScript('window.__psLoad&&window.__psLoad(${jsonEncode(m)})');
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _loadT?.cancel();
    _loadShowT?.cancel();
    _rumT?.cancel();
    _sysCh.invokeMethod('vibStop').catchError((_) {});
    _keepAwake(false);
    if (_full) {
      // برگرداندن برنامه به حالت عادی
      SystemChrome.setPreferredOrientations(<DeviceOrientation>[]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    widget.net?.close();
    widget.online?.close();
    TvCastServer.instance.stop();
    _presStop();
    // وب‌ویو پس از بسته‌شدن صفحه زنده می‌ماند؛ با بارگذاری صفحهٔ خالی همهٔ صداها قطع می‌شود
    _c.loadRequest(Uri.parse('about:blank'));
    super.dispose();
  }

  String _lang() {
    if (!_inBack) return GameT.fa ? 'fa' : 'en';
    final c = MenuLanguage.current;
    return c.isEmpty ? (GameT.fa ? 'fa' : 'en') : c;
  }

  /// لرزش لحظه‌ای. n = نوع رویداد (۱ ریز، ۲ متوسط، ۳ ضربهٔ سنگین، ۴ تصادف/واژگونی)
  /// k = شدت انتخابی کاربر در تنظیمات بازی: ۱ کم، ۲ میانه، ۳ زیاد
  static const MethodChannel _sysCh = MethodChannel('cyrus/system');

  /// لرزش مستقیم موتور گوشی (بدون وابستگی به تنظیم «لمس/Haptic» سیستم)
  Future<bool> _nativeVib(List<int> t, List<int> a, [int rep = -1]) async {
    try {
      return (await _sysCh.invokeMethod<bool>('vib', {'t': t, 'a': a, 'r': rep})) == true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _vibe(int n, [int k = 2]) async {
    if (k <= 1 && n <= 1) return; // در شدت کم، لرزش‌های بسیار ریز حذف می‌شوند
    final dm = k <= 1 ? 0.6 : (k == 2 ? 1.0 : 1.5);
    final am = k <= 1 ? 0.55 : (k == 2 ? 0.8 : 1.0);
    int d(int v) => (v * dm).round().clamp(5, 600).toInt();
    int a(int v) => (v * am).round().clamp(20, 255).toInt();
    final List<int> t;
    final List<int> amp;
    switch (n) {
      case 1:
        t = [0, d(20)];
        amp = [0, a(110)];
        break;
      case 2:
        t = [0, d(40)];
        amp = [0, a(190)];
        break;
      case 3:
        t = [0, d(90), 40, d(60)];
        amp = [0, a(255), 0, a(255)];
        break;
      default:
        t = [0, d(120), 50, d(120), 50, d(260)];
        amp = [0, a(255), 0, a(255), 0, a(255)];
    }
    if (await _nativeVib(t, amp)) return;
    // پشتیبان: لرزش‌های Flutter
    final lv = (n + (k - 2)).clamp(1, 4).toInt();
    switch (lv) {
      case 2:
        await HapticFeedback.mediumImpact();
        break;
      case 3:
        await HapticFeedback.heavyImpact();
        await Future<void>.delayed(const Duration(milliseconds: 90));
        await HapticFeedback.heavyImpact();
        break;
      case 4:
        for (var i = 0; i < 6; i++) {
          await HapticFeedback.heavyImpact();
          await Future<void>.delayed(const Duration(milliseconds: 110));
        }
        break;
      default:
        await HapticFeedback.lightImpact();
    }
  }

  Timer? _rumT;
  int _rumMode = 0;

  /// لرزش پیوسته: mode ۰ = قطع، ۱ = کنار جاده، ۲ = نیترو؛ k = شدت ۱ تا ۳
  void _rumble(int mode, int k) {
    if (mode == _rumMode && (mode == 0 || _rumT != null)) return;
    _rumT?.cancel();
    _rumT = null;
    _rumMode = mode;
    if (mode <= 0) {
      _sysCh.invokeMethod('vibStop').catchError((_) {});
      return;
    }
    final km = k <= 1 ? 0.55 : (k == 2 ? 0.8 : 1.0);
    final on = mode == 2 ? 45 : 28;
    final off = mode == 2 ? 22 : 70;
    final ampl = ((mode == 2 ? 170 : 90) * km).round().clamp(25, 255).toInt();
    _nativeVib([0, on, off], [0, ampl, 0], 0).then((ok) {
      if (ok || !mounted || _rumMode != mode) return;
      _rumFallback(mode, k);
    });
  }

  void _rumFallback(int mode, int k) {
    final lv = (mode + k - 1).clamp(1, 4).toInt();
    final ms = lv == 1 ? 150 : (lv == 2 ? 110 : (lv == 3 ? 80 : 62));
    _rumT = Timer.periodic(Duration(milliseconds: ms), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (lv == 1) {
        HapticFeedback.selectionClick();
      } else if (lv == 2) {
        HapticFeedback.lightImpact();
      } else if (lv == 3) {
        HapticFeedback.mediumImpact();
      } else {
        HapticFeedback.heavyImpact();
      }
    });
  }

  bool _netStarted = false;
  bool _over = false; // بازی آنلاین تمام شده؛ خروج بدون پرسش
  bool _reported = false;
  bool _leaving = false;

  int _idxOfSeat(int seat) {
    final s = widget.net?.seats[seat];
    final c = widget.cfg;
    if (s == null || c == null) return -1;
    return c.players.indexWhere((p) => p.uid.isNotEmpty && p.uid == s['uid']);
  }

  void _startOnline() {
    final ol = widget.online;
    if (ol == null || _netStarted) return;
    _netStarted = true;
    var seed = 7;
    for (final u in ol.roomId.codeUnits) {
      seed = (seed * 31 + u) & 0x7fffffff;
    }
    final cfgJs = jsonEncode(<String, dynamic>{'me': ol.me, 'seed': seed, 'names': ol.names, 'gm': ol.sn ? 'sn' : '8', 'ol': 1});
    _c.runJavaScript('window.__netStart($cfgJs)');
    ol.attach(
      (m) => _c.runJavaScript('window.__net(${jsonEncode(m)})'),
      () {
        if (mounted) _c.runJavaScript('window.__netConn(${1 - ol.me},false)');
      },
    );
  }

  /// انتخاب عکس پروفایل بازی از گالری؛ زوم و جابه‌جایی داخل خود بازی انجام می‌شود.
  Future<void> _pickPhoto() async {
    try {
      final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 640, maxHeight: 640, imageQuality: 85);
      if (x == null || !mounted) return;
      final bytes = await x.readAsBytes();
      if (!mounted) return;
      _c.runJavaScript("window.__photo&&window.__photo('data:image/jpeg;base64,${base64Encode(bytes)}')");
    } catch (_) {}
  }

  Future<void> _reportOnline(String res) async {
    final ol = widget.online;
    if (ol == null || _reported) return;
    _reported = true;
    for (var i = 0; i < 4; i++) {
      final j = await GameApi.post('/api/game/p2p_result', <String, dynamic>{'room_id': ol.roomId, 'result': res});
      if (j != null && (j['settled'] == true || j['success'] != true)) return;
      await Future<void>.delayed(const Duration(milliseconds: 2500));
    }
  }

  Future<void> _confirmLeave() async {
    final fa = GameT.fa;
    final online = widget.online != null && !_over;
    final twoPhones = widget.net != null;
    final title = online
        ? (fa ? 'برون رفت از بازی آنلاین؟' : 'Leave the online game?')
        : (fa ? 'برون رفت از بازی؟' : 'Leave the game?');
    final msg = online
        ? (fa ? 'با برون رفت، بازی را باخته‌اید.' : 'If you leave, you lose the game.')
        : twoPhones && (widget.cfg?.players.length ?? 2) > 2
            ? (fa ? 'از بازی گروهی برون می‌روید. اگر میزبان باشید، بازی برای همه بسته می‌شود.' : 'You leave the group game. If you are the host, it ends for everyone.')
        : twoPhones
            ? (fa ? 'با برون رفت شما بازی دو نفره برای حریف هم بسته می‌شود.' : 'Leaving ends the match for your opponent too.')
            : (fa ? 'بازی جاری از بین می‌رود.' : 'The current game will be lost.');
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Directionality(
        textDirection: fa ? TextDirection.rtl : TextDirection.ltr,
        child: AlertDialog(
          title: Text(title),
          content: Text(msg, style: const TextStyle(color: Color(0xffc62828), fontWeight: FontWeight.w800)),
          actionsAlignment: MainAxisAlignment.spaceBetween,
          actions: [
            // بازگشت = سبز، خروج = قرمز
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xff17a673), foregroundColor: Colors.white),
              child: Text(fa ? 'بازگشت به بازی' : 'Back to game'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xffd32f2f), foregroundColor: Colors.white),
              child: Text(fa ? 'برون رفت' : 'Exit'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && mounted) {
      final ol = widget.online;
      if (ol != null && !_over) {
        _over = true; // dispose برای این حالت تسلیم می‌فرستد
        _reported = true;
        GameApi.post('/api/game/resign', <String, dynamic>{'room_id': ol.roomId});
      }
      _leaving = true;
      Navigator.of(context).pop();
    }
  }

  void _startNet() {
    if (widget.online != null) {
      _startOnline();
      return;
    }
    final nt = widget.net, cf = widget.cfg;
    if (nt == null || cf == null || _netStarted) return;
    _netStarted = true;
    nt.onGame = (seat, m) => _c.runJavaScript('window.__net(${jsonEncode(m)})');
    nt.onConn = (seat, connected) {
      final i = _idxOfSeat(seat);
      if (i >= 0 && nt.isHost) _c.runJavaScript('window.__netConn($i,${connected ? 'true' : 'false'})');
    };
    // ضعف یا بازگشت موقت ارتباط: فقط پیام نمایش داده می‌شود، کسی از بازی بیرون نمی‌رود
    nt.onLink = (seat, ok) {
      final i = _idxOfSeat(seat);
      if (i >= 0) _c.runJavaScript('window.__netLink&&window.__netLink($i,${ok ? 'true' : 'false'})');
    };
    nt.onClosed = (r) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(r)));
      _leaving = true;
      Navigator.of(context).pop();
    };
    var seed = 7;
    for (final p in cf.players) {
      for (final u in (p.name + p.uid).codeUnits) {
        seed = (seed * 31 + u) & 0x7fffffff;
      }
    }
    final cfgJs = jsonEncode(<String, dynamic>{'me': widget.me, 'seed': seed, 'names': cf.players.map((p) => p.name).toList()});
    _c.runJavaScript('window.__netStart($cfgJs)');
  }

  /// «دستهٔ تلویزیون»: لیست اتصال همان بازتاب ساده باز می‌شود؛ بعد از وصل‌شدن، به‌جای کل صفحهٔ گوشی
  /// فقط تصویر خود بازی (بدون دسته) به تلویزیون می‌رود و گوشی دسته می‌شود.
  static const MethodChannel _presCh = MethodChannel('cyrus/pres');
  bool _presOn = false;

  Future<void> _presStop() async {
    if (!_presOn) return;
    _presOn = false;
    try {
      await _presCh.invokeMethod<dynamic>('stop');
    } catch (_) {}
  }

  Future<void> _tvPad() async {
    if (!mounted) return;
    // ۱) آینه‌ای که گوشی خودش وصل کرده: اگر اندروید تلویزیون را «صفحهٔ دوم» نشان بدهد،
    //    بازی فقط روی تلویزیون می‌رود و گوشی دسته می‌ماند؛ هیچ اتصال دیگری لازم نیست.
    var second = false;
    try {
      final d = await _presCh.invokeMethod<List<dynamic>>('displays');
      if (d != null && d.isNotEmpty) second = (await _presCh.invokeMethod<bool>('start')) == true;
    } catch (_) {}
    if (!mounted) return;
    if (second) {
      _presOn = true;
      _c.runJavaScript('window.__tvPad&&window.__tvPad(1)');
      try {
        final hz = await _presCh.invokeMethod<double>('hz');
        if (hz != null && hz >= 20 && mounted) _c.runJavaScript('window.__tvHz&&window.__tvHz(${hz.round()})');
      } catch (_) {}
      return;
    }
    // نرخ تازه‌سازی تلویزیون (مرورگر تلویزیون گزارش می‌دهد) → حالت خودکار سرعت تصویر
    TvCastServer.instance.onPadHz = (hz) {
      if (mounted) _c.runJavaScript('window.__tvHz&&window.__tvHz($hz)');
    };
    // ۲) تلویزیون صفحهٔ جدا نمی‌دهد (آینه فقط کپی گوشی است): بدون پرسش اضافه، مستقیم از راه وای‌فای می‌رویم.
    // بدون ضبط صفحه و بدون Miracast: فریم‌های خود بازی مستقیم از سرور داخلی به مرورگر تلویزیون می‌رود.
    final go = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: gPanel,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => const TvSimpleSheet(padMode: true),
    );
    if (!mounted) return;
    final srv = TvCastServer.instance;
    final on = go == true || (go == null && srv.padClients > 0);
    if (!on) srv.padStop();
    if (mounted) _c.runJavaScript('window.__tvPad&&window.__tvPad(${on ? 1 : 0})');
  }

  void _tvFrame(String b64) {
    try {
      final b = base64Decode(b64);
      if (_presOn) {
        _presCh.invokeMethod<dynamic>('frame', b);
      } else {
        TvCastServer.instance.pushPadFrame(b);
      }
    } catch (_) {}
  }

  void _fromNet(String raw) {
    final ol = widget.online;
    if (ol != null) {
      try {
        ol.send(jsonDecode(raw) as Map<String, dynamic>);
      } catch (_) {}
      return;
    }
    final nt = widget.net;
    if (nt == null) return;
    if (nt.isHost) {
      // کاربر پنجم: همهٔ پیام‌های مسابقه به تلویزیون هم می‌رود؛ پیام‌های نشان‌دار «tv» فقط برای تلویزیون است.
      TvCastServer.instance.push(raw);
      if (raw.startsWith('{"k":"tv"')) return;
    }
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      if (nt.isHost) {
        nt.hostSend(m);
      } else {
        // پیام‌های نشان‌دار _h فقط برای میزبان‌اند (مسابقه/تیراندازی)؛ بقیه مثل قبل برای همه پخش می‌شوند.
        nt.clientSend(m, relay: m['_h'] != 1);
      }
    } catch (_) {}
  }

  void _reply(int id, bool ok, int bal, [int extra = 0]) {
    if (id <= 0) return;
    _c.runJavaScript('window.__ecoRes($id,${ok ? 'true' : 'false'},$bal,$extra)');
  }

  Future<int> _grant(int n) async {
    final p = await SharedPreferences.getInstance();
    final today = WheelStore.dayKey(DateTime.now());
    final dayK = '${widget.prefKey}_day';
    final earnK = '${widget.prefKey}_earned';
    var earned = p.getString(dayK) == today ? (p.getInt(earnK) ?? 0) : 0;
    var g = n;
    // dailyCap <= 0 یعنی بدون سقف روزانه (ترافیک و موتور)
    if (widget.dailyCap > 0 && earned + g > widget.dailyCap) g = widget.dailyCap - earned;
    if (g <= 0) return 0;
    earned += g;
    await WheelStore.instance.addCoins(g);
    await p.setString(dayK, today);
    await p.setInt(earnK, earned);
    return g;
  }

  Future<void> _fromWeb(String raw) async {
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      final id = (m['id'] as num?)?.toInt() ?? 0;
      final n = (m['n'] as num?)?.toInt() ?? 0;
      final what = '${m['w'] ?? ''}'.trim();
      // لرزش باید فوری اجرا شود؛ منتظر بارگذاری کیف سکه نمی‌ماند
      final act = '${m['a']}';
      final kk = (m['k'] as num?)?.toInt() ?? 2;
      if (act == 'vib') {
        _vibe(n, kk);
        return;
      }
      if (act == 'rum') {
        _rumble(n, kk);
        return;
      }
      if (act == 'load') {
        _setLoading(n == 1, delayed: what == 'race');
        return;
      }
      if (act == 'ps') {
        final k = '${m['sk'] ?? ''}';
        final v = '${m['sv'] ?? ''}';
        if ((k == 'cx_rc2' || k == 'cx_mt1') && v.isNotEmpty && v.length < 400000) {
          final p = await SharedPreferences.getInstance();
          await p.setString('traffic_ps_$k', v);
        }
        return;
      }
      await GameEconomy.load();
      // سکهٔ پایان بازی حتی اگر بازیکن زود از صفحه خارج شد باید ذخیره شود
      if (!mounted && act != 'add') return;
      switch ('${m['a']}') {
        case 'bal':
          _reply(id, true, GameEconomy.balance);
          break;
        case 'lb':
          // فروشگاه تخته‌های منچ: own / buy:<id> / use:<id>
          await LudoPrefs.load();
          final parts = what.split(':');
          final cmd = parts.first;
          final lay = LudoLayouts.byId(parts.length > 1 ? parts[1] : '');
          var lbOk = true;
          if (cmd == 'buy' && lay.price > 0) {
            lbOk = await GameEconomy.buy(context, 'board_${lay.id}', lay.price, 'تختهٔ «${lay.fa}»');
          } else if (cmd == 'use') {
            if (lay.price == 0 || GameEconomy.isOwned('board_${lay.id}')) {
              await LudoPrefs.setBoard(lay.id);
            } else {
              lbOk = false;
            }
          }
          var mask = 0;
          for (var k = 0; k < LudoLayouts.all.length; k++) {
            final b = LudoLayouts.all[k];
            if (b.price == 0 || GameEconomy.isOwned('board_${b.id}')) mask |= 1 << k;
          }
          final curIdx = LudoLayouts.all.indexWhere((b) => b.id == LudoPrefs.board.value);
          _reply(id, lbOk, GameEconomy.balance, mask | ((curIdx < 0 ? 0 : curIdx) << 8));
          break;
        case 'spend':
          final ok = n > 0 && n <= 20000 && await GameEconomy.pay(context, n, what.isEmpty ? (GameT.fa ? widget.titleFa : widget.titleEn) : what);
          _reply(id, ok, GameEconomy.balance);
          break;
        case 'add':
          final maxAdd = widget.asset.endsWith('/darts.html') ? 200 : 150;
          final g = (n > 0 && n <= maxAdd) ? await _grant(n) : 0;
          _reply(id, true, GameEconomy.balance, g);
          break;
        case 'vib':
          _vibe(n, kk);
          break;
        case 'orient':
          _orient(n);
          break;
        case 'tvpad':
          await _tvPad();
          break;
        case 'tvoff':
          _presStop();
          TvCastServer.instance.onPadHz = null;
          TvCastServer.instance.padStop();
          break;
        case 'tv':
          // نمایش روی تلویزیون (فقط میزبان مسابقهٔ چندنفره)
          final tvs = TvCastServer.instance;
          tvs.onCount = (c) {
            if (mounted) _c.runJavaScript('window.__tvConn&&window.__tvConn($c)');
          };
          final tvUrl = await tvs.start();
          if (mounted) _c.runJavaScript("window.__tv&&window.__tv(${jsonEncode(tvUrl ?? '')})");
          break;
        case 'pick':
          _pickPhoto();
          break;
        case 'market':
          await showGameShop(context);
          if (mounted) _c.runJavaScript('window.__bal&&window.__bal(${GameEconomy.balance})');
          break;
        case 'wallet':
          await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CyrWalletPage()));
          if (mounted) _c.runJavaScript('window.__bal&&window.__bal(${GameEconomy.balance})');
          break;
        case 'lbgo':
          // «ثبت و ادامه بازی» در صفحهٔ تخته‌های منچ: برگهٔ تنظیمات هم بسته می‌شود و مستقیم به بازی برمی‌گردیم
          Navigator.of(context).pop(true);
          break;
        case 'exit':
          if (_inBack) {
            Navigator.of(context).pop();
          } else {
            Navigator.of(context).maybePop();
          }
          break;
        case 'online':
          Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => PoolOnlinePage(sn: what == 'sn')));
          break;
        case 'onres':
          if (widget.online != null) {
            _over = true;
            _reportOnline(n == 1 ? 'win' : 'loss');
            if (mounted) setState(() {});
          }
          break;
        case 'nearby':
          Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => GgLobbyPage(moto: what == 'moto', game: what == 'shooter' ? 'shooter' : what == 'penalty' ? 'penalty' : what == 'traffic' || what == 'moto' ? 'traffic' : (what == 'racing' ? 'racing' : (what == 'shooting' ? 'shooting' : (what == 'archery' ? 'archery' : (what == 'darts' ? 'darts' : 'billiards')))))));
          break;
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _leaving || (!_inBack && (_isPool ? (widget.online != null && _over) : (widget.online == null || _over))),
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_inBack) {
          _c.runJavaScript('window.__back&&window.__back()');
        } else {
          _confirmLeave();
        }
      },
      child: Scaffold(
        backgroundColor: widget.bg,
        appBar: _full ? null : AppBar(
          backgroundColor: widget.barColor,
          foregroundColor: Colors.white,
          title: Text(GameT.fa ? widget.titleFa : widget.titleEn),
        ),
        body: SafeArea(
          child: Stack(children: [
            Positioned.fill(child: WebViewWidget(controller: _c)),
            if (_loading) _loadView(),
          ]),
        ),
      ),
    );
  }
}
