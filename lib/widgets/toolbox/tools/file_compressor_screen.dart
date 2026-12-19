import 'package:flutter/material.dart';

import 'file_compressor/fc_advanced_page.dart';
import 'file_compressor/fc_core.dart';
import 'file_compressor/fc_image_page.dart';
import 'file_compressor/fc_video_page.dart';
import 'tool_ui.dart';

/// فشرده‌ساز فایل — صفحه‌ی اصلی (فیلم، عکس، ابزارهای پیشرفته)
/// همه‌چیز روی خود گوشی و کاملاً آفلاین انجام می‌شود.
class FileCompressorScreen extends StatefulWidget {
  const FileCompressorScreen({super.key, this.languageCode = 'fa'});

  final String languageCode;

  @override
  State<FileCompressorScreen> createState() => _FileCompressorScreenState();
}

class _FileCompressorScreenState extends State<FileCompressorScreen> {
  FcSettings? _s;

  String get _l => widget.languageCode;
  String _t(String fa, String en) => fcT(_l, fa, en);

  @override
  void initState() {
    super.initState();
    FcSettings.load().then((s) {
      if (mounted) setState(() => _s = s);
    });
  }

  void _open(Widget page) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    final rtl = _l == 'fa' || _l == 'ar';
    return ToolScaffold(
      title: _t('فشرده‌ساز فایل', 'File Compressor'),
      body: s == null
          ? const Center(child: CircularProgressIndicator(color: kToolGold))
          : Directionality(
              textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: toolCardDecoration(border: kFcAccent),
                    child: Row(
                      children: [
                        const Icon(Icons.verified_user_rounded, color: kFcAccent),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _t(
                              'کاملاً آفلاین: فایل‌های شما روی همین گوشی پردازش می‌شوند و هیچ‌چیز به سرور ارسال نمی‌شود.',
                              'Fully offline: your files are processed on this phone and nothing is sent to any server.',
                            ),
                            style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  _HubCard(
                    icon: Icons.movie_filter_rounded,
                    color: const Color(0xff78b8ff),
                    title: _t('فشرده‌سازی فیلم', 'Compress video'),
                    subtitle: _t(
                      'MP4 · MOV · MKV · WebM — کیفیت، رزولوشن، بیت‌ریت و نرخ فریم',
                      'MP4 · MOV · MKV · WebM — quality, resolution, bitrate and frame rate',
                    ),
                    onTap: () => _open(FcVideoPage(languageCode: _l, settings: s)),
                  ),
                  _HubCard(
                    icon: Icons.photo_size_select_large_rounded,
                    color: const Color(0xffffc857),
                    title: _t('فشرده‌سازی عکس', 'Compress photos'),
                    subtitle: _t(
                      'JPG · PNG · WebP — تبدیل فرمت، تغییر ابعاد، حجم دلخواه، چند عکس هم‌زمان',
                      'JPG · PNG · WebP — convert, resize, target size, batch mode',
                    ),
                    onTap: () => _open(FcImagePage(languageCode: _l, settings: s)),
                  ),
                  _HubCard(
                    icon: Icons.tune_rounded,
                    color: const Color(0xffc9a7ff),
                    title: _t('ابزارهای پیشرفته', 'Advanced tools'),
                    subtitle: _t(
                      'محل ذخیره، نام فایل خروجی، EXIF، نسبت ابعاد و پاک‌سازی فایل‌های موقت',
                      'Save location, output names, EXIF, aspect ratio and temp cleanup',
                    ),
                    onTap: () => _open(FcAdvancedPage(languageCode: _l, settings: s)),
                  ),
                ],
              ),
            ),
    );
  }
}

class _HubCard extends StatelessWidget {
  const _HubCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: toolCardDecoration(border: color),
          child: Row(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(icon, color: color, size: 30),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: const TextStyle(color: Colors.white60, fontSize: 12, height: 1.5),
                    ),
                  ],
                ),
              ),
              Icon(Icons.arrow_forward_ios_rounded, color: color.withValues(alpha: 0.8)),
            ],
          ),
        ),
      ),
    );
  }
}
