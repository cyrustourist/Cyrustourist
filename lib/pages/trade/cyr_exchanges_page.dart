import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../groups/group_ui.dart';

class _Ex {
  const _Ex(this.name, this.sub, this.url, this.emoji);
  final String name;
  final String sub;
  final String url;
  final String emoji;
}

/// ۱۰ صرافی برتر + CoinMarketCap؛ همه داخل خود اپ باز می‌شوند (بدون پرش به مرورگر).
const List<_Ex> _exchanges = <_Ex>[
  _Ex('Binance', 'بزرگ‌ترین صرافی جهان از نظر حجم', 'https://www.binance.com', '🟡'),
  _Ex('Coinbase', 'صرافی معتبر آمریکایی', 'https://www.coinbase.com', '🔵'),
  _Ex('OKX', 'صرافی بین‌المللی با بازار گسترده', 'https://www.okx.com', '⚫'),
  _Ex('Bybit', 'صرافی پرحجم با معاملات آتی', 'https://www.bybit.com', '🟠'),
  _Ex('Bitget', 'صرافی و کپی‌ترید', 'https://www.bitget.com', '🟦'),
  _Ex('KuCoin', 'صرافی با ارزهای متنوع', 'https://www.kucoin.com', '🟢'),
  _Ex('Gate.io', 'صرافی با هزاران ارز', 'https://www.gate.io', '🔷'),
  _Ex('MEXC', 'صرافی با ارزهای تازه', 'https://www.mexc.com', '🟣'),
  _Ex('HTX', 'صرافی (هوبی سابق)', 'https://www.htx.com', '🔴'),
  _Ex('Kraken', 'صرافی قدیمی و امن', 'https://www.kraken.com', '🐙'),
];

const _Ex _cmc = _Ex('CoinMarketCap', 'قیمت، مارکت‌کپ و رتبهٔ همهٔ ارزها', 'https://coinmarketcap.com', '📊');

class CyrExchangesPage extends StatelessWidget {
  const CyrExchangesPage({super.key});

  void _open(BuildContext context, _Ex e) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _ExchangeWebPage(ex: e)));
  }

  Widget _tile(BuildContext context, _Ex e, {bool big = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _open(context, e),
        child: Container(
          padding: EdgeInsets.all(big ? 16 : 13),
          decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(18), border: Border.all(color: big ? gGold : gLine, width: big ? 1.6 : 1)),
          child: Row(children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: gGold.withValues(alpha: 0.12), shape: BoxShape.circle),
              child: Text(e.emoji, style: const TextStyle(fontSize: 22)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(e.name, textDirection: TextDirection.ltr, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
                const SizedBox(height: 2),
                Text(e.sub, style: const TextStyle(color: gMuted, fontSize: 12)),
              ]),
            ),
            Icon(gDir == TextDirection.rtl ? Icons.chevron_left_rounded : Icons.chevron_right_rounded, color: gGold),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: gDir,
      child: Scaffold(
        backgroundColor: gBg,
        appBar: AppBar(
          backgroundColor: gPanel,
          foregroundColor: Colors.white,
          elevation: 0,
          title: const Text('صرافی‌ها و CoinMarketCap', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
            children: [
              _tile(context, _cmc, big: true),
              const Padding(
                padding: EdgeInsets.fromLTRB(4, 6, 4, 10),
                child: Text('۱۰ صرافی برتر', style: TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 14)),
              ),
              for (final e in _exchanges) _tile(context, e),
              const SizedBox(height: 6),
              const Text(
                'این صفحه فقط برای آشنایی و پایش بازار است. سکهٔ CYR آموزشی است و به این صرافی‌ها وصل نیست. قبل از هر معامله واقعی، قوانین و ریسک را خودتان بررسی کنید.',
                textAlign: TextAlign.center,
                style: TextStyle(color: gMuted, fontSize: 11.5, height: 1.7),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExchangeWebPage extends StatefulWidget {
  const _ExchangeWebPage({required this.ex});
  final _Ex ex;

  @override
  State<_ExchangeWebPage> createState() => _ExchangeWebPageState();
}

class _ExchangeWebPageState extends State<_ExchangeWebPage> {
  late final WebViewController _c;
  int _progress = 0;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
        onWebResourceError: (e) {
          if (e.isForMainFrame == true && mounted) setState(() => _failed = true);
        },
      ))
      ..loadRequest(Uri.parse(widget.ex.url));
  }

  Future<void> _browser() async {
    try {
      await launchUrl(Uri.parse(widget.ex.url), mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: gBg,
      appBar: AppBar(
        backgroundColor: gPanel,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(widget.ex.name, textDirection: TextDirection.ltr, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        actions: [
          IconButton(
            tooltip: 'بارگذاری دوباره',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () {
              setState(() => _failed = false);
              _c.reload();
            },
          ),
          IconButton(tooltip: 'باز کردن در مرورگر', icon: const Icon(Icons.open_in_browser_rounded), onPressed: _browser),
        ],
        bottom: _progress < 100 && !_failed
            ? PreferredSize(
                preferredSize: const Size.fromHeight(3),
                child: LinearProgressIndicator(value: _progress / 100, minHeight: 3, color: gGold, backgroundColor: gLine),
              )
            : null,
      ),
      body: _failed
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text('این سایت باز نشد. اینترنت (یا فیلترشکن) را بررسی کنید.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, height: 1.8)),
                  const SizedBox(height: 12),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: gGold, foregroundColor: const Color(0xff1a1300)),
                    onPressed: () {
                      setState(() => _failed = false);
                      _c.loadRequest(Uri.parse(widget.ex.url));
                    },
                    child: const Text('تلاش دوباره', style: TextStyle(fontWeight: FontWeight.w900)),
                  ),
                  TextButton(onPressed: _browser, child: const Text('باز کردن در مرورگر', style: TextStyle(color: gGold))),
                ]),
              ),
            )
          : WebViewWidget(controller: _c),
    );
  }
}
