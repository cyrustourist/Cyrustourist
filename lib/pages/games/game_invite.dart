import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/account_service.dart';
import '../../services/public_link_service.dart';
import '../../services/referral_service.dart';
import '../../widgets/gift_celebration.dart';
import '../groups/group_ui.dart';
import '../profile/my_profile_page.dart';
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
  int pendingShares = 0; // اشتراک‌گذاری‌هایی که هنوز در حساب ذخیره نشده‌اند (اینترنت نبود)

  /// پاداش هر بار ارسال لینک و سقف روزانه (برای جلوگیری از سوءاستفاده)
  static const int rewardCoins = 100;
  static const int dailyCap = 5;
  static String get coinsText => GameT.fa ? wFa(rewardCoins) : '$rewardCoins';
  String friendCode = '';

  /// لینک بازار با کد معرف (همان لینک بازار برنامه، با شناسه‌ی کاربر)
  String get link {
    final base = PublicLinkService.bazaarUrl;
    if (code.isEmpty) return ''; // بدون کد واقعیِ تأییدشده لینک ساخته نمی‌شود
    final c = code;
    return base.contains('ref=') ? base.replaceFirst(RegExp(r'ref=[^&]*'), 'ref=$c') : '$base&ref=$c';
  }

  String get shareText => 'سایروس توریست را نصب کن؛ سفر، بازی و گروه‌های گردشگری در یک برنامه 🎲♟️\nدانلود از بازار:\n$link\nکد معرف من: $code';

  bool get rewardReady => rewardDay != WheelStore.dayKey(DateTime.now()) || todayCount < dailyCap;

  Future<void> load() async {
    if (loaded) return;
    try {
      // کد یکتا (Cyrus + عدد) را ورکر می‌سازد؛ اول کش محلی، بعد تازه‌سازی از سرور
      final rs = ReferralService.instance;
      await rs.init();
      code = rs.code;
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_k);
      if (raw != null) {
        final m = jsonDecode(raw) as Map<String, dynamic>;
        shares = (m['shares'] as num?)?.toInt() ?? 0;
        rewardDay = (m['day'] as String?) ?? '';
        todayCount = (m['cnt'] as num?)?.toInt() ?? 0;
        earned = (m['earned'] as num?)?.toInt() ?? 0;
        pendingShares = (m['pend'] as num?)?.toInt() ?? 0;
        friendCode = (m['friend'] as String?) ?? '';
      }
    } catch (_) {}
    loaded = true;
    notifyListeners();
    unawaited(refreshCode());
  }

  /// کد و آمار را از ورکر می‌گیرد (اگر کد نبود همان‌جا ساخته می‌شود).
  Future<bool> refreshCode() async {
    // /api/ref/me اگر کد نباشد می‌سازد؛ پس تا شناسه تأیید نشده به سرور نمی‌رویم (کد فیک ذخیره نشود)
    if (!await AccountService.isVerifiedQuick()) return false;
    final ok = await ReferralService.instance.refresh();
    if (ok) {
      final rs = ReferralService.instance;
      // آمار از سرور (ثابت و بدون وابستگی به تأیید حساب)؛ مقدار محلی فقط وقتی بیشتر است که هنوز ذخیره نشده
      if (rs.serverShares > shares) shares = rs.serverShares;
      final today = WheelStore.dayKey(DateTime.now());
      if (rewardDay != today) {
        rewardDay = today;
        todayCount = 0;
      }
      if (rs.serverSharesToday > todayCount) todayCount = rs.serverSharesToday;
      earned = rs.coinsTotal;
      await _save();
      code = ReferralService.instance.code;
      friendCode = ReferralService.instance.appliedCode.isNotEmpty ? ReferralService.instance.appliedCode : friendCode;
      notifyListeners();
    }
    return ok;
  }

  Future<void> _save() async {
    notifyListeners();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_k, jsonEncode(<String, dynamic>{'shares': shares, 'day': rewardDay, 'cnt': todayCount, 'earned': earned, 'pend': pendingShares, 'friend': friendCode}));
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
      // سکه مستقیم در حساب کاربر (کیف سرور) ذخیره می‌شود؛ اگر اینترنت نبود، در صف می‌ماند
      final got = await ReferralService.instance.saveShares(1);
      if (got >= 0) {
        earned += got;
      } else {
        pendingShares++;
      }
      gift = true;
    }
    await _save();
    return gift;
  }

  /// سکه‌های ذخیره‌نشده را در حساب کاربر ثبت می‌کند. خروجی: سکهٔ واریزشده یا -1 (بدون اینترنت).
  Future<int> savePending() async {
    var total = 0;
    if (pendingShares > 0) {
      final got = await ReferralService.instance.saveShares(pendingShares);
      if (got < 0) return -1;
      total += got;
      earned += got;
      pendingShares = 0;
      await _save();
    }
    return total;
  }

  Future<void> setFriend(String c) async {
    friendCode = c.trim();
    await _save();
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
    ReferralService.instance.addListener(_u);
    st.load().then((_) async {
      final v = await AccountService.isVerifiedQuick();
      if (!mounted) return;
      setState(() => _v = v);
      if (v) _fresh = await st.refreshCode();
      if (mounted) {
        _fc.text = ReferralService.instance.appliedCode.isNotEmpty ? ReferralService.instance.appliedCode : st.friendCode;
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
    ReferralService.instance.removeListener(_u);
    _fc.dispose();
    super.dispose();
  }

  /// وضعیت تأیید شناسه (برای نمایش کد/لینک): فقط وقتی true است کد واقعی دیده می‌شود.
  bool _v = false;

  /// کد این‌بار از سرور تازه گرفته شده (کش قدیمیِ پیش از تأیید قابل اتکا نیست).
  bool _fresh = false;

  /// کدی که نمایش داده می‌شود؛ تا شناسه تأیید نشده خالی است (حتی اگر کش قدیمی روی گوشی مانده باشد).
  String get _code => _v ? st.code : '';
  String get _link => _v ? st.link : '';

  Future<bool> _askVerify() async {
    final r = await showDialog<bool>(
      context: context,
      builder: (c) => Directionality(
        textDirection: gDir,
        child: AlertDialog(
          backgroundColor: gPanel,
          title: const Text('تکمیل شناسه کاربری', style: TextStyle(color: gGold, fontWeight: FontWeight.w900)),
          content: const Text(
            'برای کپی و اشتراک‌گذاری کد معرف، ثبت کد دوست و ذخیرهٔ سکه‌ها، ابتدا شناسه کاربری را با جیمیل یا شماره همراه تأیید کن.',
            style: TextStyle(color: Colors.white, height: 1.8),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('بعداً', style: TextStyle(color: gMuted))),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: gGold, foregroundColor: gBg),
              onPressed: () => Navigator.pop(c, true),
              child: const Text('تکمیل شناسه کاربری', style: TextStyle(fontWeight: FontWeight.w900)),
            ),
          ],
        ),
      ),
    );
    return r == true;
  }

  /// هر کاری که به حساب واقعی نیاز دارد (کپی، اشتراک، ثبت کد، ذخیرهٔ سکه) از این‌جا رد می‌شود:
  /// اگر شناسه تأیید نشده باشد، صفحهٔ شناسه کاربری باز می‌شود و بعد از تأیید همان کار انجام می‌شود.
  Future<void> _gated(Future<void> Function() action) async {
    var v = await AccountService.isVerified();
    if (!mounted) return;
    if (v == null) {
      // فقط وقتی سرور واقعاً جواب نداد
      gToast(context, 'اتصال به سرور برقرار نشد؛ اینترنت را بررسی کن');
      return;
    }
    if (v == false) {
      final go = await _askVerify();
      if (!go || !mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MyProfilePage()));
      if (!mounted) return;
      v = await AccountService.isVerified();
      if (!mounted) return;
      if (v == null) {
        gToast(context, 'اتصال به سرور برقرار نشد؛ اینترنت را بررسی کن');
        return;
      }
      if (v != true) return;
    }
    // تأیید شد: کد دقیق حساب باید از سرور آمده باشد تا گزینه‌ها باز شوند
    setState(() => _v = true);
    if (!_fresh) _fresh = await st.refreshCode();
    if (!mounted) return;
    if (!_fresh || st.code.isEmpty) {
      gToast(context, 'کد معرف از سرور نیامد؛ اینترنت را بررسی کن و دوباره بزن');
      return;
    }
    if (_fc.text.isEmpty && ReferralService.instance.appliedCode.isNotEmpty) _fc.text = ReferralService.instance.appliedCode;
    await action();
  }

  Future<void> _copy(String t, String what) async {
    await Clipboard.setData(ClipboardData(text: t));
    if (mounted) gToast(context, '$what کپی شد');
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

  bool _applying = false;

  Future<void> _apply() async {
    final v = _fc.text.trim();
    if (v.isEmpty || _applying) return;
    if (v.toLowerCase() == st.code.toLowerCase()) {
      gToast(context, 'این کد خودت است');
      return;
    }
    setState(() => _applying = true);
    final r = await ReferralService.instance.apply(v);
    if (!mounted) return;
    setState(() => _applying = false);
    if (r.$1.isNotEmpty) {
      gToast(context, r.$1);
      return;
    }
    await st.setFriend(ReferralService.instance.appliedCode);
    _fc.text = st.friendCode;
    if (!mounted) return;
    await GiftCelebration.show(context, r.$2, title: '🎉 کد دوستت ثبت شد!', subtitle: 'هم تو، هم دوستت سکه گرفتید');
    if (mounted) setState(() {});
  }

  bool _saving = false;

  /// دکمهٔ «ذخیرهٔ سکه‌ها»: سکه‌های در صف + هدیه‌های منتظر را به حساب کاربر می‌برد.
  Future<void> _saveCoins() async {
    if (_saving) return;
    setState(() => _saving = true);
    var total = 0;
    var ok = true;
    final p = await st.savePending();
    if (p < 0) {
      ok = false;
    } else {
      total += p;
    }
    final c = await ReferralService.instance.claim();
    if (c == null) {
      ok = false;
    } else {
      total += c.coins;
    }
    await st.refreshCode();
    if (!mounted) return;
    setState(() => _saving = false);
    if (!ok) {
      final r = ReferralService.instance;
      if (r.lastError == 'net') {
        final d = r.lastErrorMessage.isEmpty ? '' : '\n(${r.lastErrorMessage})';
        gToast(context, 'اتصال به سرور برقرار نشد؛ اینترنت را بررسی کن$d');
      } else if (r.lastError == 'not_registered' || r.lastError == 'no_name') {
        gToast(context, 'برای ذخیره سکه‌ها، ابتدا پروفایل خود را کامل کنید.');
      } else {
        gToast(context, r.lastErrorMessage.isNotEmpty ? r.lastErrorMessage : 'سرور سکه‌ها را نپذیرفت (${r.lastError}).');
      }
    } else if (total > 0) {
      await GiftCelebration.show(context, total, title: '🎉 سکه‌ها در حسابت ذخیره شد', subtitle: 'به کیف سکهٔ حساب کاربری‌ات اضافه شد');
    } else {
      gToast(context, 'همهٔ سکه‌هایت قبلاً در حساب ذخیره شده');
    }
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
                    _box('کد معرف تو', _code.isEmpty ? (_v ? '… (برای تلاش دوباره بزن)' : 'بعد از تأیید شناسه کاربری ساخته می‌شود') : _code, () => _gated(() => _copy(st.code, 'کد معرف'))),
                    _box('لینک بازار', _link.isEmpty ? 'بعد از تأیید شناسه کاربری و ساخت کد معرف' : _link, () => _gated(() => _copy(st.link, 'لینک')), ltr: _link.isNotEmpty),
                    const SizedBox(height: 4),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: gGold, foregroundColor: gBg, padding: const EdgeInsets.symmetric(vertical: 15), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                      onPressed: st.loaded ? () => _gated(_share) : null,
                      icon: const Icon(Icons.share_rounded),
                      label: Text(st.rewardReady ? GameT.t('inv_btn_reward', {'c': InviteStore.coinsText, 'r': GameT.fa ? wFa(ReferralService.instance.rewardInviter) : '${ReferralService.instance.rewardInviter}'}) : GameT.t('inv_btn'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(side: const BorderSide(color: gLine), padding: const EdgeInsets.symmetric(vertical: 13), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                      onPressed: st.loaded ? () => _gated(() async => _qr()) : null,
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
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(16), border: Border.all(color: gLine)),
                      child: Row(
                        children: [
                          const Icon(Icons.group_add_rounded, color: gGold),
                          const SizedBox(width: 10),
                          const Expanded(child: Text('دوستان دعوت‌شده با کد تو', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800))),
                          Text(wFa(ReferralService.instance.invited), style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 18)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'وقتی دوستت کد تو را ثبت کند، ${wFa(ReferralService.instance.rewardInviter)} سکه برای تو و ${wFa(ReferralService.instance.rewardInvitee)} سکه برای خودش.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: gMuted, fontSize: 12.5, height: 1.7),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(side: const BorderSide(color: gTeal, width: 1.6), padding: const EdgeInsets.symmetric(vertical: 13), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                      onPressed: _saving ? null : () => _gated(_saveCoins),
                      icon: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: gTeal)) : const Icon(Icons.savings_rounded, color: gTeal),
                      label: Text(st.pendingShares > 0 ? 'ذخیره سکه‌ها (${wFa(st.pendingShares)} در انتظار)' : 'ذخیره سکه‌ها', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(height: 18),
                    const Text('کد معرف دوستت را داری؟', style: TextStyle(color: gGold, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _fc,
                            enabled: ReferralService.instance.appliedCode.isEmpty,
                            textDirection: TextDirection.ltr,
                            maxLength: 14,
                            style: const TextStyle(color: Colors.white, letterSpacing: 1.5),
                            decoration: InputDecoration(
                              counterText: '',
                              hintText: 'مثلاً Cyrus123456',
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
                          onPressed: ReferralService.instance.appliedCode.isNotEmpty ? null : () => _gated(_apply),
                          child: _applying
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.4, color: gBg))
                              : Text(ReferralService.instance.appliedCode.isNotEmpty ? '✓ ثبت‌شده' : 'ثبت', style: const TextStyle(fontWeight: FontWeight.w900)),
                        ),
                      ],
                    ),
                    if (ReferralService.instance.appliedCode.isNotEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.lock_rounded, color: gTeal, size: 16),
                            SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'کد معرف شما قبلاً ثبت شده است. برای جلوگیری از تقلب، هر حساب فقط یک بار می‌تواند کد دوست را وارد کند و بعد از آن قابل تغییر نیست.',
                                style: TextStyle(color: gMuted, fontSize: 12, height: 1.7),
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
