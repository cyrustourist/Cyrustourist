import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';

import 'live_api.dart';
import 'live_config.dart';
import 'live_link.dart';
import 'live_record.dart';
import 'live_widgets.dart';
import '../pages/games/game_invite.dart' show InvitePage;

const MethodChannel _screenCh = MethodChannel('cyrus/livecall');
const MethodChannel _imageCh = MethodChannel('cyrus/image');

String liveClock(Duration d) {
  final h = d.inHours;
  final m = (d.inMinutes % 60).toString().padLeft(2, '0');
  final s = (d.inSeconds % 60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}

/// صفحهٔ استاد: دوربین خودش را مثل تماس تصویری می‌بیند؛ اسلاید بزرگ و تصویر استاد کوچک برای دانش‌آموزان.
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
  LiveConfig _cfg = LiveConfig.fallback;
  bool _cfgLoaded = false;
  int _tierId = 2;
  bool _record = true;
  int _audioShift = LiveAudioShiftPref.defaultMs;
  bool _starting = false;
  String _err = '';
  LiveTeacherHub? _hub;
  Timer? _tick;
  bool _finishing = false;
  bool _rosterOpen = false;

  bool get _coinOk => _cfg.coinCost <= 0 || _cfg.balance >= _cfg.coinCost;

  @override
  void initState() {
    super.initState();
    _title.text = widget.groupName;
    LiveSavePref.load().then((v) {
      if (mounted) setState(() => _record = v);
    });
    LiveAudioShiftPref.load().then((v) {
      if (mounted) setState(() => _audioShift = v);
    });
    _loadCfg();
  }

  Future<void> _loadCfg() async {
    final c = await LiveApi.config(fresh: true, groupId: widget.groupId);
    if (!mounted) return;
    setState(() {
      _cfg = c;
      _tierId = c.defaultTier;
      _cfgLoaded = true;
    });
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

  /// مجوزها را دستی و با توضیح می‌گیریم (دوربین فقط اگر کیفیت تصویر دارد).
  Future<bool> _ensurePermissions(LiveTier tier) async {
    final need = <Permission>[Permission.microphone, if (tier.video) Permission.camera];
    final res = await need.request();
    final denied = res.entries.where((e) => !e.value.isGranted).toList();
    if (denied.isEmpty) return true;
    final forever = denied.any((e) => e.value.isPermanentlyDenied);
    if (!mounted) return false;
    final go = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('مجوز لازم است'),
        content: Text('برای کلاس، دسترسی به ${tier.video ? 'دوربین و میکروفن' : 'میکروفن'} لازم است.${forever ? '\nاز تنظیمات برنامه آن را فعال کنید.' : ''}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(forever ? 'باز کردن تنظیمات' : 'دوباره')),
        ],
      ),
    );
    if (go == true) {
      if (forever) {
        await openAppSettings();
        return false;
      }
      return _ensurePermissions(tier);
    }
    return false;
  }

  Future<void> _start() async {
    final tier = _cfg.tier(_tierId);
    setState(() {
      _starting = true;
      _err = '';
    });
    if (!await _ensurePermissions(tier)) {
      if (mounted) setState(() => _starting = false);
      return;
    }
    final hub = LiveTeacherHub(
      groupId: widget.groupId,
      title: _title.text.trim().isEmpty ? widget.groupName : _title.text.trim(),
      cfg: _cfg,
      tierId: _tierId,
      record: _record && tier.video,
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
      _rosterOpen = hub.cfg.roster;
    });
  }

  Future<void> _confirmStart() async {
    final cost = _cfg.coinCost;
    if (cost <= 0) {
      await _start();
      return;
    }
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('ایجاد لایو'),
        content: Text('برای ایجاد لایو $cost سکه CYR از موجودی شما رزرو می‌شود.\nموجودی شما: ${_cfg.balance} سکه\n\nاگر شاگردی وارد کلاس شود، بعد از زدن «پایان» کسر می‌شود؛ وگرنه برمی‌گردد. تأیید می‌کنید؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('تأیید و شروع')),
        ],
      ),
    );
    if (yes == true && mounted) await _start();
  }

  Widget _coinCard() {
    final ok = _coinOk;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: ok ? const [Color(0xFFE8F5E9), Color(0xFFC8E6C9)] : const [Color(0xFFFFEBEE), Color(0xFFFFCDD2)]),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ok ? const Color(0xFF81C784) : const Color(0xFFE57373)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Text('🪙', style: TextStyle(fontSize: 26)),
          const SizedBox(width: 10),
          Expanded(child: Text('هزینهٔ هر لایو: ${_cfg.coinCost} سکه CYR\nموجودی شما: ${_cfg.balance} سکه', style: const TextStyle(fontWeight: FontWeight.bold, height: 1.7))),
        ]),
        const SizedBox(height: 4),
        const Text('این مبلغ هنگام شروع رزرو می‌شود و اگر دست‌کم یک شاگرد وارد کلاس شود، بعد از زدن «پایان» کسر می‌شود؛ وگرنه برمی‌گردد.', style: TextStyle(fontSize: 12, color: Colors.black87, height: 1.7)),
        if (!ok) ...[
          const SizedBox(height: 8),
          Text('برای آغاز کلاس باید ${_cfg.coinCost} سکه داشته باشید.', style: const TextStyle(color: Color(0xFFC62828), fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          OutlinedButton.icon(
            onPressed: () async {
              await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const InvitePage()));
              if (mounted) unawaited(_loadCfg());
            },
            icon: const Icon(Icons.group_add),
            label: const Text('معرفی دوستان و گرفتن سکه'),
          ),
        ],
      ]),
    );
  }

  Future<void> _pickSlides() async {
    final hub = _hub;
    if (hub == null) return;
    final picked = await ImagePicker().pickMultiImage();
    if (picked.isEmpty || !mounted) return;
    final files = picked.take(hub.cfg.slideMax).toList();
    final out = <Uint8List>[];
    for (final f in files) {
      try {
        final raw = await f.readAsBytes();
        Uint8List? c;
        try {
          c = await _imageCh.invokeMethod<Uint8List>('compress', {'bytes': raw, 'maxSide': 1280, 'targetBytes': 160000});
        } catch (_) {}
        c ??= raw;
        if (c.length <= 700000) out.add(c);
      } catch (_) {}
    }
    if (out.isEmpty) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('عکسی خوانده نشد.')));
      return;
    }
    final added = hub.addSlides(out);
    if (added < out.length && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('سقف اسلاید ${hub.cfg.slideMax} است؛ ${out.length - added} عکس اضافه نشد.')));
    }
  }

  Future<void> _removeCurrentSlide() async {
    final hub = _hub;
    if (hub == null || hub.page < 0) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('حذف اسلاید ${hub.page + 1}؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('نه')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حذف')),
        ],
      ),
    );
    if (yes == true) hub.removeCurrent();
  }

  Future<void> _clearAllSlides() async {
    final hub = _hub;
    if (hub == null || hub.slides.isEmpty) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('حذف همهٔ ${hub.slides.length} اسلاید؟'),
        content: const Text('اسلایدها از صفحهٔ همهٔ شاگردان هم برداشته می‌شود.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('نه')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حذف همه')),
        ],
      ),
    );
    if (yes == true) hub.clearSlides();
  }

  Future<void> _confirmEnd() async {
    final hub = _hub;
    if (hub == null || _finishing) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('پایان کلاس؟'),
        content: Text('${hub.recording ? 'کلاس برای همه بسته می‌شود و فیلم کلاس خودکار در گوشی شما ذخیره می‌شود.' : 'کلاس برای همه بسته می‌شود.'}${hub.coinHold > 0 ? '\nاگر شاگردی در کلاس حاضر شده باشد ${hub.coinHold} سکه کسر می‌شود، وگرنه به موجودی شما برمی‌گردد.' : ''}'),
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
        builder: (c) => PopScope(
          canPop: false,
          child: const AlertDialog(
            content: Column(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(height: 6),
              LiveSavingIcon(size: 84),
              SizedBox(height: 16),
              Text('دارم فیلم کلاس را ذخیره می‌کنم...', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w800)),
              SizedBox(height: 6),
              Text('بدون فشرده‌سازی و بدون مصرف اینترنت؛ لطفاً صفحه را نبندید.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Colors.black54)),
            ]),
          ),
        ),
      ));
      final r = await LiveSaver.saveDirect(path, name: 'class');
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
      if (r.ok) {
        msg = 'کلاس تمام شد. فیلم (${(r.sizeBytes / 1048576).toStringAsFixed(1)} مگابایت) در گالری، پوشهٔ Movies/Cyrustourist ذخیره شد.${r.note.isNotEmpty ? '\n${r.note}' : ''}';
      } else {
        msg = 'کلاس تمام شد ولی ذخیرهٔ فیلم انجام نشد (مرحلهٔ ${r.stage}: ${r.detail}). این پیام را برای پشتیبانی بفرستید.';
      }
    } else if (hub.recording || (_record && hub.tier.video)) {
      msg = 'کلاس تمام شد. ضبط روی این گوشی انجام نشد (فایل ضبط ساخته نشد).';
    }
    if (hub.coinHold > 0) msg += hub.coinCharged ? '\n${hub.coinHold} سکه برای این لایو کسر شد.' : '\n${hub.coinHold} سکه به موجودی شما برگشت (شاگردی حاضر نشد).';
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(content: Text(msg), actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('باشه'))]),
    );
    if (mounted) Navigator.of(context).pop();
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
    final tier = _cfg.tier(_tierId);
    return Scaffold(
      appBar: AppBar(title: const Text('شروع کلاس آنلاین')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('گروه: ${widget.groupName}', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(_cfg.unlimited ? 'تعداد شرکت‌کننده: نامحدود' : 'حداکثر ${_cfg.maxViewers} نفر هم‌زمان', style: const TextStyle(fontSize: 12, color: Colors.black54)),
          if (_cfgLoaded && !_cfg.enabled)
            Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFFFFF3E0), Color(0xFFFFE0B2)]),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFFFB74D)),
              ),
              child: Row(children: [
                const Text('🚧', style: TextStyle(fontSize: 30)),
                const SizedBox(width: 12),
                Expanded(child: Text(_cfg.message.isNotEmpty ? _cfg.message : 'کارگران در حال کار هستند. سپاس از شما، سایروس توریست', style: const TextStyle(color: Color(0xFF6D4C41), fontSize: 14, height: 1.7, fontWeight: FontWeight.bold))),
              ]),
            ),
          if (_cfgLoaded && _cfg.enabled && _cfg.coinCost > 0) _coinCard(),
          const SizedBox(height: 12),
          TextField(controller: _title, maxLength: 80, decoration: const InputDecoration(labelText: 'عنوان کلاس', border: OutlineInputBorder())),
          const SizedBox(height: 8),
          const Text('کیفیت (بر اساس سرعت اینترنت شما)', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 6, children: [
            for (final t in _cfg.tiers)
              ChoiceChip(label: Text('${t.id}) ${t.name}'), selected: _tierId == t.id, onSelected: (_) => setState(() => _tierId = t.id)),
          ]),
          const SizedBox(height: 4),
          Text(
            tier.video
                ? 'دوربین ${tier.w}×${tier.h} می‌گیرد؛ برای هر دانش‌آموز حدود ${tier.kbps} کیلوبیت بر ثانیه می‌رود.${_cfg.unlimited ? '' : ' آپلود لازم: حدود ${(tier.kbps * _cfg.maxViewers / 1000).toStringAsFixed(1)} مگابیت اگر کلاس پر شود.'}'
                : 'فقط صدا و اسلاید؛ کم‌ترین مصرف اینترنت.',
            style: const TextStyle(fontSize: 12, color: Colors.black54),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _record && tier.video,
            onChanged: tier.video
                ? (v) {
                    setState(() => _record = v);
                    LiveSavePref.save(v);
                  }
                : null,
            title: const Text('ذخیرهٔ فیلم کلاس در گوشی من'),
            subtitle: Text(tier.video ? (_record ? 'روشن: با دکمهٔ پایان، فیلم با همان کیفیتِ کلاس (${tier.w}×${tier.h}) و بدون فشرده‌سازی در گالری، پوشهٔ Movies/Cyrustourist ذخیره می‌شود. روی سرور ذخیره نمی‌شود.' : 'خاموش: فیلمی روی گوشی ذخیره نمی‌شود.') : 'در حالت «فقط صدا و اسلاید» فیلمی وجود ندارد.'),
          ),
          if (tier.video && _record) ...[
            Text('تنظیم هم‌زمانی صدا در فیلم ذخیره‌شده: $_audioShift میلی‌ثانیه', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            Slider(
              value: _audioShift.toDouble(),
              min: -500,
              max: 1000,
              divisions: 30,
              label: '$_audioShift',
              onChanged: (v) => setState(() => _audioShift = v.round()),
              onChangeEnd: (v) => LiveAudioShiftPref.save(v.round()),
            ),
            const Text('اگر در فیلم، صدا دیرتر از تصویر شنیده می‌شود عدد را بیشتر کنید؛ اگر زودتر است کمتر کنید. بعد از هر کلاس آزمایشی دوباره بسنجید.', style: TextStyle(fontSize: 12, color: Colors.black54)),
          ],
          if (_err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_err, style: const TextStyle(color: Colors.red))),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: (_starting || !_cfgLoaded || !_cfg.enabled || !_coinOk) ? null : _confirmStart,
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
        final right = hub.cfg.rosterSide == 'right';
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
              // تصویر دانش‌آموزی که استاد تأیید کرده
              if (hub.guestPeerId != 0)
                Positioned(
                  top: hasSlide && hub.hasVideo ? 192 : 56,
                  left: 10,
                  width: 96,
                  height: 128,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Stack(children: [
                      Positioned.fill(child: RTCVideoView(hub.guestRenderer, objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover)),
                      Positioned(left: 0, right: 0, bottom: 0, child: Container(color: Colors.black54, padding: const EdgeInsets.all(2), child: Text(hub.guestName, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 10)))),
                      Positioned(top: 0, right: 0, child: InkWell(onTap: () => hub.endGuest(), child: Container(color: Colors.red, child: const Icon(Icons.close, color: Colors.white, size: 18)))),
                    ]),
                  ),
                ),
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
                    if (hub.coinHold > 0) Padding(padding: const EdgeInsets.only(left: 8), child: Text('🪙 ${hub.coinHold}', style: const TextStyle(color: Colors.amberAccent, fontSize: 12))),
                    InkWell(
                      onTap: hub.cfg.roster ? () => setState(() => _rosterOpen = !_rosterOpen) : null,
                      child: Row(children: [
                        const Icon(Icons.people, color: Colors.white70, size: 18),
                        const SizedBox(width: 4),
                        Text('${hub.viewers}/${hub.maxViewers <= 0 ? '∞' : hub.maxViewers}', style: const TextStyle(color: Colors.white)),
                      ]),
                    ),
                    const SizedBox(width: 10),
                    Text(liveClock(DateTime.now().difference(hub.startedAt)), style: const TextStyle(color: Colors.white70)),
                  ]),
                ),
              ),
              if (_rosterOpen && hub.cfg.roster)
                Positioned(
                  top: 48,
                  right: right ? 8 : null,
                  left: right ? null : 8,
                  child: LiveRosterPanel(names: hub.rosterNames, onClose: () => setState(() => _rosterOpen = false)),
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
                        FilledButton(
                          onPressed: () async {
                            setState(() => _finishing = true);
                            await hub.end();
                            await _screen(false);
                            if (mounted) Navigator.of(context).pop();
                          },
                          child: const Text('خروج'),
                        ),
                      ]),
                    ),
                  ),
                ),
              Positioned(
                left: 8,
                bottom: hub.slides.isNotEmpty ? 226 : 126,
                child: LiveChatOverlay(messages: hub.chat, maxLines: hub.cfg.chatLines, fadeSeconds: hub.cfg.chatFadeSec),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(colors: [Colors.transparent, Color(0xE6000000)], begin: Alignment.topCenter, end: Alignment.bottomCenter),
                  ),
                  padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    if (hub.slides.isNotEmpty)
                      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        IconButton(tooltip: 'حذف همهٔ اسلایدها', onPressed: _clearAllSlides, icon: const Icon(Icons.delete_sweep), color: Colors.redAccent),
                        IconButton(tooltip: 'حذف این اسلاید', onPressed: _removeCurrentSlide, icon: const Icon(Icons.delete_outline), color: Colors.orangeAccent),
                        IconButton(onPressed: hub.page > 0 ? hub.prev : null, icon: const Icon(Icons.chevron_right), color: Colors.white),
                        Text('اسلاید ${hub.page + 1} از ${hub.slides.length}', style: const TextStyle(color: Colors.white)),
                        IconButton(onPressed: hub.page < hub.slides.length - 1 ? hub.next : null, icon: const Icon(Icons.chevron_left), color: Colors.white),
                      ]),
                    // ورق زدن سریع: ۱ ۲ ۳ ...
                    if (hub.slides.length > 1)
                      SizedBox(
                        height: 36,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          itemCount: hub.slides.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 6),
                          itemBuilder: (_, i) => GestureDetector(
                            onTap: () => hub.goto(i),
                            child: Container(
                              width: 32,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(color: i == hub.page ? const Color(0xFF3A7BD5) : Colors.white24, shape: BoxShape.circle),
                              child: Text('${i + 1}', style: TextStyle(color: Colors.white, fontWeight: i == hub.page ? FontWeight.bold : FontWeight.normal)),
                            ),
                          ),
                        ),
                      ),
                    Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                      _btn(hub.micOn ? Icons.mic : Icons.mic_off, hub.micOn ? 'میکروفن' : 'بی‌صدا', hub.toggleMic, off: !hub.micOn),
                      if (hub.hasVideo) _btn(hub.camOn ? Icons.videocam : Icons.videocam_off, 'دوربین', hub.toggleCam, off: !hub.camOn),
                      if (hub.hasVideo) _btn(Icons.cameraswitch, 'چرخش', () => hub.flip()),
                      _btn(Icons.slideshow, 'اسلاید', _pickSlides),
                      _btn(Icons.chat, 'چت', () => _chatSheet(hub)),
                      _btn(Icons.pan_tool, hub.hands > 0 ? 'دست (${hub.hands})' : 'کاربران', () => _handsSheet(hub), badge: hub.hands > 0),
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
    final cols = danger
        ? const [Color(0xFFFF5252), Color(0xFFC62828)]
        : (off ? const [Color(0xFFFFA726), Color(0xFFEF6C00)] : (badge ? const [Color(0xFFFFC107), Color(0xFFFF8F00)] : const [Color(0xFF3A7BD5), Color(0xFF6A5AE0)]));
    return LiveActionButton(icon: i, label: label, onTap: onTap, colors: cols, size: 42, active: badge);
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
                    Expanded(child: TextField(controller: _chatC, maxLength: 300, decoration: const InputDecoration(counterText: '', hintText: 'پیام استاد...', border: OutlineInputBorder()), onSubmitted: (_) => _sendChat(hub))),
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
    hub.sendChat(_chatC.text, 'استاد');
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
                    leading: Icon(p.hand || p.wantsGuest ? Icons.pan_tool : Icons.person, color: p.hand || p.wantsGuest ? Colors.amber : null),
                    title: Text(p.name),
                    subtitle: Text(p.isGuest ? 'روی تصویر کلاس است' : (p.wantsGuest ? 'درخواست نمایش تصویر دارد' : (p.allowed ? 'اجازهٔ نوشتن دارد' : (p.hand ? 'دست بالا برده' : '')))),
                    trailing: Wrap(spacing: 0, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      TextButton(onPressed: () => hub.allow(p.id, !p.allowed), child: Text(p.allowed ? 'گرفتن اجازه' : 'اجازهٔ نوشتن')),
                      if (hub.cfg.guestAllowed && p.guestOk)
                        TextButton(
                          onPressed: () => p.isGuest ? hub.endGuest() : hub.startGuest(p.id),
                          child: Text(p.isGuest ? 'پایان تصویر' : (p.wantsGuest ? 'تأیید تصویر' : 'دعوت به تصویر')),
                        ),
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
