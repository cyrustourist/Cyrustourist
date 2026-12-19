import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../tool_ui.dart';
import 'fc_core.dart';

/// فشرده‌سازی فیلم با کدک سخت‌افزاری خود اندروید (Media3) — کاملاً آفلاین
class FcVideoPage extends StatefulWidget {
  const FcVideoPage({super.key, required this.languageCode, required this.settings});

  final String languageCode;
  final FcSettings settings;

  @override
  State<FcVideoPage> createState() => _FcVideoPageState();
}

class _FcVideoPageState extends State<FcVideoPage> {
  final List<FcFile> _files = <FcFile>[];
  final TextEditingController _nameCtrl = TextEditingController();

  bool _picking = false;
  bool _running = false;
  bool _cancel = false;
  bool _hevcOk = true;

  String _quality = 'mid'; // low | mid | high | custom
  int _res = 0; // 0 = اصلی، وگرنه ضلع کوتاه
  int _fps = 0; // 0 = اصلی
  String _codec = 'auto'; // auto (H.265 اگر بود) | avc
  bool _mute = false;
  double _kbps = 4000;

  Timer? _poll;
  int _cur = -1;
  bool _polling = false;
  Completer<Map<String, dynamic>>? _cancelC;

  String get _l => widget.languageCode;
  String _t(String fa, String en) => fcT(_l, fa, en);

  @override
  void initState() {
    super.initState();
    fcCleanTemp();
    FcBridge.env().then((e) {
      if (mounted) setState(() => _hevcOk = e['hevc'] != false);
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    if (_running) FcBridge.cancelVideo();
    _nameCtrl.dispose();
    fcCleanTemp();
    super.dispose();
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  // ------------------------------------------------------------ انتخاب

  Future<void> _pick() async {
    if (_picking || _running) return;
    setState(() => _picking = true);
    try {
      final picked = await fcPick(FileType.video);
      for (final f in picked) {
        if (_files.any((x) => x.path == f.path)) continue;
        final info = await FcBridge.videoInfo(f.path);
        if (info['ok'] != true) {
          _snack('${f.name}: ${fcErrorText(_l, 'decode')}');
          continue;
        }
        f.info = info;
        _files.add(f);
      }
    } catch (_) {
      _snack(_t('انتخاب فایل انجام نشد', 'Could not pick files'));
    }
    if (mounted) setState(() => _picking = false);
  }

  String _formatName(FcFile f) {
    final m = (f.info['mime'] ?? '').toString();
    switch (m) {
      case 'video/mp4':
        return 'MP4';
      case 'video/quicktime':
        return 'MOV';
      case 'video/x-matroska':
        return 'MKV';
      case 'video/webm':
        return 'WebM';
      case 'video/3gpp':
        return '3GP';
    }
    return f.ext.isEmpty ? 'VIDEO' : f.ext.toUpperCase();
  }

  num _n(FcFile f, String k) => (f.info[k] as num?) ?? 0;

  String _infoLine(FcFile f) {
    final w = _n(f, 'width').toInt();
    final h = _n(f, 'height').toInt();
    final br = _n(f, 'bitrate');
    final fps = _n(f, 'fps');
    final parts = <String>[
      fcBytes(f.size),
      _formatName(f),
      '${w}x$h',
      fcDuration(_n(f, 'durationMs')),
      if (br > 0) '${(br / 1000).round()} kbps',
      if (fps > 0) '${fps.toStringAsFixed(fps % 1 == 0 ? 0 : 1)} fps',
    ];
    return parts.join(' · ');
  }

  // ------------------------------------------------------------ محاسبات

  bool get _useHevc => _hevcOk && _codec == 'auto';

  int _bitrate(FcFile f) {
    final w = _n(f, 'width').toDouble();
    final h = _n(f, 'height').toDouble();
    final shortSide = math.min(w, h);
    final sc = (_res > 0 && shortSide > _res) ? _res / shortSide : 1.0;
    final srcFps = _n(f, 'fps').toDouble();
    var fps = _fps > 0 ? _fps.toDouble() : (srcFps > 0 ? srcFps : 30.0);
    if (_fps > 0 && srcFps > 0 && _fps > srcFps) fps = srcFps;
    double br;
    if (_quality == 'custom') {
      br = _kbps * 1000;
    } else {
      final bpp = _quality == 'low' ? 0.04 : (_quality == 'high' ? 0.11 : 0.07);
      br = (w * sc) * (h * sc) * fps * bpp;
      if (!_useHevc) br *= 1.5;
      final src = _n(f, 'bitrate').toDouble();
      if (src > 0) br = math.min(br, src * 0.92);
    }
    return math.max(br, 250000).round();
  }

  int get _audioBr => _quality == 'low' ? 64000 : (_quality == 'mid' ? 96000 : 128000);
  int get _audioHz => _quality == 'low' ? 32000 : (_quality == 'mid' ? 44100 : 0);

  int _estimate(FcFile f) {
    final sec = _n(f, 'durationMs') / 1000;
    final aud = (_mute || f.info['hasAudio'] == false) ? 0 : _audioBr;
    return ((_bitrate(f) + aud) * sec / 8).round();
  }

  Map<String, dynamic> _args(FcFile f, String out) {
    return <String, dynamic>{
      'input': f.path,
      'output': out,
      'maxMs': 86400000,
      'shortSide': _res > 0 ? _res : 100000,
      'bitrate': _bitrate(f),
      'exact': true,
      'cbr': true,
      'fps': _fps.toDouble(),
      'mute': _mute,
      'codec': _useHevc ? 'auto' : 'avc',
      'audioBitrate': _audioBr,
      'audioHz': _audioHz,
    };
  }

  // ------------------------------------------------------------ اجرا

  void _startPoll() {
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(milliseconds: 450), (_) async {
      if (_polling || !_running || _cur < 0 || _cur >= _files.length) return;
      _polling = true;
      final p = await FcBridge.videoProgress();
      _polling = false;
      if (p >= 0 && mounted && _cur >= 0 && _cur < _files.length) {
        setState(() => _files[_cur].progress = p / 100.0);
      }
    });
  }

  Future<void> _start() async {
    if (_files.isEmpty || _running) return;
    final env = await FcBridge.env();
    if (!await fcEnsureLegacyStorage(env)) {
      _snack(_t('بدون مجوز حافظه امکان ذخیره نیست', 'Cannot save without storage permission'));
      return;
    }
    setState(() {
      _running = true;
      _cancel = false;
      for (final f in _files) {
        if (f.status != 'done') {
          f.status = 'wait';
          f.progress = 0;
          f.error = null;
        }
      }
    });
    final tmp = await fcTemp();
    final single = _files.length == 1;

    for (var i = 0; i < _files.length; i++) {
      if (_cancel) break;
      final f = _files[i];
      if (f.status == 'done') continue;
      final est = _estimate(f);

      final e1 = await FcBridge.env();
      final cacheFree = e1['cacheFree'];
      if (cacheFree is num && cacheFree >= 0 && cacheFree < est * 1.2 + 20 * 1024 * 1024) {
        setState(() {
          f.status = 'error';
          f.error = fcErrorText(_l, 'ENOSPC');
        });
        continue;
      }

      setState(() {
        _cur = i;
        f.status = 'run';
        f.progress = 0;
      });
      final out = '${tmp.path}/v_${DateTime.now().microsecondsSinceEpoch}.mp4';
      _cancelC = Completer<Map<String, dynamic>>();
      _startPoll();
      try {
        final r = await Future.any<Map<String, dynamic>>(<Future<Map<String, dynamic>>>[
          FcBridge.compressVideo(_args(f, out)),
          _cancelC!.future,
        ]);
        final size = (r['size'] as num?)?.toInt() ?? 0;

        final e2 = await FcBridge.env();
        final pubFree = e2['publicFree'];
        if (pubFree is num && pubFree >= 0 && pubFree < size + 10 * 1024 * 1024) {
          throw StateError('ENOSPC');
        }
        final name = '${fcBaseName(widget.settings, f, custom: _nameCtrl.text, index: i, single: single)}.mp4';
        final where = await FcBridge.save(path: out, name: name, mime: 'video/mp4', settings: widget.settings);
        if (where == null) throw StateError('save failed');
        if (!mounted) return;
        setState(() {
          f.status = 'done';
          f.progress = 1;
          f.outPath = out;
          f.outSize = size;
          f.savedTo = where;
        });
      } on FcCancelled {
        _deleteQuiet(out);
        if (mounted) setState(() => f.status = 'cancel');
      } catch (e) {
        _deleteQuiet(out);
        if (mounted) {
          setState(() {
            f.status = 'error';
            f.error = fcErrorText(_l, e);
          });
        }
      } finally {
        _poll?.cancel();
        _cancelC = null;
      }
    }
    if (!mounted) return;
    setState(() {
      _running = false;
      _cur = -1;
      for (final f in _files) {
        if (f.status == 'wait' && _cancel) f.status = 'cancel';
      }
    });
  }

  void _deleteQuiet(String p) {
    try {
      final f = File(p);
      f.exists().then((ok) {
        if (ok) f.delete();
      });
    } catch (_) {}
  }

  Future<void> _askCancel() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: kToolCard,
        title: Text(_t('لغو عملیات؟', 'Cancel?'), style: const TextStyle(color: Colors.white)),
        content: Text(
          _t('فشرده‌سازی در حال انجام متوقف می‌شود.', 'The running compression will be stopped.'),
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(_t('ادامه', 'Continue'))),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(_t('لغو', 'Cancel'), style: const TextStyle(color: Color(0xffff8585))),
          ),
        ],
      ),
    );
    if (yes == true) _doCancel();
  }

  void _doCancel() {
    _cancel = true;
    FcBridge.cancelVideo();
    final c = _cancelC;
    if (c != null && !c.isCompleted) c.completeError(const FcCancelled());
  }

  // ------------------------------------------------------------ رابط

  @override
  Widget build(BuildContext context) {
    final rtl = _l == 'fa' || _l == 'ar';
    return PopScope(
      canPop: !_running,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _askCancel();
      },
      child: ToolScaffold(
        title: _t('فشرده‌سازی فیلم', 'Compress video'),
        body: Directionality(
          textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              FcBigButton(
                icon: Icons.video_library_rounded,
                label: _picking
                    ? _t('در حال آماده‌سازی فایل…', 'Preparing file…')
                    : (_files.isEmpty ? _t('انتخاب فیلم', 'Choose videos') : _t('افزودن فیلم دیگر', 'Add more videos')),
                onTap: (_picking || _running) ? null : _pick,
              ),
              const SizedBox(height: 12),
              ..._files.asMap().entries.map((e) {
                final f = e.value;
                return FcFileTile(
                  lang: _l,
                  file: f,
                  infoLine: _infoLine(f),
                  estimate: _t('حجم تقریبی خروجی: ', 'Estimated output: ') + fcBytes(_estimate(f)),
                  onRemove: _running ? null : () => setState(() => _files.remove(f)),
                  onPreview: f.outPath == null ? null : () => fcShowVideoPreview(context, f.outPath!),
                  onShare: f.outPath == null
                      ? null
                      : () => Share.shareXFiles(<XFile>[XFile(f.outPath!, mimeType: 'video/mp4')]),
                );
              }),
              FcTotals(lang: _l, files: _files),
              if (_files.isNotEmpty) ..._settingsUi(),
              if (_files.isNotEmpty)
                _running
                    ? FcBigButton(
                        icon: Icons.stop_circle_rounded,
                        label: _t('لغو عملیات', 'Cancel'),
                        color: const Color(0xffff8585),
                        onTap: _askCancel,
                      )
                    : FcBigButton(
                        icon: Icons.compress_rounded,
                        label: _t('شروع فشرده‌سازی', 'Start compression'),
                        color: kFcAccent,
                        onTap: _start,
                      ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _settingsUi() {
    final off = _running;
    return <Widget>[
      FcSection(
        title: _t('کیفیت خروجی', 'Output quality'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FcChips<String>(
              enabled: !off,
              options: [
                FcOpt<String>(_t('کم', 'Low'), 'low'),
                FcOpt<String>(_t('متوسط', 'Medium'), 'mid'),
                FcOpt<String>(_t('بالا', 'High'), 'high'),
                FcOpt<String>(_t('سفارشی', 'Custom'), 'custom'),
              ],
              value: _quality,
              onChanged: (v) => setState(() => _quality = v),
            ),
            if (_quality == 'custom') ...[
              const SizedBox(height: 10),
              Text(
                _t('بیت‌ریت: ', 'Bitrate: ') + '${_kbps.round()} kbps',
                style: const TextStyle(color: Colors.white70),
              ),
              Slider(
                value: _kbps,
                min: 300,
                max: 30000,
                divisions: 99,
                activeColor: kToolGold,
                onChanged: off ? null : (v) => setState(() => _kbps = v),
              ),
            ],
          ],
        ),
      ),
      FcSection(
        title: _t('رزولوشن', 'Resolution'),
        child: FcChips<int>(
          enabled: !off,
          options: [
            FcOpt<int>(_t('اصلی', 'Original'), 0),
            const FcOpt<int>('480p', 480),
            const FcOpt<int>('720p', 720),
            const FcOpt<int>('1080p', 1080),
            const FcOpt<int>('4K', 2160),
          ],
          value: _res,
          onChanged: (v) => setState(() => _res = v),
        ),
      ),
      FcSection(
        title: _t('نرخ فریم', 'Frame rate'),
        child: FcChips<int>(
          enabled: !off,
          options: [
            FcOpt<int>(_t('اصلی', 'Original'), 0),
            const FcOpt<int>('24', 24),
            const FcOpt<int>('30', 30),
            const FcOpt<int>('60', 60),
          ],
          value: _fps,
          onChanged: (v) => setState(() => _fps = v),
        ),
      ),
      FcSection(
        title: _t('فرمت و صدا', 'Format and audio'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FcChips<String>(
              enabled: !off,
              options: [
                FcOpt<String>(
                  _hevcOk ? _t('MP4 · H.265 (حجم کمتر)', 'MP4 · H.265 (smaller)') : 'MP4 · H.265 ✕',
                  'auto',
                ),
                FcOpt<String>(_t('MP4 · H.264 (سازگارتر)', 'MP4 · H.264 (compatible)'), 'avc'),
              ],
              value: _useHevc ? 'auto' : 'avc',
              onChanged: (v) {
                if (v == 'auto' && !_hevcOk) {
                  _snack(_t('این گوشی انکودر H.265 ندارد', 'This phone has no H.265 encoder'));
                  return;
                }
                setState(() => _codec = v);
              },
            ),
            const SizedBox(height: 6),
            Text(
              _t(
                'ورودی MOV، MKV و WebM هم خوانده می‌شود و خروجی MP4 است.',
                'MOV, MKV and WebM inputs are read too; the output is MP4.',
              ),
              style: const TextStyle(color: Colors.white54, fontSize: 12),
            ),
            FcSwitchRow(
              title: _t('حذف صدای فیلم', 'Remove audio'),
              value: _mute,
              onChanged: off ? null : (v) => setState(() => _mute = v),
            ),
          ],
        ),
      ),
      if (_files.length == 1)
        FcSection(
          title: _t('نام فایل خروجی', 'Output file name'),
          child: TextField(
            controller: _nameCtrl,
            enabled: !off,
            style: const TextStyle(color: Colors.white),
            decoration: toolInputDecoration(
              _t('نام دلخواه (اختیاری، بدون پسوند)', 'Custom name (optional, no extension)'),
            ),
          ),
        ),
    ];
  }
}
