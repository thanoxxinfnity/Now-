import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'cli_hub.dart';
import 'context_sheet.dart';
import 'memory.dart';
import 'message_view.dart';
import 'model_picker.dart';
import 'scope.dart';
import 'settings.dart';
import 'techniques.dart';
import 'widgets.dart';

Route<T> fadeRoute<T>(Widget w) => PageRouteBuilder<T>(
      pageBuilder: (_, __, ___) => w,
      transitionDuration: const Duration(milliseconds: 320),
      reverseTransitionDuration: const Duration(milliseconds: 240),
      transitionsBuilder: (_, a, __, child) => FadeTransition(
        opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
        child: SlideTransition(
          position: Tween(begin: const Offset(0.04, 0), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
          child: child,
        ),
      ),
    );

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _scroll = ScrollController();
  final _ctrl = TextEditingController();
  final _scaffold = GlobalKey<ScaffoldState>();
  int _lastLen = 0;
  AppState? _app;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final a = AppScope.read(context);
    if (_app != a) {
      _app?.draft.removeListener(_onDraft);
      _app = a..draft.addListener(_onDraft);
    }
  }

  void _onDraft() {
    final d = _app?.draft.value;
    if (d == null) return;
    _ctrl.text = d;
    _ctrl.selection = TextSelection.collapsed(offset: d.length);
    _app!.draft.value = null;
  }

  @override
  void dispose() {
    _app?.draft.removeListener(_onDraft);
    _scroll.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      final max = _scroll.position.maxScrollExtent;
      if (max - _scroll.offset < 260) _scroll.animateTo(max, duration: const Duration(milliseconds: 160), curve: Curves.easeOut);
    });
  }

  Future<void> _send(String text) async {
    final app = AppScope.read(context);
    final t = text.trim();
    if (t.isEmpty) return;
    if (t.startsWith('/') && await _command(t, app)) {
      _ctrl.clear();
      return;
    }
    final ok = await app.send(t);
    if (!ok) {
      if (!mounted) return;
      toast(context, 'Choose a model first (add an API key in Settings).');
      showModelPicker(context);
      return;
    }
    _ctrl.clear();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent + 200, duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic);
    });
  }

  /// Slash commands. Returns true when the text was a command.
  Future<bool> _command(String t, AppState app) async {
    final cmd = t.split(' ').first.toLowerCase();
    switch (cmd) {
      case '/context':
        showContextSheet(context);
      case '/compact':
        if (app.current == null) {
          toast(context, 'Nothing to compact yet.');
        } else {
          app.compact();
        }
      case '/plan':
        app.setMode('plan');
        toast(context, 'Plan mode: research and plan only.');
      case '/build':
        app.setMode('build');
        toast(context, 'Build mode: Aura can write and ship code.');
      case '/memory':
        Navigator.push(context, fadeRoute(const MemoryScreen()));
      case '/model':
        showModelPicker(context);
      case '/new':
        app.newChat();
      case '/rewind':
        final c = app.current;
        final last = c?.messages.where((m) => m.role == 'user').lastOrNull;
        if (last == null || app.isRunning(c!.id)) {
          toast(context, 'Nothing to rewind.');
        } else {
          final txt = app.rewindTo(last.id);
          if (txt != null) _ctrl.text = txt;
          return true;
        }
      case '/help':
        _help();
      default:
        return false;
    }
    return true;
  }

  static const commands = {
    '/context': 'Show token usage and what fills the context',
    '/compact': 'Summarise older messages to free context',
    '/plan': 'Plan mode - research and plan, no code',
    '/build': 'Build mode - write and ship code',
    '/memory': 'View or edit what Aura remembers',
    '/model': 'Choose another model',
    '/rewind': 'Undo your last message (chat + code)',
    '/new': 'Start a new chat',
    '/help': 'List commands',
  };

  void _help() {
    showModalBottomSheet(
      context: context,
      useSafeArea: true,
      backgroundColor: Tk.card,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Tk.rXl))),
      builder: (_) => ListView(padding: const EdgeInsets.all(16), shrinkWrap: true, children: [
        Text('Commands', style: ts(19, w: 650)),
        const SizedBox(height: 10),
        for (final e in commands.entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(children: [
              SizedBox(width: 92, child: Text(e.key, style: ts(14, mono: true, color: Tk.accentInk))),
              Expanded(child: Text(e.value, style: ts(14, color: Tk.dim))),
            ]),
          ),
        const SizedBox(height: 8),
        Text('Long-press one of your messages to rewind or edit it.', style: ts(12.5, color: Tk.faint)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final chat = app.current;
    final running = app.isRunning(chat?.id);
    final len = chat?.messages.fold<int>(0, (a, m) => a + m.text.length) ?? 0;
    if (len != _lastLen) {
      _lastLen = len;
      _toBottom();
    }
    if (app.error != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || app.error == null) return;
        toast(context, app.error!, error: true);
        app.clearError();
      });
    }
    return Scaffold(
      key: _scaffold,
      drawer: _HistoryDrawer(onOpenSettings: () => Navigator.push(context, fadeRoute(const SettingsScreen()))),
      body: SafeArea(
        child: Stack(children: [
          if (chat == null) const Positioned.fill(child: AuraBackground()),
          Column(children: [
            _topBar(app, chat, running),
            Expanded(child: chat == null ? _empty() : _list(app, chat, running)),
            _Composer(controller: _ctrl, running: running, onSend: _send, commands: commands),
          ]),
          Positioned.fill(child: TechniqueOverlay(trigger: app.successTick)),
        ]),
      ),
    );
  }

  Widget _topBar(AppState app, Chat? chat, bool running) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 6, 8, 4),
        child: Row(children: [
          MIconBtn(Icons.menu_rounded, onTap: () => _scaffold.currentState?.openDrawer()),
          const SizedBox(width: 2),
          if (chat != null) AuraOrb(size: 28, active: running),
          if (chat != null) const SizedBox(width: 8),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: Text(chat?.title ?? 'Aura', key: ValueKey(chat?.title), style: ts(chat == null ? 19 : 16, w: 600), maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ),
          Pressable(
            onTap: () => showContextSheet(context),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(Tk.r), border: Border.all(color: Tk.border)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.data_usage_rounded, size: 14, color: Tk.faint),
                const SizedBox(width: 4),
                Text(fmtTok(totalContext(app.contextBreakdown())), style: ts(12, w: 600, color: Tk.dim)),
              ]),
            ),
          ),
          MIconBtn(Icons.edit_square, onTap: app.newChat),
        ]),
      );

  Widget _empty() {
    const sugg = [
      'Build me a todo app with a dark theme and smooth animations',
      'Make a premium-looking calculator app',
      "Research today's latest AI news for me",
      'Explain state management in Flutter',
    ];
    return LayoutBuilder(
      builder: (_, c) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: c.maxHeight),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            const TechniqueStage(height: 260).animate().fadeIn(duration: 700.ms).scale(begin: const Offset(0.7, 0.7), curve: Curves.easeOutBack, duration: 800.ms),
            const SizedBox(height: 10),
            Text('Aura', style: ts(34, w: 650)).animate().fadeIn(delay: 200.ms, duration: 500.ms).slideY(begin: 0.2),
            const SizedBox(height: 6),
            Text('Chat with me, or say "build an app" and get an APK.', textAlign: TextAlign.center, style: ts(15, color: Tk.dim))
                .animate()
                .fadeIn(delay: 350.ms, duration: 500.ms),
            const SizedBox(height: 28),
            for (var i = 0; i < sugg.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Pressable(
                  onTap: () => _send(sugg[i]),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(color: Tk.card.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(Tk.rLg), border: Border.all(color: Tk.border)),
                    child: Row(children: [
                      Expanded(child: Text(sugg[i], style: ts(14, color: Tk.dim))),
                      const Icon(Icons.north_east_rounded, size: 15, color: Tk.faint),
                    ]),
                  ),
                ).animate().fadeIn(delay: (500 + i * 90).ms, duration: 400.ms).slideY(begin: 0.25, curve: Curves.easeOutCubic),
              ),
          ]),
        ),
      ),
    );
  }

  Widget _list(AppState app, Chat chat, bool running) => ListView.builder(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        itemCount: chat.messages.length + (chat.compacted > 0 ? 1 : 0),
        itemBuilder: (_, idx) {
          if (chat.compacted > 0 && idx == 0) {
            return Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(children: [
                const Expanded(child: Divider(color: Tk.border)),
                Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: Text('${chat.compacted} earlier messages summarised', style: ts(12, color: Tk.faint))),
                const Expanded(child: Divider(color: Tk.border)),
              ]),
            );
          }
          final i = idx - (chat.compacted > 0 ? 1 : 0);
          final m = chat.messages[i];
          final last = i == chat.messages.length - 1;
          return MessageView(key: ValueKey(m.id), msg: m, last: last, running: running, status: app.status[chat.id]);
        },
      );
}

class _Composer extends StatefulWidget {
  final TextEditingController controller;
  final bool running;
  final ValueChanged<String> onSend;
  final Map<String, String> commands;
  const _Composer({required this.controller, required this.running, required this.onSend, required this.commands});
  @override
  State<_Composer> createState() => _ComposerState();
}

class _ComposerState extends State<_Composer> {
  bool _has = false;
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_chg);
  }

  void _chg() {
    _has = widget.controller.text.trim().isNotEmpty;
    setState(() {});
  }

  @override
  void dispose() {
    widget.controller.removeListener(_chg);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final m = app.selModel;
    final canSend = _has && !widget.running;
    final txt = widget.controller.text;
    final hints = txt.startsWith('/') && !txt.contains(' ') ? widget.commands.keys.where((k) => k.startsWith(txt.toLowerCase())).toList() : <String>[];
    final plan = app.mode == 'plan';
    final wide = MediaQuery.sizeOf(context).width >= 400; // narrow phones: icon-only chips
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 10),
      padding: const EdgeInsets.fromLTRB(12, 6, 8, 8),
      decoration: BoxDecoration(
        color: Tk.field,
        borderRadius: BorderRadius.circular(Tk.rXl),
        border: Border.all(color: widget.running ? Tk.accent.withValues(alpha: 0.6) : Tk.border),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (hints.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: Wrap(spacing: 6, runSpacing: 6, children: [
              for (final k in hints)
                Pressable(
                  onTap: () {
                    widget.controller.text = '$k ';
                    widget.controller.selection = TextSelection.collapsed(offset: k.length + 1);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                    decoration: BoxDecoration(color: Tk.raised, borderRadius: BorderRadius.circular(Tk.r), border: Border.all(color: Tk.border)),
                    child: Text(k, style: ts(12.5, mono: true, color: Tk.accentInk)),
                  ),
                ),
            ]),
          ),
        TextField(
          controller: widget.controller,
          minLines: 1,
          maxLines: 6,
          textInputAction: TextInputAction.newline,
          style: ts(15.5),
          cursorColor: Tk.accent,
          decoration: InputDecoration(
            hintText: 'Ask anything or build an app...',
            hintStyle: ts(15.5, color: Tk.faint),
            border: InputBorder.none,
            filled: false,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(vertical: 10),
          ),
        ),
        Row(children: [
          Pressable(
            onTap: () {
              app.settings.research = !app.settings.research;
              app.saveSettings();
              HapticFeedback.selectionClick();
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
              decoration: BoxDecoration(
                color: app.settings.research ? Tk.accentSoft : Colors.transparent,
                borderRadius: BorderRadius.circular(Tk.r),
                border: Border.all(color: app.settings.research ? Tk.accent.withValues(alpha: 0.6) : Tk.border),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.public_rounded, size: 15, color: app.settings.research ? Tk.accentInk : Tk.faint),
                if (wide) ...[
                  const SizedBox(width: 5),
                  Text('Web', style: ts(12.5, w: 500, color: app.settings.research ? Tk.accentInk : Tk.faint)),
                ],
              ]),
            ),
          ),
          const SizedBox(width: 6),
          Pressable(
            onTap: () {
              app.setMode(plan ? 'build' : 'plan');
              HapticFeedback.selectionClick();
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
              decoration: BoxDecoration(
                color: plan ? Tk.warn.withValues(alpha: 0.16) : Colors.transparent,
                borderRadius: BorderRadius.circular(Tk.r),
                border: Border.all(color: plan ? Tk.warn.withValues(alpha: 0.6) : Tk.border),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(plan ? Icons.map_outlined : Icons.construction_rounded, size: 15, color: plan ? Tk.warn : Tk.faint),
                if (wide) ...[
                  const SizedBox(width: 5),
                  Text(plan ? 'Plan' : 'Build', style: ts(12.5, w: 500, color: plan ? Tk.warn : Tk.faint)),
                ],
              ]),
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Pressable(
              onTap: () => showModelPicker(context),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(Tk.r), border: Border.all(color: Tk.border)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.auto_awesome, size: 14, color: Tk.accentInk),
                  const SizedBox(width: 5),
                  Flexible(child: Text(m?.name ?? 'Choose model', style: ts(12.5, w: 500, color: Tk.dim), overflow: TextOverflow.ellipsis, maxLines: 1)),
                  const Icon(Icons.expand_more, size: 15, color: Tk.faint),
                ]),
              ),
            ),
          ),
          const Spacer(),
          Pressable(
            onTap: widget.running ? app.stop : (canSend ? () => widget.onSend(widget.controller.text) : null),
            haptic: true,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: canSend ? Tk.accent : Tk.raised,
                borderRadius: BorderRadius.circular(19),
                boxShadow: canSend ? [BoxShadow(color: Tk.accent.withValues(alpha: 0.45), blurRadius: 14)] : null,
              ),
              child: widget.running
                  ? const Stack(alignment: Alignment.center, children: [
                      SizedBox(width: 38, height: 38, child: Padding(padding: EdgeInsets.all(3), child: CircularProgressIndicator(strokeWidth: 2, color: Tk.accentInk))),
                      Icon(Icons.stop_rounded, size: 18, color: Tk.text),
                    ])
                  : Icon(Icons.arrow_upward_rounded, size: 20, color: canSend ? Colors.white : Tk.faint),
            ),
          ),
        ]),
      ]),
    );
  }
}

class _HistoryDrawer extends StatefulWidget {
  final VoidCallback onOpenSettings;
  const _HistoryDrawer({required this.onOpenSettings});
  @override
  State<_HistoryDrawer> createState() => _HistoryDrawerState();
}

class _HistoryDrawerState extends State<_HistoryDrawer> {
  String q = '';

  Future<void> _rename(AppState app, Chat c) async {
    final t = TextEditingController(text: c.title);
    final r = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: Tk.card,
        title: Text('Rename chat', style: ts(17, w: 600)),
        content: TextField(controller: t, autofocus: true, style: ts(15)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, t.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    if (r != null && r.isNotEmpty) app.renameChat(c.id, r);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final items = app.history.where((c) => q.isEmpty || c.title.toLowerCase().contains(q.toLowerCase())).toList();
    return Drawer(
      backgroundColor: Tk.chrome,
      width: 310,
      shape: const RoundedRectangleBorder(),
      child: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 8),
            child: Row(children: [
              const AuraOrb(size: 34),
              const SizedBox(width: 10),
              Text('Aura', style: ts(20, w: 650)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: MBtn('New chat', icon: Icons.add_rounded, kind: BtnKind.primary, wide: true, onTap: () {
              app.newChat();
              Navigator.pop(context);
            }),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: TextField(
              onChanged: (v) => setState(() => q = v),
              style: ts(14),
              decoration: InputDecoration(
                hintText: 'Search history',
                hintStyle: ts(14, color: Tk.faint),
                prefixIcon: const Icon(Icons.search_rounded, size: 18, color: Tk.faint),
                isDense: true,
                filled: true,
                fillColor: Tk.field,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(Tk.r), borderSide: const BorderSide(color: Tk.border)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(Tk.r), borderSide: const BorderSide(color: Tk.border)),
              ),
            ),
          ),
          Expanded(
            child: items.isEmpty
                ? Center(child: Text('No history yet', style: ts(14, color: Tk.faint)))
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    itemCount: items.length,
                    itemBuilder: (_, i) {
                      final c = items[i];
                      final sel = app.current?.id == c.id;
                      return Dismissible(
                        key: ValueKey(c.id),
                        direction: DismissDirection.endToStart,
                        background: Container(
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.only(right: 20),
                            color: Tk.danger.withValues(alpha: 0.25),
                            child: const Icon(Icons.delete_outline, color: Tk.danger)),
                        onDismissed: (_) => app.deleteChat(c.id),
                        child: Pressable(
                          onTap: () {
                            app.openChat(c.id);
                            Navigator.pop(context);
                          },
                          onLongPress: () => _rename(app, c),
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                            decoration: BoxDecoration(color: sel ? Tk.accentSoft : Colors.transparent, borderRadius: BorderRadius.circular(Tk.r)),
                            child: Row(children: [
                              Icon(c.project != null ? Icons.rocket_launch_outlined : Icons.chat_bubble_outline_rounded, size: 16, color: sel ? Tk.accentInk : Tk.faint),
                              const SizedBox(width: 10),
                              Expanded(child: Text(c.title, style: ts(14, color: sel ? Tk.text : Tk.dim), maxLines: 1, overflow: TextOverflow.ellipsis)),
                              if (app.isRunning(c.id)) const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.6, color: Tk.accentInk)),
                            ]),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          const Divider(height: 1, color: Tk.border),
          _tile(Icons.terminal_rounded, 'Aura CLI hub', () {
            Navigator.pop(context);
            Navigator.push(context, fadeRoute(const CliHubScreen()));
          }),
          _tile(Icons.psychology_alt_outlined, 'Memory', () {
            Navigator.pop(context);
            Navigator.push(context, fadeRoute(const MemoryScreen()));
          }),
          _tile(Icons.settings_outlined, 'Settings', () {
            Navigator.pop(context);
            widget.onOpenSettings();
          }),
          const SizedBox(height: 6),
        ]),
      ),
    );
  }

  Widget _tile(IconData i, String t, VoidCallback f) => Pressable(
        onTap: f,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Row(children: [Icon(i, size: 19, color: Tk.dim), const SizedBox(width: 14), Expanded(child: Text(t, style: ts(15, color: Tk.text), maxLines: 1, overflow: TextOverflow.ellipsis))]),
        ),
      );
}
