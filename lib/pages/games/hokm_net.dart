import 'dart:async';
import 'dart:math';

import '../../services/offline_mesh_service.dart';
import 'game_play_page.dart' show NearbyGameLink;
import 'hokm_match.dart';
import 'hokm_prefs.dart';

/// اتصال چهار گوشی با شبکه‌ی Nearby (همان شبکه‌ی چت آفلاین).
/// میزبان تنها مرجع بازی است؛ هر گوشی فقط کارت‌های خودش را می‌گیرد.
/// پیام‌ها: {g:'hokm', t:نوع, room:کد اتاق, to:شناسه‌ی گیرنده (اختیاری)}؛ فرستنده را سرویس در 'u' می‌گذارد.
class HokmNet {
  HokmNet({required this.isHost, required this.room});

  final bool isHost;
  final String room;

  final OfflineMeshService _mesh = OfflineMeshService.instance;
  StreamSubscription<Map<String, dynamic>>? _sub;
  Timer? _tick;
  Timer? _joinTick;

  /// صندلی من
  int mySeat = 0;

  /// نفرات اتاق (فقط انسان‌ها؛ جای خالی null)
  final List<Map<String, String>?> seats = <Map<String, String>?>[null, null, null, null];
  final Map<String, int> _last = <String, int>{}; // uid → زمان آخرین پیام
  bool started = false;
  bool joined = false;
  int _lastHost = 0;

  /// شناسهٔ میزبانی که مهمان به آن قفل شده؛ پیام اتاق‌های دیگر با کد مشابه نادیده گرفته می‌شود.
  String hostUid = '';
  final Set<String> _dropped = <String>{};
  Timer? _denyT;
  Timer? _profT;
  String _sentName = '';
  String _sentAv = '';

  HokmMatch? match; // فقط میزبان

  void Function()? onLobby;
  void Function(Map<String, dynamic> view)? onView;
  void Function(int seat, String text)? onChat;
  void Function(String reason)? onClosed;
  void Function(String err)? onError;

  String get myUid => _mesh.myUid;

  /// عکس پروفایل بزرگ (base64) پیام را از سقف ۳۲ کیلوبایت Nearby رد می‌کند و کل پیام (لابی/نمای بازی) بی‌صدا گم می‌شود؛
  /// پس روی شبکه فقط آواتار کوچک فرستاده می‌شود.
  static String _wireAv(String a) => a.length > 3000 ? '0' : a;
  int _now() => DateTime.now().millisecondsSinceEpoch;

  static String newCode() => OfflineMeshService.instance.freshRoomCode();

  void open() {
    NearbyGameLink.instance.attach();
    _sub = NearbyGameLink.instance.events.stream.listen(_onMsg);
    _tick = Timer.periodic(const Duration(milliseconds: 1500), (_) => _every());
    _sentName = HokmPrefs.instance.name;
    _sentAv = HokmPrefs.instance.avatar;
    HokmPrefs.instance.addListener(_prefsChanged);
    if (isHost) {
      seats[0] = <String, String>{'uid': myUid, 'name': HokmPrefs.instance.name, 'avatar': _wireAv(HokmPrefs.instance.avatar)};
      mySeat = 0;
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
        _send(<String, dynamic>{'t': 'closed'});
      } else if (joined) {
        _send(<String, dynamic>{'t': 'leave'});
      }
    }
    HokmPrefs.instance.removeListener(_prefsChanged);
    _profT?.cancel();
    _tick?.cancel();
    _joinTick?.cancel();
    _denyT?.cancel();
    _sub?.cancel();
    match?.destroy();
    NearbyGameLink.instance.detach();
  }

  /// نام یا عکس در تنظیمات عوض شد: ذخیره می‌شود و بدون خروج از بازی برای بقیه هم به‌روز می‌شود.
  void _prefsChanged() {
    _profT?.cancel();
    _profT = Timer(const Duration(milliseconds: 700), () {
      final p = HokmPrefs.instance;
      if (p.name == _sentName && p.avatar == _sentAv) return;
      _sentName = p.name;
      _sentAv = p.avatar;
      if (isHost) {
        seats[0] = <String, String>{'uid': myUid, 'name': p.name, 'avatar': _wireAv(p.avatar)};
        final m = match;
        if (started && m != null) {
          m.players[0]
            ..name = p.name
            ..avatar = _wireAv(p.avatar);
          _hostChanged();
        } else {
          _shareLobby();
        }
      } else if (joined) {
        _send(<String, dynamic>{'t': 'prof', 'name': p.name, 'avatar': _wireAv(p.avatar)});
      }
    });
  }

  void _send(Map<String, dynamic> m) {
    final mm = <String, dynamic>{'g': 'hokm', 'room': room, ...m};
    // مهمانِ قفل‌شده همه‌چیز را فقط برای میزبان خودش می‌فرستد (نه برای هر اتاقی با همین کد)
    if (!isHost && hostUid.isNotEmpty && m['t'] != 'join' && !m.containsKey('to')) mm['to'] = hostUid;
    NearbyGameLink.instance.send(mm);
  }

  void _sendJoin() => _send(<String, dynamic>{'t': 'join', 'name': HokmPrefs.instance.name, 'avatar': _wireAv(HokmPrefs.instance.avatar)});

  int _seatOf(String uid) => seats.indexWhere((s) => s != null && s['uid'] == uid);

  // ---------------------------------------------------------------- میزبان
  void _shareLobby() {
    _send(<String, dynamic>{'t': 'lobby', 'seats': seats});
    onLobby?.call();
  }

  /// شروع بازی: جاهای خالی با ربات پر می‌شود.
  void hostStart() {
    if (!isHost || started) return;
    started = true;
    const botNames = <String>['داریوش', 'میترا', 'کتایون', 'آرش', 'آناهیتا', 'مهرداد', 'شیرین', 'بهرام'];
    const botAv = <String, String>{'داریوش': '2', 'میترا': '1', 'کتایون': '3', 'آرش': '0', 'آناهیتا': '1', 'مهرداد': '5', 'شیرین': '7', 'بهرام': '2'};
    final used = seats.whereType<Map<String, String>>().map((s) => s['name']).toSet();
    final free = botNames.where((n) => !used.contains(n)).toList();
    var k = 0;
    final pl = <HokmPlayer>[];
    for (var i = 0; i < 4; i++) {
      final s = seats[i];
      if (s != null) {
        pl.add(HokmPlayer(name: s['name']!, avatar: s['avatar']!, uid: s['uid']!));
      } else {
        final n = free[k++];
        pl.add(HokmPlayer(name: n, avatar: botAv[n] ?? '0', bot: true));
      }
    }
    match = HokmMatch(players: pl, target: HokmPrefs.instance.target);
    match!.speedPercent = HokmPrefs.instance.speed;
    match!.turnLimitSec = 30;
    match!.discGraceMs = 20000;
    match!.onChange = _hostChanged;
    match!.start();
  }

  void _hostChanged() {
    final m = match;
    if (m == null) return;
    onView?.call(m.view(0));
    for (var i = 1; i < 4; i++) {
      final p = m.players[i];
      if (!p.bot && p.uid.isNotEmpty) _send(<String, dynamic>{'t': 'view', 'to': p.uid, 'v': m.view(i)});
    }
  }

  void hostChat(int seat, String text) {
    _send(<String, dynamic>{'t': 'chat', 'seat': seat, 'text': text});
    onChat?.call(seat, text);
  }

  void _every() {
    final t = _now();
    if (isHost) {
      _send(<String, dynamic>{'t': 'ping'});
      for (var i = 1; i < 4; i++) {
        final s = seats[i];
        if (s == null) continue;
        final last = _last[s['uid']] ?? t;
        if (t - last > 8000) {
          if (started) {
            match?.setConn(i, false);
          } else {
            seats[i] = null;
            _shareLobby();
          }
        }
      }
      if (!started) _shareLobby();
    } else if (!joined) {
      // هنوز خوش‌آمد نگرفته‌ایم: درخواست پیوستن را تکرار می‌کنیم (اتصال Nearby ممکن است چند ثانیه بعد برقرار شود)
      _sendJoin();
    } else if (joined) {
      _send(<String, dynamic>{'t': 'hb'});
      if (_lastHost != 0 && t - _lastHost > 7000) {
        onError?.call('ارتباط با میزبان قطع شد؛ در حال اتصال دوباره…');
        _sendJoin();
      } else {
        onError?.call('');
      }
    }
  }

  // ---------------------------------------------------------------- دریافت
  void _onMsg(Map<String, dynamic> m) {
    if (m['g'] != 'hokm' || '${m['room']}' != room) return;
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
    switch (m['t']) {
      case 'join':
        var s = i;
        final name = '${m['name'] ?? 'بازیکن'}';
        var av = '${m['avatar'] ?? '0'}';
        if (av.length > 3000) av = '0';
        if (s < 0) {
          // صندلی خالی = جای ربات؛ در میانه‌ی بازی هم می‌شود جای ربات نشست
          s = seats.indexWhere((e) => e == null, 1);
          if (s < 0 && started && match != null) {
            // صندلی انسانی که بیش از ۶۰ ثانیه قطع بوده به تازه‌وارد واگذار می‌شود
            final t = _now();
            for (var k = 1; k < 4; k++) {
              final e = seats[k];
              if (e != null && !match!.players[k].conn && t - (_last[e['uid']] ?? 0) > 60000) {
                s = k;
                break;
              }
            }
          }
          if (s < 0) {
            _send(<String, dynamic>{'t': 'full', 'to': from});
            return;
          }
        }
        final nm = name.length > 16 ? name.substring(0, 16) : name;
        seats[s] = <String, String>{'uid': from, 'name': nm, 'avatar': av};
        _send(<String, dynamic>{'t': 'welcome', 'to': from, 'seat': s});
        if (started && match != null) {
          match!.takeOver(s, from, nm, av);
          _send(<String, dynamic>{'t': 'view', 'to': from, 'v': match!.view(s)});
        } else {
          _shareLobby();
        }
        break;
      case 'prof':
        if (i > 0) {
          final nm0 = '${m['name'] ?? ''}'.trim();
          final nm = nm0.isEmpty ? (seats[i]!['name'] ?? 'بازیکن') : (nm0.length > 16 ? nm0.substring(0, 16) : nm0);
          var av = '${m['avatar'] ?? '0'}';
          if (av.length > 3000) av = seats[i]!['avatar'] ?? '0';
          seats[i] = <String, String>{'uid': from, 'name': nm, 'avatar': av};
          final mt = match;
          if (started && mt != null) {
            mt.players[i]
              ..name = nm
              ..avatar = av;
            _hostChanged();
          } else {
            _shareLobby();
          }
        }
        break;
      case 'seat':
        final want = (m['want'] as num?)?.toInt() ?? -1;
        if (i > 0 && !started && want > 0 && want < 4 && seats[want] == null) {
          seats[want] = seats[i];
          seats[i] = null;
          _send(<String, dynamic>{'t': 'welcome', 'to': from, 'seat': want});
          _shareLobby();
        }
        break;
      case 'hb':
        if (i > 0 && started && match != null && !match!.players[i].conn) match!.setConn(i, true);
        break;
      case 'act':
        if (i > 0 && match != null) {
          final mv = Map<String, dynamic>.from(m['m'] as Map);
          if (!match!.act(i, mv)) _send(<String, dynamic>{'t': 'view', 'to': from, 'v': match!.view(i)});
        }
        break;
      case 'sync':
        if (i > 0 && match != null) _send(<String, dynamic>{'t': 'view', 'to': from, 'v': match!.view(i)});
        break;
      case 'chat':
        if (i > 0) {
          final tx = '${m['text'] ?? ''}';
          hostChat(i, tx.length > 60 ? tx.substring(0, 60) : tx);
        }
        break;
      case 'leave':
        if (i > 0) {
          if (started) {
            match?.setConn(i, false);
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
      // میزبان دیگری با همین کد ما را نشانده؛ آزادش می‌کنیم تا صندلی خالی از ما پر نماند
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
        // ممکن است اتاق دیگری با همین کد باشد؛ چند ثانیه صبر می‌کنیم تا میزبان درست جواب بدهد
        _denyT ??= Timer(const Duration(milliseconds: 3500), () {
          if (hostUid.isEmpty) onClosed?.call(t0 == 'full' ? 'اتاق پر است.' : 'بازی در این اتاق شروع شده است.');
        });
        return;
      } else {
        return;
      }
    }
    _lastHost = _now();
    switch (m['t']) {
      case 'welcome':
        joined = true;
        mySeat = (m['seat'] as num).toInt();
        onLobby?.call();
        break;
      case 'lobby':
        final l = m['seats'] as List;
        for (var i = 0; i < 4; i++) {
          final e = l[i];
          seats[i] = e == null ? null : Map<String, String>.from((e as Map).map((k, v) => MapEntry('$k', '$v')));
        }
        final me = _seatOf(myUid);
        if (me >= 0) mySeat = me;
        onLobby?.call();
        break;
      case 'view':
        onView?.call(Map<String, dynamic>.from(m['v'] as Map));
        break;
      case 'chat':
        final s = (m['seat'] as num).toInt();
        if (s != mySeat) onChat?.call(s, '${m['text']}');
        break;
      case 'full':
        onClosed?.call('اتاق پر است.');
        break;
      case 'busy':
        onClosed?.call('بازی در این اتاق شروع شده است.');
        break;
      case 'closed':
        onClosed?.call('میزبان بازی را بست.');
        break;
    }
  }

  // ---------------------------------------------------------------- ارسال از صفحه
  void act(Map<String, dynamic> m) {
    if (isHost) {
      match?.act(0, m);
    } else {
      _send(<String, dynamic>{'t': 'act', 'm': m});
    }
  }

  void chat(String text) {
    final t = text.trim();
    if (t.isEmpty) return;
    final s = t.length > 60 ? t.substring(0, 60) : t;
    if (isHost) {
      hostChat(0, s);
    } else {
      onChat?.call(mySeat, s);
      _send(<String, dynamic>{'t': 'chat', 'text': s});
    }
  }

  void wantSeat(int s) => _send(<String, dynamic>{'t': 'seat', 'want': s});

  void requestSync() => _send(<String, dynamic>{'t': 'sync'});
}
