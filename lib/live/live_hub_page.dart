import 'dart:async';

import 'package:flutter/material.dart';

import '../services/group_service.dart';
import 'live_api.dart';
import 'live_student_page.dart';
import 'live_teacher_page.dart';

/// فهرست کلاس‌های آنلاین: کلاس‌های زندهٔ گروه‌های من + شروع کلاس در گروه‌هایی که مدیرشان هستم.
/// هیچ پایش خودکاری ندارد؛ فقط هنگام باز شدن صفحه یا کشیدن برای تازه‌سازی یک بار از سرور می‌خواند.
class LiveHubPage extends StatefulWidget {
  const LiveHubPage({super.key});

  @override
  State<LiveHubPage> createState() => _LiveHubPageState();
}

class _LiveHubPageState extends State<LiveHubPage> {
  bool _loading = true;
  List<LiveClassInfo> _live = const [];
  List<GroupInfo> _teach = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final r = await Future.wait<Object?>([LiveApi.mine(), GroupService.mine()]);
    if (!mounted) return;
    final live = r[0] as List<LiveClassInfo>;
    final m = r[1] as GroupMine;
    setState(() {
      _live = live;
      _teach = m.ok ? m.chats.where((g) => g.isStaff && g.isMember && !g.isDm).toList() : const [];
      _loading = false;
    });
  }

  Future<void> _join(LiveClassInfo c) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => LiveStudentPage(classId: c.id, title: c.title.isNotEmpty ? c.title : c.groupName)));
    if (mounted) unawaited(_load());
  }

  Future<void> _teachIn(GroupInfo g) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => LiveTeacherPage(groupId: g.id, groupName: g.name)));
    if (mounted) unawaited(_load());
  }

  Future<void> _forceStop(LiveClassInfo c) async {
    await LiveApi.stop(c.id);
    if (mounted) unawaited(_load());
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('کلاس آنلاین')),
        body: RefreshIndicator(
          onRefresh: _load,
          child: _loading
              ? ListView(children: const [SizedBox(height: 200), Center(child: CircularProgressIndicator())])
              : ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    const Text('کلاس‌های زنده', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    const SizedBox(height: 6),
                    if (_live.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 14), child: Text('الان کلاس زنده‌ای در گروه‌های شما نیست.', style: TextStyle(color: Colors.black54))),
                    for (final c in _live)
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.sensors, color: Colors.red),
                          title: Text(c.title.isNotEmpty ? c.title : c.groupName),
                          subtitle: Text('${c.groupName}${c.teacherName.isNotEmpty ? ' — ${c.teacherName}' : ''}'),
                          trailing: c.isTeacher
                              ? TextButton(onPressed: () => _forceStop(c), child: const Text('پایان'))
                              : FilledButton(onPressed: () => _join(c), child: const Text('ورود')),
                        ),
                      ),
                    const SizedBox(height: 18),
                    const Text('شروع کلاس در گروه من', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    const SizedBox(height: 2),
                    const Text('فقط گروه‌هایی که مدیر یا سازندهٔ آن هستید. اعضای گروه اعلان می‌گیرند.', style: TextStyle(fontSize: 12, color: Colors.black54)),
                    const SizedBox(height: 6),
                    if (_teach.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 14), child: Text('گروهی که مدیرش باشید پیدا نشد. اول یک گروه (مثلاً «کلاس ریاضی») بسازید و دانش‌آموزان را با لینک دعوت اضافه کنید.', style: TextStyle(color: Colors.black54))),
                    for (final g in _teach)
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.cast_for_education),
                          title: Text(g.name),
                          subtitle: Text('${g.memberCount} عضو'),
                          trailing: FilledButton(onPressed: () => _teachIn(g), child: const Text('شروع کلاس')),
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}
