import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'game_economy.dart';
import 'game_texts.dart';

/// بازی ادابازی (Pantomime) سایروس (کاملاً آفلاین): صفحهٔ HTML داخل خود برنامه باز می‌شود.
/// فایل بازی: assets/games/pantomime.html
class PantomimePage extends StatefulWidget {
  const PantomimePage({super.key});

  @override
  State<PantomimePage> createState() => _PantomimePageState();
}

class _PantomimePageState extends State<PantomimePage> {
  static const Color _bg = Color(0xFF0E1A2B);
  late final WebViewController _c;

  static const int _comebackCost = 100; // سکهٔ CYR برای برگشت به بازی ۳۰ امتیازی

  /// پیام‌های بازی: back = پرداخت برای برگشت، exit = بستن بازی
  Future<void> _fromWeb(String raw) async {
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      switch ('${m['a']}') {
        case 'back':
          final id = (m['id'] as num).toInt();
          var ok = false;
          try {
            ok = await GameEconomy.pay(context, _comebackCost, 'برگشت به بازی');
          } finally {
            await _c.runJavaScript('window.__backRes($id,$ok)');
          }
          break;
        case 'exit':
          if (mounted) Navigator.of(context).pop();
          break;
      }
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    _c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(_bg)
      ..addJavaScriptChannel('Eco', onMessageReceived: (m) => _fromWeb(m.message))
      ..loadFlutterAsset('assets/games/pantomime.html');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: const Color(0xFF15263D),
        foregroundColor: Colors.white,
        title: Text(GameT.fa ? 'ادابازی سایروس' : 'Cyrus Pantomime'),
      ),
      body: SafeArea(child: WebViewWidget(controller: _c)),
    );
  }
}
