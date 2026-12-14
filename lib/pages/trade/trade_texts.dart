import '../../core/language/menu_translations.dart';

/// متن‌های ماژول ترید آزمایشی و استیک (فارسی و انگلیسی؛ بقیه‌ی زبان‌ها انگلیسی).
class TT {
  TT._();

  static bool get fa => MenuLanguage.current == 'fa';

  static String t(String k) {
    final m = _m[k];
    if (m == null) return k;
    return fa ? m[0] : m[1];
  }

  /// متن خطای سرور بر اساس کد
  static String err(String code) {
    final m = _m['e_$code'];
    if (m == null) return fa ? 'خطا: $code' : 'Error: $code';
    return fa ? m[0] : m[1];
  }

  static List<List<String>> get lessons => fa ? _lessonsFa : _lessonsEn;

  static const Map<String, List<String>> _m = {
    'title': ['ترید آزمایشی', 'Demo Trade'],
    'simple': ['ساده', 'Simple'],
    'advanced': ['پیشرفته', 'Advanced'],
    'tab_market': ['بازار', 'Market'],
    'tab_pos': ['معاملات', 'Positions'],
    'tab_hist': ['تاریخچه', 'History'],
    'tab_wallet': ['کیف پول', 'Wallet'],
    'tab_learn': ['آموزش', 'Learn'],
    'live_market': ['بازار زنده جهانی', 'Global live market'],
    'banner': ['شبیه‌ساز آموزشی؛ موجودی مجازی است و هیچ پول یا سفارش واقعی در کار نیست.', 'Educational simulator: virtual balance, no real money or orders.'],
    'feed_down': ['قطع داده یا تأخیر قیمت؛ ثبت سفارش غیرفعال است', 'Data delayed or disconnected; ordering is disabled'],
    'feed_ok': ['قیمت زنده', 'Live price'],
    'source': ['منبع', 'Source'],
    'updated': ['آخرین به‌روزرسانی', 'Last update'],
    'candles': ['شمعی', 'Candles'],
    'line': ['خطی', 'Line'],
    'long': ['خرید (Long)', 'Buy (Long)'],
    'short': ['فروش (Short)', 'Sell (Short)'],
    'lev': ['اهرم', 'Leverage'],
    'lev_note': ['در حالت ساده اهرم تا ۴ برابر است', 'Simple mode limits leverage to 4x'],
    'margin': ['مبلغ ورود (CYR مجازی)', 'Margin (virtual CYR)'],
    'min_margin': ['حداقل ورود', 'Minimum'],
    'sl': ['حد ضرر (اجباری)', 'Stop loss (required)'],
    'tp': ['حد سود (اختیاری)', 'Take profit (optional)'],
    'otype': ['نوع سفارش', 'Order type'],
    'market': ['بازار', 'Market'],
    'limit': ['حد', 'Limit'],
    'limit_price': ['قیمت حد', 'Limit price'],
    'preview': ['پیش‌نمایش ریسک', 'Risk preview'],
    'entry': ['قیمت ورود', 'Entry'],
    'qty': ['حجم', 'Size'],
    'liq': ['قیمت لیکوییدیشن', 'Liquidation price'],
    'fee': ['کارمزد فرضی', 'Fee (simulated)'],
    'risk_sl': ['ضرر تا حد ضرر', 'Loss at stop'],
    'risk_pct': ['درصد از موجودی', '% of balance'],
    'risk_high': ['ریسک این معامله بیش از ۵٪ موجودی است', 'This trade risks more than 5% of your balance'],
    'place': ['ثبت سفارش', 'Place order'],
    'confirm_title': ['تأیید سفارش', 'Confirm order'],
    'confirm': ['تأیید', 'Confirm'],
    'cancel': ['انصراف', 'Cancel'],
    'sl2': ['حد ضرر ۲٪', 'Stop 2%'],
    'pos_empty': ['معامله‌ی بازی نیست', 'No open positions'],
    'hist_empty': ['تاریخچه‌ای نیست', 'No history yet'],
    'close': ['بستن', 'Close'],
    'cancel_order': ['لغو سفارش', 'Cancel order'],
    'pending': ['در انتظار', 'Pending'],
    'now': ['فعلی', 'Mark'],
    'pnl': ['سود/زیان', 'P&L'],
    'r_sl': ['حد ضرر', 'Stop loss'],
    'r_tp': ['حد سود', 'Take profit'],
    'r_liq': ['لیکوییدیشن', 'Liquidated'],
    'r_manual': ['بستن دستی', 'Closed manually'],
    'r_reset': ['بازنشانی', 'Reset'],
    'r_cancel': ['لغو شده', 'Cancelled'],
    'w_balance': ['موجودی آزاد', 'Free balance'],
    'w_locked': ['درگیر معاملات', 'In positions'],
    'w_unreal': ['سود و زیان باز', 'Unrealized P&L'],
    'w_real': ['سود و زیان تحقق‌یافته', 'Realized P&L'],
    'w_points': ['امتیاز آموزشی', 'Learning points'],
    'w_note': ['این موجودی فقط در محیط آزمایشی معتبر است و با سکه‌ی واقعی یا کیف پول بلاک‌چین ارتباطی ندارد.', 'This balance exists only in the simulator and is unrelated to your real coins or any blockchain wallet.'],
    'w_reset': ['بازنشانی موجودی آزمایشی', 'Reset demo balance'],
    'w_reset_q': ['موجودی به ۱۰۰٬۰۰۰ CYR مجازی برمی‌گردد و معامله‌های باز بسته می‌شوند. ادامه می‌دهید؟', 'Balance returns to 100,000 virtual CYR and open positions are closed. Continue?'],
    'placed': ['سفارش ثبت شد', 'Order placed'],
    'closed_ok': ['معامله بسته شد', 'Position closed'],
    'retry': ['تلاش دوباره', 'Retry'],
    'learn_note': ['امتیاز آموزشی فقط برای مدیریت ریسک داده می‌شود (ریسک تا حد ضرر کمتر از ۵٪ موجودی)، نه برای سود یا زیان.', 'Points reward risk management (risk at stop under 5% of balance), never profit or loss.'],
    'disclaimer': ['این بخش فقط آموزشی است و توصیه‌ی مالی یا تضمین سود نیست.', 'Educational only; not financial advice and no profit is guaranteed.'],
    'e_sl_required': ['حد ضرر اجباری است', 'Stop loss is required'],
    'e_min_margin': ['مبلغ کمتر از حداقل ورود است', 'Below the minimum margin'],
    'e_bad_lev': ['اهرم نامعتبر است', 'Invalid leverage'],
    'e_sl_side': ['حد ضرر باید بین قیمت ورود و قیمت لیکوییدیشن باشد', 'Stop must be between entry and liquidation price'],
    'e_tp_side': ['حد سود در سمت درست قیمت ورود نیست', 'Take profit is on the wrong side of entry'],
    'e_limit_side': ['قیمت حد باید برای خرید پایین‌تر و برای فروش بالاتر از قیمت فعلی باشد', 'Limit must be below price for buys and above for sells'],
    'e_feed_down': ['قیمت زنده در دسترس نیست؛ سفارش ثبت نشد', 'Live price unavailable; order not placed'],
    'e_no_balance': ['موجودی آزمایشی کافی نیست', 'Not enough demo balance'],
    'e_too_many': ['تعداد معامله‌های باز به سقف رسیده است', 'Open positions limit reached'],
    'e_disabled': ['این بخش موقتاً غیرفعال است', 'This section is temporarily disabled'],
    'e_not_registered': ['ابتدا پروفایل خود را ذخیره کنید', 'Please save your profile first'],
    'e_no_name': ['ابتدا نام پروفایل را وارد کنید', 'Please set a profile name first'],
    'e_auth_required': ['دوباره وارد شوید', 'Please sign in again'],
    'e_net': ['اتصال به سرور برقرار نشد', 'Could not reach the server'],
    'e_already_closed': ['این معامله قبلاً بسته شده است', 'Already closed'],
    'e_min_stake': ['مبلغ کمتر از حداقل استیک است', 'Below the minimum stake'],
    'e_no_coins': ['سکه‌ی کافی ندارید', 'Not enough coins'],
    'e_pool_full': ['ظرفیت استخر پاداش پر است', 'Reward pool is full'],
    // استیک
    's_title': ['استیک سکه', 'Coin Staking'],
    's_engine': ['موتور استیک سایروس', 'Cyrus staking engine'],
    's_sub': ['قفل سکه و پرداخت خودکار پاداش در پایان دوره', 'Lock coins and get the reward paid automatically'],
    's_rate': ['پاداش دوره', 'Period reward'],
    's_days': ['مدت قفل (روز)', 'Lock period (days)'],
    's_amount': ['مقدار سکه', 'Amount'],
    's_avail': ['سکه‌ی قابل استیک', 'Available'],
    's_reward': ['پاداش', 'Reward'],
    's_total': ['جمع در پایان دوره', 'Total at maturity'],
    's_end': ['تاریخ پایان', 'Maturity date'],
    's_go': ['استیک', 'Stake'],
    's_enter': ['مقدار را وارد کنید', 'Enter an amount'],
    's_mine': ['استیک‌های من', 'My stakes'],
    's_empty': ['هنوز استیکی ندارید', 'No stakes yet'],
    's_active': ['فعال', 'Active'],
    's_paid': ['پرداخت شد', 'Paid'],
    's_left': ['روز مانده', 'days left'],
    's_auto': ['پاداش خودکار توسط سرور در پایان دوره واریز می‌شود؛ نیازی به کاری نیست.', 'The reward is paid automatically by the server at maturity.'],
    's_note': ['نرخ و ظرفیت استخر پاداش ممکن است تغییر کند و سود تضمین نمی‌شود. سکه تا پایان دوره قفل است.', 'Rate and reward-pool capacity may change and no profit is guaranteed. Coins stay locked until maturity.'],
    's_done': ['استیک ثبت شد', 'Stake created'],
    's_pool': ['ظرفیت باقی‌مانده‌ی استخر', 'Pool capacity left'],
    // کارت‌ها
    'c_trade': ['ترید آزمایشی', 'Demo Trade'],
    'c_trade_sub': ['بیت‌کوین، اتریوم، دوج‌کوین، گرام با موجودی مجازی', 'BTC, ETH, DOGE, GRAM with a virtual balance'],
    'c_stake': ['استیک سکه', 'Coin Staking'],
    'c_stake_sub': ['قفل سکه و پاداش خودکار', 'Lock coins, earn automated rewards'],
    'new': ['جدید', 'NEW'],
    // کارت‌ها و منوی بازی سکه (صفحه‌ی بازی و سرگرمی)
    'g_live': ['قیمت زنده سکه CYR', 'Live CYR price'],
    'g_game': ['بازی سکه دیجیتال ترید', 'Digital Coin Trading Game'],
    'g_game_sub': ['کیف پول، بازار زنده و آموزش', 'Wallet, live market and learning'],
    'h_wallet': ['ولت', 'Wallet'],
    'h_wallet_sub': ['ارسال، دریافت، سواپ دمو و استیک', 'Send, receive, demo swap and stake'],
    'h_market': ['بازار زنده', 'Live market'],
    'h_market_sub': ['نمودار و ترید آزمایشی با موجودی مجازی', 'Charts and demo trading with a virtual balance'],
    'h_learn': ['آموزش', 'Learn'],
    'h_learn_sub': ['اصطلاحات بازار ارز دیجیتال', 'Crypto market terms'],
    'h_cmc': ['بررسی و پایش بازار زنده', 'Check the live market'],
    'h_cmc_sub': ['باز شدن CoinMarketCap در مرورگر', 'Opens CoinMarketCap in the browser'],
    'h_link_fail': ['باز کردن لینک ممکن نشد', 'Could not open the link'],
  };

  static const List<List<String>> _lessonsFa = [
    ['حد ضرر چیست؟', 'حد ضرر سفارشی است که معامله را در قیمتی از پیش تعیین‌شده می‌بندد تا ضرر از حد معینی بیشتر نشود. در این شبیه‌ساز تعیین آن اجباری است.'],
    ['اهرم چه می‌کند؟', 'اهرم ۴ یعنی با ۱۰۰۰ CYR مجازی یک معامله‌ی ۴۰۰۰ تایی باز می‌کنید. سود و زیان هم چهار برابر می‌شود و قیمت لیکوییدیشن به قیمت ورود نزدیک‌تر می‌شود.'],
    ['لیکوییدیشن', 'اگر قیمت آنقدر خلاف جهت شما برود که مبلغ ورود تمام شود، معامله بسته می‌شود. اهرم بالاتر یعنی فاصله‌ی کمتر تا لیکوییدیشن.'],
    ['مدیریت سرمایه', 'قاعده‌ی رایج این است که در هر معامله بیش از ۱ تا ۲٪ سرمایه را در معرض ریسک نگذارید. امتیاز آموزشی این بخش برای ریسک زیر ۵٪ داده می‌شود.'],
    ['سفارش بازار و حد', 'سفارش بازار با قیمت لحظه‌ای انجام می‌شود. سفارش حد وقتی انجام می‌شود که قیمت به عدد دلخواه شما برسد.'],
    ['نسبت سود به ضرر', 'قبل از ورود، فاصله‌ی حد سود را با فاصله‌ی حد ضرر مقایسه کنید. نسبت ۲ به ۱ یعنی سود احتمالی دو برابر ضرر احتمالی است.'],
  ];

  static const List<List<String>> _lessonsEn = [
    ['What is a stop loss?', 'A stop loss closes the trade at a preset price so the loss never exceeds a chosen amount. It is mandatory in this simulator.'],
    ['What does leverage do?', 'Leverage 4 means 1,000 virtual CYR opens a 4,000 position. Profit and loss are multiplied by four and the liquidation price moves closer to entry.'],
    ['Liquidation', 'If price moves against you until your margin is gone, the position is closed. Higher leverage means less distance to liquidation.'],
    ['Risk management', 'A common rule is to risk no more than 1-2% of capital per trade. Learning points here are awarded for risk under 5%.'],
    ['Market vs limit orders', 'A market order fills at the current price. A limit order fills only when price reaches your chosen level.'],
    ['Reward-to-risk ratio', 'Compare the distance to take profit with the distance to stop loss before entering. 2:1 means the potential gain is twice the potential loss.'],
  ];
}
