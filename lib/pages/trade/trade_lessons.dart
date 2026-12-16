import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../groups/group_ui.dart';
import 'trade_indicators.dart';
import 'trade_quiz.dart';
import 'trade_texts.dart';

const Color _up = Color(0xff29e0ad);
const Color _dn = Color(0xffff5b6e);
// رنگ‌ها دقیقاً همان رنگ‌های نمودار زنده‌اند
const Color _cEma9 = Color(0xffff9f43); // EMA 9 نارنجی
const Color _cEma21 = Color(0xff2ee6a6); // EMA 21 سبز
const Color _cMacd = Color(0xff66d9ff); // خط MACD آبی
const Color _cSig = Color(0xffffd36a); // خط سیگنال زرد
const Color _cMa20 = Color(0xff66d9ff); // MA 20 آبی
const Color _cMa50 = Color(0xffffd36a); // MA 50 زرد
const Color _cBb = Color(0xffb28cff); // باند بولینگر بنفش

String _l(String fa, String en) => TT.fa ? fa : en;

/// آموزش کندل‌شناسی و اسکلپ با شکل‌های کشیده‌شده (شماتیک، نه قیمت واقعی بازار).
/// متن‌ها بازنویسی آموزشی و اختصاصی هستند.
class TradeLessonsSection {
  TradeLessonsSection._();

  static List<Widget> widgets() {
    var i = 0; // شماره‌ی درس برای آزمون کوتاه (۰ تا ۱۹، به ترتیب نمایش)
    var j = 100; // درس‌های «امکانات جدید» آزمون ندارند (شماره‌ی بالا = بدون آزمون)
    return <Widget>[
      _header('🆕 ${_l('امکانات جدید ترید', 'New trade features')}'),
      for (final x in _newFeatureLessons()) _tile(x, j++),
      _header('📊 ${_l('راهنمای نمودار و اندیکاتورها', 'Chart & indicators guide')}'),
      for (final x in _guideLessons()) _tile(x, i++),
      _header('🕯 ${_l('کندل‌شناسی', 'Candlestick basics')}'),
      for (final x in _candleLessons()) _tile(x, i++),
      _header('⚡ ${_l('آموزش اسکلپ', 'Scalping lessons')}'),
      for (final x in _scalpLessons()) _tile(x, i++),
    ];
  }

  static Widget _header(String s) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 10, 2, 8),
        child: Text(s, style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 15)),
      );

  static Widget _tile(_Lesson x, int index) {
    return Builder(builder: (context) {
      return Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(14), border: Border.all(color: gLine)),
          child: ExpansionTile(
            iconColor: gGold,
            collapsedIconColor: gMuted,
            title: Text(x.title, style: const TextStyle(color: gGold, fontWeight: FontWeight.w800)),
            childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (x.art != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(color: gBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: gLine)),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: AspectRatio(aspectRatio: x.ratio, child: CustomPaint(painter: x.art)),
                  ),
                ),
              if (x.art != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(_l('شکل آموزشی (شماتیک)؛ قیمت واقعی بازار نیست.', 'Teaching diagram (schematic); not real market prices.'), style: const TextStyle(color: gMuted, fontSize: 11)),
                ),
              for (final p in x.body) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(p, style: const TextStyle(color: Colors.white70, height: 1.9, fontSize: 13.5))),
              if (TradeQuiz.forLesson(index).isNotEmpty)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: OutlinedButton.icon(
                    onPressed: () => showLessonQuiz(context, index, x.title),
                    icon: const Icon(Icons.psychology_alt_rounded, color: gGold, size: 20),
                    label: Text(_l('🧠 آزمون کوتاه (۳ سؤال)', '🧠 Quick quiz (3 questions)'), style: const TextStyle(color: gGold, fontWeight: FontWeight.w800)),
                    style: OutlinedButton.styleFrom(side: const BorderSide(color: gGold)),
                  ),
                ),
            ],
          ),
        ),
      );
    });
  }

  static List<_Lesson> _newFeatureLessons() => <_Lesson>[
        _Lesson(
          _l('ذخیره‌ی خودکار تنظیمات نمودار', 'Chart settings are saved'),
          null,
          1.5,
          [
            _l('تایم‌فریم، حالت کندل یا خط و کلیدهای MA، EMA، BB، Vol، RSI و MACD هر بار که تغییر می‌دهید روی گوشی ذخیره می‌شوند.', 'Timeframe, candle or line mode and the MA, EMA, BB, Vol, RSI and MACD buttons are saved on your phone each time you change them.'),
            _l('دفعه‌ی بعد که صفحه‌ی ترید را باز کنید، نمودار همان‌طور که گذاشته بودید برمی‌گردد و لازم نیست دوباره روشنشان کنید.', 'Next time you open the trade page, the chart returns as you left it, so you do not need to turn them on again.'),
            _l('اگر از حالت پیشرفته به ساده برگردید، اندیکاتورهای پیشرفته (مثل MACD) خاموش می‌شوند و تایم‌فریم به یکی از گزینه‌های ساده برمی‌گردد.', 'If you switch from Advanced to Simple mode, advanced indicators (like MACD) turn off and the timeframe returns to a simple option.'),
          ],
        ),
        _Lesson(
          _l('محاسبه‌گر ریسک (مبلغ ورود از روی ریسک)', 'Risk calculator (entry amount from risk)'),
          null,
          1.5,
          [
            _l('اول حد ضرر را روی نمودار یا در فیلد حد ضرر بگذارید. بعد زیر مبلغ ورود، درصد ریسک را انتخاب کنید (۰٫۵٪، ۱٪، ۲٪ یا ۳٪ موجودی).', 'First set the stop loss on the chart or in its field. Then, under the entry amount, pick the risk percent (0.5%, 1%, 2% or 3% of your balance).'),
            _l('برنامه مبلغ ورودی را پیشنهاد می‌دهد که اگر قیمت دقیقاً به حد ضرر برسد، ضرر شما (با کارمزدها) حدود همان درصد از موجودی باشد. دکمه‌ی «اعمال در مبلغ ورود» آن را در فیلد می‌گذارد.', 'The app suggests the entry amount so that, if price hits the stop loss, your loss (including fees) is about that percent of your balance. The "Apply" button puts it in the field.'),
            _l('مبلغ پیشنهادی به اهرم و فاصله‌ی حد ضرر بستگی دارد: حد ضرر دورتر یا اهرم بالاتر یعنی مبلغ ورود کمتر. اگر مبلغ از موجودی بیشتر یا از حداقل ۲۵۰ کمتر شود، برنامه هشدار می‌دهد.', 'The suggestion depends on leverage and stop distance: a farther stop or higher leverage means a smaller entry amount. The app warns if the amount exceeds your balance or falls below the 250 minimum.'),
            _l('قاعده‌ی رایج این است که هر معامله حدود ۱ تا ۲٪ سرمایه ریسک داشته باشد. این ابزار آموزشی است و سود تضمین نمی‌کند.', 'A common rule is to risk about 1-2% of capital per trade. This tool is educational and does not guarantee profit.'),
          ],
        ),
        _Lesson(
          _l('هشدار قیمت', 'Price alerts'),
          null,
          1.5,
          [
            _l('زیر نمودار روی «🔔 هشدار» بزنید، قیمت دلخواه را بنویسید (یا با کلیدهای ±۱٪، ±۲٪، ±۵٪ از قیمت فعلی تنظیم کنید) و «افزودن هشدار» را بزنید.', 'Tap "🔔 Alert" under the chart, type a price (or use the ±1%, ±2%, ±5% buttons from the current price) and tap "Add alert".'),
            _l('هشدار با یک خط صورتی روی نمودار نمایش داده می‌شود. وقتی قیمت به آن برسد، اعلان گوشی و لرزش می‌آید و هشدار حذف می‌شود.', 'The alert shows as a pink line on the chart. When price reaches it, you get a phone notification and vibration, and the alert is removed.'),
            _l('هشدار فقط وقتی کار می‌کند که صفحه‌ی ترید باز باشد (برنامه در پس‌زمینه هم باشد، تا وقتی اندروید آن را نبسته). حداکثر ۲۰ هشدار می‌توانید داشته باشید و از همان پنجره حذفشان می‌کنید.', 'Alerts work only while the trade page is open (also in the background until Android closes the app). You can have up to 20 alerts and delete them from the same window.'),
          ],
        ),
        _Lesson(
          _l('آمار معاملات (تب تاریخچه)', 'Trade stats (History tab)'),
          null,
          1.5,
          [
            _l('بالای تب «تاریخچه» کارت آمار هست. با کلیدهای همه، ترید عادی، اسکلپ و همیار می‌توانید هر گروه را جدا ببینید.', 'The History tab has a stats card at the top. Use All, Normal, Scalp and Helper to view each group separately.'),
            _l('درصد برد: سهم معامله‌های سودده. میانگین سود و میانگین ضرر: متوسط یک معامله‌ی برنده و یک معامله‌ی بازنده. ضریب سود: جمع سودها تقسیم بر جمع ضررها؛ بالای ۱ یعنی در مجموع سودده.', 'Win rate: share of profitable trades. Avg win and avg loss: the average winning and losing trade. Profit factor: total wins divided by total losses; above 1 means profitable overall.'),
            _l('بیشترین افت سرمایه: بزرگ‌ترین پایین‌آمدن منحنی از آخرین قله‌اش. هر چه کمتر باشد، مدیریت ریسک بهتر بوده است. آمار از روی ۵۰ معامله‌ی آخر است.', 'Max drawdown: the biggest drop of the curve from its latest peak. The smaller, the better the risk management. Stats use the last 50 trades.'),
            _l('درصد برد بالا به‌تنهایی کافی نیست؛ میانگین ضرر نباید از میانگین سود خیلی بزرگ‌تر باشد.', 'A high win rate alone is not enough; the average loss should not be much bigger than the average win.'),
          ],
        ),
        _Lesson(
          _l('آزمون کوتاه و امتیاز آموزشی', 'Quick quiz and learning points'),
          null,
          1.5,
          [
            _l('زیر هر درس (راهنمای نمودار، کندل‌شناسی و اسکلپ) دکمه‌ی «🧠 آزمون کوتاه» هست: ۳ سؤال چهارگزینه‌ای.', 'Under each lesson (chart guide, candles and scalping) there is a "🧠 Quick quiz" button: 3 multiple-choice questions.'),
            _l('هر پاسخ درست ۱۰ امتیاز آموزشی دارد. بهترین نتیجه‌ی هر درس ذخیره می‌شود و فقط وقتی نتیجه‌ی بهتری بگیرید امتیاز تازه اضافه می‌شود، پس تکرار آزمون امتیاز بی‌نهایت نمی‌دهد.', 'Each correct answer gives 10 learning points. Your best result per lesson is saved and new points are added only when you beat it, so repeating the quiz does not give endless points.'),
            _l('این امتیازها فقط برای یادگیری‌اند و جدا از سکه‌ی کیف پول هستند.', 'These points are for learning only and are separate from the wallet coins.'),
          ],
        ),
      ];

  static List<_Lesson> _guideLessons() => <_Lesson>[
        _Lesson(
          _l('نمودار کندلی یا خطی؟', 'Candles or line chart?'),
          _AnatomyPainter(),
          1.25,
          [
            _l('با کلید «کندل» هر کندل چهار قیمت (باز، بسته، بالا، پایین) را نشان می‌دهد؛ برای تحلیل و دیدن سایه‌ها بهترین است.', 'The Candles button shows four prices per candle (open, close, high, low); best for analysis and wicks.'),
            _l('با کلید «خط» فقط قیمت بسته‌شدن به هم وصل می‌شود؛ تصویر ساده‌تر و آرام‌تر است و برای دیدن روند کلی خوب است.', 'The Line button joins only closing prices; a calmer picture that is good for the overall trend.'),
            _l('تایم‌فریم (مثل ۱m، ۵m، ۱۵m، ۱h) مشخص می‌کند هر کندل چه مدتی را نشان بدهد. تایم‌فریم کوچک‌تر یعنی حرکت‌های ریزتر و نویز بیشتر.', 'The timeframe (1m, 5m, 15m, 1h…) sets how long each candle lasts. Smaller timeframes show finer moves and more noise.'),
          ],
        ),
        _Lesson(
          _l('کار با نمودار: حرکت، زوم و ابزارها', 'Using the chart: pan, zoom and tools'),
          null,
          1.5,
          [
            _l('یک انگشت: نمودار را چپ و راست بکشید. می‌توانید آخرین شمع را هم به سمت چپ بکشید تا فضای خالی کنار قیمت لحظه‌ای باز شود.', 'One finger: drag the chart left and right. You can even pull the latest candle to the left to leave free space beside the live price.'),
            _l('دو انگشت: زوم. دکمه‌های + و − هم زوم می‌کنند و دکمه‌ی بازنشانی نما را به حالت اول برمی‌گرداند. دکمه‌ی تمام‌صفحه نمودار را بزرگ می‌کند.', 'Two fingers: zoom. The + and − buttons also zoom, the reset button restores the default view, and the fullscreen button enlarges the chart.'),
            _l('کشیدن اعداد قیمت در محور سمت راست، بزرگ‌نمایی و جابه‌جایی عمودی را عوض می‌کند.', 'Dragging the price numbers on the right axis changes vertical zoom and position.'),
            _l('نوار ابزار سمت چپ نمودار برای کشیدن خط روند، خط افقی و عمودی، کادر و خط‌کش است؛ ترسیم‌ها روی گوشی ذخیره می‌شوند.', 'The toolbar on the left draws trend lines, horizontal and vertical lines, boxes and a ruler; drawings are saved on your phone.'),
            _l('اندیکاتورهای MA، EMA، BB، Vol و MACD در حالت «پیشرفته» هستند؛ هر کدام کلید روشن/خاموش جدا دارد. اگر نمودار شلوغ شد، فقط یکی دو تا را روشن بگذارید.', 'MA, EMA, BB, Vol and MACD are in Advanced mode, each with its own on/off button. If the chart gets crowded, keep only one or two on.'),
          ],
        ),
        _Lesson(
          _l('MA: میانگین متحرک (خط آبی و زرد)', 'MA: moving average (blue and yellow)'),
          _DemoPainter(_Demo.ma),
          1.35,
          [
            _l('MA میانگین قیمت بسته‌شدن چند کندل اخیر است و نویز قیمت را صاف می‌کند. روی نمودار MA 20 آبی (میانگین ۲۰ کندل) و MA 50 زرد (میانگین ۵۰ کندل) است.', 'MA is the average close of the last few candles and smooths price noise. On the chart MA 20 is blue (20 candles) and MA 50 is yellow (50 candles).'),
            _l('قیمت بالای MA و شیب رو به بالا یعنی روند صعودی؛ قیمت زیر MA و شیب رو به پایین یعنی روند نزولی. MA 20 کوتاه‌مدت‌تر و MA 50 کندتر است.', 'Price above a rising MA suggests an uptrend; below a falling MA a downtrend. MA 20 is quicker, MA 50 slower.'),
            _l('وقتی MA 20 از پایین، MA 50 را قطع کند (کراس صعودی) شتاب بالا می‌رود و برعکس. MA همیشه کمی عقب است؛ در بازار خنثی سیگنال دروغ زیاد می‌دهد.', 'When MA 20 crosses above MA 50 (bullish cross) momentum is rising, and the reverse for a bearish cross. MA always lags and gives many false signals in a flat market.'),
          ],
        ),
        _Lesson(
          _l('EMA: میانگین متحرک نمایی (نارنجی و سبز)', 'EMA: exponential average (orange and green)'),
          _DemoPainter(_Demo.ema),
          1.35,
          [
            _l('EMA مثل MA است ولی به قیمت‌های تازه وزن بیشتری می‌دهد، پس سریع‌تر واکنش نشان می‌دهد. روی نمودار EMA 9 نارنجی و EMA 21 سبز است.', 'EMA is like MA but weights recent prices more, so it reacts faster. On the chart EMA 9 is orange and EMA 21 is green.'),
            _l('وقتی نارنجی از پایین، سبز را بالا بزند و قیمت بالای هر دو باشد، شتاب کوتاه‌مدت صعودی است؛ عکس آن نزولی. EMA برای اسکلپ و تایم‌فریم ۱ و ۵ دقیقه مناسب‌تر از MA است.', 'When orange crosses above green with price above both, short-term momentum is up; the reverse is down. EMA suits scalping on 1 and 5 minutes better than MA.'),
            _l('در بازار رنج، دو خط مدام همدیگر را قطع می‌کنند؛ آنجا سیگنال نگیرید. جزئیات بیشتر در بخش «آموزش اسکلپ» است.', 'In a ranging market the two lines keep crossing; skip signals there. More in the Scalping lessons.'),
          ],
        ),
        _Lesson(
          _l('BB: باند بولینگر (سایه‌ی بنفش)', 'BB: Bollinger Bands (purple band)'),
          _DemoPainter(_Demo.bb),
          1.35,
          [
            _l('باند بولینگر یک خط میانی (میانگین ۲۰ کندل) و دو باند بالا و پایین دارد که به اندازه‌ی ۲ برابر انحراف معیار (نوسان) از آن فاصله دارند. روی نمودار به‌صورت سایه‌ی بنفش دیده می‌شود.', 'Bollinger Bands have a middle line (20-candle average) and two outer bands 2 standard deviations (volatility) away. They show as a purple band on the chart.'),
            _l('وقتی بازار پرنوسان است باندها باز می‌شوند و وقتی آرام است تنگ می‌شوند. تنگ شدن شدید (فشردگی) معمولاً قبل از یک حرکت قوی می‌آید، ولی جهت آن را نمی‌گوید.', 'Bands widen when volatility is high and tighten when it is calm. A strong squeeze often comes before a big move, but it does not say which direction.'),
            _l('در بازار خنثی، برخورد قیمت به باند بالا یا پایین می‌تواند نشانه‌ی برگشت به سمت خط میانی باشد. در روند قوی، قیمت می‌تواند مدت‌ها «روی» یک باند حرکت کند؛ لمس باند یعنی «حتماً برمی‌گردد» نیست.', 'In a flat market a touch of the upper or lower band can mean a return to the middle line. In a strong trend price can ride a band for a long time; a touch does not mean it will reverse.'),
            _l('بهتر است تأیید کندل برگشتی و RSI را هم کنار آن ببینید و حد ضرر را حتماً بگذارید.', 'Confirm with a reversal candle and RSI, and always set a stop loss.'),
          ],
        ),
        _Lesson(
          _l('Vol: حجم معاملات', 'Vol: trading volume'),
          _DemoPainter(_Demo.vol),
          1.35,
          [
            _l('میله‌های حجم زیر نمودار نشان می‌دهند در هر کندل چقدر معامله شده است؛ رنگ سبز برای کندل صعودی و قرمز برای نزولی است.', 'Volume bars under the chart show how much traded in each candle; green for rising candles and red for falling ones.'),
            _l('حرکت قیمت همراه با حجم بالا معتبرتر است. شکست یک سطح با حجم کم، بیشتر احتمال دارد دروغین باشد. حجم خیلی زیاد بعد از حرکت طولانی می‌تواند نشانه‌ی خستگی روند باشد.', 'A price move on high volume is more reliable. A level break on low volume is more likely false. Very high volume after a long move can signal an exhausted trend.'),
          ],
        ),
        _Lesson(
          _l('RSI و MACD (پنل‌های زیر نمودار)', 'RSI and MACD (panels under the chart)'),
          _DemoPainter(_Demo.rsi),
          1.35,
          [
            _l('RSI عددی بین ۰ و ۱۰۰ است (روی نمودار دوره‌ی ۱۴): بالای ۷۰ اشباع خرید و زیر ۳۰ اشباع فروش. فقط «شدت حرکت» را نشان می‌دهد، نه دستور خرید یا فروش.', 'RSI is a number from 0 to 100 (period 14 on the chart): above 70 overbought, below 30 oversold. It shows move strength only, not a buy or sell order.'),
            _l('MACD (۱۲، ۲۶، ۹) دو خط (MACD آبی و سیگنال زرد) و هیستوگرام دارد و تغییر شتاب را نشان می‌دهد. وقتی آبی بالای زرد برود شتاب صعودی است و برعکس.', 'MACD (12, 26, 9) has two lines (blue MACD and yellow signal) and a histogram showing momentum change. Blue above yellow means rising momentum, and the reverse.'),
            _l('نمونه‌ی استفاده در اسکلپ در بخش «آموزش اسکلپ» همین صفحه آمده است.', 'Scalping examples are in the Scalping lessons on this page.'),
          ],
        ),
        _Lesson(
          _l('خط‌های روی نمودار: SL، TP و اوردر', 'Chart lines: SL, TP and order'),
          _OrdersPainter(),
          1.5,
          [
            _l('🔴 حد ضرر (SL): قیمتی که اگر به آن برسد معامله بسته می‌شود تا ضرر بیشتر نشود. در ترید عادی اجباری است. 🟢 حد سود (TP): قیمتی که با رسیدن به آن، معامله با سود بسته می‌شود (اختیاری). ⚪ اوردر: قیمتی که می‌خواهید معامله در آن باز شود (خرید پایین‌تر و فروش بالاتر از قیمت فعلی).', 'SL: the price that closes the trade to stop further loss (required in normal trades). TP: the price that closes the trade in profit (optional). Order: the price where you want the trade to open (buy below, sell above the current price).'),
            _l('کلیدهای «حد ضرر»، «حد سود» و «اوردر» زیر نمودار خط را روی نمودار می‌گذارند. دسته‌ی رنگی خط را بالا و پایین بکشید؛ درصد فاصله از ورود و جدول سود و زیان (با کارمزد) همان لحظه عوض می‌شود.', 'The SL, TP and Order buttons under the chart place the line. Drag its coloured handle up or down; the distance from entry and the profit/loss table (fees included) update live.'),
            _l('«تأیید خطوط» خط‌ها را قفل می‌کند (علامت قفل) و جدول نهایی را می‌سازد؛ با «ویرایش خطوط» دوباره باز می‌شوند. فیلدهای حد ضرر و حد سود در فرم سفارش هم‌زمان با خط‌ها پر می‌شوند.', 'Confirm lines locks them (lock icon) and builds the final table; Edit lines unlocks them. The SL and TP fields in the order form fill in sync with the lines.'),
            _l('در حالت اسکلپ هم می‌توانید SL و TP را روی نمودار بگذارید؛ اگر نگذارید، از درصد و نسبت ریسک به سود خودکار اسکلپ استفاده می‌شود. جهت خطوط (Long/Short) باید با دکمه‌ی ورود یکی باشد.', 'In Scalp mode you can also place SL and TP on the chart; otherwise the automatic scalp percentage and risk/reward are used. The line direction (Long/Short) must match the entry button.'),
            _l('خط خط‌چین سفید قیمت لحظه‌ای است و برچسب طلایی روی محور، قیمت فعلی را نشان می‌دهد.', 'The dashed white line is the live price and the gold tag on the axis shows the current price.'),
          ],
        ),
        _Lesson(
          _l('اهرم، مارجین و قیمت لیکوییدیشن', 'Leverage, margin and liquidation price'),
          null,
          1.5,
          [
            _l('مبلغ ورود (مارجین) سکه‌ی مجازی شماست که وارد معامله می‌شود (حداقل ۲۵۰). اهرم آن را چند برابر می‌کند؛ مثلاً x۴ یعنی اندازه‌ی معامله ۴ برابر مبلغ ورود است. سود و ضرر هم ۴ برابر می‌شود.', 'The margin is your virtual coin put into the trade (minimum 250). Leverage multiplies it; x4 means the trade size is 4 times the margin, and profit and loss are multiplied too.'),
            _l('قیمت لیکوییدیشن جایی است که ضرر تمام مبلغ ورود را می‌خورد و معامله بسته می‌شود. اهرم بالاتر یعنی این قیمت به قیمت ورود نزدیک‌تر است. حد ضرر باید بین قیمت ورود و قیمت لیکوییدیشن باشد.', 'The liquidation price is where loss eats the whole margin and the trade closes. Higher leverage puts it closer to entry. Your stop loss must sit between entry and liquidation.'),
            _l('کارمزد فرضی ۰٫۰۵٪ از حجم معامله هنگام باز و بسته شدن کم می‌شود. این بخش کاملاً آموزشی است و هیچ پول واقعی در کار نیست.', 'A simulated fee of 0.05% of the trade size is charged on open and on close. This section is educational only and no real money is involved.'),
          ],
        ),
        _Lesson(
          _l('کدام اندیکاتور برای چه کاری؟', 'Which indicator for what?'),
          null,
          1.5,
          [
            _l('روند: MA و EMA. نوسان: BB. شتاب: RSI و MACD. مشارکت بازار: Vol. حمایت و مقاومت و الگوهای کندلی: خود نمودار.', 'Trend: MA and EMA. Volatility: BB. Momentum: RSI and MACD. Participation: Vol. Support, resistance and candle patterns: the chart itself.'),
            _l('یک اندیکاتور از هر گروه کافی است؛ مثلاً EMA برای جهت + RSI برای شدت + Vol برای تأیید. چند اندیکاتور هم‌خانواده (مثلاً MA و EMA با هم) اطلاعات تازه‌ای اضافه نمی‌کنند.', 'One indicator from each group is enough, e.g. EMA for direction + RSI for strength + Vol for confirmation. Several from the same family (like MA and EMA together) add little new.'),
            _l('هیچ اندیکاتوری سود تضمین نمی‌کند؛ همیشه حد ضرر بگذارید و ریسک هر معامله را کوچک نگه دارید.', 'No indicator guarantees profit; always set a stop loss and keep each trade\'s risk small.'),
          ],
        ),
      ];

  static List<_Lesson> _candleLessons() => <_Lesson>[
        _Lesson(
          _l('کندل چیست؟ (آناتومی کندل)', 'What is a candle? (anatomy)'),
          _AnatomyPainter(),
          1.25,
          [
            _l('هر کندل خلاصه‌ی رفتار قیمت در یک بازه‌ی زمانی است؛ مثلاً یک کندل ۵ دقیقه‌ای یعنی همه‌ی اتفاق‌های قیمت در ۵ دقیقه.', 'Each candle summarises price action over one time period; a 5-minute candle covers everything that happened in 5 minutes.'),
            _l('چهار قیمت یک کندل را می‌سازد: باز شدن، بسته شدن، بالاترین و پایین‌ترین. فاصله‌ی باز و بسته «بدنه» است و خطوط نازک بالا و پایین «سایه» (یا فتیله) نام دارد.', 'Four prices build a candle: open, close, high and low. The gap between open and close is the body; the thin lines above and below are wicks.'),
            _l('رنگ سبز یعنی قیمت بسته‌شدن بالاتر از باز شدن بوده (صعودی) و رنگ قرمز یعنی پایین‌تر (نزولی). بدنه‌ی بلند یعنی فشار قوی، سایه‌ی بلند یعنی قیمت رفته ولی برگشته است.', 'Green means the close was above the open (bullish); red means below (bearish). A long body shows strong pressure; a long wick shows price went there and was pushed back.'),
          ],
        ),
        _Lesson(
          _l('کندل‌های تکی: دوجی، چکش، ستاره‌ی دنباله‌دار', 'Single candles: doji, hammer, shooting star'),
          _SinglesPainter(),
          1.5,
          [
            _l('دوجی: باز و بسته تقریباً برابرند؛ یعنی خریدار و فروشنده هم‌قدرت‌اند و بازار مردد است.', 'Doji: open and close are almost equal; buyers and sellers are balanced and the market is undecided.'),
            _l('چکش (Hammer): بدنه‌ی کوچک در بالا و سایه‌ی بلند پایین. اگر بعد از یک نزول و کنار حمایت بیاید، نشانه‌ی احتمالی برگشت به بالاست.', 'Hammer: small body on top with a long lower wick. After a drop, near support, it hints at a possible move back up.'),
            _l('ستاره‌ی دنباله‌دار (Shooting star): بدنه‌ی کوچک پایین و سایه‌ی بلند بالا. بعد از صعود و کنار مقاومت، نشانه‌ی احتمالی برگشت به پایین است.', 'Shooting star: small body at the bottom with a long upper wick. After a rise, near resistance, it hints at a possible move down.'),
            _l('ماروبوزو: کندل تقریباً بدون سایه و با بدنه‌ی پرقدرت؛ یعنی یک طرف بازار تمام مدت کنترل را داشته است.', 'Marubozu: almost no wicks and a strong body; one side controlled the whole period.'),
          ],
        ),
        _Lesson(
          _l('الگوهای چندکندلی', 'Multi-candle patterns'),
          _PatternsPainter(),
          1.5,
          [
            _l('پوشاننده‌ی صعودی (Bullish Engulfing): کندل سبزی که بدنه‌ی کندل قرمز قبلی را کامل می‌پوشاند؛ خریداران کنترل را گرفته‌اند.', 'Bullish engulfing: a green candle whose body fully covers the previous red one; buyers have taken control.'),
            _l('پوشاننده‌ی نزولی (Bearish Engulfing): کندل قرمزی که بدنه‌ی کندل سبز قبلی را می‌پوشاند؛ فروشندگان قوی شده‌اند.', 'Bearish engulfing: a red candle covering the previous green body; sellers have gained strength.'),
            _l('ستاره‌ی صبحگاهی و شامگاهی: سه کندل پشت‌هم (کندل قوی، کندل کوچک و مردد، کندل قوی در جهت مخالف) که برگشت را نشان می‌دهند.', 'Morning and evening star: three candles (strong, small and hesitant, strong in the opposite direction) that suggest a reversal.'),
            _l('هیچ الگویی تنها کافی نیست؛ جای آن روی نمودار (حمایت، مقاومت، روند) مهم‌تر از خود شکل است.', 'No pattern is enough alone; where it forms (support, resistance, trend) matters more than its shape.'),
          ],
        ),
        _Lesson(
          _l('حمایت، مقاومت و پین‌بار', 'Support, resistance and pin bars'),
          _PinPainter(),
          1.5,
          [
            _l('حمایت سطحی است که قیمت چند بار از آن برگشته و بالا رفته؛ مقاومت سطحی است که قیمت چند بار به آن خورده و پایین آمده.', 'Support is a level where price repeatedly bounced up; resistance is a level where it repeatedly turned down.'),
            _l('پین‌بار کندلی با سایه‌ی بلند است که سطح را لمس می‌کند و برمی‌گردد. چکش روی حمایت، نشانه‌ی رد شدن قیمت‌های پایین‌تر است و ستاره‌ی دنباله‌دار روی مقاومت، نشانه‌ی رد شدن قیمت‌های بالاتر.', 'A pin bar is a candle with a long wick that touches a level and snaps back. A hammer on support shows lower prices were rejected; a shooting star on resistance shows higher prices were rejected.'),
            _l('اگر سطح بشکند، سناریو باطل است؛ حد ضرر را درست پشت سطح یا پشت سایه‌ی کندل بگذارید.', 'If the level breaks, the idea is wrong; put your stop just beyond the level or the candle wick.'),
          ],
        ),
      ];

  static List<_Lesson> _scalpLessons() => <_Lesson>[
        _Lesson(
          _l('اسکلپ چیست؟', 'What is scalping?'),
          _OrdersPainter(),
          1.5,
          [
            _l('اسکلپ یعنی معامله‌های بسیار کوتاه (چند ثانیه تا چند دقیقه) روی تایم‌فریم ۱ و ۵ دقیقه برای گرفتن حرکت‌های کوچک.', 'Scalping means very short trades (seconds to a few minutes) on the 1 and 5 minute charts to capture small moves.'),
            _l('چون سود هر معامله کوچک است، کارمزد و لغزش قیمت اهمیت زیادی دارد؛ بدون حد ضرر و نسبت سود به ضرر مناسب، چند ضرر کوچک می‌تواند همه‌ی سودها را بخورد.', 'Because each gain is small, fees and slippage matter a lot; without a stop and a sensible reward-to-risk ratio, a few small losses can erase the gains.'),
            _l('در همین بخش از «اسکلپ» و «مدت معامله» استفاده کنید تا معامله‌ها خودکار بسته شوند، و با «اوردر» (خط سفید) در قیمت دلخواه وارد شوید.', 'Use the Scalp mode and the trade duration here so trades close on their own, and use the white Order line to enter at your chosen price.'),
          ],
        ),
        _Lesson(
          _l('اسکلپ با EMA ۹ و EMA ۲۱', 'Scalping with EMA 9 and EMA 21'),
          _DemoPainter(_Demo.ema),
          1.35,
          [
            _l('EMA میانگین متحرک نمایی است و به قیمت‌های تازه وزن بیشتری می‌دهد. EMA ۹ سریع‌تر و EMA ۲۱ کندتر است.', 'EMA is an exponential moving average that weighs recent prices more. EMA 9 is faster and EMA 21 slower.'),
            _l('وقتی EMA ۹ از پایین، EMA ۲۱ را بالا می‌زند و قیمت هم بالای هر دو بسته می‌شود، شتاب کوتاه‌مدت صعودی است و می‌توان دنبال خرید بود.', 'When EMA 9 crosses above EMA 21 and price closes above both, short-term momentum is up and a buy setup may form.'),
            _l('وقتی EMA ۹ زیر EMA ۲۱ می‌رود و قیمت زیر هر دو بسته می‌شود، شتاب نزولی است و می‌توان دنبال فروش بود.', 'When EMA 9 drops below EMA 21 and price closes below both, momentum is down and a sell setup may form.'),
            _l('در بازار خنثی و رنج، دو میانگین مدام همدیگر را قطع می‌کنند و سیگنال دروغ زیاد می‌شود؛ آنجا صبر کنید.', 'In a flat, ranging market the two averages keep crossing and give many false signals; wait in that case.'),
          ],
        ),
        _Lesson(
          _l('اسکلپ با MACD', 'Scalping with MACD'),
          _DemoPainter(_Demo.macd),
          1.2,
          [
            _l('MACD از دو خط (خط MACD و خط سیگنال) و یک هیستوگرام ساخته می‌شود و تغییر شتاب قیمت را نشان می‌دهد. تنظیم معمول ۱۲، ۲۶ و ۹ است؛ برای اسکلپ گاهی کمی سریع‌تر تنظیم می‌کنند تا سیگنال زودتر برسد.', 'MACD has two lines (MACD and signal) plus a histogram and shows changes in price momentum. The usual setting is 12, 26, 9; scalpers sometimes use a slightly faster one to get earlier signals.'),
            _l('وقتی خط MACD بالای خط سیگنال برود و هیستوگرام مثبت شود، روند کوتاه‌مدت صعودی است؛ برعکس آن، وقتی MACD زیر سیگنال برود و هیستوگرام منفی شود، روند نزولی است.', 'When the MACD line moves above the signal line and the histogram turns positive, the short-term trend is up; when it falls below and the histogram turns negative, it is down.'),
            _l('برای کم کردن سیگنال‌های اشتباه، MACD را با حمایت و مقاومت یا RSI کنار هم ببینید.', 'To cut false signals, read MACD together with support/resistance or RSI.'),
          ],
        ),
        _Lesson(
          _l('اسکلپ با RSI', 'Scalping with RSI'),
          _DemoPainter(_Demo.rsi),
          1.2,
          [
            _l('RSI عددی بین ۰ تا ۱۰۰ است و سرعت و قدرت حرکت اخیر را نشان می‌دهد. بالای ۷۰ را «اشباع خرید» و زیر ۳۰ را «اشباع فروش» می‌گویند.', 'RSI is a number from 0 to 100 showing the speed and strength of recent moves. Above 70 is called overbought and below 30 oversold.'),
            _l('اشباع به معنای «حتماً برمی‌گردد» نیست؛ در روند قوی RSI مدت‌ها بالای ۷۰ می‌ماند. بهتر است برگشت RSI از این نواحی را با کندل برگشتی و سطح حمایت/مقاومت تأیید کنید.', 'Overbought does not mean it must turn; in a strong trend RSI can stay above 70 for a long time. Confirm RSI turns with a reversal candle and a support/resistance level.'),
          ],
        ),
        _Lesson(
          _l('اسکلپ با پرایس اکشن', 'Price action scalping'),
          _PinPainter(),
          1.5,
          [
            _l('پرایس اکشن یعنی فقط حرکت خود قیمت: کندل‌ها، سقف‌ها و کف‌های کوتاه‌مدت و سطوح حمایت و مقاومت، بدون اندیکاتور سنگین.', 'Price action means reading price itself: candles, short-term highs and lows, and support/resistance, without heavy indicators.'),
            _l('مثال خرید: روی تایم‌فریم ۱ یا ۵ دقیقه قیمت به حمایت معتبر می‌رسد و یک چکش یا پین‌بار صعودی می‌سازد. حد ضرر کمی زیر سایه، و هدف نزدیک‌ترین مقاومت.', 'Buy example: on the 1 or 5 minute chart price reaches a valid support and prints a hammer or bullish pin bar. Stop just below the wick, target the nearest resistance.'),
            _l('مثال فروش: قیمت به مقاومت می‌خورد و کندل برگشتی نزولی (مثل ستاره‌ی دنباله‌دار) می‌سازد؛ حد ضرر بالای سایه، هدف نزدیک‌ترین حمایت.', 'Sell example: price hits resistance and prints a bearish reversal candle (like a shooting star); stop above the wick, target the nearest support.'),
          ],
        ),
        _Lesson(
          _l('جمع‌بندی: ترکیب ابزارها و قوانین ریسک', 'Putting it together and risk rules'),
          null,
          1,
          [
            _l('یک چک‌لیست ساده قبل از هر ورود: ۱) جهت روند کوتاه‌مدت با EMA ۹/۲۱ ۲) تأیید شتاب با MACD ۳) RSI در ناحیه‌ی افراطی نباشد ۴) کندل برگشتی یا ادامه‌دهنده روی یک سطح ۵) حد ضرر و هدف با نسبت حداقل ۱ به ۱٫۵.', 'A simple checklist before each entry: 1) short-term direction with EMA 9/21, 2) momentum confirmation with MACD, 3) RSI not in an extreme zone, 4) a reversal or continuation candle at a level, 5) stop and target with at least 1 : 1.5 reward-to-risk.'),
            _l('ریسک هر معامله را کوچک نگه دارید (مثلاً ۱٪ سرمایه)، بعد از چند ضرر پشت‌هم استراحت کنید و اهرم را بالا نبرید.', 'Keep risk per trade small (for example 1% of capital), pause after several losses in a row, and do not raise leverage.'),
            _l('هیچ اندیکاتوری سود تضمین نمی‌کند. این بخش آموزشی است و معامله‌های این برنامه آزمایشی‌اند.', 'No indicator guarantees profit. This section is educational and trades in this app are simulated.'),
          ],
        ),
      ];
}

class _Lesson {
  _Lesson(this.title, this.art, this.ratio, this.body);
  final String title;
  final CustomPainter? art;
  final double ratio;
  final List<String> body;
}

// ---------------------------------------------------------------- ابزار رسم

void _candle(Canvas c, double cx, double w, double o, double h, double l, double cl, double Function(double) y) {
  final up = cl >= o;
  final col = up ? _up : _dn;
  final wick = Paint()..color = col..strokeWidth = math.max(1.5, w * 0.12);
  c.drawLine(Offset(cx, y(h)), Offset(cx, y(l)), wick);
  final top = y(math.max(o, cl)), bot = y(math.min(o, cl));
  final r = Rect.fromLTRB(cx - w / 2, top, cx + w / 2, bot < top + 2 ? top + 2 : bot);
  c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(2)), Paint()..color = col);
}

void _txt(Canvas c, String s, Offset o, Color col, {double size = 11, bool center = false, bool bold = false}) {
  final tp = TextPainter(
    text: TextSpan(text: s, style: TextStyle(color: col, fontSize: size, fontWeight: bold ? FontWeight.w800 : FontWeight.w500)),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(c, center ? Offset(o.dx - tp.width / 2, o.dy) : o);
}

void _dash(Canvas c, Offset a, Offset b, Color col, {double w = 1}) {
  final p = Paint()..color = col..strokeWidth = w;
  final len = (b - a).distance;
  if (len == 0) return;
  final dir = (b - a) / len;
  for (double d = 0; d < len; d += 8) {
    c.drawLine(a + dir * d, a + dir * math.min(d + 4, len), p);
  }
}

void _pill(Canvas c, String s, Offset center, Color col) {
  final tp = TextPainter(text: TextSpan(text: s, style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w900)), textDirection: TextDirection.ltr)..layout();
  final r = Rect.fromCenter(center: center, width: tp.width + 16, height: tp.height + 6);
  c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(12)), Paint()..color = col);
  tp.paint(c, Offset(r.left + 8, r.top + 3));
}

// ---------------------------------------------------------------- آناتومی کندل

class _AnatomyPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final h = s.height;
    double y(double v) => h - 14 - v / 100 * (h - 40);
    final w = s.width;
    // کندل صعودی (چپ) و نزولی (راست)
    _candle(c, w * 0.25, 38, 30, 85, 12, 70, y);
    _candle(c, w * 0.72, 38, 72, 88, 15, 35, y);
    final g = Colors.white70;
    // برچسب‌ها
    void lab(String t, double x, double v, {bool right = true}) {
      _dash(c, Offset(x, y(v)), Offset(right ? x + 26 : x - 26, y(v)), g);
      _txt(c, t, Offset(right ? x + 30 : x - 30 - 60, y(v) - 7), g, size: 10.5);
    }
    lab(_l('بالاترین', 'High'), w * 0.25 + 4, 85);
    lab(_l('بسته‌شدن', 'Close'), w * 0.25 + 19, 70);
    lab(_l('باز‌شدن', 'Open'), w * 0.25 + 19, 30);
    lab(_l('پایین‌ترین', 'Low'), w * 0.25 + 4, 12);
    lab(_l('باز‌شدن', 'Open'), w * 0.72 + 19, 72);
    lab(_l('بسته‌شدن', 'Close'), w * 0.72 + 19, 35);
    _txt(c, _l('صعودی', 'Bullish'), Offset(w * 0.25, 2), _up, size: 12, center: true, bold: true);
    _txt(c, _l('نزولی', 'Bearish'), Offset(w * 0.72, 2), _dn, size: 12, center: true, bold: true);
    _txt(c, _l('بدنه', 'Body'), Offset(w * 0.25 - 46, y(50) - 7), _up, size: 10.5);
    _txt(c, _l('سایه', 'Wick'), Offset(w * 0.72 - 56, y(80) - 7), _dn, size: 10.5);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

// ---------------------------------------------------------------- کندل‌های تکی

class _SinglesPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final h = s.height;
    double y(double v) => h - 34 - v / 100 * (h - 64);
    final items = <List<dynamic>>[
      [_l('دوجی', 'Doji'), 50.0, 88.0, 12.0, 51.0],
      [_l('چکش', 'Hammer'), 70.0, 76.0, 6.0, 78.0],
      [_l('ستاره‌ی دنباله‌دار', 'Shooting star'), 30.0, 94.0, 26.0, 24.0],
      [_l('ماروبوزو', 'Marubozu'), 12.0, 90.0, 10.0, 88.0],
      [_l('فرفره', 'Spinning top'), 46.0, 80.0, 20.0, 54.0],
    ];
    final step = s.width / items.length;
    for (var i = 0; i < items.length; i++) {
      final it = items[i];
      final cx = step * i + step / 2;
      _candle(c, cx, 20, it[1] as double, it[2] as double, it[3] as double, it[4] as double, y);
      _txt(c, it[0] as String, Offset(cx, h - 22), Colors.white70, size: 9.5, center: true);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

// ---------------------------------------------------------------- الگوهای چندکندلی

class _PatternsPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final h = s.height;
    double y(double v) => h - 34 - v / 100 * (h - 64);
    // هر گروه: لیست کندل‌ها (o,h,l,c)
    final groups = <MapEntry<String, List<List<double>>>>[
      MapEntry(_l('پوشاننده‌ی صعودی', 'Bullish engulfing'), [[62, 66, 40, 44], [38, 80, 34, 76]]),
      MapEntry(_l('پوشاننده‌ی نزولی', 'Bearish engulfing'), [[40, 66, 36, 62], [66, 70, 22, 26]]),
      MapEntry(_l('ستاره‌ی صبحگاهی', 'Morning star'), [[88, 90, 52, 55], [46, 50, 36, 42], [48, 92, 44, 88]]),
      MapEntry(_l('ستاره‌ی شامگاهی', 'Evening star'), [[30, 74, 26, 70], [78, 84, 74, 80], [74, 78, 28, 32]]),
    ];
    final gw = s.width / groups.length;
    for (var g = 0; g < groups.length; g++) {
      final list = groups[g].value;
      final cw = math.min(18.0, gw / (list.length + 1.3));
      final x0 = gw * g + gw / 2 - (list.length - 1) * (cw + 5) / 2;
      for (var i = 0; i < list.length; i++) {
        final k = list[i];
        _candle(c, x0 + i * (cw + 5), cw, k[0], k[1], k[2], k[3], y);
      }
      _txt(c, groups[g].key, Offset(gw * g + gw / 2, h - 24), Colors.white70, size: 9, center: true);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

// ---------------------------------------------------------------- حمایت، مقاومت، پین‌بار

class _PinPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final h = s.height, w = s.width;
    double y(double v) => h - 18 - v / 100 * (h - 40);
    // نیمه‌ی چپ: حمایت + چکش + خرید
    final sup = 22.0, res = 78.0;
    final left = <List<double>>[[70, 74, 56, 58], [58, 60, 44, 46], [46, 48, 34, 36], [36, 38, 24, 26], [26, 52, 10, 48], [48, 62, 46, 60], [60, 72, 58, 70]];
    final right = <List<double>>[[30, 46, 28, 44], [44, 60, 42, 58], [58, 70, 56, 68], [68, 72, 62, 64], [66, 96, 64, 70], [68, 70, 54, 56], [56, 58, 40, 42]];
    final cw = math.min(14.0, w / 16);
    final lx = w * 0.25, rx = w * 0.75;
    _dash(c, Offset(6, y(sup)), Offset(w * 0.5 - 8, y(sup)), _up, w: 1.4);
    _dash(c, Offset(w * 0.5 + 8, y(res)), Offset(w - 6, y(res)), _dn, w: 1.4);
    for (var i = 0; i < left.length; i++) {
      final k = left[i];
      _candle(c, lx + (i - 3) * (cw + 4), cw, k[0], k[1], k[2], k[3], y);
    }
    for (var i = 0; i < right.length; i++) {
      final k = right[i];
      _candle(c, rx + (i - 3) * (cw + 4), cw, k[0], k[1], k[2], k[3], y);
    }
    _txt(c, _l('حمایت', 'Support'), Offset(8, y(sup) + 2), _up, size: 10.5, bold: true);
    _txt(c, _l('مقاومت', 'Resistance'), Offset(w * 0.5 + 10, y(res) + 2), _dn, size: 10.5, bold: true);
    _pill(c, _l('خرید', 'BUY'), Offset(lx + 2 * (cw + 4), y(8)), _up);
    _pill(c, _l('فروش', 'SELL'), Offset(rx + 2 * (cw + 4), y(98) + 6), _dn);
    _txt(c, _l('چکش', 'Hammer'), Offset(lx + (cw + 4), y(0) - 2), Colors.white70, size: 9.5, center: true);
    _txt(c, _l('ستاره', 'Star'), Offset(rx + (cw + 4), y(0) - 2), Colors.white70, size: 9.5, center: true);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

// ---------------------------------------------------------------- اوردر خرید / فروش (سفارش حدی)

class _OrdersPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final h = s.height, w = s.width;
    double y(double v) => h - 14 - v / 100 * (h - 28);
    final cs = <List<double>>[[40, 56, 34, 52], [52, 70, 48, 66], [66, 72, 50, 54], [54, 58, 30, 34], [34, 60, 30, 58], [58, 84, 56, 80], [80, 86, 62, 66]];
    final cw = math.min(20.0, w / 12);
    final x0 = w * 0.18;
    for (var i = 0; i < cs.length; i++) {
      final k = cs[i];
      _candle(c, x0 + i * (cw + 14), cw, k[0], k[1], k[2], k[3], y);
    }
    // خرید حدی زیر قیمت، فروش حدی بالای قیمت
    _dash(c, Offset(w * 0.12, y(30)), Offset(w * 0.9, y(30)), _up, w: 1.4);
    _dash(c, Offset(w * 0.12, y(86)), Offset(w * 0.9, y(86)), _dn, w: 1.4);
    _pill(c, _l('اوردر خرید (حد)', 'BUY limit'), Offset(w * 0.12, y(30)), _up);
    _pill(c, _l('اوردر فروش (حد)', 'SELL limit'), Offset(w * 0.12, y(86)), _dn);
    _txt(c, _l('خرید پایین‌تر از قیمت، فروش بالاتر از قیمت', 'Buy below price, sell above price'), Offset(w * 0.5, 2), Colors.white70, size: 10, center: true);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

// ---------------------------------------------------------------- نمودارهای شماتیک EMA / MACD / RSI

enum _Demo { ema, macd, rsi, ma, bb, vol }

List<List<double>> _demoCandles(int n) {
  final out = <List<double>>[];
  var p = 100.0;
  for (var i = 0; i < n; i++) {
    final o = p;
    final cl = p + math.sin(i / 6.0) * 1.4 + math.sin(i / 2.3) * 0.7 + math.cos(i * 1.7) * 0.4;
    final hi = math.max(o, cl) + 0.5 + (i % 4) * 0.12;
    final lo = math.min(o, cl) - 0.5 - (i % 3) * 0.12;
    out.add(<double>[o, hi, lo, cl]);
    p = cl;
  }
  return out;
}

class _DemoPainter extends CustomPainter {
  _DemoPainter(this.kind);
  final _Demo kind;

  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    final n = 56;
    final cs = _demoCandles(n);
    final closes = <double>[for (final k in cs) k[3]];
    final hasSub = kind == _Demo.macd || kind == _Demo.rsi || kind == _Demo.vol;
    final mainH = hasSub ? h * 0.64 : h;
    var lo = double.infinity, hi = -double.infinity;
    for (final k in cs) {
      lo = math.min(lo, k[2]);
      hi = math.max(hi, k[1]);
    }
    final pad = (hi - lo) * 0.08;
    lo -= pad;
    hi += pad;
    double y(double v) => mainH - 6 - (v - lo) / (hi - lo) * (mainH - 24);
    final step = w / n;
    for (var i = 0; i < n; i++) {
      final k = cs[i];
      _candle(c, step * i + step / 2, step * 0.62, k[0], k[1], k[2], k[3], y);
    }
    Path linePath(List<double?> v) {
      final p = Path();
      var started = false;
      for (var i = 0; i < n && i < v.length; i++) {
        final val = v[i];
        if (val == null) continue;
        final x = step * i + step / 2;
        if (!started) {
          p.moveTo(x, y(val));
          started = true;
        } else {
          p.lineTo(x, y(val));
        }
      }
      return p;
    }

    if (kind == _Demo.ma) {
      c.drawPath(linePath(sma(closes, 20)), Paint()..color = _cMa20..style = PaintingStyle.stroke..strokeWidth = 1.8);
      c.drawPath(linePath(sma(closes, 50)), Paint()..color = _cMa50..style = PaintingStyle.stroke..strokeWidth = 1.8);
      _txt(c, 'MA 20', const Offset(6, 4), _cMa20, size: 10.5, bold: true);
      _txt(c, 'MA 50', const Offset(60, 4), _cMa50, size: 10.5, bold: true);
      return;
    }
    if (kind == _Demo.bb) {
      final b = bollinger(closes);
      final upper = linePath(b.up), lower = linePath(b.lo);
      final fill = Path();
      var started = false;
      for (var i = 0; i < n; i++) {
        final u = b.up[i];
        if (u == null) continue;
        final x = step * i + step / 2;
        if (!started) {
          fill.moveTo(x, y(u));
          started = true;
        } else {
          fill.lineTo(x, y(u));
        }
      }
      for (var i = n - 1; i >= 0; i--) {
        final l = b.lo[i];
        if (l == null) continue;
        fill.lineTo(step * i + step / 2, y(l));
      }
      fill.close();
      c.drawPath(fill, Paint()..color = _cBb.withValues(alpha: 0.10));
      c.drawPath(upper, Paint()..color = _cBb..style = PaintingStyle.stroke..strokeWidth = 1.3);
      c.drawPath(lower, Paint()..color = _cBb..style = PaintingStyle.stroke..strokeWidth = 1.3);
      c.drawPath(linePath(b.mid), Paint()..color = _cBb.withValues(alpha: 0.7)..style = PaintingStyle.stroke..strokeWidth = 1.3);
      _txt(c, _l('باند بالا', 'Upper band'), const Offset(6, 4), _cBb, size: 10, bold: true);
      _txt(c, _l('خط میانی (۲۰)', 'Middle (20)'), Offset(w * 0.4, 4), _cBb, size: 10, bold: true);
      _txt(c, _l('باند پایین', 'Lower band'), Offset(6, mainH - 16), _cBb, size: 10, bold: true);
      return;
    }
    if (kind == _Demo.ema) {
      final e9 = ema(closes, 9), e21 = ema(closes, 21);
      Path pth(List<double> e) {
        final p = Path();
        for (var i = 0; i < n; i++) {
          final x = step * i + step / 2;
          i == 0 ? p.moveTo(x, y(e[i])) : p.lineTo(x, y(e[i]));
        }
        return p;
      }
      c.drawPath(pth(e9), Paint()..color = _cEma9..style = PaintingStyle.stroke..strokeWidth = 1.8);
      c.drawPath(pth(e21), Paint()..color = _cEma21..style = PaintingStyle.stroke..strokeWidth = 1.8);
      for (var i = 22; i < n; i++) {
        final x = step * i + step / 2;
        if (e9[i - 1] <= e21[i - 1] && e9[i] > e21[i]) _pill(c, _l('خرید', 'BUY'), Offset(x, y(cs[i][2]) + 16), _up);
        if (e9[i - 1] >= e21[i - 1] && e9[i] < e21[i]) _pill(c, _l('فروش', 'SELL'), Offset(x, y(cs[i][1]) - 16), _dn);
      }
      _txt(c, 'EMA 9', const Offset(6, 4), _cEma9, size: 10.5, bold: true);
      _txt(c, 'EMA 21', const Offset(56, 4), _cEma21, size: 10.5, bold: true);
      return;
    }
    // پنل پایین
    final top = mainH + 4, ph = h - top - 4;
    c.drawLine(Offset(0, top - 2), Offset(w, top - 2), Paint()..color = gLine..strokeWidth = 1);
    if (kind == _Demo.vol) {
      var vmax = 0.0;
      final vols = <double>[for (var i = 0; i < n; i++) (cs[i][1] - cs[i][2]) * (1 + (i % 5) * 0.35) + 0.2];
      for (final v in vols) {
        vmax = math.max(vmax, v);
      }
      for (var i = 0; i < n; i++) {
        final x = step * i + step / 2;
        final vh = vols[i] / vmax * (ph - 14);
        final upc = cs[i][3] >= cs[i][0];
        c.drawRect(Rect.fromLTRB(x - step * 0.3, top + ph - vh, x + step * 0.3, top + ph), Paint()..color = (upc ? _up : _dn).withValues(alpha: 0.6));
      }
      _txt(c, _l('حجم (Vol)', 'Volume'), Offset(6, top + 2), gMuted, size: 10, bold: true);
      return;
    }
    if (kind == _Demo.macd) {
      final m = macd(closes);
      var amp = 0.0;
      for (var i = 0; i < n; i++) {
        amp = math.max(amp, math.max(m.macd[i].abs(), math.max(m.signal[i].abs(), m.hist[i].abs())));
      }
      if (amp == 0) amp = 1;
      final mid = top + ph / 2;
      double yy(double v) => mid - v / amp * (ph / 2 - 3);
      c.drawLine(Offset(0, mid), Offset(w, mid), Paint()..color = gLine..strokeWidth = 0.8);
      final pm = Path(), ps = Path();
      for (var i = 0; i < n; i++) {
        final x = step * i + step / 2;
        final hv = m.hist[i];
        c.drawRect(Rect.fromLTRB(x - step * 0.3, hv >= 0 ? yy(hv) : mid, x + step * 0.3, hv >= 0 ? mid : yy(hv)), Paint()..color = (hv >= 0 ? _up : _dn).withValues(alpha: 0.55));
        if (i == 0) {
          pm.moveTo(x, yy(m.macd[i]));
          ps.moveTo(x, yy(m.signal[i]));
        } else {
          pm.lineTo(x, yy(m.macd[i]));
          ps.lineTo(x, yy(m.signal[i]));
        }
      }
      c.drawPath(pm, Paint()..color = _cMacd..style = PaintingStyle.stroke..strokeWidth = 1.6);
      c.drawPath(ps, Paint()..color = _cSig..style = PaintingStyle.stroke..strokeWidth = 1.6);
      for (var i = 28; i < n; i++) {
        final x = step * i + step / 2;
        if (m.macd[i - 1] <= m.signal[i - 1] && m.macd[i] > m.signal[i]) _pill(c, _l('خرید', 'BUY'), Offset(x, y(cs[i][2]) + 16), _up);
        if (m.macd[i - 1] >= m.signal[i - 1] && m.macd[i] < m.signal[i]) _pill(c, _l('فروش', 'SELL'), Offset(x, y(cs[i][1]) - 16), _dn);
      }
      _txt(c, 'MACD', Offset(6, top + 2), _cMacd, size: 10, bold: true);
      _txt(c, _l('سیگنال', 'Signal'), Offset(50, top + 2), _cSig, size: 10, bold: true);
    } else {
      final r = rsi(closes, 9);
      double yy(double v) => top + ph - v / 100 * ph;
      for (final v in <double>[30, 70]) {
        _dash(c, Offset(0, yy(v)), Offset(w, yy(v)), gMuted);
        _txt(c, v.toStringAsFixed(0), Offset(w - 22, yy(v) - 12), gMuted, size: 9.5);
      }
      final p = Path();
      var started = false;
      for (var i = 0; i < n; i++) {
        final v = r[i];
        if (v == null) continue;
        final x = step * i + step / 2;
        if (!started) {
          p.moveTo(x, yy(v));
          started = true;
        } else {
          p.lineTo(x, yy(v));
        }
      }
      c.drawPath(p, Paint()..color = const Color(0xffb28cff)..style = PaintingStyle.stroke..strokeWidth = 1.8);
      _txt(c, 'RSI', Offset(6, top + 2), const Color(0xffb28cff), size: 10, bold: true);
      _txt(c, _l('اشباع خرید ≥ ۷۰', 'Overbought ≥ 70'), Offset(w * 0.45, top + 2), _dn, size: 9.5);
      _txt(c, _l('اشباع فروش ≤ ۳۰', 'Oversold ≤ 30'), Offset(w * 0.45, top + ph - 14), _up, size: 9.5);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
