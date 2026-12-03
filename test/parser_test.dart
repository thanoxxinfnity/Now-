import 'package:flutter_test/flutter_test.dart';
import 'package:mugen_ai/parser.dart';

void main() {
  test('plain chat has no project', () {
    final p = parseMessage('Hello **world**');
    expect(p.project, isNull);
    expect(p.before, 'Hello **world**');
  });

  test('streaming project block is parsed incrementally', () {
    const raw = 'Bana raha hoon\n<aura-project name="todo" title="Todo App">\n<file path="pubspec.yaml">\nname: todo\n</file>\n<file path="lib/main.dart">\nvoid main(){';
    final p = parseMessage(raw);
    expect(p.project, isNotNull);
    expect(p.project!.complete, isFalse);
    expect(p.project!.files.keys, ['pubspec.yaml', 'lib/main.dart']);
    expect(p.project!.openFile, 'lib/main.dart');
    expect(p.before.trim(), 'Bana raha hoon');
  });

  test('complete block with fences and trailing text', () {
    const raw = 'x\n<aura-project name="a" title="A">\n<file path="lib/main.dart">\n```dart\nvoid main() {}\n```\n</file>\n</aura-project>\nDone';
    final p = parseMessage(raw);
    expect(p.project!.complete, isTrue);
    expect(p.project!.files['lib/main.dart'], 'void main() {}\n');
    expect(p.after.trim(), 'Done');
  });

  test('half typed tag is hidden', () {
    expect(parseMessage('ok <aura-proj').before, 'ok ');
  });

  test('names', () {
    expect(sanitizeRepoName('My Cool App!'), 'my-cool-app');
    expect(dartPackageName('3d-game'), 'app_3d_game');
  });

  test('side tags are extracted and hidden', () {
    const raw = 'Hi <aura-memory>likes dark UIs</aura-memory>\n<aura-ask question="Style?"><option>Dark</option><option>Light</option></aura-ask>\n<aura-task state="done">Plan</aura-task><aura-task state="todo">Code</aura-task> end <aura-ta';
    final e = extractExtras(raw);
    expect(e.memories, ['likes dark UIs']);
    expect(e.asks.single.options, ['Dark', 'Light']);
    expect(e.tasks.map((t) => t.state), ['done', 'todo']);
    expect(e.text.contains('<aura'), isFalse);
    expect(e.text.trim().startsWith('Hi'), isTrue);
  });

  test('project block is not swallowed by the side-tag filter', () {
    const raw = 'x <aura-project name="a" title="A"><file path="lib/main.dart">void main(){}';
    expect(extractExtras(raw).text.contains('<aura-project'), isTrue);
  });
}
