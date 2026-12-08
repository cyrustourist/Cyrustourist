import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../groups/group_ui.dart';
import 'game_texts.dart';

String _tr(String fa, String en) => GameT.fa ? fa : en;

class TvChannel {
  const TvChannel(this.name, this.url);

  final String name, url;
}

/// صفحه‌های رسمی پخش زندهٔ خود شبکه‌ها (در مرورگر باز می‌شوند).
const List<TvChannel> officialChannels = [
  TvChannel('شبکه ۱', 'https://telewebion.ir/live/tv1'),
  TvChannel('شبکه ۲', 'https://telewebion.ir/live/tv2'),
  TvChannel('شبکه ۳', 'https://telewebion.ir/live/tv3'),
  TvChannel('ورزش', 'https://telewebion.ir/live/varzesh'),
  TvChannel('خبر', 'https://telewebion.ir/live/irinn'),
  TvChannel('نسیم', 'https://telewebion.ir/live/nasim'),
  TvChannel('آی‌فیلم', 'https://telewebion.ir/live/ifilm'),
  TvChannel('رادیو ایران', 'https://telewebion.ir/live/radioiran'),
  TvChannel('همهٔ شبکه‌های داخلی', 'https://telewebion.ir/channels'),
  TvChannel('DW (English)', 'https://www.dw.com/en/live-tv/channel-english'),
  TvChannel('France 24 (English)', 'https://www.france24.com/en/live'),
  TvChannel('France 24 (Français)', 'https://www.france24.com/fr/direct'),
  TvChannel('Al Jazeera (English)', 'https://www.aljazeera.com/live'),
  TvChannel('الجزيرة (العربية)', 'https://www.aljazeera.net/live'),
  TvChannel('TRT World', 'https://www.trtworld.com/live'),
  TvChannel('NHK World-Japan', 'https://www3.nhk.or.jp/nhkworld/en/live/'),
  TvChannel('CGTN', 'https://www.cgtn.com/tv'),
];

/// کانال‌های فهرست M3U (فقط لینک‌های https).
List<TvChannel> parseM3u(String text) {
  final out = <TvChannel>[];
  var name = '';
  for (final raw in const LineSplitter().convert(text)) {
    final line = raw.trim();
    if (line.startsWith('#EXTINF')) {
      name = line.substring(line.lastIndexOf(',') + 1).trim();
    } else if (line.isNotEmpty && !line.startsWith('#')) {
      if (line.startsWith('https://')) out.add(TvChannel(name.isEmpty ? line : name, line));
      name = '';
    }
  }
  return out;
}

/// تلویزیون اینترنتی: کاربر لینک پخش زنده یا فهرست M3U خودش را اضافه می‌کند.
class TvChannelsPage extends StatefulWidget {
  const TvChannelsPage({super.key});

  @override
  State<TvChannelsPage> createState() => _TvChannelsPageState();
}

class _TvChannelsPageState extends State<TvChannelsPage> {
  static const _key = 'tv_channels_v1';
  List<TvChannel> _channels = [];
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    final p = await SharedPreferences.getInstance();
    final saved = parseM3u(p.getString(_key) ?? '');
    if (mounted) setState(() => _channels = saved);
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, _channels.map((c) => '#EXTINF:-1,${c.name}\n${c.url}').join('\n'));
  }

  Future<void> _add() async {
    final name = TextEditingController();
    final url = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(_tr('افزودن کانال یا فهرست', 'Add channel or playlist')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: name, decoration: InputDecoration(labelText: _tr('نام (برای تک‌کانال)', 'Name (single channel)'))),
              TextField(controller: url, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'https://… (m3u8 / m3u)')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(_tr('لغو', 'Cancel'))),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text(_tr('افزودن', 'Add'))),
        ],
      ),
    );
    final link = url.text.trim(), title = name.text.trim();
    if (ok != true || !mounted) return;
    if (!link.startsWith('https://')) {
      gToast(context, _tr('لینک باید با https شروع شود.', 'The link must start with https.'));
      return;
    }
    var found = [TvChannel(title.isEmpty ? link : title, link)];
    if (Uri.tryParse(link)?.path.toLowerCase().endsWith('.m3u') ?? false) {
      setState(() => _loading = true);
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
      try {
        final res = await (await client.getUrl(Uri.parse(link))).close().timeout(const Duration(seconds: 15));
        if (res.statusCode != 200) throw HttpException('${res.statusCode}');
        found = parseM3u(await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 20)));
      } catch (_) {
        found = [];
      } finally {
        client.close(force: true);
      }
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      for (final ch in found) {
        if (!_channels.any((e) => e.url == ch.url)) _channels.add(ch);
      }
    });
    if (found.isEmpty) gToast(context, _tr('کانالی از این فهرست دریافت نشد.', 'No channels loaded from this playlist.'));
    await _save();
  }

  Future<void> _openOfficial(TvChannel ch) async {
    const MethodChannel('cyrus/radio').invokeMethod<void>('stop').catchError((_) {});
    var ok = false;
    try {
      ok = await launchUrl(Uri.parse(ch.url), mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok && mounted) gToast(context, _tr('صفحه باز نشد.', 'Could not open the page.'));
  }

  Widget _header(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
        child: Text(text, style: const TextStyle(color: gGold, fontWeight: FontWeight.w900)),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: gBg,
      appBar: AppBar(backgroundColor: gBg, foregroundColor: gGold, title: Text(_tr('تلویزیون اینترنتی', 'Internet TV'))),
      floatingActionButton: FloatingActionButton(backgroundColor: gGold, onPressed: _loading ? null : _add, child: const Icon(Icons.add, color: Colors.black)),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: gGold))
          : ListView(
              padding: const EdgeInsets.only(bottom: 90),
              children: [
                _header(_tr('پخش زندهٔ رسمی شبکه‌ها', 'Official live broadcasts')),
                for (final ch in officialChannels)
                  ListTile(
                    leading: const Icon(Icons.public_rounded, color: gGold),
                    title: Text(ch.name, style: const TextStyle(color: Colors.white)),
                    trailing: const Icon(Icons.open_in_new_rounded, color: gMuted),
                    onTap: () => _openOfficial(ch),
                  ),
                _header(_tr('کانال‌های من', 'My channels')),
                if (_channels.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      _tr('با دکمهٔ + لینک پخش زندهٔ رسمی یا فهرست M3U مجاز خود را اضافه کنید.', 'Tap + to add an official live stream link or your authorized M3U playlist.'),
                      style: const TextStyle(color: gMuted, height: 1.8),
                    ),
                  ),
                for (final ch in _channels)
                  ListTile(
                    leading: const Icon(Icons.live_tv_rounded, color: gGold),
                    title: Text(ch.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white)),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _TvPlayerPage(ch))),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline_rounded, color: gMuted),
                      onPressed: () {
                        setState(() => _channels.remove(ch));
                        _save();
                      },
                    ),
                  ),
              ],
            ),
    );
  }
}

class _TvPlayerPage extends StatefulWidget {
  const _TvPlayerPage(this.channel);

  final TvChannel channel;

  @override
  State<_TvPlayerPage> createState() => _TvPlayerPageState();
}

class _TvPlayerPageState extends State<_TvPlayerPage> {
  late final VideoPlayerController _video;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    // رادیو متوقف شود تا دو صدا همزمان پخش نشود.
    const MethodChannel('cyrus/radio').invokeMethod<void>('stop').catchError((_) {});
    _video = VideoPlayerController.networkUrl(Uri.parse(widget.channel.url));
    _video.addListener(() {
      if (mounted && _video.value.hasError && !_failed) setState(() => _failed = true);
    });
    _video.initialize().then((_) {
      if (!mounted) return;
      setState(() {});
      _video.play();
    }).catchError((_) {
      if (mounted) setState(() => _failed = true);
    });
  }

  @override
  void dispose() {
    _video.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: gGold, title: Text(widget.channel.name)),
      body: Center(
        child: _failed
            ? Text(_tr('این کانال پخش نشد.', 'This channel failed to play.'), style: const TextStyle(color: gMuted))
            : _video.value.isInitialized
                ? AspectRatio(aspectRatio: _video.value.aspectRatio, child: VideoPlayer(_video))
                : const CircularProgressIndicator(color: gGold),
      ),
    );
  }
}
