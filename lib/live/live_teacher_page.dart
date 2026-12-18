import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:image_picker/image_picker.dart';

import 'live_link.dart';
import 'live_record.dart';

const MethodChannel _screenCh = MethodChannel('cyrus/livecall');
const MethodChannel _imageCh = MethodChannel('cyrus/image');

String liveClock(Duration d) {
  final h = d.inHours;
  final m = (d.inMinutes % 60).toString().padLeft(2, '0');
  final s = (d.inSeconds % 60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}

/// صفحهٔ معلم: دوربین خودش را مثل تماس تصویری می‌بیند؛ اسلاید بزرگ و تصویر معلم کوچک برای دانش‌آموزان.
class LiveTeacherPage extends StatefulWidget {
  const LiveTeacherPage({super.key, required this.groupId, required this.groupName});

  final int groupId;
  final String groupName;

  @override
  State<LiveTeacherPage> createState() => _LiveTeacherPageState();
}

class _LiveTeacherPageState extends State<LiveTeacherPage> {
  final TextEditingController _title = TextEditingController();
  final TextEditingController _chatC = TextEditingController();
  LiveQuality _quality = LiveQuality.low;
  bool _record = true;
  bool _starting = false;
  String _err = '';
  LiveTeacherHub? _hub;
  Timer? _tick;
  bool _finishing = false;

  @override
  void initState() {
    super.initState();
    _title.text = widget.groupName;
  }

  @override
  void dispose() {
    _tick?.cancel();
    _title.dispose();
    _chatC.dispose();
    _screen(false);
    _hub?.dispose();
    super.dispose();
  }

  Future<void> _screen(bool on) async {
    try {
      await _screenCh.invokeMethod('screen', {'on': on});
    } catch (_) {}
  }

  Future<void> _start() async {
    setState(() {
      _starting = true;
      _err = '';
    });
    final hub = LiveTeacherHub(
      groupId: widget.groupId,
      title: _title.text.trim().isEmpty ? widget.groupName : _title.text.trim(),
      quality: _quality,
      record: _record && _quality != LiveQuality.audio,
    );
    final ok = await hub.start();
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _starting = false;
        _err = hub.error == 'media'
            ? 'دسترسی به دوربین یا میکروفن داده نشد.'
            : (hub.error == 'net' ? 'اینترنت یا سرور در دسترس نیست.' : hub.error);
      });
      return;
    }
    await _screen(true);
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    setState(() {
      _hub = hub;
      _starting = false;
    });
  }

  Future<void> _pickSlides() async {
    final hub = _hub;
    if (hub == null) return;
    final picked = await ImagePicker().pickMultiImage();
    if (picked.isEmpty || !mounted) return;
    final files = picked.take(40).toList();
    final out = <Uint8List>[];
    for (final f in files) {
      try {
        final raw = await f.readAsBytes();
        Uint8List? c;
        try {
          final r = await _imageCh.invokeMethod<Uint8List>('compress', {'bytes': raw, 'maxSide': 1280, 'targetBytes': 160000});
          c = r;
        } catch (_) {}
        c ??= raw;
        if (c.length <= 700000) out.add(c);
      } catch (_) {}
    }
    if (out.isEmpty) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('عکسی خوانده نشد.')));
      return;
    }
    hub.setSlides(out);
  }

  Future<void> _confirmEnd() async {
    final hub = _hub;
    if (hub == null || _finishing) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('پایان کلاس؟'),
        content: Text(hub.recording ? 'کلاس برای همه بسته می‌شود و فیلم فشرده در گوشی شما ذخیره می‌شود.' : 'کلاس برای همه بسته می‌شود.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('ادامهٔ کلاس')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('پایان')),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() => _finishing = true);
    _tick?.cancel();
    await hub.end();
    await _screen(false);
    String msg = 'کلاس تمام شد.';
    final path = hub.recordedPath;
    if (path != null) {
      if (!mounted) return;
      unawaited(showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (c) => const AlertDialog(
          content: Row(children: [
            SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 3)),
            SizedBox(width: 16),
            Expanded(child: Text('در حال فشرده‌سازی و ذخیرهٔ فیلم کلاس...')),
          ]),
        ),
      ));
      final r = await LiveSaver.compressAndSave(path, name: 'class');
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
      msg = r.ok ? 'کلاس تمام شد. فیلم (${(r.sizeBytes / 1048576).toStringAsFixed(1)} مگابایت) در گالری ذخیره شد.' : 'کلاس تمام شد ولی ذخیرهٔ فیلم انجام نشد.';
    } else if (hub.recording || _record) {
      msg = 'کلاس تمام شد. ضبط روی این گوشی انجام نشد.';
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final hub = _hub;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: PopScope(
        canPop: hub == null,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _confirmEnd();
        },
        child: hub == null ? _setup(context) : _live(context, hub),
      ),
    );
  }

  // ---------------- تنظیم قبل از شروع ----------------
  Widget _setup(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('شروع کلاس آنلاین')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('گروه: ${widget.groupName}', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          TextField(controller: _title, maxLength: 80, decoration: const InputDecoration(labelText: 'عنوان کلاس', border: OutlineInputBorder())),
          const SizedBox(height: 8),
          const Text('کیفیت ارسال', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, children: [
            ChoiceChip(label: const Text('فقط صدا + اسلاید'), selected: _quality == LiveQuality.audio, onSelected: (_) => setState(() => _quality = LiveQuality.audio)),
            ChoiceChip(label: const Text('کم‌حجم (۲۴۰p)'), selected: _quality == LiveQuality.low, onSelected: (_) => setState(() => _quality = LiveQuality.low)),
            ChoiceChip(label: const Text('متوسط (۳۶۰p)'), selected: _quality == LiveQuality.normal, onSelected: (_) => setState(() => _quality = LiveQuality.normal)),
          ]),
          const SizedBox(height: 4),
          const Text(
            'برای اینترنت ضعیف، «کم‌حجم» یا «فقط صدا» را بزنید. هر دانش‌آموز یک اتصال جدا از گوشی شما می‌گیرد، پس آپلود و باتری شما به تعداد بیننده‌ها بستگی دارد.',
            style: TextStyle(fontSize: 12, color: Colors.black54),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _record && _quality != LiveQuality.audio,
            onChanged: _quality == LiveQuality.audio ? null : (v) => setState(() => _record = v),
            title: const Text('ذخیرهٔ خودکار فیلم کلاس در گوشی من'),
            subtitle: const Text('بعد از پایان فشرده و در گالری ذخیره می‌شود؛ روی سرور ذخیره نمی‌شود.'),
          ),
          if (_err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_err, style: const TextStyle(color: Colors.red))),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _starting ? null : _start,
            icon: _starting ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.sensors),
            label: Text(_starting ? 'در حال شروع...' : 'شروع کلاس و اعلان به اعضا'),
          ),
        ],
      ),
    );
  }

  // ---------------- کلاس زنده ----------------
  Widget _live(BuildContext context, LiveTeacherHub hub) {
    return ListenableBuilder(
      listenable: hub,
      builder: (context, _) {
        final hasSlide = hub.page >= 0 && hub.page < hub.slides.length;
        return Scaffold(
          backgroundColor: Colors.black,
          body: SafeArea(
            child: Stack(children: [
              Positioned.fill(
                child: hasSlide
                    ? InteractiveViewer(child: Center(child: Image.memory(hub.slides[hub.page], fit: BoxFit.contain, gaplessPlayback: true)))
                    : (hub.hasVideo
                        ? RTCVideoView(hub.localRenderer, mirror: true, objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover)
                        : const Center(child: Icon(Icons.mic, color: Colors.white54, size: 96))),
              ),
              // تصویر کوچک معلم (همان چیزی که دانش‌آموزها می‌بینند)
              if (hasSlide && hub.hasVideo)
                Positioned(
                  top: 56,
                  left: 10,
                  width: 96,
                  height: 128,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: RTCVideoView(hub.localRenderer, mirror: true, objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover),
                  ),
                ),
              // نوار بالا
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: Container(
                  color: Colors.black54,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(children: [
                    Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), decoration: BoxDecoration(color: Colors.red, borderRadius: BorderRadius.circular(6)), child: const Text('زنده', style: TextStyle(color: Colors.white, fontSize: 12))),
                    const SizedBox(width: 8),
                    Expanded(child: Text(hub.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white))),
                    if (hub.recording) const Padding(padding: EdgeInsets.only(left: 8), child: Icon(Icons.fiber_manual_record, color: Colors.redAccent, size: 14)),
                    const Icon(Icons.people, color: Colors.white70, size: 18),
                    const SizedBox(width: 4),
                    Text('${hub.viewers}/${hub.maxViewers}', style: const TextStyle(color: Colors.white)),
                    const SizedBox(width: 10),
                    Text(liveClock(DateTime.now().difference(hub.startedAt)), style: const TextStyle(color: Colors.white70)),
                  ]),
                ),
              ),
              if (hub.error == 'net')
                Positioned(
                  top: 50,
                  left: 0,
                  right: 0,
                  child: Container(color: Colors.orange, padding: const EdgeInsets.all(6), child: const Text('اینترنت شما ضعیف است؛ ورود بیننده‌های جدید ممکن است دیر شود.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12))),
                ),
              if (hub.ended && !_finishing)
                Positioned.fill(
                  child: Container(
                    color: Colors.black87,
                    child: Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Text('این کلاس از سمت مدیر گروه بسته شد.', style: TextStyle(color: Colors.white)),
                        const SizedBox(height: 12),
                        FilledButton(onPressed: () async {
                          setState(() => _finishing = true);
                          await hub.end();
                          await _screen(false);
                          if (mounted) Navigator.of(context).pop();
                        }, child: const Text('خروج')),
                      ]),
                    ),
                  ),
                ),
              // کنترل‌ها
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  color: Colors.black54,
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    if (hub.slides.isNotEmpty)
                      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        IconButton(onPressed: hub.page > 0 ? hub.prev : null, icon: const Icon(Icons.chevron_right), color: Colors.white),
                        Text('اسلاید ${hub.page + 1} از ${hub.slides.length}', style: const TextStyle(color: Colors.white)),
                        IconButton(onPressed: hub.page < hub.slides.length - 1 ? hub.next : null, icon: const Icon(Icons.chevron_left), color: Colors.white),
                      ]),
                    Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                      _btn(hub.micOn ? Icons.mic : Icons.mic_off, hub.micOn ? 'میکروفن' : 'بی‌صدا', hub.toggleMic, off: !hub.micOn),
                      if (hub.hasVideo) _btn(hub.camOn ? Icons.videocam : Icons.videocam_off, 'دوربین', hub.toggleCam, off: !hub.camOn),
                      if (hub.hasVideo) _btn(Icons.cameraswitch, 'چرخش', () => hub.flip()),
                      _btn(Icons.slideshow, 'اسلاید', _pickSlides),
                      _btn(Icons.chat, 'چت', () => _chatSheet(hub)),
                      _btn(Icons.pan_tool, hub.hands > 0 ? 'دست (${hub.hands})' : 'دست‌ها', () => _handsSheet(hub), badge: hub.hands > 0),
                      _btn(Icons.call_end, 'پایان', _confirmEnd, danger: true),
                    ]),
                  ]),
                ),
              ),
            ]),
          ),
        );
      },
    );
  }

  Widget _btn(IconData i, String label, VoidCallback onTap, {bool off = false, bool danger = false, bool badge = false}) {
    final c = danger ? Colors.redAccent : (off ? Colors.orangeAccent : (badge ? Colors.amber : Colors.white));
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(i, color: c), Text(label, style: TextStyle(color: c, fontSize: 10))]),
      ),
    );
  }

  void _chatSheet(LiveTeacherHub hub) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (c) => Directionality(
        textDirection: TextDirection.rtl,
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(c).viewInsets.bottom),
          child: SizedBox(
            height: MediaQuery.of(c).size.height * 0.6,
            child: ListenableBuilder(
              listenable: hub,
              builder: (c, _) => Column(children: [
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    const Text('چت دانش‌آموزان:'),
                    ChoiceChip(label: const Text('بسته'), selected: hub.mode == LiveChatMode.closed, onSelected: (_) => hub.setMode(LiveChatMode.closed)),
                    ChoiceChip(label: const Text('با تأیید من'), selected: hub.mode == LiveChatMode.approval, onSelected: (_) => hub.setMode(LiveChatMode.approval)),
                    ChoiceChip(label: const Text('باز'), selected: hub.mode == LiveChatMode.open, onSelected: (_) => hub.setMode(LiveChatMode.open)),
                  ]),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView.builder(
                    reverse: true,
                    itemCount: hub.chat.length,
                    itemBuilder: (c, i) {
                      final m = hub.chat[hub.chat.length - 1 - i];
                      return ListTile(dense: true, title: Text(m.from, style: TextStyle(fontSize: 12, color: m.teacher ? Colors.teal : Colors.black54)), subtitle: Text(m.text, style: const TextStyle(color: Colors.black87)));
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(children: [
                    Expanded(child: TextField(controller: _chatC, maxLength: 300, decoration: const InputDecoration(counterText: '', hintText: 'پیام معلم...', border: OutlineInputBorder()), onSubmitted: (_) => _sendChat(hub))),
                    IconButton(onPressed: () => _sendChat(hub), icon: const Icon(Icons.send)),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  void _sendChat(LiveTeacherHub hub) {
    hub.sendChat(_chatC.text, 'معلم');
    _chatC.clear();
  }

  void _handsSheet(LiveTeacherHub hub) {
    showModalBottomSheet<void>(
      context: context,
      builder: (c) => Directionality(
        textDirection: TextDirection.rtl,
        child: ListenableBuilder(
          listenable: hub,
          builder: (c, _) {
            final list = hub.peerList;
            if (list.isEmpty) return const SizedBox(height: 120, child: Center(child: Text('هنوز کسی وصل نشده است.')));
            return ListView(
              shrinkWrap: true,
              children: [
                for (final p in list)
                  ListTile(
                    leading: Icon(p.hand ? Icons.pan_tool : Icons.person, color: p.hand ? Colors.amber : null),
                    title: Text(p.name),
                    subtitle: Text(p.allowed ? 'اجازهٔ نوشتن دارد' : (p.hand ? 'دست بالا برده' : '')),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      TextButton(onPressed: () => hub.allow(p.id, !p.allowed), child: Text(p.allowed ? 'گرفتن اجازه' : 'اجازهٔ نوشتن')),
                      IconButton(tooltip: 'حذف از کلاس', onPressed: () => hub.kick(p.id), icon: const Icon(Icons.person_remove)),
                    ]),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
