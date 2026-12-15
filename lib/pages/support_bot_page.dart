import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/api_config.dart';

/// «دستیار هوشمند پشتیبانی» — چت پاسخ‌گو (مثل ChatGPT) متصل به ورکر: POST /api/bot/chat
/// - قیمت سکه، شمارهٔ کارت مدیر، مراحل خرید، کد معرف و … را از اعداد زندهٔ سرور می‌گیرد.
/// - نیازی به ورود یا پازل ندارد؛ برای پیگیری واریز، کاربر به پشتیبانی انسانی ارجاع می‌شود.
/// - فقط به dart:io و پکیج‌های موجود در پروژه (url_launcher) وابسته است.
class SupportBotPage extends StatefulWidget {
  const SupportBotPage({super.key});

  @override
  State<SupportBotPage> createState() => _SupportBotPageState();
}

class _BotMsg {
  _BotMsg(this.fromBot, this.text);
  final bool fromBot;
  final String text;
}

class _SupportBotPageState extends State<SupportBotPage> {
  static const Color _bg = Color(0xff06121d);
  static const Color _panel = Color(0xff0b2636);
  static const Color _panelLight = Color(0xff10394c);
  static const Color _gold = Color(0xffffd36a);
  static const Color _line = Color(0xff1d3a4d);

  static const String _font = 'Vazirmatn';

  final List<_BotMsg> _msgs = <_BotMsg>[];
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();
  List<String> _chips = <String>[
    'قیمت سکه چند است؟',
    'کجا واریز کنم؟',
    'مراحل خرید سکه',
    'بعد از واریز چه کنم؟',
    'سکه CYR چیست؟',
  ];
  String _phone = '09153448818';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _msgs.add(_BotMsg(
      true,
      'سلام! 👋 من دستیار هوشمند پشتیبانی سایروس توریست هستم. دربارهٔ قیمت و خرید سکه CYR، نحوهٔ واریز، کد معرف و بازی‌ها بپرسید.',
    ));
    _loadConfig();
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<Map<String, dynamic>?> _request(String method, String path, [Map<String, dynamic>? body]) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = method == 'POST'
          ? await client.postUrl(ApiConfig.uri(path))
          : await client.getUrl(ApiConfig.uri(path));
      req.headers.set('Accept', 'application/json');
      if (body != null) {
        req.headers.set('Content-Type', 'application/json; charset=utf-8');
        req.add(utf8.encode(jsonEncode(body)));
      }
      final res = await req.close().timeout(const Duration(seconds: 25));
      final text = await res.transform(utf8.decoder).join();
      final j = jsonDecode(text);
      return j is Map<String, dynamic> ? j : null;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _loadConfig() async {
    final j = await _request('GET', '/api/bot/config');
    if (!mounted || j == null || j['success'] != true) return;
    setState(() {
      final s = j['suggestions'];
      if (s is List && s.isNotEmpty) _chips = s.map((e) => '$e').take(6).toList();
      final c = j['contact'];
      if (c is Map && c['phone'] is String && (c['phone'] as String).isNotEmpty) _phone = c['phone'] as String;
    });
  }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _input.text).trim();
    if (text.isEmpty || _busy) return;
    final history = _msgs
        .skip(1) // سلام اولیهٔ محلی
        .toList()
        .reversed
        .take(8)
        .toList()
        .reversed
        .map((m) => <String, String>{'role': m.fromBot ? 'bot' : 'user', 'text': m.text})
        .toList();
    setState(() {
      _msgs.add(_BotMsg(false, text));
      _input.clear();
      _busy = true;
    });
    _toBottom();

    final j = await _request('POST', '/api/bot/chat', <String, dynamic>{'message': text, 'history': history});
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (j != null && j['success'] == true && j['reply'] is String) {
        _msgs.add(_BotMsg(true, j['reply'] as String));
        final s = j['suggestions'];
        if (s is List) _chips = s.map((e) => '$e').take(5).toList();
      } else {
        var m = (j != null && j['message'] is String) ? j['message'] as String : 'اتصال برقرار نشد. اینترنت خود را بررسی کنید و دوباره تلاش کنید.';
        if (m.toLowerCase().contains('endpoint not found')) m = 'دستیار هوشمند هنوز روی سرور فعال نشده است. لطفاً کمی بعد دوباره تلاش کنید.';
        _msgs.add(_BotMsg(true, m));
      }
    });
    _toBottom();
  }

  Future<void> _call() async {
    try {
      await launchUrl(Uri.parse('tel:$_phone'), mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  Future<void> _copy(String digits) async {
    await Clipboard.setData(ClipboardData(text: digits));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('شمارهٔ کارت کپی شد ✓', textDirection: TextDirection.rtl), duration: Duration(seconds: 2)),
    );
  }

  // شمارهٔ کارت ۱۶رقمی داخل پاسخ را پیدا می‌کند تا دکمهٔ «کپی» بگیرد
  static final RegExp _cardRx = RegExp(r'\b\d{4}[ -]\d{4}[ -]\d{4}[ -]\d{4}\b|\b\d{16}\b');

  Widget _bubble(_BotMsg m) {
    final isBot = m.fromBot;
    final card = isBot ? _cardRx.firstMatch(m.text) : null;
    final maxW = MediaQuery.of(context).size.width * 0.84;
    return Align(
      alignment: isBot ? Alignment.centerLeft : Alignment.centerRight,
      child: Container(
        constraints: BoxConstraints(maxWidth: maxW),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
        decoration: BoxDecoration(
          color: isBot ? _panel : _gold,
          border: isBot ? Border.all(color: _line) : null,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(isBot ? 4 : 16),
            bottomRight: Radius.circular(isBot ? 16 : 4),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            SelectableText(
              m.text,
              textDirection: TextDirection.rtl,
              style: TextStyle(
                color: isBot ? const Color(0xffeaf4f8) : const Color(0xff241a00),
                fontSize: 14.5,
                height: 1.8,
              ),
            ),
            if (card != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: OutlinedButton.icon(
                  onPressed: () => _copy(card.group(0)!.replaceAll(RegExp(r'\D'), '')),
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: const Text('کپی شمارهٔ کارت'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _gold,
                    side: const BorderSide(color: _gold),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _typing() {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: _panel,
          border: Border.all(color: _line),
          borderRadius: BorderRadius.circular(16),
        ),
        child: const SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2, color: _gold),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Theme(
        data: base.copyWith(
          textTheme: base.textTheme.apply(fontFamily: _font),
          primaryTextTheme: base.primaryTextTheme.apply(fontFamily: _font),
        ),
        child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: _panel,
          foregroundColor: Colors.white,
          elevation: 0,
          titleSpacing: 0,
          title: const Row(
            children: [
              CircleAvatar(radius: 17, backgroundColor: _gold, child: Text('🧭', style: TextStyle(fontSize: 18))),
              SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('دستیار هوشمند پشتیبانی', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
                  Text('قیمت سکه · واریز · کد معرف', style: TextStyle(fontSize: 11.5, color: Color(0xff8fb0c0))),
                ],
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'تماس با پشتیبان انسانی',
              icon: const Icon(Icons.phone_in_talk_rounded, color: _gold),
              onPressed: _call,
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(12, 14, 12, 6),
                  itemCount: _msgs.length + (_busy ? 1 : 0),
                  itemBuilder: (_, i) => i < _msgs.length ? _bubble(_msgs[i]) : _typing(),
                ),
              ),
              SizedBox(
                height: 44,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  itemCount: _chips.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => Material(
                    color: _panelLight,
                    shape: const StadiumBorder(side: BorderSide(color: _gold, width: 1)),
                    child: InkWell(
                      customBorder: const StadiumBorder(),
                      onTap: _busy ? null : () => _send(_chips[i]),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Center(
                          child: Text(
                            _chips[i],
                            style: TextStyle(color: _busy ? const Color(0xff8fb0c0) : const Color(0xffffe39a), fontSize: 13.5, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Container(
                color: _panel,
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _input,
                        maxLength: 500,
                        minLines: 1,
                        maxLines: 4,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          counterText: '',
                          hintText: 'سؤال خود را بنویسید…',
                          hintStyle: const TextStyle(color: Color(0xff8fb0c0)),
                          filled: true,
                          fillColor: _bg,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: const BorderSide(color: _line),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: const BorderSide(color: _gold),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Material(
                      color: _busy ? _panelLight : _gold,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: _busy ? null : _send,
                        child: const Padding(
                          padding: EdgeInsets.all(12),
                          child: Icon(Icons.send_rounded, color: Color(0xff3b2a00), size: 22),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }
}
