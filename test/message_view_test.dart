import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mugen_ai/models.dart';
import 'package:mugen_ai/state.dart';
import 'package:mugen_ai/store.dart';
import 'package:mugen_ai/theme.dart';
import 'package:mugen_ai/ui/context_sheet.dart';
import 'package:mugen_ai/ui/message_view.dart';
import 'package:mugen_ai/ui/scope.dart';

void main() {
  testWidgets('assistant message renders project, tasks, ask card and memory chip', (t) async {
    final app = AppState();
    const text = 'Building it now.\n<aura-task state="done">Plan</aura-task><aura-task state="doing">Code</aura-task>\n'
        '<aura-ask question="Which style?"><option>Dark</option><option>Light</option></aura-ask>\n'
        '<aura-memory>prefers dark UIs</aura-memory>\n'
        '<aura-project name="todo" title="Todo"><file path="lib/main.dart">\nvoid main() {}\n</file></aura-project>\nTap Build APK.';
    final chat = Chat(id: 'c1', messages: [
      Msg(id: 'u1', role: 'user', text: 'make a todo app'),
      Msg(id: 'a1', role: 'assistant', text: text, model: 'm'),
    ], project: Project(name: 'todo', title: 'Todo', files: {'lib/main.dart': 'void main() {}\n'}));
    app.current = chat;
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: AppScope(
        state: app,
        child: Scaffold(
          body: ListView(children: [
            for (var i = 0; i < chat.messages.length; i++)
              MessageView(msg: chat.messages[i], last: i == 1, running: false),
          ]),
        ),
      ),
    ));
    await t.pump(const Duration(seconds: 2));
    expect(find.text('Which style?'), findsOneWidget);
    expect(find.text('Dark'), findsOneWidget);
    expect(find.text('Todo'), findsOneWidget);
    expect(find.textContaining('Saved to memory'), findsOneWidget);
    expect(find.text('Build APK'), findsOneWidget);
  });

  test('context breakdown counts files and messages', () {
    final app = AppState();
    app.current = Chat(id: 'c', messages: [Msg(id: 'u', role: 'user', text: 'x' * 400)], project: Project(name: 'p', title: 'P', files: {'a': 'y' * 800}));
    final b = app.contextBreakdown();
    expect(b['Messages'], 100);
    expect(b['Project files'], 200);
    expect(totalContext(b) > 300, isTrue);
  });

  test('rewind restores files and removes later messages', () {
    final app = AppState();
    final c = Chat(id: 'c', messages: [
      Msg(id: 'u1', role: 'user', text: 'first'),
      Msg(id: 'a1', role: 'assistant', text: 'ok'),
      Msg(id: 'u2', role: 'user', text: 'second'),
    ], project: Project(name: 'p', title: 'P', files: {'a': 'new'}));
    c.checkpoints['u2'] = {'a': 'old'};
    app.current = c;
    app.chats = ChatStore(Directory.systemTemp.createTempSync('aura').path);
    expect(app.rewindTo('u2'), 'second');
    expect(c.messages.length, 2);
    expect(c.project!.files['a'], 'old');
  });
}
