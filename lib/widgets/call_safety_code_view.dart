import 'package:flutter/material.dart';

import '../services/call_safety_code.dart';

class CallSafetyCodeView extends StatelessWidget {
  const CallSafetyCodeView({super.key, required this.code, required this.hint});

  final String code;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 24),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(color: Colors.black38, borderRadius: BorderRadius.circular(16)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            CallSafetyCode.display(code),
            textAlign: TextAlign.center,
            textDirection: TextDirection.ltr,
            style: const TextStyle(fontSize: 22, height: 1.4),
          ),
          const SizedBox(height: 4),
          Text(hint, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 11)),
        ],
      ),
    );
  }
}
