import 'package:flutter/material.dart';

import '../groups/group_ui.dart';
import 'trade_api.dart';

/// تاریخچه‌ی ارسال و دریافت سکه (مثل تاریخچه‌ی ولت‌های واقعی؛ دسته‌بندی بر اساس روز).
class CyrHistoryPage extends StatefulWidget {
  const CyrHistoryPage({super.key});
  @override
  State<CyrHistoryPage> createState() => _CyrHistoryPageState();
}

class _CyrHistoryPageState extends State<CyrHistoryPage> {
  List<Map<String, dynamic>> items = <Map<String, dynamic>>[];
  bool loading = true;
  bool failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await TradeApi.get('/api/wallet/history');
    if (!mounted) return;
    setState(() {
      loading = false;
      failed = !r.ok;
      if (r.ok) {
        items = ((r.data!['items'] as List?) ?? const <dynamic>[]).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      }
    });
  }

  String _two(int n) => n.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    String lastDay = '';
    for (final it in items) {
      final ts = DateTime.fromMillisecondsSinceEpoch(((it['created_at'] as num?) ?? 0).toInt());
      final day = '${ts.year}-${_two(ts.month)}-${_two(ts.day)}';
      if (day != lastDay) {
        lastDay = day;
        children.add(Padding(padding: const EdgeInsets.fromLTRB(4, 16, 4, 6), child: Text(day, textDirection: TextDirection.ltr, style: const TextStyle(color: gMuted, fontWeight: FontWeight.w800))));
      }
      final out = it['dir'] == 'out';
      final amount = ((it['amount'] as num?) ?? 0).toInt();
      final fee = ((it['fee'] as num?) ?? 0).toInt();
      children.add(Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: gPanel, borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          Container(
            width: 42,
            height: 42,
            decoration: const BoxDecoration(color: Color(0xff12303f), shape: BoxShape.circle),
            child: Icon(out ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded, color: out ? Colors.white : gTeal),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(out ? 'ارسال' : 'دریافت', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
              Text('${out ? 'به' : 'از'} ${it['peer_code'] ?? ''}', textDirection: TextDirection.ltr, style: const TextStyle(color: gMuted, fontSize: 12.5)),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${out ? '-' : '+'}$amount CYR', textDirection: TextDirection.ltr, style: TextStyle(color: out ? Colors.white : gTeal, fontWeight: FontWeight.w900)),
            Text(out && fee > 0 ? 'کارمزد $fee · ${_two(ts.hour)}:${_two(ts.minute)}' : '${_two(ts.hour)}:${_two(ts.minute)}', style: const TextStyle(color: gMuted, fontSize: 12)),
          ]),
        ]),
      ));
    }
    return Directionality(
      textDirection: gDir,
      child: Scaffold(
        backgroundColor: gBg,
        appBar: AppBar(backgroundColor: gBg, elevation: 0, centerTitle: true, iconTheme: const IconThemeData(color: gGold), title: const Text('تاریخچه', style: TextStyle(color: gGold, fontWeight: FontWeight.w900))),
        body: loading
            ? const Center(child: CircularProgressIndicator(color: gGold))
            : RefreshIndicator(
                color: gGold,
                onRefresh: _load,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 30),
                  children: items.isEmpty
                      ? [Padding(padding: const EdgeInsets.only(top: 80), child: Center(child: Text(failed ? 'اتصال برقرار نشد؛ پایین بکش و دوباره امتحان کن.' : 'هنوز ارسال یا دریافتی نداری.', style: const TextStyle(color: gMuted))))]
                      : children,
                ),
              ),
      ),
    );
  }
}
