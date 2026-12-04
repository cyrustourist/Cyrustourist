import 'dart:async';

import 'package:flutter/material.dart';

import 'game_api.dart';
import 'game_p2p.dart';
import 'game_texts.dart';
import 'html_coin_game_page.dart';
import 'pool_link.dart';

/// بیلیارد آنلاین (۸ توپ / اسنوکر، یک‌به‌یک).
/// ورکر فقط حریف را پیدا می‌کند و پیام‌های اولیهٔ اتصال را جابه‌جا می‌کند؛
/// بعد از وصل شدن، همهٔ ضربه‌ها مستقیم بین دو گوشی (WebRTC) می‌رود و درخواستی به ورکر نمی‌رود.
class PoolOnlinePage extends StatefulWidget {
  const PoolOnlinePage({super.key, required this.sn});

  final bool sn;

  @override
  State<PoolOnlinePage> createState() => _PoolOnlinePageState();
}

class _PoolOnlinePageState extends State<PoolOnlinePage> {
  String _stage = 'search'; // search | connect | fail
  String _err = '';
  String _roomId = '';
  int _mark = 1;
  int _version = 0;
  List<String> _names = <String>['', ''];
  Timer? _poll;
  Timer? _timeout;
  GameP2p? _p2p;
  bool _polling = false;
  bool _handed = false;

  String get _kind => widget.sn ? 'snooker' : 'pool8';

  String _tx(String fa, String en) => GameT.fa ? fa : en;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _timeout?.cancel();
    if (!_handed) {
      _p2p?.close();
      // اتاق منتظر پاک می‌شود (بدون سکه و بدون ضرر برای کسی)
      if (_roomId.isNotEmpty) GameApi.post('/api/game/resign', <String, dynamic>{'room_id': _roomId});
    }
    super.dispose();
  }

  void _fail(String msg) {
    if (!mounted) return;
    _poll?.cancel();
    _timeout?.cancel();
    _p2p?.close();
    _p2p = null;
    if (_roomId.isNotEmpty) GameApi.post('/api/game/resign', <String, dynamic>{'room_id': _roomId});
    _roomId = '';
    setState(() {
      _stage = 'fail';
      _err = msg;
    });
  }

  Future<void> _start() async {
    _poll?.cancel();
    _timeout?.cancel();
    _p2p?.close();
    _p2p = null;
    _roomId = '';
    setState(() {
      _stage = 'search';
      _err = '';
    });
    final j = await GameApi.post('/api/game/quick', <String, dynamic>{'game': _kind});
    if (!mounted) return;
    if (j == null) {
      _fail(GameT.t('net_err'));
      return;
    }
    if (j['success'] != true || j['room'] is! Map) {
      final e = j['error'];
      _fail(e == 'not_registered' || e == 'no_name' || e == 'auth_required'
          ? GameT.t('need_profile')
          : (e == 'disabled' ? '${j['message'] ?? GameT.t('disabled')}' : GameT.t('net_err')));
      return;
    }
    _applyRoom(Map<String, dynamic>.from(j['room'] as Map));
    if (_stage == 'search') _poll = Timer.periodic(const Duration(seconds: 2), (_) => _pollTick());
  }

  void _applyRoom(Map<String, dynamic> r) {
    _roomId = '${r['id']}';
    _mark = (r['my_mark'] as num?)?.toInt() ?? 1;
    _version = (r['version'] as num?)?.toInt() ?? 0;
    final host = r['host'] is Map ? '${(r['host'] as Map)['name']}' : '';
    final guest = r['guest'] is Map ? '${(r['guest'] as Map)['name']}' : '';
    _names = <String>[host.isEmpty ? _tx('بازیکن ۱', 'Player 1') : host, guest.isEmpty ? _tx('بازیکن ۲', 'Player 2') : guest];
    if ('${r['status']}' == 'playing' && _stage == 'search') _connectP2p();
  }

  Future<void> _pollTick() async {
    if (!mounted || _polling || _roomId.isEmpty || _stage != 'search') return;
    _polling = true;
    try {
      final j = await GameApi.get('/api/game/state', <String, String>{'room_id': _roomId, 'since': '$_version'});
      if (!mounted || j == null) return;
      if (j['success'] != true) {
        if (j['error'] == 'room_gone') _fail(GameT.t('net_err'));
        return;
      }
      if (j['changed'] == true && j['room'] is Map) _applyRoom(Map<String, dynamic>.from(j['room'] as Map));
    } finally {
      _polling = false;
    }
  }

  void _connectP2p() {
    setState(() => _stage = 'connect');
    _poll?.cancel();
    final link = PoolLink(roomId: _roomId, me: _mark - 1, names: _names, sn: widget.sn);
    final p = GameP2p(
      roomId: _roomId,
      isHost: _mark == 1,
      onConfirmed: () => _onOk(link),
      onMessage: link.deliver,
      onClosed: link.markLost,
    );
    link.p2p = p;
    _p2p = p;
    p.start();
    _timeout?.cancel();
    _timeout = Timer(const Duration(seconds: 25), () {
      if (_stage == 'connect' && !_handed) _fail(_tx('اتصال مستقیم به حریف برقرار نشد. دوباره تلاش کنید.', 'Could not connect to the opponent. Try again.'));
    });
  }

  void _onOk(PoolLink link) {
    if (!mounted || _handed) return;
    _handed = true;
    _timeout?.cancel();
    Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
      builder: (_) => HtmlCoinGamePage(
        asset: 'assets/games/pool.html',
        titleFa: 'بیلیارد سایروس',
        titleEn: 'Cyrus Pool',
        prefKey: 'pl',
        bg: const Color(0xFF07101F),
        barColor: const Color(0xFF12256A),
        dailyCap: 200,
        online: link,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final searching = _stage == 'search';
    final connecting = _stage == 'connect';
    final title = widget.sn ? _tx('اسنوکر آنلاین', 'Online Snooker') : _tx('۸ توپ آنلاین', 'Online 8-Ball');
    final opp = _names[1 - (_mark - 1)];
    return Directionality(
      textDirection: GameT.fa ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: const Color(0xFF07101F),
        appBar: AppBar(backgroundColor: const Color(0xFF12256A), foregroundColor: Colors.white, title: Text('🎱 $title')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (searching || connecting) const SizedBox(width: 56, height: 56, child: CircularProgressIndicator(color: Color(0xFFE8BB55), strokeWidth: 5)),
                if (_stage == 'fail') const Icon(Icons.wifi_off_rounded, color: Color(0xFFFF8A8A), size: 56),
                const SizedBox(height: 22),
                Text(
                  searching
                      ? _tx('در حال پیدا کردن حریف…', 'Looking for an opponent…')
                      : connecting
                          ? _tx('حریف پیدا شد: $opp\nدر حال اتصال مستقیم…', 'Opponent found: $opp\nConnecting directly…')
                          : _err,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800, height: 1.7),
                ),
                const SizedBox(height: 8),
                Text(
                  _tx('ضربه‌ها مستقیم بین دو گوشی می‌رود و برای برد آنلاین سکه‌ای داده نمی‌شود؛ فقط برد و باخت ثبت می‌شود.', 'Shots go directly between the two phones. Online wins record wins/losses only (no coins).'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white54, fontSize: 12, height: 1.6),
                ),
                const SizedBox(height: 26),
                if (_stage == 'fail')
                  ElevatedButton.icon(
                    onPressed: _start,
                    icon: const Icon(Icons.refresh_rounded),
                    label: Text(_tx('تلاش دوباره', 'Try again')),
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF17A673), foregroundColor: Colors.white),
                  ),
                TextButton(onPressed: () => Navigator.of(context).maybePop(), child: Text(searching || connecting ? GameT.t('cancel') : GameT.t('back'), style: const TextStyle(color: Colors.white70))),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
