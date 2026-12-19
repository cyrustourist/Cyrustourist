import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../tool_ui.dart';
import 'fc_core.dart';

/// فشرده‌سازی عکس با APIهای بومی اندروید — کاملاً آفلاین، چند عکس هم‌زمان
class FcImagePage extends StatefulWidget {
  const FcImagePage({super.key, required this.languageCode, required this.settings});

  final String languageCode;
  final FcSettings settings;

  @override
  State<FcImagePage> createState() => _FcImagePageState();
}

class _FcImagePageState extends State<FcImagePage> {
  final List<FcFile> _files = <FcFile>[];
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _targetCtrl = TextEditingController(text: '500');
  final TextEditingController _wCtrl = TextEditingController();
  final TextEditingController _hCtrl = TextEditingController();

  bool _picking = false;
  bool _running = false;
  bool _cancel = false;

  String _fmt = 'keep'; // keep | jpeg | png | webp
  double _quality = 80;
  bool _useTarget = false;
  String _unit = 'KB';
  int _resMode = 0; // 0 اصلی، >0 ضلع بلندتر، -1 سفارشی

  String get _l => widget.languageCode;
  String _t(String fa, String en) => fcT(_l, fa, en);
  FcSettings get _s => widget.settings;

  @override
  void initState() {
    super.initState();
    fcCleanTemp();
  }

  @override
  void dispose() {
    if (_running) FcBridge.cancelImage();
    _nameCtrl.dispose();
    _targetCtrl.dispose();
    _wCtrl.dispose();
    _hCtrl.dispose();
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
      final picked = await fcPick(FileType.custom, exts: <String>['jpg', 'jpeg', 'png', 'webp']);
      for (final f in picked) {
        if (_files.any((x) => x.path == f.path)) continue;
        final info = await FcBridge.imageInfo(f.path);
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

  int _n(FcFile f, String k) => ((f.info[k] as num?) ?? 0).toInt();

  String _srcFormat(FcFile f) {
    final m = (f.info['mime'] ?? '').toString();
    if (m == 'image/png') return 'png';
    if (m == 'image/webp') return 'webp';
    return 'jpeg';
  }

  String _outFormat(FcFile f) => _fmt == 'keep' ? _srcFormat(f) : _fmt;

  String _label(String fmt) => fmt == 'jpeg' ? 'JPG' : fmt.toUpperCase();
  String _ext(String fmt) => fmt == 'jpeg' ? 'jpg' : fmt;
  String _mime(String fmt) => 'image/$fmt';

  String _infoLine(FcFile f) {
    final w = _n(f, 'width');
    final h = _n(f, 'height');
    final mp = w * h / 1000000;
    return '${fcBytes(f.size)} · ${_label(_srcFormat(f))} · ${w}x$h (${mp.toStringAsFixed(1)} MP)';
  }

  // ------------------------------------------------------------ ابعاد

  List<int> _dims(FcFile f) {
    final sw = _n(f, 'width');
    final sh = _n(f, 'height');
    if (sw <= 0 || sh <= 0) return <int>[0, 0];
    if (_resMode > 0) {
      final longSide = math.max(sw, sh);
      if (longSide <= _resMode) return <int>[0, 0];
      final sc = _resMode / longSide;
      return <int>[math.max(1, (sw * sc).round()), math.max(1, (sh * sc).round())];
    }
    if (_resMode == -1) {
      final cw = int.tryParse(_wCtrl.text.trim()) ?? 0;
      final ch = int.tryParse(_hCtrl.text.trim()) ?? 0;
      if (cw <= 0 && ch <= 0) return <int>[0, 0];
      if (_s.keepAspect) {
        var sc = 1.0;
        if (cw > 0) sc = math.min(sc, cw / sw);
        if (ch > 0) sc = math.min(sc, ch / sh);
        return <int>[math.max(1, (sw * sc).round()), math.max(1, (sh * sc).round())];
      }
      return <int>[cw > 0 ? cw : sw, ch > 0 ? ch : sh];
    }
    return <int>[0, 0];
  }

  int get _targetBytes {
    if (!_useTarget) return 0;
    final v = double.tryParse(_targetCtrl.text.trim().replaceAll(',', '.')) ?? 0;
    if (v <= 0) return 0;
    return (v * (_unit == 'MB' ? 1048576 : 1024)).round();
  }

  // ------------------------------------------------------------ اجرا

  Future<void> _start() async {
    if (_files.isEmpty || _running) return;
    if (_useTarget && _targetBytes <= 0) {
      _snack(_t('حجم دلخواه را درست وارد کنید', 'Enter a valid target size'));
      return;
    }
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

      final e1 = await FcBridge.env();
      final cacheFree = e1['cacheFree'];
      if (cacheFree is num && cacheFree >= 0 && cacheFree < f.size + 20 * 1024 * 1024) {
        setState(() {
          f.status = 'error';
          f.error = fcErrorText(_l, 'ENOSPC');
        });
        continue;
      }

      final fmt = _outFormat(f);
      final d = _dims(f);
      final out = '${tmp.path}/i_${DateTime.now().microsecondsSinceEpoch}.${_ext(fmt)}';
      setState(() => f.status = 'run');
      try {
        final r = await FcBridge.compressImage(<String, dynamic>{
          'input': f.path,
          'output': out,
          'format': fmt,
          'quality': _quality.round(),
          'width': d[0],
          'height': d[1],
          'targetBytes': _targetBytes,
          'keepExif': _s.keepExif,
        });
        final size = (r['size'] as num?)?.toInt() ?? 0;

        final e2 = await FcBridge.env();
        final pubFree = e2['publicFree'];
        if (pubFree is num && pubFree >= 0 && pubFree < size + 5 * 1024 * 1024) {
          throw StateError('ENOSPC');
        }
        final name = '${fcBaseName(_s, f, custom: _nameCtrl.text, index: i, single: single)}.${_ext(fmt)}';
        final where = await FcBridge.save(path: out, name: name, mime: _mime(fmt), settings: _s);
        if (where == null) throw StateError('save failed');
        if (!mounted) return;
        setState(() {
          f.status = 'done';
          f.progress = 1;
          f.outPath = out;
          f.outMime = _mime(fmt);
          f.outSize = size;
          f.outW = (r['width'] as num?)?.toInt() ?? 0;
          f.outH = (r['height'] as num?)?.toInt() ?? 0;
          f.savedTo = where;
        });
      } on PlatformException catch (e) {
        if (e.code == 'cancelled') {
          if (mounted) setState(() => f.status = 'cancel');
        } else if (mounted) {
          setState(() {
            f.status = 'error';
            f.error = fcErrorText(_l, e);
          });
        }
      } catch (e) {
        if (mounted) {
          setState(() {
            f.status = 'error';
            f.error = fcErrorText(_l, e);
          });
        }
      }
    }
    if (!mounted) return;
    setState(() {
      _running = false;
      for (final f in _files) {
        if (f.status == 'wait' && _cancel) f.status = 'cancel';
      }
    });
  }

  Future<void> _askCancel() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: kToolCard,
        title: Text(_t('لغو عملیات؟', 'Cancel?'), style: const TextStyle(color: Colors.white)),
        content: Text(
          _t('پردازش عکس‌های باقی‌مانده متوقف می‌شود.', 'Processing of the remaining photos will stop.'),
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
    if (yes == true) {
      _cancel = true;
      FcBridge.cancelImage();
    }
  }

  // ------------------------------------------------------------ رابط

  @override
  Widget build(BuildContext context) {
    final rtl = _l == 'fa' || _l == 'ar';
    final doneCount = _files.where((f) => f.status == 'done' || f.status == 'error' || f.status == 'cancel').length;
    return PopScope(
      canPop: !_running,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _askCancel();
      },
      child: ToolScaffold(
        title: _t('فشرده‌سازی عکس', 'Compress photos'),
        body: Directionality(
          textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              FcBigButton(
                icon: Icons.photo_library_rounded,
                label: _picking
                    ? _t('در حال آماده‌سازی…', 'Preparing…')
                    : (_files.isEmpty ? _t('انتخاب عکس (چندتایی)', 'Choose photos (multiple)') : _t('افزودن عکس دیگر', 'Add more photos')),
                onTap: (_picking || _running) ? null : _pick,
              ),
              const SizedBox(height: 12),
              if (_running && _files.length > 1) ...[
                LinearProgressIndicator(
                  value: _files.isEmpty ? 0 : doneCount / _files.length,
                  color: kFcAccent,
                  backgroundColor: Colors.white12,
                  minHeight: 7,
                ),
                const SizedBox(height: 4),
                Text(
                  '${((doneCount / _files.length) * 100).round()}%  ($doneCount/${_files.length})',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
                const SizedBox(height: 10),
              ],
              ..._files.map((f) {
                return FcFileTile(
                  lang: _l,
                  file: f,
                  infoLine: _infoLine(f),
                  onRemove: _running ? null : () => setState(() => _files.remove(f)),
                  onPreview: f.outPath == null ? null : () => fcShowImagePreview(context, f.outPath!),
                  onShare: f.outPath == null
                      ? null
                      : () => Share.shareXFiles(<XFile>[XFile(f.outPath!, mimeType: f.outMime)]),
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
                        label: _files.length > 1
                            ? _t('فشرده‌سازی ${_files.length} عکس', 'Compress ${_files.length} photos')
                            : _t('شروع فشرده‌سازی', 'Start compression'),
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
    final isPng = _fmt == 'png';
    return <Widget>[
      FcSection(
        title: _t('فرمت خروجی', 'Output format'),
        child: FcChips<String>(
          enabled: !off,
          options: [
            FcOpt<String>(_t('همان فرمت اصلی', 'Same as source'), 'keep'),
            const FcOpt<String>('JPG', 'jpeg'),
            const FcOpt<String>('PNG', 'png'),
            const FcOpt<String>('WebP', 'webp'),
          ],
          value: _fmt,
          onChanged: (v) => setState(() => _fmt = v),
        ),
      ),
      FcSection(
        title: _t('کیفیت و حجم', 'Quality and size'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!_useTarget) ...[
              Text(
                isPng
                    ? _t('PNG بدون افت کیفیت است؛ برای کاهش حجم، ابعاد را کم کنید یا حجم دلخواه بدهید.', 'PNG is lossless; reduce dimensions or set a target size to shrink it.')
                    : _t('کیفیت: ', 'Quality: ') + '${_quality.round()}%',
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
              Slider(
                value: _quality,
                min: 10,
                max: 100,
                divisions: 90,
                activeColor: kToolGold,
                onChanged: (off || isPng) ? null : (v) => setState(() => _quality = v),
              ),
            ],
            FcSwitchRow(
              title: _t('تعیین حجم خروجی دلخواه', 'Set a target file size'),
              subtitle: _t(
                'بهترین کیفیتی که زیر این حجم بماند انتخاب می‌شود.',
                'The best quality that stays under this size is chosen.',
              ),
              value: _useTarget,
              onChanged: off ? null : (v) => setState(() => _useTarget = v),
            ),
            if (_useTarget)
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _targetCtrl,
                      enabled: !off,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      style: const TextStyle(color: Colors.white),
                      decoration: toolInputDecoration(_t('حداکثر حجم هر عکس', 'Max size per photo')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FcChips<String>(
                    enabled: !off,
                    options: const [FcOpt<String>('KB', 'KB'), FcOpt<String>('MB', 'MB')],
                    value: _unit,
                    onChanged: (v) => setState(() => _unit = v),
                  ),
                ],
              ),
          ],
        ),
      ),
      FcSection(
        title: _t('ابعاد و رزولوشن', 'Dimensions and resolution'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FcChips<int>(
              enabled: !off,
              options: [
                FcOpt<int>(_t('اصلی', 'Original'), 0),
                const FcOpt<int>('4K', 3840),
                const FcOpt<int>('2K', 2560),
                const FcOpt<int>('1080p', 1920),
                const FcOpt<int>('720p', 1280),
                const FcOpt<int>('480p', 854),
                FcOpt<int>(_t('سفارشی', 'Custom'), -1),
              ],
              value: _resMode,
              onChanged: (v) => setState(() => _resMode = v),
            ),
            if (_resMode == -1) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _wCtrl,
                      enabled: !off,
                      keyboardType: TextInputType.number,
                      inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly],
                      style: const TextStyle(color: Colors.white),
                      decoration: toolInputDecoration(_t('عرض', 'Width'), suffix: 'px'),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _hCtrl,
                      enabled: !off,
                      keyboardType: TextInputType.number,
                      inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly],
                      style: const TextStyle(color: Colors.white),
                      decoration: toolInputDecoration(_t('ارتفاع', 'Height'), suffix: 'px'),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ],
              ),
              FcSwitchRow(
                title: _t('حفظ نسبت ابعاد', 'Keep aspect ratio'),
                subtitle: _t(
                  'روشن: عکس داخل کادر عرض×ارتفاع جا می‌شود و کشیده نمی‌شود.',
                  'On: the photo fits inside the width × height box without stretching.',
                ),
                value: _s.keepAspect,
                onChanged: off
                    ? null
                    : (v) {
                        setState(() => _s.keepAspect = v);
                        _s.save();
                      },
              ),
            ],
            if (_resMode > 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _t('ضلع بلندتر عکس به این اندازه کوچک می‌شود (عکس‌های کوچک‌تر دست نمی‌خورند).', 'The longer side is reduced to this size (smaller photos are left as is).'),
                  style: const TextStyle(color: Colors.white54, fontSize: 12),
                ),
              ),
          ],
        ),
      ),
      FcSection(
        title: _t('اطلاعات EXIF', 'EXIF data'),
        child: FcSwitchRow(
          title: _t('حفظ اطلاعات EXIF', 'Keep EXIF data'),
          subtitle: _t(
            'خاموش = حذف تاریخ، دوربین و موقعیت مکانی. حفظ فقط برای خروجی JPG ممکن است.',
            'Off = date, camera and GPS removed. Keeping works for JPG output only.',
          ),
          value: _s.keepExif,
          onChanged: off
              ? null
              : (v) {
                  setState(() => _s.keepExif = v);
                  _s.save();
                },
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
