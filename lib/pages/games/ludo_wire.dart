import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../services/offline_mesh_service.dart';
import 'game_play_page.dart' show NearbyGameLink;

/// لایهٔ حمل پیام برای «منچ جمعی». صفحهٔ بازی فقط با همین رابط حرف می‌زند؛
/// پشتش یا شبکهٔ گوشی‌های نزدیک (Nearby) است یا اینترنت (میزبان در مرکز + WebRTC).
abstract class LudoWire {
  String get myUid;
  String get myName;
  bool get running;
  String get lastError;
  int get peerCount;
  Stream<Map<String, dynamic>> get events;

  void addListener(VoidCallback l);
  void removeListener(VoidCallback l);
  void attach();
  void detach();
  void send(Map<String, dynamic> m);
  void retryUntil(Map<String, dynamic> m, bool Function() keep, {int ms = 600, int times = 12});
  bool isReachable(String uid);
  String freshRoomCode();
  Future<bool> start();
  Future<void> stop();
}

/// حالت قدیمی: گوشی‌های نزدیک بدون اینترنت.
class NearbyWire implements LudoWire {
  NearbyWire();
  OfflineMeshService get _m => OfflineMeshService.instance;

  @override
  String get myUid => _m.myUid;
  @override
  String get myName => _m.myName;
  @override
  bool get running => _m.running;
  @override
  String get lastError => _m.lastError;
  @override
  int get peerCount => _m.peers.length;
  @override
  Stream<Map<String, dynamic>> get events => NearbyGameLink.instance.events.stream;

  @override
  void addListener(VoidCallback l) => _m.addListener(l);
  @override
  void removeListener(VoidCallback l) => _m.removeListener(l);
  @override
  void attach() => NearbyGameLink.instance.attach();
  @override
  void detach() => NearbyGameLink.instance.detach();
  @override
  void send(Map<String, dynamic> m) => NearbyGameLink.instance.send(m);
  @override
  void retryUntil(Map<String, dynamic> m, bool Function() keep, {int ms = 600, int times = 12}) => NearbyGameLink.instance.retryUntil(m, keep, ms: ms, times: times);
  @override
  bool isReachable(String uid) => _m.isReachable(uid);
  @override
  String freshRoomCode() => _m.freshRoomCode();
  @override
  Future<bool> start() => _m.start();
  @override
  Future<void> stop() => _m.stop();
}
