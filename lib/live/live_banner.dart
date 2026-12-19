import 'dart:async';

import 'package:flutter/material.dart';

import 'live_api.dart';
import 'live_entry.dart';
import 'live_teacher_page.dart';

/// نوار بالای چت گروه: وقتی کلاس زنده است «ورود»؛ برای مدیر گروه هم «شروع کلاس».
/// فقط یک بار هنگام باز شدن گروه از سرور می‌پرسد (بدون پایش خودکار).
class LiveGroupBanner extends StatefulWidget {
  const LiveGroupBanner({super.key, required this.groupId, required this.groupName, required this.isStaff});

  final int groupId;
  final String groupName;
  final bool isStaff;

  @override
  State<LiveGroupBanner> createState() => _LiveGroupBannerState();
}

class _LiveGroupBannerState extends State<LiveGroupBanner> {
  LiveClassInfo? _c;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final c = await LiveApi.active(widget.groupId);
    if (!mounted) return;
    setState(() {
      _c = c;
      _loaded = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const SizedBox.shrink();
    final c = _c;
    if (c != null) {
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Container(
          margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(color: Colors.red.shade700, borderRadius: BorderRadius.circular(12)),
          child: Row(children: [
            const Icon(Icons.sensors, color: Colors.white),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                c.isTeacher ? 'کلاس شما در حال برگزاری است' : 'کلاس آنلاین زنده است${c.title.isNotEmpty ? ': ${c.title}' : ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ),
            if (c.isTeacher)
              TextButton(
                onPressed: () async {
                  await LiveApi.stop(c.id);
                  unawaited(_load());
                },
                child: const Text('پایان', style: TextStyle(color: Colors.white)),
              )
            else
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.red.shade700),
                onPressed: () async {
                  await LiveEntry.openClass(c.id, c.title.isNotEmpty ? c.title : widget.groupName);
                  unawaited(_load());
                },
                child: const Text('ورود'),
              ),
          ]),
        ),
      );
    }
    if (widget.isStaff) {
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: TextButton.icon(
              onPressed: () async {
                await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => LiveTeacherPage(groupId: widget.groupId, groupName: widget.groupName)));
                unawaited(_load());
              },
              icon: const Icon(Icons.cast_for_education_rounded, size: 18),
              label: const Text('شروع کلاس آنلاین', style: TextStyle(fontSize: 12)),
            ),
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }
}
