import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../config/api_config.dart';
import '../services/badge_service.dart';
import 'live_config.dart';

/// کلاس آنلاین زنده — فقط پیام‌های کوچک اتصال از Worker رد می‌شود (/api/live/*).
/// این فایل با تماس صوتی/تصویری و گروه‌ها هیچ اشتراکی ندارد و خودش درخواست نمی‌زند مگر صفحهٔ کلاس باز باشد.
class LiveClassInfo {
  const LiveClassInfo({
    required this.id,
    required this.groupId,
    required this.title,
    required this.groupName,
    required this.teacherUid,
    required this.teacherName,
    required this.isTeacher,
  });

  final int id;
  final int groupId;
  final String title;
  final String groupName;
  final String teacherUid;
  final String teacherName;
  final bool isTeacher;

  static LiveClassInfo? fromJson(Object? j, {int groupId = 0, String groupName = '', bool isTeacher = false}) {
    if (j is! Map) return null;
    final id = (j['id'] as num?)?.toInt() ?? 0;
    if (id <= 0) return null;
    return LiveClassInfo(
      id: id,
      groupId: (j['group_id'] as num?)?.toInt() ?? groupId,
      title: '${j['title'] ?? ''}',
      groupName: '${j['group_name'] ?? groupName}',
      teacherUid: '${j['teacher_uid'] ?? ''}',
      teacherName: '${j['teacher_name'] ?? ''}',
      isTeacher: j['is_teacher'] == true || isTeacher,
    );
  }
}

class LiveApi {
  LiveApi._();

  static const String _base = ApiConfig.panelBaseUrl;
  static LiveConfig? _cfg;
  static DateTime _cfgAt = DateTime.fromMillisecondsSinceEpoch(0);
  static List<Map<String, dynamic>>? _ice;
  static DateTime _iceAt = DateTime.fromMillisecondsSinceEpoch(0);

  static Future<Map<String, dynamic>?> _call(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
    Duration timeout = const Duration(seconds: 10),
  }) async {
    final uid = await BadgeService.userUid();
    final q = <String, String>{};
    if (method == 'GET') q['user_uid'] = uid;
    if (query != null) q.addAll(query);
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final uri = Uri.parse('$_base$path').replace(queryParameters: q.isEmpty ? null : q);
      final req = await client.openUrl(method, uri).timeout(timeout);
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      req.headers.set('X-Cyrus-Token', await BadgeService.deviceToken());
      if (body != null) {
        final b = <String, dynamic>{'user_uid': uid};
        b.addAll(body);
        req.headers.set(HttpHeaders.contentTypeHeader, 'application/json; charset=utf-8');
        req.add(utf8.encode(jsonEncode(b)));
      }
      final res = await req.close().timeout(timeout);
      final text = await res.transform(utf8.decoder).join().timeout(timeout);
      final decoded = jsonDecode(text);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (e) {
      debugPrint('LiveApi $path: ${e.runtimeType}');
      return null;
    } finally {
      client.close(force: true);
    }
  }

  static List<Map<String, dynamic>> _parseIce(Object? v) {
    final out = <Map<String, dynamic>>[];
    if (v is List) {
      for (final e in v) {
        if (e is Map) out.add(Map<String, dynamic>.from(e));
      }
    }
    return out;
  }

  static void rememberIce(Object? v) {
    final l = _parseIce(v);
    if (l.isNotEmpty) {
      _ice = l;
      _iceAt = DateTime.now();
    }
  }

  static Future<List<Map<String, dynamic>>> iceServers() async {
    if (_ice != null && DateTime.now().difference(_iceAt) < const Duration(minutes: 15)) return _ice!;
    final j = await _call('GET', '/api/live/ice');
    rememberIce(j?['ice_servers']);
    return _ice ??
        const [
          {'urls': 'stun:stun.cloudflare.com:3478'},
          {'urls': 'stun:stun.l.google.com:19302'},
        ];
  }

  /// تنظیمات از پنل (کیفیت‌ها، سقف، کلیدها). با groupId، کلید «روشن بودن» برای همان گروه حساب می‌شود
  /// (حالت «فقط کلاس‌های انتخابی» در پنل). بدون groupId تا ۵ دقیقه نگه داشته می‌شود.
  static Future<LiveConfig> config({bool fresh = false, int groupId = 0}) async {
    if (groupId <= 0 && !fresh && _cfg != null && DateTime.now().difference(_cfgAt) < const Duration(minutes: 5)) return _cfg!;
    final j = await _call('GET', '/api/live/config', query: groupId > 0 ? {'group_id': '$groupId'} : null);
    if (j != null && j['success'] == true) {
      final c = LiveConfig.fromJson(j['config']);
      if (groupId <= 0) {
        _cfg = c;
        _cfgAt = DateTime.now();
      }
      return c;
    }
    return _cfg ?? LiveConfig.fallback;
  }

  /// شروع کلاس (استاد). خروجی: class_id و ... یا error/message.
  static Future<Map<String, dynamic>?> start(int groupId, String title, int tier) async {
    final j = await _call('POST', '/api/live/start', body: {'group_id': groupId, 'title': title, 'tier': tier}, timeout: const Duration(seconds: 15));
    if (j != null && j['success'] == true) rememberIce(j['ice_servers']);
    return j;
  }

  /// پایان کلاس. خروجی شامل coin: {hold, charged} است (سکهٔ رزروشده کسر شد یا برگشت).
  static Future<Map<String, dynamic>?> stop(int classId) => _call('POST', '/api/live/stop', body: {'class_id': classId});

  static Future<List<LiveClassInfo>> mine() async {
    final j = await _call('GET', '/api/live/mine');
    final out = <LiveClassInfo>[];
    final l = j?['classes'];
    if (l is List) {
      for (final e in l) {
        final c = LiveClassInfo.fromJson(e);
        if (c != null) out.add(c);
      }
    }
    return out;
  }

  static Future<LiveClassInfo?> active(int groupId) async {
    final j = await _call('GET', '/api/live/active', query: {'group_id': '$groupId'});
    if (j == null || j['live'] != true) return null;
    final c = j['class'];
    return LiveClassInfo.fromJson(c, groupId: groupId, isTeacher: j['is_teacher'] == true);
  }

  static Future<Map<String, dynamic>?> join(int classId, String offerSdp) {
    return _call('POST', '/api/live/join', body: {'class_id': classId, 'offer_sdp': offerSdp}, timeout: const Duration(seconds: 12));
  }

  static Future<Map<String, dynamic>?> pollTeacher(int classId) {
    return _call('GET', '/api/live/poll', query: {'class_id': '$classId'});
  }

  static Future<bool> answer(int peerId, String sdp) async {
    final j = await _call('POST', '/api/live/answer', body: {'peer_id': peerId, 'answer_sdp': sdp});
    return j != null && j['success'] == true;
  }

  static Future<Map<String, dynamic>?> getAnswer(int peerId) {
    return _call('GET', '/api/live/answer', query: {'peer_id': '$peerId'}, timeout: const Duration(seconds: 8));
  }

  static Future<void> leave(int peerId) => _call('POST', '/api/live/leave', body: {'peer_id': peerId}).then((_) {});
}
