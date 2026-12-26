import 'dart:async';
import 'dart:math';

import '../pages/games/game_play_page.dart' show NearbyGameLink;
import '../services/offline_mesh_service.dart';
import 'gg_prefs.dart';

/// اتصال ۲ تا ۴ گوشی با شبکه‌ی Nearby (همان شبکه‌ی چت آفلاین و بازی حکم).
/// میزبان تنها مرجع بازی است. پیام‌ها: {g:'gg', gm:'hockey'|'golf'|'billiards', room:کد چهار رقمی, t:نوع, to:گیرنده(اختیاری)}؛
/// فرستنده را سرویس در 'u' می‌گذارد.
class GgNet {
  GgNet({required this.isHost, required this.room, required this.game});

  final bool isHost;
  final String room;
  final String game;

  static const int maxPlayers = 4;

  /// سکوت بیشتر از این مدت = «ارتباط ضعیف» (فقط هشدار)
  static const int _weakMs = 6000;

  /// بعد از شروع مسابقه، بازیکن فقط وقتی «رفته» حساب می‌شود که این‌قدر هیچ پیامی نفرستاده باشد.
  /// قبلاً ۸ ثانیه بود و هر قطعی کوتاه Nearby (ارتقای پهنای باند، اتصال دوباره) مهمان را برای همیشه از بازی بیرون می‌کرد.
  static const int _goneMs = 120000;

  final OfflineMeshService _mesh = OfflineMeshService.instance;
  StreamSubscription<Map<String, dynamic>>? _sub;
  Timer? _tick;
  Timer? _joinTick;

  int mySeat = 0;
  final List<Map<String, String>?> seats = List<Map<String, String>?>.filled(maxPlayers, null);
  final Map<String, int> _last = <String, int>{};
  String hostUid = '';
  bool started = false;
  bool joined = false;
  int _lastHost = 0;
  final Set<int> _weakSeats = <int>{};
  final Set<int> _goneSeats = <int>{};
  bool _hostWeak = false;
  bool _hostGone = false;
  final Set<String> _dropped = <String>{};
  Timer? _denyT;
  Map<String, dynamic> startCfg = <String, dynamic>{};

  void Function()? onLobby;
  void Function(Map<String, dynamic> cfg)? onStart;
  void Function(int seat, Map<String, dynamic> m)? onGame;
  void Function(int seat, bool connected)? onConn;

  /// ضعیف یا بازگشتن ارتباط (موقت): seat=0 یعنی میزبان. فقط وضعیت را نشان می‌دهد و کسی را از بازی بیرون نمی‌کند.
  void Function(int seat, bool ok)? onLink;
  void Function(String reason)? onClosed;
  void Function(String err)? onError;

  String get myUid => _mesh.myUid;
  int _now() => DateTime.now().millisecondsSinceEpoch;
  static String newCode() => OfflineMeshService.instance.freshRoomCode();

  Map<String, String> get _me => <String, String>{'uid': myUid, 'name': GgPrefs.instance.name, 'col': '${GgPrefs.instance.hkMallet}'};

  void open() {
    NearbyGameLink.instance.attach();
    _sub = NearbyGameLink.instance.events.stream.listen(_onMsg);
    _tick = Timer.periodic(const Duration(milliseconds: 1500), (_) => _every());
    if (isHost) {
      seats[0] = _me;
      mySeat = 0;
      hostUid = myUid;
      joined = true;
    } else {
      _sendJoin();
      // تا زمانی که میزبان خوش‌آمد نگفته، هر ۰٫۶ ثانیه دوباره می‌فرستیم (قبلاً ۱٫۵ ثانیه)
      _joinTick = Timer.periodic(const Duration(milliseconds: 600), (t) {
        if (joined) {
          t.cancel();
        } else {
          _sendJoin();
        }
      });
    }
  }

  void close({bool notify = true}) {
    if (notify) {
      if (isHost) {
        // یک بار کافی نیست (ممکن است گم شود)؛ چند بار با فاصله تکرار می‌شود
        _send(<String, dynamic>{'t': 'closed'});
        for (var i = 1; i <= 4; i++) {
          Future<void>.delayed(Duration(milliseconds: 400 * i), () => _send(<String, dynamic>{'t': 'closed'}));
        }
      } else if (joined) {
        _send(<String, dynamic>{'t': 'leave'});
      }
    }
    _tick?.cancel();
    _joinTick?.cancel();
    _denyT?.cancel();
    _sub?.cancel();
    NearbyGameLink.instance.detach();
  }

  void _send(Map<String, dynamic> m, {String? exceptUid}) {
    // بعد از شروع مسابقه، پیام‌های میزبان (وضعیت بازی و ضربان) جداگانه فقط برای بازیکنان فرستاده می‌شود،
    // نه برای همهٔ گوشی‌های اطراف؛ بدون سیل و رله‌ی بی‌جا. اگر بازیکنی مستقیم وصل نباشد، خود شبکه رله می‌کند.
    final t = m['t'];
    if (isHost && started && m['to'] == null && (t == 'ping' || t == 'rel')) {
      for (var i = 1; i < maxPlayers; i++) {
        final s = seats[i];
        if (s == null || (exceptUid != null && s['uid'] == exceptUid)) continue;
        NearbyGameLink.instance.send(<String, dynamic>{'g': 'gg', 'gm': game, 'room': room, ...m, 'to': s['uid']});
      }
      return;
    }
    final mm = <String, dynamic>{'g': 'gg', 'gm': game, 'room': room, ...m};
    // مهمانِ قفل‌شده همه‌چیز را فقط برای میزبان خودش می‌فرستد
    if (!isHost && hostUid.isNotEmpty && m['t'] != 'join' && !m.containsKey('to')) mm['to'] = hostUid;
    NearbyGameLink.instance.send(mm);
  }

  void _sendJoin() => _send(<String, dynamic>{'t': 'join', ..._me});

  int _seatOf(String uid) => seats.indexWhere((s) => s != null && s['uid'] == uid);

  int get humanCount => seats.where((s) => s != null).length;

  // ---------------------------------------------------------------- میزبان
  void _shareLobby() {
    _send(<String, dynamic>{'t': 'lobby', 'seats': seats});
    onLobby?.call();
  }

  /// شروع مسابقه؛ cfg (شامل فهرست بازیکنان و ربات‌ها) برای همه فرستاده می‌شود.
  void hostStart(Map<String, dynamic> cfg) {
    if (!isHost || started) return;
    started = true;
    startCfg = cfg;
    _send(<String, dynamic>{'t': 'start', 'cfg': cfg});
  }

  /// ارسال پیام بازی از میزبان به همه
  void hostSend(Map<String, dynamic> m) => _send(<String, dynamic>{'t': 'rel', 'seat': 0, 'm': m});

  /// ارسال پیام بازی از مهمان به میزبان؛ relay=true یعنی میزبان برای بقیه هم بفرستد.
  void clientSend(Map<String, dynamic> m, {bool relay = false}) {
    if (isHost) {
      if (relay) hostSend(m);
    } else {
      _send(<String, dynamic>{'t': 'gm', 'to': hostUid, 'rl': relay ? 1 : 0, 'm': m});
    }
  }

  /// بعد از بازگشت برنامه از پس‌زمینه: ضربان/پیوستن را بی‌درنگ می‌فرستد و زمان آخرین پیام‌ها را تازه می‌کند.
  void kick() {
    final t = _now();
    _last.updateAll((k, v) => t);
    if (_lastHost != 0) _lastHost = t;
    if (isHost) {
      _send(<String, dynamic>{'t': 'ping'});
    } else if (joined) {
      _send(<String, dynamic>{'t': 'hb', 'to': hostUid.isEmpty ? null : hostUid});
    } else {
      _sendJoin();
    }
  }

  void _every() {
    final t = _now();
    if (isHost) {
      _send(<String, dynamic>{'t': 'ping'});
      for (var i = 1; i < maxPlayers; i++) {
        final s = seats[i];
        if (s == null) continue;
        final silent = t - (_last[s['uid']] ?? t);
        if (started) {
          if (silent > _goneMs) {
            // فقط یک‌بار «رفت» اعلام می‌شود (قبلاً هر ۱٫۵ ثانیه تکرار می‌شد)
            if (_goneSeats.add(i)) {
              _weakSeats.remove(i);
              onConn?.call(i, false);
            }
          } else if (silent > _weakMs && !_goneSeats.contains(i)) {
            if (_weakSeats.add(i)) onLink?.call(i, false);
          }
        } else if (silent > 8000) {
          seats[i] = null;
          _shareLobby();
        }
      }
      if (!started) _shareLobby();
    } else if (!joined) {
      _sendJoin();
    } else if (joined) {
      _send(<String, dynamic>{'t': 'hb', 'st': started ? 1 : 0, 'to': hostUid.isEmpty ? null : hostUid});
      if (_lastHost != 0 && t - _lastHost > _weakMs + 1000) {
        if (!_hostWeak) {
          _hostWeak = true;
          onLink?.call(0, false);
        }
        onError?.call('ارتباط با میزبان قطع شد؛ در حال اتصال دوباره…');
        _sendJoin();
        // اگر میزبان بدون خبر ناپدید شد (برنامه بسته/گوشی خاموش)، مهمان تا ابد منتظر نمی‌ماند
        if (!_hostGone && t - _lastHost > _goneMs) {
          _hostGone = true;
          onClosed?.call('ارتباط با میزبان قطع شد.');
        }
      }
    }
  }

  /// هر پیامی از یک بازیکن رسید یعنی زنده است؛ هشدار ضعف ارتباط برداشته می‌شود.
  void _alive(int i) {
    if (i <= 0 || !started) return;
    if (_weakSeats.remove(i)) onLink?.call(i, true);
    if (_goneSeats.remove(i)) onConn?.call(i, true);
  }

  // ---------------------------------------------------------------- دریافت
  void _onMsg(Map<String, dynamic> m) {
    if (m['g'] != 'gg' || '${m['gm']}' != game || '${m['room']}' != room) return;
    final from = '${m['u']}';
    if (from == myUid) return;
    final to = m['to'];
    if (to != null && '$to' != myUid) return;
    try {
      isHost ? _host(m, from) : _client(m, from);
    } catch (_) {}
  }

  void _host(Map<String, dynamic> m, String from) {
    _last[from] = _now();
    final i = _seatOf(from);
    _alive(i);
    switch (m['t']) {
      case 'join':
        var s = i;
        final nm = '${m['name'] ?? 'بازیکن'}';
        final name = nm.length > 14 ? nm.substring(0, 14) : nm;
        final col = '${m['col'] ?? '0'}';
        if (s < 0) {
          if (started) {
            _send(<String, dynamic>{'t': 'busy', 'to': from});
            return;
          }
          s = seats.indexWhere((e) => e == null, 1);
          if (s < 0) {
            _send(<String, dynamic>{'t': 'full', 'to': from});
            return;
          }
        }
        seats[s] = <String, String>{'uid': from, 'name': name, 'col': col};
        _last[from] = _now();
        _send(<String, dynamic>{'t': 'welcome', 'to': from, 'seat': s});
        if (started) {
          _send(<String, dynamic>{'t': 'start', 'to': from, 'cfg': startCfg});
        } else {
          _shareLobby();
        }
        break;
      case 'hb':
        // پیام «شروع» به مهمان نرسیده بود: دوباره برای خودش می‌فرستیم
        if (started && i > 0 && m['st'] == 0) _send(<String, dynamic>{'t': 'start', 'to': from, 'cfg': startCfg});
        break;
      case 'gm':
        if (i > 0) {
          final mv = Map<String, dynamic>.from(m['m'] as Map);
          onGame?.call(i, mv);
          // برای بقیه می‌فرستیم، نه دوباره برای خود فرستنده (قبلاً هر پیام به فرستنده برمی‌گشت و ترافیک دو برابر می‌شد)
          if ('${m['rl']}' == '1') _send(<String, dynamic>{'t': 'rel', 'seat': i, 'm': mv}, exceptUid: from);
        }
        break;
      case 'leave':
        if (i > 0) {
          if (started) {
            // ثبت می‌شود تا اگر برگشت، «بازگشت» او هم اعلام شود
            _weakSeats.remove(i);
            if (_goneSeats.add(i)) onConn?.call(i, false);
          } else {
            seats[i] = null;
            _shareLobby();
          }
        }
        break;
    }
  }

  void _client(Map<String, dynamic> m, String from) {
    final t0 = m['t'];
    if (hostUid.isNotEmpty && from != hostUid) {
      // میزبان دیگری با همین کد ما را نشانده؛ آزادش می‌کنیم
      if ((t0 == 'welcome' || t0 == 'lobby') && _dropped.add(from)) {
        _send(<String, dynamic>{'t': 'leave', 'to': from});
      }
      return;
    }
    if (hostUid.isEmpty) {
      if (t0 == 'welcome') {
        hostUid = from;
        _denyT?.cancel();
      } else if (t0 == 'lobby') {
        // فقط لابی‌ای که ما در آن نشسته‌ایم، اتاق ماست
        final l0 = m['seats'];
        var mine = false;
        if (l0 is List) {
          for (final e in l0) {
            if (e is Map && '${e['uid']}' == myUid) mine = true;
          }
        }
        if (!mine) return;
        hostUid = from;
        _denyT?.cancel();
      } else if (t0 == 'full' || t0 == 'busy') {
        // شاید اتاق دیگری با همین کد باشد؛ چند ثانیه صبر می‌کنیم
        _denyT ??= Timer(const Duration(milliseconds: 3500), () {
          if (hostUid.isEmpty) onClosed?.call(t0 == 'full' ? 'اتاق پر است.' : 'مسابقه در این اتاق شروع شده است.');
        });
        return;
      } else {
        return;
      }
    }
    _lastHost = _now();
    if (_hostWeak) {
      _hostWeak = false;
      onLink?.call(0, true);
      onError?.call('');
    }
    switch (m['t']) {
      case 'welcome':
        hostUid = from;
        joined = true;
        mySeat = (m['seat'] as num).toInt();
        onLobby?.call();
        break;
      case 'lobby':
        hostUid = from;
        final l = m['seats'] as List;
        for (var i = 0; i < maxPlayers; i++) {
          final e = l[i];
          seats[i] = e == null ? null : Map<String, String>.from((e as Map).map((k, v) => MapEntry('$k', '$v')));
        }
        final me = _seatOf(myUid);
        if (me >= 0) mySeat = me;
        onLobby?.call();
        break;
      case 'start':
        if (!started) {
          started = true;
          startCfg = Map<String, dynamic>.from(m['cfg'] as Map);
          onStart?.call(startCfg);
        }
        break;
      case 'rel':
        final s = (m['seat'] as num).toInt();
        if (s != mySeat) onGame?.call(s, Map<String, dynamic>.from(m['m'] as Map));
        break;
      case 'full':
        onClosed?.call('اتاق پر است.');
        break;
      case 'busy':
        onClosed?.call('مسابقه در این اتاق شروع شده است.');
        break;
      case 'closed':
        onClosed?.call('میزبان مسابقه را بست.');
        break;
    }
  }
}
