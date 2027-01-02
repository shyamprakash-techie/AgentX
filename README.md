# AgentX — Android App

> **PLAN. EXECUTE. VERIFY. ADAPT.**
> From AI-generated plans to verified task execution — right on your Android phone.

## Download APK (v1.4.2)

Tap here to download **`AgentX.apk`** (`v1.4.2`, `versionCode 8`, Android 7.0+ / API 24–36) directly to your Android phone:

- **[Download AgentX.apk (v1.4.2)](https://github.com/shyamprakash-techie/AgentX/raw/refs/heads/download/AgentX.apk)**
- Release page: [AgentX v1.4.2](https://github.com/shyamprakash-techie/AgentX/releases/tag/v1.4.2)

> Tip: When installing a sideloaded college project build, allow *"Install unknown apps"* for your browser/Files app if prompted, and tap **Install anyway** if Google Play Protect asks.

## What's New in v1.4.2

- **2 Interactive Home Screen Widgets (Theme-Aware):**
  - **AgentX Missions:** Minimal overview of up to 3 active missions with live progress `%`; tap any mission row to switch to it directly.
  - **AgentX Mission Tasks:** Focused view of one mission's progress bar and next 3 pending tasks; tap any task row to mark it **done directly from your home screen** (cancels its reminder alarm and syncs live on app resume), or tap **`Next ›`** to cycle missions.
- **Direct Notification Deep-Linking:** Tapping any scheduled task reminder notification opens AgentX straight to that mission and opens that exact task's **Action Guide & Resources** sheet.
- **True In-App Voice Assistant (NO Google Speech Services):** Native `MediaRecorder` captures AAC audio inside the app and sends it directly to **Gemini 3.5 Flash-Lite** — zero Google voice popup or dialog box. Shows a sleek inline **Listening...** bar with pulsing dots, timer, **Cancel**, and **Send**, returns a transcript + 1-line assistant reply, and answers questions conversationally.
- **Universal Anti-Clash Intent Priority:** Short in-app commands (*"change to light"*, *"switch to royal"*, *"settings"*, *"checklist"*, *"report"*, *"go back"*) and questions always beat `create_mission`; real goals (*"Book a flight to Goa in 3 days"*) still create missions.
- **4 Matte Themes (Balanced 2×2 Grid):** Keeps your exact original **Dark** (OLED Emerald) and **Light** (Sage White) modes untouched, plus **Royal** (dark midnight blue) and **Frost** (light royal porcelain).
- **Enhanced Existing Help Assistant:** Same familiar layout with richer step-by-step **Getting started**, **API key setup**, **Home widgets**, and **Voice assistant** guides plus a compact one-tap **Set up** shortcut when no API key is configured.
- **New Goal Crash Fix:** Added `4 days` to the Timeline dropdown so the **Exam prep** starter chip works smoothly.

## Core Features

- **Gemini 3.5 Flash-Lite & Clean Error Handling:** Fast primary model with automatic fallbacks and clear HTTP 404 / offline-fallback notices
- **On-Change & Hourly Auto-Backup + Restore-First Startup:** Updates `Downloads/AgentX/agentx_backup.json` within 2 seconds of changes and hourly in place; shows **Backup Found → Restore My Data** before asking your name on fresh installs; keeps `agentx_state.json` (including your Gemini API key) covered by Android Auto Backup while excluding plain-text keys from portable JSON files
- **Cleanly Organized Settings & Streamlined New Goal Sheet:** 4 grouped Settings sections, collapsible **Built-in Tools**, 1-tap starter chips, and collapsible **Personalize plan**
- **Detailed Action Guides, Swipes & A4 PDF Export:** Tap any task for `Action Guide & Resources`, swipe right to complete, instant swipe-left delete with **Undo**, and styled PDF mission reports

## Build From Source

Requires Flutter 3.24+ and Android SDK 36.

```bash
flutter pub get
flutter test
flutter build apk --release
```

Output: `build/app/outputs/flutter-apk/app-release.apk`
