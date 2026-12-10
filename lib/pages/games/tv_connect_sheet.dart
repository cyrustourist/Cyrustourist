import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/gamecast_server.dart';
import '../../services/screen_mirror_service.dart';
import '../../services/tv_brand_profiles.dart';
import '../../services/tv_cast_server.dart';
import '../../services/tv_connect_service.dart';
import '../../services/tv_discovery_service.dart';
import '../groups/group_ui.dart';
import 'game_texts.dart';

/// برگهٔ «نمایش روی تلویزیون» (پیشرفته): انتخاب برند ← جستجو در پروفایل همان برند ← اتصال خودکار،
/// یا «کلید همگانی» که هر تلویزیونی با هر نامی را امتحان می‌کند.
class TvConnectSheet extends StatefulWidget {
  const TvConnectSheet({super.key});

  @override
  State<TvConnectSheet> createState() => _TvConnectSheetState();
}

class _TvConnectSheetState extends State<TvConnectSheet> {
  static const MethodChannel _sys = MethodChannel('cyrus/system');

  TvBrand? _brand; // null = کلید همگانی
  List<FoundTv> _tvs = const [];
  bool _busy = false;
  bool _searched = false;
  bool _manual = false;
  bool _connected = false;
  String _status = '';
  String _error = '';
  String? _url;
  bool _mirror = true; // بازتاب صفحهٔ گوشی (خاموش = فقط صفحهٔ بازی)
  bool _audio = true;
  bool _mirrorOn = false;
  bool _miracast = true; // گوشی Wi‑Fi Direct (پیش‌نیاز میرکست) دارد؟
  int _clients = 0;
  bool _pool = false; // بیلیارد روی تلویزیون با دستهٔ گوشی‌ها (GameCast)
  bool _mirrorPrev = true;
  bool _poolOn = false;
  bool _gcTv = false;
  int _gcPlayers = 0;
  String? _poolBase;
  Timer? _watchTimer;
  bool _onWifi = true;
  bool _hotspot = false;
  String _band = '';

  bool get _fa => GameT.fa;

  @override
  void initState() {
    super.initState();
    _prepare();
    _watch();
  }

  @override
  void dispose() {
    _watchTimer?.cancel();
    super.dispose();
  }

  /// وضعیت واقعی بازتاب را هر ۲ ثانیه از سرویس می‌خواند (فعال بودن و تعداد تلویزیون‌های متصل).
  void _watch() {
    _watchTimer?.cancel();
    Future<void> tick() async {
      final st = await ScreenMirrorService.instance.status();
      if (!mounted) return;
      final on = st?['running'] == true;
      final c = ((st?['clients'] as num?)?.toInt()) ?? 0;
      final gc = GameCastServer.instance;
      final gOn = gc.running, gTv = gc.tvConnected, gP = gc.playerCount;
      if (on != _mirrorOn || c != _clients || gOn != _poolOn || gTv != _gcTv || gP != _gcPlayers) setState(() {
        _mirrorOn = on;
        _clients = c;
        _poolOn = gOn;
        _gcTv = gTv;
        _gcPlayers = gP;
      });
    }

    tick();
    _watchTimer = Timer.periodic(const Duration(seconds: 2), (_) => tick());
  }

  /// آدرسی که باید روی تلویزیون باز شود: صفحهٔ بازتاب (در صورت روشن بودن) یا صفحهٔ بازی.
  Future<String?> _targetUrl() async {
    final fa = _fa;
    if (_pool) {
      final base = await GameCastServer.instance.start();
      if (base == null) {
        if (mounted) {
          setState(() {
            _manual = true;
            _error = fa ? 'گوشی به شبکه وصل نیست.' : 'The phone is not on a network.';
          });
        }
        return null;
      }
      if (mounted) setState(() => _poolBase = base);
      return '$base/billiards.html';
    }
    if (!_mirror) {
      if (_url == null) {
        setState(() {
          _manual = true;
          _error = fa ? 'گوشی به شبکه وصل نیست.' : 'The phone is not on a network.';
        });
      }
      return _url;
    }
    final svc = ScreenMirrorService.instance;
    var s = svc.session;
    if (s == null || !await svc.isRunning()) {
      if (mounted) setState(() => _status = fa ? 'در پنجرهٔ اندروید «شروع / Start now» را بزنید…' : 'Tap “Start now” in the Android prompt…');
      final r = await svc.start(audio: _audio);
      s = r.session;
      if (s == null) {
        if (mounted) {
          setState(() {
            _manual = true;
            _error = r.error == 'denied'
                ? (fa ? 'اجازهٔ ضبط صفحه داده نشد.' : 'Screen capture permission was denied.')
                : r.error == 'no_network'
                    ? (fa ? 'گوشی به شبکه وصل نیست.' : 'The phone is not on a network.')
                    : (fa ? 'شروع بازتاب ممکن نشد (${r.error}).' : 'Could not start mirroring (${r.error}).');
          });
        }
        return null;
      }
      _watch();
    }
    return s.url;
  }

  /// بعد از باز شدن مرورگر تلویزیون، واقعاً منتظر می‌مانیم تا تلویزیون به جریان تصویر وصل شود.
  Future<TvConnectResult> _verify(TvConnectResult r) async {
    if (r.ok && _pool) {
      if (mounted) setState(() => _status = _fa ? 'منتظر باز شدن میز بیلیارد روی تلویزیون…' : 'Waiting for the pool table to open on the TV…');
      for (var i = 0; i < 20; i++) {
        if (GameCastServer.instance.tvConnected) {
          return TvConnectResult(true, _fa ? 'وصل شد؛ میز بیلیارد روی تلویزیون است. گوشی‌های دیگر آدرس دسته را باز کنند.' : 'Connected — the pool table is on the TV. Other phones open the controller address.');
        }
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      return TvConnectResult(
        false,
        _fa ? 'مرورگر تلویزیون باز شد اما هنوز صفحهٔ بیلیارد وصل نشد. آدرس زیر را در مرورگر تلویزیون باز کنید.' : 'The TV browser opened but the pool page has not connected yet. Open the address below in the TV browser.',
        needsManual: true,
      );
    }
    if (!r.ok || !_mirror) return r;
    if (mounted) setState(() => _status = _fa ? 'منتظر دریافت تصویر توسط تلویزیون…' : 'Waiting for the TV to receive the picture…');
    for (var i = 0; i < 20; i++) {
      if (await ScreenMirrorService.instance.clients() > 0) {
        return TvConnectResult(true, _fa ? 'وصل شد؛ صفحهٔ گوشی روی تلویزیون پخش می‌شود.' : 'Connected — your phone screen is now on the TV.');
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    return TvConnectResult(
      false,
      _fa ? 'مرورگر تلویزیون باز شد اما هنوز تصویری دریافت نکرد. آدرس زیر را در مرورگر تلویزیون باز کنید.' : 'The TV browser opened but did not receive the picture yet. Open the address below in the TV browser.',
      needsManual: true,
    );
  }

  /// گوشی خودش هات‌اسپات است؟ (اینترفیس ap / swlan / wlan1 با آدرس خصوصی)
  Future<bool> _isHotspot() async {
    try {
      final ifs = await NetworkInterface.list(type: InternetAddressType.IPv4, includeLoopback: false);
      for (final i in ifs) {
        final n = i.name.toLowerCase();
        if (!(n.startsWith('ap') || n.contains('swlan') || n.contains('softap') || n == 'wlan1')) continue;
        for (final a in i.addresses) {
          final ip = a.address;
          if (ip.startsWith('192.168.') || ip.startsWith('10.') || ip.startsWith('172.')) return true;
        }
      }
    } catch (_) {}
    return false;
  }

  Future<void> _prepare() async {
    try {
      final p2p = await _sys.invokeMethod<bool>('wifiDirect');
      if (mounted && p2p == false) setState(() => _miracast = false);
    } catch (_) {}
    try {
      final r = await _sys.invokeMethod<Map<dynamic, dynamic>>('wifiInfo');
      final freq = (r?['freq'] as num?)?.toInt() ?? 0;
      var on = r?['connected'] == true;
      var hot = false;
      if (!on) {
        hot = await _isHotspot();
        on = hot;
      }
      if (mounted) {
        setState(() {
          _onWifi = on;
          _hotspot = hot;
          _band = !on || hot || freq <= 0 ? '' : (freq >= 4900 ? '5 GHz' : '2.4 GHz');
        });
      }
    } catch (_) {}
    final base = await TvCastServer.instance.start();
    if (mounted) setState(() => _url = base == null ? null : '$base/tv');
    if (_onWifi) _search();
  }

  Future<void> _search() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _searched = false;
      _manual = false;
      _connected = false;
      _error = '';
      _status = _fa ? 'در حال جستجو…' : 'Searching…';
      _tvs = const [];
    });
    final r = await TvConnectService.instance.search(
      brand: _brand,
      onFound: (l) {
        if (mounted) setState(() => _tvs = l);
      },
    );
    if (!mounted) return;
    setState(() {
      _tvs = r;
      _busy = false;
      _searched = true;
      _status = '';
    });
  }

  Future<String?> _askPin() async {
    final c = TextEditingController();
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: gPanel,
        title: Text(_fa ? 'کد PIN تلویزیون سونی' : 'Sony TV PIN', style: const TextStyle(color: gGold, fontWeight: FontWeight.w900)),
        content: TextField(
          controller: c,
          keyboardType: TextInputType.number,
          autofocus: true,
          style: const TextStyle(color: Colors.white, fontSize: 22, letterSpacing: 6),
          decoration: InputDecoration(hintText: _fa ? 'کدِ نمایش‌داده‌شده روی تلویزیون' : 'Code shown on the TV', hintStyle: const TextStyle(color: gMuted, fontSize: 13, letterSpacing: 0)),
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
    return r;
  }

  void _done(TvConnectResult r) {
    if (!mounted) return;
    setState(() {
      _busy = false;
      _status = '';
      _connected = r.ok;
      _manual = !r.ok;
      _error = r.ok ? r.message : r.message;
    });
  }

  Future<void> _connect(FoundTv tv) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _connected = false;
      _manual = false;
      _error = '';
      _status = _fa ? 'در حال اتصال به ${tv.name}…' : 'Connecting to ${tv.name}…';
    });
    final url = await _targetUrl();
    if (url == null) {
      if (mounted) setState(() => _busy = false);
      return;
    }
    final r = await TvConnectService.instance.connect(tv, url, status: (s) {
      if (mounted) setState(() => _status = s);
    }, askPin: _askPin);
    _done(await _verify(r));
  }

  Future<void> _connectAny() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _connected = false;
      _manual = false;
      _error = '';
      _tvs = const [];
      _searched = false;
    });
    final url = await _targetUrl();
    if (url == null) {
      if (mounted) setState(() => _busy = false);
      return;
    }
    final r = await TvConnectService.instance.connectAny(
      url,
      status: (s) {
        if (mounted) setState(() => _status = s);
      },
      askPin: _askPin,
      onFound: (l) {
        if (mounted) setState(() => _tvs = l);
      },
    );
    if (mounted) _searched = true;
    _done(await _verify(r));
  }

  Future<void> _openSystem() async {
    String? r;
    try {
      r = await _sys.invokeMethod<String>('openCastSettings');
    } catch (_) {}
    if (!mounted) return;
    if (r != 'cast') {
      gToast(context, _fa ? 'از پردهٔ بالای گوشی گزینهٔ Cast / Smart View / Screen Cast را بزنید.' : 'Use Cast / Smart View / Screen Cast from the quick settings panel.');
    } else {
      gToast(
        context,
        _fa
            ? 'اگر پنجرهٔ «اتصال به آخرین دستگاه» ماند: «لغو» را بزنید، Miracast را روشن کنید و نام تلویزیون (مثلاً SMART TV_3524) را از لیست انتخاب کنید.'
            : 'If a "Connecting to last used device" dialog appears: tap Cancel, turn Miracast on and pick your TV (e.g. SMART TV_3524) from the list.',
      );
    }
  }

  String _kindLabel(FoundTv t) {
    final b = TvBrands.detect(t);
    final brand = b.id == 'other' ? '' : '${_fa ? b.fa : b.en} · ';
    switch (t.kind) {
      case 'chromecast':
        return '${brand}Google Cast';
      case 'androidtv':
        return '${brand}Android TV';
      case 'airplay':
        return '${brand}AirPlay';
      case 'miracast':
        return '${brand}Miracast';
      case 'roku':
        return '${brand}Roku';
      case 'samsung':
        return '${brand}Tizen';
      case 'lg':
        return '${brand}webOS';
      case 'dlna':
        return '${brand}DLNA';
      default:
        return '$brand${_fa ? 'تلویزیون' : 'TV'}';
    }
  }

  @override
  Widget build(BuildContext context) {
    final fa = _fa;
    final maxH = MediaQuery.of(context).size.height * .9;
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
                  Expanded(child: Text(fa ? 'جستجوی تلویزیون' : 'Find a TV', style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 18))),
                  if (_busy)
                    const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: gGold))
                  else
                    IconButton(onPressed: _search, icon: const Icon(Icons.refresh_rounded, color: gGold), tooltip: fa ? 'جستجوی دوباره' : 'Search again'),
                ],
              ),
              _networkBanner(),
              const SizedBox(height: 10),
              if (_miracast) ...[
              FilledButton.tonalIcon(
                onPressed: _openSystem,
                style: FilledButton.styleFrom(
                  backgroundColor: gTeal.withValues(alpha: .18),
                  foregroundColor: gTeal,
                  side: const BorderSide(color: gTeal),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                icon: const Icon(Icons.cast_connected_rounded),
                label: Text(
                  fa ? 'میرکست سریع (مثل بازتاب خود گوشی)' : 'Quick Miracast (same as the phone’s own mirroring)',
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  fa ? 'اول روی تلویزیون «Screen Share / Screen Mirroring» را روشن کن، بعد این دکمه را بزن و نام تلویزیون را انتخاب کن.' : 'Turn on Screen Share / Screen Mirroring on the TV first, then tap this and pick the TV.',
                  style: const TextStyle(color: gMuted, fontSize: 11.5, height: 1.6),
                ),
              ),
              ] else
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: gTeal.withValues(alpha: .10), borderRadius: BorderRadius.circular(12), border: Border.all(color: gTeal)),
                child: Text(
                  fa ? 'این گوشی میرکست ندارد، ولی مشکلی نیست: بازتاب داخل برنامه روی همین گوشی کار می‌کند. فقط وای‌فای کافی است.' : 'This phone has no Miracast — that is fine: the in-app mirroring works with Wi‑Fi only.',
                  style: const TextStyle(color: Colors.white, fontSize: 12.5, height: 1.6),
                ),
              ),
              const SizedBox(height: 12),
              _poolCard(),
              if (!_pool) _mirrorCard(),
              const SizedBox(height: 10),
              _universalButton(),
              const SizedBox(height: 14),
              Text(fa ? 'یا برند تلویزیون را انتخاب کنید:' : 'Or pick the TV brand:', style: const TextStyle(color: gMuted, fontSize: 12.5)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final b in TvBrands.all) _brandChip(b),
                ],
              ),
              if (_brand != null) ...[
                const SizedBox(height: 8),
                Text(fa ? 'پروفایل ${_brand!.fa}: ${_brand!.bandsFa}' : '${_brand!.en} profile: ${_brand!.bandsEn}', style: const TextStyle(color: gMuted, fontSize: 11.5, height: 1.6)),
              ],
              const SizedBox(height: 12),
              _results(),
              if (_status.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(_status, style: const TextStyle(color: gSky, fontSize: 13, height: 1.6)),
              ],
              if (_connected) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: gTeal.withValues(alpha: .12), borderRadius: BorderRadius.circular(14), border: Border.all(color: gTeal)),
                  child: Row(children: [
                    const Icon(Icons.check_circle_rounded, color: gTeal),
                    const SizedBox(width: 10),
                    Expanded(child: Text(_error, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700))),
                  ]),
                ),
              ],
              if (_manual) _manualPanel(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _brandChip(TvBrand b) {
    final sel = _brand?.id == b.id;
    final r = BorderRadius.circular(12);
    return Opacity(
      opacity: _busy && !sel ? .55 : 1,
      child: Material(
        color: sel ? gGold : const Color(0xFF16384F),
        borderRadius: r,
        child: InkWell(
          borderRadius: r,
          onTap: _busy
              ? null
              : () {
                  setState(() => _brand = sel ? null : b);
                  _search();
                },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(borderRadius: r, border: Border.all(color: sel ? gGold : gLine)),
            child: Text(
              _fa ? b.fa : b.en,
              style: TextStyle(color: sel ? Colors.black : Colors.white, fontWeight: FontWeight.w800, fontSize: 13),
            ),
          ),
        ),
      ),
    );
  }

  Widget _networkBanner() {
    final fa = _fa;
    if (!_onWifi) {
      return Container(
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Colors.redAccent.withValues(alpha: .12), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.redAccent)),
        child: Text(
          fa
              ? 'گوشی به وای‌فای وصل نیست (فقط اینترنت همراه). گوشی و تلویزیون باید به یک مودم/هات‌اسپات وصل باشند، وگرنه هیچ تلویزیونی پیدا نمی‌شود.'
              : 'The phone is not on Wi‑Fi (mobile data only). Phone and TV must share the same router/hotspot or no TV can be found.',
          style: const TextStyle(color: Colors.white, fontSize: 12.5, height: 1.6),
        ),
      );
    }
    if (_hotspot) {
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          fa
              ? 'گوشی هات‌اسپات است. تلویزیون باید به همین هات‌اسپات وصل باشد (نه به مودم دیگر).'
              : 'This phone is the hotspot. The TV must be connected to this hotspot (not another router).',
          style: const TextStyle(color: gMuted, fontSize: 12, height: 1.6),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        fa
            ? 'وای‌فای گوشی: ${_band.isEmpty ? 'وصل' : _band}. گوشی و تلویزیون باید روی یک شبکه باشند؛ اگر تلویزیون ۵ گیگاهرتز را توصیه می‌کند گوشی را هم به ۵ گیگاهرتز وصل کنید.'
            : 'Phone Wi‑Fi: ${_band.isEmpty ? 'connected' : _band}. Phone and TV must be on the same network; if the TV recommends 5 GHz, use 5 GHz on the phone too.',
        style: const TextStyle(color: gMuted, fontSize: 12, height: 1.6),
      ),
    );
  }

  Widget _mirrorCard() {
    final fa = _fa;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: .05), borderRadius: BorderRadius.circular(14), border: Border.all(color: _mirrorOn ? gTeal : gLine)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.screen_share_rounded, color: gGold),
              const SizedBox(width: 10),
              Expanded(
                child: Text(fa ? 'بازتاب صفحهٔ گوشی روی تلویزیون' : 'Mirror the phone screen on the TV', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13.5)),
              ),
              Switch(value: _mirror, activeColor: gGold, onChanged: _busy ? null : (v) => setState(() => _mirror = v)),
            ],
          ),
          if (_mirror)
            InkWell(
              onTap: _busy || _mirrorOn ? null : () => setState(() => _audio = !_audio),
              child: Row(
                children: [
                  Checkbox(value: _audio, activeColor: gGold, checkColor: Colors.black, onChanged: _busy || _mirrorOn ? null : (v) => setState(() => _audio = v ?? true)),
                  Expanded(child: Text(fa ? 'صدای گوشی هم پخش شود (اندروید ۱۰ به بالا)' : 'Also stream phone audio (Android 10+)', style: const TextStyle(color: gMuted, fontSize: 12))),
                ],
              ),
            ),
          Text(
            _mirror
                ? (fa ? 'تلویزیون‌های ال‌جی، سامسونگ و سونی خودکار وصل می‌شوند. بقیه: آدرس نمایش‌داده‌شده را در مرورگر تلویزیون باز کنید.' : 'LG, Samsung and Sony TVs connect automatically. Others: open the shown address in the TV browser.')
                : (fa ? 'خاموش: فقط صفحهٔ بازی روی تلویزیون باز می‌شود.' : 'Off: only the game page opens on the TV.'),
            style: const TextStyle(color: gMuted, fontSize: 11.5, height: 1.6),
          ),
          if (_mirrorOn) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.circle, size: 11, color: _clients > 0 ? gTeal : Colors.orangeAccent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _clients > 0
                        ? (fa ? 'متصل — $_clients دستگاه در حال دریافت تصویر' : 'Connected — $_clients device(s) receiving')
                        : (fa ? 'بازتاب روشن است؛ منتظر اتصال تلویزیون…' : 'Mirroring is on; waiting for a TV…'),
                    style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                ),
                TextButton(
                  onPressed: () async {
                    await ScreenMirrorService.instance.stop();
                    if (mounted) setState(() {
                      _mirrorOn = false;
                      _clients = 0;
                      _connected = false;
                    });
                  },
                  child: Text(fa ? 'قطع اتصال' : 'Disconnect', style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w900)),
                ),
              ],
            ),
            if (_clients == 0) _shortAccess(),
          ],
        ],
      ),
    );
  }

  Widget _poolCard() {
    final fa = _fa;
    final padUrl = _poolBase == null ? null : '$_poolBase/billiards-pad.html';
    return Container(
      margin: EdgeInsets.only(bottom: _pool ? 10 : 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: .05), borderRadius: BorderRadius.circular(14), border: Border.all(color: _pool ? gTeal : gLine)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.sports_esports_rounded, color: gGold),
              const SizedBox(width: 10),
              Expanded(
                child: Text(fa ? 'بیلیارد روی تلویزیون (دستهٔ گوشی‌ها)' : 'Pool on the TV (phones as controllers)', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13.5)),
              ),
              Switch(
                value: _pool,
                activeColor: gGold,
                onChanged: _busy
                    ? null
                    : (v) => setState(() {
                          if (v) {
                            _mirrorPrev = _mirror;
                            _mirror = false;
                          } else {
                            _mirror = _mirrorPrev;
                          }
                          _pool = v;
                          _connected = false;
                          _manual = false;
                          _error = '';
                        }),
              ),
            ],
          ),
          Text(
            _pool
                ? (fa
                    ? 'میز و فیزیک روی تلویزیون اجرا می‌شود و تا ۴ نفر با گوشی خودشان نشانه می‌گیرند و ضربه می‌زنند. بعد از «کلید همگانی» یا انتخاب تلویزیون، میز روی تلویزیون باز می‌شود. اینترنت لازم نیست.'
                    : 'The table and physics run on the TV; up to 4 people aim and shoot from their own phones. Connect the TV below and the table opens. No internet needed.')
                : (fa ? 'روشن کنید تا بیلیارد روی تلویزیون بازی شود و گوشی‌ها دسته باشند (به‌جای بازتاب صفحه).' : 'Turn on to play pool on the TV with phones as controllers (instead of mirroring).'),
            style: const TextStyle(color: gMuted, fontSize: 11.5, height: 1.6),
          ),
          if (_pool && _poolOn) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.circle, size: 11, color: _gcTv ? gTeal : Colors.orangeAccent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _gcTv
                        ? (fa ? 'تلویزیون وصل است — $_gcPlayers بازیکن وارد شده' : 'TV connected — $_gcPlayers player(s) joined')
                        : (fa ? 'سرور روشن است؛ منتظر باز شدن صفحه روی تلویزیون…' : 'Server is on; waiting for the TV page…'),
                    style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                ),
                TextButton(
                  onPressed: () async {
                    await GameCastServer.instance.stop();
                    if (mounted) {
                      setState(() {
                        _poolOn = false;
                        _gcTv = false;
                        _gcPlayers = 0;
                        _connected = false;
                      });
                    }
                  },
                  child: Text(fa ? 'قطع' : 'Stop', style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w900)),
                ),
              ],
            ),
            if (padUrl != null) ...[
              Text(fa ? 'آدرس دسته برای گوشی‌ها (همین گوشی هم می‌تواند وارد شود):' : 'Controller address for phones (this phone can join too):', style: const TextStyle(color: gMuted, fontSize: 11.5, height: 1.6)),
              Row(
                children: [
                  Expanded(child: SelectableText(padUrl, textDirection: TextDirection.ltr, style: const TextStyle(color: gSky, fontWeight: FontWeight.w800, fontSize: 12.5))),
                  IconButton(
                    icon: const Icon(Icons.copy_rounded, color: gGold, size: 20),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: padUrl));
                      gToast(context, fa ? 'کپی شد' : 'Copied');
                    },
                  ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _universalButton() {
    final fa = _fa;
    return FilledButton.icon(
      onPressed: _busy ? null : _connectAny,
      style: FilledButton.styleFrom(backgroundColor: gGold, foregroundColor: Colors.black, padding: const EdgeInsets.symmetric(vertical: 15)),
      icon: const Icon(Icons.key_rounded),
      label: Text(fa ? 'کلید همگانی — اتصال به هر تلویزیون' : 'Universal key — connect to any TV', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
    );
  }

  Widget _results() {
    final fa = _fa;
    if (_tvs.isEmpty) {
      if (_busy) return const SizedBox.shrink();
      if (!_searched) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Text(
          _brand == null
              ? (fa ? 'تلویزیونی پیدا نشد. تلویزیون را روشن کنید و به همان وای‌فای وصل باشد؛ یا روش دستی را بزنید.' : 'No TV found. Turn the TV on, join the same Wi‑Fi, or use the manual method.')
              : (fa ? 'تلویزیون ${_brand!.fa} پیدا نشد. «کلید همگانی» را امتحان کنید.' : 'No ${_brand!.en} TV found. Try the universal key.'),
          textAlign: TextAlign.center,
          style: const TextStyle(color: gMuted, height: 1.6),
        ),
      );
    }
    return Column(
      children: [
        for (final t in _tvs)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: Colors.white.withValues(alpha: .06),
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: _busy ? null : () => (t.kind == 'miracast' || t.ip == null) ? _openSystem() : _connect(t),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Icon(t.kind == 'miracast' ? Icons.cast_connected_rounded : Icons.tv_rounded, color: gGold),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(t.name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 2),
                            Text('${_kindLabel(t)}${t.ip != null ? '  •  ${t.ip}' : ''}', style: const TextStyle(color: gMuted, fontSize: 11.5)),
                          ],
                        ),
                      ),
                      Text(t.kind == 'miracast' ? (fa ? 'میرکست' : 'Miracast') : (fa ? 'اتصال' : 'Connect'), style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 12.5)),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// آدرس کوتاه + کد ۶ رقمی برای تلویزیونی که خودکار باز نمی‌شود (فقط تایپ با کنترل).
  Widget _shortAccess() {
    final ss = ScreenMirrorService.instance.session;
    if (_pool || ss == null || ss.address.isEmpty) return const SizedBox.shrink();
    final fa = _fa;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            fa ? 'تلویزیون خودکار باز نشد؟ در مرورگر تلویزیون این آدرس را بزنید و کد را وارد کنید:' : 'TV did not open by itself? Type this address in the TV browser and enter the code:',
            style: const TextStyle(color: gMuted, fontSize: 11.5, height: 1.6),
          ),
          const SizedBox(height: 4),
          SelectableText(ss.address, textDirection: TextDirection.ltr, textAlign: TextAlign.center, style: const TextStyle(color: gSky, fontWeight: FontWeight.w900, fontSize: 17)),
          SelectableText(fa ? 'کد: ${ss.code}' : 'Code: ${ss.code}', textAlign: TextAlign.center, style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 22, letterSpacing: 3)),
        ],
      ),
    );
  }

  Widget _manualPanel() {
    final fa = _fa;
    final url = _pool ? (_poolBase == null ? null : '$_poolBase/billiards.html') : ((_mirror ? ScreenMirrorService.instance.session?.url : null) ?? _url);
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: .05), borderRadius: BorderRadius.circular(14), border: Border.all(color: gLine)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error.isNotEmpty) Text(_error, style: const TextStyle(color: Colors.orangeAccent, fontSize: 12.5, height: 1.6)),
          const SizedBox(height: 6),
          Text(
            fa ? 'اتصال خودکار ممکن نشد. دو راه دستی: ۱) میرکست/Cast گوشی (دکمهٔ بالا)؛ ۲) این آدرس را در مرورگر تلویزیون باز کنید:' : 'Auto-connect failed. Manual options: 1) phone Miracast/Cast (top button); 2) open this address in the TV browser:',
            style: const TextStyle(color: gMuted, fontSize: 12, height: 1.6),
          ),
          if (url != null)
            Row(
              children: [
                Expanded(child: SelectableText(url, textDirection: TextDirection.ltr, style: const TextStyle(color: gSky, fontWeight: FontWeight.w800))),
                IconButton(
                  icon: const Icon(Icons.copy_rounded, color: gGold, size: 20),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: url));
                    gToast(context, fa ? 'کپی شد' : 'Copied');
                  },
                ),
              ],
            ),
          _shortAccess(),
        ],
      ),
    );
  }
}
