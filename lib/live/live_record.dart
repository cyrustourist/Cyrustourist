import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:path_provider/path_provider.dart';

import '../services/story_video_service.dart';
import 'live_config.dart';

/// ضبط کلاس روی گوشی استاد + همترازی صدا/تصویر + فشرده‌سازی (مثلاً ۴۸۰p) + ذخیرهٔ خودکار در گالری.
/// هیچ چیزی به سرور فرستاده نمی‌شود.
class LiveRecorder {
  MediaRecorder? _rec;
  String? path;
  bool running = false;

  Future<bool> start(MediaStreamTrack video) async {
    try {
      final dir = await getTemporaryDirectory();
      path = '${dir.path}/live_${DateTime.now().millisecondsSinceEpoch}.mp4';
      _rec = MediaRecorder();
      await _rec!.start(path!, videoTrack: video, audioChannel: RecorderAudioChannel.INPUT);
      running = true;
      return true;
    } catch (e) {
      debugPrint('LiveRecorder start failed: $e');
      running = false;
      return false;
    }
  }

  /// مسیر فایل ضبط‌شده یا null
  Future<String?> stop() async {
    if (_rec == null) return null;
    try {
      await _rec!.stop();
    } catch (e) {
      debugPrint('LiveRecorder stop failed: $e');
    }
    running = false;
    final p = path;
    if (p == null) return null;
    final f = File(p);
    if (await f.exists() && await f.length() > 20000) return p;
    return null;
  }
}

class LiveSaveResult {
  const LiveSaveResult({required this.ok, this.sizeBytes = 0, this.stage = '', this.detail = '', this.note = ''});
  final bool ok;
  final int sizeBytes;
  final String stage; // مرحله‌ای که شکست خورد: align | probe | compress | save
  final String detail;
  final String note; // توضیح موفق ولی با هشدار (مثلاً فایل بدون فشرده‌سازی ذخیره شد)
}

class LiveSaver {
  static const MethodChannel _video = MethodChannel('cyrus/video');
  static const MethodChannel _save = MethodChannel('cyrus/liveclass');

  static Future<bool> _good(String p) async {
    final f = File(p);
    return await f.exists() && await f.length() > 20000;
  }

  /// ۱) همترازی صدا و تصویر  ۲) فشرده‌سازی طبق کیفیت انتخابی (مثلاً ارتفاع ۴۸۰)  ۳) ذخیره در گالری
  static Future<LiveSaveResult> compressAndSave(String input, {required LiveTier tier, String name = 'class', int audioKbps = 40}) async {
    final temps = <String>[];
    var stage = 'align';
    var saved = false;
    try {
      final dir = await getTemporaryDirectory();
      final ts = DateTime.now().millisecondsSinceEpoch;
      var src = input;
      var note = '';

      // ۱) همترازی (فقط بسته‌بندی دوباره؛ سریع)
      try {
        final aligned = '${dir.path}/live_aligned_$ts.mp4';
        temps.add(aligned);
        final r = await _save.invokeMethod<Map>('align', {'input': input, 'output': aligned});
        if (r != null && r['ok'] == true && await _good(aligned)) {
          src = aligned;
        } else {
          note = 'همترازی صدا و تصویر انجام نشد (${r?['err'] ?? ''})';
        }
      } on PlatformException catch (e) {
        note = 'همترازی صدا و تصویر انجام نشد (${e.code})';
      }

      // ۲) فشرده‌سازی
      stage = 'probe';
      final pr = await StoryVideoService.probe(src);
      final w = pr?.width ?? 0;
      final h = pr?.height ?? 0;
      final dur = (pr?.durationMs ?? 0) > 0 ? pr!.durationMs : 3 * 3600 * 1000;
      final short = (w > 0 && h > 0) ? math.min(w, h) : 0;
      final wantH = tier.recH > 0 ? tier.recH : (short > 0 ? short : 480);
      final targetShort = (short > 0 && short > wantH) ? wantH : (short > 0 ? short : wantH);
      var kbps = tier.recKbps > 0 ? tier.recKbps : 600;
      if (targetShort < wantH) {
        final ratio = targetShort / wantH;
        kbps = math.max(200, (kbps * ratio * ratio).round());
      }
      final fps = math.min(24, tier.fps > 0 ? tier.fps : 24);

      stage = 'compress';
      String use = src;
      int size = 0;
      final out = '${dir.path}/live_small_$ts.mp4';
      temps.add(out);
      String err = '';
      for (final soft in [false, true]) {
        try {
          final r = await _video.invokeMethod<Map>('compress', {
            'input': src,
            'output': out,
            'startMs': 0,
            'endMs': dur,
            'maxMs': dur + 1000,
            'shortSide': targetShort,
            'bitrate': kbps * 1000,
            'exact': true,
            'cbr': true,
            'audioBitrate': audioKbps.clamp(16, 128).toInt() * 1000,
            'fps': fps,
            'mute': false,
            'soft': soft,
            'codec': 'avc',
          });
          size = (r?['size'] as num?)?.toInt() ?? 0;
          if (size > 0 && await _good(out)) {
            use = out;
            break;
          }
        } on PlatformException catch (e) {
          err = '${e.code}';
          debugPrint('LiveSaver compress(soft=$soft): ${e.code} ${e.message}');
        }
      }
      if (use == src) {
        // فشرده‌سازی نشد: همان فایل همتراز‌شده را ذخیره می‌کنیم تا ضبط از بین نرود
        size = await File(src).length();
        note = note.isEmpty ? 'فشرده‌سازی انجام نشد ($err)؛ فیلم با حجم اصلی ذخیره شد' : '$note؛ فشرده‌سازی هم انجام نشد ($err)';
      }

      // ۳) ذخیره در گالری
      stage = 'save';
      final st = DateTime.now();
      final fname =
          '${name}_${st.year}${st.month.toString().padLeft(2, '0')}${st.day.toString().padLeft(2, '0')}_${st.hour.toString().padLeft(2, '0')}${st.minute.toString().padLeft(2, '0')}.mp4';
      final ok = await _save.invokeMethod<bool>('saveVideo', {'path': use, 'name': fname}) ?? false;
      saved = ok;
      if (!ok) return LiveSaveResult(ok: false, stage: 'save', detail: 'گالری فایل را قبول نکرد');
      return LiveSaveResult(ok: true, sizeBytes: size, note: note);
    } catch (e) {
      debugPrint('LiveSaver failed at $stage: $e');
      return LiveSaveResult(ok: false, stage: stage, detail: '$e');
    } finally {
      // فایل خام فقط وقتی پاک می‌شود که ذخیره در گالری موفق بوده باشد
      for (final p in [if (saved) input, ...temps]) {
        try {
          await File(p).delete();
        } catch (_) {}
      }
    }
  }
}
