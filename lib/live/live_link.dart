import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'live_api.dart';
import 'live_record.dart';

/// حالت چت هنگام کلاس: بسته (فقط معلم) | با تأیید معلم | باز (با محدودیت سرعت)
enum LiveChatMode { closed, approval, open }

String liveModeName(LiveChatMode m) => m == LiveChatMode.closed ? 'closed' : (m == LiveChatMode.approval ? 'approval' : 'open');
LiveChatMode liveModeFrom(String? s) => s == 'open' ? LiveChatMode.open : (s == 'approval' ? LiveChatMode.approval : LiveChatMode.closed);

/// کیفیت ارسال تصویر معلم
enum LiveQuality { audio, low, normal }

class LiveChatMsg {
  LiveChatMsg(this.from, this.text, {this.mine = false, this.teacher = false}) : at = DateTime.now();
  final String from;
  final String text;
  final bool mine;
  final bool teacher;
  final DateTime at;
}

Future<void> _waitGather(RTCPeerConnection pc, {Duration timeout = const Duration(seconds: 4)}) async {
  final c = Completer<void>();
  pc.onIceGatheringState = (s) {
    if (s == RTCIceGatheringState.RTCIceGatheringStateComplete && !c.isCompleted) c.complete();
  };
  try {
    if (await pc.getIceGatheringState() == RTCIceGatheringState.RTCIceGatheringStateComplete && !c.isCompleted) c.complete();
  } catch (_) {}
  await c.future.timeout(timeout, onTimeout: () {});
}

Map<String, dynamic> _pcConfig(List<Map<String, dynamic>> ice) => {
      'iceServers': ice,
      'sdpSemantics': 'unified-plan',
      'bundlePolicy': 'max-bundle',
      'rtcpMuxPolicy': 'require',
    };

// ======================================================================
// معلم: یک اتصال جدا به هر بیننده (حداکثر ۱۰ نفر پیش‌فرض)؛ اسلاید و چت هم از همین اتصال می‌رود
// ======================================================================
class _TPeer {
  _TPeer(this.peerId, this.uid, this.name, this.pc);
  final int peerId;
  final String uid;
  final String name;
  final RTCPeerConnection pc;
  RTCDataChannel? dc;
  bool open = false;
  bool hand = false;
  bool allowed = false;
  DateTime lastChat = DateTime.fromMillisecondsSinceEpoch(0);
  final Set<int> sent = {};
  bool closed = false;

  void send(Map<String, dynamic> m) {
    final d = dc;
    if (d == null || !open) return;
    try {
      d.send(RTCDataChannelMessage(jsonEncode(m)));
    } catch (_) {}
  }
}

class LiveTeacherHub extends ChangeNotifier {
  LiveTeacherHub({required this.groupId, required this.title, required this.quality, required this.record});

  final int groupId;
  String title;
  final LiveQuality quality;
  final bool record;

  int classId = 0;
  int maxViewers = 10;
  String error = '';
  bool started = false;
  bool ended = false;
  bool recording = false;
  bool micOn = true;
  bool camOn = true;
  LiveChatMode mode = LiveChatMode.closed;
  final List<Uint8List> slides = [];
  int page = -1;
  final List<LiveChatMsg> chat = [];
  final RTCVideoRenderer localRenderer = RTCVideoRenderer();
  MediaStream? _local;
  final Map<int, _TPeer> _peers = {};
  Timer? _pollTimer;
  bool _pollBusy = false;
  int _pollFails = 0;
  final LiveRecorder _recorder = LiveRecorder();
  final DateTime startedAt = DateTime.now();
  String? recordedPath;

  int get viewers => _peers.values.where((p) => p.open).length;
  List<({int id, String name, bool hand, bool allowed})> get peerList =>
      _peers.values.map((p) => (id: p.peerId, name: p.name, hand: p.hand, allowed: p.allowed)).toList();
  int get hands => _peers.values.where((p) => p.hand).length;

  int get _kbps => quality == LiveQuality.low ? 180 : 350;

  Future<bool> start() async {
    try {
      final video = quality == LiveQuality.audio
          ? false
          : {
              'facingMode': 'user',
              'width': {'ideal': quality == LiveQuality.low ? 320 : 480},
              'height': {'ideal': quality == LiveQuality.low ? 240 : 360},
              'frameRate': {'ideal': quality == LiveQuality.low ? 15 : 20},
            };
      _local = await navigator.mediaDevices.getUserMedia({
        'audio': {'echoCancellation': true, 'noiseSuppression': true, 'autoGainControl': true},
        'video': video,
      });
      await localRenderer.initialize();
      localRenderer.srcObject = _local;
    } catch (e) {
      error = 'media';
      notifyListeners();
      return false;
    }
    final r = await LiveApi.start(groupId, title);
    if (r == null) {
      error = 'net';
      await _disposeMedia();
      notifyListeners();
      return false;
    }
    if (r['success'] != true) {
      error = '${r['message'] ?? r['error'] ?? 'start'}';
      await _disposeMedia();
      notifyListeners();
      return false;
    }
    classId = (r['class_id'] as num?)?.toInt() ?? 0;
    maxViewers = (r['max_viewers'] as num?)?.toInt() ?? 10;
    if (classId <= 0) {
      error = 'start';
      await _disposeMedia();
      notifyListeners();
      return false;
    }
    started = true;
    _pollTimer = Timer.periodic(const Duration(milliseconds: 2500), (_) => _poll());
    if (record) {
      final vt = _local?.getVideoTracks() ?? <MediaStreamTrack>[];
      if (vt.isNotEmpty) recording = await _recorder.start(vt.first);
    }
    notifyListeners();
    return true;
  }

  // ---------- پذیرش بیننده‌ها ----------
  Future<void> _poll() async {
    if (_pollBusy || ended) return;
    _pollBusy = true;
    try {
      final r = await LiveApi.pollTeacher(classId);
      if (r == null) {
        if (++_pollFails >= 8) {
          error = 'net';
          notifyListeners();
        }
        return;
      }
      _pollFails = 0;
      if (r['live'] == false) {
        // کلاس از سمت دیگری (مدیر گروه) بسته شده
        ended = true;
        notifyListeners();
        return;
      }
      final peers = r['peers'];
      if (peers is List) {
        for (final p in peers) {
          if (p is Map) unawaited(_accept(Map<String, dynamic>.from(p)));
        }
      }
    } finally {
      _pollBusy = false;
    }
  }

  Future<void> _accept(Map<String, dynamic> j) async {
    final peerId = (j['peer_id'] as num?)?.toInt() ?? 0;
    final offer = '${j['offer_sdp'] ?? ''}';
    if (peerId <= 0 || offer.isEmpty || _peers.containsKey(peerId)) return;
    // اگر همین کاربر قبلاً اتصال داشت (دوباره وارد شده) اتصال قدیمی را ببند
    final uid = '${j['viewer_uid'] ?? ''}';
    for (final old in _peers.values.where((p) => p.uid == uid).toList()) {
      _drop(old.peerId);
    }
    try {
      final ice = await LiveApi.iceServers();
      final pc = await createPeerConnection(_pcConfig(ice));
      final tp = _TPeer(peerId, uid, '${j['name'] ?? ''}'.trim().isEmpty ? 'کاربر' : '${j['name']}', pc);
      _peers[peerId] = tp;
      pc.onDataChannel = (ch) {
        tp.dc = ch;
        ch.onMessage = (m) => _onViewerMsg(tp, m);
        ch.onDataChannelState = (s) {
          if (s == RTCDataChannelState.RTCDataChannelOpen) {
            tp.open = true;
            _onOpen(tp);
          } else if (s == RTCDataChannelState.RTCDataChannelClosed) {
            _drop(tp.peerId);
          }
        };
      };
      pc.onConnectionState = (s) {
        if (s == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
          unawaited(_tune(pc));
        } else if (s == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
            s == RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
          _drop(tp.peerId);
        }
      };
      await pc.setRemoteDescription(RTCSessionDescription(offer, 'offer'));
      final local = _local;
      if (local != null) {
        for (final t in local.getTracks()) {
          await pc.addTrack(t, local);
        }
      }
      final ans = await pc.createAnswer();
      await pc.setLocalDescription(ans);
      await _waitGather(pc);
      final d = await pc.getLocalDescription();
      if (d?.sdp == null || !await LiveApi.answer(peerId, d!.sdp!)) {
        _drop(peerId);
        return;
      }
      // اگر ظرف ۳۰ ثانیه وصل نشد، آزاد شود
      Timer(const Duration(seconds: 30), () {
        final p = _peers[peerId];
        if (p != null && !p.open) _drop(peerId);
      });
      notifyListeners();
    } catch (e) {
      debugPrint('LiveTeacherHub accept failed: $e');
      _drop(peerId);
    }
  }

  Future<void> _tune(RTCPeerConnection pc) async {
    try {
      for (final s in await pc.getSenders()) {
        if (s.track?.kind != 'video') continue;
        final params = s.parameters;
        final enc = params.encodings;
        if (enc == null || enc.isEmpty) continue;
        for (final e in enc) {
          e.maxBitrate = _kbps * 1000;
          e.maxFramerate = quality == LiveQuality.low ? 15 : 20;
        }
        await s.setParameters(params);
      }
    } catch (e) {
      debugPrint('LiveTeacherHub tune failed: $e');
    }
  }

  void _drop(int peerId) {
    final p = _peers.remove(peerId);
    if (p == null || p.closed) return;
    p.closed = true;
    try {
      p.dc?.close();
    } catch (_) {}
    try {
      p.pc.close();
    } catch (_) {}
    unawaited(LiveApi.leave(peerId));
    _broadcastCount();
    notifyListeners();
  }

  void kick(int peerId) => _drop(peerId);

  void _onOpen(_TPeer p) {
    p.send({'t': 'hello', 'title': title, 'mode': liveModeName(mode), 'page': page, 'n': slides.length});
    if (page >= 0) {
      unawaited(_sendSlide(p, page));
      if (page + 1 < slides.length) unawaited(_sendSlide(p, page + 1));
    }
    for (final m in chat.reversed.take(20).toList().reversed) {
      p.send({'t': 'chat', 'from': m.from, 'text': m.text, 'tc': m.teacher ? 1 : 0});
    }
    _broadcastCount();
    notifyListeners();
  }

  void _broadcast(Map<String, dynamic> m) {
    for (final p in _peers.values) {
      p.send(m);
    }
  }

  void _broadcastCount() => _broadcast({'t': 'cnt', 'n': viewers});

  // ---------- پیام‌های بیننده ----------
  void _onViewerMsg(_TPeer p, RTCDataChannelMessage m) {
    if (m.isBinary) return;
    Map<String, dynamic> j;
    try {
      j = Map<String, dynamic>.from(jsonDecode(m.text) as Map);
    } catch (_) {
      return;
    }
    switch (j['t']) {
      case 'chat':
        var text = '${j['text'] ?? ''}'.trim();
        if (text.isEmpty) return;
        if (text.length > 300) text = text.substring(0, 300);
        if (mode == LiveChatMode.closed) {
          p.send({'t': 'deny', 'r': 'closed'});
          return;
        }
        if (mode == LiveChatMode.approval && !p.allowed) {
          p.send({'t': 'deny', 'r': 'wait'});
          return;
        }
        final now = DateTime.now();
        if (now.difference(p.lastChat) < const Duration(seconds: 3)) {
          p.send({'t': 'deny', 'r': 'slow'});
          return;
        }
        p.lastChat = now;
        _addChat(p.name, text, teacher: false);
        break;
      case 'hand':
        p.hand = j['on'] == true;
        notifyListeners();
        break;
      case 'need':
        final i = (j['i'] as num?)?.toInt() ?? -1;
        if (i >= 0 && i < slides.length) {
          p.sent.remove(i);
          unawaited(_sendSlide(p, i));
        }
        break;
    }
  }

  void _addChat(String from, String text, {required bool teacher}) {
    chat.add(LiveChatMsg(from, text, mine: teacher, teacher: teacher));
    if (chat.length > 200) chat.removeAt(0);
    _broadcast({'t': 'chat', 'from': from, 'text': text, 'tc': teacher ? 1 : 0});
    notifyListeners();
  }

  void sendChat(String text, String myName) {
    final t = text.trim();
    if (t.isEmpty) return;
    _addChat(myName, t.length > 300 ? t.substring(0, 300) : t, teacher: true);
  }

  void setMode(LiveChatMode m) {
    mode = m;
    if (m != LiveChatMode.approval) {
      for (final p in _peers.values) {
        if (p.allowed) {
          p.allowed = false;
          p.send({'t': 'allow', 'on': false});
        }
      }
    }
    _broadcast({'t': 'mode', 'm': liveModeName(m)});
    notifyListeners();
  }

  void allow(int peerId, bool on) {
    final p = _peers[peerId];
    if (p == null) return;
    p.allowed = on;
    p.hand = false;
    p.send({'t': 'allow', 'on': on});
    notifyListeners();
  }

  // ---------- اسلاید ----------
  void setSlides(List<Uint8List> list) {
    slides
      ..clear()
      ..addAll(list);
    for (final p in _peers.values) {
      p.sent.clear();
    }
    page = slides.isEmpty ? -1 : 0;
    _announcePage();
    notifyListeners();
  }

  void goto(int i) {
    if (slides.isEmpty) return;
    page = i.clamp(0, slides.length - 1);
    _announcePage();
    notifyListeners();
  }

  void next() => goto(page + 1);
  void prev() => goto(page - 1);

  void _announcePage() {
    _broadcast({'t': 'page', 'i': page, 'n': slides.length});
    if (page < 0) return;
    for (final p in _peers.values) {
      unawaited(_sendSlide(p, page));
      if (page + 1 < slides.length) unawaited(_sendSlide(p, page + 1));
    }
  }

  Future<void> _sendSlide(_TPeer p, int i) async {
    if (i < 0 || i >= slides.length || p.sent.contains(i) || !p.open) return;
    p.sent.add(i);
    final b64 = base64Encode(slides[i]);
    const chunk = 12000;
    final total = (b64.length / chunk).ceil();
    for (var k = 0; k < total; k++) {
      if (p.closed) return;
      final end = (k + 1) * chunk > b64.length ? b64.length : (k + 1) * chunk;
      p.send({'t': 'sl', 'i': i, 'k': k, 'K': total, 'd': b64.substring(k * chunk, end)});
      if (k % 5 == 4) await Future<void>.delayed(const Duration(milliseconds: 12));
    }
  }

  // ---------- کنترل دوربین و میکروفن ----------
  void toggleMic() {
    micOn = !micOn;
    for (final t in _local?.getAudioTracks() ?? <MediaStreamTrack>[]) {
      t.enabled = micOn;
    }
    notifyListeners();
  }

  void toggleCam() {
    camOn = !camOn;
    for (final t in _local?.getVideoTracks() ?? <MediaStreamTrack>[]) {
      t.enabled = camOn;
    }
    notifyListeners();
  }

  Future<void> flip() async {
    final v = _local?.getVideoTracks() ?? <MediaStreamTrack>[];
    if (v.isEmpty) return;
    try {
      await Helper.switchCamera(v.first);
    } catch (_) {}
  }

  bool get hasVideo => (_local?.getVideoTracks() ?? <MediaStreamTrack>[]).isNotEmpty;

  // ---------- پایان ----------
  Future<void> end() async {
    if (ended && _peers.isEmpty && _local == null) return;
    ended = true;
    _pollTimer?.cancel();
    _broadcast({'t': 'end'});
    await Future<void>.delayed(const Duration(milliseconds: 300));
    for (final id in _peers.keys.toList()) {
      _drop(id);
    }
    if (classId > 0) unawaited(LiveApi.stop(classId));
    if (_recorder.running) recordedPath = await _recorder.stop();
    await _disposeMedia();
    notifyListeners();
  }

  Future<void> _disposeMedia() async {
    try {
      for (final t in _local?.getTracks() ?? <MediaStreamTrack>[]) {
        await t.stop();
      }
      await _local?.dispose();
    } catch (_) {}
    _local = null;
    try {
      localRenderer.srcObject = null;
      await localRenderer.dispose();
    } catch (_) {}
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }
}

// ======================================================================
// بیننده: یک اتصال به معلم؛ اسلاید و چت از کانال داده می‌آید
// ======================================================================
enum LiveViewState { connecting, connected, ended, full, failed }

class LiveViewerLink extends ChangeNotifier {
  LiveViewerLink({required this.classId, required this.myName});

  final int classId;
  final String myName;

  LiveViewState state = LiveViewState.connecting;
  String message = '';
  String title = '';
  LiveChatMode mode = LiveChatMode.closed;
  bool allowed = false;
  bool handUp = false;
  int viewers = 0;
  int page = -1;
  int total = 0;
  bool teacherVideo = false;
  final RTCVideoRenderer remote = RTCVideoRenderer();
  final Map<int, Uint8List> slides = {};
  final Map<int, List<String?>> _chunks = {};
  final Set<int> _asked = {};
  final List<LiveChatMsg> chat = [];
  String denyNote = '';

  RTCPeerConnection? _pc;
  RTCDataChannel? _dc;
  int _peerId = 0;
  bool _disposed = false;
  bool _rendererReady = false;

  bool get canChat => mode == LiveChatMode.open || (mode == LiveChatMode.approval && allowed);
  Uint8List? get currentSlide => page >= 0 ? slides[page] : null;

  void _set(LiveViewState s, [String msg = '']) {
    state = s;
    message = msg;
    if (!_disposed) notifyListeners();
  }

  Future<void> join() async {
    _set(LiveViewState.connecting);
    await _closePc();
    try {
      if (!_rendererReady) {
        await remote.initialize();
        _rendererReady = true;
      }
      final ice = await LiveApi.iceServers();
      final pc = await createPeerConnection(_pcConfig(ice));
      _pc = pc;
      await pc.addTransceiver(
        kind: RTCRtpMediaType.RTCRtpMediaTypeAudio,
        init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly),
      );
      await pc.addTransceiver(
        kind: RTCRtpMediaType.RTCRtpMediaTypeVideo,
        init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly),
      );
      final dc = await pc.createDataChannel('live', RTCDataChannelInit()..ordered = true);
      _dc = dc;
      dc.onMessage = _onMsg;
      dc.onDataChannelState = (s) {
        if (s == RTCDataChannelState.RTCDataChannelOpen) {
          _send({'t': 'hi', 'name': myName});
          if (state != LiveViewState.ended) _set(LiveViewState.connected);
        } else if (s == RTCDataChannelState.RTCDataChannelClosed && state == LiveViewState.connected) {
          _set(LiveViewState.failed, 'اتصال قطع شد');
        }
      };
      pc.onTrack = (e) {
        if (e.streams.isNotEmpty) {
          remote.srcObject = e.streams.first;
          if (e.track.kind == 'video') teacherVideo = true;
          if (!_disposed) notifyListeners();
        }
      };
      pc.onConnectionState = (s) {
        if (s == RTCPeerConnectionState.RTCPeerConnectionStateFailed && state != LiveViewState.ended) {
          _set(LiveViewState.failed, 'اتصال برقرار نشد');
        }
      };
      final offer = await pc.createOffer({'offerToReceiveAudio': true, 'offerToReceiveVideo': true});
      await pc.setLocalDescription(offer);
      await _waitGather(pc);
      final d = await pc.getLocalDescription();
      final r = await LiveApi.join(classId, d?.sdp ?? '');
      if (r == null) {
        _set(LiveViewState.failed, 'اینترنت یا سرور در دسترس نیست');
        return;
      }
      if (r['success'] != true) {
        final code = '${r['error'] ?? ''}';
        _set(code == 'full' ? LiveViewState.full : (code == 'ended' ? LiveViewState.ended : LiveViewState.failed), '${r['message'] ?? ''}');
        return;
      }
      LiveApi.rememberIce(r['ice_servers']);
      _peerId = (r['peer_id'] as num?)?.toInt() ?? 0;
      // منتظر پاسخ معلم (حداکثر ۴۵ ثانیه)
      for (var i = 0; i < 30 && !_disposed; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 1500));
        final a = await LiveApi.getAnswer(_peerId);
        if (a == null) continue;
        if (a['gone'] == true || a['ended'] == true) {
          _set(LiveViewState.ended, 'کلاس تمام شده است');
          return;
        }
        final sdp = '${a['answer_sdp'] ?? ''}';
        if (sdp.isNotEmpty) {
          await pc.setRemoteDescription(RTCSessionDescription(sdp, 'answer'));
          // ۲۵ ثانیه برای برقراری اتصال داده
          for (var k = 0; k < 25 && !_disposed; k++) {
            if (state == LiveViewState.connected) return;
            await Future<void>.delayed(const Duration(seconds: 1));
          }
          if (state != LiveViewState.connected && state != LiveViewState.ended) {
            _set(LiveViewState.failed, 'اتصال برقرار نشد؛ دوباره تلاش کنید');
          }
          return;
        }
      }
      _set(LiveViewState.failed, 'معلم پاسخ نداد؛ دوباره تلاش کنید');
    } catch (e) {
      debugPrint('LiveViewerLink join failed: $e');
      _set(LiveViewState.failed, 'خطا در اتصال');
    }
  }

  void _send(Map<String, dynamic> m) {
    try {
      _dc?.send(RTCDataChannelMessage(jsonEncode(m)));
    } catch (_) {}
  }

  void _onMsg(RTCDataChannelMessage m) {
    if (m.isBinary) return;
    Map<String, dynamic> j;
    try {
      j = Map<String, dynamic>.from(jsonDecode(m.text) as Map);
    } catch (_) {
      return;
    }
    switch (j['t']) {
      case 'hello':
        title = '${j['title'] ?? ''}';
        mode = liveModeFrom('${j['mode']}');
        page = (j['page'] as num?)?.toInt() ?? -1;
        total = (j['n'] as num?)?.toInt() ?? 0;
        _wantSlide(page);
        break;
      case 'page':
        page = (j['i'] as num?)?.toInt() ?? -1;
        total = (j['n'] as num?)?.toInt() ?? 0;
        if (total == 0) slides.clear();
        _wantSlide(page);
        break;
      case 'sl':
        _onChunk(j);
        break;
      case 'mode':
        mode = liveModeFrom('${j['m']}');
        if (mode != LiveChatMode.approval) allowed = false;
        break;
      case 'allow':
        allowed = j['on'] == true;
        if (allowed) handUp = false;
        break;
      case 'deny':
        final r = '${j['r']}';
        denyNote = r == 'closed' ? 'چت الان بسته است' : (r == 'wait' ? 'برای نوشتن باید معلم اجازه بدهد' : 'کمی صبر کنید');
        break;
      case 'chat':
        chat.add(LiveChatMsg('${j['from'] ?? ''}', '${j['text'] ?? ''}', teacher: j['tc'] == 1));
        if (chat.length > 200) chat.removeAt(0);
        break;
      case 'cnt':
        viewers = (j['n'] as num?)?.toInt() ?? viewers;
        break;
      case 'end':
        _set(LiveViewState.ended, 'کلاس تمام شد');
        return;
    }
    if (!_disposed) notifyListeners();
  }

  void _wantSlide(int i) {
    if (i < 0 || slides.containsKey(i) || _asked.contains(i)) return;
    // اگر تا ۲ ثانیه از معلم نیامد، خودمان بخواهیم
    _asked.add(i);
    Timer(const Duration(seconds: 2), () {
      if (!_disposed && !slides.containsKey(i)) _send({'t': 'need', 'i': i});
    });
  }

  void _onChunk(Map<String, dynamic> j) {
    final i = (j['i'] as num?)?.toInt() ?? -1;
    final k = (j['k'] as num?)?.toInt() ?? -1;
    final n = (j['K'] as num?)?.toInt() ?? 0;
    if (i < 0 || k < 0 || n <= 0 || k >= n || slides.containsKey(i)) return;
    final list = _chunks.putIfAbsent(i, () => List<String?>.filled(n, null));
    if (list.length != n) return;
    list[k] = '${j['d'] ?? ''}';
    if (list.every((e) => e != null)) {
      try {
        slides[i] = base64Decode(list.join());
      } catch (_) {}
      _chunks.remove(i);
    }
  }

  void sendChat(String text) {
    final t = text.trim();
    if (t.isEmpty) return;
    denyNote = '';
    if (!canChat) {
      denyNote = mode == LiveChatMode.closed ? 'چت الان بسته است' : 'برای نوشتن باید معلم اجازه بدهد';
      notifyListeners();
      return;
    }
    _send({'t': 'chat', 'text': t});
  }

  void toggleHand() {
    handUp = !handUp;
    _send({'t': 'hand', 'on': handUp});
    notifyListeners();
  }

  Future<void> _closePc() async {
    try {
      await _dc?.close();
    } catch (_) {}
    try {
      await _pc?.close();
    } catch (_) {}
    _dc = null;
    _pc = null;
    if (_peerId > 0) {
      unawaited(LiveApi.leave(_peerId));
      _peerId = 0;
    }
  }

  Future<void> leave() async {
    _disposed = true;
    await _closePc();
    try {
      remote.srcObject = null;
      await remote.dispose();
    } catch (_) {}
  }
}
