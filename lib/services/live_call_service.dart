import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:nearby_connections/nearby_connections.dart';
import 'package:permission_handler/permission_handler.dart';

import 'file_transfer_service.dart' show PendingConn;
import 'offline_mesh_service.dart';
import 'user_profile_service.dart';

const MethodChannel _callChannel = MethodChannel('cyrus/livecall');
const EventChannel _micChannel = EventChannel('cyrus/livecall/mic');

/// تماس صوتی زنده بین دو گوشی بدون اینترنت (نسخهٔ آزمایشی).
/// صدا در کد بومی ضبط و با μ-law فشرده می‌شود (هر ۴۰ میلی‌ثانیه ۳۲۰ بایت ≈ ۶۴ kbps) و به‌صورت بسته‌های
/// کوچک روی اتصال دونفرهٔ Nearby (که در صورت امکان به وای‌فای مستقیم ارتقا می‌یابد) رد و بدل می‌شود.
/// برای سنجش کیفیت، تأخیر رفت‌وبرگشت (RTT)، درصد بستهٔ گم‌شده و لرزش (jitter) نمایش داده می‌شود.
/// این سرویس از شبکهٔ چت و انتقال فایل جداست؛ با شروع آن شبکهٔ چت خاموش می‌شود.
class LiveCallService extends ChangeNotifier {
  LiveCallService._();
  static final LiveCallService instance = LiveCallService._();

  static const String _serviceId = 'ir.cyrustourist.call';

  /// idle | wait | search | connecting | incall | ended | lost
  String stage = 'idle';

  /// '' | perm | mic | start | rejected | failed | audio
  String error = '';
  String myName = '';
  String peerName = '';
  PendingConn? pending;
  final Map<String, String> found = <String, String>{};

  bool muted = false;
  bool speaker = false;
  int seconds = 0;
  int? rttMs;
  int lossPct = 0;
  int jitterMs = 0;
  int rxKbps = 0;

  String _mode = '';
  String _peerId = '';
  final Map<String, String> _names = <String, String>{};
  StreamSubscription<dynamic>? _micSub;
  Timer? _timer;
  bool _ending = false;
  DateTime? _t0;

  int _seq = 0;
  int _expected = -1;
  int _rx = 0;
  int _lost = 0;
  int _rxBytes = 0;
  int _wRx = 0;
  int _wLost = 0;
  int _wBytes = 0;
  double _jit = 0;
  DateTime? _lastRx;
  DateTime? _lastAny; // آخرین بستهٔ دریافتی از هر نوع (صدا یا کنترل)
  int _tick = 0;

  Future<void> _ident() async {
    if (myName.isNotEmpty) return;
    var n = '';
    try {
      final prof = await UserProfileService.load();
      n = prof.displayName.trim().isNotEmpty ? prof.displayName.trim() : prof.username.trim();
    } catch (_) {}
    myName = n.isEmpty ? 'Traveler' : n;
  }

  /// تماس یک‌لمسی از فهرست افراد مش: شناسهٔ تماس (cid) همان نام تبلیغ و کلید تأیید خودکار است.
  String _autoCid = '';
  String _autoPeerName = '';
  bool _resumeMesh = false;
  Timer? _autoT;

  /// true از شروع تماس یک‌لمسی تا reset(): صفحه با آن خطاها را نشان می‌دهد.
  bool autoMode = false;

  Future<void> _resumeMeshIfNeeded() async {
    _autoT?.cancel();
    _autoT = null;
    _autoCid = '';
    if (!_resumeMesh) return;
    _resumeMesh = false;
    try {
      await OfflineMeshService.instance.start();
    } catch (_) {}
  }

  Future<bool> _prepare() async {
    error = '';
    stage = 'idle';
    await _stopNearby();
    final mesh = OfflineMeshService.instance;
    if (mesh.running) {
      _resumeMesh = true;
      await mesh.stop();
    }
    await _ident();
    if (!await mesh.askPermissions()) {
      error = 'perm';
      notifyListeners();
      return false;
    }
    try {
      final mic = await Permission.microphone.request();
      if (!mic.isGranted) {
        error = 'mic';
        notifyListeners();
        return false;
      }
    } catch (_) {
      error = 'mic';
      notifyListeners();
      return false;
    }
    return true;
  }

  Future<void> _stopNearby() async {
    final n = Nearby();
    try {
      await n.stopAdvertising();
    } catch (_) {}
    try {
      await n.stopDiscovery();
    } catch (_) {}
    try {
      await n.stopAllEndpoints();
    } catch (_) {}
    _peerId = '';
    pending = null;
    found.clear();
    _names.clear();
  }

  Future<bool> startWaiting() async {
    if (!await _prepare()) {
      await _resumeMeshIfNeeded();
      return false;
    }
    _mode = 'wait';
    try {
      final ok = await Nearby().startAdvertising(
        myName,
        Strategy.P2P_POINT_TO_POINT,
        onConnectionInitiated: _onInit,
        onConnectionResult: _onResult,
        onDisconnected: _onDisc,
        serviceId: _serviceId,
      );
      if (!ok) throw StateError('advertising failed');
      stage = 'wait';
      notifyListeners();
      return true;
    } catch (e) {
      await _fail('start', '$e');
      return false;
    }
  }

  Future<bool> startSearch() async {
    if (!await _prepare()) {
      await _resumeMeshIfNeeded();
      return false;
    }
    _mode = 'search';
    try {
      final ok = await Nearby().startDiscovery(
        myName,
        Strategy.P2P_POINT_TO_POINT,
        onEndpointFound: (id, name, serviceId) {
          found[id] = name;
          notifyListeners();
        },
        onEndpointLost: (id) {
          found.remove(id);
          notifyListeners();
        },
        serviceId: _serviceId,
      );
      if (!ok) throw StateError('discovery failed');
      stage = 'search';
      notifyListeners();
      return true;
    } catch (e) {
      await _fail('start', '$e');
      return false;
    }
  }

  String _newCid() {
    final r = Random.secure();
    return List.generate(8, (_) => r.nextInt(16).toRadixString(16)).join();
  }

  /// تماس با یک نفر از شبکهٔ مش با یک لمس: دعوت از راه مش می‌رود، بعد از قبول، هر دو گوشی
  /// خودکار به اتصال مستقیم دونفره (سریع‌ترین مسیر) می‌روند و کد تأیید دستی لازم نیست.
  Future<bool> callPeer(String uid, String name) async {
    final mesh = OfflineMeshService.instance;
    autoMode = true;
    error = '';
    if (!mesh.running) {
      error = 'start';
      notifyListeners();
      return false;
    }
    await _ident();
    final cid = _newCid();
    peerName = name;
    stage = 'connecting';
    notifyListeners();
    final reply = Completer<int>();
    mesh.callReplyHandler = (m) {
      if ('${m['cid']}' != cid || reply.isCompleted) return;
      reply.complete((m['cl'] as num?)?.toInt() ?? 3);
    };
    // دعوت را چند بار می‌فرستیم (بستهٔ اول ممکن است گم شود؛ گیرنده تکراری‌ها را نادیده می‌گیرد)
    for (var i = 0; i < 3; i++) {
      mesh.sendCall(<String, dynamic>{'cl': 1, 'cid': cid, 'to': uid});
      if (i < 2) await Future<void>.delayed(const Duration(milliseconds: 700));
      if (reply.isCompleted) break;
    }
    final code = await reply.future.timeout(const Duration(seconds: 25), onTimeout: () => 0);
    mesh.callReplyHandler = null;
    if (code != 2) {
      error = code == 3 ? 'declined' : 'noanswer';
      stage = 'idle';
      notifyListeners();
      return false;
    }
    _resumeMesh = true;
    if (!await _prepare()) {
      _resumeMesh = false;
      try {
        await mesh.start();
      } catch (_) {}
      return false;
    }
    _mode = 'search';
    _autoCid = cid;
    _autoPeerName = name;
    try {
      final ok = await Nearby().startDiscovery(
        cid,
        Strategy.P2P_POINT_TO_POINT,
        onEndpointFound: (id, n, serviceId) {
          if (n != cid || _peerId.isNotEmpty || stage == 'incall') return;
          Nearby().requestConnection(cid, id, onConnectionInitiated: _onInit, onConnectionResult: _onResult, onDisconnected: _onDisc).catchError((_) => false);
        },
        onEndpointLost: (id) {},
        serviceId: _serviceId,
      );
      if (!ok) throw StateError('discovery failed');
      stage = 'connecting';
      notifyListeners();
      _armAutoTimeout();
      return true;
    } catch (e) {
      await _fail('start', '$e');
      await _resumeMeshIfNeeded();
      return false;
    }
  }

  /// پذیرفتن دعوت تماس (طرف مقابل): قبول را از راه مش می‌فرستد، شبکهٔ چت را کنار می‌گذارد و منتظر او می‌ماند.
  Future<bool> answerInvite(Map<String, dynamic> invite) async {
    final mesh = OfflineMeshService.instance;
    autoMode = true;
    final cid = '${invite['cid']}';
    final from = '${invite['u']}';
    final nm = '${invite['n']}'.trim();
    if (!mesh.running || cid.isEmpty || from.isEmpty) {
      error = 'failed';
      notifyListeners();
      return false;
    }
    peerName = nm.isEmpty ? 'Traveler' : nm;
    stage = 'connecting';
    notifyListeners();
    mesh.sendCall(<String, dynamic>{'cl': 2, 'cid': cid, 'to': from});
    await Future<void>.delayed(const Duration(milliseconds: 250));
    mesh.sendCall(<String, dynamic>{'cl': 2, 'cid': cid, 'to': from});
    await Future<void>.delayed(const Duration(milliseconds: 600));
    _resumeMesh = true;
    if (!await _prepare()) {
      _resumeMesh = false;
      try {
        await mesh.start();
      } catch (_) {}
      return false;
    }
    _mode = 'wait';
    _autoCid = cid;
    _autoPeerName = peerName;
    try {
      final ok = await Nearby().startAdvertising(
        cid,
        Strategy.P2P_POINT_TO_POINT,
        onConnectionInitiated: _onInit,
        onConnectionResult: _onResult,
        onDisconnected: _onDisc,
        serviceId: _serviceId,
      );
      if (!ok) throw StateError('advertising failed');
      stage = 'connecting';
      notifyListeners();
      _armAutoTimeout();
      return true;
    } catch (e) {
      await _fail('start', '$e');
      await _resumeMeshIfNeeded();
      return false;
    }
  }

  void _armAutoTimeout() {
    _autoT?.cancel();
    _autoT = Timer(const Duration(seconds: 30), () async {
      if (stage == 'incall' || _autoCid.isEmpty) return;
      await _fail('failed', 'auto connect timeout');
      await _resumeMeshIfNeeded();
    });
  }

  Future<void> connectTo(String id) async {
    if (stage != 'search') return;
    stage = 'connecting';
    notifyListeners();
    try {
      await Nearby().requestConnection(
        myName,
        id,
        onConnectionInitiated: _onInit,
        onConnectionResult: _onResult,
        onDisconnected: _onDisc,
      );
    } catch (e) {
      stage = 'search';
      error = 'failed';
      notifyListeners();
    }
  }

  Future<void> _fail(String code, String detail) async {
    debugPrint('LiveCall $code: $detail');
    await _stopNearby();
    stage = 'idle';
    error = code;
    notifyListeners();
    unawaited(_resumeMeshIfNeeded());
  }

  void _onInit(String id, ConnectionInfo info) {
    _names[id] = info.endpointName;
    // تماس یک‌لمسی: نام تبلیغ همان cid محرمانه‌ای است که فقط از راه دعوت مش رد و بدل شده؛ بدون پرسش قبول می‌شود
    if (_autoCid.isNotEmpty && info.endpointName == _autoCid) {
      Nearby().acceptConnection(
        id,
        onPayLoadRecieved: _onPayload,
        onPayloadTransferUpdate: (id, u) {},
      ).catchError((_) => false);
      return;
    }
    pending = PendingConn(id, info.endpointName, '${info.authenticationToken}');
    notifyListeners();
  }

  Future<void> accept() async {
    final p = pending;
    if (p == null) return;
    pending = null;
    notifyListeners();
    try {
      await Nearby().acceptConnection(
        p.id,
        onPayLoadRecieved: _onPayload,
        onPayloadTransferUpdate: (id, u) {},
      );
    } catch (e) {
      await _fail('failed', '$e');
    }
  }

  Future<void> reject() async {
    final p = pending;
    if (p == null) return;
    pending = null;
    try {
      await Nearby().rejectConnection(p.id);
    } catch (_) {}
    if (stage == 'connecting') stage = _mode == 'search' ? 'search' : 'wait';
    notifyListeners();
  }

  void _onResult(String id, Status s) {
    if (s == Status.CONNECTED) {
      _peerId = id;
      peerName = _autoPeerName.isNotEmpty && _autoCid.isNotEmpty ? _autoPeerName : (_names[id] ?? '');
      error = '';
      _autoT?.cancel();
      _autoT = null;
      _startCall();
    } else {
      pending = null;
      stage = _mode == 'search' ? 'search' : 'wait';
      error = 'rejected';
      notifyListeners();
    }
  }

  void _onDisc(String id) {
    if (id != _peerId) return;
    if (stage == 'incall') _end('lost', false);
  }

  // ------------------------------------------------------------------ تماس

  Future<void> _startCall() async {
    stage = 'incall';
    muted = false;
    speaker = false;
    seconds = 0;
    rttMs = null;
    lossPct = 0;
    jitterMs = 0;
    rxKbps = 0;
    _seq = 0;
    _expected = -1;
    _rx = 0;
    _lost = 0;
    _rxBytes = 0;
    _wRx = 0;
    _wLost = 0;
    _wBytes = 0;
    _jit = 0;
    _lastRx = null;
    _lastAny = null;
    _tick = 0;
    _t0 = DateTime.now();
    notifyListeners();
    try {
      await Nearby().stopAdvertising();
    } catch (_) {}
    try {
      await Nearby().stopDiscovery();
    } catch (_) {}
    unawaited(OfflineMeshService.instance.startLiveForeground(peerName));
    _micSub?.cancel();
    _micSub = _micChannel.receiveBroadcastStream().listen(_onMic, onError: (_) {});
    var ok = false;
    try {
      ok = await _callChannel.invokeMethod<bool>('start') ?? false;
    } catch (_) {}
    if (!ok) {
      error = 'audio';
      await _end('ended', true);
      return;
    }
    try {
      await _callChannel.invokeMethod<bool>('screen', <String, dynamic>{'on': true});
    } catch (_) {}
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
  }

  void _onMic(dynamic d) {
    if (stage != 'incall' || _peerId.isEmpty || d is! Uint8List) return;
    _seq = (_seq + 1) & 0xffff;
    final b = Uint8List(3 + d.length);
    b[0] = 1;
    b[1] = (_seq >> 8) & 0xff;
    b[2] = _seq & 0xff;
    b.setRange(3, b.length, d);
    Nearby().sendBytesPayload(_peerId, b).catchError((_) {});
  }

  void _sendCtl(Map<String, dynamic> m) {
    if (_peerId.isEmpty) return;
    final body = utf8.encode(jsonEncode(m));
    final b = Uint8List(1 + body.length);
    b[0] = 2;
    b.setRange(1, b.length, body);
    Nearby().sendBytesPayload(_peerId, b).catchError((_) {});
  }

  void _onPayload(String from, Payload p) {
    if (p.type != PayloadType.BYTES) return;
    final b = p.bytes;
    if (b == null || b.isEmpty) return;
    _lastAny = DateTime.now();
    if (b[0] == 1) {
      if (stage != 'incall' || b.length < 4) return;
      final seq = (b[1] << 8) | b[2];
      final now = DateTime.now();
      if (_expected < 0) {
        _expected = (seq + 1) & 0xffff;
      } else {
        final gap = (seq - _expected) & 0xffff;
        if (gap < 500) {
          _lost += gap;
          _wLost += gap;
          _expected = (seq + 1) & 0xffff;
        } else {
          return; // بستهٔ دیررسیده یا تکراری؛ پخش نمی‌شود
        }
      }
      _rx++;
      _wRx++;
      _rxBytes += b.length;
      _wBytes += b.length;
      final last = _lastRx;
      if (last != null) {
        final dt = now.difference(last).inMilliseconds;
        if (dt < 1000) _jit += ((dt - 40).abs() - _jit) / 16; // بعد از بی‌صدا/وصل‌شدن دوبارهٔ میکروفن لرزش را خراب نکند
      }
      _lastRx = now;
      _callChannel.invokeMethod<bool>('play', <String, dynamic>{'bytes': Uint8List.sublistView(b, 3)}).catchError((_) => false);
      return;
    }
    if (b[0] == 2) {
      try {
        final m = jsonDecode(utf8.decode(Uint8List.sublistView(b, 1)));
        if (m is! Map) return;
        final k = '${m['k']}';
        if (k == 'ping') {
          _sendCtl(<String, dynamic>{'k': 'pong', 't': m['t']});
        } else if (k == 'pong') {
          final t = (m['t'] as num?)?.toInt();
          if (t != null) {
            final rtt = DateTime.now().millisecondsSinceEpoch - t;
            if (rtt >= 0 && rtt < 20000) {
              final old = rttMs;
              rttMs = old == null ? rtt : ((old * 3 + rtt) / 4).round();
            }
          }
        } else if (k == 'bye') {
          _end('ended', false);
        }
      } catch (_) {}
    }
  }

  void _onTick() {
    if (stage != 'incall') return;
    _tick++;
    final t0 = _t0;
    if (t0 != null) seconds = DateTime.now().difference(t0).inSeconds;
    if (_tick % 2 == 0) {
      _sendCtl(<String, dynamic>{'k': 'ping', 't': DateTime.now().millisecondsSinceEpoch});
      final total = _wRx + _wLost;
      lossPct = total == 0 ? 0 : ((_wLost * 100) / total).round();
      rxKbps = ((_wBytes * 8) / 2000).round();
      jitterMs = _jit.round();
      _wRx = 0;
      _wLost = 0;
      _wBytes = 0;
    }
    // وقتی طرف مقابل میکروفن را بسته، بستهٔ صدا نمی‌فرستد ولی پیام ping هر ۲ ثانیه می‌رسد؛
    // پس زنده‌بودن اتصال با «هر بسته» سنجیده می‌شود، نه فقط صدا (قبلاً بعد از ۱۵ ثانیه بی‌صدایی تماس قطع می‌شد).
    final last = _lastAny;
    final silent = last == null ? DateTime.now().difference(_t0 ?? DateTime.now()).inSeconds > 20 : DateTime.now().difference(last).inSeconds > 15;
    if (silent) {
      _end('lost', false);
      return;
    }
    notifyListeners();
  }

  Future<void> toggleMute() async {
    muted = !muted;
    notifyListeners();
    try {
      await _callChannel.invokeMethod<bool>('mute', <String, dynamic>{'on': muted});
    } catch (_) {}
  }

  Future<void> toggleSpeaker() async {
    speaker = !speaker;
    notifyListeners();
    try {
      await _callChannel.invokeMethod<bool>('speaker', <String, dynamic>{'on': speaker});
    } catch (_) {}
  }

  Future<void> hangUp() => _end('ended', true);

  Future<void> _end(String reason, bool notifyPeer) async {
    if (_ending) return;
    _ending = true;
    final wasCall = stage == 'incall';
    _timer?.cancel();
    _timer = null;
    if (notifyPeer && _peerId.isNotEmpty) {
      _sendCtl(<String, dynamic>{'k': 'bye'});
    }
    try {
      await _micSub?.cancel();
    } catch (_) {}
    _micSub = null;
    try {
      await _callChannel.invokeMethod<bool>('stop');
      await _callChannel.invokeMethod<bool>('screen', <String, dynamic>{'on': false});
    } catch (_) {}
    if (notifyPeer) await Future<void>.delayed(const Duration(milliseconds: 300));
    await _stopNearby();
    if (wasCall) await OfflineMeshService.instance.stopLiveForeground();
    unawaited(_resumeMeshIfNeeded());
    if (wasCall || stage == 'incall') {
      stage = reason == 'lost' ? 'lost' : 'ended';
    } else {
      stage = 'idle';
    }
    _ending = false;
    notifyListeners();
  }

  /// بازگشت به صفحهٔ انتخاب
  Future<void> reset() async {
    if (stage == 'incall') {
      await _end('ended', true);
    } else {
      await _stopNearby();
    }
    stage = 'idle';
    error = '';
    peerName = '';
    autoMode = false;
    unawaited(_resumeMeshIfNeeded());
    notifyListeners();
  }
}
