import 'package:flutter/material.dart';

import '../main.dart' show navigatorKey;
import 'live_student_page.dart';

/// ورود از اعلان «کلاس آنلاین شروع شد».
class LiveEntry {
  LiveEntry._();

  static void openFromPush(Map<String, dynamic> data) {
    final id = int.tryParse('${data['class_id'] ?? ''}') ?? 0;
    if (id <= 0) return;
    final title = '${data['title'] ?? ''}'.isNotEmpty ? '${data['title']}' : '${data['group_name'] ?? 'کلاس آنلاین'}';
    navigatorKey.currentState?.push(MaterialPageRoute<void>(builder: (_) => LiveStudentPage(classId: id, title: title)));
  }
}
