import 'game_p2p.dart';

/// پل بین کانال مستقیم WebRTC (گوشی‌به‌گوشی) و صفحهٔ بیلیارد (WebView).
/// پیام‌های رسیده قبل از آماده شدن صفحه نگه داشته می‌شوند و بعد تحویل داده می‌شوند.
class PoolLink {
  PoolLink({required this.roomId, required this.me, required this.names, required this.sn});

  final String roomId;

  /// شمارهٔ این بازیکن: ۰ = میزبان، ۱ = مهمان
  final int me;

  /// نام‌ها به ترتیب [میزبان، مهمان]
  final List<String> names;

  /// true = اسنوکر، false = ۸ توپ
  final bool sn;

  GameP2p? p2p;
  bool lost = false;
  void Function(Map<String, dynamic> m)? _onGame;
  void Function()? _onLost;
  final List<Map<String, dynamic>> _buf = <Map<String, dynamic>>[];

  void deliver(Map<String, dynamic> m) {
    final f = _onGame;
    if (f == null) {
      if (_buf.length < 60) _buf.add(m);
    } else {
      f(m);
    }
  }

  void markLost() {
    lost = true;
    _onLost?.call();
  }

  /// صفحهٔ بازی آماده است: پیام‌های نگه‌داشته‌شده تحویل داده می‌شود.
  void attach(void Function(Map<String, dynamic> m) onGame, void Function() onLost) {
    _onGame = onGame;
    _onLost = onLost;
    final b = List<Map<String, dynamic>>.from(_buf);
    _buf.clear();
    for (final m in b) {
      onGame(m);
    }
    if (lost) onLost();
  }

  bool send(Map<String, dynamic> m) => p2p?.send(m) ?? false;

  Future<void> close() async {
    final p = p2p;
    p2p = null;
    _onGame = null;
    _onLost = null;
    await p?.close();
  }
}
