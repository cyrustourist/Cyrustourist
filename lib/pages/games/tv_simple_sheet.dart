import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/offline_mesh_service.dart';
import '../../services/screen_mirror_service.dart';
import '../../services/tv_brand_profiles.dart';
import '../../services/tv_connect_service.dart';
import '../../services/tv_cast_server.dart';
import '../../services/tv_discovery_service.dart';
import '../../services/wfd_miracast_service.dart';
import '../groups/group_ui.dart';
import 'game_texts.dart';

/// «بازتاباندن» ساده، مثل میرکست گوشی‌های دیگر:
/// لیست تلویزیون‌ها خودکار پیدا می‌شود ← روی یکی بزنید ← وصل می‌شود.
///
/// مستقل از شبکهٔ مش بازی: فقط روی همان وای‌فای/هات‌اسپات (LAN) کار می‌کند و از Wi‑Fi Direct
/// استفاده نمی‌کند، پس Nearby Connections (مش گوشی‌ها) را خراب نمی‌کند.
class TvSimpleSheet extends StatefulWidget {
  const TvSimpleSheet({super.key, this.padMode = false});

  /// true = «دستهٔ تلویزیون» بازی: بدون ضبط صفحه و بدون Miracast؛ فقط تصویر خود بازی به
  /// آدرس http://IP:8765/pad می‌رود و تلویزیون آن را باز می‌کند. نتیجهٔ بستن: true یعنی ادامه با دسته.
  final bool padMode;

  @override
  State<TvSimpleSheet> createState() => _TvSimpleSheetState();
}

class _TvSimpleSheetState extends State<TvSimpleSheet> {
  static const MethodChannel _sys = MethodChannel('cyrus/system');

  List<FoundTv> _tvs = const [];
  List<FoundTv> _mira = const [];
  final Map<String, WfdPeer> _wfd = <String, WfdPeer>{}; // نام تلویزیون ← دستگاه Wi‑Fi Direct
  bool _miraSearching = false;
  bool _searching = false;
  bool _connecting = false;
  bool _onWifi = true;
  String _status = '';
  String _error = '';
  String? _connectedName;
  bool _showAddress = false;
  Timer? _watch;
  int _clients = 0;
  String? _padUrl;

  bool get _fa => GameT.fa;
  bool get _pad => widget.padMode;

  @override
  void initState() {
    super.initState();
    _init();
    _watch = Timer.periodic(const Duration(seconds: 2), (_) => _tick());
  }

  @override
  void dispose() {
    _watch?.cancel();
    super.dispose();
  }

  Future<void> _tick() async {
    if (_pad) {
      final c = TvCastServer.instance.padClients;
      if (!mounted) return;
      if (c != _clients) {
        setState(() {
          _clients = c;
          if (c > 0) {
            _connectedName ??= _fa ? 'تلویزیون' : 'TV';
          } else {
            _connectedName = null;
          }
        });
      }
      return;
    }
    final st = await ScreenMirrorService.instance.status();
    if (!mounted) return;
    final c = ((st?['clients'] as num?)?.toInt()) ?? 0;
    final on = st?['running'] == true;
    if (c != _clients || (!on && _connectedName != null)) {
      setState(() {
        _clients = c;
        if (!on) _connectedName = null;
      });
    }
  }

  Future<void> _init() async {
    var on = true;
    try {
      final r = await _sys.invokeMethod<Map<dynamic, dynamic>>('wifiInfo');
      on = r?['connected'] == true;
    } catch (_) {}
    if (!on) {
      // گوشی خودش هات‌اسپات است؟
      try {
        final ifs = await NetworkInterface.list(type: InternetAddressType.IPv4, includeLoopback: false);
        for (final i in ifs) {
          final n = i.name.toLowerCase();
          if (n.startsWith('ap') || n.contains('swlan') || n.contains('softap') || n == 'wlan1') on = true;
        }
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() => _onWifi = on);
    // نام تلویزیون‌های Miracast بدون زدن دکمه هم نشان داده شود (Miracast به وای‌فای مشترک نیاز ندارد)
    if (on) await _search();
    if (!_pad && mounted) await _autoMira();
  }

  /// جستجوی خودکار Miracast؛ فقط وقتی شبکهٔ مش بازی/چت روشن نیست (اسکن Wi‑Fi Direct آن را مختل می‌کند).
  Future<void> _autoMira() async {
    if (OfflineMeshService.instance.running) return;
    await _searchMira();
  }

  Future<void> _refreshAll() async {
    await _search();
    if (!_pad && mounted) await _autoMira();
  }

  Future<void> _search() async {
    if (_searching || _connecting) return;
    setState(() {
      _searching = true;
      _error = '';
      _status = _fa ? 'در حال جستجوی تلویزیون‌ها…' : 'Searching for TVs…';
    });
    final r = await TvConnectService.instance.search(
      miracast: false, // بدون Wi‑Fi Direct تا شبکهٔ مش بازی خراب نشود
      onFound: (l) {
        if (mounted) setState(() => _tvs = _clean(l));
      },
    );
    if (!mounted) return;
    setState(() {
      _tvs = _clean(r);
      _searching = false;
      _status = '';
    });
  }

  /// فقط دستگاه‌های واقعاً قابل‌نمایش (تلویزیون/گیرنده) و بدون تکرار.
  List<FoundTv> _clean(List<FoundTv> l) {
    final seen = <String>{};
    final out = <FoundTv>[];
    for (final t in l) {
      if (t.ip == null || t.kind == 'miracast') continue;
      if (seen.add(t.ip!)) out.add(t);
    }
    // اول تلویزیون‌هایی که اتصال خودکار دارند (ال‌جی، سامسونگ، سونی)
    int rank(FoundTv t) {
      final p = TvBrands.detect(t).protocol;
      return (p == 'lg' || p == 'samsung' || p == 'sony') ? 0 : 1;
    }

    out.sort((a, b) => rank(a).compareTo(rank(b)));
    return out;
  }

  /// جستجوی Miracast (Wi‑Fi Direct سیستم). فقط با زدن دکمه اجرا می‌شود تا شبکهٔ مش بازی خراب نشود.
  Future<void> _searchMira() async {
    if (_miraSearching || _connecting) return;
    setState(() {
      _miraSearching = true;
      _error = '';
      _status = _fa ? 'در حال جستجوی میرکست…' : 'Searching for Miracast…';
    });
    var names = <String>[];
    // ۱) Wi‑Fi Direct خود برنامه (روی گوشی‌هایی که Miracast سیستمی ندارند هم کار می‌کند)
    final prep = await WfdMiracastService.prepare();
    if (prep.isEmpty) {
      final peers = await WfdMiracastService.scan(ms: 7000);
      _wfd.clear();
      for (final p in peers) {
        _wfd[p.name] = p;
        names.add(p.name);
      }
    } else if (mounted) {
      setState(() => _error = WfdMiracastService.describe(prep, _fa));
    }
    // ۲) فهرست خود سیستم (اگر گوشی Miracast سیستمی دارد)
    try {
      final r = await _sys.invokeMethod<List<dynamic>>('scanMiracast', {'ms': 3000});
      for (final n in (r ?? const [])) {
        if (!names.contains(n.toString())) names.add(n.toString());
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _mira = [for (final n in names) FoundTv(name: n, kind: 'miracast')];
      _miraSearching = false;
      _status = '';
    });
  }

  /// میرکست: اول اتصال مستقیم از طرف برنامه؛ اگر گوشی اجازه نداد یا میرکست ندارد، خودکار بازتاب نرم‌افزاری.
  Future<void> _connectMira(FoundTv tv) async {
    if (_connecting) return;
    setState(() {
      _connecting = true;
      _error = '';
      _showAddress = false;
      _connectedName = null;
      _status = _fa ? 'در حال اتصال میرکست به ${tv.name}… (روی تلویزیون «قبول» را بزنید)' : 'Connecting Miracast to ${tv.name}… (accept on the TV)';
    });
    var ok = false;
    var err = '';
    final peer = _wfd[tv.name];
    if (peer != null) {
      // Miracast داخلی از راه Wi‑Fi Direct
      err = await WfdMiracastService.connect(peer, onState: (s) {
        if (!mounted) return;
        setState(() {
          _status = s == 'p2p'
              ? (_fa ? 'در حال اتصال به ${tv.name}… روی تلویزیون «قبول» را بزنید' : 'Connecting to ${tv.name}… accept on the TV')
              : (_fa ? 'در حال شروع بازتاب…' : 'Starting mirroring…');
        });
      });
      ok = err.isEmpty;
      if (!ok && mounted) setState(() => _error = WfdMiracastService.describe(err, _fa));
    } else {
      try {
        final r = await _sys.invokeMethod<Map<dynamic, dynamic>>('connectMiracast', {'name': tv.name, 'ms': 25000}).timeout(const Duration(seconds: 35));
        ok = r?['ok'] == true;
        err = '${r?['error'] ?? ''}';
      } catch (e) {
        err = 'timeout';
      }
    }
    if (!mounted) return;
    if (ok) {
      setState(() {
        _connecting = false;
        _status = '';
        _connectedName = tv.name;
      });
      return;
    }
    if (err == 'denied') {
      setState(() => _connecting = false);
      return;
    }
    // راه دوم (بدون میرکست): همان تلویزیون روی شبکهٔ محلی
    setState(() {
      _connecting = false;
      _status = '';
    });
    final brand = TvBrands.detect(tv);
    FoundTv? lan;
    for (final t in _tvs) {
      if (t.ip != null && TvBrands.detect(t).id == brand.id && brand.id != 'other') {
        lan = t;
        break;
      }
    }
    if (lan == null && _tvs.length == 1) lan = _tvs.first;
    if (lan != null) {
      await _connect(lan, tryMira: false);
      return;
    }
    // اندروید به برنامه‌های عادی اجازهٔ وصل کردن Miracast را نمی‌دهد (مجوز سیستمی CONFIGURE_WIFI_DISPLAY)،
    // پس راه مطمئن همیشه لیست Cast خود سیستم است؛ چه گوشی روی وای‌فای باشد چه نباشد.
    {
      var kind = 'none';
      try {
        kind = (await _sys.invokeMethod<String>('openCastSettings')) ?? 'none';
      } catch (_) {}
      if (!mounted) return;
      if (kind == 'cast') {
        setState(() {
          _status = _fa ? 'در لیست Cast روی «${tv.name}» بزنید و روی تلویزیون «قبول» را انتخاب کنید.' : 'Tap “${tv.name}” in the Cast list and accept on the TV.';
        });
        return;
      }
    }
    // تلویزیون روی LAN دیده نشد: بازتاب را روشن می‌کنیم و آدرس+کد را نشان می‌دهیم
    await _startOnly();
    if (!mounted) return;
    setState(() {
      _showAddress = ScreenMirrorService.instance.session != null;
      _error = _fa
          ? 'میرکست مستقیم در این گوشی ممکن نشد (${_miraErr(err)}). گوشی و تلویزیون را به یک وای‌فای/هات‌اسپات وصل کنید، دوباره جستجو را بزنید؛ یا آدرس زیر را در مرورگر تلویزیون باز کنید.'
          : 'Direct Miracast is not possible on this phone (${_miraErr(err)}). Join the same Wi‑Fi/hotspot and search again, or open the address below in the TV browser.';
    });
  }

  String _miraErr(String e) {
    switch (e) {
      case 'permission':
        return _fa ? 'اندروید اجازه نمی‌دهد' : 'blocked by Android';
      case 'not_found':
        return _fa ? 'تلویزیون دیده نشد' : 'TV not seen';
      case 'timeout':
        return _fa ? 'پاسخی نیامد' : 'no answer';
      case 'unsupported':
        return _fa ? 'گوشی میرکست ندارد' : 'phone has no Miracast';
      default:
        return WfdMiracastService.describe(e, _fa);
    }
  }

  /// میرکست خود گوشی: همان آینهٔ واقعی اندروید (کم‌تأخیر، عمودی/افقی مثل صفحهٔ گوشی).
  Future<void> _systemCast() async {
    var kind = 'none';
    try {
      kind = (await _sys.invokeMethod<String>('openCastSettings')) ?? 'none';
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _error = '';
      _status = kind == 'cast'
          ? (_fa ? 'در لیست Cast تلویزیون را انتخاب کنید.' : 'Pick your TV in the Cast list.')
          : (_fa ? 'در تنظیمات باز شده، «نمایش صفحه / Screen mirroring» را بزنید.' : 'In Settings, open Screen mirroring / Cast.');
      if (kind == 'none') _status = _fa ? 'از نوار بالای گوشی «Cast / Smart View» را بزنید.' : 'Use Cast / Smart View in quick settings.';
    });
  }

  Future<void> _startOnly() async {
    final svc = ScreenMirrorService.instance;
    if (svc.session != null && await svc.isRunning()) return;
    await svc.start(audio: true);
  }

  Future<String?> _askPin() async {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: gPanel,
        title: Text(_fa ? 'کد PIN تلویزیون' : 'TV PIN', style: const TextStyle(color: gGold, fontWeight: FontWeight.w900)),
        content: TextField(
          controller: c,
          keyboardType: TextInputType.number,
          autofocus: true,
          style: const TextStyle(color: Colors.white, fontSize: 22, letterSpacing: 6),
          decoration: InputDecoration(hintText: _fa ? 'کدِ روی تلویزیون' : 'Code on the TV', hintStyle: const TextStyle(color: gMuted, fontSize: 13, letterSpacing: 0)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(_fa ? 'انصراف' : 'Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, c.text.trim()),
            style: FilledButton.styleFrom(backgroundColor: gGold, foregroundColor: Colors.black),
            child: Text(_fa ? 'تأیید' : 'OK'),
          ),
        ],
      ),
    );
  }

  /// دستهٔ بازی: بدون ضبط صفحه. فقط آدرس تصویر بازی را به تلویزیون می‌دهیم.
  Future<void> _connectPad(FoundTv tv) async {
    if (_connecting) return;
    setState(() {
      _connecting = true;
      _error = '';
      _showAddress = false;
      _connectedName = null;
      _status = _fa ? 'در حال اتصال به ${tv.name}…' : 'Connecting to ${tv.name}…';
    });
    final srv = TvCastServer.instance;
    final url = await srv.padUrl();
    if (url == null) {
      if (!mounted) return;
      setState(() {
        _connecting = false;
        _status = '';
        _error = _fa ? 'گوشی به وای‌فای وصل نیست.' : 'The phone is not on Wi‑Fi.';
      });
      return;
    }
    _padUrl = url;
    final res = await TvConnectService.instance.connect(tv, url, status: (t) {
      if (mounted) setState(() => _status = t);
    }, askPin: _askPin);
    var ok = false;
    if (res.ok) {
      if (mounted) setState(() => _status = _fa ? 'منتظر دریافت تصویر…' : 'Waiting for the picture…');
      for (var i = 0; i < 24 && mounted; i++) {
        if (srv.padClients > 0) {
          ok = true;
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
    }
    if (!mounted) return;
    setState(() {
      _connecting = false;
      _status = '';
      _connectedName = ok ? tv.name : null;
      if (!ok) {
        _showAddress = true;
        _error = res.message.isNotEmpty
            ? res.message
            : (_fa ? 'این تلویزیون اتصال خودکار ندارد. آدرس زیر را در مرورگر تلویزیون باز کنید.' : 'This TV has no auto-connect. Open the address below in the TV browser.');
      }
    });
  }

  /// آدرس دستی برای مرورگر تلویزیون (وقتی تلویزیون در فهرست نیست).
  Future<void> _showPadAddress() async {
    final url = await TvCastServer.instance.padUrl();
    if (!mounted) return;
    setState(() {
      _padUrl = url;
      _showAddress = url != null;
      _error = url == null ? (_fa ? 'گوشی به وای‌فای وصل نیست.' : 'The phone is not on Wi‑Fi.') : '';
    });
  }

  /// یک کلیک: شروع بازتاب (پنجرهٔ مجوز اندروید) ← باز کردن صفحه روی تلویزیون ← منتظر ماندن تا تصویر برسد.
  /// تلویزیونی که روی LAN پیدا شده را، اگر Miracast هم دارد، به همان نام در فهرست Wi‑Fi Direct تبدیل می‌کند.
  /// Miracast تصویر را سخت‌افزاری (H.264) و با صدای هم‌زمان می‌فرستد؛ راه مرورگر (MJPEG) کندتر است و صدایش عقب می‌افتد.
  Future<WfdPeer?> _pickWfdPeer(FoundTv tv) async {
    if (OfflineMeshService.instance.running) return null; // مش بازی از Wi‑Fi Direct استفاده می‌کند
    if (_wfd.isEmpty) {
      if (mounted) setState(() => _status = _fa ? 'در حال جستجوی میرکست…' : 'Looking for Miracast…');
      if ((await WfdMiracastService.prepare()).isNotEmpty) return null;
      final peers = await WfdMiracastService.scan(ms: 5000);
      for (final p in peers) {
        _wfd[p.name] = p;
      }
    }
    if (_wfd.isEmpty) return null;
    String norm(String x) => x.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final n = norm(tv.name);
    for (final p in _wfd.values) {
      final q = norm(p.name);
      if (q.isNotEmpty && n.isNotEmpty && (q.contains(n) || n.contains(q))) return p;
    }
    return _wfd.length == 1 ? _wfd.values.first : null;
  }

  Future<void> _connect(FoundTv tv, {bool tryMira = true}) async {
    if (_connecting) return;
    if (tryMira) {
      setState(() => _connecting = true); // جلوی دوبار زدن در حین جستجوی میرکست
      final mp = await _pickWfdPeer(tv);
      if (!mounted) return;
      setState(() => _connecting = false);
      if (mp != null) {
        await _connectMira(FoundTv(name: mp.name, kind: 'miracast'));
        return;
      }
      setState(() => _status = '');
    }
    setState(() {
      _connecting = true;
      _error = '';
      _showAddress = false;
      _connectedName = null;
      _status = _fa ? 'در پنجرهٔ اندروید «Start now / شروع» را بزنید…' : 'Tap “Start now” in the Android prompt…';
    });
    final svc = ScreenMirrorService.instance;
    var s = svc.session;
    if (s == null || !await svc.isRunning()) {
      final r = await svc.start(audio: true);
      s = r.session;
      if (s == null) {
        if (!mounted) return;
        setState(() {
          _connecting = false;
          _status = '';
          _error = r.error == 'denied'
              ? (_fa ? 'اجازهٔ ضبط صفحه داده نشد.' : 'Screen capture permission was denied.')
              : r.error == 'no_network'
                  ? (_fa ? 'گوشی به وای‌فای وصل نیست.' : 'The phone is not on Wi‑Fi.')
                  : (_fa ? 'شروع بازتاب ممکن نشد (${r.error}).' : 'Could not start mirroring (${r.error}).');
        });
        return;
      }
    }
    if (mounted) setState(() => _status = _fa ? 'در حال اتصال به ${tv.name}…' : 'Connecting to ${tv.name}…');
    final res = await TvConnectService.instance.connect(tv, s.url, status: (t) {
      if (mounted) setState(() => _status = t);
    }, askPin: _askPin);

    var ok = false;
    if (res.ok) {
      if (mounted) setState(() => _status = _fa ? 'منتظر دریافت تصویر…' : 'Waiting for the picture…');
      for (var i = 0; i < 24; i++) {
        if (await svc.clients() > 0) {
          ok = true;
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
    }
    if (!mounted) return;
    setState(() {
      _connecting = false;
      _status = '';
      _connectedName = ok ? tv.name : null;
      if (!ok) {
        // اتصال خودکار نشد (مثلاً تلویزیون Android TV/Cast): آدرس کوتاه + کد را نشان می‌دهیم
        _showAddress = true;
        _error = res.message.isNotEmpty
            ? res.message
            : (_fa ? 'این تلویزیون اتصال خودکار ندارد. آدرس زیر را در مرورگر تلویزیون باز کنید.' : 'This TV has no auto-connect. Open the address below in the TV browser.');
      }
    });
  }

  Future<void> _disconnect() async {
    if (_pad) {
      TvCastServer.instance.padStop();
      if (!mounted) return;
      setState(() {
        _connectedName = null;
        _clients = 0;
        _showAddress = false;
        _error = '';
      });
      return;
    }
    await WfdMiracastService.stop();
    await ScreenMirrorService.instance.stop();
    try {
      await _sys.invokeMethod('disconnectMiracast');
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _connectedName = null;
      _clients = 0;
      _showAddress = false;
      _error = '';
    });
  }

  void _help() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: gPanel,
        title: Text(_fa ? 'راهنما' : 'Help', style: const TextStyle(color: gGold, fontWeight: FontWeight.w900)),
        content: Text(
          _fa
              ? '۱) تلویزیون را روشن کنید و به همان وای‌فای گوشی وصل باشد.\n'
                  '۲) روی نام تلویزیون بزنید و در پنجرهٔ اندروید «شروع» را تأیید کنید.\n'
                  '۳) اگر روی تلویزیون پیام «اجازه / بله» آمد، با کنترل تأیید کنید.\n\n'
                  'این روش از وای‌فای خانه استفاده می‌کند و Wi‑Fi Direct را درگیر نمی‌کند، پس شبکهٔ مش بازی خراب نمی‌شود. برای کمترین تأخیر، گوشی و تلویزیون هر دو روی ۵ گیگاهرتز باشند.'
              : '1) Turn the TV on and join the phone’s Wi‑Fi.\n'
                  '2) Tap the TV name and accept “Start now” on Android.\n'
                  '3) If the TV asks for permission, accept it with the remote.\n\n'
                  'This uses your Wi‑Fi only and never touches Wi‑Fi Direct, so the game mesh network is not disturbed. For the lowest delay use 5 GHz on both.',
          style: const TextStyle(color: Colors.white, height: 1.7, fontSize: 13),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(_fa ? 'باشه' : 'OK'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fa = _fa;
    final maxH = MediaQuery.of(context).size.height * .85;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxH),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: Container(width: 44, height: 4, decoration: BoxDecoration(color: gMuted.withValues(alpha: .5), borderRadius: BorderRadius.circular(4)))),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      fa ? 'انتخاب دستگاه (${_tvs.length})' : 'Select device (${_tvs.length})',
                      style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 18),
                    ),
                  ),
                  if (_searching)
                    const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: gGold))
                  else
                    IconButton(onPressed: _connecting ? null : _refreshAll, icon: const Icon(Icons.refresh_rounded, color: gGold), tooltip: fa ? 'جستجوی دوباره' : 'Search again'),
                ],
              ),
              if (_pad)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: _connecting ? null : _showPadAddress,
                    icon: const Icon(Icons.link_rounded, color: gGold, size: 18),
                    label: Text(fa ? 'نمایش آدرس برای مرورگر تلویزیون' : 'Show address for the TV browser', style: const TextStyle(color: gGold, fontWeight: FontWeight.w800, fontSize: 12.5)),
                  ),
                )
              else
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: (_connecting || _miraSearching) ? null : _searchMira,
                  icon: _miraSearching
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: gGold))
                      : const Icon(Icons.cast_connected_rounded, color: gGold, size: 18),
                  label: Text(fa ? 'جستجوی میرکست' : 'Search Miracast', style: const TextStyle(color: gGold, fontWeight: FontWeight.w800, fontSize: 12.5)),
                ),
              ),
              if (!_pad)
                FilledButton.icon(
                  onPressed: _connecting ? null : _systemCast,
                  style: FilledButton.styleFrom(backgroundColor: gGold, foregroundColor: Colors.black),
                  icon: const Icon(Icons.screen_share_rounded, size: 18),
                  label: Text(fa ? 'آینهٔ واقعی (میرکست گوشی)' : 'True mirroring (phone Miracast)', style: const TextStyle(fontWeight: FontWeight.w900)),
                ),
              if (!_onWifi)
                Container(
                  margin: const EdgeInsets.only(top: 6, bottom: 6),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Colors.redAccent.withValues(alpha: .12), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.redAccent)),
                  child: Text(
                    fa ? 'گوشی به وای‌فای وصل نیست. گوشی و تلویزیون باید به یک مودم/هات‌اسپات وصل باشند.' : 'The phone is not on Wi‑Fi. Phone and TV must share the same router/hotspot.',
                    style: const TextStyle(color: Colors.white, fontSize: 12.5, height: 1.6),
                  ),
                ),
              if (_connectedName != null) _connectedCard(),
              const SizedBox(height: 4),
              if (_tvs.isEmpty && _mira.isEmpty && !_searching && !_miraSearching && _onWifi && _connectedName == null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Text(
                    fa ? 'تلویزیونی پیدا نشد. تلویزیون را روشن کنید و به همان وای‌فای وصل کنید، بعد دکمهٔ تازه‌سازی را بزنید.' : 'No TV found. Turn it on, join the same Wi‑Fi, then tap refresh.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: gMuted, height: 1.7),
                  ),
                ),
              for (final t in _mira) _tile(t),
              for (final t in _tvs) _tile(t),
              if (_status.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_status, style: const TextStyle(color: gSky, fontSize: 13, height: 1.6)),
                ),
              if (_error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_error, style: const TextStyle(color: Colors.orangeAccent, fontSize: 12.5, height: 1.6)),
                ),
              if (_showAddress) _addressBox(),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _help,
                      style: OutlinedButton.styleFrom(foregroundColor: gGold, side: const BorderSide(color: gLine), padding: const EdgeInsets.symmetric(vertical: 13)),
                      child: Text(fa ? 'راهنما' : 'Help', style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  if (_pad && (_connectedName != null || _showAddress)) ...[
                    Expanded(
                      child: FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        style: FilledButton.styleFrom(backgroundColor: gGold, foregroundColor: Colors.black, padding: const EdgeInsets.symmetric(vertical: 13)),
                        child: Text(fa ? 'ادامه با دسته' : 'Continue', style: const TextStyle(fontWeight: FontWeight.w900)),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context, false),
                      style: OutlinedButton.styleFrom(foregroundColor: gGold, side: const BorderSide(color: gLine), padding: const EdgeInsets.symmetric(vertical: 13)),
                      child: Text(fa ? 'لغو' : 'Cancel', style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tile(FoundTv t) {
    final b = TvBrands.detect(t);
    final brand = b.id == 'other' ? '' : (_fa ? b.fa : b.en);
    final busy = _connecting;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.white.withValues(alpha: .06),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: busy ? null : () => (_pad ? _connectPad(t) : (t.kind == 'miracast' ? _connectMira(t) : _connect(t))),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Row(
              children: [
                Icon(t.kind == 'miracast' ? Icons.cast_rounded : Icons.tv_rounded, color: gGold, size: 26),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t.name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
                      if (brand.isNotEmpty || t.ip != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(t.kind == 'miracast' ? 'Miracast' : '${brand.isEmpty ? '' : '$brand  •  '}${t.ip ?? ''}', style: const TextStyle(color: gMuted, fontSize: 11.5)),
                        ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: gMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _connectedCard() {
    final fa = _fa;
    return Container(
      margin: const EdgeInsets.only(top: 6, bottom: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: gTeal.withValues(alpha: .12), borderRadius: BorderRadius.circular(14), border: Border.all(color: gTeal)),
      child: Row(
        children: [
          const Icon(Icons.check_circle_rounded, color: gTeal),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _pad
                  ? (fa ? 'متصل به $_connectedName — بازی روی تلویزیون است و گوشی دسته می‌شود.' : 'Connected to $_connectedName — the game is on the TV; your phone is the gamepad.')
                  : (fa ? 'متصل به $_connectedName — صفحهٔ گوشی روی تلویزیون است.' : 'Connected to $_connectedName — your screen is on the TV.'),
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, height: 1.5),
            ),
          ),
          TextButton(onPressed: _disconnect, child: Text(fa ? 'قطع' : 'Stop', style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w900))),
        ],
      ),
    );
  }

  Widget _padAddressBox() {
    final u = _padUrl;
    if (u == null) return const SizedBox.shrink();
    final fa = _fa;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: .05), borderRadius: BorderRadius.circular(14), border: Border.all(color: gLine)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            fa ? 'در مرورگر تلویزیون این آدرس را باز کنید (گوشی و تلویزیون روی یک وای‌فای باشند):' : 'Open this address in the TV browser (phone and TV on the same Wi‑Fi):',
            style: const TextStyle(color: gMuted, fontSize: 12, height: 1.6),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(child: SelectableText(u, textDirection: TextDirection.ltr, textAlign: TextAlign.center, style: const TextStyle(color: gSky, fontWeight: FontWeight.w900, fontSize: 17))),
              IconButton(
                icon: const Icon(Icons.copy_rounded, color: gGold, size: 20),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: u));
                  gToast(context, fa ? 'کپی شد' : 'Copied');
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _addressBox() {
    if (_pad) return _padAddressBox();
    final ss = ScreenMirrorService.instance.session;
    if (ss == null || ss.address.isEmpty) return const SizedBox.shrink();
    final fa = _fa;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: .05), borderRadius: BorderRadius.circular(14), border: Border.all(color: gLine)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            fa ? 'در مرورگر تلویزیون این آدرس را باز کنید و کد را وارد کنید:' : 'Open this address in the TV browser and enter the code:',
            style: const TextStyle(color: gMuted, fontSize: 12, height: 1.6),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(child: SelectableText(ss.address, textDirection: TextDirection.ltr, textAlign: TextAlign.center, style: const TextStyle(color: gSky, fontWeight: FontWeight.w900, fontSize: 17))),
              IconButton(
                icon: const Icon(Icons.copy_rounded, color: gGold, size: 20),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: ss.url));
                  gToast(context, fa ? 'کپی شد' : 'Copied');
                },
              ),
            ],
          ),
          SelectableText(fa ? 'کد: ${ss.code}' : 'Code: ${ss.code}', textAlign: TextAlign.center, style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 22, letterSpacing: 3)),
        ],
      ),
    );
  }
}
