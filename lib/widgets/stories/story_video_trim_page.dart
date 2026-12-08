import 'dart:io';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../core/language/menu_translations.dart';
import '../../services/story_video_service.dart';

const Color _bg = Color(0xff071722);
const Color _card = Color(0xff0e2433);
const Color _gold = Color(0xffffd36a);

/// نتیجهٔ صفحهٔ برش: بازهٔ انتخاب‌شده و گزینه‌های پیشرفته
class StoryTrimResult {
  const StoryTrimResult({required this.startMs, required this.endMs, required this.mute, required this.quality, this.gif = false, this.sound = ''});
  final bool gif; // حالت GIF: کوتاه، خیلی سبک
  final String sound; // calm | happy | chime | '' (بی‌صدا)
  final int startMs;
  final int endMs;
  final bool mute;
  final StoryQuality quality;
}

/// برش ویدیوی استوری (مثل واتساپ): نوار فیلم با دو دستگیره، پیش‌نمایش حلقه‌ای، حداکثر مدت مجاز،
/// و بخش «گزینه‌های پیشرفته» (بی‌صدا، کیفیت/حجم).
class StoryVideoTrimPage extends StatefulWidget {
  const StoryVideoTrimPage({
    super.key,
    required this.path,
    required this.maxMs,
    required this.targetBytes,
    this.initial,
  });

  final String path;
  final int maxMs;
  final int targetBytes;
  final StoryTrimResult? initial;

  @override
  State<StoryVideoTrimPage> createState() => _StoryVideoTrimPageState();
}

class _StoryVideoTrimPageState extends State<StoryVideoTrimPage> {
  VideoPlayerController? _c;
  bool _ready = false;
  bool _failed = false;
  int _total = 0;
  int _start = 0;
  int _end = 0;
  int _pos = 0;
  bool _mute = false;
  StoryQuality _q = StoryQuality.auto;
  List<Uint8List> _thumbs = const [];
  bool _gif = false;
  String _sound = '';
  final AudioPlayer _ap = AudioPlayer();

  int get _max => _gif ? (widget.maxMs < StoryVideoService.gifMaxMs ? widget.maxMs : StoryVideoService.gifMaxMs) : widget.maxMs;

  int get _minLen => _total < 1000 ? _total : 1000;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final c = VideoPlayerController.file(File(widget.path));
    _c = c;
    try {
      await c.initialize();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
      return;
    }
    if (!mounted) return;
    var total = c.value.duration.inMilliseconds;
    if (total <= 0) {
      final p = await StoryVideoService.probe(widget.path);
      total = p?.durationMs ?? 0;
    }
    if (total <= 0) {
      if (mounted) setState(() => _failed = true);
      return;
    }
    _total = total;
    final ini = widget.initial;
    if (ini != null) {
      _start = ini.startMs.clamp(0, total).toInt();
      _end = ini.endMs.clamp(_start, total).toInt();
      _mute = ini.mute;
      _q = ini.quality;
      _gif = false; // حالت GIF حذف شد
      _sound = ini.sound;
      if (_gif && _end - _start > _max) _end = _start + _max;
    } else {
      _start = 0;
      _end = total < widget.maxMs ? total : widget.maxMs;
    }
    await c.setLooping(false);
    if (_gif) await c.setVolume(0);
    await c.seekTo(Duration(milliseconds: _start));
    c.addListener(_tick);
    await c.play();
    if (!mounted) return;
    setState(() => _ready = true);
    final th = await StoryVideoService.thumbs(widget.path, count: 8, width: 160);
    if (mounted) setState(() => _thumbs = th);
  }

  void _tick() {
    final c = _c;
    if (c == null || !mounted) return;
    final p = c.value.position.inMilliseconds;
    // پیش‌نمایش فقط در بازهٔ انتخاب‌شده تکرار می‌شود
    if ((c.value.isPlaying || c.value.isCompleted) && p >= _end - 30) {
      c.seekTo(Duration(milliseconds: _start));
      c.play();
    }
    setState(() => _pos = p);
  }

  @override
  void dispose() {
    _c?.removeListener(_tick);
    _c?.dispose();
    _ap.dispose();
    super.dispose();
  }

  void _seek(int ms) {
    _c?.seekTo(Duration(milliseconds: ms < 0 ? 0 : ms));
  }

  void _dragLeft(double dx, double k) {
    var s = _start + (dx / k).round();
    s = s.clamp(0, _end - _minLen).toInt();
    if (_end - s > _max) s = _end - _max;
    setState(() => _start = s);
    _seek(s);
  }

  void _dragRight(double dx, double k) {
    var e = _end + (dx / k).round();
    e = e.clamp(_start + _minLen, _total).toInt();
    if (e - _start > _max) e = _start + _max;
    setState(() => _end = e);
    _seek(e - 800 < _start ? _start : e - 800);
  }

  void _dragBody(double dx, double k) {
    final len = _end - _start;
    final s = (_start + (dx / k).round()).clamp(0, _total - len).toInt();
    setState(() {
      _start = s;
      _end = s + len;
    });
    _seek(s);
  }

  void _togglePlay() {
    final c = _c;
    if (c == null) return;
    if (c.value.isPlaying) {
      c.pause();
    } else {
      if (_pos < _start || _pos >= _end - 30) c.seekTo(Duration(milliseconds: _start));
      c.play();
    }
    setState(() {});
  }

  void _done() {
    _c?.pause();
    _stopSound();
    Navigator.of(context).pop(StoryTrimResult(startMs: _start, endMs: _end, mute: _gif ? _sound.isEmpty : _mute, quality: _q, gif: _gif, sound: _gif ? _sound : ''));
  }

  Future<void> _stopSound() async {
    try {
      await _ap.stop();
    } catch (_) {}
  }

  /// پیش‌شنیدن صدای انتخاب‌شده (حلقه‌ای)
  Future<void> _setSound(String id) async {
    setState(() => _sound = id);
    try {
      await _ap.stop();
      if (id.isEmpty) return;
      await _ap.setReleaseMode(ReleaseMode.loop);
      await _ap.play(AssetSource('sounds/story_$id.m4a'), volume: 0.6);
    } catch (_) {}
  }

  void _setGif(bool v) {
    if (_gif == v) return;
    setState(() {
      _gif = v;
      if (v && _end - _start > _max) _end = _start + _max;
    });
    _c?.setVolume(v || _mute ? 0 : 1);
    if (!v) _stopSound();
    if (v && _sound.isNotEmpty) _setSound(_sound);
  }

  Widget _modeSwitch() {
    return const SizedBox.shrink(); // انتخاب ویدیو/GIF حذف شد
  }

  // ignore: unused_element
  Widget _modeSwitchOld() {
    Widget seg(String label, bool sel, VoidCallback onTap) => Expanded(
          child: GestureDetector(
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 9),
              decoration: BoxDecoration(color: sel ? _gold : _card, borderRadius: BorderRadius.circular(12), border: Border.all(color: _gold.withValues(alpha: 0.4))),
              alignment: Alignment.center,
              child: Text(label, style: TextStyle(color: sel ? const Color(0xff06121d) : Colors.white70, fontWeight: FontWeight.w900)),
            ),
          ),
        );
    return Row(children: [
      seg(SV.t('mode_video'), !_gif, () => _setGif(false)),
      const SizedBox(width: 10),
      seg(SV.t('mode_gif'), _gif, () => _setGif(true)),
    ]);
  }

  Widget _soundChip(String label, String id) {
    final sel = _sound == id;
    return ChoiceChip(
      label: Text(label, style: TextStyle(color: sel ? const Color(0xff06121d) : Colors.white70, fontWeight: FontWeight.w700)),
      selected: sel,
      selectedColor: _gold,
      backgroundColor: _card,
      showCheckmark: false,
      onSelected: (_) => _setSound(id),
    );
  }

  Widget _gifPanel() {
    final est = StoryVideoService.estimateBytes(_end - _start, _sound.isEmpty, StoryQuality.auto, StoryVideoService.gifTargetBytes);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(SV.t('gif_hint').replaceAll('{m}', '${(_max / 1000).round()}'), style: const TextStyle(color: Colors.white54, fontSize: 12.5)),
      const SizedBox(height: 8),
      Text(SV.t('sound'), style: const TextStyle(color: Colors.white70, fontSize: 13)),
      const SizedBox(height: 6),
      Wrap(spacing: 8, children: [
        _soundChip(SV.t('s_none'), ''),
        _soundChip(SV.t('s_calm'), 'calm'),
        _soundChip(SV.t('s_happy'), 'happy'),
        _soundChip(SV.t('s_chime'), 'chime'),
      ]),
      const SizedBox(height: 6),
      Text(SV.t('est').replaceAll('{k}', '${(est / 1024).round()}'), style: const TextStyle(color: Colors.white54, fontSize: 12.5)),
      const SizedBox(height: 10),
    ]);
  }

  String _sec(int ms) => (ms / 1000).toStringAsFixed(1);

  Widget _strip() {
    const double h = 58;
    const double hw = 22;
    return Directionality(
      textDirection: TextDirection.ltr, // محور زمان همیشه چپ به راست
      child: LayoutBuilder(builder: (context, bc) {
        final w = bc.maxWidth;
        final k = w / _total;
        final l = _start * k;
        final r = _end * k;
        final ph = (_pos * k).clamp(l, r).toDouble();
        return SizedBox(
          height: h,
          width: w,
          child: Stack(children: [
            Positioned.fill(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: _thumbs.isEmpty
                    ? Container(color: _card)
                    : Row(children: [
                        for (final b in _thumbs)
                          Expanded(
                            child: b.isEmpty
                                ? Container(color: _card, height: h)
                                : Image.memory(b, fit: BoxFit.cover, height: h, gaplessPlayback: true),
                          ),
                      ]),
              ),
            ),
            // بیرون از بازه تیره
            Positioned(left: 0, top: 0, bottom: 0, width: l, child: Container(color: Colors.black.withValues(alpha: 0.62))),
            Positioned(left: r, top: 0, bottom: 0, right: 0, child: Container(color: Colors.black.withValues(alpha: 0.62))),
            // قاب بازه
            Positioned(
              left: l,
              width: r - l,
              top: 0,
              bottom: 0,
              child: IgnorePointer(
                child: Container(
                  decoration: BoxDecoration(border: Border.symmetric(horizontal: BorderSide(color: _gold, width: 3))),
                ),
              ),
            ),
            // خط پخش
            Positioned(left: ph - 1, top: 0, bottom: 0, width: 2, child: IgnorePointer(child: Container(color: Colors.white))),
            // کشیدن وسط = جابه‌جایی کل بازه
            if (r - l > hw * 2)
              Positioned(
                left: l + hw,
                width: r - l - hw * 2,
                top: 0,
                bottom: 0,
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onHorizontalDragUpdate: (d) => _dragBody(d.delta.dx, k),
                  onTap: _togglePlay,
                ),
              ),
            // دستگیرهٔ شروع
            Positioned(
              left: l,
              width: hw,
              top: 0,
              bottom: 0,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragUpdate: (d) => _dragLeft(d.delta.dx, k),
                child: Container(
                  decoration: const BoxDecoration(color: _gold, borderRadius: BorderRadius.horizontal(left: Radius.circular(8))),
                  alignment: Alignment.center,
                  child: const Icon(Icons.chevron_right_rounded, color: Color(0xff06121d), size: 20),
                ),
              ),
            ),
            // دستگیرهٔ پایان
            Positioned(
              left: r - hw,
              width: hw,
              top: 0,
              bottom: 0,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragUpdate: (d) => _dragRight(d.delta.dx, k),
                child: Container(
                  decoration: const BoxDecoration(color: _gold, borderRadius: BorderRadius.horizontal(right: Radius.circular(8))),
                  alignment: Alignment.center,
                  child: const Icon(Icons.chevron_left_rounded, color: Color(0xff06121d), size: 20),
                ),
              ),
            ),
          ]),
        );
      }),
    );
  }

  Widget _chip(String label, StoryQuality q) {
    final sel = _q == q;
    return ChoiceChip(
      label: Text(label, style: TextStyle(color: sel ? const Color(0xff06121d) : Colors.white70, fontWeight: FontWeight.w700)),
      selected: sel,
      selectedColor: _gold,
      backgroundColor: _card,
      showCheckmark: false,
      onSelected: (_) => setState(() => _q = q),
    );
  }

  Widget _advanced() {
    final dur = _end - _start;
    final est = StoryVideoService.estimateBytes(dur, _mute, _q, widget.targetBytes);
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        iconColor: _gold,
        collapsedIconColor: _gold,
        title: Text(SV.t('advanced'), style: const TextStyle(color: _gold, fontWeight: FontWeight.w800)),
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            activeColor: _gold,
            title: Text(SV.t('mute'), style: const TextStyle(color: Colors.white)),
            value: _mute,
            onChanged: (v) {
              setState(() => _mute = v);
              _c?.setVolume(v ? 0 : 1);
            },
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(SV.t('quality'), style: const TextStyle(color: Colors.white70, fontSize: 13)),
          ),
          const SizedBox(height: 6),
          Wrap(spacing: 8, children: [
            _chip(SV.t('q_auto'), StoryQuality.auto),
            _chip(SV.t('q_high'), StoryQuality.high),
            _chip(SV.t('q_saver'), StoryQuality.saver),
          ]),
          const SizedBox(height: 8),
          Text(SV.t('est').replaceAll('{k}', '${(est / 1024).round()}'), style: const TextStyle(color: Colors.white54, fontSize: 12.5)),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final dur = _end - _start;
    final atMax = dur >= _max - 50;
    return Directionality(
      textDirection: MenuLanguage.isRtl ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: _bg,
          elevation: 0,
          centerTitle: true,
          iconTheme: const IconThemeData(color: _gold),
          title: Text(SV.t('trim_title'), style: const TextStyle(color: _gold, fontWeight: FontWeight.bold, fontSize: 18)),
        ),
        body: SafeArea(
          child: _failed
              ? Center(child: Text(SV.t('fail'), style: const TextStyle(color: Colors.white70)))
              : (!_ready || c == null)
                  ? const Center(child: CircularProgressIndicator(color: _gold))
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                      child: Column(children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: _togglePlay,
                            child: Stack(alignment: Alignment.center, children: [
                              Center(
                                child: AspectRatio(
                                  aspectRatio: c.value.aspectRatio == 0 ? 9 / 16 : c.value.aspectRatio,
                                  child: ClipRRect(borderRadius: BorderRadius.circular(12), child: VideoPlayer(c)),
                                ),
                              ),
                              if (!c.value.isPlaying) const Icon(Icons.play_circle_fill_rounded, color: Colors.white70, size: 64),
                            ]),
                          ),
                        ),
                        const SizedBox(height: 10),
                        _modeSwitch(),
                        const SizedBox(height: 10),
                        _strip(),
                        const SizedBox(height: 8),
                        Text(
                          SV.t('trim_len').replaceAll('{s}', _sec(dur)).replaceAll('{m}', _sec(_max)),
                          style: TextStyle(color: atMax ? _gold : Colors.white70, fontWeight: FontWeight.w800, fontSize: 13.5),
                        ),
                        const SizedBox(height: 2),
                        Text(SV.t('trim_hint'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white38, fontSize: 11.5)),
                        if (_gif) _gifPanel() else _advanced(),
                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(backgroundColor: _gold, foregroundColor: const Color(0xff06121d), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                            onPressed: _done,
                            child: Text(SV.t('trim_ok'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                          ),
                        ),
                      ]),
                    ),
        ),
      ),
    );
  }
}
