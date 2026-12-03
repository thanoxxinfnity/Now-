# Aura AI - blueprint status

How `Aura_Ai_Master_Features.md` maps to the phone app today. "Done" means it is in the build and covered by a test or a CI run; nothing here has been tried on a real phone yet.

## Done
| Blueprint item | In the app |
| --- | --- |
| 1.1 Cancel a running turn (`Esc`) | Stop button in the composer (chat generation and build watching) |
| 1.1 Multi-model routing | Any provider / any model per message, custom endpoints, typed model IDs |
| 1.1 Token & cost ledger | Token chip in the top bar, `/context` sheet with estimated tokens in/out per chat (no prices) |
| 2.4 Structured clarification (`AskUserQuestion`) | `<aura-ask>` renders as a tappable multiple-choice card |
| 2.4 Task tracking | `<aura-task>` renders as a live checklist |
| 3.1 Persistent auto-memory | `<aura-memory>` facts saved to a file, shown and deletable in the Memory screen, injected into every prompt |
| 3.1 Project instructions (`AURA.md`) | Instructions editor in Memory, applied to every chat; also written into pushed projects as `AURA.md` |
| 3.2 Handoff & decision record | `.aura/HANDOFF.md` and `.aura/DECISIONS.md` are generated and pushed with every build |
| 3.3 Context inspector (`/context`) | Bar chart of system prompt / instructions / memory / summary / project files / messages |
| 3.3 Auto-compaction (`/compact`) | Older messages replaced by a model-written summary; automatic above ~24k tokens |
| 4.1 Checkpoints & rewind | Every prompt snapshots the project files; long-press a message -> Rewind or Edit and resend; `/rewind` |
| 7.1 Plan mode | Plan / Build toggle (and `/plan`, `/build`); plan mode never writes code |
| 9.2 CI/CD for the generated app | Push, build on GitHub Actions, failed-build log -> AI fix -> push again |
| Slash commands | `/context /compact /plan /build /memory /model /rewind /new /help` with suggestions while typing |

## Not built (needs a desktop, a server, or a large separate project)
Local file/bash/LSP tools, OS sandbox, git worktrees, hooks, MCP client, plugins/marketplaces, subagents and agent teams, kanban board, cloud browser sessions and credential vault, home dashboard / live atmospheric canvas, one-tap action buttons over email/calendar, prompt-generated Panels, scheduled tasks, voice input, IDE/Chrome extensions, mid-turn message queueing, isolated topic Projects.

Good next candidates for a phone: topic Projects (scoped memory and chats), scheduled tasks, voice input, an MCP client for remote servers, and mid-turn message queueing.
