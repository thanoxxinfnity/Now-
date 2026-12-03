import 'dart:async';
import 'models.dart';
import 'store.dart';
import 'api.dart';
import 'research.dart';
import 'github.dart';
import 'parser.dart';
import 'prompts.dart';
import 'validate.dart';

typedef Emit = void Function(Map<String, dynamic> event);
typedef Notify = void Function(String title, String text);

/// Runs one job (chat completion or GitHub push + build watch). Pure Dart so
/// it can live inside the foreground-service isolate and keep working after
/// the UI is swiped away.
class JobEngine {
  final JobSpec job;
  final Emit emit;
  final Notify notify;
  late final ChatStore store = ChatStore(job.docsDir);
  late final MemoryStore memory = MemoryStore(job.docsDir);
  bool cancelled = false;
  final ClientFactory? clientFactory; // test seam for the pub.dev check
  JobEngine(this.job, this.emit, this.notify, {this.clientFactory});

  void cancel() => cancelled = true;

  /// Above roughly this many tokens of history the engine compacts it first.
  static const autoCompactTokens = 24000;

  static const fixMarker = '[[fix]]';

  Future<void> run() async {
    try {
      if (job.kind == 'chat') {
        await _maybeCompact();
        await _chat();
        await _afterChat();
      } else if (job.kind == 'compact') {
        await _compact(force: true);
      } else if (job.kind == 'push') {
        await _push();
      }
      emit({'type': 'done', 'chatId': job.chatId});
    } catch (e) {
      final msg = e.toString();
      _showErrorInChat(msg);
      emit({'type': 'error', 'chatId': job.chatId, 'message': msg});
      _failNote(msg);
    }
  }

  /// Puts the error into the chat itself so it is never lost in a toast.
  void _showErrorInChat(String msg) {
    final c = store.load(job.chatId);
    if (c == null) return;
    final note = '**Error:** $msg';
    if (c.messages.isNotEmpty && c.messages.last.role == 'assistant') {
      final m = c.messages.last;
      m.text = m.text.trim().isEmpty ? note : '${m.text}\n\n$note';
    } else {
      c.messages.add(Msg(id: _id(), role: 'assistant', text: note, model: job.modelId));
    }
    store.save(c);
  }

  void _failNote(String msg) {
    final c = store.load(job.chatId);
    if (c?.project != null && (c!.project!.status == 'pushing' || c.project!.status == 'building')) {
      c.project!.status = 'failed';
      c.project!.log = msg;
      store.save(c);
      emit({'type': 'chat', 'chatId': job.chatId});
    }
  }

  // ---------------------------------------------------------------- chat
  Future<void> _chat() async {
    final chat = store.load(job.chatId)!;
    final lastUser = chat.messages.lastWhere((m) => m.role == 'user');
    notify('Aura is thinking', _short(lastUser.text));

    final mem = memory.load();
    final msgs = <Map<String, String>>[
      {
        'role': 'system',
        'content': auraSystemPrompt +
            (job.systemExtra.isEmpty ? '' : '\nProject instructions from the user (AURA.md):\n${job.systemExtra}') +
            (mem.isEmpty ? '' : '\nPersistent memory about the user (respect these):\n${mem.map((m) => '- $m').join('\n')}') +
            (job.mode == 'plan' ? '\n$planModePrompt' : ''),
      },
    ];
    if (chat.summary.isNotEmpty) {
      msgs.add({'role': 'system', 'content': 'Summary of the earlier part of this conversation:\n${chat.summary}'});
    }
    List<Map<String, String>> sources = [];
    if (job.research) {
      notify('Aura researching', 'Searching the web...');
      emit({'type': 'status', 'chatId': job.chatId, 'text': 'Searching the web...'});
      final r = await liveResearch(lastUser.text.replaceFirst(fixMarker, ''));
      sources = r.sources;
      msgs.add({'role': 'system', 'content': '$researchHint\n${r.context}'});
    }
    final proj = chat.project;
    if (proj != null && proj.files.isNotEmpty) {
      final b = StringBuffer('CURRENT PROJECT "${proj.name}" (already built; when the user asks for changes, return only changed files in full):\n');
      var size = 0;
      for (final e in proj.files.entries) {
        if (size > 70000) break;
        b.writeln('--- ${e.key} ---\n${e.value}');
        size += e.value.length;
      }
      msgs.add({'role': 'system', 'content': b.toString()});
    }
    final live = chat.messages.skip(chat.compacted).toList();
    final hist = live.length > 24 ? live.sublist(live.length - 24) : live;
    for (var i = 0; i < hist.length; i++) {
      final m = hist[i];
      var t = m.text.replaceFirst(fixMarker, '');
      if (m.role == 'assistant') {
        // old code blocks are replaced by a stub; the live project is in the system message
        final p = parseMessage(t);
        if (p.project != null) {
          t = '${p.before}<aura-project name="${p.project!.name}" title="${p.project!.title}">[${p.project!.files.length} files omitted]</aura-project>${p.after}';
        }
      }
      if (t.trim().isEmpty) continue;
      msgs.add({'role': m.role, 'content': t});
    }

    final reply = Msg(id: _id(), role: 'assistant', text: '', sources: sources, model: job.modelId);
    chat.messages.add(reply);
    store.save(chat);
    emit({'type': 'chat', 'chatId': job.chatId});

    var lastSave = DateTime.now();
    var lastNote = DateTime.now();
    await for (final d in streamChat(
      provider: job.provider,
      model: job.modelId,
      messages: msgs,
      temperature: job.temperature,
      // Waits and retries ("Rate limited, trying again in 4 s") show beside the typing dots instead of looking like a hang.
      onStatus: (t) {
        emit({'type': 'status', 'chatId': job.chatId, 'text': t});
        notify('Aura', t);
      },
    )) {
      if (cancelled) {
        reply.text += '\n\n_(stopped)_';
        break;
      }
      reply.text += d;
      emit({'type': 'delta', 'chatId': job.chatId, 'text': d});
      final now = DateTime.now();
      if (now.difference(lastSave).inMilliseconds > 1500) {
        store.save(chat);
        lastSave = now;
      }
      if (now.difference(lastNote).inSeconds > 4) {
        final p = parseMessage(reply.text);
        notify(p.project != null ? 'Aura is coding' : 'Aura is replying',
            p.project != null ? '${p.project!.files.length} files written...' : _short(reply.text));
        lastNote = now;
      }
    }
    if (reply.text.trim().isEmpty) reply.text = '(empty reply from model)';
    for (final m in extractExtras(reply.text).memories) {
      memory.add(m);
    }
    chat.usedIn += msgs.fold<int>(0, (a, m) => a + estTokens(m['content']!));
    chat.usedOut += estTokens(reply.text);

    // keep the project in sync with the newest code block
    final parsed = parseMessage(reply.text);
    if (parsed.project != null && parsed.project!.files.isNotEmpty) {
      final pb = parsed.project!;
      final pr = chat.project ??
          Project(name: sanitizeRepoName('${pb.name}-${chat.id.substring(0, 4)}'), pkg: dartPackageName(pb.name), title: pb.title);
      pr.files.addAll(pb.files);
      pr.title = pb.title;
      if (pr.status == 'success' || pr.status == 'failed') pr.status = 'idle';
      chat.project = pr;
    }
    if (chat.title == 'New chat') {
      final first = chat.messages.first.text.replaceFirst(fixMarker, '').trim().replaceAll('\n', ' ');
      chat.title = first.length > 42 ? '${first.substring(0, 42)}...' : first;
    }
    store.save(chat);
    emit({'type': 'chat', 'chatId': job.chatId});
    notify('Aura', 'Reply ready');
    emit({'type': 'memory'});
  }

  Future<void> _afterChat() async {
    // when this chat run was an auto-fix, push again
    final chat = store.load(job.chatId)!;
    final lastUser = chat.messages.lastWhere((m) => m.role == 'user');
    if (lastUser.text.startsWith(fixMarker) && chat.project != null && job.ghToken.isNotEmpty) {
      await _push();
    }
  }

  // ---------------------------------------------------------------- compaction
  Future<void> _maybeCompact() async {
    final chat = store.load(job.chatId);
    if (chat == null) return;
    final live = chat.messages.skip(chat.compacted).toList();
    final tokens = live.fold<int>(0, (a, m) => a + estTokens(m.text)) + estTokens(chat.summary);
    if (tokens > autoCompactTokens && live.length > 8) await _compact(force: false);
  }

  /// Replaces older messages by a model-written summary (keeps the last 6 messages live).
  Future<void> _compact({required bool force}) async {
    final chat = store.load(job.chatId)!;
    final live = chat.messages.skip(chat.compacted).toList();
    if (live.length <= 6) {
      if (force) {
        chat.messages.add(Msg(id: _id(), role: 'assistant', text: 'Nothing to compact yet - the conversation is still short.'));
        store.save(chat);
        emit({'type': 'chat', 'chatId': job.chatId});
      }
      return;
    }
    notify('Aura', 'Compacting conversation...');
    emit({'type': 'status', 'chatId': job.chatId, 'text': 'Compacting conversation...'});
    final old = live.sublist(0, live.length - 6);
    final transcript = StringBuffer();
    if (chat.summary.isNotEmpty) transcript.writeln('Earlier summary:\n${chat.summary}\n');
    for (final m in old) {
      var t = m.text.replaceFirst(fixMarker, '');
      final p = parseMessage(t);
      if (p.project != null) t = '${p.before}[project "${p.project!.title}" with ${p.project!.files.length} files]${p.after}';
      transcript.writeln('${m.role.toUpperCase()}: ${t.length > 1800 ? t.substring(0, 1800) : t}');
    }
    final summary = await completeOnce(job.provider, job.modelId, '$compactPrompt\n\n--- conversation ---\n$transcript');
    final fresh = store.load(job.chatId)!;
    fresh.summary = summary;
    fresh.compacted = chat.compacted + old.length;
    store.save(fresh);
    emit({'type': 'chat', 'chatId': job.chatId});
    notify('Aura', 'Conversation compacted');
  }

  // ---------------------------------------------------------------- github
  Future<void> _push() async {
    var chat = store.load(job.chatId)!;
    final first = chat.project;
    if (first == null || first.files.isEmpty) throw ApiError('No project to push yet.');
    var pr = first;
    if (job.ghToken.isEmpty) throw ApiError('Add your GitHub token in Settings first.');
    final gh = GitHub(job.ghToken);

    void step(String s, {String? status}) {
      pr.steps.add(s);
      if (status != null) pr.status = status;
      store.save(chat);
      emit({'type': 'chat', 'chatId': job.chatId});
      notify('Aura build', s);
    }

    pr.steps = [];
    pr.log = null;
    pr.apkUrl = null;
    step('Checking the project before building', status: 'pushing');
    final outcome = await verifyAndRepair(
      files: pr.files,
      expectedPackage: pr.pkg ?? parsePubspec(pr.files['pubspec.yaml'] ?? '').name,
      maxRounds: job.autoFix ? 2 : 0,
      onStep: step,
      clientFactory: clientFactory,
      askModel: (errors) async {
        chat.messages.add(Msg(id: _id(), role: 'user', text: '$fixMarker${validationFixPrompt(errors)}'));
        store.save(chat);
        emit({'type': 'chat', 'chatId': job.chatId});
        await _chat();
        // _chat() works on its own copy of the chat: read the repaired project back.
        chat = store.load(job.chatId)!;
        pr = chat.project ?? pr;
        return pr.files;
      },
    );
    pr.files = outcome.files;
    if (outcome.warnings.isNotEmpty) step('${outcome.warnings.length} warning${outcome.warnings.length == 1 ? '' : 's'}, not blocking: ${_brief(outcome.warnings.first)}');
    if (outcome.ok) {
      step('Project checks passed');
    } else {
      // A check can be wrong, and one build is cheaper than a stuck chat: say what is left and build anyway.
      step('${outcome.errors.length} problem${outcome.errors.length == 1 ? '' : 's'} left, building anyway: ${_brief(outcome.errors.first)}');
    }
    step('Checking GitHub token');
    final owner = await gh.login();
    pr.owner = owner;
    step('Preparing repository $owner/${pr.name}');
    final repo = await gh.ensureRepo(owner, pr.name, public: job.publicRepo);
    pr.repoUrl = repo['html_url'];
    final branch = (repo['default_branch'] ?? 'main') as String;

    final files = Map<String, String>.from(pr.files);
    files['.github/workflows/build-apk.yml'] = apkWorkflow(dartPackageName(pr.name), pr.title.replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '').trim());
    files['.gitignore'] = 'build/\n.dart_tool/\n.flutter-plugins*\n.packages\n';
    files['AURA.md'] = _auraMd(pr, chat);
    files['.aura/HANDOFF.md'] = _handoffMd(pr, chat);
    files['.aura/DECISIONS.md'] = _decisionsMd(chat);
    files['README.md'] = '# ${pr.title}\n\nBuilt with **Aura AI**. Every push builds an APK via GitHub Actions; see Releases.\n';
    step('Pushing ${files.length} files');
    final sha = await gh.pushFiles(owner, pr.name, branch, files, pr.attempts == 0 ? 'Aura: initial build' : 'Aura: fix build (attempt ${pr.attempts})');

    step('Waiting for GitHub Actions', status: 'building');
    final run = await gh.findRun(owner, pr.name, sha);
    pr.runUrl = run['html_url'];
    store.save(chat);
    emit({'type': 'chat', 'chatId': job.chatId});
    step('Building APK (takes ~4-8 min)');

    final started = DateTime.now();
    Map<String, dynamic> cur = run;
    while (cur['status'] != 'completed') {
      if (cancelled) throw ApiError('Stopped. The build keeps running on GitHub - open the run link to follow it.');
      await Future.delayed(const Duration(seconds: 8));
      cur = await gh.getRun(owner, pr.name, run['id'] as int);
      final mins = DateTime.now().difference(started).inMinutes;
      notify('Aura build', 'Building APK... ${mins}m ${cur['status']}');
      if (DateTime.now().difference(started).inMinutes > 45) throw ApiError('Build timed out.');
    }

    if (cur['conclusion'] == 'success') {
      String? url;
      for (var i = 0; i < 6 && url == null; i++) {
        url = await gh.latestApkUrl(owner, pr.name);
        if (url == null) await Future.delayed(const Duration(seconds: 3));
      }
      pr.apkUrl = url;
      step('APK ready', status: 'success');
      notify('Aura build', 'APK ready - tap to download');
      emit({'type': 'success', 'chatId': job.chatId});
      return;
    }

    final log = await gh.failedLog(owner, pr.name, run['id'] as int);
    pr.log = log;
    step('Build failed', status: 'failed');
    if (job.autoFix && pr.attempts < 3) {
      pr.attempts++;
      chat.messages.add(Msg(id: _id(), role: 'user', text: '$fixMarker${fixPrompt(log)}'));
      store.save(chat);
      emit({'type': 'chat', 'chatId': job.chatId});
      notify('Aura', 'Build failed, fixing automatically (attempt ${pr.attempts})');
      await _chat();
      await _afterChat();
    }
  }

  String _auraMd(Project pr, Chat chat) => '# ${pr.title}\n\nProject instructions for Aura AI (and any other coding agent).\n\n'
      '- Stack: Flutter (Dart), built to an APK by GitHub Actions (`.github/workflows/build-apk.yml`).\n'
      '- Keep every file complete: no placeholders, every import defined and listed in pubspec.yaml.\n'
      '- Use modern Flutter APIs and pure-Dart packages only.\n'
      '${job.systemExtra.isEmpty ? '' : '\n## User instructions\n${job.systemExtra}\n'}';

  String _handoffMd(Project pr, Chat chat) {
    final firstAsk = chat.messages.where((m) => m.role == 'user').map((m) => m.text).firstOrNull ?? '';
    final b = StringBuffer('# Handoff - ${pr.title}\n\n');
    b.writeln('Generated automatically by Aura AI on ${DateTime.now().toUtc().toIso8601String()}.\n');
    b.writeln('## Current state\n- Build status before this push: ${pr.status}\n- Fix attempts so far: ${pr.attempts}\n- Files (${pr.files.length}): ${pr.files.keys.join(', ')}\n');
    b.writeln('## Original request\n${firstAsk.length > 600 ? firstAsk.substring(0, 600) : firstAsk}\n');
    if (chat.summary.isNotEmpty) b.writeln('## Conversation summary\n${chat.summary}\n');
    if (pr.log != null) b.writeln('## Last build problem\n```\n${pr.log!.length > 1200 ? pr.log!.substring(pr.log!.length - 1200) : pr.log}\n```\n');
    b.writeln('## Next action\nRun the build, then continue with the next requested change.');
    return b.toString();
  }

  String _decisionsMd(Chat chat) {
    final b = StringBuffer('# Decisions\n\nRecorded automatically. Do not retry rejected approaches.\n\n');
    for (final m in chat.messages.where((m) => m.role == 'user' && m.text.startsWith(fixMarker))) {
      b.writeln('- A build failed and was auto-fixed (${DateTime.fromMillisecondsSinceEpoch(m.ts).toUtc().toIso8601String()}).');
    }
    return b.toString();
  }

  static String _brief(Issue i) => '${i.file}: ${i.message}';
  static String _id() => DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  static String _short(String s) => s.length > 70 ? '${s.substring(0, 70)}...' : s;
}
