import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
  bool _onWifi = true;
  bool _hotspot = false;
  String _band = '';

  bool get _fa => GameT.fa;

  @override
  void initState() {
    super.initState();
    _prepare();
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
    final url = _url;
    if (url == null) {
      setState(() {
        _manual = true;
        _error = _fa ? 'گوشی به شبکه وصل نیست.' : 'The phone is not on a network.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _connected = false;
      _manual = false;
      _error = '';
      _status = _fa ? 'در حال اتصال به ${tv.name}…' : 'Connecting to ${tv.name}…';
    });
    final r = await TvConnectService.instance.connect(tv, url, status: (s) {
      if (mounted) setState(() => _status = s);
    }, askPin: _askPin);
    _done(r);
  }

  Future<void> _connectAny() async {
    if (_busy) return;
    final url = _url;
    if (url == null) {
      setState(() {
        _manual = true;
        _error = _fa ? 'گوشی به شبکه وصل نیست.' : 'The phone is not on a network.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _connected = false;
      _manual = false;
      _error = '';
      _tvs = const [];
      _searched = false;
    });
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
    _done(r);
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
              const SizedBox(height: 12),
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
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _openSystem,
                style: OutlinedButton.styleFrom(foregroundColor: gGold, side: const BorderSide(color: gGold), padding: const EdgeInsets.symmetric(vertical: 13)),
                icon: const Icon(Icons.cast_rounded),
                label: Text(fa ? 'میرکست / Cast گوشی (روش دستی)' : 'Phone Miracast / Cast (manual)', style: const TextStyle(fontWeight: FontWeight.w900)),
              ),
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

  Widget _manualPanel() {
    final fa = _fa;
    final url = _url;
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
            fa ? 'اتصال خودکار ممکن نشد. دو راه دستی: ۱) میرکست/Cast گوشی (دکمهٔ پایین)؛ ۲) این آدرس را در مرورگر تلویزیون باز کنید:' : 'Auto-connect failed. Manual options: 1) phone Miracast/Cast (button below); 2) open this address in the TV browser:',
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
        ],
      ),
    );
  }
}
