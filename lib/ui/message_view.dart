import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../engine.dart';
import '../models.dart';
import '../parser.dart';
import '../theme.dart';
import 'project_card.dart';
import 'scope.dart';
import 'techniques.dart';
import 'widgets.dart';

class _CodeBuilder extends MarkdownElementBuilder {
  @override
  Widget? visitElementAfterWithContext(BuildContext context, md.Element element, TextStyle? preferredStyle, TextStyle? parentStyle) {
    final text = element.textContent;
    if (!text.contains('\n')) return null; // inline code keeps the default look
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(color: Tk.code, borderRadius: BorderRadius.circular(Tk.r), border: Border.all(color: Tk.border)),
      child: Stack(children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(12, 12, 44, 12),
          child: Text(text.trimRight(), style: ts(12.5, mono: true, h: 1.45)),
        ),
        Positioned(
          right: 0,
          top: 0,
          child: MIconBtn(Icons.copy_rounded, size: 34, onTap: () {
            Clipboard.setData(ClipboardData(text: text.trimRight()));
            toast(context, 'Copied');
          }),
        ),
      ]),
    );
  }
}

MarkdownStyleSheet _sheet() => MarkdownStyleSheet(
      p: ts(15, h: 1.5),
      h1: ts(21, w: 650),
      h2: ts(18, w: 650),
      h3: ts(16, w: 600),
      strong: ts(15, w: 650),
      em: ts(15).copyWith(fontStyle: FontStyle.italic),
      listBullet: ts(15, color: Tk.accentInk),
      a: ts(15, color: Tk.accentInk).copyWith(decoration: TextDecoration.underline),
      code: ts(13, mono: true, color: Tk.accentInk).copyWith(backgroundColor: Tk.raised),
      codeblockPadding: EdgeInsets.zero,
      codeblockDecoration: const BoxDecoration(),
      blockquoteDecoration: const BoxDecoration(border: Border(left: BorderSide(color: Tk.accent, width: 3))),
      blockquote: ts(15, color: Tk.dim),
      tableBorder: TableBorder.all(color: Tk.border),
      tableHead: ts(14, w: 600),
      tableBody: ts(14),
      horizontalRuleDecoration: const BoxDecoration(border: Border(top: BorderSide(color: Tk.border))),
    );

class MessageView extends StatelessWidget {
  final Msg msg;
  final bool last;
  final bool running;
  final String? status;
  const MessageView({super.key, required this.msg, required this.last, required this.running, this.status});

  @override
  Widget build(BuildContext context) {
    if (msg.role == 'user') return _user(context);
    return _assistant(context);
  }

  Widget _user(BuildContext context) {
    final fix = msg.text.startsWith(JobEngine.fixMarker);
    return Align(
      alignment: Alignment.centerRight,
      child: GestureDetector(
        onLongPress: () => _userMenu(context),
        child: Container(
        margin: const EdgeInsets.only(left: 48, top: 14),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: fix ? Tk.raised : Tk.accent.withValues(alpha: 0.18),
          borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(Tk.rXl), topRight: Radius.circular(Tk.rXl), bottomLeft: Radius.circular(Tk.rXl), bottomRight: Radius.circular(4)),
          border: Border.all(color: fix ? Tk.border : Tk.accent.withValues(alpha: 0.35)),
        ),
        child: fix
            ? Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.build_circle_outlined, size: 16, color: Tk.warn),
                const SizedBox(width: 8),
                Text('Build log sent - Aura is fixing it', style: ts(13.5, color: Tk.dim)),
              ])
            : Text(msg.text, style: ts(15, h: 1.45)),
      ),
      ),
    ).animate().fadeIn(duration: 220.ms).slideY(begin: 0.06, curve: Curves.easeOutCubic);
  }

  void _userMenu(BuildContext context) {
    final app = AppScope.read(context);
    if (app.isRunning(app.current?.id)) return;
    HapticFeedback.mediumImpact();
    showModalBottomSheet(
      context: context,
      backgroundColor: Tk.card,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Tk.rXl))),
      builder: (sheet) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          _opt(sheet, Icons.undo_rounded, 'Rewind here', 'Restore the code and the chat to just before this message', () {
            app.rewindTo(msg.id);
          }),
          _opt(sheet, Icons.edit_outlined, 'Edit and resend', 'Rewind, then edit this message', () {
            final t = app.rewindTo(msg.id);
            if (t != null) app.draft.value = t;
          }),
          _opt(sheet, Icons.copy_rounded, 'Copy', null, () {
            Clipboard.setData(ClipboardData(text: msg.text));
          }),
        ]),
      ),
    );
  }

  Widget _opt(BuildContext sheet, IconData i, String t, String? sub, VoidCallback f) => Pressable(
        onTap: () {
          Navigator.pop(sheet);
          f();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(children: [
            Icon(i, size: 20, color: Tk.dim),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t, style: ts(15, w: 500)),
              if (sub != null) Text(sub, style: ts(12.5, color: Tk.faint)),
            ])),
          ]),
        ),
      );

  Widget _assistant(BuildContext context) {
    final app = AppScope.of(context);
    final ex = extractExtras(msg.text);
    final parsed = parseMessage(ex.text);
    final waiting = msg.text.isEmpty && running;
    final withProject = app.current?.messages.where((m) => m.role == 'assistant' && m.text.contains('<aura-project')).toList() ?? [];
    final latestProject = withProject.isNotEmpty && withProject.last.id == msg.id;
    return Padding(
      padding: const EdgeInsets.only(top: 16, right: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          AuraOrb(size: 26, active: running && last),
          const SizedBox(width: 8),
          Text('Aura', style: ts(13.5, w: 600, color: Tk.dim)),
          if (msg.model != null) ...[
            const SizedBox(width: 8),
            Flexible(child: Text(msg.model!.split('/').last, style: ts(11.5, color: Tk.faint), overflow: TextOverflow.ellipsis)),
          ],
        ]),
        const SizedBox(height: 6),
        if (waiting) ...[
          const TechniqueStage(height: 120),
          Padding(
            padding: const EdgeInsets.only(left: 4, top: 4),
            child: Row(children: [
              const TypingDots(),
              if (status != null) ...[const SizedBox(width: 10), Text(status!, style: ts(13, color: Tk.faint))],
            ]),
          ),
        ],
        if (parsed.before.trim().isNotEmpty) _md(parsed.before),
        if (parsed.project != null) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: ProjectCard(block: parsed.project!, latest: latestProject)),
        if (parsed.after.trim().isNotEmpty) _md(parsed.after),
        if (ex.tasks.isNotEmpty) _TaskList(items: ex.tasks),
        for (final a in ex.asks) _AskCard(card: a, enabled: last && !running),
        if (ex.memories.isNotEmpty) ...[
          const SizedBox(height: 6),
          for (final mm in ex.memories)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.bookmark_added_outlined, size: 14, color: Tk.accentInk),
                const SizedBox(width: 6),
                Flexible(child: Text('Saved to memory: $mm', style: ts(12.5, color: Tk.faint))),
              ]),
            ),
        ],
        if (msg.sources.isNotEmpty) _sources(),
        if (msg.text.isNotEmpty && !(running && last))
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(children: [
              MIconBtn(Icons.copy_rounded, size: 32, color: Tk.faint, onTap: () {
                Clipboard.setData(ClipboardData(text: parsed.before + parsed.after));
                toast(context, 'Copied');
              }),
            ]),
          ),
      ]),
    ).animate().fadeIn(duration: 260.ms);
  }

  Widget _md(String t) => MarkdownBody(
        data: t.trim(),
        selectable: false,
        styleSheet: _sheet(),
        builders: {'code': _CodeBuilder()},
        onTapLink: (_, href, __) {
          if (href != null) launchUrl(Uri.parse(href), mode: LaunchMode.externalApplication);
        },
      );

  Widget _sources() => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Wrap(spacing: 6, runSpacing: 6, children: [
          for (var i = 0; i < msg.sources.length; i++)
            Pressable(
              onTap: () => launchUrl(Uri.parse(msg.sources[i]['url']!), mode: LaunchMode.externalApplication),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 220),
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(color: Tk.field, borderRadius: BorderRadius.circular(Tk.r), border: Border.all(color: Tk.border)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('${i + 1}', style: ts(11.5, w: 600, color: Tk.accentInk)),
                  const SizedBox(width: 6),
                  Flexible(child: Text(msg.sources[i]['title']!, style: ts(12, color: Tk.dim), maxLines: 1, overflow: TextOverflow.ellipsis)),
                ]),
              ),
            ),
        ]),
      );
}

class _TaskList extends StatelessWidget {
  final List<TaskItem> items;
  const _TaskList({required this.items});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: MCard(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: Column(children: [
            for (var i = 0; i < items.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  items[i].state == 'doing'
                      ? const Padding(padding: EdgeInsets.only(top: 2), child: SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: Tk.accentInk)))
                      : Icon(items[i].state == 'done' ? Icons.check_circle : Icons.radio_button_unchecked, size: 17, color: items[i].state == 'done' ? Tk.success : Tk.faint),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(items[i].text,
                        style: ts(14, color: items[i].state == 'done' ? Tk.faint : Tk.text).copyWith(decoration: items[i].state == 'done' ? TextDecoration.lineThrough : null)),
                  ),
                ]).animate().fadeIn(delay: (i * 60).ms, duration: 220.ms),
              ),
          ]),
        ),
      );
}

class _AskCard extends StatelessWidget {
  final AskCard card;
  final bool enabled;
  const _AskCard({required this.card, required this.enabled});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: MCard(
          border: Tk.accent.withValues(alpha: 0.5),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.help_outline_rounded, size: 18, color: Tk.accentInk),
              const SizedBox(width: 8),
              Expanded(child: Text(card.question, style: ts(15, w: 600))),
            ]),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final o in card.options)
                MBtn(o, small: true, kind: BtnKind.secondary, onTap: enabled
                    ? () async {
                        final ok = await AppScope.read(context).send(o);
                        if (!ok && context.mounted) toast(context, 'Choose a model first', error: true);
                      }
                    : null),
            ]),
          ]),
        ),
      ).animate().fadeIn(duration: 250.ms).slideY(begin: 0.05);
}
