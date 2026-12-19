import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

import '../tool_ui.dart';

/// رنگ شاخص فشرده‌ساز
const Color kFcAccent = Color(0xff9be15d);

/// متن دوزبانه (فارسی / سایر زبان‌ها انگلیسی)
String fcT(String lang, String fa, String en) => lang == 'fa' ? fa : en;

String fcBytes(num b) {
  if (b < 0) return '—';
  if (b < 1024) return '${b.toInt()} B';
  if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(1)} KB';
  if (b < 1024 * 1024 * 1024) return '${(b / 1048576).toStringAsFixed(2)} MB';
  return '${(b / 1073741824).toStringAsFixed(2)} GB';
}

String fcMb(num b) => '${(b / 1048576).toStringAsFixed(2)} MB';

String fcDuration(num ms) {
  final s = (ms / 1000).round();
  final h = s ~/ 3600;
  final m = (s % 3600) ~/ 60;
  final sec = s % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(sec)}' : '${two(m)}:${two(sec)}';
}

class FcCancelled implements Exception {
  const FcCancelled();
}

/// تنظیمات مشترک (ذخیره‌شده روی گوشی)
class FcSettings {
  FcSettings({
    this.location = 'gallery',
    this.subfolder = 'CyrusCompress',
    this.prefix = '',
    this.suffix = '_compressed',
    this.keepExif = false,
    this.keepAspect = true,
  });

  String location; // gallery | downloads
  String subfolder;
  String prefix;
  String suffix;
  bool keepExif;
  bool keepAspect;

  static Future<FcSettings> load() async {
    final p = await SharedPreferences.getInstance();
    return FcSettings(
      location: p.getString('fc_loc') ?? 'gallery',
      subfolder: p.getString('fc_sub') ?? 'CyrusCompress',
      prefix: p.getString('fc_pre') ?? '',
      suffix: p.getString('fc_suf') ?? '_compressed',
      keepExif: p.getBool('fc_exif') ?? false,
      keepAspect: p.getBool('fc_aspect') ?? true,
    );
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('fc_loc', location);
    await p.setString('fc_sub', subfolder);
    await p.setString('fc_pre', prefix);
    await p.setString('fc_suf', suffix);
    await p.setBool('fc_exif', keepExif);
    await p.setBool('fc_aspect', keepAspect);
  }
}

/// یک فایل در صف فشرده‌سازی
class FcFile {
  FcFile({required this.path, required this.name, required this.size});

  final String path;
  final String name;
  final int size;

  Map<String, dynamic> info = <String, dynamic>{};
  double progress = 0;
  String status = 'wait'; // wait | run | done | error | cancel
  String? error;
  String? outPath;
  String? outMime;
  String? savedTo;
  int outSize = 0;
  int outW = 0;
  int outH = 0;

  String get stem {
    final i = name.lastIndexOf('.');
    return i > 0 ? name.substring(0, i) : name;
  }

  String get ext {
    final i = name.lastIndexOf('.');
    return i > 0 ? name.substring(i + 1).toLowerCase() : '';
  }
}

/// پل ارتباط با کد بومی اندروید
class FcBridge {
  FcBridge._();

  static const MethodChannel _c = MethodChannel('cyrus/compressor');
  static const MethodChannel _v = MethodChannel('cyrus/video');

  static Map<String, dynamic> _asMap(dynamic r) =>
      r is Map ? Map<String, dynamic>.from(r) : <String, dynamic>{};

  static Future<Map<String, dynamic>> env() async {
    try {
      return _asMap(await _c.invokeMethod<dynamic>('env'));
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  static Future<Map<String, dynamic>> videoInfo(String path) async {
    try {
      return _asMap(await _c.invokeMethod<dynamic>('videoInfo', {'path': path}));
    } catch (_) {
      return <String, dynamic>{'ok': false};
    }
  }

  static Future<Map<String, dynamic>> imageInfo(String path) async {
    try {
      return _asMap(await _c.invokeMethod<dynamic>('imageInfo', {'path': path}));
    } catch (_) {
      return <String, dynamic>{'ok': false};
    }
  }

  static Future<Map<String, dynamic>> compressImage(Map<String, dynamic> args) async {
    return _asMap(await _c.invokeMethod<dynamic>('image', args));
  }

  static Future<void> cancelImage() async {
    try {
      await _c.invokeMethod<dynamic>('cancel');
    } catch (_) {}
  }

  static Future<Map<String, dynamic>> compressVideo(Map<String, dynamic> args) async {
    return _asMap(await _v.invokeMethod<dynamic>('compress', args));
  }

  static Future<int> videoProgress() async {
    try {
      final r = await _v.invokeMethod<dynamic>('progress');
      return r is num ? r.toInt() : -1;
    } catch (_) {
      return -1;
    }
  }

  static Future<void> cancelVideo() async {
    try {
      await _v.invokeMethod<dynamic>('cancel');
    } catch (_) {}
  }

  /// ذخیره‌ی خروجی در گالری/دانلود؛ در صورت موفقیت مسیر نمایشی را برمی‌گرداند
  static Future<String?> save({
    required String path,
    required String name,
    required String mime,
    required FcSettings settings,
  }) async {
    try {
      final r = _asMap(await _c.invokeMethod<dynamic>('save', {
        'path': path,
        'name': name,
        'mime': mime,
        'location': settings.location,
        'subfolder': settings.subfolder,
      }));
      if (r['ok'] == true) return (r['where'] ?? '').toString();
      final err = (r['error'] ?? '').toString();
      if (err.isNotEmpty) throw PlatformException(code: 'save_failed', message: err);
      return null;
    } on PlatformException {
      rethrow;
    } catch (_) {
      return null;
    }
  }
}

/// پوشه‌ی موقت خروجی‌ها
Future<Directory> fcTemp() async {
  final t = await getTemporaryDirectory();
  final d = Directory('${t.path}/cyrus_compress');
  if (!await d.exists()) await d.create(recursive: true);
  return d;
}

Future<int> fcTempSize() async {
  try {
    final t = await getTemporaryDirectory();
    var total = 0;
    for (final dirName in ['cyrus_compress', 'file_picker']) {
      final d = Directory('${t.path}/$dirName');
      if (!await d.exists()) continue;
      await for (final e in d.list(recursive: true, followLinks: false)) {
        if (e is File) total += await e.length();
      }
    }
    return total;
  } catch (_) {
    return 0;
  }
}

Future<void> fcCleanTemp() async {
  try {
    final t = await getTemporaryDirectory();
    final d = Directory('${t.path}/cyrus_compress');
    if (await d.exists()) await d.delete(recursive: true);
  } catch (_) {}
  try {
    await FilePicker.platform.clearTemporaryFiles();
  } catch (_) {}
}

/// اندروید ۹ و پایین‌تر برای نوشتن در گالری مجوز حافظه می‌خواهد
Future<bool> fcEnsureLegacyStorage(Map<String, dynamic> env) async {
  final sdk = env['sdk'];
  if (sdk is num && sdk.toInt() <= 28) {
    final st = await Permission.storage.request();
    return st.isGranted;
  }
  return true;
}

String fcErrorText(String lang, Object e) {
  final raw = e is PlatformException ? '${e.code} ${e.message ?? ''}' : e.toString();
  final low = raw.toLowerCase();
  if (low.contains('enospc') || low.contains('no space') || low.contains('space left')) {
    return fcT(lang, 'فضای ذخیره‌سازی کافی نیست. فضا آزاد کنید و دوباره تلاش کنید.', 'Not enough storage space. Free some space and try again.');
  }
  if (low.contains('oom') || low.contains('out of memory')) {
    return fcT(lang, 'حافظه‌ی دستگاه برای این فایل کافی نیست. ابعاد کوچک‌تری انتخاب کنید.', 'Not enough memory for this file. Choose smaller dimensions.');
  }
  if (low.contains('decode') || low.contains('probe') || low.contains('cannot read')) {
    return fcT(lang, 'این فایل قابل خواندن نیست یا فرمتش روی این گوشی پشتیبانی نمی‌شود.', 'This file cannot be read or its format is not supported on this phone.');
  }
  if (low.contains('permission') || low.contains('eacces')) {
    return fcT(lang, 'مجوز دسترسی به حافظه داده نشده است.', 'Storage permission was not granted.');
  }
  return fcT(lang, 'عملیات انجام نشد.', 'The operation failed.');
}

/// انتخاب فایل‌ها (کپی موقت توسط انتخابگر سیستم؛ بعد از کار پاک می‌شود)
Future<List<FcFile>> fcPick(FileType type, {List<String>? exts}) async {
  final r = await FilePicker.platform.pickFiles(
    type: type,
    allowedExtensions: exts,
    allowMultiple: true,
    withData: false,
    withReadStream: false,
  );
  if (r == null) return <FcFile>[];
  return <FcFile>[
    for (final f in r.files)
      if (f.path != null) FcFile(path: f.path!, name: f.name, size: f.size),
  ];
}

/// نام فایل خروجی بدون پسوند
String fcBaseName(FcSettings s, FcFile f, {String custom = '', int index = 0, bool single = true}) {
  var base = f.stem;
  if (single && custom.trim().isNotEmpty) {
    base = custom.trim();
  } else {
    base = '${s.prefix}${f.stem}${s.suffix}';
  }
  base = base.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
  if (base.isEmpty) base = 'file_$index';
  return base;
}

// ====================================================================
// ویجت‌های مشترک
// ====================================================================

class FcSection extends StatelessWidget {
  const FcSection({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: toolCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(color: kToolGold, fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class FcOpt<T> {
  const FcOpt(this.label, this.value);
  final String label;
  final T value;
}

class FcChips<T> extends StatelessWidget {
  const FcChips({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  final List<FcOpt<T>> options;
  final T value;
  final ValueChanged<T> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: options.map((o) {
        final sel = o.value == value;
        return ChoiceChip(
          label: Text(o.label),
          selected: sel,
          showCheckmark: false,
          onSelected: enabled ? (_) => onChanged(o.value) : null,
          selectedColor: kToolGold,
          backgroundColor: const Color(0xff0b202c),
          labelStyle: TextStyle(
            color: sel ? Colors.black : Colors.white,
            fontWeight: FontWeight.w600,
          ),
          side: BorderSide(color: kToolGold.withValues(alpha: 0.35)),
        );
      }).toList(),
    );
  }
}

class FcSwitchRow extends StatelessWidget {
  const FcSwitchRow({
    super.key,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      activeThumbColor: kToolGold,
      title: Text(title, style: const TextStyle(color: Colors.white, fontSize: 14)),
      subtitle: subtitle == null
          ? null
          : Text(subtitle!, style: const TextStyle(color: Colors.white54, fontSize: 12)),
      value: value,
      onChanged: onChanged,
    );
  }
}

class FcBigButton extends StatelessWidget {
  const FcBigButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.color = kToolGold,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: ElevatedButton.icon(
        onPressed: onTap,
        icon: Icon(icon),
        label: Text(label, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.black,
          disabledBackgroundColor: Colors.white12,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
    );
  }
}

/// ردیف یک فایل (مشخصات، وضعیت، پیشرفت)
class FcFileTile extends StatelessWidget {
  const FcFileTile({
    super.key,
    required this.lang,
    required this.file,
    required this.infoLine,
    this.estimate,
    this.onRemove,
    this.onPreview,
    this.onShare,
  });

  final String lang;
  final FcFile file;
  final String infoLine;
  final String? estimate;
  final VoidCallback? onRemove;
  final VoidCallback? onPreview;
  final VoidCallback? onShare;

  @override
  Widget build(BuildContext context) {
    final saved = file.size - file.outSize;
    final pct = file.size > 0 ? saved * 100 / file.size : 0.0;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xff0b202c),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  file.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                ),
              ),
              if (onRemove != null)
                InkWell(
                  onTap: onRemove,
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(Icons.close_rounded, color: Colors.white54, size: 20),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(infoLine, style: const TextStyle(color: Colors.white60, fontSize: 12)),
          if (estimate != null && file.status == 'wait')
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(estimate!, style: const TextStyle(color: kFcAccent, fontSize: 12)),
            ),
          if (file.status == 'run') ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: file.progress > 0 ? file.progress.clamp(0.0, 1.0) : null,
              color: kFcAccent,
              backgroundColor: Colors.white12,
              minHeight: 6,
            ),
            const SizedBox(height: 4),
            Text(
              file.progress > 0
                  ? '${(file.progress * 100).round()}%'
                  : fcT(lang, 'در حال پردازش…', 'Processing…'),
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ],
          if (file.status == 'error')
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(file.error ?? '', style: const TextStyle(color: Color(0xffff8585), fontSize: 12)),
            ),
          if (file.status == 'cancel')
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                fcT(lang, 'لغو شد', 'Cancelled'),
                style: const TextStyle(color: Colors.orangeAccent, fontSize: 12),
              ),
            ),
          if (file.status == 'done') ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: _kv(fcT(lang, 'حجم اولیه', 'Original'), fcMb(file.size))),
                Expanded(child: _kv(fcT(lang, 'حجم نهایی', 'Final'), fcMb(file.outSize))),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: _kv(
                    saved >= 0 ? fcT(lang, 'صرفه‌جویی', 'Saved') : fcT(lang, 'افزایش حجم', 'Increase'),
                    fcMb(saved.abs()),
                    color: saved >= 0 ? kFcAccent : const Color(0xffff8585),
                  ),
                ),
                Expanded(
                  child: _kv(
                    fcT(lang, 'درصد کاهش', 'Reduction'),
                    '${pct.toStringAsFixed(1)}%',
                    color: saved >= 0 ? kFcAccent : const Color(0xffff8585),
                  ),
                ),
              ],
            ),
            if ((file.savedTo ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  fcT(lang, 'ذخیره شد در: ', 'Saved in: ') + file.savedTo!,
                  style: const TextStyle(color: Colors.white54, fontSize: 11),
                ),
              ),
            const SizedBox(height: 6),
            Row(
              children: [
                if (onPreview != null)
                  TextButton.icon(
                    onPressed: onPreview,
                    icon: const Icon(Icons.visibility_rounded, size: 18),
                    label: Text(fcT(lang, 'مشاهده', 'View')),
                    style: TextButton.styleFrom(foregroundColor: kToolGold),
                  ),
                if (onShare != null)
                  TextButton.icon(
                    onPressed: onShare,
                    icon: const Icon(Icons.share_rounded, size: 18),
                    label: Text(fcT(lang, 'اشتراک‌گذاری', 'Share')),
                    style: TextButton.styleFrom(foregroundColor: kToolGold),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _kv(String k, String v, {Color color = Colors.white}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(k, style: const TextStyle(color: Colors.white54, fontSize: 11)),
        const SizedBox(height: 2),
        Text(v, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 14)),
      ],
    );
  }
}

/// خلاصه‌ی کل پردازش گروهی
class FcTotals extends StatelessWidget {
  const FcTotals({super.key, required this.lang, required this.files});

  final String lang;
  final List<FcFile> files;

  @override
  Widget build(BuildContext context) {
    final done = files.where((f) => f.status == 'done').toList();
    if (done.length < 2) return const SizedBox.shrink();
    final orig = done.fold<int>(0, (a, f) => a + f.size);
    final now = done.fold<int>(0, (a, f) => a + f.outSize);
    final saved = orig - now;
    final pct = orig > 0 ? saved * 100 / orig : 0.0;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: toolCardDecoration(border: kFcAccent),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            fcT(lang, 'مجموع ${done.length} فایل', 'Total of ${done.length} files'),
            style: const TextStyle(color: kFcAccent, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            '${fcMb(orig)}  →  ${fcMb(now)}',
            style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            fcT(
              lang,
              'صرفه‌جویی ${fcMb(saved.abs())} (${pct.toStringAsFixed(1)}٪)',
              'Saved ${fcMb(saved.abs())} (${pct.toStringAsFixed(1)}%)',
            ),
            style: const TextStyle(color: Colors.white70),
          ),
        ],
      ),
    );
  }
}

// ====================================================================
// پیش‌نمایش
// ====================================================================

Future<void> fcShowImagePreview(BuildContext context, String path) {
  return showDialog<void>(
    context: context,
    builder: (_) => Dialog(
      backgroundColor: Colors.black,
      insetPadding: const EdgeInsets.all(12),
      child: InteractiveViewer(
        maxScale: 6,
        child: Image.file(File(path), fit: BoxFit.contain),
      ),
    ),
  );
}

Future<void> fcShowVideoPreview(BuildContext context, String path) {
  return showDialog<void>(
    context: context,
    builder: (_) => _FcVideoDialog(path: path),
  );
}

class _FcVideoDialog extends StatefulWidget {
  const _FcVideoDialog({required this.path});
  final String path;

  @override
  State<_FcVideoDialog> createState() => _FcVideoDialogState();
}

class _FcVideoDialogState extends State<_FcVideoDialog> {
  VideoPlayerController? _c;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    final c = VideoPlayerController.file(File(widget.path));
    _c = c;
    c.initialize().then((_) {
      if (!mounted) return;
      setState(() => _ready = true);
      c.play();
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    return Dialog(
      backgroundColor: Colors.black,
      insetPadding: const EdgeInsets.all(12),
      child: _ready && c != null
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AspectRatio(aspectRatio: c.value.aspectRatio, child: VideoPlayer(c)),
                VideoProgressIndicator(
                  c,
                  allowScrubbing: true,
                  colors: const VideoProgressColors(playedColor: kToolGold),
                ),
                IconButton(
                  color: Colors.white,
                  icon: ValueListenableBuilder<VideoPlayerValue>(
                    valueListenable: c,
                    builder: (_, v, __) => Icon(v.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded),
                  ),
                  onPressed: () => c.value.isPlaying ? c.pause() : c.play(),
                ),
              ],
            )
          : const SizedBox(
              height: 160,
              child: Center(child: CircularProgressIndicator(color: kToolGold)),
            ),
    );
  }
}
