import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/language/menu_translations.dart';
import '../../services/file_transfer_service.dart';

const Color _bg = Color(0xff071722);
const Color _card = Color(0xff0e2433);
const Color _gold = Color(0xffffd36a);
const Color _teal = Color(0xff29e0ad);
const Color _sendBlue = Color(0xff4a5cff);
const Color _recvBlue = Color(0xff18b4f8);

/// جابه‌جایی عکس، فیلم و فایل بین دو گوشی بدون اینترنت (کیفیت اصلی، بدون فشرده‌سازی).
/// مثل زاپیا: «ارسال» و «دریافت». فرستنده دیده می‌شود، گیرنده او را پیدا و وصل می‌شود؛ انتقال روی وای‌فای مستقیم.
class FileTransferPage extends StatefulWidget {
  const FileTransferPage({super.key, this.target = ''});

  /// نام گوشی مقصد (وقتی از فهرست «افراد نزدیک» می‌آید)؛ در فهرست جستجو برجسته می‌شود.
  final String target;

  @override
  State<FileTransferPage> createState() => _FileTransferPageState();
}

class _FileTransferPageState extends State<FileTransferPage> with SingleTickerProviderStateMixin {
  final FileTransferService _svc = FileTransferService.instance;
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(seconds: 3))..repeat();
  bool _busy = false;
  bool _dlg = false;

  bool get _fa => MenuLanguage.current == 'fa';
  String _t(String fa, String en) => _fa ? fa : en;

  @override
  void initState() {
    super.initState();
    _svc.addListener(_onChange);
    _svc.reset();
  }

  @override
  void dispose() {
    _svc.removeListener(_onChange);
    _pulse.dispose();
    _svc.close();
    try {
      FilePicker.platform.clearTemporaryFiles();
    } catch (_) {}
    super.dispose();
  }

  void _onChange() {
    if (!mounted) return;
    setState(() {});
    final p = _svc.pending;
    if (p != null && !_dlg) _confirm(p);
  }

  Future<void> _confirm(PendingConn p) async {
    _dlg = true;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Directionality(
        textDirection: MenuLanguage.isRtl ? TextDirection.rtl : TextDirection.ltr,
        child: AlertDialog(
          backgroundColor: _card,
          title: Text(_t('«${p.name}» می‌خواهد وصل شود؟', '“${p.name}” wants to connect'), style: const TextStyle(color: _gold, fontWeight: FontWeight.w900, fontSize: 16)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_t('این کد باید در هر دو گوشی یکی باشد:', 'This code must be the same on both phones:'), style: const TextStyle(color: Colors.white70, height: 1.7)),
              const SizedBox(height: 10),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Text(p.token, style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: 4)),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(_t('رد', 'Decline'), style: const TextStyle(color: Colors.white70))),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: _gold, foregroundColor: _bg),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(_t('قبول', 'Accept'), style: const TextStyle(fontWeight: FontWeight.w900)),
            ),
          ],
        ),
      ),
    );
    _dlg = false;
    if (ok == true) {
      await _svc.accept();
    } else {
      await _svc.reject();
    }
  }

  Future<void> _start(bool send) async {
    if (_busy) return;
    setState(() => _busy = true);
    final ok = send ? await _svc.startSending() : await _svc.startReceiving();
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) _snack(_errText());
  }

  String _errText() {
    switch (_svc.error) {
      case 'perm':
        return _t('مجوزهای «مکان» و «دستگاه‌های نزدیک» را بدهید و GPS را روشن کنید', 'Allow Location and Nearby devices permissions and turn on location');
      case 'wifi':
        return _t('وای‌فای را روشن کنید (لازم نیست به مودم یا اینترنت وصل باشد). انتقال فقط روی وای‌فای سریع است.', 'Turn Wi‑Fi on (no router or internet needed). Transfers run over fast Wi‑Fi.');
      case 'start':
        return _t('شروع نشد. وای‌فای، بلوتوث و GPS را روشن کنید و دوباره تلاش کنید (اینترنت لازم نیست)', 'Could not start. Turn on Wi‑Fi, Bluetooth and location, then try again (no internet needed)');
      case 'rejected':
        return _t('اتصال انجام نشد (رد شد یا کدها یکی نبود)', 'Connection was declined');
      case 'failed':
        return _t('اتصال برقرار نشد. دوباره تلاش کنید', 'Could not connect. Try again');
      default:
        return '';
    }
  }

  void _snack(String msg, {bool settings = false}) {
    if (msg.isEmpty) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      duration: const Duration(seconds: 6),
      content: Text(msg),
      action: settings || _svc.error == 'perm' ? SnackBarAction(label: _t('تنظیمات', 'Settings'), onPressed: openAppSettings) : null,
    ));
  }

  Future<void> _pick(FileType type) async {
    try {
      final r = await FilePicker.platform.pickFiles(type: type, allowMultiple: true, withData: false, withReadStream: false, onFileLoading: (s) {
        // فیلم‌های بزرگ قبل از ارسال کپی می‌شوند؛ کاربر بداند برنامه گیر نکرده
        if (s == FilePickerStatus.picking && mounted) _snack(_t('در حال آماده‌سازی فایل… کمی صبر کنید', 'Preparing the file… please wait'));
      });
      if (r == null || !mounted) return;
      var sent = 0;
      for (final f in r.files) {
        final path = f.path;
        if (path == null) continue;
        if (await _svc.sendFile(path, f.name, f.size)) sent++;
      }
      if (!mounted) return;
      if (sent == 0) {
        _snack(_t('ارسال نشد. اتصال را بررسی کنید', 'Could not send. Check the connection'));
      }
    } catch (_) {
      if (mounted) _snack(_t('انتخاب فایل انجام نشد', 'Could not pick files'));
    }
  }

  Future<void> _sendApp() async {
    _snack(_t('در حال آماده‌سازی برنامه…', 'Preparing the app…'));
    final e = await _svc.sendAppApk();
    if (!mounted || e == null) return;
    switch (e) {
      case 'split':
        _snack(_t('این نسخه از برنامه به‌صورت بستهٔ چندبخشی نصب شده و ارسالش ممکن نیست. فایل APK را از دانلود مستقیم نصب کنید.', 'This install is a split package and cannot be shared. Install the app from a direct APK download.'));
        break;
      case 'link':
        _snack(_t('اتصال برقرار نیست', 'Not connected'));
        break;
      default:
        _snack(_t('ارسال برنامه انجام نشد', 'Could not send the app'));
    }
  }

  Future<void> _sendPlaces() async {
    final e = await _svc.sendFavorites();
    if (!mounted || e == null) return;
    switch (e) {
      case 'empty':
        _snack(_t('هنوز مکانی در علاقه‌مندی‌های نقشه ندارید', 'You have no saved map places yet'));
        break;
      case 'link':
        _snack(_t('اتصال برقرار نیست', 'Not connected'));
        break;
      default:
        _snack(_t('ارسال انجام نشد', 'Could not send'));
    }
  }

  String _speed(double bps) {
    if (bps <= 0) return '';
    if (bps < 1024 * 1024) return '${(bps / 1024).round()} KB/s';
    return '${(bps / (1024 * 1024)).toStringAsFixed(1)} MB/s';
  }

  String _size(int b) {
    if (b <= 0) return '';
    if (b < 1024 * 1024) return '${(b / 1024).ceil()} KB';
    if (b < 1024 * 1024 * 1024) return '${(b / (1024 * 1024)).toStringAsFixed(1)} MB';
    return '${(b / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: MenuLanguage.isRtl ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: _bg,
          elevation: 0,
          centerTitle: true,
          iconTheme: const IconThemeData(color: _gold),
          title: Text(_t('جابه‌جایی فایل بدون اینترنت', 'Offline file transfer'), style: const TextStyle(color: _gold, fontWeight: FontWeight.w900, fontSize: 17)),
        ),
        body: SafeArea(child: _body()),
      ),
    );
  }

  Widget _body() {
    switch (_svc.stage) {
      case 'linked':
        return _linked();
      case 'wait':
        return _waitSend();
      case 'search':
        return _search();
      case 'connecting':
        return _center(
          icon: Icons.sync_rounded,
          title: _t('در حال اتصال…', 'Connecting…'),
          text: _svc.linkCode.isEmpty ? _t('اتصال را در گوشی فرستنده قبول کنید.', 'Accept the connection on the sender phone.') : _t('اتصال را در گوشی فرستنده قبول کنید.\nکد باید یکی باشد: ${_svc.linkCode}', 'Accept the connection on the sender phone.\nThe code must match: ${_svc.linkCode}'),
          spinner: true,
          action: _outlined(_t('لغو', 'Cancel'), _svc.reset),
        );
      case 'lost':
        return _center(
          icon: Icons.link_off_rounded,
          title: _t('ارتباط قطع شد', 'Connection lost'),
          text: _t('دو گوشی را نزدیک هم نگه دارید و دوباره وصل شوید.', 'Keep the phones close and connect again.'),
          action: _big(Icons.refresh_rounded, _t('بازگشت', 'Back'), _svc.reset),
        );
      default:
        return _home();
    }
  }

  Widget _circleBtn({required Color color, required Widget icon, required String label, required VoidCallback? onTap}) {
    return Expanded(
      child: Opacity(
        opacity: onTap == null ? 0.5 : 1,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 150,
                height: 150,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CustomPaint(size: const Size(150, 150), painter: _DashedCirclePainter(color)),
                    Container(width: 120, height: 120, decoration: BoxDecoration(color: color, shape: BoxShape.circle), child: Center(child: icon)),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 21)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _home() {
    final err = _errText();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        if (widget.target.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(14), border: Border.all(color: _teal.withValues(alpha: 0.6))),
            child: Text(
              _t('ارسال برای «${widget.target}»: شما «ارسال» را بزنید و از او بخواهید «دریافت» را بزند.', 'Sending to “${widget.target}”: tap “Send” and ask them to tap “Receive”.'),
              style: const TextStyle(color: Colors.white, height: 1.8),
            ),
          ),
        const SizedBox(height: 22),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _circleBtn(
              color: _sendBlue,
              icon: Transform.rotate(angle: -0.55, child: const Icon(Icons.send_rounded, color: Colors.white, size: 54, textDirection: TextDirection.ltr)),
              label: _t('ارسال', 'SEND'),
              onTap: _busy ? null : () => _start(true),
            ),
            _circleBtn(
              color: _recvBlue,
              icon: const Icon(Icons.move_to_inbox_rounded, color: Colors.white, size: 60),
              label: _t('دریافت', 'RECEIVE'),
              onTap: _busy ? null : () => _start(false),
            ),
          ],
        ),
        const SizedBox(height: 26),
        if (_busy) const Padding(padding: EdgeInsets.only(bottom: 12), child: Center(child: CircularProgressIndicator(color: _gold))),
        if (err.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(err, textAlign: TextAlign.center, style: const TextStyle(color: Colors.orangeAccent, height: 1.7)),
          ),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(16), border: Border.all(color: _gold.withValues(alpha: 0.35))),
          child: Text(
            _t(
              'یک گوشی «ارسال» را بزند و گوشی دیگر «دریافت» را؛ بعد نام فرستنده را انتخاب کند. وای‌فای هر دو گوشی روشن باشد (به مودم یا اینترنت نیازی نیست): انتقال روی وای‌فای مستقیم و با سرعت بالا انجام می‌شود و بلوتوث فقط برای پیدا کردن گوشی است. فایل‌ها بدون فشرده‌سازی و با کیفیت اصلی می‌روند و فایل دریافتی خودکار در گالری یا پوشهٔ Download ذخیره می‌شود.',
              'One phone taps “Send”, the other taps “Receive” and picks the sender. Keep Wi‑Fi on on both phones (no router or internet needed): files move over direct Wi‑Fi at high speed, Bluetooth is only used to find the phone. Files keep original quality and are saved automatically to the gallery or the Downloads folder.',
            ),
            style: const TextStyle(color: Colors.white70, height: 1.8),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          _t('با شروع این بخش، شبکهٔ چت آفلاین خاموش می‌شود.', 'Starting this turns the offline chat network off.'),
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white38, fontSize: 12, height: 1.7),
        ),
      ],
    );
  }

  Widget _search() {
    final list = _svc.found.entries.toList();
    if (widget.target.isNotEmpty) {
      list.sort((a, b) => (b.value == widget.target ? 1 : 0).compareTo(a.value == widget.target ? 1 : 0));
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Row(
          children: [
            const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: _gold)),
            const SizedBox(width: 10),
            Expanded(child: Text(_t('در جستجوی گوشی‌های فرستنده…', 'Looking for sender phones…'), style: const TextStyle(color: _gold, fontWeight: FontWeight.w800))),
          ],
        ),
        const SizedBox(height: 14),
        if (list.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(_t('هنوز گوشی‌ای پیدا نشد.\nدر گوشی مقابل «ارسال» را بزنید و نزدیک هم باشید.', 'No phone found yet.\nOn the other phone tap “Send” and stay close.'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white54, height: 1.8)),
          )
        else
          for (final e in list)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(16), border: Border.all(color: e.value == widget.target ? _teal : _gold.withValues(alpha: 0.25), width: e.value == widget.target ? 2 : 1)),
              child: Row(
                children: [
                  const Icon(Icons.phone_android_rounded, color: _teal),
                  const SizedBox(width: 10),
                  Expanded(child: Text(e.value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800))),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: _gold, foregroundColor: _bg),
                    onPressed: () => _svc.connectTo(e.key),
                    child: Text(_t('اتصال', 'Connect'), style: const TextStyle(fontWeight: FontWeight.w900)),
                  ),
                ],
              ),
            ),
        const SizedBox(height: 10),
        _outlined(_t('لغو', 'Cancel'), _svc.reset),
      ],
    );
  }

  Widget _linked() {
    final items = _svc.items;
    return Column(
      children: [
        Container(
          margin: const EdgeInsets.fromLTRB(14, 4, 14, 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(16), border: Border.all(color: _teal.withValues(alpha: 0.6))),
          child: Row(
            children: [
              const Icon(Icons.link_rounded, color: _teal, size: 26),
              const SizedBox(width: 10),
              Expanded(child: Text(_svc.peerCount > 1 ? _t('متصل به ${_svc.peerCount} گوشی: ${_svc.peerName}', 'Connected to ${_svc.peerCount} phones: ${_svc.peerName}') : _t('متصل به ${_svc.peerName}', 'Connected to ${_svc.peerName}'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800))),
              TextButton(
                onPressed: _svc.reset,
                child: Text(_t('قطع', 'Disconnect'), style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w900)),
              ),
            ],
          ),
        ),
        if (_svc.canAddMore) _addMore(),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              Expanded(child: _pickBtn(Icons.photo_library_rounded, _t('عکس و ویدیو', 'Photos & videos'), () => _pick(FileType.media))),
              const SizedBox(width: 10),
              Expanded(child: _pickBtn(Icons.insert_drive_file_rounded, _t('فایل', 'Files'), () => _pick(FileType.any))),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
          child: _pickBtn(Icons.system_update_rounded, _t('ارسال نسخهٔ برنامه (APK)', 'Send this app (APK)'), _sendApp),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
          child: _pickBtn(Icons.favorite_rounded, _t('ارسال علاقه‌مندی‌های نقشه', 'Send my saved map places'), _sendPlaces),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: items.isEmpty
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_t('فایلی انتخاب نشده.\nتا پایان انتقال این صفحه را باز نگه دارید.', 'Nothing sent yet.\nKeep this page open until transfers finish.'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white54, height: 1.8))))
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 16),
                  itemCount: items.length,
                  itemBuilder: (_, i) => _row(items[i]),
                ),
        ),
      ],
    );
  }

  Widget _waitSend() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: [
        Text(_t('در انتظار گیرنده…', 'Waiting for a receiver…'), textAlign: TextAlign.center, style: const TextStyle(color: _gold, fontWeight: FontWeight.w900, fontSize: 18)),
        const SizedBox(height: 18),
        Center(
          child: SizedBox(
            width: 220,
            height: 220,
            child: AnimatedBuilder(
              animation: _pulse,
              builder: (_, __) => Stack(
                alignment: Alignment.center,
                children: [
                  for (var i = 0; i < 3; i++)
                    Builder(builder: (_) {
                      final v = (_pulse.value + i / 3) % 1.0;
                      return Container(
                        width: 70 + 150 * v,
                        height: 70 + 150 * v,
                        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: _sendBlue.withValues(alpha: (1 - v) * 0.8), width: 3)),
                      );
                    }),
                  Container(
                    width: 84,
                    height: 84,
                    decoration: const BoxDecoration(color: _sendBlue, shape: BoxShape.circle),
                    child: Center(child: Transform.rotate(angle: -0.55, child: const Icon(Icons.send_rounded, color: Colors.white, size: 40, textDirection: TextDirection.ltr))),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        Text(
          _t('در گوشی مقابل «دریافت» را بزنید و نام این گوشی (${_svc.myName}) را انتخاب کنید.', 'On the other phone tap “Receive” and pick this phone (${_svc.myName}).'),
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white70, height: 1.8),
        ),
        const SizedBox(height: 16),
        Center(child: _outlined(_t('لغو', 'Cancel'), _svc.reset)),
      ],
    );
  }

  /// گیرنده‌های بیشتر پیش از اولین ارسال (ارسال همزمان به چند گوشی)
  Widget _addMore() {
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(14), border: Border.all(color: _gold.withValues(alpha: 0.3))),
      child: Text(
        _t('می‌خواهید به چند گوشی بفرستید؟ گوشی‌های دیگر هم «دریافت» را بزنند و نام شما را انتخاب کنند؛ بعد از اولین ارسال دیگر کسی اضافه نمی‌شود.', 'Send to several phones? Ask them to tap “Receive” and pick you. No one can join after the first send.'),
        style: const TextStyle(color: Colors.white70, height: 1.7, fontSize: 12.5),
      ),
    );
  }

  Widget _row(TransferItem it) {
    String status;
    Color color = Colors.white60;
    switch (it.state) {
      case 'done':
        if (it.mine) {
          status = _t('ارسال شد', 'Sent');
        } else if (it.saved == 'places') {
          status = _t('${it.imported} مکان به علاقه‌مندی‌ها اضافه شد', '${it.imported} places added to favorites');
        } else {
          status = it.saved == 'gallery' ? _t('ذخیره شد در گالری (پوشهٔ Cyrustourist)', 'Saved to gallery (Cyrustourist)') : _t('ذخیره شد در Download/Cyrustourist', 'Saved to Download/Cyrustourist') + (it.isApk ? _t('\nبرای نصب، فایل را از مدیر فایل یا Download باز کنید.', '\nOpen the file from Downloads to install.') : '');
        }
        color = _teal;
        break;
      case 'saving':
        status = _t('در حال ذخیره…', 'Saving…');
        break;
      case 'failed':
        status = _t('ناموفق', 'Failed');
        color = Colors.redAccent;
        break;
      default:
        status = it.mine ? _t('در حال ارسال…', 'Sending…') : _t('در حال دریافت…', 'Receiving…');
    }
    final sz = _size(it.size);
    final spd = it.state == 'run' ? _speed(it.speed) : '';
    if (it.mine && it.peerName.isNotEmpty && _svc.peerCount > 1) status = '$status → ${it.peerName}';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white12)),
      child: Row(
        children: [
          Icon(it.mine ? Icons.north_east_rounded : Icons.south_west_rounded, color: it.mine ? _gold : _teal),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(it.name.isEmpty ? '…' : it.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                const SizedBox(height: 3),
                Text((sz.isEmpty ? status : '$status · $sz') + (spd.isEmpty ? '' : ' · $spd'), style: TextStyle(color: color, fontSize: 12)),
                if (it.state == 'run' && it.size > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(value: it.progress, minHeight: 5, backgroundColor: Colors.white12, color: _gold),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _pickBtn(IconData icon, String text, VoidCallback onTap) {
    return FilledButton.icon(
      style: FilledButton.styleFrom(backgroundColor: _gold, foregroundColor: _bg, padding: const EdgeInsets.symmetric(vertical: 14)),
      onPressed: onTap,
      icon: Icon(icon),
      label: Text(text, style: const TextStyle(fontWeight: FontWeight.w900)),
    );
  }

  Widget _step(String n, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(radius: 12, backgroundColor: _gold, child: Text(n, style: const TextStyle(color: _bg, fontWeight: FontWeight.w900, fontSize: 12))),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(color: Colors.white70, height: 1.6))),
        ],
      ),
    );
  }

  Widget _big(IconData icon, String text, VoidCallback? onTap) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: _gold, foregroundColor: _bg, disabledBackgroundColor: Colors.white12, padding: const EdgeInsets.symmetric(vertical: 16)),
        onPressed: onTap,
        icon: Icon(icon),
        label: Text(text, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
      ),
    );
  }

  Widget _outlined(String text, VoidCallback onTap) {
    return OutlinedButton(
      style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white24), padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 12)),
      onPressed: onTap,
      child: Text(text),
    );
  }

  Widget _center({required IconData icon, required String title, required String text, Widget? action, bool spinner = false}) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: _gold, size: 54),
            const SizedBox(height: 14),
            Text(title, textAlign: TextAlign.center, style: const TextStyle(color: _gold, fontWeight: FontWeight.w900, fontSize: 18)),
            const SizedBox(height: 10),
            Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, height: 1.8)),
            if (spinner) const Padding(padding: EdgeInsets.only(top: 16), child: CircularProgressIndicator(color: _gold)),
            if (action != null) Padding(padding: const EdgeInsets.only(top: 20), child: action),
          ],
        ),
      ),
    );
  }
}


/// حلقهٔ نقطه‌چین دور دکمه‌های «ارسال» و «دریافت» (مثل زاپیا)
class _DashedCirclePainter extends CustomPainter {
  _DashedCirclePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2 - 3;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    const n = 48;
    final step = 2 * pi / n;
    for (var i = 0; i < n; i++) {
      canvas.drawArc(Rect.fromCircle(center: c, radius: r), i * step, step * 0.45, false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _DashedCirclePainter old) => old.color != color;
}
