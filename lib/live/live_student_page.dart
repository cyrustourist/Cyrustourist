import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'live_link.dart';
import 'live_widgets.dart';

/// صفحهٔ دانش‌آموز: اسلاید بزرگ، تصویر کوچک استاد، چت، «بالا بردن دست» و فهرست کاربران آنلاین.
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
  bool _msgOpen = false;
  int _seenCount = 0;
  DateTime? _roomSince;
  bool _rosterOpen = false;
  bool _swap = false; // true: تصویر استاد بزرگ، اسلاید کوچک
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
    if (mounted) setState(() => _rosterOpen = false);
  }

  @override
  void dispose() {
    _chatC.dispose();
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
              builder: (c, _) => _link.state == LiveViewState.connected && _link.cfg.roster
                  ? InkWell(
                      onTap: () => setState(() => _rosterOpen = !_rosterOpen),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Row(children: [const Icon(Icons.people, size: 18), const SizedBox(width: 4), Text('${_link.roster.length}')]),
                      ),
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
              // وقتی استاد پیام می‌دهد، جدول پیام‌ها زیر تصویر باز می‌شود تا همه ببینند
              final since = _roomSince;
              final last = _link.chat.isNotEmpty ? _link.chat.last : null;
              if (last != null && last.teacher && !_msgOpen && _link.cfg.msgPanel && since != null && DateTime.now().difference(since) > const Duration(seconds: 3)) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) setState(() => _msgOpen = true);
                });
              }
            }
            switch (_link.state) {
              case LiveViewState.connecting:
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: 14),
                      const Text('در حال اتصال به کلاس...', style: TextStyle(color: Colors.white70)),
                      const SizedBox(height: 6),
                      Text(_link.step, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white38, fontSize: 12)),
                    ]),
                  ),
                );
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
    _roomSince ??= DateTime.now();
    final slide = _link.currentSlide;
    final hasSlideArea = _link.page >= 0 && _link.total > 0;
    final Widget teacher = _link.teacherVideo
        ? RTCVideoView(_link.remote, objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover)
        : Container(color: Colors.grey.shade900, child: const Center(child: Icon(Icons.person, color: Colors.white38, size: 48)));
    final Widget slideW = slide != null
        ? InteractiveViewer(child: Center(child: Image.memory(slide, fit: BoxFit.contain, gaplessPlayback: true)))
        : const Center(child: Text('در حال دریافت اسلاید...', style: TextStyle(color: Colors.white54)));

    final big = (!hasSlideArea || _swap) ? teacher : slideW;
    final small = (!hasSlideArea) ? null : (_swap ? slideW : teacher);
    final right = _link.cfg.rosterSide == 'right';

    return Column(children: [
      if (_link.guestPrompt == 'invite')
        Container(
          color: Colors.amber.shade800,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(children: [
            const Expanded(child: Text('استاد از شما می‌خواهد تصویر و صدایتان در کلاس نمایش داده شود.', style: TextStyle(color: Colors.white, fontSize: 12))),
            TextButton(onPressed: _link.startMyGuest, child: const Text('قبول', style: TextStyle(color: Colors.white))),
            TextButton(onPressed: _link.declineGuest, child: const Text('رد', style: TextStyle(color: Colors.white70))),
          ]),
        ),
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
          // تصویر هم‌کلاسی که استاد تأیید کرده
          if (_link.guestShown)
            Positioned(
              top: small != null ? 148 : 8,
              left: 8,
              width: 100,
              height: 132,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Stack(children: [
                  Positioned.fill(child: RTCVideoView(_link.guestRenderer, objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover)),
                  Positioned(left: 0, right: 0, bottom: 0, child: Container(color: Colors.black54, padding: const EdgeInsets.all(2), child: Text(_link.guestShownName, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 10)))),
                ]),
              ),
            ),
          // تصویر خودم وقتی روی تصویر کلاس هستم
          if (_link.guestMe && _link.myPreview != null)
            Positioned(
              bottom: 8,
              left: 8,
              width: 90,
              height: 120,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Stack(children: [
                  Positioned.fill(child: RTCVideoView(_link.myPreview!, mirror: true, objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover)),
                  Positioned(top: 0, right: 0, child: InkWell(onTap: _link.stopMyGuest, child: Container(color: Colors.red, child: const Icon(Icons.close, color: Colors.white, size: 18)))),
                ]),
              ),
            ),
          if (_rosterOpen && _link.cfg.roster)
            Positioned(
              top: 8,
              right: right ? 8 : null,
              left: right ? null : 8,
              child: LiveRosterPanel(names: _link.roster, onClose: () => setState(() => _rosterOpen = false)),
            ),
          // پیام‌های زنده گوشهٔ چپ تصویر (مثل لایو اینستاگرام)
          Positioned(
            left: 8,
            bottom: _link.guestMe ? 136 : 8,
            child: LiveChatOverlay(messages: _link.chat, maxLines: _link.cfg.chatLines, fadeSeconds: _link.cfg.chatFadeSec),
          ),
        ]),
      ),
      if (_msgOpen)
        LiveMessagesPanel(
          messages: _link.chat,
          controller: _chatC,
          canChat: _link.canChat,
          statusText: _link.mode == LiveChatMode.closed ? 'چت بسته است' : (_link.canChat ? 'می‌توانید بنویسید' : 'منتظر اجازهٔ استاد'),
          onSend: _send,
          onClose: () => setState(() {
            _msgOpen = false;
            _seenCount = _link.chat.length;
          }),
        ),
      Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(colors: [Color(0xFF111A2B), Colors.black], begin: Alignment.topCenter, end: Alignment.bottomCenter),
          border: Border(top: BorderSide(color: Colors.white12)),
        ),
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
        child: SafeArea(
          top: false,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (_link.denyNote.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(_link.denyNote, style: const TextStyle(color: Colors.orangeAccent, fontSize: 12))),
            Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              LiveActionButton(
                icon: _msgOpen ? Icons.forum_rounded : Icons.forum_outlined,
                label: 'پیام‌ها',
                colors: const [Color(0xFF2A8CFF), Color(0xFF7B5CFF)],
                badge: _msgOpen ? 0 : (_link.chat.length - _seenCount).clamp(0, 99).toInt(),
                active: _msgOpen,
                onTap: () => setState(() {
                  _msgOpen = !_msgOpen;
                  _seenCount = _link.chat.length;
                }),
              ),
              LiveActionButton(
                icon: Icons.pan_tool_rounded,
                label: _link.handUp ? 'پایین آوردن' : 'بالا بردن دست',
                colors: _link.handUp ? const [Color(0xFFFFC107), Color(0xFFFF8F00)] : const [Color(0xFF12A37F), Color(0xFF26C6DA)],
                active: _link.handUp,
                onTap: _link.toggleHand,
              ),
              if (_link.canRequestGuest)
                LiveActionButton(
                  icon: Icons.videocam_rounded,
                  label: 'تصویر من',
                  colors: const [Color(0xFFEF476F), Color(0xFFB5179E)],
                  onTap: _link.requestGuest,
                ),
              if (_link.guestRequested && !_link.guestMe)
                const Text('منتظر تأیید...', style: TextStyle(color: Colors.white54, fontSize: 11)),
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
