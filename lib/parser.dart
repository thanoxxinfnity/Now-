/// Parsed view of an assistant reply. The model emits a project like:
///
///   <aura-project name="todo_app" title="Todo App">
///   <file path="lib/main.dart">...</file>
///   </aura-project>
class ProjectBlock {
  final String name;
  final String title;
  final Map<String, String> files;
  final bool complete; // closing tag seen
  final String? openFile; // file currently being streamed
  ProjectBlock(this.name, this.title, this.files, this.complete, this.openFile);
}

class ParsedMsg {
  final String before;
  final ProjectBlock? project;
  final String after;
  ParsedMsg(this.before, this.project, this.after);
}

final _open = RegExp(r'<aura-project([^>]*)>');
final _attr = RegExp(r'(\w+)="([^"]*)"');

ParsedMsg parseMessage(String raw) {
  final m = _open.firstMatch(raw);
  if (m == null) {
    // hide a half-typed opening tag while streaming
    final cut = raw.lastIndexOf('<aura');
    if (cut >= 0 && !raw.substring(cut).contains('>')) return ParsedMsg(raw.substring(0, cut), null, '');
    return ParsedMsg(raw, null, '');
  }
  final attrs = {for (final a in _attr.allMatches(m.group(1)!)) a.group(1)!: a.group(2)!};
  final before = raw.substring(0, m.start);
  final endIdx = raw.indexOf('</aura-project>', m.end);
  final complete = endIdx >= 0;
  final body = complete ? raw.substring(m.end, endIdx) : raw.substring(m.end);
  final after = complete ? raw.substring(endIdx + '</aura-project>'.length) : '';

  final files = <String, String>{};
  String? openFile;
  var i = 0;
  final fileOpen = RegExp(r'<file\s+path="([^"]+)"\s*>');
  while (true) {
    final fm = fileOpen.firstMatch(body.substring(i));
    if (fm == null) break;
    final path = fm.group(1)!;
    final start = i + fm.end;
    final close = body.indexOf('</file>', start);
    if (close < 0) {
      files[path] = _clean(body.substring(start));
      openFile = path;
      break;
    }
    files[path] = _clean(body.substring(start, close));
    i = close + '</file>'.length;
  }
  return ParsedMsg(
    before,
    ProjectBlock(attrs['name'] ?? 'aura_app', attrs['title'] ?? attrs['name'] ?? 'App', files, complete, openFile),
    after,
  );
}

/// Strips a leading newline and an accidental markdown fence around file content.
String _clean(String s) {
  var t = s;
  if (t.startsWith('\n')) t = t.substring(1);
  final fence = RegExp(r'^\s*```[a-zA-Z]*\n');
  if (fence.hasMatch(t)) {
    t = t.replaceFirst(fence, '');
    final end = t.lastIndexOf('```');
    if (end >= 0) t = t.substring(0, end);
  }
  return t.trimRight().isEmpty ? t : '${t.trimRight()}\n';
}

String sanitizeRepoName(String s) {
  final r = s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9_-]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
  return r.isEmpty ? 'aura-app' : r;
}

String dartPackageName(String s) {
  var r = s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9_]+'), '_').replaceAll(RegExp(r'^_+|_+$'), '');
  if (r.isEmpty || RegExp(r'^[0-9]').hasMatch(r)) r = 'app_$r';
  return r;
}

class AskCard {
  final String question;
  final List<String> options;
  AskCard(this.question, this.options);
}

class TaskItem {
  final String state; // todo | doing | done
  final String text;
  TaskItem(this.state, this.text);
}

/// Side-channel tags the model can emit next to normal text:
///   <aura-memory>fact</aura-memory>              remember something about the user
///   <aura-ask question="..."><option>A</option>...</aura-ask>   multiple-choice question card
///   <aura-task state="done|doing|todo">text</aura-task>         checklist item
class Extras {
  final String text;
  final List<String> memories;
  final List<AskCard> asks;
  final List<TaskItem> tasks;
  Extras(this.text, this.memories, this.asks, this.tasks);
}

final _memRe = RegExp(r'<aura-memory>([\s\S]*?)</aura-memory>');
final _askRe = RegExp(r'<aura-ask\s+question="([^"]*)"\s*>([\s\S]*?)</aura-ask>');
final _optRe = RegExp(r'<option>([\s\S]*?)</option>');
final _taskRe = RegExp(r'<aura-task\s+state="(todo|doing|done)"\s*>([\s\S]*?)</aura-task>');

Extras extractExtras(String raw) {
  final mem = [for (final m in _memRe.allMatches(raw)) m.group(1)!.trim()].where((e) => e.isNotEmpty).toList();
  final asks = [
    for (final m in _askRe.allMatches(raw))
      AskCard(m.group(1)!.trim(), [for (final o in _optRe.allMatches(m.group(2)!)) o.group(1)!.trim()])
  ];
  final tasks = [for (final m in _taskRe.allMatches(raw)) TaskItem(m.group(1)!, m.group(2)!.trim())];
  var t = raw.replaceAll(_memRe, '').replaceAll(_askRe, '').replaceAll(_taskRe, '');
  // hide a tag that is still being streamed
  final cut = t.lastIndexOf('<aura-');
  if (cut >= 0 && !t.substring(cut).contains('</aura-') && !t.substring(cut).startsWith('<aura-project')) {
    t = t.substring(0, cut);
  }
  return Extras(t, mem, asks, tasks);
}

/// Rough token estimate (about 4 characters per token) used by the context inspector.
int estTokens(String s) => (s.length / 4).ceil();
