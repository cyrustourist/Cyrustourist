import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../groups/group_ui.dart';
import 'trade_chart.dart';
import 'trade_models.dart';
import 'trade_texts.dart';

const Color _alertColor = Color(0xffff7ad9);

/// یک هشدار قیمت: وقتی قیمت به [price] برسد (از بالا یا پایین، بسته به جای قیمت هنگام ساخت).
class PriceAlert {
  PriceAlert(this.id, this.sym, this.price, this.above);
  final String id, sym;
  final double price;
  final bool above; // true: وقتی قیمت به این عدد یا بالاتر برسد

  Map<String, dynamic> toJson() => <String, dynamic>{'id': id, 'sym': sym, 'price': price, 'above': above};
}

/// ذخیره و بررسی هشدارهای قیمت. بررسی هنگام به‌روزشدن قیمت زنده انجام می‌شود،
/// پس وقتی صفحه‌ی ترید باز است (حتی با قفل‌نشدن گوشی) کار می‌کند.
class TradeAlerts extends ChangeNotifier {
  TradeAlerts._();
  static final TradeAlerts i = TradeAlerts._();

  static const String _k = 'cyrus_trade_alerts_v1';
  final List<PriceAlert> _list = <PriceAlert>[];
  bool _loaded = false;

  List<PriceAlert> get all => List<PriceAlert>.unmodifiable(_list);
  List<PriceAlert> forSym(String sym) => <PriceAlert>[for (final a in _list) if (a.sym == sym) a];
  Set<String> symbolsWithAlerts() => <String>{for (final a in _list) a.sym};

  /// خط‌های صورتی روی نمودار
  List<ChartLine> chartLines(String sym) => <ChartLine>[
        for (final a in _list)
          if (a.sym == sym) ChartLine(a.price, _alertColor, '🔔'),
      ];

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_k);
      if (raw == null) return;
      final j = jsonDecode(raw);
      if (j is! List) return;
      for (final e in j) {
        if (e is Map && e['price'] is num) {
          _list.add(PriceAlert('${e['id']}', '${e['sym']}', (e['price'] as num).toDouble(), e['above'] == true));
        }
      }
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _save() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_k, jsonEncode(<dynamic>[for (final a in _list) a.toJson()]));
    } catch (_) {}
  }

  /// [live] قیمت فعلی است؛ جهت هشدار (بالا یا پایین) از آن تعیین می‌شود.
  bool add(String sym, double price, double live) {
    if (price <= 0 || live <= 0 || _list.length >= 20) return false;
    if ((price - live).abs() / live < 0.0002) return false; // خیلی نزدیک به قیمت فعلی
    final id = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    _list.add(PriceAlert(id, sym, price, price > live));
    _save();
    notifyListeners();
    return true;
  }

  void remove(String id) {
    _list.removeWhere((a) => a.id == id);
    _save();
    notifyListeners();
  }

  /// هشدارهایی که قیمتشان رسیده را برمی‌گرداند و حذف می‌کند.
  List<PriceAlert> check(String sym, double price) {
    final hit = <PriceAlert>[];
    for (final a in _list) {
      if (a.sym != sym) continue;
      if (a.above ? price >= a.price : price <= a.price) hit.add(a);
    }
    if (hit.isEmpty) return hit;
    _list.removeWhere((a) => hit.contains(a));
    _save();
    notifyListeners();
    return hit;
  }

  static final FlutterLocalNotificationsPlugin _np = FlutterLocalNotificationsPlugin();

  /// اعلان گوشی + لرزش. اگر اعلان نشد، خطا نادیده گرفته می‌شود (پیام داخل برنامه هنوز می‌آید).
  static Future<void> announce(PriceAlert a) async {
    HapticFeedback.heavyImpact();
    final name = a.sym == 'TON' ? 'GRAM' : a.sym;
    final title = TT.fa ? '🔔 هشدار قیمت $name' : '🔔 Price alert $name';
    final body = TT.fa ? 'قیمت به ${fmtPrice(a.price)} رسید' : 'Price reached ${fmtPrice(a.price)}';
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'cyrus_trade_alerts',
        'Price alerts',
        channelDescription: 'Trade price alerts',
        importance: Importance.high,
        priority: Priority.high,
        icon: '@drawable/ic_stat_notify',
      ),
    );
    final nid = 7100 + (a.id.hashCode & 0x3ff);
    try {
      await _np.show(nid, title, body, details);
    } catch (_) {
      try {
        await _np.initialize(const InitializationSettings(android: AndroidInitializationSettings('@drawable/ic_stat_notify')));
        await _np.show(nid, title, body, details);
      } catch (_) {}
    }
  }
}

/// برگه‌ی ساخت و مدیریت هشدارها
Future<void> showPriceAlertSheet(BuildContext context, String sym, double? live) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: gPanel,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (ctx) => Directionality(
      textDirection: gDir,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: _AlertSheet(sym: sym, live: live),
      ),
    ),
  );
}

class _AlertSheet extends StatefulWidget {
  const _AlertSheet({required this.sym, required this.live});
  final String sym;
  final double? live;

  @override
  State<_AlertSheet> createState() => _AlertSheetState();
}

class _AlertSheetState extends State<_AlertSheet> {
  late final TextEditingController _c = TextEditingController(text: widget.live == null ? '' : fmtPrice(widget.live!).replaceAll(',', ''));

  @override
  void initState() {
    super.initState();
    TradeAlerts.i.addListener(_r);
  }

  void _r() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    TradeAlerts.i.removeListener(_r);
    _c.dispose();
    super.dispose();
  }

  void _shift(double pct) {
    final l = widget.live;
    if (l == null) return;
    _c.text = fmtPrice(l * (1 + pct / 100)).replaceAll(',', '');
    setState(() {});
  }

  void _add() {
    final l = widget.live;
    final v = double.tryParse(_c.text.replaceAll(',', '').trim());
    if (l == null || v == null || v <= 0) {
      gToast(context, TT.fa ? 'قیمت زنده یا عدد هشدار معتبر نیست.' : 'Live price or alert value is not valid.');
      return;
    }
    if (!TradeAlerts.i.add(widget.sym, v, l)) {
      gToast(context, TT.fa ? 'عدد باید کمی با قیمت فعلی فرق داشته باشد (حداکثر ۲۰ هشدار).' : 'Pick a value a bit away from the current price (max 20 alerts).');
      return;
    }
    gToast(context, TT.fa ? '🔔 هشدار ثبت شد؛ خط صورتی روی نمودار دیده می‌شود.' : '🔔 Alert saved; a pink line is drawn on the chart.');
  }

  @override
  Widget build(BuildContext context) {
    final fa = TT.fa;
    final list = TradeAlerts.i.all;
    final name = widget.sym == 'TON' ? 'GRAM' : widget.sym;
    Widget quick(String t, double pct) => Padding(
          padding: const EdgeInsetsDirectional.only(end: 8),
          child: OutlinedButton(
            onPressed: () => _shift(pct),
            style: OutlinedButton.styleFrom(side: const BorderSide(color: gLine), visualDensity: VisualDensity.compact),
            child: Text(t, style: const TextStyle(color: Colors.white, fontSize: 12)),
          ),
        );
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('🔔 ${fa ? 'هشدار قیمت' : 'Price alert'} · $name', style: const TextStyle(color: gGold, fontWeight: FontWeight.w900, fontSize: 16)),
            const SizedBox(height: 4),
            Text(
              fa ? 'قیمت فعلی: ${widget.live == null ? '—' : fmtPrice(widget.live!)}' : 'Current price: ${widget.live == null ? '—' : fmtPrice(widget.live!)}',
              style: const TextStyle(color: gMuted, fontSize: 12.5),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _c,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                labelText: fa ? 'قیمت هشدار' : 'Alert price',
                labelStyle: const TextStyle(color: gMuted),
                enabledBorder: const OutlineInputBorder(borderSide: BorderSide(color: gLine)),
                focusedBorder: const OutlineInputBorder(borderSide: BorderSide(color: gGold)),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(runSpacing: 6, children: [
              quick('-5%', -5),
              quick('-2%', -2),
              quick('-1%', -1),
              quick('+1%', 1),
              quick('+2%', 2),
              quick('+5%', 5),
            ]),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _add,
                style: FilledButton.styleFrom(backgroundColor: gGold, foregroundColor: Colors.black),
                child: Text(fa ? 'افزودن هشدار' : 'Add alert', style: const TextStyle(fontWeight: FontWeight.w900)),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              fa
                  ? 'هشدار وقتی کار می‌کند که صفحه‌ی ترید باز باشد (برنامه در پس‌زمینه هم باشد، تا وقتی اندروید آن را نبسته). با رسیدن قیمت، اعلان گوشی می‌آید.'
                  : 'Alerts work while the trade page is open (also when the app is in the background, until Android closes it). A phone notification appears when the price is reached.',
              style: const TextStyle(color: gMuted, fontSize: 11.5, height: 1.7),
            ),
            if (list.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(fa ? 'هشدارهای فعال' : 'Active alerts', style: const TextStyle(color: gGold, fontWeight: FontWeight.w800)),
              for (final a in list)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(a.above ? Icons.trending_up_rounded : Icons.trending_down_rounded, color: a.above ? gTeal : const Color(0xffff5b6e)),
                  title: Text('${a.sym == 'TON' ? 'GRAM' : a.sym} · ${fmtPrice(a.price)}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                  subtitle: Text(
                    a.above ? (fa ? 'وقتی قیمت به این عدد یا بالاتر برسد' : 'When price reaches this or higher') : (fa ? 'وقتی قیمت به این عدد یا پایین‌تر برسد' : 'When price reaches this or lower'),
                    style: const TextStyle(color: gMuted, fontSize: 11.5),
                  ),
                  trailing: IconButton(icon: const Icon(Icons.delete_outline_rounded, color: gMuted), onPressed: () => TradeAlerts.i.remove(a.id)),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
