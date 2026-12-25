import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// تصویر کارت «تیرانداز» (تفنگ) در فهرست بازی‌ها، هم‌سبک کارت سالن زیبایی.
const String kShooterSvg = r'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 160 110"><defs><linearGradient id="sg" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffe9a8"/><stop offset=".5" stop-color="#e3b448"/><stop offset="1" stop-color="#a87820"/></linearGradient><linearGradient id="sm" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#8fa6c4"/><stop offset=".45" stop-color="#4a607f"/><stop offset="1" stop-color="#26364f"/></linearGradient></defs><ellipse cx="78" cy="103" rx="58" ry="5" fill="#000" opacity=".25"/><path d="M42 52h34l-10 42q-1 5-6 5H40q-6 0-5-6z" fill="url(#sg)"/><path d="M46 62l-6 28M55 62l-6 28" stroke="#8a601a" stroke-width="3" stroke-linecap="round"/><path d="M72 54q3 24 26 18l4-18" fill="none" stroke="url(#sg)" stroke-width="5"/><path d="M82 54q0 9 7 12" fill="none" stroke="#dfe8f5" stroke-width="4" stroke-linecap="round"/><rect x="22" y="26" width="110" height="30" rx="8" fill="url(#sm)" stroke="#fff" stroke-width="1.5"/><rect x="132" y="31" width="10" height="20" rx="3" fill="url(#sg)"/><rect x="34" y="18" width="10" height="10" rx="2" fill="url(#sg)"/><rect x="116" y="18" width="7" height="10" rx="2" fill="url(#sg)"/><path d="M30 33h78" stroke="#fff" stroke-width="3" stroke-linecap="round" opacity=".55"/><path d="M36 41v10M44 41v10M52 41v10" stroke="#1b283d" stroke-width="3" stroke-linecap="round"/><circle cx="92" cy="45" r="6" fill="url(#sg)"/><path d="M144 41l12-14-4 12 8 2-8 3 4 12z" fill="#ff8a3c"/><path d="M24 4l3 8 8 3-8 3-3 8-3-8-8-3 8-3z" fill="#ffd84a"/><path d="M134 72l2 6 6 2-6 2-2 6-2-6-6-2 6-2z" fill="#fff"/></svg>''';

class ShooterIcon extends StatelessWidget {
  const ShooterIcon({super.key, this.height = 92});

  final double height;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.string(kShooterSvg, height: height, fit: BoxFit.contain);
  }
}
