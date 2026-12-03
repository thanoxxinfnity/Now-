# Aura AI — Master Feature & Architecture Blueprint

> **Purpose:** Complete, granular, production-ready feature specification for **Aura AI**, unifying autonomous local/cloud coding-agent harness capabilities with proactive personal-OS, cloud-computer execution, and multi-agent project orchestration. All overlapping capabilities have been merged into single unified modules.

---

## 1. Core Agentic Execution Loop & Intelligence Engine

### 1.1 Three-Phase Adaptive Agentic Loop
- **Gather Context → Take Action → Verify Results:** Continuous loop where the model dynamically decides whether a prompt needs read-only exploration, multi-file edits, shell execution, web automation, or test verification.
- **Self-Correction & Chaining:** Automatically chains dozens of tool calls in sequence, inspects tool outputs/errors, and course-corrects without restarting.
- **Live Interrupt & Mid-Turn Steering:**
  - **Instant Cancel (`Esc`):** Immediately aborts the currently running tool call and pauses for user direction.
  - **Mid-Turn Message Queuing:** User can type and queue a correction while tools are running; the agent reads queued messages as soon as the active tool batch resolves within the same turn and adjusts its plan.
- **Multi-Model Routing & Effort Control:**
  - Switchable model tiers (fast/lightweight for triage & sub-tasks, balanced for daily coding/errands, high-reasoning for architecture/audits).
  - Per-session and per-subagent `effort` and `model` overrides, plus `PreModelSwitch` / `PostModelSwitch` lifecycle hooks and automatic fallback handling.
  - **Server-Side Advisor Tool:** Optional secondary high-reasoning advisor model invoked mid-session for complex architectural decisions.
- **Prompt Caching & Cost Optimization:** Built-in prompt caching across long system prompts, project instructions, and conversation prefixes, paired with a **Real-Time Cost & Token Ledger** visible per chat/session.

---

## 2. Unified Built-In Toolset (Local + Cloud + Code Intelligence)

### 2.1 File System & Code Editing Tools
- **Read:** Read files with line-range pagination, inspect images/PDFs/notebooks, and track external disk modifications (auto-notifies agent if a file changed on disk after it was read).
- **Surgical Edit / MultiEdit / Write:** Exact diff-based search-and-replace editing, multi-hunk atomic edits, new file creation, renaming, and Jupyter notebook cell editing.
- **Search (Glob & Grep):** Fast pattern-based file discovery (`Glob`) and regex/ripgrep content searching (`Grep`) across entire repositories.
- **Additional Working Directories (`--add-dir` / `/add-dir`):** Dynamically grant file read/edit access to external directories outside the primary workspace root.

### 2.2 Execution & Environment Tools
- **Shell Execution (Bash / PowerShell / Monitor):** Run build tools, linters, package managers, test suites, git commands, local servers, and background monitors.
- **Git State Awareness:** Native awareness of current branch, uncommitted diffs, stash, and recent commit history.
- **Code Intelligence (LSP Integration):**
  - Jump to symbol definitions and find all references across the codebase.
  - Inspect inferred types, list document/workspace symbols, and trace call hierarchies.
  - Automatic post-edit diagnostics (surface type errors and compiler warnings immediately after every edit).

### 2.3 Web & Cloud Computer Execution ("Aura Handoff" Engine)
- **Web Search & Static Fetch:** Built-in web search and documentation/URL fetching with per-domain permission allowlists.
- **Parallel Cloud Browser Sessions (Up to 6 Concurrent):**
  - Spins up isolated cloud browser instances to execute multi-step real-world tasks (booking flights/tickets, ordering groceries/food, renewing registrations, canceling subscriptions, filing returns/claims, comparing quotes, scraping forms).
  - **Visible Mini-Window (Transparent Execution):** Users can watch the cloud browser work live in a compact embedded viewport—never a black box—and take over manually when needed.
  - **Custom Computer-Use Action Model:** Purpose-built DOM + vision clicking, scrolling, form-filling, and multi-site navigation.
  - **Encrypted Credential & Payment Vault:** Passwords, logins, and payment details are encrypted in storage and in transit; never exposed in plain chat text.
- **Hybrid API + MCP + Browser Routing:** Uses direct OAuth/REST APIs first (Gmail, Google Calendar, Google Docs, Microsoft Outlook, Slack), MCP servers for structured databases/local tools, and falls back to the Cloud Browser when no API exists.

### 2.4 Orchestration & Interaction Tools
- **Structured User Clarification (`AskUserQuestion`):** Interactive bounded multiple-choice cards for resolving ambiguities without breaking flow.
- **Task Tracking Tools (`TaskCreate`, `TaskGet`, `TaskList`, `TaskUpdate`):** Persistent structured task checklists shared across main agents and teammates.
- **Inter-Agent Messaging (`SendMessage`):** Direct peer-to-peer messaging between named subagents, team members, and parallel sessions.
- **Deferred Tool Search (`ToolSearch`):** Loads external/MCP tool schemas on demand so unused tools consume zero context tokens at startup.

---

## 3. Unified Memory, Context & Project Record System

*(Merged across personal assistant memory, project instruction files, and shared agent handoff records)*

### 3.1 Layered Instruction & Memory Hierarchy
- **Project Instructions (`AURA.md` / `AGENTS.md` / `.aura/rules/*.md`):**
  - Hierarchical markdown rules (organization/global, project root, local override, and lazy-loaded subdirectory rules) automatically injected at session start or on demand.
  - `/init` command auto-scans a repository and generates a starter `AURA.md`.
- **Unified Persistent Auto-Memory (`MEMORY.md` + User Profile):**
  - Automatically learns and persists user preferences, coding conventions, personal context, and workflow patterns across sessions.
  - **Inspectable & Forgettable:** Users can view, edit, or explicitly tell Aura AI to forget any memory item at any time.
  - **Reviewable Agent Memory Queue:** Decisions and state changes proposed by coding agents wait in an Accept/Reject review queue before entering the shared project brief.
  - **Context Cap Guard:** Loads the top priority memory budget (e.g., first 200 lines / 25KB) at session start to prevent context bloat.

### 3.2 Auto-Drafted Handoff & Decision Record (`.aura/HANDOFF.md` & `.aura/DECISIONS.md`)
- **"Nothing Ends Without a Note":** When a session stops or goes idle, Aura AI automatically drafts a concise structured handoff from what actually happened (current phase, next action, blockers, modified files).
- **Decision & "Do Not Retry" Log:** Stores *why* architectural choices were made and tracks rejected approaches so future sessions or teammates never repeat failed paths.
- **Mid-Edit Decision Guard:** Checks active architectural decisions before allowing an agent to overwrite or contradict locked project rules.
- **One-Link Project Handoff:** Shareable brief link (or repo-committed `.aura/` markdown files) containing current state, active decisions, and open questions for human teammates or another AI tool.

### 3.3 Context Window Management & Smart Compaction
- **Context Inspector (`/context`):** Visual breakdown showing exact token usage across system prompt, `AURA.md`, memory, skills, MCP tools, files, and messages.
- **Auto-Compaction & Custom Focus (`/compact [focus]`):**
  - Automatically summarizes older turns as the context window approaches its threshold (`--autocompact`).
  - Supports `"Compact Instructions"` inside `AURA.md` to pin critical rules during summarization.
  - **Thrashing Protection:** Detects if a single massive file/output immediately refills the context after compaction and halts with a clear recovery prompt instead of infinite looping.

---

## 4. Checkpoints, Rewind & Session Continuity

### 4.1 Automatic File Checkpoints & Rewind
- **Per-Prompt File Snapshots:** Every user prompt automatically creates a restore point for all files edited by Aura's file tools (retains up to 100 recent checkpoints per session, stored alongside the conversation).
- **Instant Rewind (`/rewind`, `/undo`, or `Esc` twice):**
  - Restore code files only, conversation only, or both code + conversation to any prior checkpoint.
  - **Rewind & Summarize:** Rewind to a point and summarize the discarded branch to keep learnings without context clutter.
  - *Scope transparency:* Clearly notes that external shell/API/database side effects and symlinked files are not rolled back by file checkpoints.

### 4.2 Session Lifecycle, Branching & Locking
- **Local JSONL Transcripts:** Every message, tool call, and result is saved locally for instant audit, replay, and recovery.
- **Resume & Fork:**
  - `aura --continue` / `--resume` (`/resume` picker with worktree/project filters) continues an existing session ID.
  - `--fork-session` / `/branch` clones conversation history into a brand-new session ID without mutating the original.
- **Git Worktree Isolation (`--worktree` / `isolation: "worktree"`):** Run multiple parallel agent sessions on separate git branches in isolated directories simultaneously.
- **Session-to-Project Locking:** Prevents an agent working on Project A from accidentally reading or writing files in Project B without an explicit user switch; logs any blocked cross-project attempts.

---

## 5. Multi-Agent Orchestration: Subagents & Agent Teams

### 5.1 Isolated Subagents
- **Dedicated Context Windows:** Offload research, test runs, or isolated edits so intermediate tool spam never pollutes the main conversation; only the final summary returns.
- **Granular Subagent Configuration (`--agents` JSON or Markdown frontmatter):**
  - `description`, custom `prompt`, `tools` allowlist, `disallowedTools` denylist (supports `mcp__server__*` wildcards).
  - Per-subagent `model`, `effort`, `maxTurns`, `autoCompactWindow`, `permissionMode`, `skills` (preloaded), `mcpServers`, `hooks`, `memory` (`user` | `project` | `local`), `background` (async), and `isolation` (`worktree`).
- **Subagent Forking:** Option to spawn a subagent with a copy of the parent conversation or from a clean slate.

### 5.2 Coordinated Agent Teams
- **Peer-to-Peer Teammate Collaboration:** Multiple independent agent instances work in parallel (e.g., frontend, backend, reviewer, researcher), claim tasks from a shared task board, challenge each other's findings, and message each other directly.
- **Display Modes:** Supports both **In-Process** teammates (listed in an interactive agent panel below the prompt) and **Split-Pane** terminal/UI teammates.
- **Kanban Session Board:** Visual project board where every active session or teammate appears as a trackable card with status, cost, and blockers.

---

## 6. Proactive Personal OS, UI Surfaces & Micro-Apps

### 6.1 Home Dashboard & Live Atmospheric Canvas
- **Dynamic Environmental Background:** Real-time sky/atmospheric UI simulation driven by 12+ live signals (local weather, time of day, ambient conditions).
- **Visual-First Concise Responses:** Prioritizes crisp 1–2 line summaries, charts, cards, and interactive widgets over long walls of text.

### 6.2 One-Tap Action Buttons
- **Notification-to-Execution:** Scans incoming emails, calendar invites, alerts, and bills, distilling each into a one-line summary with a single-tap **Action Button** (e.g., *"Pay Invoice"*, *"RSVP Yes"*, *"Cancel Renewal"*, *"Approve Expense"*, *"Review Claim"*).
- **End-to-End Execution:** Tapping the button triggers the Aura Handoff engine or API workflow to complete the task start-to-finish.

### 6.3 Custom Prompt-Generated Mini-Apps ("Panels")
- **Zero-Code Widget Builder:** Users describe a tool in natural language (e.g., *"workout tracker"*, *"media player"*, *"expense splitter"*, *"habit streak"*) and Aura generates an interactive micro-app (**Panel**) embedded directly inside Home/chat.
- **Live Data Feeds & Conversational Drill-Down:** Panels connect to external services (Spotify, Strava, Netflix, Venmo, school/work portals, custom APIs) and let users ask follow-up questions directly against the Panel's live data.

### 6.4 Proactive & Predictive Planning
- **Anticipatory Follow-Through:** Looks one step ahead—e.g., when booking a movie or flight, automatically checks parking availability, adds calendar blocks, spots conflicting events, and surfaces the entry QR code right before the event.
- **Subscription & Anomaly Spotter:** Monitors recurring charges and inbox receipts to flag upcoming renewals or return deadlines before they expire.
- **Scheduled & Recurring Tasks:** Cron/interval-based autonomous runs for daily briefings, inbox triage, price/web monitors, and automated repo checks.

### 6.5 Isolated Topic "Projects"
- **Dedicated Long-Term Workspaces:** Separate from the main continuous chat stream; each Project isolates its own conversation threads, uploaded PDFs/documents, Panels, and scoped memory (e.g., *Job Search*, *App Launch*, *Trip Planning*).

---

## 7. Security, Permissions, Guardrails & Sandboxing

### 7.1 Tiered Permission Modes (`Shift+Tab` Cycle)
- **Auto Mode (Classifier-Backed):** Background safety classifier evaluates tool calls in real time—auto-approves safe actions and blocks risky ones without constant popups.
- **Manual Mode:** Prompts before every file edit, shell command, or external web action.
- **Accept Edits Mode:** Auto-approves file edits and safe filesystem commands (`mkdir`, `mv`) while still asking for non-read-only shell/network actions.
- **Plan Mode:** Strictly read-only exploration; researches and proposes a structured plan without modifying any source files.
- **Bypass Mode (`--allow-dangerously-skip-permissions`):** Optional opt-in for isolated CI/container environments.

### 7.2 Granular Rule Engine & Policy Governance
- **Pattern-Based Allow / Ask / Deny Rules:** e.g., `Bash(git status)`, `Bash(git diff *)`, `WebFetch(domain:docs.example.com)`, `mcp__server__tool`.
- **"Yes, and Don't Ask Again" Persistence:** Saves repo-scoped approvals to `.aura/settings.local.json` (shared across worktrees) and supports organization-wide managed policies.

### 7.3 OS-Level Shell Sandbox (`/sandbox`)
- **Filesystem & Network Isolation:** Enforces OS-level boundaries (macOS Seatbelt / Linux namespaces / WSL2) around shell commands and child processes—restricting which directories can be written and which network domains can be reached.
- **Auto-Allow Inside Sandbox:** Sandboxed commands can run seamlessly without repetitive prompts while unsandboxed or blocked hosts remain protected.

---

## 8. Deterministic Lifecycle Hooks & Extensibility

### 8.1 Full Event-Driven Hook System
Supports shell command hooks, HTTP webhook hooks (with URL & env-var allowlists), prompt-evaluated hooks, and agent-evaluated hooks across 30+ lifecycle events:
- **Session & Setup:** `SessionStart` (`startup|resume|clear|compact|fork`), `SessionEnd`, `Setup` (`init|maintenance`).
- **Prompt & Display:** `UserPromptSubmit`, `UserPromptExpansion`, `MessageDisplay`, `Notification`.
- **Tool Execution & Permissions:** `PreToolUse` (can block or modify tool input), `PostToolUse`, `PostToolUseFailure`, `PostToolBatch`, `PermissionRequest`, `PermissionDenied` (supports `retry: true`).
- **Context, Model & Config:** `PreCompact`, `PostCompact`, `PreModelSwitch`, `PostModelSwitch`, `InstructionsLoaded`, `ConfigChange`.
- **Workspace & Files:** `CwdChanged` (for `direnv`/env switching), `DirectoryAdded`, `FileChanged` (watched files), `WorktreeCreate`, `WorktreeRemove`.
- **Orchestration & MCP:** `SubagentStart`, `SubagentStop`, `TeammateIdle`, `TaskCreated`, `TaskCompleted`, `Elicitation`, `ElicitationResult`, `Stop`, `StopFailure`.

### 8.2 Skills, Plugins & MCP Architecture
- **On-Demand Skills (`SKILL.md`):** Modular instruction + script packages. Only lightweight descriptions load at startup; full instructions load when triggered (or kept hidden via `disable-model-invocation: true` for manual `/skill` invocation).
- **Model Context Protocol (MCP):** Universal client-server connector for databases, APIs, local tools, and external SaaS apps, including interactive **MCP Elicitation** (mid-tool user input prompts).
- **Plugins & Marketplaces:** Bundle skills, hooks, subagents, and MCP servers into installable, shareable packages.

---

## 9. Multi-Platform Interfaces, Voice & DevOps Automation

### 9.1 Unified Cross-Device Cockpit & Environments
- **Local Terminal & Desktop Cockpit:** Single-window workspace combining chat stream, embedded terminal, file tree, live browser preview, cost ledger, and session panel.
- **Voice-First Loop:** Local speech-to-text (STT) + voice command dispatch into active coding sessions or personal tasks without touching the keyboard.
- **Web, iOS & Android Apps:** Full feature parity across mobile and desktop, including push notifications with 1-tap Action Buttons.
- **Cloud Execution & Remote Control:**
  - **Cloud VMs:** Offload heavy tasks or work on repositories not cloned locally.
  - **Remote Control:** Drive your local machine's terminal/files securely from a mobile or web UI.
- **IDE & Browser Extensions:** Native VS Code & JetBrains IDE integrations (inline diffs, diagnostics, selection context) + Chrome extension for live tab interaction.

### 9.2 Automated Code Review, PR Stewardship & CI/CD
- **Automated PR & Code Review (`/ship`, `/steward`):** On-demand or CI-triggered code reviews, security vulnerability scans, automated PR creation/updates, and merge-readiness checks.
- **Headless / Non-Interactive Mode (`-p` / `--print`):** Scriptable CLI mode for CI/CD pipelines, GitHub Actions, and automated batch jobs with structured JSON output and custom system prompt injection.
- **Diagnostics & Setup Doctor (`/doctor`):** Self-healing diagnostic command that checks installation, auth, sandbox, MCP servers, and settings health.

---

## 10. Master Slash Commands & CLI Quick-Reference (For Aura AI)

| Command / Flag | Action |
| :--- | :--- |
| `/init` | Scan repo and generate starter `AURA.md` project instructions |
| `/doctor` | Run health check on environment, auth, MCP, and sandbox |
| `/model` | Switch active reasoning model mid-session |
| `/context` | Inspect token distribution across prompt, memory, tools, and history |
| `/compact [focus]` | Summarize conversation history with optional preservation focus |
| `/rewind` / `/undo` | Open checkpoint menu to restore files and/or conversation state |
| `/resume` / `--continue` | Resume a previous session across worktrees or projects |
| `/branch` / `--fork-session` | Fork current conversation into a new independent session ID |
| `/sandbox` | Enable/configure OS-level filesystem & network isolation |
| `/add-dir <path>` | Grant file access to additional directories mid-session |
| `/ship` / `/steward` | Run automated PR review, security scan, and ship workflow |
| `Shift+Tab` | Cycle permission modes (`Auto` → `Manual` → `Accept Edits` → `Plan`) |
| `Esc` / `Esc Esc` | Single `Esc` cancels active tool; double `Esc` opens Checkpoint Rewind |
| `-p` / `--print` | Run in headless non-interactive mode for scripts and CI/CD |
| `--worktree` | Launch session in an isolated git worktree branch |
| `--agents <json>` | Dynamically inject custom subagent definitions at startup |
