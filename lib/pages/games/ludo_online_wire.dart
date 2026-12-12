import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../../services/badge_service.dart';
import 'game_api.dart';
import 'ludo_wire.dart';

class _Notifier extends ChangeNotifier {
  void ping() => notifyListeners();
}

class OnlineMember {
  OnlineMember(this.slot, this.name);
  final int slot;
  final String name;
  String get uid => 'p$slot';
}

/// یک اتصال مستقیم (میزبان ↔ یک مهمان). پیام‌های اتصال از ورکر رد می‌شود، بازی مستقیم بین گوشی‌هاست.
class _LudoPeer {
  _LudoPeer({required this.slot, required this.isHost, required this.sendSignal, required this.onConfirmed, required this.onMessage, required this.onClosed});

  final int slot;
  final bool isHost;
  final Future<void> Function(String kind, String data) sendSignal;
  final void Function() onConfirmed;
  final void Function(Map<String, dynamic> m) onMessage;
  final void Function() onClosed;

  static const List<Map<String, dynamic>> _fallbackIce = <Map<String, dynamic>>[
    <String, dynamic>{'urls': <String>['stun:stun.cloudflare.com:3478']},
    <String, dynamic>{'urls': <String>['stun:stun.l.google.com:19302', 'stun:stun1.l.google.com:19302']},
  ];

  RTCPeerConnection? _pc;
  RTCDataChannel? _dc;
  bool closed = false;
  bool confirmed = false;
  Timer? _hello;
  Completer<void>? _gathered;
  bool _gotRemote = false;

  Future<List<Map<String, dynamic>>> _ice() async {
    try {
      final uid = await BadgeService.userUid();
      final j = await BadgeService.call('GET', '/api/call/config', query: <String, String>{'user_uid': uid}, timeout: const Duration(seconds: 5));
      final l = j?['ice_servers'];
      if (l is List && l.isNotEmpty) return l.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    } catch (_) {}
    return _fallbackIce;
  }

  /// میزبان: offer می‌سازد و می‌فرستد. مهمان: منتظر offer می‌ماند (از [onSignal]).
  Future<void> start() async {
    try {
      final pc = await createPeerConnection(<String, dynamic>{'iceServers': await _ice(), 'sdpSemantics': 'unified-plan'});
      if (closed) {
        await pc.close();
        return;
      }
      _pc = pc;
      final gathered = Completer<void>();
      _gathered = gathered;
      pc.onIceGatheringState = (RTCIceGatheringState s) {
        if (s == RTCIceGatheringState.RTCIceGatheringStateComplete && !gathered.isCompleted) gathered.complete();
      };
      pc.onConnectionState = (RTCPeerConnectionState s) {
        if (closed) return;
        if (s == RTCPeerConnectionState.RTCPeerConnectionStateFailed || s == RTCPeerConnectionState.RTCPeerConnectionStateClosed) _lost();
      };
      if (isHost) {
        _bind(await pc.createDataChannel('ludo', RTCDataChannelInit()..ordered = true));
        final offer = await pc.createOffer(<String, dynamic>{});
        await pc.setLocalDescription(offer);
        final sdp = await _sdp();
        if (sdp != null && !closed) await sendSignal('offer', sdp);
      } else {
        pc.onDataChannel = (RTCDataChannel d) => _bind(d);
      }
    } catch (_) {}
  }

  Future<void> onSignal(String kind, String data) async {
    final pc = _pc;
    if (pc == null || closed || _gotRemote) return;
    try {
      if (isHost && kind == 'answer') {
        _gotRemote = true;
        await pc.setRemoteDescription(RTCSessionDescription(data, 'answer'));
      } else if (!isHost && kind == 'offer') {
        _gotRemote = true;
        await pc.setRemoteDescription(RTCSessionDescription(data, 'offer'));
        final a = await pc.createAnswer(<String, dynamic>{});
        await pc.setLocalDescription(a);
        final sdp = await _sdp();
        if (sdp != null && !closed) await sendSignal('answer', sdp);
      }
    } catch (_) {}
  }

  Future<String?> _sdp() async {
    try {
      await _gathered?.future.timeout(const Duration(seconds: 4), onTimeout: () {});
    } catch (_) {}
    final d = await _pc?.getLocalDescription();
    final s = d?.sdp;
    return (s == null || s.isEmpty) ? null : s;
  }

  void _bind(RTCDataChannel dc) {
    _dc = dc;
    dc.onDataChannelState = (RTCDataChannelState s) {
      if (closed) return;
      if (s == RTCDataChannelState.RTCDataChannelOpen) {
        if (!isHost) _startHello();
      } else if (s == RTCDataChannelState.RTCDataChannelClosed) {
        _lost();
      }
    };
    dc.onMessage = (RTCDataChannelMessage m) {
      if (closed || m.isBinary) return;
      Map<String, dynamic> j;
      try {
        final d = jsonDecode(m.text);
        if (d is! Map) return;
        j = Map<String, dynamic>.from(d);
      } catch (_) {
        return;
      }
      final t = j['t'];
      if (t == 'hi' && isHost) {
        _raw(<String, dynamic>{'t': 'hi2'});
        _confirm();
        return;
      }
      if (t == 'hi2' && !isHost) {
        _confirm();
        return;
      }
      if (!confirmed) return;
      onMessage(j);
    };
  }

  void _startHello() {
    var n = 0;
    _hello?.cancel();
    _hello = Timer.periodic(const Duration(milliseconds: 500), (t) {
      if (closed || confirmed || ++n > 24) {
        t.cancel();
        return;
      }
      _raw(<String, dynamic>{'t': 'hi'});
    });
    _raw(<String, dynamic>{'t': 'hi'});
  }

  void _confirm() {
    if (confirmed || closed) return;
    confirmed = true;
    _hello?.cancel();
    onConfirmed();
  }

  void _lost() {
    if (closed) return;
    final was = confirmed;
    closed = true;
    _hello?.cancel();
    _dispose();
    if (was) onClosed();
  }

  bool _raw(Map<String, dynamic> m) {
    final dc = _dc;
    if (dc == null || closed) return false;
    try {
      dc.send(RTCDataChannelMessage(jsonEncode(m)));
      return true;
    } catch (_) {
      return false;
    }
  }

  bool send(Map<String, dynamic> m) => confirmed && _raw(m);

  void _dispose() {
    final dc = _dc;
    final pc = _pc;
    _dc = null;
    _pc = null;
    try {
      dc?.close();
    } catch (_) {}
    try {
      pc?.close();
    } catch (_) {}
  }

  Future<void> close() async {
    closed = true;
    _hello?.cancel();
    _dispose();
  }
}

/// منچ آنلاین: ورکر فقط جفت‌یابی و پیام اتصال می‌دهد؛ تاس و حرکت‌ها روی گوشی میزبان اجرا می‌شود
/// و بین گوشی‌ها مستقیم (WebRTC، میزبان در مرکز) می‌رود. شناسهٔ هر بازیکن «p0..p3» است (شمارهٔ صندلی).
class OnlineWire implements LudoWire {
  OnlineWire();

  final _Notifier _n = _Notifier();
  final StreamController<Map<String, dynamic>> _ev = StreamController<Map<String, dynamic>>.broadcast();
  final Map<int, _LudoPeer> _peers = <int, _LudoPeer>{};

  String roomId = '';
  int mySlot = -1;
  String _name = 'Player';
  String _err = '';
  bool _active = false;
  bool _disposed = false;
  bool _started = false;
  int _after = 0;
  Timer? _poll;
  bool _polling = false;
  int _slowAt = 0;
  List<OnlineMember> members = <OnlineMember>[];
  bool _hostLink = false;

  bool get isHost => mySlot == 0;
  bool get hostLinked => _hostLink;
  bool peerReady(int slot) => _peers[slot]?.confirmed ?? false;

  @override
  String get myUid => 'p${mySlot < 0 ? 0 : mySlot}';
  @override
  String get myName => _name;
  @override
  bool get running => _active;
  @override
  String get lastError => _err;
  @override
  int get peerCount => _peers.values.where((p) => p.confirmed).length;
  @override
  Stream<Map<String, dynamic>> get events => _ev.stream;

  @override
  void addListener(VoidCallback l) => _n.addListener(l);
  @override
  void removeListener(VoidCallback l) => _n.removeListener(l);
  void _notify() {
    if (!_disposed) _n.ping();
  }

  @override
  void attach() {}
  @override
  void detach() {}
  @override
  Future<bool> start() async => true;
  @override
  Future<void> stop() async {}
  @override
  String freshRoomCode() => roomId;

  @override
  bool isReachable(String uid) {
    if (uid == myUid) return true;
    if (!uid.startsWith('p')) return false; // ربات
    final s = int.tryParse(uid.substring(1)) ?? -1;
    if (isHost) return _peers[s]?.confirmed ?? false;
    return s == 0 ? _hostLink : true; // مهمان فقط وضعیت اتصال خودش به میزبان را می‌داند
  }

  // ------------------------------------------------------------------ ورکر

  /// پیدا کردن اتاق یا ساختن اتاق تازه. null = موفق، وگرنه متن خطا.
  Future<String?> matchmake(String displayName) async {
    _name = displayName.trim().isEmpty ? 'Player' : displayName.trim();
    final j = await GameApi.post('/api/ludo/quick', <String, dynamic>{'name': _name}, const Duration(seconds: 10));
    if (j == null) return 'net';
    if (j['success'] != true) return '${j['error'] ?? 'fail'}';
    _takeRoom(j['room']);
    if (roomId.isEmpty || mySlot < 0) return 'fail';
    _active = true;
    _startPolling();
    return null;
  }

  void _takeRoom(dynamic r) {
    if (r is! Map) return;
    roomId = '${r['id']}';
    mySlot = (r['my_slot'] as num?)?.toInt() ?? -1;
    final l = <OnlineMember>[];
    for (final m in (r['members'] as List? ?? const <dynamic>[]).whereType<Map>()) {
      l.add(OnlineMember((m['slot'] as num?)?.toInt() ?? 0, '${m['name'] ?? ''}'));
    }
    members = l;
  }

  void _startPolling() {
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(milliseconds: 1500), (_) => _pollOnce());
  }

  /// بعد از اینکه همهٔ اتصال‌ها برقرار شد، ضربان کند می‌شود (هر ۸ ثانیه) تا ورکر سبک بماند.
  Future<void> _pollOnce() async {
    if (_polling || _disposed || !_active || _started) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final settled = isHost ? (members.length > 1 && members.where((m) => m.slot != 0).every((m) => peerReady(m.slot))) : _hostLink;
    if (settled && now - _slowAt < 8000) return;
    if (settled) _slowAt = now;
    _polling = true;
    try {
      final j = await GameApi.get('/api/ludo/state', <String, String>{'room_id': roomId, 'after': '$_after'});
      if (j == null) return;
      if (j['success'] != true) {
        if (j['error'] == 'room_gone') {
          _err = 'room_gone';
          _active = false;
          _notify();
        }
        return;
      }
      final before = members.map((m) => m.slot).join(',');
      _takeRoom(j['room']);
      if (isHost) {
        for (final m in members) {
          if (m.slot == 0) continue;
          final old = _peers[m.slot];
          if (old == null || old.closed) {
            await old?.close();
            _spawn(m.slot);
          }
        }
        final alive = members.map((m) => m.slot).toSet();
        for (final s in _peers.keys.toList()) {
          if (!alive.contains(s)) {
            await _peers.remove(s)?.close();
          }
        }
      } else if (!_peers.containsKey(0)) {
        _spawn(0);
      }
      for (final s in (j['signals'] as List? ?? const <dynamic>[]).whereType<Map>()) {
        final id = (s['id'] as num?)?.toInt() ?? 0;
        if (id > _after) _after = id;
        final slot = isHost ? ((s['slot'] as num?)?.toInt() ?? -1) : 0;
        await _peers[slot]?.onSignal('${s['kind']}', '${s['data']}');
      }
      if (before != members.map((m) => m.slot).join(',')) _notify();
    } catch (_) {
    } finally {
      _polling = false;
    }
  }

  void _spawn(int slot) {
    final p = _LudoPeer(
      slot: slot,
      isHost: isHost,
      sendSignal: (kind, data) async {
        await GameApi.post('/api/ludo/signal', <String, dynamic>{'room_id': roomId, 'slot': slot, 'kind': kind, 'data': data});
      },
      onConfirmed: () {
        if (!isHost) _hostLink = true;
        _notify();
      },
      onMessage: (m) => _incoming(slot, m),
      onClosed: () {
        if (!isHost) _hostLink = false;
        _notify();
      },
    );
    _peers[slot] = p;
    p.start();
  }

  /// میزبان: پیام ورودی از صندلی [slot]. مهمان: پیام از میزبان.
  void _incoming(int slot, Map<String, dynamic> m) {
    if (isHost) {
      final from = 'p$slot';
      m['u'] = from; // هویت را از کانال می‌گیریم، نه از متن پیام (جلوگیری از جعل)
      final to = m['to'];
      final toHost = to == null || '$to' == myUid;
      if (to == null || '$to' != myUid) {
        // چت و پیام‌های همگانی را میزبان به بقیه می‌رساند
        final fw = Map<String, dynamic>.of(m)..['rl'] = 1;
        for (final e in _peers.entries) {
          if (e.key == slot) continue;
          if (to != null && '$to' != 'p${e.key}') continue;
          e.value.send(fw);
        }
      }
      if (toHost) _ev.add(m);
    } else {
      if (m['rl'] != 1) m['u'] = 'p0';
      _ev.add(m);
    }
  }

  @override
  void send(Map<String, dynamic> m) {
    final out = Map<String, dynamic>.of(m)..['u'] = myUid;
    out.putIfAbsent('n', () => _name);
    if (isHost) {
      final to = out['to'];
      for (final e in _peers.entries) {
        if (to != null && '$to' != 'p${e.key}') continue;
        e.value.send(out);
      }
    } else {
      _peers[0]?.send(out);
    }
  }

  @override
  void retryUntil(Map<String, dynamic> m, bool Function() keep, {int ms = 600, int times = 12}) {
    var n = 0;
    Timer.periodic(Duration(milliseconds: ms), (t) {
      if (++n > times || !keep() || _disposed) {
        t.cancel();
        return;
      }
      send(m);
    });
  }

  /// میزبان: اتاق بسته می‌شود (کسی دیگر نمی‌پیوندد) و پیام‌رسانی ورکر برای همیشه تمام.
  Future<void> closeRoom() async {
    if (!isHost || _started) return;
    _started = true;
    _poll?.cancel();
    await GameApi.post('/api/ludo/start', <String, dynamic>{'room_id': roomId});
  }

  /// نتیجهٔ بازی (برد/باخت) برای آمار؛ بدون سکه.
  Future<void> reportResult(bool win) async {
    if (roomId.isEmpty) return;
    await GameApi.post('/api/ludo/result', <String, dynamic>{'room_id': roomId, 'result': win ? 'win' : 'loss'});
  }

  /// بازی شروع شده؛ دیگر نیازی به پرسش از ورکر نیست.
  void quiet() => _poll?.cancel();

  Future<void> leave() async {
    if (roomId.isEmpty) return;
    await GameApi.post('/api/ludo/leave', <String, dynamic>{'room_id': roomId});
  }

  Future<void> dispose({bool notifyServer = true}) async {
    if (_disposed) return;
    _disposed = true;
    _poll?.cancel();
    final id = roomId;
    for (final p in _peers.values) {
      await p.close();
    }
    _peers.clear();
    if (notifyServer && id.isNotEmpty) {
      try {
        await GameApi.post('/api/ludo/leave', <String, dynamic>{'room_id': id});
      } catch (_) {}
    }
    await _ev.close();
    _n.dispose();
  }
}

/// آمار کوچک برای پیام «چند نفر آنلاین هستند» (فقط ظاهر لابی).
int ludoRandomBetween(Random r, int a, int b) => a + r.nextInt(b - a + 1);
