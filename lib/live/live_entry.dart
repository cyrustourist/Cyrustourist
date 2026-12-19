import 'dart:async';

import 'package:flutter/material.dart';

import '../main.dart' show navigatorKey;
import 'live_student_page.dart';

/// ورود به کلاس: از اعلان «کلاس شروع شد»، از آیکن «زنده» گروه‌ها و از نوار بالای چت گروه.
class LiveEntry {
  LiveEntry._();

  static bool _opening = false;

  static void openFromPush(Map<String, dynamic> data) {
    final id = int.tryParse('${data['class_id'] ?? ''}') ?? 0;
    if (id <= 0) return;
    final title = '${data['title'] ?? ''}'.isNotEmpty ? '${data['title']}' : '${data['group_name'] ?? 'کلاس آنلاین'}';
    unawaited(openClass(id, title));
  }

  static Future<void> openClass(int id, String title) async {
    if (_opening) return;
    _opening = true;
    try {
      // وقتی برنامه از حالت بسته با اعلان باز می‌شود، ناوبری چند ثانیه دیرتر آماده می‌شود
      for (var i = 0; i < 50 && navigatorKey.currentState == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      final nav = navigatorKey.currentState;
      if (nav == null) return;
      await nav.push(MaterialPageRoute<void>(builder: (_) => LiveStudentPage(classId: id, title: title)));
    } finally {
      _opening = false;
    }
  }
}
