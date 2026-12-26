import 'package:flutter/widgets.dart';

/// تصویر کارت «تیراندازی»: سرباز زانوزده در حال نشانه‌گیری.
class ShooterIcon extends StatelessWidget {
  const ShooterIcon({super.key, this.height = 92});

  final double height;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/images/games/shooter_soldier.webp',
      height: height,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
    );
  }
}
