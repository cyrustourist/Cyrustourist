import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../pages/games/game_wheel.dart' show wFa;
import '../pages/groups/group_ui.dart';
import 'gg_net.dart';
import 'gg_prefs.dart';
import 'gg_settings_sheet.dart';
import 'gg_types.dart';

/// بیلیارد ۹ توپ؛ تک‌نفره با ربات یا ۲ تا ۴ نفر با گوشی‌های اطراف (با کد دعوت، بدون اینترنت).
///
/// قوانین: هر توپ به اندازه‌ی شماره‌اش امتیاز دارد. هر کس توپی را در جیب بیندازد دوباره می‌زند؛
/// اگر نیندازد یا به هیچ توپی نخورد نوبت به نفر بعد می‌رسد. افتادن توپ سفید ۲ امتیاز کم می‌کند.
/// وقتی همه‌ی توپ‌ها افتادند، بیشترین امتیاز برنده است.
///
/// شبکه: میزبان تنها مرجع بازی است. بازیکن فقط «زاویه و قدرت» ضربه را می‌فرستد؛ میزبان آن را برای همه
/// پخش می‌کند، همه‌ی گوشی‌ها هم‌زمان شبیه‌سازی را نشان می‌دهند و در پایان ضربه، میزبان وضعیت دقیق همه‌ی
/// توپ‌ها و امتیازها را می‌فرستد تا گوشی‌ها هرگز از هم جدا نشوند.
class GgBilliardsPage extends StatefulWidget {
  const GgBilliardsPage({super.key, required this.cfg, this.net, this.me = 0});
  final GgConfig cfg;
  final GgNet? net;
  final int me;

  @override
  State<GgBilliardsPage> createState() => _GgBilliardsPageState();
}

// ----------------------------------------------------------------------------
// ثابت‌ها (مختصات منطقی میز؛ همه‌ی گوشی‌ها یکسان)
const double _tw = 300; // عرض پارچه
const double _th = 540; // طول پارچه
const double _rail = 26; // ضخامت لبه‌ی چوبی
const double _r = 9.5; // شعاع توپ
const double _dt = 1 / 240; // گام شبیه‌سازی
const double _vMax = 1400; // بیشینه‌ی سرعت ضربه
const double _turnSecs = 40; // مهلت هر نوبت در بازی چندنفره
const Offset _head = Offset(150, 410); // جای توپ سفید

const List<Offset> _pk = <Offset>[
  Offset(-3, -3),
  Offset(_tw + 3, -3),
  Offset(-3, _th + 3),
  Offset(_tw + 3, _th + 3),
  Offset(-6, _th / 2),
  Offset(_tw + 6, _th / 2),
];
const List<double> _pkR = <double>[20, 20, 20, 20, 17, 17];

const List<Color> _ballCol = <Color>[
  Color(0xfffdfdfd), // 0 سفید
  Color(0xffffd400), // 1
  Color(0xff1e56d6), // 2
  Color(0xffe53935), // 3
  Color(0xff7b1fa2), // 4
  Color(0xffff7a00), // 5
  Color(0xff2e9e44), // 6
  Color(0xff8b1a1a), // 7
  Color(0xff141414), // 8
  Color(0xffffd400), // 9 (راه‌راه)
];

class _B {
  _B(this.id, this.x, this.y);
  final int id;
  double x, y;
  double vx = 0, vy = 0;
  bool out = false;
}

class _GgBilliardsPageState extends State<GgBilliardsPage> with SingleTickerProviderStateMixin {
  final GgPrefs pr = GgPrefs.instance;
  final Random _rnd = Random();
  late final Ticker _ticker;
  final ValueNotifier<int> repaint = ValueNotifier<int>(0);
  final List<Timer> _timers = <Timer>[];

  GgConfig get cfg => widget.cfg;
  GgNet? get net => widget.net;
  int get n => cfg.players.length;
  bool get isHost => net == null || net!.isHost;
  int get me => widget.me < 0 ? 0 : widget.me;

  late final List<_B> balls; // اندیس = شماره‌ی توپ (۰ سفید)
  late final List<int> scores;
  late final List<bool> conn;

  int turn = 0;
  int shotNo = 0;
  String phase = 'aim'; // aim | roll | wait | over
  double aim = -pi / 2;
  double power = 0;
  bool pending = false;

  int firstHit = -1;
  final List<int> potted = <int>[];

  double _acc = 0;
  double _rollT = 0;
  Duration _prev = Duration.zero;
  double _turnT = 0;
  double _stT = 0;
  int _lastSec = -1;
  bool _botQueued = false;
  bool _overHandled = false;
  int _reward = 0;
  String _msg = '';
  double _msgT = 0;
  String _netMsg = '';
  int _sfxAt = 0;

  // قاب میز روی صفحه (برای تبدیل لمس به مختصات میز)
  double _sc = 1, _ox = 0, _oy = 0;

  bool get _mine => phase == 'aim' && turn == me && !pending && !cfg.players[turn].bot;

  @override
  void initState() {
    super.initState();
    pr.load();
    scores = List<int>.filled(n, 0);
    conn = List<bool>.filled(n, true);
    balls = _rack();
    final nt = net;
    if (nt != null) {
      nt.onGame = _onNetGame;
      nt.onError = (e) {
        if (mounted && _netMsg != e) setState(() => _netMsg = e);
      };
      nt.onClosed = (r) {
        if (!mounted) return;
        gToast(context, r);
        Navigator.of(context).maybePop();
      };
      nt.onConn = (seat, c) {
        final pi = _playerOfSeat(seat);
        if (pi < 0 || !isHost) return;
        conn[pi] = c;
        if (!c && pi == turn && phase == 'aim') _passTurn('«${cfg.players[pi].name}» قطع شد');
        if (mounted) setState(() {});
      };
    }
    _say('نوبت «${cfg.players[0].name}»', 2.5);
    _ticker = createTicker(_onTick)..start();
  }

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    _ticker.dispose();
    repaint.dispose();
    net?.close();
    super.dispose();
  }

  int _playerOfSeat(int seat) {
    final s = net?.seats[seat];
    if (s == null) return -1;
    return cfg.players.indexWhere((p) => p.uid.isNotEmpty && p.uid == s['uid']);
  }

  void _say(String m, [double secs = 2.2]) {
    _msg = m;
    _msgT = secs;
  }

  // ------------------------------------------------------------------ چیدن توپ‌ها
  List<_B> _rack() {
    // چیدمان از روی نام و شناسه‌ی بازیکن‌ها ساخته می‌شود؛ همه‌ی گوشی‌ها دقیقاً یک چیدمان می‌بینند.
    var seed = 7;
    for (final p in cfg.players) {
      for (final u in (p.name + p.uid).codeUnits) {
        seed = (seed * 31 + u) & 0x7fffffff;
      }
    }
    final rnd = Random(seed);
    final ids = <int>[2, 3, 4, 5, 6, 7, 8]..shuffle(rnd);
    final order = <int>[1, ids[0], ids[1], ids[2], 9, ids[3], ids[4], ids[5], ids[6]];
    const counts = <int>[1, 2, 3, 2, 1];
    final pos = <Offset>[];
    for (var r = 0; r < counts.length; r++) {
      final cnt = counts[r];
      for (var k = 0; k < cnt; k++) {
        pos.add(Offset(150 + (k - (cnt - 1) / 2) * (2 * _r + .6), 175 - r * (_r * 1.732 + .5)));
      }
    }
    final bs = List<_B>.generate(10, (i) => _B(i, 0, 0));
    bs[0].x = _head.dx;
    bs[0].y = _head.dy;
    for (var i = 0; i < 9; i++) {
      final b = bs[order[i]];
      b.x = pos[i].dx;
      b.y = pos[i].dy;
    }
    return bs;
  }

  // ------------------------------------------------------------------ ضربه
  void _beginShot(double a, double p, {bool broadcast = true}) {
    if (phase != 'aim') return;
    final pw = min(1.0, max(.03, p));
    final c = balls[0];
    final sp = 90 + pw * (_vMax - 90);
    c.vx = cos(a) * sp;
    c.vy = sin(a) * sp;
    aim = a;
    phase = 'roll';
    pending = false;
    power = 0;
    firstHit = -1;
    potted.clear();
    _acc = 0;
    _rollT = 0;
    GgSfx.play('putt');
    GgSfx.buzz();
    if (broadcast && isHost && net != null) {
      net!.hostSend(<String, dynamic>{'k': 'shot', 'n': shotNo, 'a': a, 'p': pw, 't': turn});
    }
    if (mounted) setState(() {});
  }

  void _fire(double p) {
    if (!_mine || p < .04) {
      setState(() => power = 0);
      return;
    }
    if (isHost) {
      _beginShot(aim, p);
    } else {
      pending = true;
      net?.clientSend(<String, dynamic>{'k': 'shot', 'n': shotNo, 'a': aim, 'p': p});
      _timers.add(Timer(const Duration(seconds: 4), () {
        if (mounted && pending && phase == 'aim') setState(() => pending = false);
      }));
    }
    setState(() => power = 0);
  }

  void _sfx(String ev, double strength, double min) {
    if (strength < min) return;
    final t = DateTime.now().millisecondsSinceEpoch;
    if (t - _sfxAt < 45) return;
    _sfxAt = t;
    GgSfx.play(ev);
  }

  // ------------------------------------------------------------------ فیزیک
  bool _nearPocket(_B b) {
    for (var k = 0; k < _pk.length; k++) {
      final dx = b.x - _pk[k].dx, dy = b.y - _pk[k].dy;
      final rr = _pkR[k] + 7;
      if (dx * dx + dy * dy < rr * rr) return true;
    }
    return false;
  }

  bool _moving() {
    for (final b in balls) {
      if (!b.out && (b.vx != 0 || b.vy != 0)) return true;
    }
    return false;
  }

  void _step() {
    for (final b in balls) {
      if (b.out) continue;
      b.x += b.vx * _dt;
      b.y += b.vy * _dt;
      final sp = sqrt(b.vx * b.vx + b.vy * b.vy);
      if (sp > 0) {
        final ns = sp - (70 + .35 * sp) * _dt; // اصطکاک غلتشی + مقاومت کم
        if (ns < 6) {
          b.vx = 0;
          b.vy = 0;
        } else {
          final k = ns / sp;
          b.vx *= k;
          b.vy *= k;
        }
      }
    }
    // لبه‌ها
    for (final b in balls) {
      if (b.out || _nearPocket(b)) continue;
      if (b.x < _r) {
        b.x = _r;
        if (b.vx < 0) {
          _sfx('wall', -b.vx, 120);
          b.vx = -b.vx * .76;
          b.vy *= .98;
        }
      } else if (b.x > _tw - _r) {
        b.x = _tw - _r;
        if (b.vx > 0) {
          _sfx('wall', b.vx, 120);
          b.vx = -b.vx * .76;
          b.vy *= .98;
        }
      }
      if (b.y < _r) {
        b.y = _r;
        if (b.vy < 0) {
          _sfx('wall', -b.vy, 120);
          b.vy = -b.vy * .76;
          b.vx *= .98;
        }
      } else if (b.y > _th - _r) {
        b.y = _th - _r;
        if (b.vy > 0) {
          _sfx('wall', b.vy, 120);
          b.vy = -b.vy * .76;
          b.vx *= .98;
        }
      }
    }
    // برخورد توپ‌ها
    for (var i = 0; i < balls.length; i++) {
      final a = balls[i];
      if (a.out) continue;
      for (var j = i + 1; j < balls.length; j++) {
        final b = balls[j];
        if (b.out) continue;
        final dx = b.x - a.x, dy = b.y - a.y;
        final d2 = dx * dx + dy * dy;
        if (d2 >= 4 * _r * _r || d2 == 0) continue;
        final d = sqrt(d2);
        final nx = dx / d, ny = dy / d;
        final ov = (2 * _r - d) / 2;
        a.x -= nx * ov;
        a.y -= ny * ov;
        b.x += nx * ov;
        b.y += ny * ov;
        final rv = (b.vx - a.vx) * nx + (b.vy - a.vy) * ny;
        if (rv < 0) {
          final imp = -(1 + .96) * rv / 2;
          a.vx -= imp * nx;
          a.vy -= imp * ny;
          b.vx += imp * nx;
          b.vy += imp * ny;
          _sfx('hit', -rv, 70);
          if (firstHit < 0 && (a.id == 0 || b.id == 0)) firstHit = a.id == 0 ? b.id : a.id;
        }
      }
    }
    // جیب‌ها
    for (final b in balls) {
      if (b.out) continue;
      for (var k = 0; k < _pk.length; k++) {
        final dx = b.x - _pk[k].dx, dy = b.y - _pk[k].dy;
        if (dx * dx + dy * dy < _pkR[k] * _pkR[k]) {
          b.out = true;
          b.vx = 0;
          b.vy = 0;
          potted.add(b.id);
          GgSfx.play('sink');
          GgSfx.buzz();
          break;
        }
      }
    }
  }

  // ------------------------------------------------------------------ پایان ضربه (فقط میزبان)
  int _nextTurn(int from) {
    for (var i = 1; i <= n; i++) {
      final c = (from + i) % n;
      if (conn[c]) return c;
    }
    return from;
  }

  void _respotCue() {
    final c = balls[0];
    c.out = false;
    c.vx = 0;
    c.vy = 0;
    for (var s = 0; s < 80; s++) {
      final y = _head.dy - s * 2.5;
      var free = true;
      for (final b in balls) {
        if (b.id == 0 || b.out) continue;
        final dx = b.x - _head.dx, dy = b.y - y;
        if (dx * dx + dy * dy < (2 * _r + 1) * (2 * _r + 1)) {
          free = false;
          break;
        }
      }
      if (free) {
        c.x = _head.dx;
        c.y = y;
        return;
      }
    }
    c.x = _head.dx;
    c.y = _head.dy;
  }

  void _settle() {
    for (final b in balls) {
      b.vx = 0;
      b.vy = 0;
      b.x = (b.x * 10).roundToDouble() / 10;
      b.y = (b.y * 10).roundToDouble() / 10;
    }
  }

  void _resolve() {
    final pl = turn;
    final name = cfg.players[pl].name;
    var gain = 0;
    final got = <int>[];
    for (final id in potted) {
      if (id != 0) {
        gain += id;
        got.add(id);
      }
    }
    final scratch = balls[0].out;
    final foul = scratch || firstHit < 0;
    if (gain > 0) scores[pl] += gain;
    if (scratch) {
      scores[pl] = max(0, scores[pl] - 2);
      _respotCue();
    }
    _settle();
    final left = balls.where((b) => b.id > 0 && !b.out).length;
    var next = pl;
    var msg = '';
    if (left == 0) {
      phase = 'over';
      msg = 'بازی تمام شد';
    } else {
      phase = 'aim';
      if (gain > 0 && !foul) {
        msg = '«$name» ${got.map(wFa).join('، ')} را زد؛ دوباره می‌زند';
      } else {
        next = _nextTurn(pl);
        if (scratch) {
          msg = 'توپ سفید افتاد (۲ امتیاز کم شد) · نوبت «${cfg.players[next].name}»';
        } else if (firstHit < 0) {
          msg = 'به هیچ توپی نخورد · نوبت «${cfg.players[next].name}»';
        } else if (gain > 0) {
          msg = 'نوبت «${cfg.players[next].name}»';
        } else {
          msg = 'توپی نیفتاد · نوبت «${cfg.players[next].name}»';
        }
      }
    }
    turn = next;
    shotNo++;
    _turnT = 0;
    _stT = 0;
    _botQueued = false;
    _say(msg, 3);
    if (net != null) net!.hostSend(_pack('res'));
    if (phase == 'over') _end();
    if (mounted) setState(() {});
    repaint.value++;
  }

  void _passTurn(String why) {
    if (phase != 'aim' || !isHost) return;
    turn = _nextTurn(turn);
    shotNo++;
    _turnT = 0;
    _stT = 0;
    _botQueued = false;
    _say('$why · نوبت «${cfg.players[turn].name}»', 3);
    if (net != null) net!.hostSend(_pack('res'));
    if (mounted) setState(() {});
  }

  // ------------------------------------------------------------------ همگام‌سازی شبکه
  Map<String, dynamic> _pack(String k) => <String, dynamic>{
        'k': k,
        'n': shotNo,
        't': turn,
        'ph': phase == 'over' ? 'over' : 'aim',
        'sc': scores,
        'm': _msg,
        'b': <List<num>>[
          for (final b in balls) <num>[b.id, b.x, b.y, b.out ? 1 : 0],
        ],
      };

  void _onNetGame(int seat, Map<String, dynamic> m) {
    final k = '${m['k']}';
    if (isHost) {
      if (k == 'shot') {
        final pi = _playerOfSeat(seat);
        final nn = (m['n'] as num?)?.toInt();
        if (pi >= 0 && pi == turn && phase == 'aim' && nn == shotNo && !cfg.players[turn].bot) {
          _beginShot((m['a'] as num).toDouble(), (m['p'] as num).toDouble());
        }
      }
      return;
    }
    if (k == 'shot') {
      final nn = (m['n'] as num).toInt();
      if (nn == shotNo && phase == 'aim') {
        turn = (m['t'] as num?)?.toInt() ?? turn;
        _beginShot((m['a'] as num).toDouble(), (m['p'] as num).toDouble(), broadcast: false);
      }
    } else if (k == 'res' || k == 'st') {
      _apply(m);
    }
  }

  void _apply(Map<String, dynamic> m) {
    final nn = (m['n'] as num).toInt();
    final k = '${m['k']}';
    if (nn < shotNo) return;
    if (nn == shotNo && !(k == 'st' && phase == 'aim')) return;
    final oldTurn = turn;
    shotNo = nn;
    turn = (m['t'] as num).toInt().clamp(0, n - 1);
    final sc = m['sc'] as List;
    for (var i = 0; i < n && i < sc.length; i++) {
      scores[i] = (sc[i] as num).toInt();
    }
    for (final e in (m['b'] as List)) {
      final l = e as List;
      final id = (l[0] as num).toInt();
      if (id < 0 || id >= balls.length) continue;
      final b = balls[id];
      b.x = (l[1] as num).toDouble();
      b.y = (l[2] as num).toDouble();
      b.out = (l[3] as num).toInt() == 1;
      b.vx = 0;
      b.vy = 0;
    }
    pending = false;
    power = 0;
    if (turn != oldTurn || k == 'res') _turnT = 0;
    final msg = '${m['m'] ?? ''}';
    if (k == 'res' && msg.isNotEmpty) _say(msg, 3);
    if ('${m['ph']}' == 'over') {
      phase = 'over';
      _end();
    } else {
      phase = 'aim';
    }
    if (mounted) setState(() {});
    repaint.value++;
  }

  // ------------------------------------------------------------------ ربات
  void _botPlay() {
    if (!mounted || phase != 'aim' || !isHost || !cfg.players[turn].bot) return;
    final cue = balls[0];
    var bestScore = -1e9;
    var bestA = 0.0;
    var bestP = .6;
    var found = false;
    for (final b in balls) {
      if (b.id == 0 || b.out) continue;
      for (var k = 0; k < _pk.length; k++) {
        var tx = _pk[k].dx, ty = _pk[k].dy;
        if (k < 4) {
          // سمت داخل میز؛ برای جیب‌های گوشه کمی به مرکز نزدیک‌تر هدف می‌گیریم
          final ux = (_tw / 2 - tx), uy = (_th / 2 - ty);
          final ul = sqrt(ux * ux + uy * uy);
          tx += ux / ul * 8;
          ty += uy / ul * 8;
        }
        final dx = tx - b.x, dy = ty - b.y;
        final dist = sqrt(dx * dx + dy * dy);
        if (dist < 1) continue;
        final ux = dx / dist, uy = dy / dist;
        final gx = b.x - ux * 2 * _r, gy = b.y - uy * 2 * _r; // توپ شبح
        if (gx < _r || gx > _tw - _r || gy < _r || gy > _th - _r) continue;
        final cx = gx - cue.x, cy = gy - cue.y;
        final cd = sqrt(cx * cx + cy * cy);
        if (cd < 4) continue;
        final cosA = (cx * ux + cy * uy) / cd;
        if (cosA < .22) continue;
        if (!_clear(cue.x, cue.y, gx, gy, b.id)) continue;
        if (!_clear(b.x, b.y, tx, ty, b.id)) continue;
        final sc = b.id * 3.0 + cosA * 40 - (cd + dist) * .03;
        if (sc > bestScore) {
          bestScore = sc;
          bestA = atan2(cy, cx);
          final v = 250 + (cd + 1.6 * dist) * .9;
          bestP = ((min(1100.0, max(300.0, v))) - 90) / (_vMax - 90);
          found = true;
        }
      }
    }
    if (!found) {
      // هیچ ضربه‌ی تمیزی نیست؛ به نزدیک‌ترین توپ می‌زنیم
      _B? near;
      var nd = 1e9;
      for (final b in balls) {
        if (b.id == 0 || b.out) continue;
        final d = (b.x - cue.x) * (b.x - cue.x) + (b.y - cue.y) * (b.y - cue.y);
        if (d < nd) {
          nd = d;
          near = b;
        }
      }
      if (near != null) bestA = atan2(near.y - cue.y, near.x - cue.x);
      bestP = .45 + _rnd.nextDouble() * .2;
    }
    final lv = cfg.level.clamp(0, 2);
    final err = <double>[.06, .025, .007][lv];
    bestA += (_rnd.nextDouble() * 2 - 1) * err;
    bestP = min(1.0, max(.15, bestP * (1 + (_rnd.nextDouble() * 2 - 1) * .08)));
    aim = bestA;
    repaint.value++;
    final a = bestA, p = bestP;
    _timers.add(Timer(const Duration(milliseconds: 700), () {
      if (mounted && phase == 'aim' && cfg.players[turn].bot) _beginShot(a, p);
    }));
  }

  /// آیا مسیر مستقیم (x1,y1)→(x2,y2) از توپ دیگری (غیر از توپ سفید و [skip]) عبور نمی‌کند؟
  bool _clear(double x1, double y1, double x2, double y2, int skip) {
    final vx = x2 - x1, vy = y2 - y1;
    final l2 = vx * vx + vy * vy;
    for (final b in balls) {
      if (b.out || b.id == 0 || b.id == skip) continue;
      var t = l2 == 0 ? 0.0 : ((b.x - x1) * vx + (b.y - y1) * vy) / l2;
      t = min(1.0, max(0.0, t));
      final px = x1 + vx * t, py = y1 + vy * t;
      final dx = b.x - px, dy = b.y - py;
      if (dx * dx + dy * dy < (2 * _r - 1) * (2 * _r - 1)) return false;
    }
    return true;
  }

  // ------------------------------------------------------------------ حلقه‌ی بازی
  void _onTick(Duration d) {
    var dt = (d - _prev).inMicroseconds / 1e6;
    _prev = d;
    if (dt <= 0) return;
    if (dt > .05) dt = .05;
    if (_msgT > 0) {
      _msgT -= dt;
      if (_msgT <= 0 && mounted) setState(() {});
    }
    if (phase == 'roll') {
      _rollT += dt;
      _acc += dt;
      var steps = 0;
      while (_acc >= _dt && steps < 40) {
        _step();
        _acc -= _dt;
        steps++;
      }
      if (_rollT > 25) {
        for (final b in balls) {
          b.vx = 0;
          b.vy = 0;
        }
      }
      if (!_moving()) {
        _acc = 0;
        if (isHost) {
          _resolve();
        } else {
          phase = 'wait';
          if (mounted) setState(() {});
        }
      }
      repaint.value++;
    } else if (phase == 'aim') {
      _turnT += dt;
      final left = max(0, (_turnSecs - _turnT).ceil());
      if (left != _lastSec) {
        _lastSec = left;
        if (mounted) setState(() {});
      }
      if (isHost) {
        _stT += dt;
        if (_stT > 3 && net != null) {
          _stT = 0;
          net!.hostSend(_pack('st'));
        }
        if (cfg.players[turn].bot) {
          if (!_botQueued) {
            _botQueued = true;
            _timers.add(Timer(const Duration(milliseconds: 1000), _botPlay));
          }
        } else if (!cfg.solo && _turnT > _turnSecs) {
          _passTurn('وقت «${cfg.players[turn].name}» تمام شد');
        }
      }
    }
  }

  // ------------------------------------------------------------------ پایان بازی
  List<int> get _ranking {
    final idx = List<int>.generate(n, (i) => i);
    idx.sort((a, b) => scores[b].compareTo(scores[a]));
    return idx;
  }

  Future<void> _end() async {
    if (_overHandled) return;
    _overHandled = true;
    phase = 'over';
    final mx = scores.reduce(max);
    final won = scores[me] == mx && mx > 0;
    GgSfx.play(won ? 'win' : 'lose');
    final base = won ? 50 : (cfg.solo ? 0 : 10);
    if (base > 0) _reward = await pr.reward(base);
    if (mounted) setState(() {});
  }

  // ------------------------------------------------------------------ رابط
  Offset _toLogical(Offset s) => Offset((s.dx - _ox) / _sc - _rail, (s.dy - _oy) / _sc - _rail);

  void _aimAt(Offset local) {
    if (!_mine) return;
    final p = _toLogical(local);
    final c = balls[0];
    final dx = p.dx - c.x, dy = p.dy - c.y;
    if (dx * dx + dy * dy < 100) return;
    aim = atan2(dy, dx);
    repaint.value++;
  }

  void _nudge(double da) {
    if (!_mine) return;
    aim += da;
    repaint.value++;
  }

  Future<void> _confirmExit() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => Directionality(
        textDirection: gDir,
        child: AlertDialog(
          backgroundColor: gPanel,
          title: const Text('خروج از بازی؟', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
          content: const Text('اگر خارج شوید بازی برای شما تمام می‌شود.', style: TextStyle(color: gMuted)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('ماندن')),
            TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('خروج', style: TextStyle(color: gGold))),
          ],
        ),
      ),
    );
    if (ok == true && mounted) Navigator.of(context).maybePop();
  }

  Widget _hud() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
      child: Row(
        children: [
          for (var i = 0; i < n; i++)
            Expanded(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 3),
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
                decoration: BoxDecoration(
                  color: turn == i && phase != 'over' ? Colors.white12 : Colors.black26,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: turn == i && phase != 'over' ? gGold : GgPrefs.palette[cfg.players[i].col.clamp(0, GgPrefs.palette.length - 1)].withOpacity(.6), width: turn == i && phase != 'over' ? 2.2 : 1.2),
                ),
                child: Column(
                  children: [
                    Text(
                      cfg.players[i].name + (cfg.players[i].bot ? ' 🤖' : (conn[i] ? '' : ' ⚠')),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: i == me ? gGold : Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
                    ),
                    const SizedBox(height: 2),
                    Text(wFa(scores[i]), style: const TextStyle(color: gTeal, fontWeight: FontWeight.w900, fontSize: 18)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _powerBar() {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: LayoutBuilder(
        builder: (ctx, cs) {
          final w = cs.maxWidth;
          void setP(Offset l) {
            setState(() => power = (l.dx / w).clamp(0.0, 1.0).toDouble());
            repaint.value++;
          }

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (d) {
              if (_mine) setP(d.localPosition);
            },
            onHorizontalDragUpdate: (d) {
              if (_mine) setP(d.localPosition);
            },
            onHorizontalDragEnd: (_) => _fire(power),
            onHorizontalDragCancel: () => setState(() => power = 0),
            child: Container(
              height: 48,
              decoration: BoxDecoration(color: Colors.black38, borderRadius: BorderRadius.circular(24), border: Border.all(color: _mine ? gGold : gLine, width: 1.6)),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                children: [
                  FractionallySizedBox(
                    widthFactor: power,
                    alignment: Alignment.centerLeft,
                    child: Container(decoration: const BoxDecoration(gradient: LinearGradient(colors: <Color>[Color(0xff29e0ad), Color(0xffffd36a), Color(0xffff5d73)]))),
                  ),
                  Center(
                    child: Text(
                      _mine ? (power > .02 ? '${wFa((power * 100).round())}٪ · رها کنید تا بزنید' : 'برای ضربه، این نوار را بکشید و رها کنید') : (phase == 'roll' ? 'توپ‌ها در حرکت‌اند…' : (pending ? 'در حال ارسال ضربه…' : 'نوبت «${cfg.players[turn].name}»')),
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5, shadows: <Shadow>[Shadow(color: Colors.black87, blurRadius: 4)]),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _overlay() {
    final rk = _ranking;
    final mx = scores.reduce(max);
    return Positioned.fill(
      child: Container(
        color: Colors.black54,
        alignment: Alignment.center,
        child: Container(
          margin: const EdgeInsets.all(24),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(20), border: Border.all(color: gGold, width: 1.5)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(scores[me] == mx && mx > 0 ? '🏆 شما بردید!' : 'پایان بازی', style: const TextStyle(color: gGold, fontSize: 22, fontWeight: FontWeight.w900)),
              const SizedBox(height: 12),
              for (var i = 0; i < rk.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Text(wFa(i + 1), style: const TextStyle(color: gMuted, fontWeight: FontWeight.w900)),
                      const SizedBox(width: 10),
                      CircleAvatar(radius: 8, backgroundColor: GgPrefs.palette[cfg.players[rk[i]].col.clamp(0, GgPrefs.palette.length - 1)]),
                      const SizedBox(width: 8),
                      Expanded(child: Text(cfg.players[rk[i]].name, style: TextStyle(color: rk[i] == me ? gGold : Colors.white, fontWeight: FontWeight.w800))),
                      Text(wFa(scores[rk[i]]), style: const TextStyle(color: gTeal, fontWeight: FontWeight.w900, fontSize: 17)),
                    ],
                  ),
                ),
              if (_reward > 0) ...[
                const SizedBox(height: 10),
                Text('+${wFa(_reward)} 🪙 سکه', style: const TextStyle(color: gTeal, fontSize: 16, fontWeight: FontWeight.w900)),
              ],
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: gGold, foregroundColor: gBg, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                  onPressed: () => Navigator.of(context).maybePop(),
                  child: const Text('بازگشت', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final secsLeft = max(0, (_turnSecs - _turnT).ceil());
    final showClock = !cfg.solo && phase == 'aim' && !cfg.players[turn].bot;
    return Directionality(
      textDirection: gDir,
      child: Scaffold(
        backgroundColor: gBg,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 2, 4, 0),
                child: Row(
                  children: [
                    IconButton(icon: const Icon(Icons.close_rounded, color: Colors.white70), onPressed: _confirmExit),
                    const Expanded(child: Text('🎱 بیلیارد', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17))),
                    if (showClock)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Text('⏱ ${wFa(secsLeft)}', style: TextStyle(color: secsLeft <= 8 ? const Color(0xffff5d73) : gMuted, fontWeight: FontWeight.w900)),
                      ),
                    IconButton(
                      icon: const Icon(Icons.tune_rounded, color: gGold),
                      onPressed: () => showGgSettings(context, 'billiards').then((_) {
                        if (mounted) setState(() {});
                        repaint.value++;
                      }),
                    ),
                  ],
                ),
              ),
              _hud(),
              Expanded(
                child: LayoutBuilder(
                  builder: (ctx, cs) {
                    _sc = min(cs.maxWidth / (_tw + _rail * 2), cs.maxHeight / (_th + _rail * 2));
                    _ox = (cs.maxWidth - (_tw + _rail * 2) * _sc) / 2;
                    _oy = (cs.maxHeight - (_th + _rail * 2) * _sc) / 2;
                    return Stack(
                      children: [
                        Positioned.fill(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTapDown: (d) => _aimAt(d.localPosition),
                            onPanStart: (d) => _aimAt(d.localPosition),
                            onPanUpdate: (d) => _aimAt(d.localPosition),
                            child: RepaintBoundary(child: CustomPaint(painter: _TablePainter(this), size: Size.infinite)),
                          ),
                        ),
                        if (_msgT > 0 && _msg.isNotEmpty)
                          Positioned(
                            top: 6,
                            left: 12,
                            right: 12,
                            child: IgnorePointer(
                              child: Center(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                  decoration: BoxDecoration(color: Colors.black.withOpacity(.65), borderRadius: BorderRadius.circular(14)),
                                  child: Text(_msg, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13, height: 1.6)),
                                ),
                              ),
                            ),
                          ),
                        if (_netMsg.isNotEmpty) Positioned(bottom: 2, left: 0, right: 0, child: Center(child: Text(_netMsg, style: const TextStyle(color: gGold, fontSize: 12)))),
                        if (phase == 'over') _overlay(),
                      ],
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                child: Row(
                  children: [
                    _HoldBtn(icon: Icons.rotate_left_rounded, on: () => _nudge(-.006)),
                    const SizedBox(width: 8),
                    Expanded(child: _powerBar()),
                    const SizedBox(width: 8),
                    _HoldBtn(icon: Icons.rotate_right_rounded, on: () => _nudge(.006)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// دکمه‌ای که تا وقتی نگه داشته شود تکرار می‌شود (برای تنظیم دقیق زاویه)
class _HoldBtn extends StatefulWidget {
  const _HoldBtn({required this.icon, required this.on});
  final IconData icon;
  final VoidCallback on;

  @override
  State<_HoldBtn> createState() => _HoldBtnState();
}

class _HoldBtnState extends State<_HoldBtn> {
  Timer? _t;

  void _stop() {
    _t?.cancel();
    _t = null;
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) {
        widget.on();
        _stop();
        _t = Timer.periodic(const Duration(milliseconds: 45), (_) => widget.on());
      },
      onPointerUp: (_) => _stop(),
      onPointerCancel: (_) => _stop(),
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(shape: BoxShape.circle, color: gPanel, border: Border.all(color: gLine)),
        child: Icon(widget.icon, color: gGold),
      ),
    );
  }
}

// ----------------------------------------------------------------------------
// نقاشی میز
class _TablePainter extends CustomPainter {
  _TablePainter(this.s) : super(repaint: s.repaint);
  final _GgBilliardsPageState s;

  static final Map<int, TextPainter> _tp = <int, TextPainter>{};

  static TextPainter _num(int id) {
    return _tp.putIfAbsent(id, () {
      final t = TextPainter(
        text: TextSpan(text: '$id', style: TextStyle(color: id == 8 ? Colors.white : Colors.black87, fontSize: 8, fontWeight: FontWeight.w900)),
        textDirection: TextDirection.ltr,
      )..layout();
      return t;
    });
  }

  @override
  void paint(Canvas c, Size size) {
    final th = GgPrefs.blThemes[s.pr.blTheme.clamp(0, GgPrefs.blThemes.length - 1)];
    c.save();
    c.translate(s._ox, s._oy);
    c.scale(s._sc);
    c.translate(_rail, _rail);

    // لبه‌ی چوبی
    final rail = RRect.fromRectAndRadius(const Rect.fromLTWH(-_rail, -_rail, _tw + _rail * 2, _th + _rail * 2), const Radius.circular(22));
    c.drawRRect(rail, Paint()..color = th[2]);
    c.drawRRect(rail.deflate(2), Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = Colors.white24);
    // نشانه‌های لبه
    final dot = Paint()..color = Colors.white54;
    for (var i = 1; i < 4; i++) {
      c.drawCircle(Offset(_tw * i / 4, -_rail / 2), 2.2, dot);
      c.drawCircle(Offset(_tw * i / 4, _th + _rail / 2), 2.2, dot);
    }
    for (var i = 1; i < 8; i++) {
      if (i == 4) continue;
      c.drawCircle(Offset(-_rail / 2, _th * i / 8), 2.2, dot);
      c.drawCircle(Offset(_tw + _rail / 2, _th * i / 8), 2.2, dot);
    }

    // پارچه
    const felt = Rect.fromLTWH(0, 0, _tw, _th);
    c.drawRect(
      felt,
      Paint()..shader = RadialGradient(center: Alignment.center, radius: .95, colors: <Color>[th[0], th[1]]).createShader(felt),
    );
    c.drawRect(felt, Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = th[1]);
    // خط و نقطه‌ی شروع
    final line = Paint()..color = Colors.white24..strokeWidth = 1;
    c.drawLine(Offset(0, _head.dy + _r + 6), Offset(_tw, _head.dy + _r + 6), line);
    c.drawCircle(Offset(_head.dx, _head.dy), 2, Paint()..color = Colors.white30);
    c.drawCircle(const Offset(150, 175), 2, Paint()..color = Colors.white30);

    // جیب‌ها
    for (var k = 0; k < _pk.length; k++) {
      c.drawCircle(_pk[k], _pkR[k], Paint()..color = const Color(0xff050505));
      c.drawCircle(_pk[k], _pkR[k], Paint()..style = PaintingStyle.stroke..strokeWidth = 2.5..color = Colors.black54);
    }

    // راهنمای هدف‌گیری
    final mine = s._mine;
    if (mine && s.pr.blAim && !s.balls[0].out) _guide(c);

    // توپ‌ها
    for (final b in s.balls) {
      if (b.out) continue;
      _ball(c, b);
    }

    // چوب
    if (mine && !s.balls[0].out) _cue(c);

    c.restore();
  }

  void _guide(Canvas c) {
    final cue = s.balls[0];
    final dx = cos(s.aim), dy = sin(s.aim);
    var t = 1e9;
    _B? hit;
    for (final b in s.balls) {
      if (b.id == 0 || b.out) continue;
      final px = cue.x - b.x, py = cue.y - b.y;
      final bb = px * dx + py * dy;
      final cc = px * px + py * py - 4 * _r * _r;
      final disc = bb * bb - cc;
      if (disc < 0) continue;
      final tt = -bb - sqrt(disc);
      if (tt > 0 && tt < t) {
        t = tt;
        hit = b;
      }
    }
    if (dx > 1e-9) {
      t = min(t, (_tw - _r - cue.x) / dx);
    } else if (dx < -1e-9) {
      t = min(t, (_r - cue.x) / dx);
    }
    if (dy > 1e-9) {
      t = min(t, (_th - _r - cue.y) / dy);
    } else if (dy < -1e-9) {
      t = min(t, (_r - cue.y) / dy);
    }
    if (t < 0) return;
    final end = Offset(cue.x + dx * t, cue.y + dy * t);
    final p = Paint()
      ..color = Colors.white.withOpacity(.6)
      ..strokeWidth = 1.4;
    // خط‌چین
    var d = _r + 2.0;
    while (d < t) {
      final e = min(d + 7, t);
      c.drawLine(Offset(cue.x + dx * d, cue.y + dy * d), Offset(cue.x + dx * e, cue.y + dy * e), p);
      d += 13;
    }
    c.drawCircle(end, _r, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.4..color = Colors.white.withOpacity(.85));
    if (hit != null) {
      final ax = hit.x - end.dx, ay = hit.y - end.dy;
      final l = sqrt(ax * ax + ay * ay);
      if (l > 0) {
        c.drawLine(Offset(hit.x, hit.y), Offset(hit.x + ax / l * 55, hit.y + ay / l * 55), Paint()..color = gGold..strokeWidth = 1.8..strokeCap = StrokeCap.round);
      }
    }
  }

  void _cue(Canvas c) {
    final cue = s.balls[0];
    final dx = cos(s.aim), dy = sin(s.aim);
    final pull = s.power * 55;
    final gap = _r + 5 + pull;
    final tip = Offset(cue.x - dx * gap, cue.y - dy * gap);
    final butt = Offset(cue.x - dx * (gap + 230), cue.y - dy * (gap + 230));
    final mid = Offset(cue.x - dx * (gap + 8), cue.y - dy * (gap + 8));
    final col = GgPrefs.palette[s.pr.blCue.clamp(0, GgPrefs.palette.length - 1)];
    c.drawLine(butt, tip, Paint()..color = const Color(0xffc99a5b)..strokeWidth = 5.5..strokeCap = StrokeCap.round);
    c.drawLine(Offset(cue.x - dx * (gap + 150), cue.y - dy * (gap + 150)), butt, Paint()..color = col..strokeWidth = 6.5..strokeCap = StrokeCap.round);
    c.drawLine(tip, mid, Paint()..color = const Color(0xff7ad0ff)..strokeWidth = 5.5..strokeCap = StrokeCap.butt);
  }

  void _ball(Canvas c, _B b) {
    final o = Offset(b.x, b.y);
    c.drawCircle(o + const Offset(2, 3), _r, Paint()..color = Colors.black.withOpacity(.28));
    final rect = Rect.fromCircle(center: o, radius: _r);
    final col = _ballCol[b.id];
    if (b.id == 9) {
      c.drawCircle(o, _r, Paint()..color = _ballCol[0]);
      c.save();
      c.clipPath(Path()..addOval(rect));
      c.drawRect(Rect.fromLTWH(b.x - _r, b.y - _r * .5, _r * 2, _r), Paint()..color = col);
      c.restore();
    } else {
      c.drawCircle(o, _r, Paint()..color = col);
    }
    // سایه‌روشن
    c.drawCircle(
      o,
      _r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-.4, -.45),
          radius: .95,
          colors: <Color>[Colors.white.withOpacity(b.id == 0 ? .0 : .35), Colors.transparent, Colors.black.withOpacity(.38)],
          stops: const <double>[0, .55, 1],
        ).createShader(rect),
    );
    if (b.id > 0) {
      c.drawCircle(o, _r * .52, Paint()..color = Colors.white);
      final tp = _num(b.id);
      tp.paint(c, o - Offset(tp.width / 2, tp.height / 2));
    }
    c.drawCircle(o + const Offset(-3, -3.2), 1.8, Paint()..color = Colors.white.withOpacity(.6));
  }

  @override
  bool shouldRepaint(covariant _TablePainter old) => true;
}
