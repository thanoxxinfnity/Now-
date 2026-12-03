import 'package:material_ui/material_ui.dart';
import '../theme.dart';
import 'scope.dart';
import 'widgets.dart';

/// Persistent memory the AI learned (or you added) plus global project instructions (AURA.md).
class MemoryScreen extends StatefulWidget {
  const MemoryScreen({super.key});
  @override
  State<MemoryScreen> createState() => _MemoryScreenState();
}

class _MemoryScreenState extends State<MemoryScreen> {
  final _add = TextEditingController();
  late final TextEditingController _instr = TextEditingController(text: AppScope.read(context).settings.systemExtra);

  @override
  void dispose() {
    _add.dispose();
    _instr.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Tk.canvas,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: MIconBtn(Icons.arrow_back_rounded, color: Tk.text, onTap: () => Navigator.pop(context)),
        title: Text('Memory', style: ts(19, w: 600)),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 40), children: [
        const Caption('Project instructions (AURA.md)'),
        Text('Always applied to every chat. Example: "Reply in Hinglish. Prefer dark UIs."', style: ts(12.5, color: Tk.faint)),
        const SizedBox(height: 8),
        TextField(
          controller: _instr,
          minLines: 3,
          maxLines: 8,
          style: ts(14.5),
          onChanged: (v) {
            app.settings.systemExtra = v;
            app.saveSettings();
          },
          decoration: _dec('Instructions for the AI'),
        ),
        const Caption('What Aura remembers'),
        Text('Aura saves lasting facts it learns about you. Delete anything and it is forgotten.', style: ts(12.5, color: Tk.faint)),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: TextField(controller: _add, style: ts(14.5), decoration: _dec('Add a memory'))),
          const SizedBox(width: 8),
          MBtn('Add', icon: Icons.add_rounded, onTap: () {
            if (_add.text.trim().isEmpty) return;
            app.addMemory(_add.text);
            _add.clear();
          }),
        ]),
        const SizedBox(height: 10),
        if (app.memory.isEmpty)
          Padding(padding: const EdgeInsets.all(24), child: Center(child: Text('Nothing remembered yet.', style: ts(14, color: Tk.faint))))
        else
          for (var i = 0; i < app.memory.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: MCard(
                padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
                child: Row(children: [
                  Expanded(child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(app.memory[i], style: ts(14.5)))),
                  MIconBtn(Icons.delete_outline, color: Tk.danger, onTap: () => app.forgetMemory(i)),
                ]),
              ),
            ),
      ]),
    );
  }

  InputDecoration _dec(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: ts(14, color: Tk.faint),
        isDense: true,
        filled: true,
        fillColor: Tk.field,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(Tk.r), borderSide: const BorderSide(color: Tk.border)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(Tk.r), borderSide: const BorderSide(color: Tk.border)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(Tk.r), borderSide: const BorderSide(color: Tk.accent)),
      );
}
