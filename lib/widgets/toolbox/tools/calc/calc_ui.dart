import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../tool_ui.dart';

/// اجزای سه‌بعدی ماشین‌حساب: کلید برجسته، کارت، دکمه‌ی حالت و فیلدها.

Color shade(Color c, double amount) {
  final hsl = HSLColor.fromColor(c);
  final l = (hsl.lightness + amount).clamp(0.0, 1.0).toDouble();
  return hsl.withLightness(l).toColor();
}

const Color kTeal = Color(0xff73e0a0);
const Color kViolet = Color(0xffb9a7ff);
const Color kRed = Color(0xffff8585);
const Color kKeyNum = Color(0xff2a4d64);
const Color kKeyOp = Color(0xff375c76);
const Color kKeyFn = Color(0xff173a4c);
const Color kKeyMem = Color(0xff1f3560);
const Color kKeyAc = Color(0xff5a2c36);
const Color kKeyGold = Color(0xffffcb47);

// ---------------------------------------------------------------- کلید سه‌بعدی

class Key3D extends StatefulWidget {
  const Key3D({
    super.key,
    required this.label,
    required this.onTap,
    this.color = kKeyNum,
    this.fg = Colors.white,
    this.size = 20,
    this.bold = false,
    this.depth = 5,
    this.radius = 14,
    this.active = false,
    this.onLongPress,
  });

  final String label;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final Color color;
  final Color fg;
  final double size;
  final bool bold;
  final double depth;
  final double radius;
  final bool active;

  @override
  State<Key3D> createState() => _Key3DState();
}

class _Key3DState extends State<Key3D> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.color;
    final d = widget.depth;
    final r = BorderRadius.circular(widget.radius);
    final face = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: r,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [shade(c, 0.10), c, shade(c, -0.03)],
          stops: const [0.0, 0.55, 1.0],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: widget.active ? 0.55 : 0.14)),
      ),
      child: Stack(
        children: [
          Positioned(
            left: 8,
            right: 8,
            top: 2,
            height: 3,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.20),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  widget.label,
                  style: TextStyle(
                    color: widget.fg,
                    fontSize: widget.size,
                    fontWeight: widget.bold ? FontWeight.w900 : FontWeight.w600,
                    shadows: const [Shadow(color: Color(0x99000000), blurRadius: 2, offset: Offset(0, 1))],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Stack(
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: r,
                  color: shade(c, -0.16),
                  boxShadow: [
                    const BoxShadow(color: Color(0x88000000), blurRadius: 7, offset: Offset(0, 4)),
                    if (widget.active) BoxShadow(color: widget.fg.withValues(alpha: 0.35), blurRadius: 12),
                  ],
                ),
              ),
            ),
            AnimatedPositioned(
              duration: const Duration(milliseconds: 55),
              curve: Curves.easeOut,
              left: 0,
              right: 0,
              top: _down ? d - 1 : 0.0,
              bottom: _down ? 1.0 : d,
              child: face,
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- دکمه‌ی حالت (قرص)

class Pill3D extends StatelessWidget {
  const Pill3D({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.selected = false,
    this.small = false,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final bool selected;
  final bool small;

  @override
  Widget build(BuildContext context) {
    const base = Color(0xff1f4258);
    final fg = selected ? const Color(0xff2a1a00) : Colors.white;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        margin: const EdgeInsets.fromLTRB(3, 2, 3, 6),
        padding: EdgeInsets.symmetric(horizontal: small ? 10 : 12, vertical: small ? 5 : 7),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: selected ? const [Color(0xffffe08a), Color(0xffe2a82a)] : [shade(base, 0.08), base],
          ),
          border: Border.all(color: Colors.white.withValues(alpha: selected ? 0.55 : 0.12)),
          boxShadow: [
            BoxShadow(color: selected ? const Color(0xff8a5d00) : shade(base, -0.15), offset: const Offset(0, 3)),
            const BoxShadow(color: Color(0x66000000), offset: Offset(0, 5), blurRadius: 6),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) Icon(icon, size: small ? 15 : 17, color: fg),
            if (icon != null) const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(color: fg, fontSize: small ? 12.5 : 13.5, fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
    );
  }
}

/// ردیف انتخاب (چند دکمه‌ی قرصی که یکی انتخاب می‌شود)
class ChoiceRow extends StatelessWidget {
  const ChoiceRow({
    super.key,
    required this.items,
    required this.index,
    required this.onChanged,
    this.small = true,
  });

  final List<String> items;
  final int index;
  final ValueChanged<int> onChanged;
  final bool small;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      children: [
        for (var i = 0; i < items.length; i++)
          Pill3D(label: items[i], small: small, selected: i == index, onTap: () => onChanged(i)),
      ],
    );
  }
}

// ---------------------------------------------------------------- کارت

class Card3D extends StatelessWidget {
  const Card3D({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(12),
    this.radius = 18,
    this.accent,
  });

  final Widget child;
  final EdgeInsets padding;
  final double radius;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff18394d), Color(0xff0c2230)],
        ),
        border: Border.all(color: (accent ?? kToolGold).withValues(alpha: 0.28)),
        boxShadow: const [
          BoxShadow(color: Color(0x99000000), blurRadius: 14, offset: Offset(0, 8)),
          BoxShadow(color: Color(0x0Dffffff), offset: Offset(0, -1)),
        ],
      ),
      child: child,
    );
  }
}

// ---------------------------------------------------------------- فیلد

class CalcField extends StatelessWidget {
  const CalcField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.lines = 1,
    this.expr = false,
    this.dense = false,
    this.onChanged,
    this.upper = false,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final int lines;

  /// true = کیبورد کامل متنی (برای عبارت)، false = کیبورد عددی
  final bool expr;
  final bool dense;
  final bool upper;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final deco = toolInputDecoration(label).copyWith(
      isDense: true,
      hintText: hint,
      hintStyle: const TextStyle(color: Colors.white30),
      contentPadding: EdgeInsets.symmetric(horizontal: dense ? 6 : 12, vertical: dense ? 10 : 12),
    );
    return Directionality(
      textDirection: TextDirection.ltr,
      child: TextField(
        controller: controller,
        minLines: lines,
        maxLines: lines,
        onChanged: onChanged,
        textCapitalization: upper ? TextCapitalization.characters : TextCapitalization.none,
        keyboardType: lines > 1
            ? TextInputType.multiline
            : (expr || upper)
                ? TextInputType.text
                : const TextInputType.numberWithOptions(decimal: true, signed: true),
        style: TextStyle(color: Colors.white, fontSize: dense ? 14 : 16, fontWeight: FontWeight.w600),
        cursorColor: kToolGold,
        textAlign: dense ? TextAlign.center : TextAlign.left,
        decoration: deco,
      ),
    );
  }
}

// ---------------------------------------------------------------- نتیجه

class ResultRow extends StatelessWidget {
  const ResultRow({super.key, required this.label, required this.value, this.big = false, this.onInsert});

  final String label;
  final String value;
  final bool big;
  final VoidCallback? onInsert;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () {
        Clipboard.setData(ClipboardData(text: value));
        showToolSnack(context, 'کپی شد: $value');
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
        child: Row(
          children: [
            Expanded(
              flex: 4,
              child: Text(label, style: const TextStyle(color: Colors.white70, fontSize: 13.5)),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 6,
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      value,
                      style: TextStyle(
                        color: kToolGold,
                        fontSize: big ? 22 : 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (onInsert != null)
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'درج در ماشین‌حساب',
                onPressed: onInsert,
                icon: const Icon(Icons.input_rounded, color: kTeal, size: 20),
              ),
          ],
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
      child: Text(text, style: const TextStyle(color: kToolGold, fontWeight: FontWeight.w900, fontSize: 14.5)),
    );
  }
}

class ErrorNote extends StatelessWidget {
  const ErrorNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Card3D(
        accent: kRed,
        child: Row(
          children: [
            const Icon(Icons.error_outline_rounded, color: kRed, size: 20),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: const TextStyle(color: kRed, fontSize: 14))),
          ],
        ),
      ),
    );
  }
}

/// دکمه‌ی اصلی طلایی (مثلاً «حل کن»)
class ActionKey extends StatelessWidget {
  const ActionKey({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: Key3D(
        label: label,
        onTap: onTap,
        color: kKeyGold,
        fg: kToolBg,
        size: 18,
        bold: true,
        radius: 16,
      ),
    );
  }
}

/// شمارنده‌ی کوچک با دکمه‌های − و +
class Stepper3D extends StatelessWidget {
  const Stepper3D({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 13)),
        const SizedBox(width: 6),
        SizedBox(
          width: 40,
          height: 40,
          child: Key3D(
            label: '−',
            size: 20,
            depth: 4,
            color: kKeyOp,
            fg: kToolGold,
            onTap: () {
              if (value > min) onChanged(value - 1);
            },
          ),
        ),
        SizedBox(
          width: 26,
          child: Text(
            '$value',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900),
          ),
        ),
        SizedBox(
          width: 40,
          height: 40,
          child: Key3D(
            label: '+',
            size: 20,
            depth: 4,
            color: kKeyOp,
            fg: kToolGold,
            onTap: () {
              if (value < max) onChanged(value + 1);
            },
          ),
        ),
      ],
    );
  }
}
