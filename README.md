# Aura AI

Chat, research and **build real Android apps from your phone**. Aura is a Flutter app:

- **Providers** - NVIDIA NIM, Google Gemini, OpenRouter, plus any OpenAI-compatible custom endpoint. Models are fetched live (new model names appear on their own), every model is selectable, and you can also type any model ID by hand. Add as many custom endpoints as you like.
- **Chat vs. build** - normal conversation stays conversation. Ask for an app and Aura announces it, lists what it understood, streams the code into copy-boxes, and can export a `.zip`.
- **GitHub Actions APK builds** - with your GitHub token Aura creates a repo, pushes the code, watches the Actions run, and hands you the APK download link. A failed build is read back by the AI and fixed automatically (up to 3 tries).
- **Cursed-technique animations** - blue / red / hollow purple and dismantle / cleave / shrine style effects on the home screen, while the AI is thinking and when an APK build succeeds.
- **Agent features** - persistent memory you can edit, plan mode, stop button, checkpoints with rewind, `/context` token inspector, auto-compaction, tappable question cards and task checklists, slash commands. See `docs/BLUEPRINT_STATUS.md`.
- **Live research** - toggle the globe in the composer to ground answers in fresh web results with sources.
- **Background work** - jobs run in a foreground service isolate, so chats and builds keep going after you swipe the app away; history is stored on disk.
- **Aura CLI hub** - browse the [CLI-Anything](https://github.com/HKUDS/CLI-Anything) registry and run any CLI on a GitHub Actions runner from your phone.

UI language is inspired by the Craft Anything design system (dark canvas/card/field surfaces, 4-6-8 radii, one blue accent); no code was copied.

## Get the APK
Every push builds `AuraAI.apk` via GitHub Actions - see the **Releases** page (or the workflow's artifacts).

## First run
1. Settings -> paste an API key for NVIDIA / Gemini / OpenRouter (or add a custom endpoint) -> *Load models*.
2. Settings -> GitHub: classic token with `repo` + `workflow` scopes -> *Verify*.
3. Pick a model in the composer and start chatting. Say *"ek todo app bana do"* to build.

## Develop
```
flutter pub get
flutter test
flutter run
```
