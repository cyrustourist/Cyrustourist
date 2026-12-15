import 'package:flutter/material.dart';

import '../groups/group_ui.dart';
import 'cyr_candle_page.dart';

class _Term {
  const _Term(this.title, this.short, this.detail);
  final String title;
  final String short;
  final String detail;
}

const List<_Term> _terms = <_Term>[
  _Term('والت (Wallet)', 'کیف پول شخصی برای نگهداری ارزهای دیجیتال', 'والت در واقع «کلیدهای دسترسی» به دارایی تو را نگه می‌دارد، نه خود سکه‌ها را. دو نوع اصلی دارد: گرم (به اینترنت وصل است و برای استفاده‌ی روزمره راحت است) و سرد (آفلاین و امن‌تر برای نگهداری بلندمدت).\n\nمثال: ولت داخل همین بازی، موجودی CYR و شناسه یکتای تو را نشان می‌دهد.'),
  _Term('صرافی (Exchange)', 'مرکز مبادله، خرید و فروش ارزهای دیجیتال', 'در صرافی ارزها را با پول رایج یا با ارزهای دیگر معامله می‌کنی. صرافی‌ها دو دسته‌اند: متمرکز (CEX) که یک شرکت آن را اداره می‌کند و غیرمتمرکز (DEX) که با قرارداد هوشمند کار می‌کند.\n\nنکته: دارایی طولانی‌مدت را روی صرافی نگه نداری؛ کلید آن دست خودت نیست.'),
  _Term('کوین (Coin)', 'ارز دیجیتالی که شبکه اختصاصی خود را داشته باشد', 'کوین روی بلاکچین مخصوص خودش کار می‌کند و کارمزد شبکه هم معمولاً با همان پرداخت می‌شود.\n\nمثال: بیت‌کوین (BTC)، اتریوم (ETH)، ترون (TRX) و بایننس‌کوین (BNB).'),
  _Term('توکن (Token)', 'ارز دیجیتالی که شبکه اختصاصی ندارد و روی شبکه دیگری ساخته شده', 'توکن‌ها معمولاً با قرارداد هوشمند روی شبکه‌ای مثل اتریوم یا تون ساخته می‌شوند. ساخت توکن ساده‌تر از ساخت بلاکچین است، برای همین تعدادشان بسیار زیاد است.\n\nمثال: LINK روی شبکه اتریوم. سکه CYR هم در این بازی یک سکه‌ی اعتباری درون برنامه است.'),
  _Term('تکنیکال (Technical)', 'بررسی رفتار قیمت از روی تاریخچه آن با کمک نمودارها', 'تحلیل‌گر تکنیکال با شمع‌ها، حمایت و مقاومت، میانگین متحرک و اندیکاتورهایی مثل RSI حرکت بعدی قیمت را حدس می‌زند. هیچ تحلیلی تضمین نیست و فقط احتمال را بررسی می‌کند.\n\nدر بخش «بازار زنده» می‌توانی روی نمودار واقعی تمرین کنی.'),
  _Term('فاندامنتال (Fundamental)', 'ارزش‌گذاری بر اساس اطلاعات بنیادی پروژه', 'یعنی بررسی تیم سازنده، شرکای پروژه، قراردادها، کاربرد واقعی، تعداد کاربران و برنامه‌ی عرضه‌ی توکن. هدف این است که بفهمی پروژه واقعاً ارزش دارد یا فقط تبلیغ شده است.'),
  _Term('بولیش (Bullish)', 'بازار صعودی / گاوی', 'وقتی خریداران قوی‌ترند و قیمت‌ها بالا می‌روند. نماد آن گاو است چون گاو شاخش را بالا می‌برد.'),
  _Term('بیریش (Bearish)', 'بازار نزولی / خرسی', 'وقتی فروشندگان قوی‌ترند و قیمت‌ها پایین می‌آیند. نماد آن خرس است چون خرس با پنجه به پایین می‌زند.'),
  _Term('فومو (FOMO)', 'ترس از جا ماندن از رشد بازار', 'وقتی قیمت پرش می‌کند و همه می‌خرند، آدم می‌ترسد جا بماند و بدون تحلیل در بالاترین قیمت می‌خرد. یکی از رایج‌ترین دلایل ضرر مبتدی‌هاست.\n\nراه مقابله: قبل از خرید، حد ضرر و سناریو را بنویس.'),
  _Term('فود (FUD)', 'اخبار منفی غیررسمی و ناموثق که اغلب نادرست‌اند', 'گاهی برای ترساندن خریداران و پایین آوردن قیمت پخش می‌شود. قبل از واکنش، خبر را از منبع رسمی پروژه بررسی کن.'),
  _Term('جفت ارز (Pair)', 'ارز پایه معاملات', 'ETHUSDT یعنی ETH را با USDT معامله می‌کنی. ارز اول خریداری‌شونده و ارز دوم واحد قیمت‌گذاری است.'),
  _Term('مارکت کپ (Market Cap)', 'ارزش کل بازار یک رمزارز', 'از ضرب قیمت هر واحد در تعداد سکه‌های در گردش به دست می‌آید. قیمت پایین به معنای ارزان بودن نیست؛ مارکت کپ تصویر درست‌تری از اندازه‌ی پروژه می‌دهد.'),
  _Term('دامیننس (Dominance)', 'سهم یک رمزارز از کل مارکت کپ بازار', 'مثلاً دامیننس بیت‌کوین ۵۰٪ یعنی نصف ارزش کل بازار مربوط به BTC است. وقتی بالا می‌رود، معمولاً پول از آلت‌کوین‌ها به بیت‌کوین رفته است.'),
  _Term('پامپ (Pump)', 'رشد ناگهانی و سریع قیمت', 'گاهی طبیعی است و گاهی گروه‌هایی عمداً قیمت را بالا می‌برند تا بعد بفروشند. از خرید در اوج پامپ احتیاط کن.'),
  _Term('دامپ (Dump)', 'نزول ناگهانی و سریع قیمت', 'معمولاً بعد از پامپ یا خبر بد می‌آید. وقتی دامپ شروع می‌شود، حد ضرر جلوی ضرر بزرگ را می‌گیرد.'),
  _Term('فورک (Fork)', 'به‌روزرسانی یا انشعاب شبکه یک رمزارز', 'در سافت‌فورک قوانین سازگار با قبل عوض می‌شود و در هارد‌فورک شبکه به دو شاخه تقسیم می‌شود (مثل جدا شدن بیت‌کوین کش).'),
  _Term('ایردراپ (Airdrop)', 'توزیع رایگان توکن‌های یک پروژه', 'پروژه‌ها برای معرفی خود به کاربران فعال توکن رایگان می‌دهند. مراقب سایت‌های جعلی باش؛ هرگز عبارت بازیابی (Seed) را برای دریافت ایردراپ وارد نکن.'),
  _Term('دیفای (DeFi)', 'اقتصاد غیرمتمرکز', 'خدمات مالی مثل وام، تبادل و سود روی قرارداد هوشمند بدون بانک و واسطه انجام می‌شود. ریسک آن باگ قرارداد و هک است.'),
  _Term('ATH (All Time High)', 'بالاترین قیمت تاریخی', 'بالاترین قیمتی که یک رمزارز تا امروز دیده است. شکسته شدن ATH معمولاً توجه زیادی جلب می‌کند.'),
  _Term('ATL (All Time Low)', 'پایین‌ترین قیمت تاریخی', 'کمترین قیمتی که رمزارز تا امروز ثبت کرده است.'),
  _Term('ICO', 'فروش اولیه توکن‌های یک پروژه', 'پروژه مستقیم به عموم توکن می‌فروشد تا سرمایه جمع کند. چون نظارت کمی دارد، ریسک کلاهبرداری بالاست.'),
  _Term('IEO', 'فروش اولیه توکن توسط صرافی', 'صرافی پروژه را بررسی و فروش را برگزار می‌کند. معمولاً از ICO امن‌تر است، ولی بدون ریسک نیست.'),
  _Term('IDO', 'فروش اولیه توکن در صرافی غیرمتمرکز', 'فروش توکن روی یک DEX انجام می‌شود و هر کسی می‌تواند شرکت کند.'),
  _Term('NFT', 'توکن‌های منحصر به فرد و بی‌همتا', 'مثل یک اثر هنری یا سند، فقط یک نسخه دارد و هر کدام با دیگری فرق دارد؛ برخلاف بیت‌کوین که هر واحدش با واحد دیگر برابر است.'),
  _Term('سواپ (Swap)', 'تعویض یک توکن با یک یا چند توکن', 'مثلاً تعویض TON با USDT. در بخش «سواپ دمو» ولت می‌توانی بدون ریسک شبیه‌سازی کنی؛ کارمزد ۰٫۰۱٪ از خود CYR کسر می‌شود.'),
  _Term('استیک (Staking)', 'قفل کردن سکه برای گرفتن پاداش', 'سکه را مدتی قفل می‌کنی و پاداش می‌گیری. تا پایان مدت نمی‌توانی آن را خرج کنی، پس فقط مقداری را قفل کن که به آن نیاز نداری.'),
  _Term('استیبل‌کوین (Stablecoin)', 'ارز دیجیتالی با قیمت تقریباً ثابت', 'معمولاً به دلار وصل است (مثل USDT و USDC). برای نگه داشتن ارزش در زمان نوسان بازار و معامله استفاده می‌شود.'),
  _Term('کارمزد شبکه (Gas Fee)', 'هزینه‌ی ثبت تراکنش روی بلاکچین', 'هنگام شلوغی شبکه گران‌تر می‌شود. قبل از ارسال، شبکه و آدرس مقصد را دوباره چک کن؛ ارسال اشتباه برگشت ندارد.'),
  _Term('اهرم (Leverage)', 'معامله با سرمایه‌ی قرضی برای بزرگ‌تر کردن سود و ضرر', 'با اهرم ۱۰ برابر، حرکت ۱۰٪ قیمت ۱۰۰٪ سود یا ضرر می‌شود. در ترید آزمایشی بدون ریسک تمرین کن.'),
  _Term('لیکوییدیشن (Liquidation)', 'بسته شدن اجباری معامله‌ی اهرمی', 'وقتی ضرر از حاشیه‌ی تو بیشتر شود، معامله خودکار بسته می‌شود و سرمایه‌ی درگیر از دست می‌رود.'),
  _Term('حد ضرر (Stop Loss)', 'دستور بستن خودکار معامله در سطح ضرر مشخص', 'قبل از ورود تعیین می‌شود تا یک اشتباه همه‌ی سرمایه را نبرد. قانون ساده: بیش از چند درصد از موجودی را در هر معامله ریسک نکن.'),
  _Term('حد سود (Take Profit)', 'دستور بستن خودکار معامله در سطح سود مشخص', 'کمک می‌کند سود را به‌موقع برداشت کنی و طمع تصمیمت را خراب نکند.'),
  _Term('عبارت بازیابی (Seed Phrase)', 'کلمات محرمانه‌ی بازگردانی کیف پول', 'هر کس این کلمات را داشته باشد صاحب کیف پول است. آن‌ها را به هیچ‌کس، حتی پشتیبانی، نده و عکس یا اسکرین‌شات از آن نگیر.'),
  _Term('DYOR', 'خودت تحقیق کن (Do Your Own Research)', 'قبل از هر خرید، پروژه، تیم، قرارداد و منابع را خودت بررسی کن و فقط به توصیه‌ی دیگران تکیه نکن.'),
  _Term('راگ‌پول (Rug Pull)', 'فرار سازنده‌ی پروژه با پول سرمایه‌گذاران', 'سازنده نقدینگی را برمی‌دارد و قیمت توکن صفر می‌شود. نشانه‌ها: وعده‌ی سود تضمینی، تیم ناشناس و قفل نبودن نقدینگی.'),
  _Term('هالوینگ (Halving)', 'نصف شدن پاداش استخراج', 'در بیت‌کوین تقریباً هر چهار سال یک بار انجام می‌شود و سرعت تولید سکه‌ی جدید را کم می‌کند.'),
  _Term('بلاکچین (Blockchain)', 'دفتر کل توزیع‌شده و غیرقابل تغییر', 'تراکنش‌ها در بلوک‌هایی ثبت می‌شوند که به‌هم زنجیر شده‌اند و بین هزاران رایانه تکرار می‌شوند؛ تغییر دادن سابقه تقریباً غیرممکن است.'),
];

/// آموزش: فهرست اصطلاحات بازار ارز دیجیتال؛ با زدن هر مورد متن آموزشی باز می‌شود.
class CyrLearnPage extends StatefulWidget {
  const CyrLearnPage({super.key});
  @override
  State<CyrLearnPage> createState() => _CyrLearnPageState();
}

class _CyrLearnPageState extends State<CyrLearnPage> {
  String q = '';

  @override
  Widget build(BuildContext context) {
    final list = _terms.where((t) => q.isEmpty || t.title.toLowerCase().contains(q) || t.short.contains(q)).toList();
    return Directionality(
      textDirection: gDir,
      child: Scaffold(
        backgroundColor: gBg,
        appBar: AppBar(backgroundColor: gBg, elevation: 0, centerTitle: true, iconTheme: const IconThemeData(color: gGold), title: const Text('آموزش بازار ارز دیجیتال', style: TextStyle(color: gGold, fontWeight: FontWeight.w900))),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 30),
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CyrCandlePage())),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xff143247), Color(0xff0e2a1f)]),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: gGold, width: 1.4),
                    boxShadow: [BoxShadow(color: gGold.withValues(alpha: 0.18), blurRadius: 16)],
                  ),
                  child: Row(children: [
                    const CyrCandleBadge(),
                    const SizedBox(width: 14),
                    const Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('کندل‌شناسی', style: TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 18)),
                        SizedBox(height: 3),
                        Text('انواع کندل‌ها، الگوهای کندلی و الگوهای نموداری (فنجان، سر و شانه و...) با تصویر رنگی', style: TextStyle(color: gMuted, fontSize: 12.5, height: 1.6)),
                      ]),
                    ),
                    const Icon(Icons.chevron_left_rounded, color: gGold),
                  ]),
                ),
              ),
            ),
            TextField(
              onChanged: (v) => setState(() => q = v.trim().toLowerCase()),
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: 'جستجوی اصطلاح',
                hintStyle: const TextStyle(color: gMuted),
                prefixIcon: const Icon(Icons.search_rounded, color: gMuted),
                filled: true,
                fillColor: gPanel,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 10),
            for (final t in list)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _TermPage(t))),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(16), border: Border.all(color: gLine)),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(t.title, textDirection: TextDirection.rtl, style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 15)),
                          const SizedBox(height: 3),
                          Text(t.short, style: const TextStyle(color: gMuted, fontSize: 12.5, height: 1.6)),
                        ]),
                      ),
                      const Icon(Icons.chevron_left_rounded, color: gGold),
                    ]),
                  ),
                ),
              ),
            if (list.isEmpty) const Padding(padding: EdgeInsets.only(top: 60), child: Center(child: Text('اصطلاحی پیدا نشد.', style: TextStyle(color: gMuted)))),
          ],
        ),
      ),
    );
  }
}

class _TermPage extends StatelessWidget {
  const _TermPage(this.t);
  final _Term t;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: gDir,
      child: Scaffold(
        backgroundColor: gBg,
        appBar: AppBar(backgroundColor: gBg, elevation: 0, iconTheme: const IconThemeData(color: gGold), title: Text(t.title, style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 16))),
        body: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(16), border: Border.all(color: gGold)),
              child: Text(t.short, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15.5, height: 1.8)),
            ),
            const SizedBox(height: 16),
            Text(t.detail, style: const TextStyle(color: Colors.white, fontSize: 14.5, height: 2)),
          ],
        ),
      ),
    );
  }
}
