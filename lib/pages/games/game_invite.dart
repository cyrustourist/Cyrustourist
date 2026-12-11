import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/account_service.dart';
import '../../services/badge_service.dart';
import '../../services/public_link_service.dart';
import '../../services/user_profile_service.dart';
import '../groups/group_ui.dart';
import 'game_texts.dart';
import 'game_wheel.dart';

/// معرفی به دوستان: لینک بازارِ سایروس توریست با کد معرف شخصی (ساخته‌شده از شناسه‌ی کاربر).
class InviteStore extends ChangeNotifier {
  InviteStore._();
  static final InviteStore instance = InviteStore._();
  static const String _k = 'cyrus_invite_v1';

  bool loaded = false;
  String code = '';
  int shares = 0;
  String rewardDay = '';
  int todayCount = 0; // اشتراک‌گذاری‌های پاداش‌گرفته‌ی امروز
  int earned = 0; // مجموع سکه‌ی گرفته‌شده از معرفی

  /// پاداش هر بار ارسال لینک و سقف روزانه (برای جلوگیری از سوءاستفاده)
  static const int rewardCoins = 100;
  static const int dailyCap = 5;
  /// پاداش معرفی موفق دوست (فقط برای نمایش روی دکمه؛ پرداخت واقعی توسط سرور انجام می‌شود)
  static const int referralCoins = 500;
  static String get referralText => GameT.fa ? wFa(referralCoins) : '$referralCoins';
  static String get coinsText => GameT.fa ? wFa(rewardCoins) : '$rewardCoins';
  String friendCode = '';
  bool needAccount = false; // هنوز با جی‌میل یا شماره‌ی همراه ثبت‌نام نکرده
  bool restored = false; // بازیابی سکه‌های ذخیره‌شده فقط یک‌بار در هر نصب
  int savedCoins = 0; // آخرین مقدار سکه‌ی ذخیره‌شده روی سرور
  int invited = 0; // تعداد دوستانی که با کد تو ثبت‌نام کرده‌اند (از سرور)
  /// پیشنهاد کد از سمت اندروید (CYRUS + شش رقم، ثابت برای هر حساب). اگر روی سرور تکراری بود،
  /// سرور خودش کد دیگری می‌دهد و اپ همان را می‌پذیرد.
  static String candidate(String uid) {
    var h = 2166136261;
    for (final c in uid.codeUnits) {
      h = ((h ^ c) * 16777619) & 0xFFFFFFFF;
    }
    return 'CYRUS${100000 + h % 900000}';
  }

  static final RegExp codeRe = RegExp(r'^CYRUS\d{3,12}$');

  /// لینک بازار با کد معرف (همان لینک بازار برنامه، با شناسه‌ی کاربر)
  String get link {
    final base = PublicLinkService.bazaarUrl;
    final c = code.isEmpty ? 'share' : code;
    return base.contains('ref=') ? base.replaceFirst(RegExp(r'ref=[^&]*'), 'ref=$c') : '$base&ref=$c';
  }

  String get shareText => 'سایروس توریست را نصب کن؛ سفر، بازی و گروه‌های گردشگری در یک برنامه 🎲♟️\nدانلود از بازار:\n$link\nکد معرف من: $code';

  bool get rewardReady => rewardDay != WheelStore.dayKey(DateTime.now()) || todayCount < dailyCap;

  Future<void> load() async {
    if (loaded) {
      syncServer();
      return;
    }
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_k);
      if (raw != null) {
        final m = jsonDecode(raw) as Map<String, dynamic>;
        shares = (m['shares'] as num?)?.toInt() ?? 0;
        rewardDay = (m['day'] as String?) ?? '';
        todayCount = (m['cnt'] as num?)?.toInt() ?? 0;
        earned = (m['earned'] as num?)?.toInt() ?? 0;
        friendCode = (m['friend'] as String?) ?? '';
        invited = (m['inv'] as num?)?.toInt() ?? 0;
        restored = m['rest'] == true;
        savedCoins = (m['sv'] as num?)?.toInt() ?? 0;
        final c = (m['code'] as String?) ?? '';
        if (codeRe.hasMatch(c)) code = c;
      }
    } catch (_) {}
    loaded = true;
    notifyListeners();
    syncServer();
  }

  /// کد معرف فقط برای حسابی ساخته می‌شود که با جی‌میل یا شماره‌ی همراه ثبت‌نام (تأیید) شده باشد.
  /// اپ کد پیشنهادی می‌فرستد، سرور یکتا بودنش را تضمین می‌کند؛ سکه‌ی معرفی‌ها هم از سرور گرفته می‌شود.
  Future<void> syncServer() async {
    try {
      final uid = await BadgeService.userUid();
      final acc = await AccountService.me();
      final verified = acc != null && (acc.phoneVerified || acc.emailVerified);
      if (acc != null) needAccount = !verified;
      final create = verified || code.isNotEmpty;
      if (!create) {
        notifyListeners();
        return;
      }
      final j = await BadgeService.call('POST', '/api/referral/me', body: <String, dynamic>{'user_uid': uid, 'create': true, 'candidate': candidate(uid)});
      if (j == null || j['success'] != true) return;
      final c = '${j['code'] ?? ''}';
      if (codeRe.hasMatch(c)) code = c;
      invited = (j['invited'] as num?)?.toInt() ?? invited;
      final sv = (j['saved_coins'] as num?)?.toInt() ?? 0;
      if (sv > 0) savedCoins = sv;
      if (!restored) {
        restored = true;
        await WheelStore.instance.load();
        final net = WheelStore.instance.net;
        if (sv > net) await WheelStore.instance.addCoins(sv - net);
      }
      final pending = (j['pending'] as num?)?.toInt() ?? 0;
      if (pending > 0) {
        final r = await BadgeService.call('POST', '/api/referral/claim', body: <String, dynamic>{'user_uid': uid});
        final coins = (r != null && r['success'] == true) ? ((r['coins'] as num?)?.toInt() ?? 0) : 0;
        if (coins > 0) {
          earned += coins;
          await WheelStore.instance.load();
          await WheelStore.instance.addCoins(coins);
        }
      }
      await _save();
    } catch (_) {}
  }

  /// ذخیره‌ی سکه‌ها روی حساب. فقط اگر شناسه‌ی کاربری ساخته شده باشد.
  /// نتیجه: '' = موفق | need_username | username_taken | net
  Future<String> saveCoins() async {
    try {
      final p = await UserProfileService.load();
      if (p.username.trim().isEmpty) return 'need_username';
      final r = await BadgeService.registerUser();
      if (!r.ok) return r.isUsernameError ? 'username_taken' : 'net';
      final uid = await BadgeService.userUid();
      await WheelStore.instance.load();
      final n = WheelStore.instance.net < 0 ? 0 : WheelStore.instance.net;
      final j = await BadgeService.call('POST', '/api/referral/savecoins', body: <String, dynamic>{'user_uid': uid, 'coins': n});
      if (j == null || j['success'] != true) return 'net';
      savedCoins = n;
      await _save();
      return '';
    } catch (_) {
      return 'net';
    }
  }

  Future<void> _save() async {
    notifyListeners();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_k, jsonEncode(<String, dynamic>{'shares': shares, 'day': rewardDay, 'cnt': todayCount, 'earned': earned, 'friend': friendCode, 'inv': invited, 'code': code, 'rest': restored, 'sv': savedCoins}));
    } catch (_) {}
  }

  /// بعد از هر ارسال لینک؛ true = پاداش داده شد
  Future<bool> shared() async {
    shares++;
    final today = WheelStore.dayKey(DateTime.now());
    if (rewardDay != today) {
      rewardDay = today;
      todayCount = 0;
    }
    var gift = false;
    if (todayCount < dailyCap) {
      todayCount++;
      earned += rewardCoins;
      await WheelStore.instance.load();
      await WheelStore.instance.addCoins(rewardCoins);
      gift = true;
    }
    await _save();
    return gift;
  }

  /// ثبت کد معرف دوست روی سرور. نتیجه: '' = موفق، وگرنه کد خطا
  /// (invalid_code | own_code | already_redeemed | net)
  Future<String> redeemFriend(String c) async {
    final v = c.trim().toUpperCase();
    if (!codeRe.hasMatch(v)) return 'invalid_code';
    if (v == code) return 'own_code';
    try {
      final uid = await BadgeService.userUid();
      final j = await BadgeService.call('POST', '/api/referral/redeem', body: <String, dynamic>{'user_uid': uid, 'code': v});
      if (j == null) return 'net';
      if (j['success'] == true) {
        friendCode = v;
        await _save();
        return '';
      }
      return '${j['error'] ?? 'net'}';
    } catch (_) {
      return 'net';
    }
  }
}

class InvitePage extends StatefulWidget {
  const InvitePage({super.key});

  @override
  State<InvitePage> createState() => _InvitePageState();
}

class _InvitePageState extends State<InvitePage> {
  final InviteStore st = InviteStore.instance;
  final TextEditingController _fc = TextEditingController();

  @override
  void initState() {
    super.initState();
    st.addListener(_u);
    st.load().then((_) {
      if (mounted) {
        _fc.text = st.friendCode;
        setState(() {});
      }
    });
  }

  void _u() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    st.removeListener(_u);
    _fc.dispose();
    super.dispose();
  }

  Future<void> _copy(String t, String what) async {
    await Clipboard.setData(ClipboardData(text: t));
    if (mounted) gToast(context, '$what کپی شد');
  }

  bool _saving = false;

  Future<void> _saveCoins() async {
    if (_saving) return;
    setState(() => _saving = true);
    final err = await st.saveCoins();
    if (!mounted) return;
    setState(() => _saving = false);
    final fa = GameT.fa;
    gToast(context, switch (err) {
      '' => fa ? 'سکه‌ها ذخیره شد: ${wFa(st.savedCoins)}' : 'Coins saved: ${st.savedCoins}',
      'need_username' => fa ? 'شناسه کاربری را پر کنید' : 'Please fill in your user ID first',
      'username_taken' => fa ? 'این شناسه کاربری قبلاً گرفته شده؛ آن را عوض کنید' : 'This user ID is taken; please change it',
      _ => fa ? 'اتصال به سرور برقرار نشد، دوباره تلاش کن' : 'No connection, try again',
    });
  }

  Future<void> _share() async {
    try {
      await Share.share(st.shareText, subject: 'سایروس توریست');
    } catch (_) {
      return;
    }
    final gift = await st.shared();
    if (!mounted) return;
    gToast(context, gift ? GameT.t('inv_gift', {'c': InviteStore.coinsText}) : GameT.t('inv_cap'));
  }

  void _qr() {
    showDialog<void>(
      context: context,
      builder: (_) => Directionality(
        textDirection: gDir,
        child: Dialog(
          backgroundColor: gPanel,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: const BorderSide(color: gGold, width: 1.6)),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('دوستت این کد را اسکن کند', style: TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 16)),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                  child: QrImageView(data: st.link, size: 210, backgroundColor: Colors.white),
                ),
                const SizedBox(height: 10),
                Text('کد معرف: ${st.code}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, letterSpacing: 1.5)),
                const SizedBox(height: 8),
                TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('بستن', style: TextStyle(color: gGold))),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _box(String title, String value, VoidCallback onCopy, {bool ltr = false}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(16), border: Border.all(color: gLine)),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(color: gMuted, fontSize: 12)),
                const SizedBox(height: 3),
                Text(value, maxLines: 2, overflow: TextOverflow.ellipsis, textDirection: ltr ? TextDirection.ltr : null, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14)),
              ],
            ),
          ),
          IconButton(onPressed: onCopy, icon: const Icon(Icons.copy_rounded, color: gGold)),
        ],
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
          backgroundColor: gBg,
          elevation: 0,
          centerTitle: true,
          iconTheme: const IconThemeData(color: gGold),
          title: const Text('معرفی به دوستان', style: TextStyle(color: gGold, fontWeight: FontWeight.w900)),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: gGold, width: 1.6),
                        gradient: const LinearGradient(colors: <Color>[Color(0xff0e3042), Color(0xff1b2a6b)], begin: Alignment.topRight, end: Alignment.bottomLeft),
                        boxShadow: const <BoxShadow>[BoxShadow(color: Colors.black54, blurRadius: 12, offset: Offset(0, 5))],
                      ),
                      child: Column(
                        children: [
                          const Text('👥', style: TextStyle(fontSize: 46)),
                          const SizedBox(height: 6),
                          Text(GameT.t('inv_title'), textAlign: TextAlign.center, style: TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 18)),
                          const SizedBox(height: 6),
                          Text(GameT.t('inv_desc', {'c': InviteStore.coinsText, 'n': GameT.fa ? wFa(InviteStore.dailyCap) : '${InviteStore.dailyCap}'}), textAlign: TextAlign.center, style: TextStyle(color: Colors.white.withOpacity(.8), fontSize: 13, height: 1.8)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    _box('کد معرف تو', st.code.isEmpty ? (st.needAccount ? (GameT.fa ? 'با جی‌میل یا شماره همراه ثبت‌نام کن' : 'Sign up with Gmail or phone') : '…') : st.code, () {
                      if (st.code.isEmpty) {
                        gToast(context, st.needAccount ? (GameT.fa ? 'کد معرف بعد از ثبت‌نام با جی‌میل یا شماره همراه ساخته می‌شود' : 'Your code is created after you sign up with Gmail or phone') : (GameT.fa ? 'در حال دریافت کد از سرور…' : 'Getting your code…'));
                        st.syncServer();
                        return;
                      }
                      _copy(st.code, 'کد معرف');
                    }),
                    _box('لینک بازار', st.link, () => _copy(st.link, 'لینک'), ltr: true),
                    const SizedBox(height: 4),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: gGold, foregroundColor: gBg, padding: const EdgeInsets.symmetric(vertical: 15), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                      onPressed: st.loaded && st.code.isNotEmpty ? _share : null,
                      icon: const Icon(Icons.share_rounded),
                      label: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(GameT.fa ? '${InviteStore.coinsText}+${InviteStore.referralText} 👑' : '${InviteStore.rewardCoins}+${InviteStore.referralCoins} 👑', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
                          const SizedBox(height: 2),
                          Text(GameT.fa ? '${InviteStore.coinsText} ارسال' : '${InviteStore.rewardCoins} send', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                          Text(GameT.fa ? '${InviteStore.referralText} کد معرف دوستان' : '${InviteStore.referralCoins} friend referral code', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(side: const BorderSide(color: gLine), padding: const EdgeInsets.symmetric(vertical: 13), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                      onPressed: st.loaded && st.code.isNotEmpty ? _qr : null,
                      icon: const Icon(Icons.qr_code_2_rounded, color: gGold),
                      label: const Text('نمایش QR برای اسکن', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(16), border: Border.all(color: gLine)),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _stat('اشتراک‌گذاری', wFa(st.shares)),
                          _stat('پاداش امروز', '${wFa(st.todayCount)}/${wFa(InviteStore.dailyCap)}'),
                          _stat('سکه از معرفی', wFa(st.earned)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(16), border: Border.all(color: gLine)),
                      child: Row(
                        children: [
                          const Icon(Icons.group_add_rounded, color: gGold),
                          const SizedBox(width: 10),
                          Expanded(child: Text(GameT.fa ? 'دوستان دعوت‌شده با کد تو' : 'Friends invited with your code', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14))),
                          Text(GameT.fa ? wFa(st.invited) : '${st.invited}', style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 20)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(side: const BorderSide(color: gTeal), padding: const EdgeInsets.symmetric(vertical: 13), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                      onPressed: _saving ? null : _saveCoins,
                      icon: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: gTeal)) : const Icon(Icons.savings_rounded, color: gTeal),
                      label: Text(
                        GameT.fa ? 'ذخیره سکه‌ها${st.savedCoins > 0 ? ' (ذخیره‌شده: ${wFa(st.savedCoins)})' : ''}' : 'Save coins${st.savedCoins > 0 ? ' (saved: ${st.savedCoins})' : ''}',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Text('کد معرف دوستت را داری؟', style: TextStyle(color: gGold, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _fc,
                            textCapitalization: TextCapitalization.characters,
                            maxLength: 14,
                            readOnly: st.friendCode.isNotEmpty,
                            style: const TextStyle(color: Colors.white, letterSpacing: 1.5),
                            decoration: InputDecoration(
                              counterText: '',
                              hintText: 'مثلاً CYRUS123456',
                              hintStyle: const TextStyle(color: gMuted),
                              filled: true,
                              fillColor: gPanel,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: gLine)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: gTeal, foregroundColor: gBg, padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16)),
                          onPressed: st.friendCode.isNotEmpty
                              ? null
                              : () async {
                                  final err = await st.redeemFriend(_fc.text);
                                  if (!mounted) return;
                                  if (err.isEmpty) {
                                    _fc.text = st.friendCode;
                                    gToast(context, GameT.fa ? 'کد معرف ثبت شد' : 'Referral code saved');
                                  } else {
                                    final fa = GameT.fa;
                                    gToast(context, switch (err) {
                                      'invalid_code' => fa ? 'کد معرف درست نیست یا وجود ندارد' : 'Invalid referral code',
                                      'own_code' => fa ? 'این کد خودت است' : 'This is your own code',
                                      'already_redeemed' => fa ? 'قبلاً یک کد معرف ثبت کرده‌ای' : 'You already used a referral code',
                                      _ => fa ? 'اتصال به سرور برقرار نشد، دوباره تلاش کن' : 'No connection, try again',
                                    });
                                  }
                                },
                          child: const Text('ثبت', style: TextStyle(fontWeight: FontWeight.w900)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _stat(String t, String v) => Column(
        children: [
          Text(v, style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 18)),
          const SizedBox(height: 2),
          Text(t, style: const TextStyle(color: gMuted, fontSize: 12)),
        ],
      );
}

/// کارت ورودی در صفحه‌ی بازی‌ها
class InviteEntryCard extends StatelessWidget {
  const InviteEntryCard({super.key});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const InvitePage())),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: gPanel,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: gGold, width: 1.6),
          boxShadow: const <BoxShadow>[BoxShadow(color: Colors.black54, blurRadius: 10, offset: Offset(0, 4))],
        ),
        child: Row(
          children: [
            const Text('👥', style: TextStyle(fontSize: 34)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(GameT.fa ? 'معرفی به دوستان' : 'Invite friends', style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 16)),
                  const SizedBox(height: 3),
                  Text(GameT.fa ? 'هر بار لینک را بفرستی سکه می‌گیری' : 'Earn coins every time you share your link', style: const TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.6)),
                ],
              ),
            ),
            Icon(gDir == TextDirection.rtl ? Icons.chevron_left_rounded : Icons.chevron_right_rounded, color: gGold),
          ],
        ),
      ),
    );
  }
}
