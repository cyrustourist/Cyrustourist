import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// تصویر بزرگ کارت «سالن زیبایی سایروس» در فهرست بازی‌ها:
/// آینه‌ی آرایش، لاک، رژلب و ستاره‌های درخشان.
const String kBeautySvg = r'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 160 110"><defs><linearGradient id="gd" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#ffe9a8"/><stop offset=".5" stop-color="#e3b448"/><stop offset="1" stop-color="#a87820"/></linearGradient><radialGradient id="mr" cx=".35" cy=".3"><stop offset="0" stop-color="#ffffff"/><stop offset=".6" stop-color="#f6dcf2"/><stop offset="1" stop-color="#d9b2ee"/></radialGradient><linearGradient id="lp" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#ff5f8f"/><stop offset="1" stop-color="#b3002d"/></linearGradient><linearGradient id="pl" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#c58cff"/><stop offset="1" stop-color="#7a3fd1"/></linearGradient></defs><ellipse cx="80" cy="102" rx="64" ry="6" fill="#000" opacity=".25"/><rect x="72" y="74" width="16" height="26" rx="5" fill="url(#gd)"/><rect x="58" y="96" width="44" height="7" rx="3.5" fill="url(#gd)"/><circle cx="80" cy="42" r="36" fill="url(#gd)"/><circle cx="80" cy="42" r="30" fill="url(#mr)" stroke="#fff" stroke-width="2"/><path d="M58 28Q66 16 82 14" stroke="#fff" stroke-width="5" stroke-linecap="round" fill="none" opacity=".85"/><path d="M96 62Q106 54 108 44" stroke="#fff" stroke-width="3" stroke-linecap="round" fill="none" opacity=".5"/><path d="M80 52c-9-7-14-12-14-17a7 7 0 0 1 14-2 7 7 0 0 1 14 2c0 5-5 10-14 17z" fill="#ff5f8f" stroke="#fff" stroke-width="1.5"/><g transform="translate(18 50)"><rect x="3" y="0" width="14" height="10" rx="3" fill="#2b1b2e"/><rect x="0" y="9" width="20" height="34" rx="7" fill="url(#pl)" stroke="#fff" stroke-width="1.5"/><rect x="4" y="14" width="4" height="22" rx="2" fill="#fff" opacity=".5"/></g><g transform="translate(124 44)"><rect x="3" y="0" width="14" height="22" rx="3" fill="url(#lp)"/><path d="M3 0Q10 -9 17 0Z" fill="#ff7fa6"/><rect x="0" y="22" width="20" height="26" rx="4" fill="url(#gd)"/><rect x="3" y="26" width="3.5" height="18" rx="1.7" fill="#fff" opacity=".55"/></g><g fill="#fff"><path d="M30 18l3 8 8 3-8 3-3 8-3-8-8-3 8-3z" fill="#ffd84a"/><path d="M140 14l2 6 6 2-6 2-2 6-2-6-6-2 6-2z"/><path d="M126 86l1.6 4.4 4.4 1.6-4.4 1.6-1.6 4.4-1.6-4.4-4.4-1.6 4.4-1.6z" fill="#ffd84a"/></g></svg>''';

class BeautySalonIcon extends StatelessWidget {
  const BeautySalonIcon({super.key, this.height = 88});

  final double height;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.string(kBeautySvg, height: height, fit: BoxFit.contain);
  }
}
