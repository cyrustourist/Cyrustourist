import 'package:flutter/material.dart';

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
