import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:path_provider/path_provider.dart';

import '../services/story_video_service.dart';

/// ضبط کلاس روی گوشی معلم + فشرده‌سازی بعد از پایان + ذخیرهٔ خودکار در گالری.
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
  const LiveSaveResult({required this.ok, this.sizeBytes = 0, this.message = ''});
  final bool ok;
  final int sizeBytes;
  final String message;
}

class LiveSaver {
  static const MethodChannel _video = MethodChannel('cyrus/video');
  static const MethodChannel _save = MethodChannel('cyrus/liveclass');

  /// فشرده‌سازی (حدود ۳۰۰ کیلوبیت، ۳۶۰p، ۱۵ فریم) و ذخیره در گالری (Movies/Cyrustourist).
  static Future<LiveSaveResult> compressAndSave(String input, {String name = 'class'}) async {
    String? out;
    var saved = false;
    try {
      final probe = await StoryVideoService.probe(input);
      final dur = (probe?.durationMs ?? 0) > 0 ? probe!.durationMs : 3 * 3600 * 1000;
      final dir = await getTemporaryDirectory();
      out = '${dir.path}/live_small_${DateTime.now().millisecondsSinceEpoch}.mp4';
      Map? r;
      for (final soft in [false, true]) {
        try {
          r = await _video.invokeMethod<Map>('compress', {
            'input': input,
            'output': out,
            'startMs': 0,
            'endMs': dur,
            'maxMs': dur + 1000,
            'shortSide': 360,
            'bitrate': 300000,
            'exact': true,
            'cbr': true,
            'audioBitrate': 32000,
            'fps': 15,
            'mute': false,
            'soft': soft,
            'codec': 'avc',
          });
          if (r != null && ((r['size'] as num?)?.toInt() ?? 0) > 0) break;
        } on PlatformException catch (e) {
          debugPrint('LiveSaver compress(soft=$soft): ${e.code} ${e.message}');
        }
      }
      var use = out;
      var size = (r?['size'] as num?)?.toInt() ?? 0;
      if (size <= 0) {
        // فشرده‌سازی نشد: همان فایل اصلی را ذخیره کن تا ضبط از بین نرود
        use = input;
        size = await File(input).length();
      }
      final stamp = DateTime.now();
      final fname =
          '${name}_${stamp.year}${stamp.month.toString().padLeft(2, '0')}${stamp.day.toString().padLeft(2, '0')}_${stamp.hour.toString().padLeft(2, '0')}${stamp.minute.toString().padLeft(2, '0')}.mp4';
      final ok = await _save.invokeMethod<bool>('saveVideo', {'path': use, 'name': fname}) ?? false;
      saved = ok;
      return LiveSaveResult(ok: ok, sizeBytes: size, message: ok ? '' : 'save');
    } catch (e) {
      debugPrint('LiveSaver failed: $e');
      return LiveSaveResult(ok: false, message: '$e');
    } finally {
      // فایل خام فقط وقتی پاک می‌شود که ذخیره در گالری موفق بوده باشد؛ وگرنه ضبط از بین نمی‌رود.
      for (final p in [if (saved) input, out]) {
        if (p == null) continue;
        try {
          await File(p).delete();
        } catch (_) {}
      }
    }
  }
}
