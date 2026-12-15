import 'dart:async';

import 'package:flutter/material.dart';

import '../groups/group_ui.dart';
import 'trade_draft.dart';
import 'trade_texts.dart';

const List<int> kHoldOptions = <int>[0, 1, 5, 15, 30];

String holdLabel(int m) => m == 0 ? TT.t('hold_none') : TT.t('hold_$m');

/// انتخاب مدت معامله: کلید «⏱ مدت معامله» مثل آسانسور رو به پایین باز می‌شود.
/// ۰ = بدون زمان (بستن دستی)؛ ۱، ۵، ۱۵، ۳۰ دقیقه = بستن خودکار؛ حد ضرر در تمام مدت فعال است.
class TradeHoldPicker extends StatefulWidget {
  const TradeHoldPicker({super.key, required this.draft});
  final TradeDraft draft;

  @override
  State<TradeHoldPicker> createState() => _TradeHoldPickerState();
}

class _TradeHoldPickerState extends State<TradeHoldPicker> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.draft,
      builder: (context, _) {
        final cur = widget.draft.holdMin;
        return Container(
          margin: const EdgeInsets.only(top: 12),
          decoration: BoxDecoration(color: gBg, borderRadius: BorderRadius.circular(14), border: Border.all(color: cur > 0 ? gGold : gLine)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => setState(() => _open = !_open),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  child: Row(children: [
                    const Text('⏱', style: TextStyle(fontSize: 16)),
                    const SizedBox(width: 8),
                    Text(TT.t('hold'), style: const TextStyle(color: gMuted, fontSize: 12.5)),
                    const SizedBox(width: 8),
                    Expanded(child: Text(holdLabel(cur), style: TextStyle(color: cur > 0 ? gGold : Colors.white, fontWeight: FontWeight.w900, fontSize: 13))),
                    AnimatedRotation(turns: _open ? 0.5 : 0, duration: const Duration(milliseconds: 220), child: const Icon(Icons.keyboard_arrow_down_rounded, color: gGold)),
                  ]),
                ),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: _open
                    ? Column(
                        children: [
                          const Divider(height: 1, color: gLine),
                          for (final m in kHoldOptions)
                            InkWell(
                              onTap: () {
                                widget.draft.setHold(m);
                                setState(() => _open = false);
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                                child: Row(children: [
                                  Icon(cur == m ? Icons.radio_button_checked : Icons.radio_button_unchecked, size: 18, color: cur == m ? gGold : gMuted),
                                  const SizedBox(width: 10),
                                  Text(holdLabel(m), style: TextStyle(color: cur == m ? gGold : Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
                                ]),
                              ),
                            ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(14, 2, 14, 10),
                            child: Text(TT.t('hold_note'), style: const TextStyle(color: gMuted, fontSize: 11, height: 1.6)),
                          ),
                        ],
                      )
                    : const SizedBox(width: double.infinity),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// شمارش معکوس بستن خودکار؛ فقط خودِ این متن هر ثانیه دوباره ساخته می‌شود.
class HoldCountdown extends StatefulWidget {
  const HoldCountdown({super.key, required this.endMs, this.style});
  final int endMs;
  final TextStyle? style;

  @override
  State<HoldCountdown> createState() => _HoldCountdownState();
}

class _HoldCountdownState extends State<HoldCountdown> {
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final left = ((widget.endMs - DateTime.now().millisecondsSinceEpoch) / 1000).ceil().clamp(0, 359999).toInt();
    final m = left ~/ 60, s = left % 60;
    return Text('${m < 10 ? '0$m' : '$m'}:${s < 10 ? '0$s' : '$s'}', style: widget.style ?? const TextStyle(color: gGold, fontWeight: FontWeight.w900));
  }
}
