import 'package:flutter/material.dart';

import '../tool_ui.dart';
import 'fc_core.dart';

/// ابزارهای پیشرفته: محل ذخیره، نام‌گذاری خروجی، EXIF، نسبت ابعاد، فضای ذخیره‌سازی
class FcAdvancedPage extends StatefulWidget {
  const FcAdvancedPage({super.key, required this.languageCode, required this.settings});

  final String languageCode;
  final FcSettings settings;

  @override
  State<FcAdvancedPage> createState() => _FcAdvancedPageState();
}

class _FcAdvancedPageState extends State<FcAdvancedPage> {
  late final TextEditingController _sub;
  late final TextEditingController _pre;
  late final TextEditingController _suf;
  int _tempSize = 0;
  int _free = -1;

  String get _l => widget.languageCode;
  String _t(String fa, String en) => fcT(_l, fa, en);
  FcSettings get _s => widget.settings;

  @override
  void initState() {
    super.initState();
    _sub = TextEditingController(text: _s.subfolder);
    _pre = TextEditingController(text: _s.prefix);
    _suf = TextEditingController(text: _s.suffix);
    _refresh();
  }

  @override
  void dispose() {
    _sub.dispose();
    _pre.dispose();
    _suf.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final size = await fcTempSize();
    final env = await FcBridge.env();
    final f = env['publicFree'];
    if (!mounted) return;
    setState(() {
      _tempSize = size;
      _free = f is num ? f.toInt() : -1;
    });
  }

  void _save() {
    _s.subfolder = _sub.text.trim();
    _s.prefix = _pre.text;
    _s.suffix = _suf.text;
    _s.save();
  }

  @override
  Widget build(BuildContext context) {
    final rtl = _l == 'fa' || _l == 'ar';
    return ToolScaffold(
      title: _t('ابزارهای پیشرفته', 'Advanced tools'),
      body: Directionality(
        textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            FcSection(
              title: _t('محل ذخیره‌ی خروجی', 'Output location'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FcChips<String>(
                    options: [
                      FcOpt<String>(_t('گالری (Pictures / Movies)', 'Gallery (Pictures / Movies)'), 'gallery'),
                      FcOpt<String>(_t('پوشه‌ی Downloads', 'Downloads folder'), 'downloads'),
                    ],
                    value: _s.location,
                    onChanged: (v) {
                      setState(() => _s.location = v);
                      _save();
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _sub,
                    style: const TextStyle(color: Colors.white),
                    decoration: toolInputDecoration(_t('نام پوشه‌ی داخل آن', 'Sub-folder name')),
                    onChanged: (_) => _save(),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _t(
                      'مثال: فایل‌ها در Movies/${_sub.text.isEmpty ? '' : _sub.text} یا Pictures/${_sub.text.isEmpty ? '' : _sub.text} ذخیره می‌شوند.',
                      'Example: files are saved in Movies/${_sub.text.isEmpty ? '' : _sub.text} or Pictures/${_sub.text.isEmpty ? '' : _sub.text}.',
                    ),
                    style: const TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                ],
              ),
            ),
            FcSection(
              title: _t('نام فایل خروجی', 'Output file name'),
              child: Column(
                children: [
                  TextField(
                    controller: _pre,
                    style: const TextStyle(color: Colors.white),
                    decoration: toolInputDecoration(_t('پیشوند نام', 'Name prefix')),
                    onChanged: (_) => _save(),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _suf,
                    style: const TextStyle(color: Colors.white),
                    decoration: toolInputDecoration(_t('پسوند نام (قبل از فرمت)', 'Name suffix (before extension)')),
                    onChanged: (_) => _save(),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _t(
                      'برای یک فایل می‌توانید نام کامل دلخواه را در همان صفحه‌ی فشرده‌سازی هم بنویسید.',
                      'For a single file you can also type a full custom name on the compression page.',
                    ),
                    style: const TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                ],
              ),
            ),
            FcSection(
              title: _t('عکس', 'Photos'),
              child: Column(
                children: [
                  FcSwitchRow(
                    title: _t('حفظ اطلاعات EXIF', 'Keep EXIF data'),
                    subtitle: _t(
                      'تاریخ، دوربین و موقعیت مکانی (فقط خروجی JPG). خاموش = حذف کامل برای حریم خصوصی بهتر.',
                      'Date, camera and GPS (JPG output only). Off = removed for better privacy.',
                    ),
                    value: _s.keepExif,
                    onChanged: (v) {
                      setState(() => _s.keepExif = v);
                      _save();
                    },
                  ),
                  FcSwitchRow(
                    title: _t('حفظ نسبت ابعاد', 'Keep aspect ratio'),
                    subtitle: _t(
                      'هنگام تغییر ابعاد، عکس کشیده نمی‌شود.',
                      'The image is not stretched when resizing.',
                    ),
                    value: _s.keepAspect,
                    onChanged: (v) {
                      setState(() => _s.keepAspect = v);
                      _save();
                    },
                  ),
                ],
              ),
            ),
            FcSection(
              title: _t('فضای ذخیره‌سازی', 'Storage'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _t('فضای خالی دستگاه: ', 'Free space: ') + (_free >= 0 ? fcBytes(_free) : '—'),
                    style: const TextStyle(color: Colors.white70),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _t('فایل‌های موقت: ', 'Temporary files: ') + fcBytes(_tempSize),
                    style: const TextStyle(color: Colors.white70),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await fcCleanTemp();
                      await _refresh();
                    },
                    icon: const Icon(Icons.cleaning_services_rounded),
                    label: Text(_t('پاک‌سازی فایل‌های موقت', 'Clear temporary files')),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: kToolGold,
                      side: BorderSide(color: kToolGold.withValues(alpha: 0.5)),
                    ),
                  ),
                ],
              ),
            ),
            FcSection(
              title: _t('درباره‌ی موتور پردازش', 'About the engine'),
              child: Text(
                _t(
                  'فیلم با کدک سخت‌افزاری خود اندروید (Media3) و عکس با APIهای بومی اندروید پردازش می‌شود؛ هیچ کتابخانه‌ی سنگینی به برنامه اضافه نشده است. '
                      'خروجی فیلم همیشه MP4 است (H.265 یا H.264). فرمت‌های ورودی MOV، MKV، WebM و… در صورت پشتیبانی گوشی خوانده و به MP4 تبدیل می‌شوند.',
                  'Video uses Android’s own hardware codecs (Media3) and photos use native Android APIs; no heavy library was added to the app. '
                      'Video output is always MP4 (H.265 or H.264). MOV, MKV, WebM and other inputs are read when the phone supports them and converted to MP4.',
                ),
                style: const TextStyle(color: Colors.white60, fontSize: 12.5, height: 1.6),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
