import 'dart:async';

import 'package:flutter/material.dart';

import 'live_link.dart' show LiveChatMsg;

/// فهرست کاربران آنلاین کلاس (تعداد و نام) — کنار صفحه، سمت چپ یا راست طبق تنظیم پنل.
/// فقط متن است؛ عکس نمایش داده نمی‌شود تا هیچ بار اضافه‌ای روی اینترنت کلاس نیاید.
class LiveRosterPanel extends StatelessWidget {
  const LiveRosterPanel({super.key, required this.names, required this.onClose, this.extra});

  final List<String> names;
  final VoidCallback onClose;
  final Widget Function(int index)? extra;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 170,
      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.82), borderRadius: BorderRadius.circular(12)),
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Icon(Icons.people, color: Colors.white70, size: 16),
          const SizedBox(width: 6),
          Expanded(child: Text('آنلاین (${names.length})', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold))),
          InkWell(onTap: onClose, child: const Icon(Icons.close, color: Colors.white54, size: 16)),
        ]),
        const Divider(color: Colors.white24, height: 10),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 260),
          child: names.isEmpty
              ? const Padding(padding: EdgeInsets.all(6), child: Text('هنوز کسی وصل نشده', style: TextStyle(color: Colors.white54, fontSize: 11)))
              : ListView.builder(
                  shrinkWrap: true,
                  itemCount: names.length,
                  itemBuilder: (c, i) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(children: [
                      const Icon(Icons.circle, color: Colors.greenAccent, size: 7),
                      const SizedBox(width: 6),
                      Expanded(child: Text(names[i], maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 12))),
                    ]),
                  ),
                ),
        ),
      ]),
    );
  }
}

String _hhmm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

Color _nameColor(String name) {
  const cs = [Color(0xFFFFB74D), Color(0xFF81D4FA), Color(0xFFCE93D8), Color(0xFFA5D6A7), Color(0xFFF48FB1), Color(0xFFFFF176)];
  var h = 0;
  for (final c in name.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return cs[h % cs.length];
}

/// پیام‌های زنده گوشهٔ چپ تصویر، مثل لایو اینستاگرام: پیام تازه پایین، قدیمی‌ها بالاتر و کم‌کم محو و پاک می‌شوند.
class LiveChatOverlay extends StatefulWidget {
  const LiveChatOverlay({super.key, required this.messages, this.maxLines = 6, this.fadeSeconds = 12});

  final List<LiveChatMsg> messages;
  final int maxLines;
  final int fadeSeconds;

  @override
  State<LiveChatOverlay> createState() => _LiveChatOverlayState();
}

class _LiveChatOverlayState extends State<LiveChatOverlay> {
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 700), (_) {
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
    final now = DateTime.now();
    final life = widget.fadeSeconds * 1000;
    final live = <LiveChatMsg>[];
    for (final m in widget.messages.reversed) {
      if (now.difference(m.at).inMilliseconds < life) live.add(m);
      if (live.length >= widget.maxLines) break;
    }
    if (live.isEmpty) return const SizedBox.shrink();
    final list = live.reversed.toList();
    final maxW = MediaQuery.of(context).size.width * 0.72;
    return IgnorePointer(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxW),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < list.length; i++) _bubble(list[i], i, list.length, now, life),
          ],
        ),
      ),
    );
  }

  Widget _bubble(LiveChatMsg m, int i, int n, DateTime now, int life) {
    final a = now.difference(m.at).inMilliseconds / life;
    final double timeFade = a < 0.7 ? 1.0 : (1 - (a - 0.7) / 0.3).clamp(0.0, 1.0).toDouble();
    final posFade = 0.72 + 0.28 * ((i + 1) / n);
    final color = m.teacher ? const Color(0xFF4DD0E1) : _nameColor(m.from);
    // پیام تازه از پایین وارد می‌شود و قبلی‌ها نرم به بالا می‌روند
    return TweenAnimationBuilder<double>(
      key: ObjectKey(m),
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutCubic,
      builder: (context, v, child) => ClipRect(
        child: Align(
          alignment: Alignment.bottomLeft,
          heightFactor: v,
          child: Opacity(opacity: v, child: Transform.translate(offset: Offset(0, (1 - v) * 22), child: child)),
        ),
      ),
      child: _bubbleBody(m, color, timeFade, posFade),
    );
  }

  Widget _bubbleBody(LiveChatMsg m, Color color, double timeFade, double posFade) {
    return Align(
      alignment: Alignment.centerLeft,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 600),
        opacity: (timeFade * posFade).clamp(0.0, 1.0).toDouble(),
        child: Container(
          margin: const EdgeInsets.only(top: 5),
          padding: const EdgeInsets.fromLTRB(10, 5, 6, 5),
          decoration: BoxDecoration(
            color: const Color(0xFF0B1620).withValues(alpha: 0.82),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: m.teacher ? const Color(0xFF4DD0E1).withValues(alpha: 0.85) : Colors.white24, width: 1),
            boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 6)],
          ),
          child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            CircleAvatar(
              radius: 11,
              backgroundColor: color.withValues(alpha: 0.9),
              child: Text(m.from.isEmpty ? '?' : String.fromCharCode(m.from.runes.first), style: const TextStyle(color: Colors.black87, fontSize: 11, fontWeight: FontWeight.bold)),
            ),
            const SizedBox(width: 7),
            Flexible(
              child: Text.rich(TextSpan(children: [
                TextSpan(text: '${m.from}  ', style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 13, shadows: const [Shadow(color: Colors.black, blurRadius: 3)])),
                TextSpan(text: m.text, style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.35, shadows: [Shadow(color: Colors.black, blurRadius: 3)])),
              ])),
            ),
          ]),
        ),
      ),
    );
  }
}

/// دکمهٔ گرد و گرادیانی کلاس آنلاین (آیکن + برچسب + نشان تعداد).
class LiveActionButton extends StatelessWidget {
  const LiveActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.colors = const [Color(0xFF3A7BD5), Color(0xFF6A5AE0)],
    this.badge = 0,
    this.active = false,
    this.size = 50,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final List<Color> colors;
  final int badge;
  final bool active;
  final double size;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final cs = enabled ? colors : const [Color(0xFF555B63), Color(0xFF3E434A)];
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Stack(clipBehavior: Clip.none, children: [
            Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(colors: cs, begin: Alignment.topLeft, end: Alignment.bottomRight),
                border: active ? Border.all(color: Colors.white, width: 2) : null,
                boxShadow: enabled ? [BoxShadow(color: cs.last.withValues(alpha: 0.55), blurRadius: 12, offset: const Offset(0, 4))] : null,
              ),
              child: Icon(icon, color: Colors.white, size: size * 0.48),
            ),
            if (badge > 0)
              Positioned(
                top: -3,
                right: -3,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(color: Colors.redAccent, borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.black, width: 1.5)),
                  child: Text(badge > 99 ? '99+' : '$badge', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                ),
              ),
          ]),
          const SizedBox(height: 4),
          Text(label, style: TextStyle(color: enabled ? Colors.white : Colors.white38, fontSize: 10.5)),
        ]),
      ),
    );
  }
}

/// جدول پیام‌ها زیر تصویر: همه می‌بینند؛ نوشتن فقط بعد از اجازهٔ استاد (یا وقتی چت باز است).
class LiveMessagesPanel extends StatefulWidget {
  const LiveMessagesPanel({
    super.key,
    required this.messages,
    required this.controller,
    required this.canChat,
    required this.statusText,
    required this.onSend,
    required this.onClose,
    this.height = 240,
  });

  final List<LiveChatMsg> messages;
  final TextEditingController controller;
  final bool canChat;
  final String statusText;
  final VoidCallback onSend;
  final VoidCallback onClose;
  final double height;

  @override
  State<LiveMessagesPanel> createState() => _LiveMessagesPanelState();
}

class _LiveMessagesPanelState extends State<LiveMessagesPanel> {
  final ScrollController _sc = ScrollController();
  int _count = -1;

  @override
  void dispose() {
    _sc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.messages.length != _count) {
      _count = widget.messages.length;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_sc.hasClients) _sc.animateTo(_sc.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      });
    }
    const hdr = TextStyle(color: Colors.white60, fontSize: 11, fontWeight: FontWeight.bold);
    return Container(
      height: widget.height,
      decoration: const BoxDecoration(
        gradient: LinearGradient(colors: [Color(0xFF14233A), Color(0xFF0A111C)], begin: Alignment.topCenter, end: Alignment.bottomCenter),
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 4),
          child: Row(children: [
            const Icon(Icons.forum_rounded, color: Colors.white70, size: 18),
            const SizedBox(width: 6),
            const Text('پیام‌ها', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: (widget.canChat ? Colors.greenAccent : Colors.amber).withValues(alpha: 0.18), borderRadius: BorderRadius.circular(10)),
              child: Text(widget.statusText, style: TextStyle(color: widget.canChat ? Colors.greenAccent : Colors.amberAccent, fontSize: 11)),
            ),
            const Spacer(),
            InkWell(onTap: widget.onClose, child: const Padding(padding: EdgeInsets.all(4), child: Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white70))),
          ]),
        ),
        Container(
          color: Colors.white.withValues(alpha: 0.06),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: const Row(children: [
            SizedBox(width: 78, child: Text('فرستنده', style: hdr)),
            Expanded(child: Text('پیام', style: hdr)),
            Text('ساعت', style: hdr),
          ]),
        ),
        Expanded(
          child: widget.messages.isEmpty
              ? const Center(child: Text('هنوز پیامی نیست', style: TextStyle(color: Colors.white38, fontSize: 12)))
              : ListView.builder(
                  controller: _sc,
                  itemCount: widget.messages.length,
                  itemBuilder: (c, i) {
                    final m = widget.messages[i];
                    return Container(
                      color: i.isEven ? Colors.transparent : Colors.white.withValues(alpha: 0.035),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        SizedBox(
                          width: 78,
                          child: Text(m.from, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: m.teacher ? const Color(0xFF4DD0E1) : _nameColor(m.from), fontSize: 12, fontWeight: FontWeight.bold)),
                        ),
                        Expanded(child: Text(m.text, style: const TextStyle(color: Colors.white, fontSize: 13))),
                        Text(_hhmm(m.at), style: const TextStyle(color: Colors.white38, fontSize: 10)),
                      ]),
                    );
                  },
                ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(10, 6, 10, 8 + MediaQuery.of(context).viewInsets.bottom),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: widget.controller,
                enabled: widget.canChat,
                maxLength: 300,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  counterText: '',
                  isDense: true,
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: 0.08),
                  hintText: widget.canChat ? 'پیام شما...' : widget.statusText,
                  hintStyle: const TextStyle(color: Colors.white38),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                ),
                onSubmitted: (_) => widget.onSend(),
              ),
            ),
            const SizedBox(width: 8),
            InkWell(
              onTap: widget.canChat ? widget.onSend : null,
              borderRadius: BorderRadius.circular(22),
              child: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(colors: widget.canChat ? const [Color(0xFF12A37F), Color(0xFF2A8CFF)] : const [Color(0xFF555B63), Color(0xFF3E434A)]),
                ),
                child: const Icon(Icons.send_rounded, color: Colors.white, size: 20),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}
