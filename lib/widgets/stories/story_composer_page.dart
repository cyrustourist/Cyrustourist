import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/language/menu_translations.dart';
import '../../core/language/new_texts.dart';
import '../../services/story_service.dart';
import '../../services/story_video_service.dart';
import 'story_photo_editor_page.dart';
import 'story_video_trim_page.dart';

const Color _bg = Color(0xff071722);
const Color _card = Color(0xff0e2433);
const Color _gold = Color(0xffffd36a);

/// ساخت استوری (عکس یا متن). فقط برای دارندگان تیک؛ سرور هم دوباره بررسی می‌کند.
class StoryComposerPage extends StatefulWidget {
  const StoryComposerPage({super.key});

  @override
  State<StoryComposerPage> createState() => _StoryComposerPageState();
}

class _StoryComposerPageState extends State<StoryComposerPage> {
  final _picker = ImagePicker();
  final _textCtrl = TextEditingController();
  final _capCtrl = TextEditingController();
  bool _isText = false;
  bool _isVideo = false;
  PreparedVideo? _video;
  String? _srcPath; // ویدیوی انتخاب‌شده (برای برش دوباره)
  StoryTrimResult? _trim;
  bool _preparing = false;
  int _bgIdx = 0;
  Uint8List? _bytes;
  bool _busy = false;
  final ValueNotifier<double> _up = ValueNotifier<double>(0); // پیشرفت ارسال (۰ تا ۱)
  StoryMe? _me;

  @override
  void initState() {
    super.initState();
    StoryService.me().then((m) {
      if (mounted) setState(() => _me = m);
    });
  }

  @override
  void dispose() {
    StoryVideoService.discard(_video);
    _up.dispose();
    _textCtrl.dispose();
    _capCtrl.dispose();
    super.dispose();
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  static const MethodChannel _imgChannel = MethodChannel('cyrus/image');

  /// فشرده‌ساز: عکس را (روی خود گوشی) تا حدود ۱۸۰ کیلوبایت کوچک می‌کند؛
  /// اگر کانال بومی در دسترس نبود، همان بایت‌های ورودی برمی‌گردد.
  Future<Uint8List> _compress(Uint8List raw) async {
    try {
      final out = await _imgChannel.invokeMethod<Uint8List>('compress', {
        'bytes': raw,
        'maxSide': 1080,
        'targetBytes': 180000,
      });
      if (out != null && out.isNotEmpty) return out;
    } catch (_) {
      // MissingPluginException یا خطای رمزگشایی → بدون فشرده‌سازی بومی ادامه بده
    }
    return raw;
  }

  Future<void> _pick(ImageSource src) async {
    try {
      final f = await _picker.pickImage(source: src, maxWidth: 1600, maxHeight: 1600, imageQuality: 85);
      if (f == null) return;
      final raw = await f.readAsBytes();
      final b = await _compress(raw);
      if (!mounted) return;
      setState(() => _bytes = b);
      // بعد از انتخاب عکس، ویرایشگر (برش، ابعاد، رنگ‌بندی) باز می‌شود
      await _edit();
    } catch (_) {
      _snack(NT.t('g_fail'));
    }
  }

  /// ویرایش عکس: برش پیشرفته، نسبت ابعاد و رنگ‌بندی. انصراف = عکس بدون تغییر می‌ماند.
  Future<void> _edit() async {
    final src = _bytes;
    if (src == null || !mounted) return;
    final out = await Navigator.of(context).push<Uint8List>(
      MaterialPageRoute(builder: (_) => StoryPhotoEditorPage(bytes: src)),
    );
    if (out == null || !mounted) return;
    final b = await _compress(out);
    if (!mounted) return;
    setState(() => _bytes = b);
  }

  Future<void> _pickVideo(ImageSource src) async {
    if (_preparing || _busy) return;
    final maxMs = _me?.videoMaxMs ?? 15000;
    try {
      final f = await _picker.pickVideo(source: src, maxDuration: Duration(milliseconds: maxMs));
      if (f == null) return;
      await _trimAndPrepare(f.path, null);
    } catch (_) {
      if (mounted) setState(() => _preparing = false);
      _snack(SV.t('fail'));
    }
  }

  /// صفحهٔ برش (مثل واتساپ) و بعد فشرده‌سازی روی گوشی
  Future<void> _trimAndPrepare(String path, StoryTrimResult? initial) async {
    if (!mounted) return;
    final maxMs = _me?.videoMaxMs ?? 15000;
    final target = _me?.videoTargetBytes ?? StoryVideoService.defaultMaxBytes;
    final t = await Navigator.of(context).push<StoryTrimResult>(
      MaterialPageRoute(builder: (_) => StoryVideoTrimPage(path: path, maxMs: maxMs, targetBytes: target, initial: initial)),
    );
    if (t == null || !mounted) return;
    _srcPath = path;
    _trim = t;
    setState(() => _preparing = true);
    final v = await StoryVideoService.prepare(
      path,
      startMs: t.startMs,
      endMs: t.endMs,
      maxMs: maxMs,
      mute: t.mute,
      quality: t.quality,
      gif: t.gif,
      sound: t.sound,
      ladder: _me?.videoLadder ?? const [],
      fps: _me?.videoFps ?? 24,
      targetBytes: target,
    );
    if (!mounted) {
      StoryVideoService.discard(v);
      return;
    }
    setState(() => _preparing = false);
    if (v == null) return _snack(StoryVideoService.failMessage());
    StoryVideoService.discard(_video);
    setState(() => _video = v);
  }

  Future<void> _publishVideo() async {
    final v = _video;
    if (v == null) return _snack(NT.t('st_empty'));
    _up.value = 0;
    setState(() => _busy = true);
    final r = await StoryService.createVideo(
      onProgress: (p) => _up.value = p,
      videoPath: v.path,
      posterPath: v.posterPath,
      durationMs: v.durationMs,
      width: v.width,
      height: v.height,
      text: _capCtrl.text.trim(),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (r.ok) {
      StoryVideoService.discard(v);
      _snack(NT.t('st_posted'));
      Navigator.of(context).pop(true);
    } else {
      _snack(r.code == 'net' ? NT.t('g_net') : (r.message.isEmpty ? NT.t('g_fail') : r.message));
    }
  }

  Future<void> _publish() async {
    if (_busy || _preparing) return;
    if (_isVideo) return _publishVideo();
    String b64 = '';
    if (_isText) {
      if (_textCtrl.text.trim().isEmpty) return _snack(NT.t('st_empty'));
    } else {
      if (_bytes == null) return _snack(NT.t('st_empty'));
      b64 = base64Encode(_bytes!);
      if (b64.length > 270000) return _snack(NT.t('st_big'));
    }
    _up.value = 0;
    setState(() => _busy = true);
    final r = await StoryService.create(
      onProgress: (p) => _up.value = p,
      kind: _isText ? 'text' : 'image',
      text: _isText ? _textCtrl.text.trim() : _capCtrl.text.trim(),
      bg: _bgIdx,
      imageBase64: b64,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (r.ok) {
      _snack(NT.t('st_posted'));
      Navigator.of(context).pop(true);
    } else {
      _snack(r.code == 'net' ? NT.t('g_net') : (r.message.isEmpty ? NT.t('g_fail') : r.message));
    }
  }

  Widget _tab(String label, bool sel, VoidCallback onTap) => Expanded(
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: BoxDecoration(
              color: sel ? _gold : _card,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _gold.withValues(alpha: 0.4)),
            ),
            alignment: Alignment.center,
            child: Text(label, style: TextStyle(color: sel ? const Color(0xff06121d) : Colors.white70, fontWeight: FontWeight.w800)),
          ),
        ),
      );

  Widget _photoBody() {
    return Column(children: [
      Container(
        height: 330,
        width: double.infinity,
        decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(16), border: Border.all(color: _gold.withValues(alpha: 0.25))),
        clipBehavior: Clip.antiAlias,
        child: _bytes == null
            ? const Center(child: Icon(Icons.add_a_photo_rounded, color: _gold, size: 48))
            : Image.memory(_bytes!, fit: BoxFit.contain),
      ),
      const SizedBox(height: 12),
      if (_bytes != null) ...[
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: _card, foregroundColor: _gold, side: BorderSide(color: _gold.withValues(alpha: 0.6)), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
            onPressed: _edit,
            icon: const Icon(Icons.tune_rounded),
            label: Text(MenuLanguage.current == 'fa' ? 'ویرایش عکس (برش، ابعاد، رنگ‌بندی)' : 'Edit photo (crop, size, colors)', style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
        ),
        const SizedBox(height: 10),
      ],
      Row(children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () => _pick(ImageSource.camera),
            icon: const Icon(Icons.photo_camera_rounded, color: _gold),
            label: Text(NT.t('st_camera'), style: const TextStyle(color: _gold)),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () => _pick(ImageSource.gallery),
            icon: const Icon(Icons.photo_library_rounded, color: _gold),
            label: Text(NT.t('st_gallery'), style: const TextStyle(color: _gold)),
          ),
        ),
      ]),
      const SizedBox(height: 12),
      TextField(
        controller: _capCtrl,
        maxLength: 120,
        style: const TextStyle(color: Colors.white),
        decoration: InputDecoration(
          labelText: NT.t('st_caption'),
          labelStyle: const TextStyle(color: Colors.white54),
          counterStyle: const TextStyle(color: Colors.white38),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: _gold.withValues(alpha: 0.3))),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _gold)),
        ),
      ),
    ]);
  }

  Widget _videoBody() {
    final v = _video;
    final maxS = ((_me?.videoMaxMs ?? 15000) / 1000).round();
    return Column(children: [
      Container(
        height: 330,
        width: double.infinity,
        decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(16), border: Border.all(color: _gold.withValues(alpha: 0.25))),
        clipBehavior: Clip.antiAlias,
        child: _preparing
            ? Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                const CircularProgressIndicator(color: _gold),
                const SizedBox(height: 14),
                Text(SV.t('working'), style: const TextStyle(color: Colors.white70)),
              ])
            : v == null
                ? const Center(child: Icon(Icons.videocam_rounded, color: _gold, size: 52))
                : Stack(fit: StackFit.expand, children: [
                    Image.file(File(v.posterPath), fit: BoxFit.contain),
                    const Center(child: Icon(Icons.play_circle_fill_rounded, color: Colors.white70, size: 64)),
                  ]),
      ),
      const SizedBox(height: 8),
      Text(
        v == null
            ? SV.t('limit').replaceAll('{n}', '$maxS')
            : SV.t('ready').replaceAll('{s}', (v.durationMs / 1000).toStringAsFixed(1)).replaceAll('{k}', '${(v.bytes / 1024).round()}'),
        textAlign: TextAlign.center,
        style: const TextStyle(color: Colors.white60, fontSize: 12.5),
      ),
      const SizedBox(height: 12),
      if (_srcPath != null && !_preparing) ...[
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: _card, foregroundColor: _gold, side: BorderSide(color: _gold.withValues(alpha: 0.6)), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
            onPressed: _busy ? null : () => _trimAndPrepare(_srcPath!, _trim),
            icon: const Icon(Icons.content_cut_rounded),
            label: Text(SV.t('edit_video'), style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
        ),
        const SizedBox(height: 10),
      ],
      Row(children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: (_preparing || _busy) ? null : () => _pickVideo(ImageSource.camera),
            icon: const Icon(Icons.videocam_rounded, color: _gold),
            label: Text(SV.t('camera'), style: const TextStyle(color: _gold)),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: (_preparing || _busy) ? null : () => _pickVideo(ImageSource.gallery),
            icon: const Icon(Icons.video_library_rounded, color: _gold),
            label: Text(SV.t('gallery'), style: const TextStyle(color: _gold)),
          ),
        ),
      ]),
      const SizedBox(height: 12),
      TextField(
        controller: _capCtrl,
        maxLength: 120,
        style: const TextStyle(color: Colors.white),
        decoration: InputDecoration(
          labelText: NT.t('st_caption'),
          labelStyle: const TextStyle(color: Colors.white54),
          counterStyle: const TextStyle(color: Colors.white38),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: _gold.withValues(alpha: 0.3))),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _gold)),
        ),
      ),
    ]);
  }

  Widget _textBody() {
    final c = kStoryGradients[_bgIdx];
    return Column(children: [
      Container(
        height: 330,
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(c[0]), Color(c[1])]),
        ),
        alignment: Alignment.center,
        child: TextField(
          controller: _textCtrl,
          maxLength: 200,
          maxLines: null,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800),
          cursorColor: Colors.white,
          decoration: InputDecoration(
            border: InputBorder.none,
            hintText: NT.t('st_text_hint'),
            hintStyle: const TextStyle(color: Colors.white54, fontSize: 20),
            counterStyle: const TextStyle(color: Colors.white70),
          ),
        ),
      ),
      const SizedBox(height: 14),
      Wrap(
        spacing: 10,
        children: List.generate(kStoryGradients.length, (i) {
          final g = kStoryGradients[i];
          return GestureDetector(
            onTap: () => setState(() => _bgIdx = i),
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(colors: [Color(g[0]), Color(g[1])]),
                border: Border.all(color: i == _bgIdx ? Colors.white : Colors.transparent, width: 2.5),
              ),
            ),
          );
        }),
      ),
    ]);
  }

  /// صفحهٔ پوششی ارسال: دایرهٔ پیشرفت با درصد (عکس، متن و ویدیو)
  Widget _uploadOverlay() {
    return Positioned.fill(
      child: Material(
        color: Colors.black.withValues(alpha: 0.82),
        child: Center(
          child: ValueListenableBuilder<double>(
            valueListenable: _up,
            builder: (context, v, _) {
              final done = v >= 0.999;
              return Column(mainAxisSize: MainAxisSize.min, children: [
                SizedBox(
                  width: 120,
                  height: 120,
                  child: Stack(alignment: Alignment.center, children: [
                    SizedBox(
                      width: 120,
                      height: 120,
                      child: CircularProgressIndicator(
                        value: done ? null : (v <= 0 ? null : v),
                        strokeWidth: 8,
                        color: _gold,
                        backgroundColor: Colors.white12,
                      ),
                    ),
                    Text('${done ? 100 : (v * 100).round()}٪', style: const TextStyle(color: _gold, fontSize: 26, fontWeight: FontWeight.w900)),
                  ]),
                ),
                const SizedBox(height: 18),
                Text(done ? SV.t('processing') : SV.t('uploading'), style: const TextStyle(color: Colors.white70, fontSize: 15, fontWeight: FontWeight.w700)),
              ]);
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_busy,
      child: Directionality(
        textDirection: MenuLanguage.isRtl ? TextDirection.rtl : TextDirection.ltr,
        child: Stack(children: [_buildMain(), if (_busy) _uploadOverlay()]),
      ),
    );
  }

  Widget _buildMain() {
    return Directionality(
      textDirection: MenuLanguage.isRtl ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: _bg,
          elevation: 0,
          centerTitle: true,
          iconTheme: const IconThemeData(color: _gold),
          title: Text(NT.t('st_new'), style: const TextStyle(color: _gold, fontWeight: FontWeight.bold, fontSize: 18)),
        ),
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
            Row(children: [
              _tab(NT.t('st_photo'), !_isText && !_isVideo, () => setState(() { _isText = false; _isVideo = false; })),
              const SizedBox(width: 10),
              if ((_me?.videoLimit ?? 0) > 0) ...[
                _tab(SV.t('tab'), _isVideo, () => setState(() { _isText = false; _isVideo = true; })),
                const SizedBox(width: 10),
              ],
              _tab(NT.t('st_text'), _isText, () => setState(() { _isText = true; _isVideo = false; })),
            ]),
            const SizedBox(height: 14),
            if (_isText) _textBody() else if (_isVideo) _videoBody() else _photoBody(),
            const SizedBox(height: 10),
            Text(NT.t('st_expires'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white54, fontSize: 12)),
            if (_me != null && _me!.dailyLimit > 0)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  NT.t('st_quota').replaceAll('{u}', '${_me!.storiesToday}').replaceAll('{n}', '${_me!.dailyLimit}'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: _gold, fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
            if (_isVideo && _me != null && _me!.videoLimit > 0)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  SV.t('quota').replaceAll('{u}', '${_me!.videosToday}').replaceAll('{n}', '${_me!.videoLimit}'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: _gold, fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
            const SizedBox(height: 14),
            SizedBox(
              height: 50,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: _gold, foregroundColor: const Color(0xff06121d), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                onPressed: (_busy || _preparing) ? null : _publish,
                child: _busy
                    ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Color(0xff06121d)))
                    : Text(NT.t('st_publish'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
