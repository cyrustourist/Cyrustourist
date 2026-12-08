import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../groups/group_ui.dart';
import 'game_texts.dart';
import 'tv_channels_page.dart';

const MethodChannel _radio = MethodChannel('cyrus/radio');

String _tr(String fa, String en) => GameT.fa ? fa : en;

/// کارت «رادیو چندموج» زیر کارت نمایش روی تلویزیون.
class RadioCard extends StatelessWidget {
  const RadioCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: gPanel,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RadioPage())),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: gGold, width: 1.5),
          ),
          child: Row(
            children: [
              const SizedBox(width: 92, height: 70, child: Center(child: Text('📻', style: TextStyle(fontSize: 52)))),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_tr('تلویزیون و رادیو', 'TV & Radio'), style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 16)),
                    const SizedBox(height: 4),
                    Text(_tr('تلویزیون اینترنتی و رادیوهای جهان', 'Internet TV and world radio'),
                        style: const TextStyle(color: gMuted, fontSize: 12, height: 1.5)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_left_rounded, color: gGold),
            ],
          ),
        ),
      ),
    );
  }
}

class RadioStation {
  const RadioStation(this.name, this.url, this.country, this.codec, this.bitrate);

  final String name, url, country, codec;
  final int bitrate;

  static RadioStation fromJson(Map<String, dynamic> j) => RadioStation(
        '${j['name'] ?? ''}'.trim(),
        '${j['url_resolved'] ?? j['url'] ?? ''}',
        '${j['country'] ?? ''}',
        '${j['codec'] ?? ''}',
        (j['bitrate'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {'name': name, 'url': url, 'country': country, 'codec': codec, 'bitrate': bitrate};

  String get info => [country, codec, if (bitrate > 0) '$bitrate kbps'].where((e) => e.isNotEmpty).join(' • ');
}

class RadioPage extends StatefulWidget {
  const RadioPage({super.key});

  @override
  State<RadioPage> createState() => _RadioPageState();
}

class _RadioPageState extends State<RadioPage> {
  static const _favKey = 'radio_favorites_v1';
  // فهرست آزاد radio-browser.info (بدون کلید)؛ چند آینه برای وقتی یکی در دسترس نیست.
  static const _mirrors = [
    'de1.api.radio-browser.info',
    'de2.api.radio-browser.info',
    'fi1.api.radio-browser.info',
    'at1.api.radio-browser.info',
    'all.api.radio-browser.info',
  ];
  static const _bands = ['Internet', 'FM', 'AM', 'SW', 'LW', 'DAB+'];

  final _search = TextEditingController();
  String _band = 'Internet';
  String _country = 'IR';
  List<RadioStation> _list = const [];
  List<RadioStation> _favs = [];
  List<String> _usb = const [];
  String _headset = 'none';
  bool _loading = false;
  bool _showFavs = false;
  String? _error;
  String _state = 'stopped', _url = '', _name = '';
  Timer? _timer;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _loadFavs();
    _load();
    _poll();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _poll());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _poll() async {
    try {
      final m = await _radio.invokeMapMethod<String, dynamic>('status');
      if (!mounted || m == null) return;
      final s = '${m['state']}', u = '${m['url']}', n = '${m['name']}';
      if (s != _state || u != _url) {
        setState(() {
          _state = s;
          _url = u;
          _name = n;
        });
      }
    } catch (_) {}
  }

  Future<void> _loadFavs() async {
    final p = await SharedPreferences.getInstance();
    final out = <RadioStation>[];
    for (final s in p.getStringList(_favKey) ?? const <String>[]) {
      try {
        out.add(RadioStation.fromJson(jsonDecode(s) as Map<String, dynamic>));
      } catch (_) {}
    }
    if (mounted) setState(() => _favs = out);
  }

  Future<void> _toggleFav(RadioStation s) async {
    setState(() {
      final i = _favs.indexWhere((f) => f.url == s.url);
      i >= 0 ? _favs.removeAt(i) : _favs.add(s);
    });
    final p = await SharedPreferences.getInstance();
    await p.setStringList(_favKey, _favs.map((f) => jsonEncode(f.toJson())).toList());
  }

  Future<List<RadioStation>> _fetch(String host, Map<String, String> query) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final req = await client.getUrl(Uri.https(host, '/json/stations/search', query));
      req.headers.set(HttpHeaders.userAgentHeader, 'CyrusTourist/7.2');
      final res = await req.close().timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) throw HttpException('${res.statusCode}');
      final body = await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 15));
      return (jsonDecode(body) as List)
          .map((e) => RadioStation.fromJson(e as Map<String, dynamic>))
          .where((s) => s.name.isNotEmpty && s.url.startsWith('https://'))
          .toList();
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _load() async {
    final id = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    final name = _search.text.trim();
    final query = {
      if (name.isNotEmpty) 'name': name,
      if (_country.isNotEmpty) 'countrycode': _country,
      'is_https': 'true',
      'hidebroken': 'true',
      'order': 'clickcount',
      'reverse': 'true',
      'limit': '100',
    };
    for (final host in _mirrors) {
      try {
        final r = await _fetch(host, query);
        if (!mounted || id != _request) return;
        setState(() {
          _list = r;
          _loading = false;
        });
        return;
      } catch (_) {}
    }
    if (!mounted || id != _request) return;
    setState(() {
      _loading = false;
      _error = _tr('فهرست ایستگاه‌ها دریافت نشد. اینترنت را بررسی کنید یا با شبکهٔ دیگری دوباره تلاش کنید.', 'Could not load stations. Check your internet or try another network.');
    });
  }

  Future<void> _toggle(RadioStation s) async {
    final playing = s.url == _url && _state != 'error' && _state != 'stopped';
    try {
      if (playing) {
        await _radio.invokeMethod('stop');
      } else {
        await _radio.invokeMethod('play', {'url': s.url, 'name': s.name});
      }
    } catch (_) {
      if (mounted) gToast(context, _tr('پخش در این دستگاه شروع نشد.', 'Playback could not start.'));
    }
    _poll();
  }

  Future<void> _selectBand(String b) async {
    setState(() => _band = b);
    if (b == 'Internet') return;
    List<String> found = const [];
    try {
      found = await _radio.invokeListMethod<String>('usbDevices') ?? const [];
    } catch (_) {}
    var headset = 'none';
    try {
      headset = await _radio.invokeMethod<String>('headset') ?? 'none';
    } catch (_) {}
    if (mounted) {
      setState(() {
        _usb = found;
        _headset = headset;
      });
    }
  }

  Future<void> _openFm() async {
    var ok = false;
    try {
      await _radio.invokeMethod('stop');
      ok = await _radio.invokeMethod<bool>('openFm') ?? false;
    } catch (_) {}
    if (!ok && mounted) {
      gToast(context, _tr('برنامهٔ رادیو FM روی این گوشی پیدا نشد.', 'No FM radio app found on this phone.'));
    }
  }

  Widget _fmPanel() {
    final headset = {
          'jack': _tr('هندزفری ۳٫۵ میلی‌متری وصل است ✓', '3.5 mm headphones connected ✓'),
          'usb': _tr('هندزفری تایپ‌سی (USB) وصل است ✓ ممکن است برای آنتن FM کار نکند.', 'USB-C headphones connected ✓ They may not work as an FM antenna.'),
        }[_headset] ??
        _tr('هندزفری سیمی وصل نیست. آن را وصل کنید (نقش آنتن دارد).', 'No wired headphones. Plug them in (they act as the antenna).');
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Icon(Icons.headphones_rounded, color: gGold, size: 56),
        const SizedBox(height: 14),
        Text(headset, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, height: 1.8)),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: _openFm,
          style: FilledButton.styleFrom(backgroundColor: gGold, foregroundColor: Colors.black, padding: const EdgeInsets.symmetric(vertical: 14)),
          icon: const Icon(Icons.radio_rounded),
          label: Text(_tr('باز کردن رادیو FM گوشی', 'Open phone FM radio')),
        ),
        const SizedBox(height: 14),
        Text(
          _tr('جستجوی موج در برنامهٔ رادیوی خود گوشی انجام می‌شود. اگر گوشی تراشه یا برنامهٔ FM نداشته باشد، با هندزفری هم رادیو دریافت نمی‌شود.',
              'Tuning happens in the phone\'s own radio app. Without an FM chip or app, headphones alone cannot receive radio.'),
          textAlign: TextAlign.center,
          style: const TextStyle(color: gMuted, height: 1.8),
        ),
        TextButton.icon(
          onPressed: () => _selectBand(_band),
          icon: const Icon(Icons.refresh_rounded, color: gGold),
          label: Text(_tr('بررسی دوباره', 'Check again'), style: const TextStyle(color: gGold)),
        ),
      ],
    );
  }

  Widget _hardwareNotice() {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Icon(Icons.usb_off_rounded, color: gGold, size: 56),
        const SizedBox(height: 14),
        Text(_tr('باند $_band غیرفعال است', '$_band is disabled'),
            textAlign: TextAlign.center, style: const TextStyle(color: gGold, fontSize: 18, fontWeight: FontWeight.w900)),
        const SizedBox(height: 10),
        Text(
          _tr('دریافت امواج واقعی به گیرنده‌ی سخت‌افزاری و درایور آن نیاز دارد. این نسخه هنوز درایور گیرنده ندارد. سیم هندزفری یا آنتن به‌تنهایی گیرنده نیست.',
              'Real reception needs a hardware receiver and its driver. This version has no receiver driver yet. A headphone wire or antenna alone is not a receiver.'),
          textAlign: TextAlign.center,
          style: const TextStyle(color: gMuted, height: 1.8),
        ),
        const SizedBox(height: 18),
        Text(
          _usb.isEmpty
              ? _tr('هیچ دستگاه USB متصل نیست.', 'No USB device connected.')
              : '${_tr('دستگاه‌های USB متصل:', 'Connected USB devices:')}\n${_usb.join('\n')}',
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white, height: 1.8),
        ),
        TextButton.icon(
          onPressed: () => _selectBand(_band),
          icon: const Icon(Icons.refresh_rounded, color: gGold),
          label: Text(_tr('بررسی دوباره', 'Check again'), style: const TextStyle(color: gGold)),
        ),
      ],
    );
  }

  Widget _stations() {
    final items = _showFavs ? _favs : _list;
    return Column(
      children: [
        if (!_showFavs)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _search,
                    style: const TextStyle(color: Colors.white),
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _load(),
                    decoration: InputDecoration(
                      hintText: _tr('نام ایستگاه…', 'Station name…'),
                      hintStyle: const TextStyle(color: gMuted),
                      prefixIcon: const Icon(Icons.search_rounded, color: gGold),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                DropdownButton<String>(
                  value: _country,
                  dropdownColor: gPanel,
                  style: const TextStyle(color: Colors.white),
                  items: [
                    for (final c in const [
                      ['IR', 'ایران', 'Iran'],
                      ['', 'همه', 'World'],
                      ['TR', 'ترکیه', 'Turkey'],
                      ['AE', 'امارات', 'UAE'],
                      ['DE', 'آلمان', 'Germany'],
                      ['FR', 'فرانسه', 'France'],
                      ['GB', 'بریتانیا', 'UK'],
                      ['US', 'آمریکا', 'USA'],
                    ])
                      DropdownMenuItem(value: c[0], child: Text(_tr(c[1], c[2]))),
                  ],
                  onChanged: (v) {
                    _country = v ?? '';
                    _load();
                  },
                ),
              ],
            ),
          ),
        Expanded(
          child: !_showFavs && _loading
              ? const Center(child: CircularProgressIndicator(color: gGold))
              : items.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _showFavs ? _tr('هنوز ایستگاهی ذخیره نکرده‌اید.', 'No favorites yet.') : _error ?? _tr('ایستگاهی پیدا نشد.', 'No stations found.'),
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: gMuted),
                            ),
                            if (!_showFavs) TextButton(onPressed: _load, child: Text(_tr('تلاش دوباره', 'Retry'), style: const TextStyle(color: gGold))),
                          ],
                        ),
                      ),
                    )
                  : ListView.builder(
                      itemCount: items.length,
                      itemBuilder: (_, i) {
                        final s = items[i];
                        final active = s.url == _url && (_state == 'playing' || _state == 'loading');
                        final fav = _favs.any((f) => f.url == s.url);
                        return ListTile(
                          onTap: () => _toggle(s),
                          leading: Icon(active ? Icons.stop_circle_rounded : Icons.play_circle_rounded, color: active ? gTeal : gGold, size: 36),
                          title: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                          subtitle: Text(s.info, style: const TextStyle(color: gMuted, fontSize: 12)),
                          trailing: IconButton(
                            onPressed: () => _toggleFav(s),
                            icon: Icon(fav ? Icons.favorite_rounded : Icons.favorite_border_rounded, color: gGold),
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final stateText = {
          'loading': _tr('در حال اتصال…', 'Connecting…'),
          'playing': _tr('در حال پخش', 'Playing'),
          'error': _tr('این ایستگاه پخش نشد', 'This station failed'),
        }[_state] ??
        '';
    return Scaffold(
      backgroundColor: gBg,
      appBar: AppBar(
        backgroundColor: gBg,
        foregroundColor: gGold,
        title: Text(_tr('تلویزیون و رادیو', 'TV & Radio')),
        actions: [
          IconButton(
            tooltip: _tr('تلویزیون', 'TV'),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const TvChannelsPage())),
            icon: const Icon(Icons.live_tv_rounded),
          ),
          IconButton(
            tooltip: _tr('علاقه‌مندی‌ها', 'Favorites'),
            onPressed: () => setState(() {
              _showFavs = !_showFavs;
              _band = 'Internet';
            }),
            icon: Icon(_showFavs ? Icons.favorite_rounded : Icons.favorite_border_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                children: [
                  for (final b in _bands)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ChoiceChip(label: Text(b), selected: _band == b, onSelected: (_) => _selectBand(b)),
                    ),
                ],
              ),
            ),
            Expanded(child: _band == 'Internet' ? _stations() : (_band == 'FM' ? _fmPanel() : _hardwareNotice())),
            if (_state != 'stopped')
              Material(
                color: gPanel,
                child: ListTile(
                  leading: const Text('📻', style: TextStyle(fontSize: 28)),
                  title: Text(_name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white)),
                  subtitle: Text(stateText, style: TextStyle(color: _state == 'error' ? Colors.redAccent : gTeal)),
                  trailing: IconButton(
                    onPressed: () async {
                      await _radio.invokeMethod('stop');
                      _poll();
                    },
                    icon: const Icon(Icons.stop_rounded, color: gGold),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
