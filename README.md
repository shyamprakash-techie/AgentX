# AgentX — Android App

> **PLAN. EXECUTE. VERIFY. ADAPT.**
> From AI-generated plans to verified task execution — right on your Android phone.

## Download APK (v1.4.1)

Tap here to download **`AgentX.apk`** (`v1.4.1`, `versionCode 7`, Android 7.0+ / API 24–36) directly to your Android phone:

- **[Download AgentX.apk (v1.4.1)](https://github.com/shyamprakash-techie/AgentX/raw/refs/heads/download/AgentX.apk)**
- Release page: [AgentX v1.4.1](https://github.com/shyamprakash-techie/AgentX/releases/tag/v1.4.1)

> Tip: When installing a sideloaded college project build, allow *"Install unknown apps"* for your browser/Files app if prompted, and tap **Install anyway** if Google Play Protect asks.

## What's New in v1.4.1

- **Gemini 3.5 Flash-Lite:** Prioritizes `gemini-3.5-flash-lite` (with automatic fallback to `gemini-3.1-flash-lite`, `gemini-2.5-flash-lite`, and `gemini-3.6-flash`), removes deprecated `temperature` parameters, bumps output token headroom, and handles HTTP 404/network errors cleanly with offline fallback.
- **Animated Voice Orb & 29-Action Multi-Step Control:** Replaced the plain mic glyph with **`AgentXVoiceOrb`** — a matte-emerald living 5-bar waveform, rotating orbital arcs, and breathing pulse ring (with reduced-motion support). Controls 29 actions across missions, tasks, reminders, calendar, exports, navigation, themes, and settings — including chained multi-step instructions while keeping compound goals as one mission.
- **4 Matte Themes (Balanced 2×2 Grid):** Keeps the exact original **Dark** (OLED Emerald) and **Light** (Sage White) modes untouched, plus **Graphite** (Matte Copper) and **Dusk** (Obsidian Plum) — switchable via **Settings → Appearance** or voice.
- **Cleanly Organized Settings Tab:** Regrouped into 4 uncluttered sections (**Appearance**, **General**, **Backup & Restore**, **Support & Data**) with hairline dividers and collapsible **Built-in Tools**.
- **On-Change & Hourly Auto-Backup + Restore-First Startup:** Automatically updates `Downloads/AgentX/agentx_backup.json` within 2 seconds of any change and checks hourly in the background (`BackupReceiver`), overwriting in place to prevent duplicate files. Checks for a local backup **before** asking your name on fresh installs (**Backup Found → Restore My Data**), adds **Already used AgentX? Restore Backup** on the welcome screen, and keeps `agentx_state.json` (including your Gemini API key) backed up via Android Auto Backup while excluding plain-text keys from portable JSON files.
- **Streamlined New Goal Sheet:** Clean goal card, 1-tap starter chips, compact **Timeline | Daily time** bar, collapsible **Personalize plan**, and removed the presentation-only *Error recovery demo* dropdown.

## Core Features

- **Rebuilt Exact Notifications:** High-importance channel (`agentx_reminders_v2`), `AlarmManager.setAlarmClock`, `BootReceiver` rescheduling, professional tailored alerts, and **Add to calendar** on every task
- **Detailed Action Guides & Swipes:** Tap any task for `Action Guide & Resources`; swipe right to complete/reopen; instant swipe-left delete with **Undo**; long-press / three-dots delete with confirmation
- **Adaptive Productivity Insights & A4 PDF Export:** Completion analytics on **Activity** and styled mission PDF reports
- **Direct API Key Setup Link:** **Get your Gemini API key** link directly below **Test Connection** inside Settings

## Build From Source

Requires Flutter 3.24+ and Android SDK 36.

```bash
flutter pub get
flutter test
flutter build apk --release
```

Output: `build/app/outputs/flutter-apk/app-release.apk`
