# AgentX — Android App

> **PLAN. EXECUTE. VERIFY. ADAPT.**
> From AI-generated plans to verified task execution — right on your Android phone.

## Download APK (v1.3.1)

Tap here to download **`AgentX.apk`** (`v1.3.1`, `versionCode 5`, Android 7.0+ / API 24–36) directly to your Android phone:

- **[Download AgentX.apk (v1.3.1)](https://github.com/shyamprakash-techie/AgentX/raw/refs/heads/download/AgentX.apk)**
- Release page: [AgentX v1.3.1](https://github.com/shyamprakash-techie/AgentX/releases/tag/v1.3.1)

> Tip: When installing a sideloaded college project build, allow *"Install unknown apps"* for your browser/Files app if prompted, and tap **Install anyway** if Google Play Protect asks.

## What's New in v1.3.1

- **Swipe Conflict Fixed in Execute:** Touching a task card now locks horizontal scrolling on the outer tab `PageView`, so swiping **right** reliably marks the task completed/pending and swiping **left** deletes it — swiping anywhere else smoothly switches tabs
- **Full Voice Command Automation:** Mic button placed right beside **New Goal** (and accessible across every tab) executes spoken instructions automatically — create a new goal, add/complete/delete tasks, set reminders, switch Dark/Light mode, jump tabs, save local or Google Drive backups, export PDF reports, or open Help
- **Notifications Upgraded & Fixed:** First-run **Enable Task Reminders?** dialog box asks for Android notification permission right after onboarding; crisp monochrome geometric X status icon (`ic_stat_agentx.xml`), matte emerald accent, exact-alarm scheduling with safe fallback, a **1-tap bell icon** on every task row, and a **Notifications** card in **Settings** with **Allow Alerts** and **Test Alert**
- **AgentX Help Assistant:** Top-right **`?`** button on **Missions** plus **Help Assistant** row in **Settings** with quick-topic chips, live Q&A when an API key is configured, and full built-in offline answers
- **Save to Google Drive Backup:** One-tap **Save to Google Drive** export in **Settings → Backup & Restore** (via `FileProvider`), keeping both local daily backup (`Downloads/AgentX/agentx_backup.json`) and Android Auto Backup enabled
- **Clean Fresh Start:** Removed the preloaded *Python Exam Prep* demo mission on first launch, and changed **Reset Demo Mission** to **Clear All Missions** (cancels scheduled alerts and keeps your name/theme)

## Core Features

- **Dark & Light Theme Toggle:** Strictly **Dark** (pure black OLED + matte emerald) and **Light** mode in **Settings**
- **Adaptive Productivity Insights:** Live completion rate, peak focus window, strongest task type, and coaching on **Activity** (also fed into future typed and voice plans)
- **Professional Reminder Copy & Calendar Integration:** Calm, executive-assistant-style task alerts (plus **Add to calendar** and `Due` / `Overdue` badges)
- **Richer New Goal Setup & A4 PDF Report Export:** Collects timeline, daily time, level, focus style, and notes; exports styled A4 PDF mission reports
- **Direct API Key Setup Link:** **Get your Gemini API key** link directly below **Test Connection** inside Settings

## Build From Source

Requires Flutter 3.24+ and Android SDK 36.

```bash
flutter pub get
flutter test
flutter build apk --release
```

Output: `build/app/outputs/flutter-apk/app-release.apk`
