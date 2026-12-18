import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'live_link.dart';

/// صفحهٔ دانش‌آموز: اسلاید بزرگ، تصویر کوچک معلم، چت و «بالا بردن دست».
class LiveStudentPage extends StatefulWidget {
  const LiveStudentPage({super.key, required this.classId, required this.title, this.myName = 'من'});

  final int classId;
  final String title;
  final String myName;

  @override
  State<LiveStudentPage> createState() => _LiveStudentPageState();
}

class _LiveStudentPageState extends State<LiveStudentPage> {
  late final LiveViewerLink _link;
  final TextEditingController _chatC = TextEditingController();
  final ScrollController _scroll = ScrollController();
  bool _chatOpen = false;
  bool _swap = false; // true: تصویر معلم بزرگ، اسلاید کوچک
  int _lastChatCount = 0;

  @override
  void initState() {
    super.initState();
    _link = LiveViewerLink(classId: widget.classId, myName: widget.myName);
    unawaited(_start());
  }

  Future<void> _start() async {
    try {
      await Helper.setSpeakerphoneOn(true);
    } catch (_) {}
    await _link.join();
  }

  @override
  void dispose() {
    _chatC.dispose();
    _scroll.dispose();
    unawaited(_link.leave());
    _link.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: ListenableBuilder(
            listenable: _link,
            builder: (c, _) => Text(_link.title.isNotEmpty ? _link.title : widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          actions: [
            ListenableBuilder(
              listenable: _link,
              builder: (c, _) => _link.state == LiveViewState.connected
                  ? Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(children: [const Icon(Icons.people, size: 18), const SizedBox(width: 4), Text('${_link.viewers}')]),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
        body: ListenableBuilder(
          listenable: _link,
          builder: (context, _) {
            if (_link.chat.length != _lastChatCount) {
              _lastChatCount = _link.chat.length;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
              });
            }
            switch (_link.state) {
              case LiveViewState.connecting:
                return const Center(child: Column(mainAxisSize: MainAxisSize.min, children: [CircularProgressIndicator(), SizedBox(height: 14), Text('در حال اتصال به کلاس...', style: TextStyle(color: Colors.white70))]));
              case LiveViewState.full:
              case LiveViewState.ended:
              case LiveViewState.failed:
                return _message();
              case LiveViewState.connected:
                return _room();
            }
          },
        ),
      ),
    );
  }

  Widget _message() {
    final ended = _link.state == LiveViewState.ended;
    final full = _link.state == LiveViewState.full;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(ended ? Icons.check_circle_outline : Icons.wifi_off, color: Colors.white54, size: 56),
          const SizedBox(height: 12),
          Text(_link.message.isNotEmpty ? _link.message : (ended ? 'کلاس تمام شد' : 'اتصال برقرار نشد'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 16)),
          const SizedBox(height: 16),
          if (!ended && !full) FilledButton(onPressed: _link.join, child: const Text('تلاش دوباره')),
          if (full) TextButton(onPressed: _link.join, child: const Text('دوباره امتحان کن')),
          if (ended) FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('بازگشت')),
        ]),
      ),
    );
  }

  Widget _room() {
    final slide = _link.currentSlide;
    final hasSlideArea = _link.page >= 0 && _link.total > 0;
    Widget teacher = _link.teacherVideo
        ? RTCVideoView(_link.remote, objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover)
        : Container(color: Colors.grey.shade900, child: const Center(child: Icon(Icons.person, color: Colors.white38, size: 48)));
    Widget slideW = slide != null
        ? InteractiveViewer(child: Center(child: Image.memory(slide, fit: BoxFit.contain, gaplessPlayback: true)))
        : const Center(child: Text('در حال دریافت اسلاید...', style: TextStyle(color: Colors.white54)));

    final big = (!hasSlideArea || _swap) ? teacher : slideW;
    final small = (!hasSlideArea) ? null : (_swap ? slideW : teacher);

    return Column(children: [
      Expanded(
        child: Stack(children: [
          Positioned.fill(child: big),
          if (small != null)
            Positioned(
              top: 8,
              left: 8,
              width: 100,
              height: 132,
              child: GestureDetector(
                onTap: () => setState(() => _swap = !_swap),
                child: ClipRRect(borderRadius: BorderRadius.circular(10), child: ColoredBox(color: Colors.black, child: small)),
              ),
            ),
          if (_chatOpen)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 230,
              child: Container(
                color: Colors.black.withValues(alpha: 0.72),
                child: ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.all(8),
                  itemCount: _link.chat.length,
                  itemBuilder: (c, i) {
                    final m = _link.chat[i];
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Text.rich(TextSpan(children: [
                        TextSpan(text: '${m.from}: ', style: TextStyle(color: m.teacher ? Colors.tealAccent : Colors.white60, fontWeight: FontWeight.bold)),
                        TextSpan(text: m.text, style: const TextStyle(color: Colors.white)),
                      ])),
                    );
                  },
                ),
              ),
            ),
        ]),
      ),
      Container(
        color: Colors.black,
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 10),
        child: SafeArea(
          top: false,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (_link.denyNote.isNotEmpty) Text(_link.denyNote, style: const TextStyle(color: Colors.orangeAccent, fontSize: 12)),
            Row(children: [
              IconButton(
                tooltip: 'چت',
                onPressed: () => setState(() => _chatOpen = !_chatOpen),
                icon: Icon(_chatOpen ? Icons.chat_bubble : Icons.chat_bubble_outline, color: Colors.white),
              ),
              if (_chatOpen)
                Expanded(
                  child: TextField(
                    controller: _chatC,
                    enabled: _link.canChat,
                    maxLength: 300,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      counterText: '',
                      isDense: true,
                      hintText: _link.canChat ? 'پیام...' : (_link.mode == LiveChatMode.closed ? 'چت بسته است' : 'منتظر اجازهٔ معلم'),
                      hintStyle: const TextStyle(color: Colors.white38),
                      border: const OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _send(),
                  ),
                )
              else
                const Spacer(),
              if (_chatOpen) IconButton(onPressed: _link.canChat ? _send : null, icon: const Icon(Icons.send, color: Colors.white)),
              FilledButton.icon(
                onPressed: _link.toggleHand,
                style: FilledButton.styleFrom(backgroundColor: _link.handUp ? Colors.amber : null, foregroundColor: _link.handUp ? Colors.black : null),
                icon: const Icon(Icons.pan_tool, size: 18),
                label: Text(_link.handUp ? 'پایین آوردن' : 'بالا بردن دست'),
              ),
            ]),
          ]),
        ),
      ),
    ]);
  }

  void _send() {
    _link.sendChat(_chatC.text);
    _chatC.clear();
  }
}
