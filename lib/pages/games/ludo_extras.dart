import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../groups/group_ui.dart';
import 'game_engine.dart' show BotLevel;
import 'game_fx.dart';
import 'game_skins.dart' show LudoSkin, kLudoSkins;
import 'game_texts.dart';

/// افزونه‌های منچ: گزینه‌های پیشرفته، تم رنگی صفحه، ستارهٔ پررنگ خانه‌های امن،
/// گفتگوی خودکار ربات‌ها بر پایهٔ نتیجهٔ بازی و پر کردن جای خالی با ربات.
/// همهٔ تنظیم‌ها فقط روی همین گوشی ذخیره می‌شوند.

// ================================================================= تنظیمات پیشرفته

class LudoAdv {
  LudoAdv._();

  static const String _kTheme = 'cyrus_ludo_theme';
  static const String _kStar = 'cyrus_ludo_star';
  static const String _kBotChat = 'cyrus_ludo_botchat';
  static const String _kChatty = 'cyrus_ludo_chatty';
  static const String _kSpeed = 'cyrus_ludo_bspeed';
  static const String _kFill = 'cyrus_ludo_fill';
  static const String _kLevel = 'cyrus_ludo_blevel';
  static const String _kBubbles = 'cyrus_ludo_bubbles';

  /// ۰ = همان طرح انتخابی «طرح صفحه»؛ ۱..۱۰ = تم‌های رنگی
  static final ValueNotifier<int> theme = ValueNotifier<int>(0);

  /// پررنگی ستارهٔ خانه‌های امن: ۰ عادی، ۱ پررنگ، ۲ خیلی پررنگ (طلایی)
  static final ValueNotifier<int> starLevel = ValueNotifier<int>(1);

  /// هر تغییر ظاهر (تم یا ستاره) این عدد را زیاد می‌کند تا صفحه دوباره کشیده شود.
  static final ValueNotifier<int> look = ValueNotifier<int>(0);

  static final ValueNotifier<bool> botChat = ValueNotifier<bool>(true);
  static final ValueNotifier<int> chatty = ValueNotifier<int>(1); // ۰ کم، ۱ متوسط، ۲ زیاد
  static final ValueNotifier<int> botSpeed = ValueNotifier<int>(1); // ۰ کند، ۱ عادی، ۲ سریع
  static final ValueNotifier<bool> fillBots = ValueNotifier<bool>(true);
  static final ValueNotifier<int> botLevel = ValueNotifier<int>(1); // ۰ آسان، ۱ متوسط، ۲ سخت
  static final ValueNotifier<bool> bubbles = ValueNotifier<bool>(true);

  static bool _loaded = false;

  static Future<void> load() async {
    if (_loaded) return;
    try {
      final p = await SharedPreferences.getInstance();
      theme.value = (p.getInt(_kTheme) ?? 0).clamp(0, kLudoThemes.length).toInt();
      starLevel.value = (p.getInt(_kStar) ?? 1).clamp(0, 2).toInt();
      botChat.value = p.getBool(_kBotChat) ?? true;
      chatty.value = (p.getInt(_kChatty) ?? 1).clamp(0, 2).toInt();
      botSpeed.value = (p.getInt(_kSpeed) ?? 1).clamp(0, 2).toInt();
      fillBots.value = p.getBool(_kFill) ?? true;
      botLevel.value = (p.getInt(_kLevel) ?? 1).clamp(0, 2).toInt();
      bubbles.value = p.getBool(_kBubbles) ?? true;
      _loaded = true;
      look.value++;
    } catch (_) {}
  }

  static Future<void> _saveInt(String k, int v) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setInt(k, v);
    } catch (_) {}
  }

  static Future<void> _saveBool(String k, bool v) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(k, v);
    } catch (_) {}
  }

  static Future<void> setTheme(int v) async {
    theme.value = v.clamp(0, kLudoThemes.length).toInt();
    look.value++;
    await _saveInt(_kTheme, theme.value);
  }

  static Future<void> setStarLevel(int v) async {
    starLevel.value = v.clamp(0, 2).toInt();
    look.value++;
    await _saveInt(_kStar, starLevel.value);
  }

  static Future<void> setBotChat(bool v) async {
    botChat.value = v;
    await _saveBool(_kBotChat, v);
  }

  static Future<void> setChatty(int v) async {
    chatty.value = v.clamp(0, 2).toInt();
    await _saveInt(_kChatty, chatty.value);
  }

  static Future<void> setBotSpeed(int v) async {
    botSpeed.value = v.clamp(0, 2).toInt();
    await _saveInt(_kSpeed, botSpeed.value);
  }

  static Future<void> setFillBots(bool v) async {
    fillBots.value = v;
    await _saveBool(_kFill, v);
  }

  static Future<void> setBotLevel(int v) async {
    botLevel.value = v.clamp(0, 2).toInt();
    await _saveInt(_kLevel, botLevel.value);
  }

  static Future<void> setBubbles(bool v) async {
    bubbles.value = v;
    await _saveBool(_kBubbles, v);
  }

  /// شناسهٔ ربات‌های اتاق چندنفره با «bot:» شروع می‌شود.
  static bool isBotId(String id) => id.startsWith('bot:');

  static BotLevel get level => BotLevel.values[botLevel.value.clamp(0, 2).toInt()];

  /// زمان فکر کردن ربات: بسته به سرعت انتخابی و کمی نامنظم، مثل آدم.
  static int think(int baseMs, Random r) {
    final f = botSpeed.value == 0 ? 1.7 : (botSpeed.value == 2 ? 0.55 : 1.0);
    return (baseMs * f * (0.8 + r.nextDouble() * 0.75)).round();
  }

  static LudoTheme? get themeData {
    final t = theme.value;
    if (t <= 0 || t > kLudoThemes.length) return null;
    return kLudoThemes[t - 1];
  }

  static LudoSkin? get themeSkin => themeData?.skin;
}

// ================================================================= تم‌های رنگی صفحه

class LudoTheme {
  const LudoTheme(this.fa, this.en, this.skin, this.w1, this.w2, this.w3, this.disc);
  final String fa;
  final String en;
  final LudoSkin skin; // منچ معمولی (قاب، صلیب، خانه‌ها)
  final Color w1; // منچ ستاره‌ای: سه رنگ روی صفحه
  final Color w2;
  final Color w3;
  final Color disc; // منچ ستاره‌ای: رنگ خانه‌های مسیر
}

const List<LudoTheme> kLudoThemes = <LudoTheme>[
  LudoTheme('اقیانوس', 'Ocean', LudoSkin('اقیانوس', 0, Color(0xff0288d1), Color(0xff01304f), Color(0xff80deea), Color(0xffe1f5fe), Color(0xff81d4fa), Color(0xff29b6f6)), Color(0xff0288d1), Color(0xff01579b), Color(0xff0277bd), Color(0xffe1f5fe)),
  LudoTheme('غروب', 'Sunset', LudoSkin('غروب', 0, Color(0xffef6c00), Color(0xff4e1a00), Color(0xffffe082), Color(0xffffe0b2), Color(0xffffab91), Color(0xffff7043)), Color(0xffef6c00), Color(0xffbf360c), Color(0xffe64a19), Color(0xffffe0b2)),
  LudoTheme('جنگل', 'Forest', LudoSkin('جنگل', 0, Color(0xff388e3c), Color(0xff0b3d12), Color(0xffc5e1a5), Color(0xffdcedc8), Color(0xffa5d6a7), Color(0xff66bb6a)), Color(0xff2e7d32), Color(0xff1b5e20), Color(0xff388e3c), Color(0xfff1f8e9)),
  LudoTheme('ارغوانی شاهانه', 'Royal purple', LudoSkin('ارغوانی شاهانه', 0, Color(0xff8e24aa), Color(0xff2a0845), Color(0xffffd54f), Color(0xffe1bee7), Color(0xffce93d8), Color(0xffba68c8)), Color(0xff8e24aa), Color(0xff4a148c), Color(0xff6a1b9a), Color(0xfff3e5f5)),
  LudoTheme('آبنباتی', 'Candy', LudoSkin('آبنباتی', 0, Color(0xffec407a), Color(0xff560027), Color(0xfff8bbd0), Color(0xfffce4ec), Color(0xfff48fb1), Color(0xfff06292)), Color(0xffec407a), Color(0xffad1457), Color(0xffd81b60), Color(0xfffce4ec)),
  LudoTheme('یخی', 'Ice', LudoSkin('یخی', 0, Color(0xff78909c), Color(0xff263238), Color(0xffffffff), Color(0xfff5fbff), Color(0xffb3e5fc), Color(0xffcfd8dc)), Color(0xff90a4ae), Color(0xff546e7a), Color(0xff78909c), Color(0xffffffff)),
  LudoTheme('نئون شب', 'Neon night', LudoSkin('نئون شب', 0, Color(0xff1a0b3b), Color(0xff000000), Color(0xff00e5ff), Color(0xff2b2b6b), Color(0xff12123a), Color(0xff9575ff)), Color(0xff1a237e), Color(0xff0d0d2b), Color(0xff311b92), Color(0xffb39ddb)),
  LudoTheme('قرمز ایرانی', 'Persian red', LudoSkin('قرمز ایرانی', 0, Color(0xffc62828), Color(0xff3e0a0a), Color(0xffffd54f), Color(0xffffebee), Color(0xffef9a9a), Color(0xffe57373)), Color(0xffc62828), Color(0xff7f0000), Color(0xffb71c1c), Color(0xffffebee)),
  LudoTheme('فیروزه نیشابور', 'Neyshabur turquoise', LudoSkin('فیروزه نیشابور', 0, Color(0xff00a99d), Color(0xff00332e), Color(0xffffd54f), Color(0xffe0f7f4), Color(0xff80cbc4), Color(0xff26a69a)), Color(0xff00897b), Color(0xff004d40), Color(0xff00796b), Color(0xffe0f2f1)),
  LudoTheme('زرد آفتابی', 'Sunny', LudoSkin('زرد آفتابی', 0, Color(0xfffbc02d), Color(0xff6b4a00), Color(0xffffffff), Color(0xfffffde7), Color(0xfffff59d), Color(0xffffd54f)), Color(0xfffbc02d), Color(0xfff57f17), Color(0xffffa000), Color(0xfffffde7)),
];

// ================================================================= ستارهٔ پررنگ

/// ستارهٔ پنج‌پر با لبهٔ تیره. [level] ۱ = پررنگ، ۲ = خیلی پررنگ (پر طلایی با درخشش).
/// [goldAtMax] false باشد رنگ [fill] در حالت ۲ هم عوض نمی‌شود (برای ستارهٔ خانهٔ شروع).
void ludoPaintStar(Canvas canvas, Offset c, double r, Color fill, {int level = 1, bool goldAtMax = true}) {
  final path = Path();
  for (var i = 0; i < 10; i++) {
    final ang = -pi / 2 + i * pi / 5;
    final rr = i.isEven ? r : r * 0.45;
    final x = c.dx + cos(ang) * rr;
    final y = c.dy + sin(ang) * rr;
    if (i == 0) {
      path.moveTo(x, y);
    } else {
      path.lineTo(x, y);
    }
  }
  path.close();
  final gold = level >= 2 && goldAtMax;
  if (level >= 2) {
    canvas.drawCircle(
      c,
      r * 1.05,
      Paint()
        ..color = const Color(0x77ffb300)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.4),
    );
  }
  canvas.drawPath(
    path,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = r * (level >= 2 ? 0.36 : 0.28)
      ..color = const Color(0xff16213e),
  );
  canvas.drawPath(path, Paint()..color = gold ? const Color(0xffffc400) : fill);
}

// ================================================================= گفتگوی ربات‌ها

class LudoBubble {
  const LudoBubble(this.name, this.text, this.at);
  final String name;
  final String text;
  final int at;
}

class LudoTalk {
  LudoTalk._();

  static final Random _r = Random();
  static final ValueNotifier<LudoBubble?> bubble = ValueNotifier<LudoBubble?>(null);
  static final List<LudoBubble> log = <LudoBubble>[];
  static Timer? _t;
  static int _last = 0;

  /// منچ آنلاین: ربات‌ها با لحن آدم‌ها و بدون برچسب 🤖 حرف می‌زنند.
  static bool human = false;

  static void reset() {
    log.clear();
    _t?.cancel();
    bubble.value = null;
    _last = 0;
  }

  /// نام ربات همراه با علامت 🤖 (بازیکن‌ها باید بدانند حریف ربات است).
  static String tag(List<String> b) => '${GameT.fa ? b[0] : b[1]} 🤖';

  static String _pick(List<String> l) => l[_r.nextInt(l.length)];

  /// نمایش یک پیام روی صفحه (۴ ثانیه) و ثبت در تاریخچهٔ چت
  static void show(String name, String text) {
    final b = LudoBubble(name, text, DateTime.now().millisecondsSinceEpoch);
    log.add(b);
    if (log.length > 20) log.removeAt(0);
    if (!LudoAdv.bubbles.value) return;
    bubble.value = b;
    _t?.cancel();
    _t = Timer(const Duration(milliseconds: 4200), () {
      if (identical(bubble.value, b)) bubble.value = null;
    });
  }

  static const Map<String, List<String>> _fa = <String, List<String>>{
    'capture': <String>['😎 زدمت!', '🎯 برگرد خونه', '😏 جات اینجا نیست', '💥 یکی کم شد', '😄 ببخشید ها!'],
    'captured': <String>['😭 اوه نه!', '😤 حالا می‌بینی', '😅 شانس آوردی', '🤦 آخ مهرهٔ من', '😠 تلافی می‌کنم', '😮 جدی؟!'],
    'six': <String>['🎲 شش!', '🔥 شش آوردم', '😎 تاس با منه', '🍀 شانس'],
    'home': <String>['🏠 یکی رسید!', '✅ رسید به مرکز', '🎉 یک مهره امن شد'],
    'finish': <String>['🏁 تمام شد!', '🥳 همه رسیدن', '😎 آخری هم رسید'],
    'win': <String>['🏆 بردم! بازی خوبی بود', '🥇 این دست مال من بود', '😄 ممنون از بازی'],
    'lose': <String>['👏 آفرین، بردی', '🤝 بازی خوبی بود', '😅 دفعهٔ بعد جبران می‌کنم', '🙌 حرفه‌ای بودی'],
    'praise': <String>['👍 آفرین', '👏 خوب بازی کردی', '😮 حرکت قشنگی بود'],
    'greet': <String>['سلام 👋', 'سلام بچه‌ها 😄', 'درود 🙌', 'hi 👋', 'سلام، شروع کنیم؟'],
    'idle': <String>['بریم بریم ⚡', 'کی برنده می‌شه؟ 🤔', 'این تاس امروز باهام قهره 😒', 'بازی قشنگیه 😄', 'مراقب مهره‌هات باش 😏', 'یه شش بده خدا 🙏'],
  };

  /// جمله‌های اضافه برای حالت آنلاین (محاوره‌ای‌تر)
  static const Map<String, List<String>> _faHuman = <String, List<String>>{
    'capture': <String>['هاهاها زدمت 😂', 'sorry bro 😅', 'جاتو گرفتم 😜', 'یه تیکه کم شد 😎'],
    'captured': <String>['ایششش 😩', 'اینم از شانس ما 🙄', 'نامردی کردی 😂', 'باشه باشه 😤'],
    'six': <String>['شیششش 🔥', 'بالاخره شش اومد 😮‍💨', 'آخیش 😅'],
    'home': <String>['یکی رفت تو خونه 🏡', 'یکی نجات پیدا کرد 🙌'],
    'win': <String>['gg 🏆 ممنون', 'آخیش بردم 😄'],
    'lose': <String>['gg آفرین 👏', 'تبریک 🎉', 'خوب بازی کردی 🤝'],
  };

  static const Map<String, List<String>> _en = <String, List<String>>{
    'capture': <String>['😎 Got you!', '🎯 Back home you go', '😏 Not your spot', '💥 One down', '😄 Sorry!'],
    'captured': <String>['😭 Oh no!', '😤 You will see', '😅 Lucky you', '🤦 My piece!', '😠 Revenge soon', '😮 Really?!'],
    'six': <String>['🎲 Six!', '🔥 Got a six', '😎 Dice love me', '🍀 Lucky'],
    'home': <String>['🏠 One is home!', '✅ Reached the centre', '🎉 One piece safe'],
    'finish': <String>['🏁 All done!', '🥳 Everyone is home', '😎 The last one made it'],
    'win': <String>['🏆 I won! Good game', '🥇 This round is mine', '😄 Thanks for playing'],
    'lose': <String>['👏 Well played, you won', '🤝 Good game', '😅 I will get you next time', '🙌 You were great'],
    'praise': <String>['👍 Nice', '👏 Well played', '😮 Lovely move'],
    'greet': <String>['Hi 👋', 'Hello everyone 😄', 'hey 🙌'],
    'idle': <String>['Let us go ⚡', 'Who will win? 🤔', 'Dice hate me today 😒', 'Nice game 😄'],
  };

  /// یک جملهٔ مناسب نتیجه؛ بسته به «پرحرفی» گاهی null (ساکت). بین دو پیام حداقل ۳ ثانیه فاصله است.
  static String? line(String kind) {
    if (!LudoAdv.botChat.value) return null;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _last < 3000) return null;
    final c = LudoAdv.chatty.value;
    var p = c == 0 ? 0.3 : (c == 1 ? 0.6 : 0.95);
    if (kind == 'win' || kind == 'lose' || kind == 'finish') p = min(1.0, p + 0.3);
    if (kind == 'six' || kind == 'praise') p *= 0.6;
    if (_r.nextDouble() > p) return null;
    var l = (GameT.fa ? _fa : _en)[kind];
    if (human && GameT.fa && _faHuman[kind] != null) l = <String>[...?l, ..._faHuman[kind]!];
    if (l == null || l.isEmpty) return null;
    _last = now;
    return _pick(l);
  }

  /// ربات با کمی تأخیر انسانی حرف می‌زند. [onSay] برای فرستادن پیام به بقیهٔ گوشی‌هاست.
  static void botSay(String name, String kind, {void Function(String name, String text)? onSay}) {
    final t = line(kind);
    if (t == null) return;
    Future<void>.delayed(Duration(milliseconds: human ? 900 + _r.nextInt(1700) : 450 + _r.nextInt(1100)), () {
      show(name, t);
      if (onSay != null) onSay(name, t);
    });
  }

  /// پاسخ هوشمند به پیام کاربر (بر اساس کلمه‌ها)؛ اگر چیزی نشناخت null.
  static String? reply(String raw) {
    final t = raw.toLowerCase();
    bool has(List<String> w) => w.any((e) => t.contains(e));
    final fa = GameT.fa;
    List<String>? l;
    if (has(<String>['سلام', 'درود', 'hello', 'hi ', 'hey'])) {
      l = fa ? <String>['سلام! 👋 بریم؟', 'درود! 😄 آماده‌ای؟'] : <String>['Hi! 👋 Ready?', 'Hello! 😄 Let us play'];
    } else if (has(<String>['بازی خوبی', 'gg', '🤝'])) {
      l = fa ? <String>['🤝 ممنون، تو هم', '😄 دوباره؟'] : <String>['🤝 Thanks, you too', '😄 Again?'];
    } else if (has(<String>['آفرین', 'عالی', 'nice', 'good', 'well', '👍', '👏'])) {
      l = fa ? <String>['😊 ممنون', '🙏 لطف داری', '😄 تو هم عالی'] : <String>['😊 Thanks', '🙏 Kind of you', '😄 You too'];
    } else if (has(<String>['ببازی', 'ضعیف', 'noob', 'lose', '😂', '🤣', '😜'])) {
      l = fa ? <String>['😏 ببینیم کی می‌بره', '😄 هنوز بازی تموم نشده', '🔥 صبر کن'] : <String>['😏 We will see', '😄 It is not over', '🔥 Wait for it'];
    } else if (has(<String>['زود', 'بجنب', 'hurry', '⏳'])) {
      l = fa ? <String>['😅 دارم فکر می‌کنم', '⏳ یه لحظه'] : <String>['😅 Thinking', '⏳ One moment'];
    } else if (has(<String>['بزن', 'بزنم', '🔥'])) {
      l = fa ? <String>['😨 نه نه!', '😂 سعیتو بکن'] : <String>['😨 No no!', '😂 Try me'];
    }
    return l == null ? null : _pick(l);
  }

  static List<List<int>> copy(List<List<int>> t) => <List<int>>[for (final r in t) List<int>.of(r)];

  /// بازیکن‌هایی که با این حرکت مهره‌شان زده شد (از جایی روی مسیر به خانه برگشت).
  static List<int> victims(List<List<int>> before, List<List<int>> after, int who) {
    final v = <int>[];
    for (var pl = 0; pl < after.length && pl < before.length; pl++) {
      if (pl == who) continue;
      for (var i = 0; i < after[pl].length && i < before[pl].length; i++) {
        if (before[pl][i] > 0 && after[pl][i] == 0) {
          v.add(pl);
          break;
        }
      }
    }
    return v;
  }

  /// واکنش ربات‌ها پس از یک حرکت: زدن، خوردن، شش، رسیدن به مرکز، تمام کردن و تشویق.
  static void afterMove({
    required int who,
    required int roll,
    required int cap,
    required int fin,
    required List<List<int>> before,
    required List<List<int>> after,
    required int n,
    required bool Function(int pl) isBot,
    required String Function(int pl) nameOf,
    void Function(String name, String text)? onSay,
  }) {
    if (!LudoAdv.botChat.value || who < 0 || who >= after.length || who >= before.length) return;
    final doneBefore = before[who].where((p) => p == fin).length;
    final doneNow = after[who].where((p) => p == fin).length;
    final botMove = isBot(who);
    if (botMove && doneNow == 4) {
      botSay(nameOf(who), 'finish', onSay: onSay);
      return;
    }
    if (botMove && cap > 0) {
      botSay(nameOf(who), 'capture', onSay: onSay);
      return;
    }
    for (final v in victims(before, after, who)) {
      if (isBot(v)) {
        botSay(nameOf(v), 'captured', onSay: onSay);
        return;
      }
    }
    if (botMove && doneNow > doneBefore) {
      botSay(nameOf(who), 'home', onSay: onSay);
      return;
    }
    if (botMove && roll == 6) {
      botSay(nameOf(who), 'six', onSay: onSay);
      return;
    }
    if (!botMove && doneNow > doneBefore) {
      final bots = <int>[for (var k = 0; k < n; k++) if (isBot(k)) k];
      if (bots.isNotEmpty) botSay(nameOf(bots[_r.nextInt(bots.length)]), 'praise', onSay: onSay);
    }
  }

  /// پایان بازی: ربات برنده شادی می‌کند، یا یکی از ربات‌ها به برندهٔ انسان تبریک می‌گوید.
  static void afterGame({
    required int winner,
    required int n,
    required bool Function(int pl) isBot,
    required String Function(int pl) nameOf,
    void Function(String name, String text)? onSay,
  }) {
    if (!LudoAdv.botChat.value || winner < 0) return;
    _last = 0; // پیام پایان بازی همیشه اجازهٔ گفتن دارد
    if (isBot(winner)) {
      botSay(nameOf(winner), 'win', onSay: onSay);
      return;
    }
    final bots = <int>[for (var k = 0; k < n; k++) if (isBot(k)) k];
    if (bots.isNotEmpty) botSay(nameOf(bots[_r.nextInt(bots.length)]), 'lose', onSay: onSay);
  }
}

/// حباب پیام ربات‌ها (۴ ثانیه نمایش داده می‌شود)
class LudoBubbleLine extends StatelessWidget {
  const LudoBubbleLine({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<LudoBubble?>(
      valueListenable: LudoTalk.bubble,
      builder: (_, b, __) => AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        child: b == null
            ? const SizedBox.shrink(key: ValueKey<int>(0))
            : Center(
                key: ValueKey<int>(b.at),
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 320),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xee0b2636),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: gGold, width: 1.4),
                    boxShadow: const <BoxShadow>[BoxShadow(color: Color(0x66000000), blurRadius: 8, offset: Offset(0, 2))],
                  ),
                  child: Text(
                    '${b.name}: ${b.text}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textDirection: gDir,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13),
                  ),
                ),
              ),
      ),
    );
  }
}

// ================================================================= رابط تنظیمات

Widget _ludoSection(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(2, 14, 2, 8),
      child: Text(title, style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 15)),
    );

Widget _ludoChip(String label, bool sel, VoidCallback onTap, {IconData? icon}) {
  return GestureDetector(
    onTap: onTap,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
      decoration: BoxDecoration(
        color: sel ? gGold : gPanel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: sel ? gGold : gLine),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 17, color: sel ? gBg : gGold), const SizedBox(width: 5)],
          Text(label, style: TextStyle(color: sel ? gBg : Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5)),
        ],
      ),
    ),
  );
}

/// انتخاب سریع «نوع صدا» داخل تنظیمات منچ (تاس، حرکت، زدن مهره، شادی برنده).
/// هر انتخاب همان لحظه ذخیره و پیش‌نمایش می‌شود.
class LudoSoundTypes extends StatefulWidget {
  const LudoSoundTypes({super.key});

  @override
  State<LudoSoundTypes> createState() => _LudoSoundTypesState();
}

class _LudoSoundTypesState extends State<LudoSoundTypes> {
  @override
  void initState() {
    super.initState();
    GameFx.load().then((_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _save({bool? on, String? dice, String? move, String? hit, String? win}) async {
    await GameFx.saveSounds(
      enabled: on ?? GameFx.on,
      diceCode: dice ?? GameFx.dice,
      moveCode: move ?? GameFx.moveSound,
      winCode: win ?? GameFx.winSound,
      volume: GameFx.vol,
      hitCode: hit ?? GameFx.hitSound,
    );
    if (mounted) setState(() {});
  }

  Widget _group(String title, String kind, List<List<String>> opts, String cur, void Function(String) pick) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(padding: const EdgeInsets.fromLTRB(2, 10, 2, 6), child: Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13))),
        Wrap(
          spacing: 7,
          runSpacing: 7,
          children: [
            for (final o in opts)
              _ludoChip(o[1], cur == o[0], () {
                pick(o[0]);
                GameFx.preview(kind, o[0]);
              }, icon: o[0] == 'off' ? Icons.volume_off_rounded : Icons.play_arrow_rounded),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: BoxDecoration(color: gBg, borderRadius: BorderRadius.circular(16), border: Border.all(color: gLine)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.graphic_eq_rounded, color: gGold),
              const SizedBox(width: 8),
              Expanded(child: Text(GameT.fa ? 'نوع صدای منچ' : 'Ludo sound types', style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 15))),
              Switch(value: GameFx.on, activeColor: gGold, onChanged: (v) => _save(on: v)),
            ],
          ),
          _group(GameT.fa ? 'صدای تاس' : 'Dice', 'dice', GameFx.diceOptions, GameFx.dice, (c) => _save(dice: c)),
          _group(GameT.fa ? 'صدای حرکت مهره' : 'Move', 'move', GameFx.moveOptions, GameFx.moveSound, (c) => _save(move: c)),
          _group(GameT.fa ? 'صدای زدن مهره' : 'Capture', 'hit', GameFx.hitOptions, GameFx.hitSound, (c) => _save(hit: c)),
          _group(GameT.fa ? 'صدای شادی برنده' : 'Win', 'win', GameFx.winOptions, GameFx.winSound, (c) => _save(win: c)),
        ],
      ),
    );
  }
}

/// کلید «پر کردن جای خالی با ربات» برای لابی میزبان
class LudoFillBotsTile extends StatelessWidget {
  const LudoFillBotsTile({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: LudoAdv.fillBots,
      builder: (_, on, __) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
        decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(16), border: Border.all(color: gLine)),
        child: Row(
          children: [
            const Icon(Icons.smart_toy_rounded, color: gTeal),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(GameT.fa ? 'پر کردن جای خالی با ربات' : 'Fill empty seats with robots', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13.5)),
                  Text(GameT.fa ? 'اگر کمتر از ۴ نفر باشید، ربات‌ها (با علامت 🤖) تا ۴ نفر جا را پر می‌کنند.' : 'If fewer than 4 players join, robots (marked 🤖) fill up to 4.', style: const TextStyle(color: gMuted, fontSize: 11.5, height: 1.5)),
                ],
              ),
            ),
            Switch(value: on, activeColor: gGold, onChanged: (v) => LudoAdv.setFillBots(v)),
          ],
        ),
      ),
    );
  }
}

/// برگهٔ «گزینه‌های پیشرفته»: تم رنگ صفحه، ستارهٔ خانه‌های امن، رفتار ربات‌ها.
Future<void> showLudoAdvancedSheet(BuildContext context) async {
  await LudoAdv.load();
  if (!context.mounted) return;
  final fa = GameT.fa;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetCtx) => StatefulBuilder(
      builder: (ctx, setS) {
        Widget seg(String title, List<String> labels, int cur, Future<void> Function(int) save) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _ludoSection(title),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < labels.length; i++)
                    _ludoChip(labels[i], cur == i, () async {
                      await save(i);
                      setS(() {});
                    }),
                ],
              ),
            ],
          );
        }

        Widget toggle(String title, String sub, bool v, Future<void> Function(bool) save) {
          return SwitchListTile(
            contentPadding: EdgeInsets.zero,
            activeColor: gGold,
            title: Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14)),
            subtitle: sub.isEmpty ? null : Text(sub, style: const TextStyle(color: gMuted, fontSize: 11.5, height: 1.5)),
            value: v,
            onChanged: (x) async {
              await save(x);
              setS(() {});
            },
          );
        }

        Widget swatch(int i) {
          final sel = LudoAdv.theme.value == i;
          final LudoSkin s = i == 0 ? kLudoSkins.last : kLudoThemes[i - 1].skin;
          final label = i == 0 ? (fa ? 'پیش‌فرض' : 'Default') : (fa ? kLudoThemes[i - 1].fa : kLudoThemes[i - 1].en);
          return GestureDetector(
            onTap: () async {
              await LudoAdv.setTheme(i);
              setS(() {});
            },
            child: Container(
              width: 84,
              padding: const EdgeInsets.fromLTRB(6, 6, 6, 7),
              decoration: BoxDecoration(
                color: gBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: sel ? gGold : gLine, width: sel ? 2.4 : 1),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    height: 54,
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: <Color>[s.frameA, s.frameB]),
                      border: Border.all(color: s.rim, width: 1.5),
                    ),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(6),
                        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: <Color>[s.plateA, s.plateB]),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          for (var k = 0; k < 4; k++) Container(width: 9, height: 9, decoration: BoxDecoration(color: s.hole, shape: BoxShape.circle)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: sel ? gGold : Colors.white, fontWeight: FontWeight.w800, fontSize: 11.5)),
                ],
              ),
            ),
          );
        }

        return Directionality(
          textDirection: gDir,
          child: Container(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * .9),
            decoration: const BoxDecoration(color: gPanel, borderRadius: BorderRadius.vertical(top: Radius.circular(26)), boxShadow: <BoxShadow>[BoxShadow(color: Colors.black87, blurRadius: 24)]),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 8),
                Container(width: 44, height: 5, decoration: BoxDecoration(color: gLine, borderRadius: BorderRadius.circular(3))),
                Padding(padding: const EdgeInsets.only(top: 10), child: Text(fa ? 'گزینه‌های پیشرفتهٔ منچ' : 'Advanced Ludo options', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18))),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    children: [
                      _ludoSection(fa ? 'تم رنگ صفحه (رایگان)' : 'Board colour theme (free)'),
                      Wrap(spacing: 8, runSpacing: 8, children: [for (var i = 0; i <= kLudoThemes.length; i++) swatch(i)]),
                      seg(fa ? 'ستارهٔ خانه‌های امن' : 'Safe-square star', fa ? <String>['عادی', 'پررنگ', 'خیلی پررنگ (طلایی)'] : <String>['Normal', 'Bold', 'Extra bold (gold)'], LudoAdv.starLevel.value, LudoAdv.setStarLevel),
                      _ludoSection(fa ? 'ربات‌ها' : 'Robots'),
                      toggle(fa ? 'پیام دادن ربات‌ها' : 'Robot messages', fa ? 'ربات‌ها بر پایهٔ نتیجه (زدن، خوردن، شش، رسیدن به مرکز، برد و باخت) پیام می‌دهند.' : 'Robots comment on results: captures, sixes, reaching the centre, win or loss.', LudoAdv.botChat.value, LudoAdv.setBotChat),
                      toggle(fa ? 'نمایش حباب پیام روی صفحه' : 'Show message bubbles', '', LudoAdv.bubbles.value, LudoAdv.setBubbles),
                      seg(fa ? 'پرحرفی ربات‌ها' : 'Chattiness', fa ? <String>['کم', 'متوسط', 'زیاد'] : <String>['Low', 'Medium', 'High'], LudoAdv.chatty.value, LudoAdv.setChatty),
                      seg(fa ? 'سرعت فکر کردن ربات‌ها' : 'Robot thinking speed', fa ? <String>['آهسته', 'عادی', 'سریع'] : <String>['Slow', 'Normal', 'Fast'], LudoAdv.botSpeed.value, LudoAdv.setBotSpeed),
                      _ludoSection(fa ? 'بازی چندنفره (گوشی‌های نزدیک)' : 'Multiplayer (nearby phones)'),
                      toggle(fa ? 'پر کردن جای خالی با ربات' : 'Fill empty seats with robots', fa ? 'میزبان اگر دو نفر یا سه نفر باشد، ربات‌ها تا ۴ نفر جا را پر می‌کنند. نام ربات همیشه علامت 🤖 دارد.' : 'With 2 or 3 players the host fills up to 4 with robots. Robot names always carry the 🤖 mark.', LudoAdv.fillBots.value, LudoAdv.setFillBots),
                      seg(fa ? 'سطح ربات‌های اتاق' : 'Room robot level', fa ? <String>['آسان', 'متوسط', 'سخت'] : <String>['Easy', 'Medium', 'Hard'], LudoAdv.botLevel.value, LudoAdv.setBotLevel),
                      const SizedBox(height: 10),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: gGold, foregroundColor: gBg, padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                      onPressed: () => Navigator.of(sheetCtx).pop(),
                      child: Text(fa ? 'تأیید' : 'Done', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                    ),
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


// ================================================================= بازیکن‌های همراه در منچ آنلاین

class LudoBotPersona {
  const LudoBotPersona(this.name, this.av);
  final String name;

  /// اندیس آواتار آماده (HokmPrefs.avatars) به‌صورت متن
  final String av;
}

/// نام‌های ایرانی (فارسی، لاتین و ترکیبی)؛ حداکثر ۱۴ نویسه تا همه‌جا جا شود.
class LudoOnlineBots {
  LudoOnlineBots._();

  static const List<String> names = <String>[
    'سارا', 'علیرضا_۹۳', 'mahsa.n', 'Amir_gh', 'نگین 🌸', 'پوریا', 'Arash2000', 'ستاره', 'مهدی.ر', 'Parsa_k',
    'نازنین', 'reza_t77', 'الناز', 'Kian', 'هانیه', 'saeed.m', 'مریم', 'Mina_88', 'بهنام', 'Ali_x',
    'سپیده', 'Hamed', 'یاسمن', 'مهرداد', 'Nima.s', 'غزل', 'Shayan', 'نسترن', 'آرش', 'Setareh',
    'فرزاد', 'Kasra', 'دنیا', 'Tina_r', 'بابک', 'ریحانه', 'Omid', 'ترانه', 'Sina_91', 'مهسا',
    'Pegah', 'کامران', 'سحر', 'Danial', 'نیلوفر', 'Hossein_a', 'آیدا', 'Ramin', 'پریسا', 'Soroush',
    'ساناز', 'امیرحسین', 'Zahra.t', 'مهیار', 'Elham', 'سروش', 'Niloo', 'آریا', 'Farnaz', 'Matin',
    'بیتا', 'Mobin_7', 'رها', 'Taha.d', 'شیدا 💫', 'Erfan', 'آوا', 'Yashar', 'نرگس', 'dr_Navid',
  ];

  static LudoBotPersona pick(Random r, Set<String> used, int avatarCount) {
    for (var i = 0; i < 40; i++) {
      final n = names[r.nextInt(names.length)];
      if (!used.contains(n)) return LudoBotPersona(n, '${r.nextInt(avatarCount < 1 ? 1 : avatarCount)}');
    }
    return LudoBotPersona(names[r.nextInt(names.length)], '${r.nextInt(avatarCount < 1 ? 1 : avatarCount)}');
  }
}
