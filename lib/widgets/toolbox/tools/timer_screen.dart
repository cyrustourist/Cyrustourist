import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show FontFeature;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import 'tool_ui.dart';

/// تایمر و کرنومتر پیشرفته (جعبه ابزار)
/// - تایمر معکوس با صفحه‌کلید سه‌بعدی و زمان‌های آماده‌ی سفر
/// - کرنومتر با ثبت دور (بهترین/بدترین دور)
/// - چند تایمر همزمان با نام (چای، پارکینگ، بازگشت به اتوبوس ...)
/// - هشدار حتی با بسته بودن برنامه (اعلان زمان‌بندی‌شده‌ی اندروید)
/// - بدون هیچ فایل صوتی یا عکسی: صدا و گرافیک همه با کد ساخته می‌شوند.
class TimerScreen extends StatefulWidget {
  const TimerScreen({super.key, this.languageCode = 'fa'});

  final String languageCode;

  @override
  State<TimerScreen> createState() => _TimerScreenState();
}

// ---------------------------------------------------------------
// مدل
// ---------------------------------------------------------------
int _nowMs() => DateTime.now().millisecondsSinceEpoch;
String _two(int v) => v.toString().padLeft(2, '0');

class _Tm {
  _Tm({
    required this.id,
    required this.label,
    this.totalMs = 0,
    this.main = false,
  });

  final int id;
  String label;
  int totalMs;
  final bool main;
  bool running = false;
  bool done = false;
  int endMs = 0;
  int remMs = 0;

  int remaining(int now) => running ? math.max(0, endMs - now) : remMs;

  Map<String, dynamic> toJson() => {
        'id': id,
        'l': label,
        't': totalMs,
        'm': main ? 1 : 0,
        'r': running ? 1 : 0,
        'd': done ? 1 : 0,
        'e': endMs,
        'rm': remMs,
      };

  static _Tm fromJson(Map<String, dynamic> j) {
    final t = _Tm(
      id: (j['id'] as num).toInt(),
      label: '${j['l'] ?? ''}',
      totalMs: (j['t'] as num?)?.toInt() ?? 0,
      main: '${j['m']}' == '1',
    );
    t.running = '${j['r']}' == '1';
    t.done = '${j['d']}' == '1';
    t.endMs = (j['e'] as num?)?.toInt() ?? 0;
    t.remMs = (j['rm'] as num?)?.toInt() ?? 0;
    return t;
  }
}

// ---------------------------------------------------------------
// هشدار (اعلان زمان‌بندی‌شده) و صدای ساخته‌شده با کد
// ---------------------------------------------------------------
class _Alarm {
  _Alarm._();

  static final FlutterLocalNotificationsPlugin _p = FlutterLocalNotificationsPlugin();

  static int nid(int id) => 880000 + id % 90000;

  static Future<void> schedule(_Tm t, String title, String body) async {
    try {
      final android = _p.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      try {
        await android?.requestNotificationsPermission();
      } catch (_) {}
      var exact = false;
      try {
        exact = await android?.canScheduleExactNotifications() ?? false;
      } catch (_) {}
      await _p.zonedSchedule(
        nid(t.id),
        title,
        body,
        tz.TZDateTime.fromMillisecondsSinceEpoch(tz.UTC, t.endMs),
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'cyrus_timer_v1',
            'Timer',
            channelDescription: 'Cyrus Tourist timer alarms',
            importance: Importance.max,
            priority: Priority.high,
            category: AndroidNotificationCategory.alarm,
            audioAttributesUsage: AudioAttributesUsage.alarm,
            icon: '@drawable/ic_stat_notify',
          ),
        ),
        androidScheduleMode: exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
      );
    } catch (_) {}
  }

  static Future<void> cancel(int id) async {
    try {
      await _p.cancel(nid(id));
    } catch (_) {}
  }

  /// صدای زنگ: سه بوق کوتاه و مکث، ۱۶ بیتی تک‌کاناله
  static Uint8List wav() {
    const sr = 16000;
    final s = <int>[];
    void beep(double hz, double sec) {
      final n = (sr * sec).round();
      for (var i = 0; i < n; i++) {
        final env = math.min(1.0, math.min(i, n - i) / (sr * 0.012));
        s.add((math.sin(2 * math.pi * hz * i / sr) * 0.55 * env * 32767).round());
      }
    }

    void gap(double sec) => s.addAll(List<int>.filled((sr * sec).round(), 0));
    for (var k = 0; k < 3; k++) {
      beep(1046, 0.13);
      gap(0.07);
    }
    gap(0.5);
    final data = ByteData(44 + s.length * 2);
    void str(int o, String v) {
      for (var i = 0; i < v.length; i++) {
        data.setUint8(o + i, v.codeUnitAt(i));
      }
    }

    str(0, 'RIFF');
    data.setUint32(4, 36 + s.length * 2, Endian.little);
    str(8, 'WAVEfmt ');
    data.setUint32(16, 16, Endian.little);
    data.setUint16(20, 1, Endian.little);
    data.setUint16(22, 1, Endian.little);
    data.setUint32(24, sr, Endian.little);
    data.setUint32(28, sr * 2, Endian.little);
    data.setUint16(32, 2, Endian.little);
    data.setUint16(34, 16, Endian.little);
    str(36, 'data');
    data.setUint32(40, s.length * 2, Endian.little);
    for (var i = 0; i < s.length; i++) {
      data.setInt16(44 + i * 2, s[i], Endian.little);
    }
    return data.buffer.asUint8List();
  }
}

// ---------------------------------------------------------------
// کلید سه‌بعدی
// ---------------------------------------------------------------
class _Key3D extends StatefulWidget {
  const _Key3D({
    required this.child,
    required this.onTap,
    this.color = const Color(0xff1f6f93),
    this.w,
    this.h = 56,
    this.radius = 16,
    this.circle = false,
    this.onLongPress,
    this.enabled = true,
    this.glow = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Color color;
  final double? w;
  final double h;
  final double radius;
  final bool circle;
  final bool enabled;
  final bool glow;

  @override
  State<_Key3D> createState() => _Key3DState();
}

class _Key3DState extends State<_Key3D> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final base = widget.enabled ? widget.color : const Color(0xff3a4650);
    final top = Color.lerp(base, Colors.white, 0.30)!;
    final bot = Color.lerp(base, Colors.black, 0.20)!;
    final side = Color.lerp(base, Colors.black, 0.58)!;
    final depth = _down ? 2.0 : 7.0;
    final size = widget.circle ? widget.h : null;
    final face = AnimatedContainer(
      duration: const Duration(milliseconds: 70),
      transform: Matrix4.translationValues(0, _down ? 5 : 0, 0),
      width: widget.circle ? size : widget.w,
      height: widget.h,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: widget.circle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: widget.circle ? null : BorderRadius.circular(widget.radius),
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [top, base, bot], stops: const [0, 0.45, 1]),
        border: Border.all(color: Colors.white.withValues(alpha: 0.34), width: 1.2),
        boxShadow: [
          BoxShadow(color: side, offset: Offset(0, depth)),
          BoxShadow(color: Colors.black.withValues(alpha: 0.45), blurRadius: 12, offset: Offset(0, depth + 4)),
          if (widget.glow && widget.enabled) BoxShadow(color: base.withValues(alpha: 0.65), blurRadius: 22, spreadRadius: 1),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            left: 5,
            right: 5,
            top: 3,
            height: widget.h * 0.36,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(widget.circle ? 99 : widget.radius),
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white.withValues(alpha: 0.28), Colors.white.withValues(alpha: 0)]),
              ),
            ),
          ),
          widget.child,
        ],
      ),
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.enabled ? (_) => setState(() => _down = true) : null,
      onTapUp: (_) => setState(() => _down = false),
      onTapCancel: () => setState(() => _down = false),
      onTap: widget.enabled
          ? () {
              HapticFeedback.selectionClick();
              widget.onTap?.call();
            }
          : null,
      onLongPress: widget.enabled ? widget.onLongPress : null,
      child: Padding(padding: const EdgeInsets.only(bottom: 9), child: face),
    );
  }
}

// ---------------------------------------------------------------
// صفحه‌ی ساعت (حلقه‌ی نورانی)
// ---------------------------------------------------------------
class _DialPainter extends CustomPainter {
  _DialPainter({required this.progress, required this.color, this.hand, this.knob = true});

  final double progress;
  final Color color;
  final double? hand;
  final bool knob;

  @override
  void paint(Canvas c, Size s) {
    final center = s.center(Offset.zero);
    final r = s.shortestSide / 2;
    final rect = Rect.fromCircle(center: center, radius: r);

    c.drawCircle(
      center.translate(0, r * 0.05),
      r,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.5)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
    );
    c.drawCircle(
      center,
      r,
      Paint()
        ..shader = const SweepGradient(colors: [Color(0xff3d6a86), Color(0xff0c2433), Color(0xff4d7d99), Color(0xff0c2433), Color(0xff3d6a86)]).createShader(rect),
    );
    final face = r * 0.9;
    c.drawCircle(
      center,
      face,
      Paint()
        ..shader = const RadialGradient(center: Alignment(-0.3, -0.45), radius: 1.1, colors: [Color(0xff1a4560), Color(0xff08202d), Color(0xff051520)]).createShader(Rect.fromCircle(center: center, radius: face)),
    );

    for (var i = 0; i < 60; i++) {
      final a = -math.pi / 2 + i * math.pi / 30;
      final long = i % 5 == 0;
      final d = Offset(math.cos(a), math.sin(a));
      c.drawLine(
        center + d * (face * 0.94),
        center + d * (face * (long ? 0.81 : 0.87)),
        Paint()
          ..color = Colors.white.withValues(alpha: long ? 0.6 : 0.22)
          ..strokeWidth = long ? 2.6 : 1.2
          ..strokeCap = StrokeCap.round,
      );
    }

    final tr = face * 0.66;
    final tw = face * 0.11;
    final arcRect = Rect.fromCircle(center: center, radius: tr);
    c.drawCircle(
      center,
      tr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = tw
        ..color = Colors.black.withValues(alpha: 0.45),
    );
    final p = progress.clamp(0.0, 1.0);
    if (p > 0.001) {
      final sweep = p * 2 * math.pi;
      c.drawArc(
        arcRect,
        -math.pi / 2,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = tw * 1.7
          ..strokeCap = StrokeCap.round
          ..color = color.withValues(alpha: 0.55)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 11),
      );
      c.drawArc(
        arcRect,
        -math.pi / 2,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = tw
          ..strokeCap = StrokeCap.round
          ..shader = SweepGradient(
            startAngle: 0,
            endAngle: 2 * math.pi,
            colors: [color.withValues(alpha: 0.55), Color.lerp(color, Colors.white, 0.35)!],
            transform: const GradientRotation(-math.pi / 2),
          ).createShader(arcRect),
      );
      if (knob) {
        final a = -math.pi / 2 + sweep;
        final k = center + Offset(math.cos(a), math.sin(a)) * tr;
        c.drawCircle(k, tw * 0.95, Paint()..color = color.withValues(alpha: 0.7)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
        c.drawCircle(k, tw * 0.52, Paint()..color = Colors.white);
      }
    }

    if (hand != null) {
      final a = -math.pi / 2 + hand! * 2 * math.pi;
      final d = Offset(math.cos(a), math.sin(a));
      c.drawLine(center - d * (face * 0.12), center + d * (face * 0.9), Paint()..color = const Color(0xffff5a4a)..strokeWidth = 3.2..strokeCap = StrokeCap.round);
      c.drawCircle(center, 7, Paint()..color = const Color(0xffff5a4a));
      c.drawCircle(center, 3, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(covariant _DialPainter o) => o.progress != progress || o.color != color || o.hand != hand;
}

// ---------------------------------------------------------------
// صفحه
// ---------------------------------------------------------------
class _TimerScreenState extends State<TimerScreen> {
  final List<_Tm> _items = [];
  final List<_Tm> _ringing = [];
  final List<int> _laps = [];
  Timer? _tick;
  Timer? _vibT;
  SharedPreferences? _sp;
  AudioPlayer? _player;
  Uint8List? _wav;

  int _tab = 0;
  String _digits = '';
  bool _sound = true;
  bool _vib = true;
  bool _swRun = false;
  int _swStart = 0;
  int _swAcc = 0;
  bool _ready = false;

  String get _l => widget.languageCode;
  bool get _fa => _l == 'fa';
  bool get _rtl => _l == 'fa' || _l == 'ar';
  String _t(String fa, String en) => _fa ? fa : en;
  String _n(String s) => _fa ? toPersianDigits(s) : s;

  _Tm get _main {
    for (final t in _items) {
      if (t.main) return t;
    }
    final t = _Tm(id: 1, label: '', main: true);
    _items.insert(0, t);
    return t;
  }

  @override
  void initState() {
    super.initState();
    _load();
    _tick = Timer.periodic(const Duration(milliseconds: 50), _onTick);
  }

  @override
  void dispose() {
    _tick?.cancel();
    _stopAlarmSound();
    _player?.dispose();
    super.dispose();
  }

  // ---------- ذخیره/بازیابی ----------
  Future<void> _load() async {
    final sp = await SharedPreferences.getInstance();
    _sp = sp;
    try {
      final raw = sp.getString('tm_items');
      if (raw != null) {
        for (final e in jsonDecode(raw) as List) {
          _items.add(_Tm.fromJson(Map<String, dynamic>.from(e as Map)));
        }
      }
    } catch (_) {}
    final now = _nowMs();
    for (final t in _items) {
      if (t.running && t.endMs <= now) {
        t.running = false;
        t.done = true;
        t.remMs = 0;
      }
    }
    _main;
    _sound = sp.getBool('tm_sound') ?? true;
    _vib = sp.getBool('tm_vib') ?? true;
    _swRun = sp.getBool('sw_run') ?? false;
    _swStart = sp.getInt('sw_start') ?? 0;
    _swAcc = sp.getInt('sw_acc') ?? 0;
    try {
      final l = sp.getString('sw_laps');
      if (l != null) _laps.addAll((jsonDecode(l) as List).map((e) => (e as num).toInt()));
    } catch (_) {}
    if (mounted) setState(() => _ready = true);
  }

  void _save() {
    final sp = _sp;
    if (sp == null) return;
    sp.setString('tm_items', jsonEncode(_items.map((e) => e.toJson()).toList()));
    sp.setBool('tm_sound', _sound);
    sp.setBool('tm_vib', _vib);
    sp.setBool('sw_run', _swRun);
    sp.setInt('sw_start', _swStart);
    sp.setInt('sw_acc', _swAcc);
    sp.setString('sw_laps', jsonEncode(_laps));
  }

  // ---------- حلقه‌ی زمان ----------
  void _onTick(Timer _) {
    if (!_ready || !mounted) return;
    final now = _nowMs();
    var anyRun = _swRun || _ringing.isNotEmpty;
    for (final t in List<_Tm>.of(_items)) {
      if (!t.running) continue;
      anyRun = true;
      if (now >= t.endMs) _finish(t);
    }
    if (anyRun) setState(() {});
  }

  void _finish(_Tm t) {
    t.running = false;
    t.done = true;
    t.remMs = 0;
    _Alarm.cancel(t.id);
    _ringing.add(t);
    if (_ringing.length == 1) _startAlarmSound();
    _save();
  }

  Future<void> _startAlarmSound() async {
    if (_vib) {
      HapticFeedback.vibrate();
      _vibT = Timer.periodic(const Duration(milliseconds: 900), (_) => HapticFeedback.vibrate());
    }
    if (!_sound) return;
    try {
      _player ??= AudioPlayer();
      await _player!.setReleaseMode(ReleaseMode.loop);
      await _player!.play(BytesSource(_wav ??= _Alarm.wav()));
    } catch (_) {
      SystemSound.play(SystemSoundType.alert);
    }
  }

  void _stopAlarmSound() {
    _vibT?.cancel();
    _vibT = null;
    try {
      _player?.stop();
    } catch (_) {}
  }

  void _dismiss(_Tm t) {
    _ringing.remove(t);
    if (_ringing.isEmpty) _stopAlarmSound();
    setState(() {});
  }

  void _snooze(_Tm t) {
    _dismiss(t);
    t.remMs = 5 * 60000;
    t.totalMs = 5 * 60000;
    _begin(t);
  }

  // ---------- کنترل تایمر ----------
  void _begin(_Tm t) {
    t.running = true;
    t.done = false;
    t.endMs = _nowMs() + t.remMs;
    _Alarm.schedule(
      t,
      _t('تایمر سایروس', 'Cyrus Timer'),
      t.label.isEmpty ? _t('زمان تمام شد ⏰', 'Time is up ⏰') : '${t.label} · ${_t('زمان تمام شد', 'time is up')}',
    );
    _save();
    setState(() {});
  }

  void _pause(_Tm t) {
    t.remMs = t.remaining(_nowMs());
    t.running = false;
    _Alarm.cancel(t.id);
    _save();
    setState(() {});
  }

  void _resume(_Tm t) => _begin(t);

  void _reset(_Tm t) {
    _Alarm.cancel(t.id);
    _ringing.remove(t);
    if (_ringing.isEmpty) _stopAlarmSound();
    t.running = false;
    t.done = false;
    if (t.main) {
      t.totalMs = 0;
      t.remMs = 0;
    } else {
      t.remMs = t.totalMs;
    }
    _save();
    setState(() {});
  }

  void _addMinute(_Tm t) {
    if (t.running) {
      t.endMs += 60000;
      t.totalMs += 60000;
      _Alarm.schedule(t, _t('تایمر سایروس', 'Cyrus Timer'), t.label.isEmpty ? _t('زمان تمام شد ⏰', 'Time is up ⏰') : t.label);
    } else {
      t.remMs += 60000;
      t.totalMs += 60000;
    }
    _save();
    setState(() {});
  }

  // ---------- صفحه‌کلید ----------
  String get _padded => _digits.padLeft(6, '0');

  int get _digitsMs {
    final p = _padded;
    final h = int.parse(p.substring(0, 2));
    final m = int.parse(p.substring(2, 4));
    final s = int.parse(p.substring(4, 6));
    return math.min(359999, h * 3600 + m * 60 + s) * 1000;
  }

  void _press(String d) {
    if (_digits.length + d.length > 6) return;
    if (_digits.isEmpty && d.startsWith('0')) return;
    setState(() => _digits += d);
  }

  void _setPreset(int sec) {
    final h = sec ~/ 3600, m = (sec % 3600) ~/ 60, s = sec % 60;
    final raw = '${_two(h)}${_two(m)}${_two(s)}';
    setState(() => _digits = raw.replaceFirst(RegExp(r'^0+'), ''));
  }

  void _startMain() {
    final ms = _digitsMs;
    if (ms <= 0) {
      showToolSnack(context, _t('اول زمان را وارد کنید.', 'Enter a time first.'));
      return;
    }
    final t = _main;
    t.totalMs = ms;
    t.remMs = ms;
    t.label = '';
    _begin(t);
  }

  // ---------- کرنومتر ----------
  int _swMs(int now) => _swRun ? _swAcc + (now - _swStart) : _swAcc;

  void _swToggle() {
    final now = _nowMs();
    if (_swRun) {
      _swAcc += now - _swStart;
      _swRun = false;
    } else {
      _swStart = now;
      _swRun = true;
    }
    _save();
    setState(() {});
  }

  void _swLapOrReset() {
    if (_swRun) {
      _laps.add(_swMs(_nowMs()));
      HapticFeedback.mediumImpact();
    } else {
      _swAcc = 0;
      _laps.clear();
    }
    _save();
    setState(() {});
  }

  // ---------- قالب‌بندی ----------
  String _durLabel(int sec) => sec >= 3600 ? _t('${sec ~/ 3600} ساعت', '${sec ~/ 3600} h') : _t('${sec ~/ 60} دقیقه', '${sec ~/ 60} min');

  String _hms(int ms) {
    final s = (ms / 1000).ceil();
    final h = s ~/ 3600, m = (s % 3600) ~/ 60, sec = s % 60;
    return _n(h > 0 ? '${_two(h)}:${_two(m)}:${_two(sec)}' : '${_two(m)}:${_two(sec)}');
  }

  String _swFmt(int ms) {
    final cs = (ms ~/ 10) % 100, s = (ms ~/ 1000) % 60, m = (ms ~/ 60000) % 60, h = ms ~/ 3600000;
    final base = '${_two(m)}:${_two(s)}.${_two(cs)}';
    return _n(h > 0 ? '$h:$base' : base);
  }

  String _clock(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    return _n('${_two(d.hour)}:${_two(d.minute)}');
  }

  Color _colorFor(_Tm t, int now) {
    if (t.done) return const Color(0xffff5a4a);
    if (!t.running) return kToolGold;
    final rem = t.remaining(now);
    if (rem <= 10000) return const Color(0xffff8a3d);
    return const Color(0xff3fe0b5);
  }

  // ---------- ساخت صفحه ----------
  @override
  Widget build(BuildContext context) {
    final body = !_ready
        ? const Center(child: CircularProgressIndicator(color: kToolGold))
        : Stack(
            children: [
              Column(
                children: [
                  _tabs(),
                  Expanded(
                    child: IndexedStack(
                      index: _tab,
                      children: [_mainTab(), _swTab(), _multiTab()],
                    ),
                  ),
                ],
              ),
              if (_ringing.isNotEmpty) _ringOverlay(),
            ],
          );
    return ToolScaffold(
      title: _t('تایمر و کرنومتر', 'Timer & Stopwatch'),
      actions: [
        IconButton(
          tooltip: _t('صدا', 'Sound'),
          icon: Icon(_sound ? Icons.volume_up_rounded : Icons.volume_off_rounded, color: _sound ? kToolGold : Colors.white38),
          onPressed: () {
            setState(() => _sound = !_sound);
            _save();
          },
        ),
        IconButton(
          tooltip: _t('لرزش', 'Vibration'),
          icon: Icon(_vib ? Icons.vibration_rounded : Icons.phone_android_rounded, color: _vib ? kToolGold : Colors.white38),
          onPressed: () {
            setState(() => _vib = !_vib);
            _save();
          },
        ),
      ],
      body: Directionality(textDirection: _rtl ? TextDirection.rtl : TextDirection.ltr, child: body),
    );
  }

  Widget _tabs() {
    Widget k(int i, IconData ic, String label) {
      final on = _tab == i;
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: _Key3D(
            h: 46,
            radius: 14,
            color: on ? const Color(0xffe0a100) : const Color(0xff1b4a63),
            glow: on,
            onTap: () => setState(() => _tab = i),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(ic, size: 18, color: on ? const Color(0xff2a1a00) : Colors.white),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: on ? const Color(0xff2a1a00) : Colors.white)),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
      child: Row(children: [
        k(0, Icons.hourglass_bottom_rounded, _t('تایمر', 'Timer')),
        k(1, Icons.timer_rounded, _t('کرنومتر', 'Stopwatch')),
        k(2, Icons.checklist_rounded, _t('چند تایمر', 'Multi')),
      ]),
    );
  }

  Widget _dial({required double size, required double progress, required Color color, double? hand, required Widget center}) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(size: Size(size, size), painter: _DialPainter(progress: progress, color: color, hand: hand)),
          SizedBox(width: size * 0.5, child: center),
        ],
      ),
    );
  }

  TextStyle _digitStyle(double size, Color c) => TextStyle(
        fontSize: size,
        fontWeight: FontWeight.w800,
        color: c,
        letterSpacing: 1,
        fontFeatures: const [FontFeature.tabularFigures()],
        shadows: [Shadow(color: c.withValues(alpha: 0.6), blurRadius: 14)],
      );

  // ---------- تب ۱: تایمر ----------
  Widget _mainTab() {
    final t = _main;
    final now = _nowMs();
    final active = t.running || t.done || t.remMs > 0;
    final w = MediaQuery.sizeOf(context).width;
    final color = _colorFor(t, now);
    final rem = t.remaining(now);
    final progress = t.totalMs <= 0 ? 0.0 : rem / t.totalMs;
    final dialSize = math.min(w * (active ? 0.78 : 0.56), active ? 320.0 : 220.0);

    final Widget center;
    if (active) {
      center = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(child: Text(t.done ? _n('00:00') : _hms(rem), style: _digitStyle(40, color))),
          const SizedBox(height: 4),
          if (t.running)
            FittedBox(child: Text('🔔 ${_clock(t.endMs)}', style: const TextStyle(color: Colors.white60, fontSize: 13)))
          else
            Text(t.done ? _t('پایان', 'Done') : _t('مکث', 'Paused'), style: TextStyle(color: color, fontWeight: FontWeight.bold)),
        ],
      );
    } else {
      final p = _padded;
      center = FittedBox(
        child: Text(_n('${p.substring(0, 2)}:${p.substring(2, 4)}:${p.substring(4, 6)}'), style: _digitStyle(30, _digits.isEmpty ? Colors.white38 : kToolGold)),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
      children: [
        Center(child: _dial(size: dialSize, progress: active ? progress : 0, color: color, center: center)),
        const SizedBox(height: 14),
        if (active) _mainControls(t) else ..._idleControls(),
      ],
    );
  }

  Widget _mainControls(_Tm t) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _Key3D(circle: true, h: 62, color: const Color(0xffb83a3a), onTap: () => _reset(t), child: const Icon(Icons.stop_rounded, color: Colors.white, size: 30)),
        const SizedBox(width: 22),
        _Key3D(
          circle: true,
          h: 84,
          glow: true,
          color: t.running ? const Color(0xffe0a100) : const Color(0xff1fa97a),
          onTap: () {
            if (t.done) {
              t.remMs = t.totalMs;
              _begin(t);
            } else if (t.running) {
              _pause(t);
            } else {
              _resume(t);
            }
          },
          child: Icon(t.done ? Icons.replay_rounded : (t.running ? Icons.pause_rounded : Icons.play_arrow_rounded), color: Colors.white, size: 44),
        ),
        const SizedBox(width: 22),
        _Key3D(
          circle: true,
          h: 62,
          color: const Color(0xff1f6f93),
          onTap: () => _addMinute(t),
          child: Text(_n('+1'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18)),
        ),
      ],
    );
  }

  List<Widget> _idleControls() {
    final presets = <List<dynamic>>[
      ['☕', _t('چای', 'Tea'), 300],
      ['🅿️', _t('پارکینگ', 'Parking'), 1800],
      ['🚌', _t('بازگشت به اتوبوس', 'Back to bus'), 900],
      ['🍳', _t('غذا', 'Cooking'), 600],
      ['🧘', _t('استراحت', 'Rest'), 1200],
      ['⏱️', _t('سریع', 'Quick'), 60],
      ['⌛', _t('طولانی', 'Long'), 3600],
    ];
    final w = (MediaQuery.sizeOf(context).width - 32 - 24) / 3;
    Widget digit(String d, {String? label}) => _Key3D(
          w: w,
          h: 54,
          color: const Color(0xff1b4f6c),
          onTap: () => _press(d),
          child: Text(_n(label ?? d), style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
        );
    return [
      SizedBox(
        height: 46,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: presets.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (_, i) {
            final p = presets[i];
            return GestureDetector(
              onTap: () => _setPreset(p[2] as int),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                alignment: Alignment.center,
                decoration: toolCardDecoration(radius: 14),
                child: Text('${p[0]} ${p[1]} · ${_n(_durLabel(p[2] as int))}', style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
              ),
            );
          },
        ),
      ),
      const SizedBox(height: 14),
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 12,
        runSpacing: 0,
        children: [
          for (final d in ['1', '2', '3', '4', '5', '6', '7', '8', '9']) digit(d),
          digit('00'),
          digit('0'),
          _Key3D(
            w: w,
            h: 54,
            color: const Color(0xff7a3b2e),
            onTap: () => setState(() => _digits = _digits.isEmpty ? '' : _digits.substring(0, _digits.length - 1)),
            onLongPress: () => setState(() => _digits = ''),
            child: const Icon(Icons.backspace_rounded, color: Colors.white),
          ),
        ],
      ),
      const SizedBox(height: 10),
      _Key3D(
        h: 62,
        radius: 31,
        glow: _digitsMs > 0,
        enabled: _digitsMs > 0,
        color: const Color(0xff1fa97a),
        onTap: _startMain,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 32),
            const SizedBox(width: 6),
            Text(_t('شروع', 'Start'), style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
          ],
        ),
      ),
    ];
  }

  // ---------- تب ۲: کرنومتر ----------
  Widget _swTab() {
    final now = _nowMs();
    final ms = _swMs(now);
    final w = MediaQuery.sizeOf(context).width;
    final size = math.min(w * 0.74, 300.0);
    final lapTimes = <int>[];
    for (var i = 0; i < _laps.length; i++) {
      lapTimes.add(_laps[i] - (i == 0 ? 0 : _laps[i - 1]));
    }
    int? best, worst;
    if (lapTimes.length >= 3) {
      best = lapTimes.reduce(math.min);
      worst = lapTimes.reduce(math.max);
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
      children: [
        Center(
          child: _dial(
            size: size,
            progress: (ms % 60000) / 60000,
            hand: (ms % 60000) / 60000,
            color: _swRun ? const Color(0xff3fe0b5) : kToolGold,
            center: Padding(
              padding: EdgeInsets.only(top: size * 0.22),
              child: FittedBox(child: Text(_swFmt(ms), style: _digitStyle(26, Colors.white))),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _Key3D(
              circle: true,
              h: 66,
              color: _swRun ? const Color(0xff1f6f93) : const Color(0xff7a3b2e),
              enabled: _swRun || ms > 0,
              onTap: _swLapOrReset,
              child: Icon(_swRun ? Icons.flag_rounded : Icons.restart_alt_rounded, color: Colors.white, size: 30),
            ),
            const SizedBox(width: 26),
            _Key3D(
              circle: true,
              h: 88,
              glow: true,
              color: _swRun ? const Color(0xffd8453a) : const Color(0xff1fa97a),
              onTap: _swToggle,
              child: Icon(_swRun ? Icons.pause_rounded : Icons.play_arrow_rounded, color: Colors.white, size: 46),
            ),
            const SizedBox(width: 26),
            _Key3D(
              circle: true,
              h: 66,
              color: const Color(0xff1b4f6c),
              enabled: _laps.isNotEmpty,
              onTap: () {
                final text = [
                  for (var i = 0; i < lapTimes.length; i++) '${_n('${i + 1}')}. ${_swFmt(lapTimes[i])}  (${_swFmt(_laps[i])})',
                ].join('\n');
                Clipboard.setData(ClipboardData(text: text));
                showToolSnack(context, _t('دورها کپی شد.', 'Laps copied.'));
              },
              child: const Icon(Icons.copy_rounded, color: Colors.white, size: 26),
            ),
          ],
        ),
        const SizedBox(height: 12),
        for (var i = lapTimes.length - 1; i >= 0; i--)
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: toolCardDecoration(
              border: lapTimes[i] == best ? const Color(0xff3fe0b5) : (lapTimes[i] == worst ? const Color(0xffff5a4a) : null),
              radius: 14,
            ),
            child: Row(
              children: [
                Text(_n('${i + 1}'), style: const TextStyle(color: Colors.white54, fontWeight: FontWeight.bold)),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    _swFmt(lapTimes[i]),
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: lapTimes[i] == best ? const Color(0xff3fe0b5) : (lapTimes[i] == worst ? const Color(0xffff7a6a) : Colors.white),
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                Text(_swFmt(_laps[i]), style: const TextStyle(color: Colors.white54, fontSize: 13)),
              ],
            ),
          ),
      ],
    );
  }

  // ---------- تب ۳: چند تایمر ----------
  Widget _multiTab() {
    final list = _items.where((e) => !e.main).toList();
    final now = _nowMs();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          child: _Key3D(
            h: 52,
            radius: 26,
            color: const Color(0xffe0a100),
            onTap: _addSheet,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.add_rounded, color: Color(0xff2a1a00), size: 26),
                const SizedBox(width: 6),
                Text(_t('تایمر جدید', 'New timer'), style: const TextStyle(color: Color(0xff2a1a00), fontSize: 17, fontWeight: FontWeight.w900)),
              ],
            ),
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Text(
                      _t('هر تایمر یک نام دارد؛ مثلاً «پارکینگ» یا «بازگشت به تور». همزمان چند تایمر بگذارید و هشدار حتی با بسته بودن برنامه هم می‌آید.', 'Name each timer, like "Parking" or "Back to tour". Run several at once; alarms ring even when the app is closed.'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white54, height: 1.7),
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                  children: [for (final t in list) _card(t, now)],
                ),
        ),
      ],
    );
  }

  Widget _card(_Tm t, int now) {
    final color = _colorFor(t, now);
    final rem = t.remaining(now);
    final progress = t.totalMs <= 0 ? 0.0 : rem / t.totalMs;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: toolCardDecoration(border: color, radius: 20),
      child: Row(
        children: [
          SizedBox(
            width: 70,
            height: 70,
            child: CustomPaint(painter: _DialPainter(progress: t.done ? 0 : progress, color: color, knob: false)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t.label.isEmpty ? _t('تایمر', 'Timer') : t.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                const SizedBox(height: 2),
                Text(t.done ? _t('پایان یافت', 'Finished') : _hms(rem), style: _digitStyle(24, color)),
                if (t.running) Text('🔔 ${_clock(t.endMs)}', style: const TextStyle(color: Colors.white54, fontSize: 12)),
              ],
            ),
          ),
          _Key3D(
            circle: true,
            h: 44,
            color: t.running ? const Color(0xffe0a100) : const Color(0xff1fa97a),
            onTap: () {
              if (t.done) {
                t.remMs = t.totalMs;
                _begin(t);
              } else if (t.running) {
                _pause(t);
              } else {
                _resume(t);
              }
            },
            child: Icon(t.done ? Icons.replay_rounded : (t.running ? Icons.pause_rounded : Icons.play_arrow_rounded), color: Colors.white, size: 24),
          ),
          const SizedBox(width: 8),
          _Key3D(
            circle: true,
            h: 44,
            color: const Color(0xffb83a3a),
            onTap: () {
              _Alarm.cancel(t.id);
              _ringing.remove(t);
              if (_ringing.isEmpty) _stopAlarmSound();
              setState(() => _items.remove(t));
              _save();
            },
            child: const Icon(Icons.delete_rounded, color: Colors.white, size: 22),
          ),
        ],
      ),
    );
  }

  Future<void> _addSheet() async {
    final name = TextEditingController();
    final mins = TextEditingController(text: '10');
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: kToolCard,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (ctx) {
        return Directionality(
          textDirection: _rtl ? TextDirection.rtl : TextDirection.ltr,
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 18, 16, MediaQuery.of(ctx).viewInsets.bottom + 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(controller: name, style: const TextStyle(color: Colors.white), decoration: toolInputDecoration(_t('نام تایمر', 'Timer name'))),
                const SizedBox(height: 12),
                TextField(
                  controller: mins,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: Colors.white),
                  decoration: toolInputDecoration(_t('مدت', 'Duration'), suffix: _t('دقیقه', 'min')),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final p in [
                      ['☕ ${_t('چای', 'Tea')}', '5'],
                      ['🅿️ ${_t('پارکینگ', 'Parking')}', '30'],
                      ['🚌 ${_t('اتوبوس', 'Bus')}', '15'],
                      ['🧘 ${_t('استراحت', 'Rest')}', '20'],
                      ['🍽️ ${_t('غذا', 'Meal')}', '45'],
                    ])
                      ActionChip(
                        backgroundColor: const Color(0xff153447),
                        label: Text(p[0], style: const TextStyle(color: Colors.white)),
                        onPressed: () {
                          mins.text = p[1];
                          if (name.text.trim().isEmpty) name.text = p[0].substring(p[0].indexOf(' ') + 1);
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                _Key3D(
                  h: 54,
                  radius: 27,
                  glow: true,
                  color: const Color(0xff1fa97a),
                  onTap: () {
                    final m = double.tryParse(toEnglishDigits(mins.text.trim()));
                    if (m == null || m <= 0) return;
                    var id = 100 + (_nowMs() ~/ 1000) % 80000;
                    while (_items.any((e) => e.id == id)) {
                      id++;
                    }
                    final ms = (math.min(m, 5999) * 60000).round();
                    final t = _Tm(id: id, label: name.text.trim(), totalMs: ms);
                    t.remMs = ms;
                    _items.add(t);
                    Navigator.of(ctx).pop();
                    _begin(t);
                  },
                  child: Text(_t('شروع', 'Start'), style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
                ),
              ],
            ),
          ),
        );
      },
    );
    name.dispose();
    mins.dispose();
  }

  // ---------- پنجره‌ی زنگ ----------
  Widget _ringOverlay() {
    final t = _ringing.first;
    final k = 1 + 0.09 * math.sin(_nowMs() / 110);
    return Positioned.fill(
      child: Container(
        color: Colors.black.withValues(alpha: 0.78),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(22),
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 26, 20, 18),
          decoration: toolCardDecoration(border: const Color(0xffff5a4a), radius: 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Transform.scale(scale: k, child: const Text('⏰', style: TextStyle(fontSize: 76))),
              const SizedBox(height: 8),
              Text(_t('زمان تمام شد!', 'Time is up!'), style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w900)),
              if (t.label.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(t.label, style: const TextStyle(color: kToolGold, fontSize: 18))),
              const SizedBox(height: 22),
              _Key3D(
                w: 240,
                h: 58,
                radius: 29,
                glow: true,
                color: const Color(0xffd8453a),
                onTap: () => _dismiss(t),
                child: Text(_t('توقف', 'Stop'), style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
              ),
              _Key3D(
                w: 240,
                h: 50,
                radius: 25,
                color: const Color(0xffe0a100),
                onTap: () => _snooze(t),
                child: Text(_t('۵ دقیقه دیگر', '5 more minutes'), style: const TextStyle(color: Color(0xff2a1a00), fontSize: 16, fontWeight: FontWeight.w900)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
