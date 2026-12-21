import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:path_provider/path_provider.dart';

import 'package:flutter/material.dart';

import '../services/safe_prefs.dart';

/// میکروفن WebRTC فقط وقتی صدا تحویل می‌دهد که یک اتصال در حال فرستادن صدا باشد.
/// بدون شاگرد، ضبط‌کننده منتظر صدا می‌ماند و فایلی ساخته نمی‌شود؛ و اگر شاگرد دیر برسد، صدا از تصویر جلو می‌افتد.
/// این کلاس یک اتصال داخلی روی خود گوشی می‌سازد (بدون مصرف اینترنت) تا صدا از اولِ ضبط تا آخر جاری باشد.
class LiveAudioKeeper {
  RTCPeerConnection? _a;
  RTCPeerConnection? _b;

  Future<bool> start(MediaStream local) async {
    try {
      final audio = local.getAudioTracks();
      if (audio.isEmpty) return false;
      const cfg = <String, dynamic>{'iceServers': <dynamic>[], 'sdpSemantics': 'unified-plan'};
      final a = _a = await createPeerConnection(cfg);
      final b = _b = await createPeerConnection(cfg);
      final connected = Completer<bool>();
      final toA = <RTCIceCandidate>[];
      final toB = <RTCIceCandidate>[];
      var ready = false;
      a.onIceCandidate = (c) {
        if (ready) {
          unawaited(b.addCandidate(c));
        } else {
          toB.add(c);
        }
      };
      b.onIceCandidate = (c) {
        if (ready) {
          unawaited(a.addCandidate(c));
        } else {
          toA.add(c);
        }
      };
      a.onConnectionState = (s) {
        if (s == RTCPeerConnectionState.RTCPeerConnectionStateConnected && !connected.isCompleted) connected.complete(true);
      };
      // سمت گیرنده بی‌صدا است تا استاد صدای خودش را نشنود
      b.onTrack = (e) => e.track.enabled = false;
      await a.addTrack(audio.first, local);
      final offer = await a.createOffer();
      await a.setLocalDescription(offer);
      await b.setRemoteDescription(offer);
      final answer = await b.createAnswer();
      await b.setLocalDescription(answer);
      await a.setRemoteDescription(answer);
      ready = true;
      for (final c in toA) {
        await a.addCandidate(c);
      }
      for (final c in toB) {
        await b.addCandidate(c);
      }
      final ok = await connected.future.timeout(const Duration(seconds: 4), onTimeout: () => false);
      // کمی صبر تا میکروفن واقعاً شروع به تحویل صدا کند
      if (ok) await Future<void>.delayed(const Duration(milliseconds: 300));
      return ok;
    } catch (e) {
      debugPrint('LiveAudioKeeper failed: $e');
      return false;
    }
  }

  Future<void> stop() async {
    try {
      await _a?.close();
      await _b?.close();
    } catch (_) {}
    _a = null;
    _b = null;
  }
}

/// ضبط کلاس روی گوشی استاد؛ بعد از پایان بدون فشرده‌سازی و با همترازی صدا/تصویر مستقیم در گالری ذخیره می‌شود.
/// هیچ چیزی به سرور فرستاده نمی‌شود و اینترنتی مصرف نمی‌شود.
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

/// تنظیم «ذخیرهٔ فیلم کلاس در گوشی»: روشن/خاموش، پیش‌فرض روشن.
class LiveSavePref {
  static const String key = 'live_save_video';

  static Future<bool> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      return p.getBool(key) ?? true;
    } catch (_) {
      return true;
    }
  }

  static Future<void> save(bool v) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(key, v);
    } catch (_) {}
  }
}

/// جابه‌جایی صدا در فیلم ذخیره‌شده (میلی‌ثانیه): مثبت = صدا زودتر. وقتی صدا از تصویر دیرتر شنیده می‌شود افزایشش دهید.
class LiveAudioShiftPref {
  static const String key = 'live_audio_shift_ms';
  static const int defaultMs = 250;

  static Future<int> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      return (p.getInt(key) ?? defaultMs).clamp(-1000, 1500).toInt();
    } catch (_) {
      return defaultMs;
    }
  }

  static Future<void> save(int v) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setInt(key, v);
    } catch (_) {}
  }
}

class LiveSaveResult {
  const LiveSaveResult({required this.ok, this.sizeBytes = 0, this.stage = '', this.detail = '', this.note = ''});
  final bool ok;
  final int sizeBytes;
  final String stage; // مرحله‌ای که شکست خورد
  final String detail;
  final String note; // توضیح موفق ولی با هشدار (مثلاً اختلاف طول صدا و تصویر)
}

class LiveSaver {
  static const MethodChannel _save = MethodChannel('cyrus/liveclass');

  /// ضبط خام را بدون فشرده‌سازی مستقیم در گالری (Movies/Cyrustourist) می‌نویسد.
  /// کیفیت و فرمت همان است که استاد برای کلاس انتخاب کرده؛ همترازی صدا و تصویر داخل همین مرحله و در خود اندروید انجام می‌شود.
  static Future<LiveSaveResult> saveDirect(String input, {String name = 'class'}) async {
    var saved = false;
    try {
      final st = DateTime.now();
      String two(int v) => v.toString().padLeft(2, '0');
      final fname = '${name}_${st.year}${two(st.month)}${two(st.day)}_${two(st.hour)}${two(st.minute)}${two(st.second)}.mp4';
      final shift = await LiveAudioShiftPref.load();
      final r = await _save.invokeMethod<Map>('saveDirect', {'input': input, 'name': fname, 'audioShiftMs': shift});
      if (r == null || r['ok'] != true) {
        return LiveSaveResult(ok: false, stage: 'save', detail: '${r?['err'] ?? 'unknown'}');
      }
      saved = true;
      final size = (r['size'] as num?)?.toInt() ?? 0;
      final drift = (r['driftMs'] as num?)?.toInt() ?? 0;
      final off = (r['offsetMs'] as num?)?.toInt() ?? 0;
      var note = '';
      if (r['hasAudio'] != true) {
        note = 'در این ضبط صدایی ثبت نشده بود.';
      } else if (drift.abs() > 100 || off.abs() > 100) {
        note = 'اختلاف زمان صدا و تصویر در ضبط خام: شروع ${off}ms، طول ${drift}ms (جابه‌جایی صدا: ${shift}ms)';
      }
      return LiveSaveResult(ok: true, sizeBytes: size, note: note);
    } on PlatformException catch (e) {
      debugPrint('LiveSaver failed: ${e.code} ${e.message}');
      return LiveSaveResult(ok: false, stage: 'save', detail: '${e.code} ${e.message ?? ''}');
    } catch (e) {
      debugPrint('LiveSaver failed: $e');
      return LiveSaveResult(ok: false, stage: 'save', detail: '$e');
    } finally {
      // فایل خام فقط وقتی پاک می‌شود که ذخیره در گالری موفق بوده باشد
      if (saved) {
        try {
          await File(input).delete();
        } catch (_) {}
      }
    }
  }
}

/// آیکون چرخان و زیبای «دارم ذخیره می‌کنم»: حلقهٔ رنگیِ در حال چرخش با فیلم و فلش دانلود در وسط.
class LiveSavingIcon extends StatefulWidget {
  const LiveSavingIcon({super.key, this.size = 84});
  final double size;

  @override
  State<LiveSavingIcon> createState() => _LiveSavingIconState();
}

class _LiveSavingIconState extends State<LiveSavingIcon> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return SizedBox(
      width: s,
      height: s,
      child: Stack(
        alignment: Alignment.center,
        children: [
          RotationTransition(
            turns: _c,
            child: Container(
              width: s,
              height: s,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: SweepGradient(colors: [Color(0x00B074FF), Color(0xFFB074FF), Color(0xFFFF7BC8), Color(0xFFFFC83D), Color(0x00B074FF)]),
                boxShadow: [BoxShadow(color: Color(0x55B074FF), blurRadius: 14)],
              ),
            ),
          ),
          Container(
            width: s - 12,
            height: s - 12,
            decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
            alignment: Alignment.center,
            child: AnimatedBuilder(
              animation: _c,
              builder: (_, __) {
                final t = math.sin(_c.value * 2 * math.pi);
                return Transform.translate(
                  offset: Offset(0, t * 2.5),
                  child: Stack(alignment: Alignment.center, children: [
                    Icon(Icons.movie_creation_rounded, size: s * .42, color: const Color(0xFF8E4DFF)),
                    Positioned(bottom: s * .1, right: s * .14, child: Icon(Icons.download_for_offline_rounded, size: s * .24, color: const Color(0xFFE5368F))),
                  ]),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
