import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// آیکون‌های رنگی کلید «بازی و سرگرمی» در صفحه‌ی اصلی: دسته‌ی بازی، رادیو و تلویزیون.
const String _kGamepadSvg = r'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><defs><linearGradient id="gp" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#8f6bff"/><stop offset="1" stop-color="#3b2bb5"/></linearGradient><linearGradient id="gs" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffffff" stop-opacity=".45"/><stop offset="1" stop-color="#ffffff" stop-opacity="0"/></linearGradient></defs><path d="M14 20h36c7 0 11 6 12 15l2 11c1 6-3 10-8 10-4 0-6-2-9-6l-3-4H20l-3 4c-3 4-5 6-9 6-5 0-9-4-8-10l2-11c1-9 5-15 12-15z" fill="url(#gp)" stroke="#1b1450" stroke-width="2"/><path d="M14 20h36c4 0 7 2 9 6H5c2-4 5-6 9-6z" fill="url(#gs)"/><rect x="14" y="31" width="14" height="5" rx="2.5" fill="#fff"/><rect x="18.5" y="26.5" width="5" height="14" rx="2.5" fill="#fff"/><circle cx="45" cy="28.5" r="3.6" fill="#ffd23f"/><circle cx="45" cy="40" r="3.6" fill="#2ee6a6"/><circle cx="39.3" cy="34.2" r="3.6" fill="#38b6ff"/><circle cx="50.7" cy="34.2" r="3.6" fill="#ff4d6d"/></svg>''';

const String _kRadioSvg = r'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><path d="M44 18L52 4" stroke="#cfd6e6" stroke-width="3" stroke-linecap="round"/><circle cx="52" cy="4.5" r="2.5" fill="#ff4d6d"/><rect x="4" y="18" width="56" height="38" rx="8" fill="#ff8a3d" stroke="#6a2a05" stroke-width="2"/><rect x="9" y="23" width="26" height="28" rx="4" fill="#3a1d0b"/><g stroke="#ffcf7a" stroke-width="2.4" stroke-linecap="round"><path d="M13 29h18M13 35h18M13 41h18M13 47h18"/></g><circle cx="46" cy="31" r="7" fill="#ffd23f" stroke="#6a2a05" stroke-width="2"/><path d="M46 31l3-4" stroke="#6a2a05" stroke-width="2" stroke-linecap="round"/><circle cx="46" cy="46" r="5" fill="#37e07b" stroke="#6a2a05" stroke-width="2"/></svg>''';

const String _kTvSvg = r'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><path d="M24 6l8 10 8-10" fill="none" stroke="#cfd6e6" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"/><rect x="5" y="16" width="54" height="36" rx="7" fill="#2b3350" stroke="#0d1226" stroke-width="2"/><rect x="10" y="21" width="44" height="26" rx="4" fill="#0e1b3d"/><g><rect x="10" y="21" width="7.3" height="26" fill="#ffffff"/><rect x="17.3" y="21" width="7.3" height="26" fill="#ffd23f"/><rect x="24.6" y="21" width="7.3" height="26" fill="#27d3e6"/><rect x="31.9" y="21" width="7.3" height="26" fill="#37e07b"/><rect x="39.2" y="21" width="7.3" height="26" fill="#d94cff"/><rect x="46.5" y="21" width="7.5" height="26" fill="#ff4d4d"/></g><rect x="10" y="21" width="44" height="26" rx="4" fill="none" stroke="#ffffff" stroke-opacity=".25"/><rect x="22" y="53" width="20" height="4" rx="2" fill="#2b3350"/></svg>''';

class GamesKeyIcons extends StatelessWidget {
  const GamesKeyIcons({super.key});

  @override
  Widget build(BuildContext context) {
    // از راست به چپ: تلویزیون، رادیو، دسته‌ی بازی (بدون وابستگی به زبان)
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SvgPicture.string(_kGamepadSvg, width: 36, height: 36),
          const SizedBox(width: 7),
          SvgPicture.string(_kRadioSvg, width: 28, height: 28),
          const SizedBox(width: 7),
          SvgPicture.string(_kTvSvg, width: 28, height: 28),
        ],
      ),
    );
  }
}
