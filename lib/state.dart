import 'dart:async';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'api.dart';
import 'background.dart';
import 'engine.dart';
import 'github.dart';
import 'models.dart';
import 'parser.dart';
import 'prompts.dart';
import 'store.dart';

class AppState extends ChangeNotifier with WidgetsBindingObserver {
  late ChatStore chats;
  final settings = SettingsStore();
  late String docsDir;
  bool ready = false;

  List<Chat> history = [];
  Chat? current;
  final Set<String> running = {};
  final Map<String, String> status = {};
  String? error;
  final Map<String, bool> fetching = {};
  final successTick = ValueNotifier<int>(0);
  final draft = ValueNotifier<String?>(null); // text to put back into the composer
  late MemoryStore memoryStore;
  List<String> memory = [];
  String newMode = 'build'; // mode for a chat that does not exist yet
  final Map<String, JobEngine> _local = {};

  Future<void> init() async {
    docsDir = (await getApplicationDocumentsDirectory()).path;
    chats = ChatStore(docsDir);
    memoryStore = MemoryStore(docsDir);
    memory = memoryStore.load();
    await settings.load();
    FlutterForegroundTask.addTaskDataCallback(_onData);
    WidgetsBinding.instance.addObserver(this);
    history = chats.all();
    ready = true;
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && ready) {
      _reloadFromDisk();
    }
  }

  void _reloadFromDisk() {
    history = chats.all();
    if (current != null) {
      final c = chats.load(current!.id);
      if (c != null) current = c;
    }
    notifyListeners();
  }

  // ------------------------------------------------------------ events
  void _onData(Object data) {
    Background.onData(data);
    if (data is! Map) return;
    handle(Map<String, dynamic>.from(data));
  }

  void handle(Map<String, dynamic> e) {
    final id = e['chatId'] as String?;
    switch (e['type']) {
      case 'delta':
        if (current?.id == id && current!.messages.isNotEmpty && current!.messages.last.role == 'assistant') {
          current!.messages.last.text += e['text'] as String;
          status.remove(id);
          notifyListeners();
        }
        break;
      case 'status':
        status[id!] = e['text'];
        notifyListeners();
        break;
      case 'chat':
        history = chats.all();
        if (current?.id == id) {
          final fresh = chats.load(id!);
          if (fresh != null) current = fresh;
        }
        notifyListeners();
        break;
      case 'memory':
        memory = memoryStore.load();
        notifyListeners();
        break;
      case 'success':
        successTick.value++;
        break;
      case 'error':
        if (id != null) running.remove(id);
        error = e['message'];
        _reloadFromDisk();
        break;
      case 'done':
        if (id != null) running.remove(id);
        status.remove(id);
        _reloadFromDisk();
        break;
    }
  }

  void clearError() {
    error = null;
    notifyListeners();
  }

  // ------------------------------------------------------------ chats
  void newChat() {
    current = null;
    notifyListeners();
  }

  void openChat(String id) {
    current = chats.load(id);
    notifyListeners();
  }

  void deleteChat(String id) {
    chats.delete(id);
    if (current?.id == id) current = null;
    history = chats.all();
    notifyListeners();
  }

  void renameChat(String id, String title) {
    final c = chats.load(id);
    if (c == null) return;
    c.title = title;
    chats.save(c);
    if (current?.id == id) current!.title = title;
    history = chats.all();
    notifyListeners();
  }

  // ------------------------------------------------------------ models
  ProviderConfig? get selProvider {
    for (final p in settings.providers) {
      if (p.id == settings.selProvider) return p;
    }
    return null;
  }

  ModelInfo? get selModel {
    final list = settings.models[settings.selProvider] ?? [];
    for (final m in list) {
      if (m.id == settings.selModel) return m;
    }
    // a model typed in by hand is not in the fetched list
    if (settings.selModel != null && settings.selProvider != null) {
      return ModelInfo(id: settings.selModel!, name: settings.selModel!, providerId: settings.selProvider!);
    }
    return null;
  }

  Future<void> selectModel(ModelInfo m) async {
    settings.selProvider = m.providerId;
    settings.selModel = m.id;
    await settings.save();
    notifyListeners();
  }

  Future<String?> refreshModels(ProviderConfig p) async {
    fetching[p.id] = true;
    notifyListeners();
    try {
      final list = await fetchModels(p);
      list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      settings.models[p.id] = list;
      await settings.save();
      return null;
    } catch (e) {
      return e.toString();
    } finally {
      fetching[p.id] = false;
      notifyListeners();
    }
  }

  Future<void> saveSettings() async {
    await settings.save();
    notifyListeners();
  }

  Future<String?> verifyGithub() async {
    try {
      settings.ghLogin = await GitHub(settings.ghToken.trim()).login();
      await settings.save();
      notifyListeners();
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  // ------------------------------------------------------------ sending
  JobSpec? _spec(String chatId, String kind, {Chat? chat}) {
    final p = selProvider;
    final m = selModel;
    if (p == null || m == null) return null;
    return JobSpec(
      chatId: chatId, kind: kind, provider: p, modelId: m.id,
      research: settings.research, systemExtra: settings.systemExtra,
      temperature: settings.temperature, ghToken: settings.ghToken.trim(),
      publicRepo: settings.publicRepo, autoFix: settings.autoFix, docsDir: docsDir,
      mode: chat?.mode ?? newMode,
    );
  }

  Future<void> _dispatch(JobSpec spec) async {
    running.add(spec.chatId);
    notifyListeners();
    try {
      if (settings.backgroundMode) {
        await Background.start(spec);
      } else {
        final eng = JobEngine(spec, handle, (a, b) {});
        _local[spec.chatId] = eng;
        unawaited(eng.run().whenComplete(() => _local.remove(spec.chatId)));
      }
    } catch (e) {
      running.remove(spec.chatId);
      error = 'Could not start background work: $e';
      notifyListeners();
    }
  }

  /// Returns false when no model is chosen yet (UI opens the picker).
  Future<bool> send(String text) async {
    final t = text.trim();
    if (t.isEmpty) return true;
    if (selModel == null || selProvider == null) return false;
    var c = current;
    if (c == null) {
      c = Chat(id: DateTime.now().microsecondsSinceEpoch.toRadixString(36));
      current = c;
    }
    if (current == c && c.messages.isEmpty) c.mode = newMode;
    final userId = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    // checkpoint: project files as they are before this prompt (rewind target)
    c.checkpoints[userId] = Map<String, String>.from(c.project?.files ?? {});
    if (c.checkpoints.length > 100) c.checkpoints.remove(c.checkpoints.keys.first);
    c.messages.add(Msg(id: userId, role: 'user', text: t));
    chats.save(c);
    history = chats.all();
    final spec = _spec(c.id, 'chat', chat: c)!;
    // placeholder so the UI shows the thinking state immediately
    c.messages.add(Msg(id: 'pending', role: 'assistant', text: '', model: spec.modelId));
    notifyListeners();
    if (settings.backgroundMode) await Background.requestPermissions();
    await _dispatch(spec);
    return true;
  }

  Future<void> pushBuild() async {
    final c = current;
    if (c == null || c.project == null) return;
    if (settings.ghToken.trim().isEmpty) {
      error = 'Add your GitHub token in Settings first.';
      notifyListeners();
      return;
    }
    final spec = _spec(c.id, 'push', chat: c);
    if (spec == null) return;
    c.project!.status = 'pushing';
    c.project!.attempts = 0;
    chats.save(c);
    notifyListeners();
    if (settings.backgroundMode) await Background.requestPermissions();
    await _dispatch(spec);
  }

  Future<void> fixWithAi() async {
    final c = current;
    if (c?.project?.log == null) return;
    final log = c!.project!.log!;
    await send('${JobEngine.fixMarker}${_fix(log)}');
  }

  String _fix(String log) => 'The GitHub Actions build of the app FAILED. End of the failing log:\n\n```\n$log\n```\n\nFind the cause and fix it. Reply with one short line, then a <aura-project> block with ONLY the changed files (complete content).';

  bool isRunning(String? id) => id != null && running.contains(id);

  // ------------------------------------------------------------ modes, stop, rewind, compact
  String get mode => current?.mode ?? newMode;

  void setMode(String m) {
    if (current == null || current!.messages.isEmpty) {
      newMode = m;
      current?.mode = m;
    } else {
      current!.mode = m;
      chats.save(current!);
    }
    notifyListeners();
  }

  /// Esc-equivalent: stops the running generation / build watcher.
  void stop() {
    final id = current?.id;
    if (id == null) return;
    if (settings.backgroundMode) {
      Background.cancel(id);
    } else {
      _local[id]?.cancel();
    }
  }

  /// Restores chat and project files to just before the given user message.
  /// Returns the text of that message (so it can be edited and resent), or null.
  String? rewindTo(String userMsgId) {
    final c = current;
    if (c == null || isRunning(c.id)) return null;
    final i = c.messages.indexWhere((m) => m.id == userMsgId);
    if (i < 0) return null;
    final text = c.messages[i].text;
    final snap = c.checkpoints[userMsgId];
    c.messages.removeRange(i, c.messages.length);
    // drop checkpoints of removed prompts
    c.checkpoints.removeWhere((k, _) => !c.messages.any((m) => m.id == k) && k != userMsgId);
    c.checkpoints.remove(userMsgId);
    if (snap != null) {
      if (snap.isEmpty) {
        c.project = null;
      } else if (c.project != null) {
        c.project!.files = Map<String, String>.from(snap);
        c.project!.status = 'idle';
        c.project!.steps = [];
      }
    }
    if (c.compacted > c.messages.length) {
      c.compacted = 0;
      c.summary = '';
    }
    chats.save(c);
    history = chats.all();
    notifyListeners();
    return text.startsWith(JobEngine.fixMarker) ? '' : text;
  }

  Future<void> compact() async {
    final c = current;
    if (c == null || c.messages.isEmpty) return;
    final spec = _spec(c.id, 'compact', chat: c);
    if (spec == null) return;
    await _dispatch(spec);
  }

  void forgetMemory(int i) {
    final all = memoryStore.load();
    if (i >= 0 && i < all.length) all.removeAt(i);
    memoryStore.save(all);
    memory = all;
    notifyListeners();
  }

  void addMemory(String t) {
    memoryStore.add(t);
    memory = memoryStore.load();
    notifyListeners();
  }

  /// Estimated token split of the current chat context (for the inspector).
  Map<String, int> contextBreakdown() {
    final c = current;
    final live = c == null ? <Msg>[] : c.messages.skip(c.compacted).where((m) => m.id != 'pending').toList();
    final files = c?.project?.files.values.fold<int>(0, (a, f) => a + estTokens(f)) ?? 0;
    return {
      'System prompt': estTokens(auraSystemPrompt),
      'Instructions (AURA.md)': estTokens(settings.systemExtra),
      'Memory': memory.fold<int>(0, (a, m) => a + estTokens(m)),
      'Summary': estTokens(c?.summary ?? ''),
      'Project files': files,
      'Messages': live.fold<int>(0, (a, m) => a + estTokens(m.text)),
    };
  }
}
