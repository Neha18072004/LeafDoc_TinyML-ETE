// "Ask LeafDoc" chat: Google Gemini when online (key set in Settings),
// built-in offline answers otherwise. It knows the farmer's crops, language
// and latest scan (see assistant.dart → buildSystemPrompt).

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../assistant.dart';
import '../models.dart';
import '../theme.dart';
import 'home_shell.dart';
import 'settings_screen.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, this.standalone = false, this.initialQuestion});

  /// true when opened from a result page (own back button), false as a tab.
  final bool standalone;

  /// Sent automatically when the screen opens (e.g. "What should I do now?").
  final String? initialQuestion;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    if (widget.initialQuestion != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _send(widget.initialQuestion!));
    }
  }

  Future<void> _send(String text) async {
    _input.clear();
    final s = AppScope.of(context);
    final future = s.ask(text);
    _scrollToEnd();
    await future;
    _scrollToEnd();
  }

  void _scrollToEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_scroll.hasClients) {
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  });

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final hasKey = s.geminiKey != null;

    return Scaffold(
      appBar: widget.standalone
          ? AppBar(title: Text('Ask LeafDoc', style: serif.copyWith(fontSize: 24)))
          : AppBar(
              title: Text('Ask LeafDoc', style: serif.copyWith(fontSize: 26)),
              actions: [
                if (s.chat.isNotEmpty)
                  IconButton(tooltip: 'New chat', onPressed: s.clearChat, icon: const Icon(Icons.refresh)),
                const ProfileButton(),
              ],
            ),
      body: Column(
        children: [
          if (!hasKey)
            MaterialBanner(
              backgroundColor: LeafColors.accentLight,
              content: const Text(
                'Offline mode: basic answers only. Add a free Gemini API key for full AI answers.',
                style: TextStyle(fontSize: 13),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
                  child: const Text('Add key'),
                ),
              ],
            ),
          Expanded(
            child: s.chat.isEmpty
                ? _emptyState(s)
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                    itemCount: s.chat.length + (s.chatBusy ? 1 : 0),
                    itemBuilder: (_, i) => i < s.chat.length ? _Bubble(s.chat[i]) : const _Typing(),
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 4,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(hintText: 'Ask about your plants…'),
                      onSubmitted: s.chatBusy ? null : _send,
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: s.chatBusy ? null : () => _send(_input.text),
                    icon: const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyState(AppState s) => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      const SizedBox(height: 12),
      Icon(Icons.chat_bubble_outline, size: 56, color: LeafColors.accent),
      const SizedBox(height: 12),
      const Center(child: Heading('How can I help?', size: 24)),
      const SizedBox(height: 6),
      Text(
        'Ask about plant diseases, treatment, watering or your last scan.'
        '${s.profile?.language != null && s.profile!.language != 'English' ? ' Replies in ${s.profile!.language}.' : ''}',
        textAlign: TextAlign.center,
        style: TextStyle(color: LeafColors.textSecondary),
      ),
      const SizedBox(height: 20),
      for (final q in suggestedQuestions(s.lastScan))
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: LeafCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            onTap: () => _send(q),
            child: Row(
              children: [
                Icon(Icons.lightbulb_outline, size: 18, color: LeafColors.accent),
                const SizedBox(width: 10),
                Expanded(child: Text(q)),
              ],
            ),
          ),
        ),
      const SizedBox(height: 8),
      Text(
        'AI answers can be wrong. For serious problems, contact your local agriculture officer or KVK.',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 12, color: LeafColors.textMuted),
      ),
    ],
  );
}

class _Bubble extends StatelessWidget {
  const _Bubble(this.m);
  final ChatMessage m;

  @override
  Widget build(BuildContext context) {
    final mine = m.fromUser;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.82),
        decoration: BoxDecoration(
          color: mine ? LeafColors.accent : LeafColors.surface,
          borderRadius: BorderRadius.circular(16).copyWith(
            bottomRight: mine ? const Radius.circular(4) : null,
            bottomLeft: mine ? null : const Radius.circular(4),
          ),
          border: mine ? null : Border.all(color: LeafColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText.rich(simpleMarkdown(m.text, mine ? LeafColors.onAccent : LeafColors.textPrimary)),
            if (m.offline) ...[
              const SizedBox(height: 6),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.cloud_off, size: 12, color: LeafColors.textMuted),
                  SizedBox(width: 4),
                  Text('offline answer', style: TextStyle(fontSize: 11, color: LeafColors.textMuted)),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Typing extends StatelessWidget {
  const _Typing();
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Padding(
      padding: EdgeInsets.all(8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
          SizedBox(width: 10),
          Text('Thinking…', style: TextStyle(color: LeafColors.textMuted)),
        ],
      ),
    ),
  );
}

/// Tiny Markdown renderer for chat replies: **bold**, "* " / "- " bullets
/// and "#" headings. Enough for Gemini's usual formatting, no extra package.
TextSpan simpleMarkdown(String text, Color color) {
  final spans = <TextSpan>[];
  final lines = text.split('\n');
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i];
    var heading = false;
    final h = RegExp(r'^\s*#{1,6}\s+').firstMatch(line);
    if (h != null) {
      line = line.substring(h.end);
      heading = true;
    }
    line = line.replaceFirstMapped(RegExp(r'^(\s*)[*-]\s+'), (m) => '${m[1]}• ');
    final parts = line.split('**');
    for (var k = 0; k < parts.length; k++) {
      if (parts[k].isEmpty) continue;
      spans.add(
        TextSpan(
          text: parts[k],
          style: TextStyle(fontWeight: (k.isOdd || heading) ? FontWeight.w700 : null),
        ),
      );
    }
    if (i < lines.length - 1) spans.add(const TextSpan(text: '\n'));
  }
  return TextSpan(
    style: TextStyle(color: color, fontSize: 15, height: 1.35),
    children: spans,
  );
}
