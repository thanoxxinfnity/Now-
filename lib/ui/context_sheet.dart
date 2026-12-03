import 'package:material_ui/material_ui.dart';
import '../theme.dart';
import '../engine.dart';
import 'scope.dart';
import 'widgets.dart';

String fmtTok(int n) => n >= 1000 ? '${(n / 1000).toStringAsFixed(n >= 10000 ? 0 : 1)}k' : '$n';

int totalContext(Map<String, int> b) => b.values.fold(0, (a, v) => a + v);

void showContextSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Tk.card,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Tk.rXl))),
    builder: (_) => AppScope(state: AppScope.read(context), child: const _ContextSheet()),
  );
}

class _ContextSheet extends StatelessWidget {
  const _ContextSheet();
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final b = app.contextBreakdown();
    final total = totalContext(b);
    final c = app.current;
    const cols = [Tk.accent, Tk.violet, Tk.success, Tk.warn, Tk.red, Tk.accentInk];
    final entries = b.entries.toList();
    final limit = JobEngine.autoCompactTokens;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('Context', style: ts(19, w: 650))),
          Text('~${fmtTok(total)} tokens', style: ts(14, w: 600, color: Tk.accentInk)),
        ]),
        const SizedBox(height: 4),
        Text('Estimated (about 4 characters per token). History is compacted automatically above ~${fmtTok(limit)}.', style: ts(12.5, color: Tk.faint)),
        const SizedBox(height: 14),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(
            height: 12,
            child: Row(children: [
              for (var i = 0; i < entries.length; i++)
                if (entries[i].value > 0)
                  Expanded(flex: entries[i].value, child: Container(color: cols[i % cols.length])),
              if (total == 0) Expanded(child: Container(color: Tk.border)),
            ]),
          ),
        ),
        const SizedBox(height: 14),
        for (var i = 0; i < entries.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              Container(width: 10, height: 10, decoration: BoxDecoration(color: cols[i % cols.length], borderRadius: BorderRadius.circular(3))),
              const SizedBox(width: 10),
              Expanded(child: Text(entries[i].key, style: ts(14, color: Tk.dim))),
              Text(fmtTok(entries[i].value), style: ts(14, w: 600, mono: false)),
            ]),
          ),
        const Divider(color: Tk.border, height: 24),
        Row(children: [
          Expanded(child: Text('This chat so far', style: ts(14, color: Tk.dim))),
          Text('~${fmtTok(c?.usedIn ?? 0)} in / ${fmtTok(c?.usedOut ?? 0)} out', style: ts(14, w: 600)),
        ]),
        if ((c?.compacted ?? 0) > 0) ...[
          const SizedBox(height: 6),
          Text('${c!.compacted} earlier messages are summarised.', style: ts(12.5, color: Tk.faint)),
        ],
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: MBtn('Compact now', icon: Icons.compress_rounded, kind: BtnKind.primary, onTap: c == null || app.isRunning(c.id)
                ? null
                : () {
                    Navigator.pop(context);
                    app.compact();
                  }),
          ),
        ]),
      ]),
    );
  }
}
