import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../groups/group_ui.dart';
import 'trade_texts.dart';

const Color _ok = Color(0xff29e0ad);
const Color _bad = Color(0xffff5b6e);

/// یک سؤال چهارگزینه‌ای: گزینه‌ی درست + سه گزینه‌ی غلط (ترتیب گزینه‌ها هنگام نمایش به‌هم می‌ریزد).
class _Q {
  const _Q(this.faQ, this.faOk, this.faBad, this.enQ, this.enOk, this.enBad);
  final String faQ, faOk, enQ, enOk;
  final List<String> faBad, enBad;
}

/// آزمون کوتاه بعد از هر درس: ۳ سؤال، هر پاسخ درست ۱۰ امتیاز آموزشی.
/// بهترین نتیجه‌ی هر درس روی گوشی ذخیره می‌شود و امتیاز فقط برای بهتر شدن نتیجه اضافه می‌شود
/// (تکرار آزمون امتیاز بی‌نهایت نمی‌دهد).
class TradeQuiz {
  TradeQuiz._();
  static const String _k = 'cyrus_trade_quiz_v1';
  static const int perCorrect = 10;

  static Future<Map<int, int>> loadBest() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_k);
      if (raw == null) return <int, int>{};
      final j = jsonDecode(raw);
      if (j is! Map) return <int, int>{};
      return <int, int>{for (final e in j.entries) int.tryParse('${e.key}') ?? -1: (e.value as num).toInt()};
    } catch (_) {
      return <int, int>{};
    }
  }

  static int totalPoints(Map<int, int> best) => best.values.fold<int>(0, (a, b) => a + b) * perCorrect;

  /// نتیجه‌ی تازه را ثبت می‌کند و امتیاز تازه‌ی به‌دست‌آمده (۰ یا بیشتر) را برمی‌گرداند.
  static Future<int> record(int lesson, int correct) async {
    final best = await loadBest();
    final old = best[lesson] ?? 0;
    if (correct <= old) return 0;
    best[lesson] = correct;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_k, jsonEncode(<String, int>{for (final e in best.entries) '${e.key}': e.value}));
    } catch (_) {}
    return (correct - old) * perCorrect;
  }

  static int get lessonCount => _bank.length;

  static List<_Q> forLesson(int i) => i >= 0 && i < _bank.length ? _bank[i] : const <_Q>[];

  // ترتیب درس‌ها دقیقاً همان ترتیب نمایش در تب «آموزش» است (۰ تا ۱۹).
  static const List<List<_Q>> _bank = <List<_Q>>[
    // 0 نمودار کندلی یا خطی
    <_Q>[
      _Q('هر کندل کدام چهار قیمت را نشان می‌دهد؟', 'باز، بسته، بالاترین، پایین‌ترین', <String>['فقط باز و بسته', 'خرید، فروش، حجم، زمان', 'میانگین، مجموع، کارمزد، اهرم'], 'Which four prices does a candle show?', 'Open, close, high, low', <String>['Only open and close', 'Buy, sell, volume, time', 'Average, sum, fee, leverage']),
      _Q('نمودار خطی کدام قیمت‌ها را به هم وصل می‌کند؟', 'قیمت بسته‌شدن', <String>['بالاترین قیمت', 'قیمت باز شدن', 'حجم معاملات'], 'Which prices does the line chart join?', 'Closing prices', <String>['Highest prices', 'Opening prices', 'Trade volume']),
      _Q('تایم‌فریم کوچک‌تر (مثل ۱ دقیقه) معمولاً یعنی؟', 'حرکت‌های ریزتر و نویز بیشتر', <String>['نویز کمتر و روند کلی بهتر', 'کارمزد کمتر', 'سود تضمین‌شده'], 'A smaller timeframe (like 1 minute) usually means?', 'Finer moves and more noise', <String>['Less noise and a better overall trend', 'Lower fees', 'Guaranteed profit']),
    ],
    // 1 کار با نمودار
    <_Q>[
      _Q('برای زوم کردن نمودار با انگشت چه باید کرد؟', 'با دو انگشت', <String>['با یک انگشت', 'با تکان دادن گوشی', 'زوم وجود ندارد'], 'How do you zoom the chart with your fingers?', 'With two fingers', <String>['With one finger', 'By shaking the phone', 'There is no zoom']),
      _Q('کشیدن اعداد قیمت در محور سمت راست چه می‌کند؟', 'بزرگ‌نمایی و جابه‌جایی عمودی', <String>['تایم‌فریم را عوض می‌کند', 'همه خط‌ها را پاک می‌کند', 'نماد را عوض می‌کند'], 'What does dragging the price numbers on the right axis do?', 'Changes vertical zoom and position', <String>['Changes the timeframe', 'Deletes all lines', 'Changes the symbol']),
      _Q('اگر نمودار شلوغ شد چه پیشنهادی داده شده است؟', 'فقط یکی دو اندیکاتور روشن بماند', <String>['همه اندیکاتورها روشن شوند', 'اهرم بالا برده شود', 'برنامه بسته شود'], 'If the chart gets crowded, what is suggested?', 'Keep only one or two indicators on', <String>['Turn every indicator on', 'Raise the leverage', 'Close the app']),
    ],
    // 2 MA
    <_Q>[
      _Q('MA 20 (آبی) چیست؟', 'میانگین قیمت بسته‌شدن ۲۰ کندل اخیر', <String>['میانگین ۵۰ کندل اخیر', 'بالاترین قیمت ۲۰ کندل', 'مجموع حجم ۲۰ کندل'], 'What is the blue MA 20?', 'Average closing price of the last 20 candles', <String>['Average of the last 50 candles', 'Highest price of 20 candles', 'Sum of volume of 20 candles']),
      _Q('قیمت بالای MA با شیب رو به بالا نشانه‌ی چیست؟', 'روند صعودی', <String>['روند نزولی', 'اشباع فروش', 'بسته بودن بازار'], 'Price above a rising MA suggests?', 'An uptrend', <String>['A downtrend', 'Oversold', 'A closed market']),
      _Q('ضعف اصلی MA چیست؟', 'همیشه کمی عقب است و در بازار خنثی سیگنال دروغ زیاد می‌دهد', <String>['هیچ‌وقت سیگنال نمی‌دهد', 'فقط حجم را نشان می‌دهد', 'قیمت آینده را دقیق می‌گوید'], 'What is the main weakness of an MA?', 'It lags and gives many false signals in a flat market', <String>['It never gives signals', 'It only shows volume', 'It tells the exact future price']),
    ],
    // 3 EMA
    <_Q>[
      _Q('تفاوت EMA با MA چیست؟', 'به قیمت‌های تازه وزن بیشتری می‌دهد', <String>['به قیمت‌های قدیمی وزن بیشتر می‌دهد', 'حجم را حساب می‌کند', 'فقط روی نمودار ۱ ساعته کار می‌کند'], 'How does EMA differ from MA?', 'It gives more weight to recent prices', <String>['It gives more weight to old prices', 'It counts volume', 'It only works on the 1h chart']),
      _Q('روی نمودار رنگ EMA 9 و EMA 21 چیست؟', '۹ نارنجی و ۲۱ سبز', <String>['۹ سبز و ۲۱ نارنجی', 'هر دو آبی', 'هر دو قرمز'], 'What colors are EMA 9 and EMA 21 on the chart?', '9 is orange, 21 is green', <String>['9 is green, 21 is orange', 'Both blue', 'Both red']),
      _Q('در بازار رنج (خنثی) EMA چه می‌کند؟', 'دو خط مدام همدیگر را قطع می‌کنند و سیگنال دروغ زیاد می‌شود', <String>['سیگنال‌ها دقیق‌تر می‌شوند', 'خطوط ثابت می‌مانند', 'EMA خاموش می‌شود'], 'What happens to EMA in a ranging market?', 'The two lines keep crossing and false signals increase', <String>['Signals become more accurate', 'The lines stay fixed', 'EMA turns off']),
    ],
    // 4 BB
    <_Q>[
      _Q('باند بولینگر روی نمودار از چه ساخته شده است؟', 'میانگین ۲۰ کندل و دو باند به فاصله‌ی ۲ برابر انحراف معیار', <String>['میانگین ۵۰ کندل و یک باند', 'فقط حجم معاملات', 'RSI و MACD'], 'What is the Bollinger Band built from?', 'A 20-candle average and two bands 2 standard deviations away', <String>['A 50-candle average and one band', 'Only trade volume', 'RSI and MACD']),
      _Q('تنگ شدن شدید باندها معمولاً چه معنی دارد؟', 'قبل از یک حرکت قوی می‌آید ولی جهت آن را نمی‌گوید', <String>['حتماً صعود می‌شود', 'حتماً نزول می‌شود', 'بازار بسته است'], 'What does a strong squeeze of the bands usually mean?', 'A strong move often follows, but it does not tell the direction', <String>['Price will surely rise', 'Price will surely fall', 'The market is closed']),
      _Q('در یک روند قوی قیمت چه کاری می‌تواند بکند؟', 'مدت‌ها «روی» یک باند حرکت کند', <String>['حتماً فوراً به خط میانی برگردد', 'باندها را حذف کند', 'همیشه وسط باندها بماند'], 'In a strong trend, what can price do?', 'Ride along one band for a long time', <String>['Always return to the middle line at once', 'Remove the bands', 'Always stay in the middle']),
    ],
    // 5 Vol
    <_Q>[
      _Q('میله‌ی حجم سبز مربوط به چه کندلی است؟', 'کندل صعودی', <String>['کندل نزولی', 'کندل بدون حجم', 'کندل دوجی'], 'A green volume bar belongs to which candle?', 'A rising candle', <String>['A falling candle', 'A candle with no volume', 'A doji candle']),
      _Q('شکست یک سطح با حجم کم چگونه است؟', 'بیشتر احتمال دارد دروغین باشد', <String>['حتماً معتبر است', 'از شکست با حجم زیاد معتبرتر است', 'یعنی روند عوض شد'], 'What about a breakout with low volume?', 'It is more likely to be false', <String>['It is surely valid', 'It is more reliable than a high-volume one', 'It means the trend changed']),
      _Q('حرکت قیمت همراه با حجم بالا چه حالتی دارد؟', 'معتبرتر است', <String>['بی‌اعتبار است', 'بی‌اهمیت است', 'یعنی کارمزد کم است'], 'A price move with high volume is?', 'More reliable', <String>['Unreliable', 'Unimportant', 'A sign of low fees']),
    ],
    // 6 RSI و MACD
    <_Q>[
      _Q('RSI بالای ۷۰ را چه می‌گویند؟', 'اشباع خرید', <String>['اشباع فروش', 'روند نزولی', 'حجم بالا'], 'What is RSI above 70 called?', 'Overbought', <String>['Oversold', 'Downtrend', 'High volume']),
      _Q('آیا RSI دستور خرید یا فروش می‌دهد؟', 'نه، فقط شدت حرکت را نشان می‌دهد', <String>['بله، بالای ۷۰ یعنی بخر', 'بله، زیر ۳۰ یعنی بفروش', 'بله، عدد ۵۰ یعنی بخر'], 'Does RSI give buy or sell orders?', 'No, it only shows the strength of the move', <String>['Yes, above 70 means buy', 'Yes, below 30 means sell', 'Yes, 50 means buy']),
      _Q('وقتی خط آبی MACD بالای خط زرد (سیگنال) برود چه می‌شود؟', 'شتاب صعودی می‌شود', <String>['شتاب نزولی می‌شود', 'قیمت حتماً می‌ریزد', 'حجم صفر می‌شود'], 'When the blue MACD line goes above the yellow signal line?', 'Momentum turns bullish', <String>['Momentum turns bearish', 'Price surely falls', 'Volume becomes zero']),
    ],
    // 7 خط‌های SL TP اوردر
    <_Q>[
      _Q('حد ضرر (SL) برای چیست؟', 'بستن معامله در قیمتی مشخص تا ضرر بیشتر نشود', <String>['افزایش خودکار اهرم', 'ورود دوباره به بازار', 'رساندن سود به صفر'], 'What is a stop loss (SL) for?', 'Closing the trade at a set price so the loss stops growing', <String>['Raising leverage automatically', 'Re-entering the market', 'Reducing profit to zero']),
      _Q('«تأیید خطوط» چه می‌کند؟', 'خط‌ها را قفل می‌کند و جدول نهایی را می‌سازد', <String>['معامله را می‌بندد', 'همه خط‌ها را پاک می‌کند', 'اهرم را ۱۰ می‌کند'], 'What does “Confirm lines” do?', 'Locks the lines and builds the final table', <String>['Closes the trade', 'Deletes all lines', 'Sets leverage to 10']),
      _Q('کلید «اوردر» (خط سفید) برای چیست؟', 'ورود در قیمت دلخواه (سفارش حدی)', <String>['بستن فوری همه معامله‌ها', 'نمایش حجم', 'تغییر نماد'], 'What is the “Order” key (white line) for?', 'Entering at a price of your choice (limit order)', <String>['Closing all trades at once', 'Showing volume', 'Changing the symbol']),
    ],
    // 8 اهرم و لیکوییدیشن
    <_Q>[
      _Q('حداقل مبلغ ورود (مارجین) در این بخش چقدر است؟', '۲۵۰', <String>['۱۰', '۱۰۰', '۱۰۰۰'], 'What is the minimum entry amount (margin) here?', '250', <String>['10', '100', '1000']),
      _Q('اهرم x4 یعنی چه؟', 'اندازه‌ی معامله ۴ برابر مبلغ ورود است', <String>['سود ۴ برابر تضمین می‌شود', 'چهار معامله هم‌زمان باز می‌شود', 'کارمزد حذف می‌شود'], 'What does leverage x4 mean?', 'The trade size is 4 times the entry amount', <String>['A 4x profit is guaranteed', 'Four trades open at once', 'The fee is removed']),
      _Q('با بالا رفتن اهرم، قیمت لیکوییدیشن چه می‌شود؟', 'به قیمت ورود نزدیک‌تر می‌شود', <String>['از قیمت ورود دورتر می‌شود', 'تغییری نمی‌کند', 'حذف می‌شود'], 'As leverage rises, the liquidation price?', 'Moves closer to the entry price', <String>['Moves farther from entry', 'Does not change', 'Disappears']),
    ],
    // 9 کدام اندیکاتور برای چه کاری
    <_Q>[
      _Q('کدام اندیکاتور برای سنجش نوسان است؟', 'BB (باند بولینگر)', <String>['EMA', 'Vol', 'MA'], 'Which indicator measures volatility?', 'BB (Bollinger Bands)', <String>['EMA', 'Vol', 'MA']),
      _Q('استفاده از چند اندیکاتور هم‌خانواده (مثلاً MA و EMA با هم) چه می‌کند؟', 'اطلاعات تازه‌ی زیادی اضافه نمی‌کند', <String>['حتماً دقت را دو برابر می‌کند', 'سود را تضمین می‌کند', 'حجم را حذف می‌کند'], 'What does using several similar indicators (e.g. MA and EMA together) do?', 'It adds little new information', <String>['It surely doubles accuracy', 'It guarantees profit', 'It removes volume']),
      _Q('آیا اندیکاتوری سود تضمین می‌کند؟', 'نه، حد ضرر و ریسک کوچک همیشه لازم است', <String>['بله، RSI', 'بله، MACD', 'بله، EMA'], 'Does any indicator guarantee profit?', 'No, a stop loss and small risk are always needed', <String>['Yes, RSI', 'Yes, MACD', 'Yes, EMA']),
    ],
    // 10 آناتومی کندل
    <_Q>[
      _Q('«بدنه»ی کندل کدام فاصله است؟', 'فاصله‌ی قیمت باز و بسته', <String>['فاصله‌ی بالاترین و پایین‌ترین', 'فقط حجم', 'فاصله‌ی دو کندل'], 'What is a candle’s “body”?', 'The distance between open and close', <String>['The distance between high and low', 'Only the volume', 'The gap between two candles']),
      _Q('کندل سبز یعنی؟', 'قیمت بسته‌شدن بالاتر از باز شدن بوده', <String>['قیمت بسته‌شدن پایین‌تر از باز شدن بوده', 'قیمت تغییر نکرده', 'حجم کم بوده'], 'A green candle means?', 'The close was higher than the open', <String>['The close was lower than the open', 'Price did not change', 'Volume was low']),
      _Q('سایه‌ی بلند معمولاً نشان می‌دهد؟', 'قیمت تا آنجا رفته ولی برگشته است', <String>['قیمت بدون برگشت ادامه داده', 'حجم صفر بوده', 'بازار تعطیل بوده'], 'A long wick usually shows?', 'Price went there but came back', <String>['Price continued without return', 'Volume was zero', 'The market was closed']),
    ],
    // 11 کندل‌های تکی
    <_Q>[
      _Q('دوجی چیست؟', 'باز و بسته تقریباً برابرند؛ بازار مردد است', <String>['بدنه‌ی بزرگ سبز', 'کندل بدون سایه', 'نشانه‌ی حجم بالا'], 'What is a doji?', 'Open and close almost equal; the market is undecided', <String>['A big green body', 'A candle with no wicks', 'A sign of high volume']),
      _Q('چکش (Hammer) چه شکلی است؟', 'بدنه‌ی کوچک بالا و سایه‌ی بلند پایین', <String>['بدنه‌ی کوچک پایین و سایه‌ی بلند بالا', 'بدون سایه', 'دو کندل پشت‌هم'], 'What does a hammer look like?', 'Small body on top and a long lower wick', <String>['Small body at the bottom and a long upper wick', 'No wicks', 'Two candles in a row']),
      _Q('ماروبوزو چیست؟', 'کندل تقریباً بدون سایه با بدنه‌ی پرقدرت', <String>['بدنه‌ی کوچک با سایه‌های بلند', 'همان دوجی', 'الگوی سه‌کندلی'], 'What is a marubozu?', 'A candle with almost no wicks and a strong body', <String>['A small body with long wicks', 'The same as a doji', 'A three-candle pattern']),
    ],
    // 12 الگوهای چندکندلی
    <_Q>[
      _Q('پوشاننده‌ی صعودی (Bullish Engulfing) چیست؟', 'کندل سبزی که بدنه‌ی کندل قرمز قبلی را کامل می‌پوشاند', <String>['کندل قرمزی که سبز را می‌پوشاند', 'دو دوجی پشت‌هم', 'سه کندل سبز کوچک'], 'What is a Bullish Engulfing?', 'A green candle fully covering the previous red body', <String>['A red candle covering a green one', 'Two dojis in a row', 'Three small green candles']),
      _Q('ستاره‌ی صبحگاهی از چند کندل ساخته می‌شود؟', 'سه کندل', <String>['یک کندل', 'دو کندل', 'پنج کندل'], 'How many candles make a morning star?', 'Three', <String>['One', 'Two', 'Five']),
      _Q('چرا هیچ الگویی تنها کافی نیست؟', 'جای الگو روی نمودار (حمایت، مقاومت، روند) مهم‌تر از شکل آن است', <String>['چون الگوها رنگی نیستند', 'چون برنامه اجازه نمی‌دهد', 'چون حجم همیشه صفر است'], 'Why is no pattern enough alone?', 'Its place on the chart (support, resistance, trend) matters more than its shape', <String>['Because patterns have no color', 'Because the app does not allow it', 'Because volume is always zero']),
    ],
    // 13 حمایت مقاومت پین‌بار
    <_Q>[
      _Q('حمایت چیست؟', 'سطحی که قیمت چند بار از آن برگشته و بالا رفته', <String>['سطحی که قیمت چند بار به آن خورده و پایین آمده', 'یک خط روند نزولی', 'میانگین ۲۰ کندل'], 'What is support?', 'A level price bounced up from several times', <String>['A level price hit and fell from several times', 'A falling trend line', 'A 20-candle average']),
      _Q('پین‌بار چیست؟', 'کندلی با سایه‌ی بلند که سطح را لمس می‌کند و برمی‌گردد', <String>['کندل بدون سایه', 'دو کندل هم‌رنگ', 'میله‌ی حجم'], 'What is a pin bar?', 'A long-wick candle that touches a level and turns back', <String>['A candle with no wicks', 'Two same-color candles', 'A volume bar']),
      _Q('حد ضرر را کجا بگذاریم؟', 'درست پشت سطح یا پشت سایه‌ی کندل', <String>['خیلی دور از سطح', 'نباید گذاشت', 'دقیقاً روی قیمت ورود'], 'Where should the stop loss go?', 'Just behind the level or the candle wick', <String>['Far from the level', 'It should not be set', 'Exactly on the entry price']),
    ],
    // 14 اسکلپ چیست
    <_Q>[
      _Q('اسکلپ معمولاً روی کدام تایم‌فریم‌هاست؟', '۱ و ۵ دقیقه', <String>['۱ ماه', '۱ سال', '۱ هفته'], 'Scalping is usually done on which timeframes?', '1 and 5 minutes', <String>['1 month', '1 year', '1 week']),
      _Q('چرا کارمزد در اسکلپ اهمیت زیادی دارد؟', 'چون سود هر معامله کوچک است', <String>['چون کارمزد صفر است', 'چون اهرم ممنوع است', 'چون سود هر معامله بزرگ است'], 'Why do fees matter a lot in scalping?', 'Because profit per trade is small', <String>['Because the fee is zero', 'Because leverage is banned', 'Because profit per trade is big']),
      _Q('چند ضرر کوچک بدون حد ضرر و نسبت سود به ضرر مناسب چه می‌کند؟', 'می‌تواند همه‌ی سودها را بخورد', <String>['اثری ندارد', 'خودش سود می‌شود', 'کارمزد را برمی‌گرداند'], 'What can a few small losses without a stop loss and a good reward-to-risk ratio do?', 'Eat all the profits', <String>['Nothing', 'Turn into profit', 'Refund the fee']),
    ],
    // 15 اسکلپ EMA
    <_Q>[
      _Q('کدام حالت دنبال خرید است؟', 'EMA ۹ از پایین EMA ۲۱ را بالا بزند و قیمت بالای هر دو بسته شود', <String>['EMA ۹ زیر EMA ۲۱ برود', 'قیمت زیر هر دو بسته شود', 'دو خط هیچ‌وقت همدیگر را قطع نکنند'], 'Which case looks for a buy?', 'EMA 9 crosses above EMA 21 and price closes above both', <String>['EMA 9 goes below EMA 21', 'Price closes below both', 'The lines never cross']),
      _Q('EMA ۹ در مقایسه با EMA ۲۱ چگونه است؟', 'سریع‌تر است', <String>['کندتر است', 'هیچ تفاوتی ندارد', 'فقط حجم را نشان می‌دهد'], 'How is EMA 9 compared with EMA 21?', 'Faster', <String>['Slower', 'No difference', 'It only shows volume']),
      _Q('در بازار رنج با این روش چه باید کرد؟', 'صبر کنید؛ سیگنال دروغ زیاد است', <String>['حتماً وارد شوید', 'اهرم را ۱۰ کنید', 'حد ضرر را حذف کنید'], 'What to do with this method in a ranging market?', 'Wait; false signals are common', <String>['Always enter', 'Set leverage to 10', 'Remove the stop loss']),
    ],
    // 16 اسکلپ MACD
    <_Q>[
      _Q('MACD از چه ساخته می‌شود؟', 'دو خط (MACD و سیگنال) و یک هیستوگرام', <String>['فقط یک خط', 'فقط میله‌های حجم', 'سه سایه'], 'What is MACD made of?', 'Two lines (MACD and signal) and a histogram', <String>['Only one line', 'Only volume bars', 'Three wicks']),
      _Q('MACD بالای سیگنال و هیستوگرام مثبت یعنی؟', 'روند کوتاه‌مدت صعودی', <String>['روند کوتاه‌مدت نزولی', 'بازار بسته است', 'اشباع فروش'], 'MACD above signal with a positive histogram means?', 'A bullish short-term trend', <String>['A bearish short-term trend', 'The market is closed', 'Oversold']),
      _Q('برای کم کردن سیگنال‌های اشتباه MACD چه کنیم؟', 'کنار حمایت/مقاومت یا RSI ببینیم', <String>['اهرم را بالا ببریم', 'حد ضرر را برداریم', 'تایم‌فریم را ۱ سال کنیم'], 'How to reduce false MACD signals?', 'Read it together with support/resistance or RSI', <String>['Raise leverage', 'Remove the stop loss', 'Switch to a 1-year timeframe']),
    ],
    // 17 اسکلپ RSI
    <_Q>[
      _Q('آیا اشباع خرید یعنی حتماً قیمت می‌ریزد؟', 'نه؛ در روند قوی RSI مدت‌ها بالای ۷۰ می‌ماند', <String>['بله، فوراً', 'بله، فقط روی ۱ ساعته', 'بله، با اهرم بالا'], 'Does overbought mean price will surely fall?', 'No; in a strong trend RSI can stay above 70 for long', <String>['Yes, immediately', 'Yes, only on 1h', 'Yes, with high leverage']),
      _Q('RSI زیر ۳۰ را چه می‌گویند؟', 'اشباع فروش', <String>['اشباع خرید', 'روند صعودی', 'حجم بالا'], 'What is RSI below 30 called?', 'Oversold', <String>['Overbought', 'Uptrend', 'High volume']),
      _Q('برگشت RSI از نواحی افراطی را با چه تأیید کنیم؟', 'کندل برگشتی و سطح حمایت/مقاومت', <String>['تأیید لازم نیست', 'فقط اهرم', 'رنگ پس‌زمینه'], 'How to confirm an RSI turn from extreme zones?', 'A reversal candle and a support/resistance level', <String>['No confirmation needed', 'Only leverage', 'Background color']),
    ],
    // 18 اسکلپ پرایس اکشن
    <_Q>[
      _Q('پرایس اکشن یعنی؟', 'تحلیل فقط حرکت خود قیمت بدون اندیکاتور سنگین', <String>['فقط استفاده از RSI', 'فقط استفاده از حجم', 'فقط استفاده از EMA'], 'Price action means?', 'Reading price movement itself without heavy indicators', <String>['Using only RSI', 'Using only volume', 'Using only EMA']),
      _Q('در مثال خرید با چکش روی حمایت، حد ضرر کجاست؟', 'کمی زیر سایه', <String>['بالای قیمت ورود', 'دقیقاً روی ورود', 'حد ضرر لازم نیست'], 'In the hammer-on-support buy example, where is the stop loss?', 'Slightly below the wick', <String>['Above the entry', 'Exactly at entry', 'No stop loss needed']),
      _Q('در مثال فروش، کدام کندل روی مقاومت دیده می‌شود؟', 'ستاره‌ی دنباله‌دار', <String>['چکش', 'دوجی سبز روی حمایت', 'ماروبوزوی سبز'], 'In the sell example, which candle appears at resistance?', 'Shooting star', <String>['Hammer', 'A green doji on support', 'A green marubozu']),
    ],
    // 19 جمع‌بندی
    <_Q>[
      _Q('ریسک هر معامله چقدر کوچک نگه داشته شود؟ (مثال درس)', 'حدود ۱٪ سرمایه', <String>['۵۰٪ سرمایه', '۱۰۰٪ سرمایه', 'محدودیتی ندارد'], 'How small should the risk per trade be? (lesson example)', 'About 1% of capital', <String>['50% of capital', '100% of capital', 'No limit']),
      _Q('بعد از چند ضرر پشت‌هم چه باید کرد؟', 'استراحت کنید و اهرم را بالا نبرید', <String>['اهرم را بالا ببرید تا جبران شود', 'مبلغ ورود را دو برابر کنید', 'حد ضرر را بردارید'], 'After several losses in a row?', 'Take a break and do not raise leverage', <String>['Raise leverage to recover', 'Double the entry amount', 'Remove the stop loss']),
      _Q('اولین مورد چک‌لیست قبل از ورود چیست؟', 'جهت روند کوتاه‌مدت با EMA ۹/۲۱', <String>['رنگ پس‌زمینه', 'فقط حجم', 'اهرم بیشتر'], 'What is the first item on the pre-entry checklist?', 'Short-term trend direction with EMA 9/21', <String>['Background color', 'Only volume', 'More leverage']),
    ],
  ];

  /// گزینه‌ها با ترتیب ثابت ولی به‌هم‌ریخته برای هر سؤال (درست بودن را با متن گزینه می‌سنجیم، نه جایگاه).
  static List<String> options(_Q q, int seed) {
    final fa = TT.fa;
    final list = <String>[fa ? q.faOk : q.enOk, ...(fa ? q.faBad : q.enBad)];
    list.shuffle(math.Random(seed));
    return list;
  }
}

/// پنجره‌ی آزمون کوتاه یک درس
Future<void> showLessonQuiz(BuildContext context, int lesson, String title) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => Directionality(textDirection: gDir, child: _QuizDialog(lesson: lesson, title: title)),
  );
}

class _QuizDialog extends StatefulWidget {
  const _QuizDialog({required this.lesson, required this.title});
  final int lesson;
  final String title;

  @override
  State<_QuizDialog> createState() => _QuizDialogState();
}

class _QuizDialogState extends State<_QuizDialog> {
  int _i = 0;
  int _score = 0;
  String? _picked;
  bool _done = false;
  int _gained = 0;
  int _total = 0;

  List<_Q> get _qs => TradeQuiz.forLesson(widget.lesson);

  Future<void> _finish() async {
    final gained = await TradeQuiz.record(widget.lesson, _score);
    final total = TradeQuiz.totalPoints(await TradeQuiz.loadBest());
    if (!mounted) return;
    setState(() {
      _done = true;
      _gained = gained;
      _total = total;
    });
  }

  @override
  Widget build(BuildContext context) {
    final fa = TT.fa;
    final qs = _qs;
    final head = Text('🧠 ${fa ? 'آزمون کوتاه' : 'Quick quiz'} · ${widget.title}', style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 14.5, height: 1.6));
    if (qs.isEmpty) {
      return AlertDialog(
        backgroundColor: gPanel,
        title: head,
        content: Text(fa ? 'برای این درس هنوز آزمونی نیست.' : 'No quiz for this lesson yet.', style: const TextStyle(color: Colors.white)),
        actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(fa ? 'بستن' : 'Close', style: const TextStyle(color: gGold)))],
      );
    }
    if (_done) {
      final emoji = _score == qs.length ? '🏆' : (_score >= 2 ? '👏' : '📘');
      return AlertDialog(
        backgroundColor: gPanel,
        title: head,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$emoji ${fa ? 'نتیجه' : 'Score'}: $_score / ${qs.length}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18)),
            const SizedBox(height: 8),
            Text(
              _gained > 0
                  ? (fa ? '+$_gained امتیاز آموزشی گرفتید.' : 'You earned +$_gained learning points.')
                  : (fa ? 'امتیاز تازه‌ای اضافه نشد؛ برای امتیاز بیشتر باید از بهترین نتیجه‌ی قبلی بهتر شوید.' : 'No new points; beat your previous best to earn more.'),
              style: const TextStyle(color: gMuted, height: 1.7, fontSize: 13),
            ),
            const SizedBox(height: 6),
            Text(fa ? 'مجموع امتیاز آموزشی: $_total' : 'Total learning points: $_total', style: const TextStyle(color: gGold, fontWeight: FontWeight.w800)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => setState(() {
              _i = 0;
              _score = 0;
              _picked = null;
              _done = false;
            }),
            child: Text(fa ? 'تکرار' : 'Retry', style: const TextStyle(color: gMuted)),
          ),
          TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(fa ? 'بستن' : 'Close', style: const TextStyle(color: gGold, fontWeight: FontWeight.w900))),
        ],
      );
    }
    final q = qs[_i];
    final opts = TradeQuiz.options(q, widget.lesson * 31 + _i * 7 + 3);
    final right = fa ? q.faOk : q.enOk;
    final answered = _picked != null;
    return AlertDialog(
      backgroundColor: gPanel,
      title: head,
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${fa ? 'سؤال' : 'Question'} ${_i + 1} / ${qs.length}', style: const TextStyle(color: gMuted, fontSize: 12)),
            const SizedBox(height: 6),
            Text(fa ? q.faQ : q.enQ, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, height: 1.7)),
            const SizedBox(height: 10),
            for (final o in opts)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: answered
                      ? null
                      : () => setState(() {
                            _picked = o;
                            if (o == right) _score++;
                          }),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: !answered
                          ? gBg
                          : (o == right ? _ok.withValues(alpha: 0.18) : (o == _picked ? _bad.withValues(alpha: 0.18) : gBg)),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: !answered ? gLine : (o == right ? _ok : (o == _picked ? _bad : gLine))),
                    ),
                    child: Text(o, style: const TextStyle(color: Colors.white, height: 1.6, fontSize: 13.5)),
                  ),
                ),
              ),
            if (answered)
              Text(
                _picked == right ? (fa ? '✅ درست بود' : '✅ Correct') : (fa ? '❌ پاسخ درست: $right' : '❌ Correct answer: $right'),
                style: TextStyle(color: _picked == right ? _ok : _bad, fontWeight: FontWeight.w800, height: 1.6),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(fa ? 'خروج' : 'Exit', style: const TextStyle(color: gMuted))),
        if (answered)
          TextButton(
            onPressed: () {
              if (_i + 1 >= qs.length) {
                _finish();
              } else {
                setState(() {
                  _i++;
                  _picked = null;
                });
              }
            },
            child: Text(_i + 1 >= qs.length ? (fa ? 'پایان' : 'Finish') : (fa ? 'بعدی' : 'Next'), style: const TextStyle(color: gGold, fontWeight: FontWeight.w900)),
          ),
      ],
    );
  }
}
