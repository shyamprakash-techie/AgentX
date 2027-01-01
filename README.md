# AgentX — Android App

> **PLAN. EXECUTE. VERIFY. ADAPT.**
> From AI-generated plans to verified task execution — right on your Android phone.

## Download APK (v1.2.0)

Tap here to download **`AgentX.apk`** (`v1.2.0`, `versionCode 3`, Android 7.0+ / API 24–36) directly to your Android phone:

- **[Download AgentX.apk (v1.2.0)](https://github.com/shyamprakash-techie/AgentX/raw/refs/heads/download/AgentX.apk)**
- Release page: [AgentX v1.2.0](https://github.com/shyamprakash-techie/AgentX/releases/tag/v1.2.0)

> Tip: When installing a sideloaded college project build, allow *"Install unknown apps"* for your browser/Files app if prompted, and tap **Install anyway** if Google Play Protect asks.

## Key Features

- **5-Stage Execution Loop:** `UNDERSTAND → PLAN → EXECUTE → VERIFY → ADAPT`
- **Mission Control Dashboard:** Animated progress ring, preloaded *"Python Exam Prep Sprint"* demo, mission creation bottom sheet with 4 instant presets
- **Verified Tool Execution:** 6 modular tools producing real artifacts:
  - `create_study_schedule()` — time-blocked study & sprint plans
  - `save_notes_summary()` — revision cheat-sheets with code blocks & native Share
  - `create_task_checklist()` — interactive checkable checklists (state persisted on device)
  - `schedule_reminder()` — RFC-5545 `.ics` export + **Add to Android Calendar** native intent
  - `generate_practice_quiz()` — interactive MCQ self-test with instant grading & explanations
  - `compile_mission_report()` — shareable markdown readiness pack
- **Controlled Failure Recovery:** Tap **Simulate Fail** to watch Verification block false completion, then tap **Adapt & Retry** (or **Fell Behind** to compress remaining tasks into a Catch-Up plan)
- **Live Execution Log:** Filterable audit trail across every stage with durations and timestamps
- **Offline-First + Optional Gemini API:** Works 100% offline with the built-in Smart Local Planner; optionally add a `GEMINI_API_KEY` in the **System** tab for live Gemini 2.0 Flash planning
- **Persistent On-Device Storage:** Missions, tasks, logs, checklist ticks, and quiz answers persist across app restarts via a native Kotlin `MethodChannel`

## Build From Source

Requires Flutter 3.24+ and Android SDK 36.

```bash
flutter pub get
flutter test
flutter build apk --release
```

Output: `build/app/outputs/flutter-apk/app-release.apk`
