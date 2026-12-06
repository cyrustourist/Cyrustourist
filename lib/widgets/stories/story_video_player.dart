import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../services/story_video_service.dart';

/// پخش‌کنندهٔ ویدیوی استوری. ابتدا فایل (کمتر از ~۱ مگابایت) در کش گوشی دانلود می‌شود،
/// بعد از روی فایل پخش می‌شود؛ پس دانلود دوباره و مشکل Range ندارد.
/// زمان‌بندی نوار پیشرفت با خود صفحهٔ نمایش است: onReady مدت واقعی را می‌دهد.
class StoryVideoPlayer extends StatefulWidget {
  const StoryVideoPlayer({
    super.key,
    required this.storyId,
    required this.paused,
    required this.onReady,
    required this.onError,
  });

  final int storyId;
  final ValueNotifier<bool> paused;
  final void Function(Duration d) onReady;
  final VoidCallback onError;

  @override
  State<StoryVideoPlayer> createState() => _StoryVideoPlayerState();
}

class _StoryVideoPlayerState extends State<StoryVideoPlayer> {
  VideoPlayerController? _c;
  bool _ready = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    widget.paused.addListener(_sync);
    _load();
  }

  Future<void> _load() async {
    final f = await StoryVideoCache.get(widget.storyId);
    if (!mounted) return;
    if (f == null) return _fail();
    final c = VideoPlayerController.file(f);
    _c = c;
    try {
      await c.initialize().timeout(const Duration(seconds: 12));
      await c.setLooping(false);
    } catch (_) {
      return _fail();
    }
    if (!mounted) return;
    setState(() => _ready = true);
    var d = c.value.duration;
    if (d < const Duration(seconds: 1)) d = const Duration(seconds: 1);
    if (d > const Duration(seconds: 20)) d = const Duration(seconds: 20);
    // GIF/ویدیوی خیلی کوتاه: تکرار شود و حداقل ۴ ثانیه نمایش داده شود
    if (d < const Duration(seconds: 4)) {
      await c.setLooping(true);
      d = const Duration(seconds: 4);
    }
    widget.onReady(d);
    _sync();
  }

  void _fail() {
    if (!mounted) return;
    setState(() => _failed = true);
    widget.onError();
  }

  void _sync() {
    final c = _c;
    if (c == null || !_ready) return;
    if (widget.paused.value) {
      if (c.value.isPlaying) c.pause();
    } else {
      if (!c.value.isPlaying) c.play();
    }
  }

  @override
  void dispose() {
    widget.paused.removeListener(_sync);
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.videocam_off_rounded, color: Colors.white38, size: 48),
          const SizedBox(height: 8),
          Text(SV.t('play_fail'), style: const TextStyle(color: Colors.white54)),
        ]),
      );
    }
    final c = _c;
    if (!_ready || c == null) {
      final pn = StoryVideoCache.progressOf(widget.storyId);
      return Container(
        decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xff0b2a3a), Color(0xff050d14)])),
        alignment: Alignment.center,
        child: ValueListenableBuilder<double>(
          valueListenable: pn,
          builder: (context, v, _) => Column(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(
              width: 64,
              height: 64,
              child: CircularProgressIndicator(value: v <= 0.01 ? null : v, strokeWidth: 4, color: const Color(0xffffd36a), backgroundColor: Colors.white12),
            ),
            const SizedBox(height: 14),
            Text(v <= 0.01 ? SV.t('loading') : '${SV.t(v >= 1 ? 'preparing' : 'loading')} ${(v * 100).round()}٪', style: const TextStyle(color: Colors.white70, fontSize: 13.5)),
          ]),
        ),
      );
    }
    return Center(
      child: AspectRatio(aspectRatio: c.value.aspectRatio == 0 ? 9 / 16 : c.value.aspectRatio, child: VideoPlayer(c)),
    );
  }
}
