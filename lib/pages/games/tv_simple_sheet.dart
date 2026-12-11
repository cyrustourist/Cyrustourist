import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../services/lan_info.dart';
import '../../services/screen_mirror_service.dart';
import '../../services/tv_brand_profiles.dart';
import '../../services/tv_connect_service.dart';
import '../../services/tv_discovery_service.dart';
import '../groups/group_ui.dart';
import 'game_texts.dart';

/// «بازتاباندن» ساده، مثل میرکست گوشی‌های دیگر:
/// لیست تلویزیون‌ها خودکار پیدا می‌شود ← روی یکی بزنید ← وصل می‌شود.
///
/// جستجوی خودکار فقط روی وای‌فای/هات‌اسپات (LAN) است. نام‌های Miracast با دکمهٔ «جستجو» و یک
/// جستجوی کوتاه Wi‑Fi Direct پیدا می‌شوند (وسط بازی گروهی توصیه نمی‌شود).
class TvSimpleSheet extends StatefulWidget {
  const TvSimpleSheet({super.key});

  @override
  State<TvSimpleSheet> createState() => _TvSimpleSheetState();
}

class _TvSimpleSheetState extends State<TvSimpleSheet> with WidgetsBindingObserver {
  static const MethodChannel _sys = MethodChannel('cyrus/system');

  List<FoundTv> _tvs = const [];
  bool _searching = false;
  bool _connecting = false;
  bool _onWifi = true;
  bool _vpn = false;
  List<String> _mira = const [];
  bool _scanningDirect = false;
  String _status = '';
  String _error = '';
  String? _connectedName;
  bool _showAddress = false;
  Timer? _watch;
  int _clients = 0;
  bool _viaSystem = false; // اتصال از راه Miracast سیستم
  String? _pendingCast; // نام تلویزیونی که در صفحهٔ Cast سیستم منتظر انتخابش هستیم
  bool _hasDirect = true;

  bool get _fa => GameT.fa;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkDirect();
    _search();
    _watch = Timer.periodic(const Duration(seconds: 2), (_) => _tick());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _watch?.cancel();
    super.dispose();
  }

  /// برگشت از تنظیمات وای‌فای/هات‌اسپات ← دوباره جستجو.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    // برگشت از صفحهٔ Cast سیستم: اگر وصل شده باشیم، کارت «متصل» را نشان بده
    if (_pendingCast != null) {
      Future<void>.delayed(const Duration(milliseconds: 1200), () async {
        final cur = await _miraState();
        if (!mounted) return;
        setState(() {
          _pendingCast = null;
          _status = '';
          if (cur.isNotEmpty) {
            _viaSystem = true;
            _connectedName = cur;
            _error = '';
          }
        });
      });
      return;
    }
    if (_tvs.isEmpty && _connectedName == null) {
      Future<void>.delayed(const Duration(seconds: 2), () {
        if (mounted) _search();
      });
    }
  }

  Future<void> _checkDirect() async {
    try {
      final v = await _sys.invokeMethod<bool>('wifiDirect');
      if (mounted) setState(() => _hasDirect = v ?? true);
    } catch (_) {}
  }

  Future<String> _miraState() async {
    try {
      return (await _sys.invokeMethod<String>('miracastState')) ?? '';
    } catch (_) {
      return '';
    }
  }

  Future<void> _openNetwork(String what) async {
    try {
      await _sys.invokeMethod('openNetwork', {'what': what});
    } catch (_) {}
  }

  Future<void> _tick() async {
    if (_viaSystem) {
      final cur = await _miraState();
      if (!mounted) return;
      if (cur.isEmpty && _connectedName != null) {
        setState(() {
          _connectedName = null;
          _viaSystem = false;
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

  Future<void> _search() async {
    if (_searching || _connecting) return;
    setState(() {
      _searching = true;
      _error = '';
      _status = _fa ? 'در حال جستجوی تلویزیون‌ها…' : 'Searching for TVs…';
    });
    final lan = await LanInfo.read();
    if (!mounted) return;
    setState(() {
      _onWifi = lan.ips.isNotEmpty;
      _vpn = lan.vpn;
      if (!_onWifi) {
        _tvs = const [];
        _searching = false;
        _status = '';
      }
    });
    if (!_onWifi) return;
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

  /// نام تلویزیون‌هایی که Miracast / Screen Share روشن دارند. فقط با دکمهٔ «جستجو»، تا مش بازی بی‌دلیل درگیر نشود.
  Future<void> _scanDirect() async {
    if (_scanningDirect || _connecting) return;
    if (!_hasDirect) return; // گوشی Miracast ندارد؛ فقط راه هات‌اسپات/وای‌فای
    setState(() => _scanningDirect = true);
    var names = <String>[];
    try {
      await [Permission.locationWhenInUse, Permission.nearbyWifiDevices].request();
      final r = await _sys.invokeMethod<List<dynamic>>('scanP2p', {'ms': 10000});
      names = [for (final n in r ?? const []) '$n'];
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _mira = names;
      _scanningDirect = false;
    });
  }

  /// یک کلیک روی نام تلویزیون Miracast:
  ///  ۱) اول خود برنامه از راه MediaRouter سیستم وصل می‌کند (روی بعضی گوشی‌ها جواب می‌دهد)؛
  ///  ۲) اگر اندروید اجازه نداد، بدون هیچ پنجرهٔ اضافه مستقیم لیست Cast باز می‌شود
  ///     و با برگشتن به برنامه، وضعیت اتصال خودکار تشخیص داده می‌شود.
  Future<void> _openMiracast(String name) async {
    if (_connecting) return;
    final fa = _fa;
    setState(() {
      _connecting = true;
      _error = '';
      _showAddress = false;
      _connectedName = null;
      _status = fa ? 'در حال اتصال به $name…' : 'Connecting to $name…';
    });
    var r = 'failed';
    try {
      r = (await _sys.invokeMethod<String>('connectMiracast', {'name': name})) ?? 'failed';
    } catch (_) {}
    if (!mounted) return;
    if (r == 'connected') {
      setState(() {
        _connecting = false;
        _status = '';
        _viaSystem = true;
        _connectedName = name;
      });
      return;
    }
    // سیستم اجازهٔ اتصال مستقیم نداد ← مستقیم به لیست Cast می‌رویم
    setState(() {
      _connecting = false;
      _pendingCast = name;
      _status = fa ? 'در لیست Cast روی «$name» بزنید.' : 'Tap “$name” in the Cast list.';
    });
    var kind = 'none';
    try {
      kind = (await _sys.invokeMethod<String>('openCastSettings')) ?? 'none';
    } catch (_) {}
    if (!mounted) return;
    if (kind == 'none') {
      setState(() {
        _pendingCast = null;
        _status = '';
        _error = fa
            ? 'صفحهٔ Cast در این گوشی باز نشد. از پردهٔ اعلان (Quick Settings) گزینهٔ Cast / Smart View / Screen Mirroring را بزنید.'
            : 'Could not open Cast. Use Cast / Smart View / Screen Mirroring from Quick Settings.';
      });
    }
  }

  Widget _miraTile(String name) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.white.withValues(alpha: .06),
        borderRadius: BorderRadius.circular(14),
        child: ListTile(
          leading: const Icon(Icons.cast_rounded, color: gGold),
          title: Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
          subtitle: const Text('Miracast', style: TextStyle(color: gMuted, fontSize: 11.5)),
          onTap: _connecting ? null : () => _openMiracast(name),
        ),
      ),
    );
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

  /// یک کلیک: شروع بازتاب (پنجرهٔ مجوز اندروید) ← باز کردن صفحه روی تلویزیون ← منتظر ماندن تا تصویر برسد.
  Future<void> _connect(FoundTv tv) async {
    if (_connecting) return;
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
    s = s.forTv(await LanInfo.read(), tv.ip);
    svc.session = s;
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
    if (_viaSystem) {
      var ok = false;
      try {
        ok = (await _sys.invokeMethod<bool>('disconnectMiracast')) ?? false;
      } catch (_) {}
      if (!ok) {
        try {
          await _sys.invokeMethod('openCastSettings');
        } catch (_) {}
      }
    } else {
      await ScreenMirrorService.instance.stop();
    }
    if (!mounted) return;
    setState(() {
      _connectedName = null;
      _viaSystem = false;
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
              ? '۱) هات‌اسپات گوشی را روشن کنید و تلویزیون را از تنظیمات شبکه به آن وصل کنید (یا هر دو روی یک مودم). Miracast لازم نیست.\n'
                  '۲) روی نام تلویزیون بزنید و در پنجرهٔ اندروید «شروع» را تأیید کنید.\n'
                  '۳) اگر روی تلویزیون پیام «اجازه / بله» آمد، با کنترل تأیید کنید.\n\n'
                  'برای دیدن نام Miracast، وای‌فای گوشی روشن باشد و «جستجوی تلویزیون» را بزنید. این جستجو از Wi‑Fi Direct استفاده می‌کند؛ وسط بازی گروهی آن را نزنید. برای کمترین تأخیر، گوشی و تلویزیون هر دو روی ۵ گیگاهرتز باشند.'
              : '1) Turn on the phone hotspot and join the TV to it (or put both on one router). Miracast is not needed.\n'
                  '2) Tap the TV name and accept “Start now” on Android.\n'
                  '3) If the TV asks for permission, accept it with the remote.\n\n'
                  'To see Miracast names keep Wi‑Fi on and tap “Search for TV”. That search uses Wi‑Fi Direct, so avoid it during a group game. For the lowest delay use 5 GHz on both.',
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
                      fa ? 'انتخاب دستگاه (${_tvs.length + _mira.length})' : 'Select device (${_tvs.length + _mira.length})',
                      style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 18),
                    ),
                  ),
                  if (_searching)
                    const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: gGold))
                  else
                    IconButton(onPressed: _connecting ? null : _search, icon: const Icon(Icons.refresh_rounded, color: gGold), tooltip: fa ? 'جستجوی دوباره' : 'Search again'),
                ],
              ),
              if (!_onWifi && _mira.isEmpty)
                Container(
                  margin: const EdgeInsets.only(top: 6, bottom: 6),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Colors.redAccent.withValues(alpha: .12), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.redAccent)),
                  child: Text(
                    fa ? 'شبکه‌ای پیدا نشد. هات‌اسپات گوشی را روشن کنید و تلویزیون را به آن وصل کنید، یا هر دو را به یک مودم وصل کنید.' : 'No local network. Turn on the phone hotspot and join the TV to it, or put both on one router.',
                    style: const TextStyle(color: Colors.white, fontSize: 12.5, height: 1.6),
                  ),
                ),
              if (!_onWifi && _mira.isEmpty)
                Row(
                  children: [
                    Expanded(child: _netButton(Icons.wifi_tethering_rounded, fa ? 'هات‌اسپات' : 'Hotspot', 'hotspot')),
                    const SizedBox(width: 10),
                    Expanded(child: _netButton(Icons.wifi_rounded, fa ? 'وای‌فای' : 'Wi‑Fi', 'wifi')),
                  ],
                ),
              if (_vpn && _connectedName == null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    fa ? 'VPN روشن است. اگر تلویزیون پیدا یا وصل نشد، آن را خاموش کنید.' : 'A VPN is on. If the TV is not found or will not connect, turn it off.',
                    style: const TextStyle(color: Colors.orangeAccent, fontSize: 12.5, height: 1.6),
                  ),
                ),
              if (_connectedName != null) _connectedCard(),
              const SizedBox(height: 4),
              if (_tvs.isEmpty && _mira.isEmpty && !_searching && !_scanningDirect && _onWifi && _connectedName == null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Text(
                    fa ? 'تلویزیونی پیدا نشد. در تلویزیون: تنظیمات ← شبکه ← وای‌فای، و به هات‌اسپات گوشی (یا همان مودم) وصل شوید. صفحهٔ Screen Share لازم نیست. بعد «جستجوی تلویزیون» را بزنید.' : 'No TV found. On the TV open Settings → Network → Wi‑Fi and join the phone hotspot (or the same router). Screen Share is not needed. Then tap “Search for TV”.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: gMuted, height: 1.7),
                  ),
                ),
              for (final t in _tvs) _tile(t),
              for (final n in _mira) _miraTile(n),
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
              FilledButton.icon(
                onPressed: (_searching || _scanningDirect || _connecting)
                    ? null
                    : () {
                        _search();
                        _scanDirect();
                      },
                icon: const Icon(Icons.search_rounded),
                label: Text(
                  (_searching || _scanningDirect) ? (fa ? 'در حال جستجو…' : 'Searching…') : (fa ? 'جستجوی تلویزیون' : 'Search for TV'),
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
                style: FilledButton.styleFrom(backgroundColor: gGold, foregroundColor: Colors.black, padding: const EdgeInsets.symmetric(vertical: 13)),
              ),
              const SizedBox(height: 10),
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
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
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

  Widget _netButton(IconData icon, String label, String what) {
    return OutlinedButton.icon(
      onPressed: () => _openNetwork(what),
      icon: Icon(icon, size: 20),
      label: Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
      style: OutlinedButton.styleFrom(foregroundColor: gGold, side: const BorderSide(color: gGold), padding: const EdgeInsets.symmetric(vertical: 12)),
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
          onTap: busy ? null : () => _connect(t),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Row(
              children: [
                const Icon(Icons.tv_rounded, color: gGold, size: 26),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t.name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
                      if (brand.isNotEmpty || t.ip != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text('${brand.isEmpty ? '' : '$brand  •  '}${t.ip ?? ''}', style: const TextStyle(color: gMuted, fontSize: 11.5)),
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
              fa ? 'متصل به $_connectedName — صفحهٔ گوشی روی تلویزیون است. با چرخاندن گوشی، تصویر افقی یا عمودی می‌شود.' : 'Connected to $_connectedName — your screen is on the TV. Rotate the phone for landscape or portrait.',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, height: 1.5),
            ),
          ),
          TextButton(onPressed: _disconnect, child: Text(fa ? 'قطع' : 'Stop', style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w900))),
        ],
      ),
    );
  }

  Widget _addressBox() {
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
