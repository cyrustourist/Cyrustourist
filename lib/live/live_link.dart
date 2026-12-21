import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'live_api.dart';
import 'live_config.dart';
import 'live_record.dart';

/// حالت چت هنگام کلاس: بسته (فقط استاد) | با تأیید استاد | باز (با محدودیت سرعت)
enum LiveChatMode { closed, approval, open }

String liveModeName(LiveChatMode m) => m == LiveChatMode.closed ? 'closed' : (m == LiveChatMode.approval ? 'approval' : 'open');
LiveChatMode liveModeFrom(String? s) => s == 'open' ? LiveChatMode.open : (s == 'approval' ? LiveChatMode.approval : LiveChatMode.closed);

class LiveChatMsg {
  LiveChatMsg(this.from, this.text, {this.mine = false, this.teacher = false}) : at = DateTime.now();
  final String from;
  final String text;
  final bool mine;
  final bool teacher;
  final DateTime at;
}

bool _hasTurn(List<Map<String, dynamic>> ice) {
  for (final s in ice) {
    final u = s['urls'];
    final l = u is List ? u : [u];
    for (final x in l) {
      final t = '$x';
      if (t.startsWith('turn:') || t.startsWith('turns:')) return true;
    }
  }
  return false;
}

/// اتصال بدون ارسال تدریجی (trickle) است؛ پس باید تا رسیدن آدرس relay (در صورت وجود TURN) صبر کنیم،
/// وگرنه گوشی‌های پشت NAT/اینترنت همراه وصل نمی‌شوند. همان منطقی که تماس‌ها استفاده می‌کنند.
Future<String> _localSdpAfterGathering(RTCPeerConnection pc, {required bool wantRelay}) async {
  var complete = false;
  pc.onIceGatheringState = (s) {
    if (s == RTCIceGatheringState.RTCIceGatheringStateComplete) complete = true;
  };
  final end = DateTime.now().add(Duration(seconds: wantRelay ? 6 : 3));
  var sdp = '';
  while (DateTime.now().isBefore(end)) {
    final d = await pc.getLocalDescription();
    sdp = d?.sdp ?? '';
    final good = wantRelay ? sdp.contains(' typ relay') : (sdp.contains(' typ srflx') || sdp.contains(' typ relay'));
    if (good) {
      await Future<void>.delayed(const Duration(milliseconds: 150));
      break;
    }
    if (complete) break;
    await Future<void>.delayed(const Duration(milliseconds: 150));
  }
  final d = await pc.getLocalDescription();
  return d?.sdp ?? sdp;
}

Map<String, dynamic> _pcConfig(List<Map<String, dynamic>> ice) => {
      'iceServers': ice,
      'sdpSemantics': 'unified-plan',
      'bundlePolicy': 'max-bundle',
      'rtcpMuxPolicy': 'require',
      'iceCandidatePoolSize': 1,
    };

// ======================================================================
// استاد: یک اتصال جدا به هر بیننده؛ اسلاید، چت، فهرست کاربران و (اختیاری) تصویر دانش‌آموز از همین اتصال می‌رود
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
  bool wantsGuest = false;
  DateTime lastChat = DateTime.fromMillisecondsSinceEpoch(0);
  final Set<int> sent = {};
  bool closed = false;
  RTCRtpTransceiver? gAudio;
  RTCRtpTransceiver? gVideo;

  bool get guestCapable => gAudio != null && gVideo != null;

  void send(Map<String, dynamic> m) {
    final d = dc;
    if (d == null || !open) return;
    try {
      d.send(RTCDataChannelMessage(jsonEncode(m)));
    } catch (_) {}
  }
}

class LiveTeacherHub extends ChangeNotifier {
  LiveTeacherHub({required this.groupId, required this.title, required this.cfg, required this.tierId, required this.record}) {
    tier = cfg.tier(tierId);
    mode = liveModeFrom(cfg.chatDefault);
  }

  final int groupId;
  String title;
  LiveConfig cfg;
  int tierId;
  late LiveTier tier;
  final bool record;

  int classId = 0;
  int maxViewers = 10;
  String error = '';
  bool started = false;
  bool ended = false;
  bool recording = false;
  bool micOn = true;
  bool camOn = true;
  late LiveChatMode mode;
  final List<Uint8List> slides = [];
  int page = -1;
  int deckV = 0; // نسخهٔ مجموعه اسلاید؛ با حذف/تعویض اسلاید زیاد می‌شود تا کش بیننده‌ها پاک شود
  final List<LiveChatMsg> chat = [];
  final RTCVideoRenderer localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer guestRenderer = RTCVideoRenderer();
  bool _guestRendererReady = false;
  MediaStream? _local;
  final Map<int, _TPeer> _peers = {};
  Timer? _pollTimer;
  Timer? _rosterTimer;
  bool _pollBusy = false;
  int _pollFails = 0;
  final LiveRecorder _recorder = LiveRecorder();
  final LiveAudioKeeper _audioKeeper = LiveAudioKeeper();
  final DateTime startedAt = DateTime.now();
  String? recordedPath;
  int coinHold = 0; // سکهٔ رزروشدهٔ این لایو
  bool coinCharged = false; // بعد از پایان: کسر شد (true) یا برگشت (false)
  int guestPeerId = 0; // دانش‌آموزی که الان روی تصویر است
  String guestName = '';

  int get viewers => _peers.values.where((p) => p.open).length;
  List<String> get rosterNames => _peers.values.where((p) => p.open).map((p) => p.name).toList();
  List<({int id, String name, bool hand, bool allowed, bool wantsGuest, bool guestOk, bool isGuest})> get peerList => _peers.values
      .where((p) => p.open)
      .map((p) => (id: p.peerId, name: p.name, hand: p.hand, allowed: p.allowed, wantsGuest: p.wantsGuest, guestOk: p.guestCapable, isGuest: p.peerId == guestPeerId))
      .toList();
  int get hands => _peers.values.where((p) => p.hand || p.wantsGuest).length;
  bool get hasVideo => (_local?.getVideoTracks() ?? <MediaStreamTrack>[]).isNotEmpty;

  Future<bool> start() async {
    try {
      final Object video = tier.video
          ? {
              'facingMode': 'user',
              'width': {'ideal': tier.w},
              'height': {'ideal': tier.h},
              'frameRate': {'ideal': tier.fps},
            }
          : false;
      _local = await navigator.mediaDevices.getUserMedia({
        'audio': {'echoCancellation': true, 'noiseSuppression': true, 'autoGainControl': true},
        'video': video,
      });
      await localRenderer.initialize();
      localRenderer.srcObject = _local;
      if (cfg.guestAllowed) {
        await guestRenderer.initialize();
        _guestRendererReady = true;
      }
    } catch (e) {
      error = 'media';
      notifyListeners();
      return false;
    }
    final r = await LiveApi.start(groupId, title, tierId);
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
    coinHold = (r['coin_hold'] as num?)?.toInt() ?? 0;
    if (r['config'] != null) cfg = LiveConfig.fromJson(r['config']);
    final tj = r['tier'];
    if (tj is Map) tier = LiveTier.fromJson(tj);
    if (classId <= 0) {
      error = 'start';
      await _disposeMedia();
      notifyListeners();
      return false;
    }
    started = true;
    _pollTimer = Timer.periodic(const Duration(milliseconds: 1200), (_) => _poll());
    if (record && tier.video) {
      final vt = _local?.getVideoTracks() ?? <MediaStreamTrack>[];
      if (vt.isNotEmpty) {
        // اول صدا را راه می‌اندازیم، بعد ضبط را، تا هر دو هم‌زمان شروع شوند
        await _audioKeeper.start(_local!);
        recording = await _recorder.start(vt.first);
      }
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
        if (++_pollFails >= 16) {
          error = 'net';
          notifyListeners();
        }
        return;
      }
      if (_pollFails > 0 && error == 'net') error = '';
      _pollFails = 0;
      if (r['live'] == false) {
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

  // شناسه‌هایی که همین الان در حال پذیرفتن‌اند؛ پول‌های پشت‌سرهم نباید یک بیننده را دوبار بپذیرند
  final Set<int> _accepting = <int>{};

  Future<void> _accept(Map<String, dynamic> j) async {
    final peerId = (j['peer_id'] as num?)?.toInt() ?? 0;
    final offer = '${j['offer_sdp'] ?? ''}';
    if (peerId <= 0 || offer.isEmpty || _peers.containsKey(peerId)) return;
    if (!_accepting.add(peerId)) return;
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
        } else if (s == RTCPeerConnectionState.RTCPeerConnectionStateFailed || s == RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
          _drop(tp.peerId);
        }
      };
      await pc.setRemoteDescription(RTCSessionDescription(offer, 'offer'));
      // اگر بیننده برای «تصویر دانش‌آموز» دو جایگاه اضافه خواسته باشد (فقط وقتی پنل روشن کرده)
      try {
        final trs = await pc.getTransceivers();
        if (trs.length >= 4) {
          tp.gAudio = trs[2];
          tp.gVideo = trs[3];
          await trs[2].setDirection(TransceiverDirection.SendRecv);
          await trs[3].setDirection(TransceiverDirection.SendRecv);
        }
      } catch (e) {
        debugPrint('LiveTeacherHub guest slots: $e');
        tp.gAudio = null;
        tp.gVideo = null;
      }
      final local = _local;
      if (local != null) {
        for (final t in local.getTracks()) {
          await pc.addTrack(t, local);
        }
      }
      final ans = await pc.createAnswer();
      await pc.setLocalDescription(ans);
      final sdp = await _localSdpAfterGathering(pc, wantRelay: _hasTurn(ice));
      if (sdp.isEmpty || !await LiveApi.answer(peerId, sdp)) {
        _drop(peerId);
        return;
      }
      Timer(const Duration(seconds: 40), () {
        final p = _peers[peerId];
        if (p != null && !p.open) _drop(peerId);
      });
      notifyListeners();
    } catch (e) {
      debugPrint('LiveTeacherHub accept failed: $e');
      _drop(peerId);
    } finally {
      _accepting.remove(peerId);
    }
  }

  Future<void> _tune(RTCPeerConnection pc) async {
    if (!tier.video) return;
    try {
      for (final s in await pc.getSenders()) {
        if (s.track?.kind != 'video') continue;
        final params = s.parameters;
        final enc = params.encodings;
        if (enc == null || enc.isEmpty) continue;
        for (final e in enc) {
          if (tier.kbps > 0) e.maxBitrate = tier.kbps * 1000;
          if (tier.sendFps > 0) e.maxFramerate = tier.sendFps;
          if (tier.scale > 1) e.scaleResolutionDownBy = tier.scale;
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
    if (peerId == guestPeerId) unawaited(endGuest(notifyGuest: false));
    try {
      p.dc?.close();
    } catch (_) {}
    try {
      p.pc.close();
    } catch (_) {}
    unawaited(LiveApi.leave(peerId));
    _scheduleRoster();
    notifyListeners();
  }

  void kick(int peerId) => _drop(peerId);

  void _onOpen(_TPeer p) {
    p.send({'t': 'hello', 'title': title, 'mode': liveModeName(mode), 'page': page, 'n': slides.length, 'v': deckV, 'names': cfg.roster ? rosterNames : <String>[]});
    if (page >= 0) {
      unawaited(_sendSlide(p, page));
      if (page + 1 < slides.length) unawaited(_sendSlide(p, page + 1));
    }
    for (final m in chat.reversed.take(20).toList().reversed) {
      p.send({'t': 'chat', 'from': m.from, 'text': m.text, 'tc': m.teacher ? 1 : 0});
    }
    if (guestPeerId != 0 && p.peerId != guestPeerId) unawaited(_forwardGuestTo(p));
    _scheduleRoster();
    notifyListeners();
  }

  void _broadcast(Map<String, dynamic> m) {
    for (final p in _peers.values) {
      p.send(m);
    }
  }

  void _scheduleRoster() {
    if (!cfg.roster) return;
    _rosterTimer?.cancel();
    _rosterTimer = Timer(const Duration(milliseconds: 800), () => _broadcast({'t': 'roster', 'n': rosterNames}));
  }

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
      case 'guest_req':
        if (cfg.guestAllowed && p.guestCapable) {
          p.wantsGuest = true;
          notifyListeners();
        } else {
          p.send({'t': 'guest_no'});
        }
        break;
      case 'guest_ready':
        if (p.peerId == guestPeerId) unawaited(_guestReady(p));
        break;
      case 'guest_decline':
        if (p.peerId == guestPeerId) {
          guestPeerId = 0;
          guestName = '';
          notifyListeners();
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

  // ---------- تصویر دانش‌آموز (فقط وقتی پنل روشن کرده و استاد تأیید کند) ----------
  /// استاد دانش‌آموز را دعوت/تأیید می‌کند. اگر خودش درخواست داده بود بدون پرسش شروع می‌شود.
  Future<void> startGuest(int peerId) async {
    final p = _peers[peerId];
    if (p == null || !cfg.guestAllowed || !p.guestCapable) return;
    if (guestPeerId != 0) await endGuest();
    guestPeerId = peerId;
    guestName = p.name;
    final asked = p.wantsGuest;
    p.wantsGuest = false;
    p.send({'t': asked ? 'guest_go' : 'guest_invite'});
    notifyListeners();
  }

  Future<void> _guestReady(_TPeer p) async {
    try {
      final vt = p.gVideo?.receiver.track;
      final at = p.gAudio?.receiver.track;
      if (!_guestRendererReady) {
        await guestRenderer.initialize();
        _guestRendererReady = true;
      }
      final s = await createLocalMediaStream('guest_${p.peerId}');
      if (vt != null) await s.addTrack(vt);
      if (at != null) await s.addTrack(at);
      guestRenderer.srcObject = s;
      _guestVideoTrack = vt;
      _guestAudioTrack = at;
      for (final o in _peers.values.where((x) => x.peerId != p.peerId)) {
        unawaited(_forwardGuestTo(o));
      }
      notifyListeners();
    } catch (e) {
      debugPrint('LiveTeacherHub guest ready failed: $e');
      await endGuest();
    }
  }

  MediaStreamTrack? _guestVideoTrack;
  MediaStreamTrack? _guestAudioTrack;

  Future<void> _forwardGuestTo(_TPeer o) async {
    if (!o.guestCapable || guestPeerId == 0 || !o.open) return;
    try {
      if (_guestVideoTrack != null) await o.gVideo!.sender.replaceTrack(_guestVideoTrack);
      if (_guestAudioTrack != null) await o.gAudio!.sender.replaceTrack(_guestAudioTrack);
      o.send({'t': 'guest', 'on': true, 'name': guestName});
    } catch (e) {
      debugPrint('LiveTeacherHub forward guest failed: $e');
    }
  }

  Future<void> endGuest({bool notifyGuest = true}) async {
    final pid = guestPeerId;
    if (pid == 0) return;
    guestPeerId = 0;
    guestName = '';
    final gp = _peers[pid];
    if (notifyGuest) gp?.send({'t': 'guest_stop'});
    for (final o in _peers.values.where((x) => x.peerId != pid)) {
      try {
        if (o.guestCapable) {
          await o.gVideo!.sender.replaceTrack(null);
          await o.gAudio!.sender.replaceTrack(null);
        }
      } catch (_) {}
      o.send({'t': 'guest', 'on': false});
    }
    _guestVideoTrack = null;
    _guestAudioTrack = null;
    try {
      guestRenderer.srcObject = null;
    } catch (_) {}
    notifyListeners();
  }

  // ---------- اسلاید ----------
  /// اسلایدهای تازه را به انتهای مجموعهٔ فعلی اضافه می‌کند (جایگزین نمی‌شود) و به اولین اسلایدِ تازه می‌رود.
  /// خروجی: تعداد اسلایدی که واقعاً اضافه شد (سقف: cfg.slideMax).
  int addSlides(List<Uint8List> list) {
    final room = cfg.slideMax - slides.length;
    if (room <= 0 || list.isEmpty) return 0;
    final add = list.take(room).toList();
    final first = slides.length;
    slides.addAll(add);
    page = first;
    _announcePage();
    notifyListeners();
    return add.length;
  }

  /// همهٔ اسلایدها را با مجموعهٔ تازه عوض می‌کند.
  void setSlides(List<Uint8List> list) {
    slides
      ..clear()
      ..addAll(list.take(cfg.slideMax));
    _resetDeck();
    page = slides.isEmpty ? -1 : 0;
    _announcePage();
    notifyListeners();
  }

  /// فقط اسلاید جاری حذف می‌شود.
  void removeCurrent() {
    if (page < 0 || page >= slides.length) return;
    slides.removeAt(page);
    _resetDeck();
    page = slides.isEmpty ? -1 : page.clamp(0, slides.length - 1);
    _announcePage();
    notifyListeners();
  }

  /// همهٔ اسلایدها حذف می‌شود و کلاس به حالت تصویر/صدا برمی‌گردد.
  void clearSlides() {
    slides.clear();
    _resetDeck();
    page = -1;
    _announcePage();
    notifyListeners();
  }

  void _resetDeck() {
    deckV++;
    for (final p in _peers.values) {
      p.sent.clear();
    }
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
    _broadcast({'t': 'page', 'i': page, 'n': slides.length, 'v': deckV});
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
      p.send({'t': 'sl', 'v': deckV, 'i': i, 'k': k, 'K': total, 'd': b64.substring(k * chunk, end)});
      if (k % 5 == 4) await Future<void>.delayed(const Duration(milliseconds: 12));
    }
  }

  // ---------- دوربین و میکروفن ----------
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

  // ---------- پایان ----------
  Future<void> end() async {
    if (ended && _peers.isEmpty && _local == null) return;
    ended = true;
    _pollTimer?.cancel();
    _rosterTimer?.cancel();
    _broadcast({'t': 'end'});
    // ضبط همان لحظهٔ «پایان» بسته می‌شود، پیش از قطع اتصال‌ها
    if (_recorder.running) {
      recordedPath = await _recorder.stop();
    }
    await _audioKeeper.stop();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    for (final id in _peers.keys.toList()) {
      _drop(id);
    }
    if (classId > 0) {
      try {
        final sr = await LiveApi.stop(classId).timeout(const Duration(seconds: 6));
        final cj = sr?['coin'];
        if (cj is Map) {
          coinHold = (cj['hold'] as num?)?.toInt() ?? coinHold;
          coinCharged = cj['charged'] == true;
        }
      } catch (_) {}
    }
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
    try {
      guestRenderer.srcObject = null;
      if (_guestRendererReady) await guestRenderer.dispose();
    } catch (_) {}
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _rosterTimer?.cancel();
    super.dispose();
  }
}

// ======================================================================
// بیننده: یک اتصال به استاد؛ اسلاید، چت و فهرست کاربران از کانال داده می‌آید
// ======================================================================
enum LiveViewState { connecting, connected, ended, full, failed }

class LiveViewerLink extends ChangeNotifier {
  LiveViewerLink({required this.classId, required this.myName, this.cfg = LiveConfig.fallback});

  final int classId;
  final String myName;
  LiveConfig cfg;

  LiveViewState state = LiveViewState.connecting;
  String message = '';
  String step = 'در حال آماده‌سازی...';
  String title = '';
  LiveChatMode mode = LiveChatMode.closed;
  bool allowed = false;
  bool handUp = false;
  int viewers = 0;
  int page = -1;
  int total = 0;
  bool teacherVideo = false;
  List<String> roster = const [];
  final RTCVideoRenderer remote = RTCVideoRenderer();
  final RTCVideoRenderer guestRenderer = RTCVideoRenderer();
  bool _guestRendererReady = false;
  final Map<int, Uint8List> slides = {};
  final Map<int, List<String?>> _chunks = {};
  final Set<int> _asked = {};
  int _deckV = 0;
  final List<LiveChatMsg> chat = [];
  String denyNote = '';

  // تصویر دانش‌آموز
  bool guestSlots = false; // این اتصال جایگاه تصویر دانش‌آموز دارد
  bool guestShown = false; // تصویر یک هم‌کلاسی نمایش داده می‌شود
  String guestShownName = '';
  String guestPrompt = ''; // '' | invite (استاد دعوت کرده)
  bool guestMe = false; // من روی تصویر هستم
  bool guestRequested = false;
  MediaStream? _myGuestStream;
  RTCVideoRenderer? myPreview;
  RTCRtpTransceiver? _gAudio;
  RTCRtpTransceiver? _gVideo;

  RTCPeerConnection? _pc;
  RTCDataChannel? _dc;
  int _peerId = 0;
  bool _disposed = false;
  bool _rendererReady = false;

  // اتصال دوباره‌ی خودکار: اگر بعد از وصل‌شدن شبکه برای لحظاتی قطع شد، تا ۴ بار خودش دوباره وارد می‌شود
  bool _wasConnected = false;
  int _autoTries = 0;
  Timer? _retryTimer;
  Timer? _dropTimer;

  bool get canChat => mode == LiveChatMode.open || (mode == LiveChatMode.approval && allowed);
  bool get canRequestGuest => cfg.guestAllowed && guestSlots && !guestMe && !guestRequested;
  Uint8List? get currentSlide => page >= 0 ? slides[page] : null;

  void _set(LiveViewState s, [String msg = '']) {
    if (s == LiveViewState.failed && _wasConnected && !_disposed && state != LiveViewState.ended && _autoTries < 4) {
      _autoTries++;
      state = LiveViewState.connecting;
      message = '';
      step = 'اتصال قطع شد؛ در حال اتصال دوباره ($_autoTries/4)...';
      notifyListeners();
      _retryTimer?.cancel();
      _retryTimer = Timer(Duration(milliseconds: 1200 * _autoTries), () {
        if (!_disposed && state == LiveViewState.connecting) unawaited(join());
      });
      return;
    }
    state = s;
    message = msg;
    if (!_disposed) notifyListeners();
  }

  void _step(String s) {
    step = s;
    if (!_disposed) notifyListeners();
  }

  Future<void> join() async {
    _set(LiveViewState.connecting);
    await _closePc();
    try {
      _step('۱/۴ آماده‌سازی...');
      if (!_rendererReady) {
        await remote.initialize();
        _rendererReady = true;
      }
      cfg = await LiveApi.config();
      final ice = await LiveApi.iceServers();
      final pc = await createPeerConnection(_pcConfig(ice));
      _pc = pc;
      await pc.addTransceiver(kind: RTCRtpMediaType.RTCRtpMediaTypeAudio, init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly));
      await pc.addTransceiver(kind: RTCRtpMediaType.RTCRtpMediaTypeVideo, init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly));
      guestSlots = false;
      if (cfg.guestAllowed) {
        try {
          _gAudio = await pc.addTransceiver(kind: RTCRtpMediaType.RTCRtpMediaTypeAudio, init: RTCRtpTransceiverInit(direction: TransceiverDirection.SendRecv));
          _gVideo = await pc.addTransceiver(kind: RTCRtpMediaType.RTCRtpMediaTypeVideo, init: RTCRtpTransceiverInit(direction: TransceiverDirection.SendRecv));
          guestSlots = true;
        } catch (e) {
          debugPrint('LiveViewerLink guest slots: $e');
          _gAudio = null;
          _gVideo = null;
        }
      }
      final dc = await pc.createDataChannel('live', RTCDataChannelInit()..ordered = true);
      _dc = dc;
      dc.onMessage = _onMsg;
      dc.onDataChannelState = (s) {
        if (s == RTCDataChannelState.RTCDataChannelOpen) {
          _send({'t': 'hi', 'name': myName});
          if (state != LiveViewState.ended) {
            _wasConnected = true;
            _autoTries = 0;
            _dropTimer?.cancel();
            _set(LiveViewState.connected);
          }
        } else if (s == RTCDataChannelState.RTCDataChannelClosed && state == LiveViewState.connected) {
          _set(LiveViewState.failed, 'اتصال قطع شد');
        }
      };
      pc.onTrack = (e) {
        if (e.streams.isNotEmpty && e.track.kind != null) {
          // فقط جریان استاد (دو جایگاه اول)؛ جایگاه‌های تصویر دانش‌آموز جداگانه نمایش داده می‌شود
          if (_isGuestTrack(e)) return;
          remote.srcObject = e.streams.first;
          if (e.track.kind == 'video') teacherVideo = true;
          if (!_disposed) notifyListeners();
        }
      };
      pc.onConnectionState = (s) {
        if (s == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
          _dropTimer?.cancel();
        } else if (s == RTCPeerConnectionState.RTCPeerConnectionStateDisconnected && state == LiveViewState.connected) {
          // قطعی کوتاه شبکه: ۶ ثانیه فرصت می‌دهیم؛ اگر برنگشت، اتصال دوباره‌ی خودکار شروع شود (به‌جای ۳۰ ثانیه انتظار برای failed)
          _dropTimer?.cancel();
          _dropTimer = Timer(const Duration(seconds: 6), () {
            if (!_disposed && state == LiveViewState.connected) _set(LiveViewState.failed, 'اتصال قطع شد');
          });
        }
        if (s == RTCPeerConnectionState.RTCPeerConnectionStateFailed && state != LiveViewState.ended) {
          _set(LiveViewState.failed, 'اتصال برقرار نشد (شبکه‌ها نتوانستند به هم برسند)');
        }
      };
      _step('۲/۴ آماده‌سازی مسیر اتصال...');
      final offer = await pc.createOffer({'offerToReceiveAudio': true, 'offerToReceiveVideo': true});
      await pc.setLocalDescription(offer);
      final sdp = await _localSdpAfterGathering(pc, wantRelay: _hasTurn(ice));
      _step('۳/۴ ارسال درخواست ورود...');
      final r = await LiveApi.join(classId, sdp);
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
      var offlineSince = DateTime.now();
      var teacherSeen = r['teacher_online'] == true;
      _step(teacherSeen ? '۴/۴ منتظر پاسخ استاد...' : 'استاد هنوز آماده نیست؛ منتظر بمانید...');
      for (var i = 0; i < 85 && !_disposed; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 700));
        final a = await LiveApi.getAnswer(_peerId);
        if (a == null) continue;
        if (a['gone'] == true || a['ended'] == true) {
          _set(LiveViewState.ended, 'کلاس تمام شده است');
          return;
        }
        if (a['teacher_online'] == true) {
          teacherSeen = true;
          offlineSince = DateTime.now();
        } else if (DateTime.now().difference(offlineSince) > const Duration(seconds: 20)) {
          _set(LiveViewState.failed, 'گوشی استاد الان به کلاس وصل نیست (شاید برنامه را بسته یا اینترنتش قطع است)');
          return;
        }
        final ans = '${a['answer_sdp'] ?? ''}';
        if (ans.isNotEmpty) {
          _step('در حال برقراری اتصال مستقیم به استاد...');
          await pc.setRemoteDescription(RTCSessionDescription(ans, 'answer'));
          for (var k = 0; k < 30 && !_disposed; k++) {
            if (state == LiveViewState.connected) return;
            await Future<void>.delayed(const Duration(seconds: 1));
          }
          if (state != LiveViewState.connected && state != LiveViewState.ended) {
            _set(LiveViewState.failed, 'اتصال مستقیم برقرار نشد؛ دوباره تلاش کنید');
          }
          return;
        }
      }
      _set(LiveViewState.failed, 'استاد پاسخ نداد؛ دوباره تلاش کنید');
    } catch (e) {
      debugPrint('LiveViewerLink join failed: $e');
      _set(LiveViewState.failed, 'خطا در اتصال');
    }
  }

  bool _isGuestTrack(RTCTrackEvent e) {
    final t = e.track.id;
    return t != null && (t == _gAudio?.receiver.track?.id || t == _gVideo?.receiver.track?.id);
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
        _syncDeck(j);
        final names = j['names'];
        if (names is List) roster = names.map((e) => '$e').toList();
        _wantSlide(page);
        break;
      case 'roster':
        final n = j['n'];
        if (n is List) roster = n.map((e) => '$e').toList();
        break;
      case 'page':
        page = (j['i'] as num?)?.toInt() ?? -1;
        total = (j['n'] as num?)?.toInt() ?? 0;
        _syncDeck(j);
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
        denyNote = r == 'closed' ? 'چت الان بسته است' : (r == 'wait' ? 'برای نوشتن باید استاد اجازه بدهد' : 'کمی صبر کنید');
        break;
      case 'chat':
        chat.add(LiveChatMsg('${j['from'] ?? ''}', '${j['text'] ?? ''}', teacher: j['tc'] == 1));
        if (chat.length > 200) chat.removeAt(0);
        break;
      case 'end':
        _set(LiveViewState.ended, 'کلاس تمام شد');
        return;
      case 'guest':
        unawaited(_showGuest(j['on'] == true, '${j['name'] ?? ''}'));
        return;
      case 'guest_invite':
        guestPrompt = 'invite';
        break;
      case 'guest_go':
        unawaited(startMyGuest());
        return;
      case 'guest_stop':
        unawaited(stopMyGuest(tellTeacher: false));
        return;
      case 'guest_no':
        guestRequested = false;
        denyNote = 'نمایش تصویر الان ممکن نیست';
        break;
    }
    if (!_disposed) notifyListeners();
  }

  // ---------- تصویر هم‌کلاسی (که استاد تأیید کرده) ----------
  Future<void> _showGuest(bool on, String name) async {
    try {
      if (!on) {
        guestShown = false;
        guestShownName = '';
        guestRenderer.srcObject = null;
      } else if (guestSlots) {
        if (!_guestRendererReady) {
          await guestRenderer.initialize();
          _guestRendererReady = true;
        }
        final s = await createLocalMediaStream('guest_view');
        final vt = _gVideo?.receiver.track;
        final at = _gAudio?.receiver.track;
        if (vt != null) await s.addTrack(vt);
        if (at != null) await s.addTrack(at);
        guestRenderer.srcObject = s;
        guestShown = true;
        guestShownName = name;
      }
    } catch (e) {
      debugPrint('LiveViewerLink show guest failed: $e');
    }
    if (!_disposed) notifyListeners();
  }

  // ---------- تصویر خودم (بعد از تأیید استاد) ----------
  void requestGuest() {
    if (!canRequestGuest) return;
    guestRequested = true;
    _send({'t': 'guest_req'});
    notifyListeners();
  }

  void declineGuest() {
    guestPrompt = '';
    _send({'t': 'guest_decline'});
    notifyListeners();
  }

  Future<void> startMyGuest() async {
    guestPrompt = '';
    if (!guestSlots || _gAudio == null || _gVideo == null) {
      _send({'t': 'guest_decline'});
      return;
    }
    try {
      final s = await navigator.mediaDevices.getUserMedia({
        'audio': {'echoCancellation': true, 'noiseSuppression': true},
        'video': {'facingMode': 'user', 'width': {'ideal': 320}, 'height': {'ideal': 240}, 'frameRate': {'ideal': 15}},
      });
      _myGuestStream = s;
      final at = s.getAudioTracks();
      final vt = s.getVideoTracks();
      if (at.isNotEmpty) await _gAudio!.sender.replaceTrack(at.first);
      if (vt.isNotEmpty) await _gVideo!.sender.replaceTrack(vt.first);
      myPreview = RTCVideoRenderer();
      await myPreview!.initialize();
      myPreview!.srcObject = s;
      guestMe = true;
      guestRequested = false;
      _send({'t': 'guest_ready'});
    } catch (e) {
      debugPrint('LiveViewerLink start guest failed: $e');
      _send({'t': 'guest_decline'});
      denyNote = 'دسترسی به دوربین یا میکروفن داده نشد';
    }
    if (!_disposed) notifyListeners();
  }

  Future<void> stopMyGuest({bool tellTeacher = true}) async {
    if (tellTeacher) _send({'t': 'guest_decline'});
    try {
      await _gAudio?.sender.replaceTrack(null);
      await _gVideo?.sender.replaceTrack(null);
    } catch (_) {}
    try {
      for (final t in _myGuestStream?.getTracks() ?? <MediaStreamTrack>[]) {
        await t.stop();
      }
      await _myGuestStream?.dispose();
    } catch (_) {}
    _myGuestStream = null;
    try {
      myPreview?.srcObject = null;
      await myPreview?.dispose();
    } catch (_) {}
    myPreview = null;
    guestMe = false;
    guestRequested = false;
    if (!_disposed) notifyListeners();
  }

  /// اگر استاد اسلاید را حذف/عوض کرده باشد، اسلایدهای ذخیره‌شدهٔ قدیمی پاک می‌شوند.
  void _syncDeck(Map<String, dynamic> j) {
    final v = (j['v'] as num?)?.toInt() ?? 0;
    if (v == _deckV) return;
    _deckV = v;
    slides.clear();
    _chunks.clear();
    _asked.clear();
  }

  void _wantSlide(int i) {
    if (i < 0 || slides.containsKey(i) || _asked.contains(i)) return;
    _asked.add(i);
    Timer(const Duration(seconds: 2), () {
      if (!_disposed && !slides.containsKey(i)) _send({'t': 'need', 'i': i});
    });
  }

  void _onChunk(Map<String, dynamic> j) {
    final i = (j['i'] as num?)?.toInt() ?? -1;
    final k = (j['k'] as num?)?.toInt() ?? -1;
    final n = (j['K'] as num?)?.toInt() ?? 0;
    if (((j['v'] as num?)?.toInt() ?? 0) != _deckV) return;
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
      denyNote = mode == LiveChatMode.closed ? 'چت الان بسته است' : 'برای نوشتن باید استاد اجازه بدهد';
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
    _gAudio = null;
    _gVideo = null;
    if (_peerId > 0) {
      unawaited(LiveApi.leave(_peerId));
      _peerId = 0;
    }
  }

  Future<void> leave() async {
    _disposed = true;
    _retryTimer?.cancel();
    _dropTimer?.cancel();
    await stopMyGuest(tellTeacher: false);
    await _closePc();
    try {
      remote.srcObject = null;
      await remote.dispose();
    } catch (_) {}
    try {
      guestRenderer.srcObject = null;
      if (_guestRendererReady) await guestRenderer.dispose();
    } catch (_) {}
  }
}
