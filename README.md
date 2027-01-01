# AgentX — Android App

> **PLAN. EXECUTE. VERIFY. ADAPT.**
> From AI-generated plans to verified task execution — right on your Android phone.

## Download APK (v1.3.0)

Tap here to download **`AgentX.apk`** (`v1.3.0`, `versionCode 4`, Android 7.0+ / API 24–36) directly to your Android phone:

- **[Download AgentX.apk (v1.3.0)](https://github.com/shyamprakash-techie/AgentX/raw/refs/heads/download/AgentX.apk)**
- Release page: [AgentX v1.3.0](https://github.com/shyamprakash-techie/AgentX/releases/tag/v1.3.0)

> Tip: When installing a sideloaded college project build, allow *"Install unknown apps"* for your browser/Files app if prompted, and tap **Install anyway** if Google Play Protect asks.

## What's New in v1.3.0

- **Swipe Gestures on Tasks:** Swipe **right** on any task to mark it completed (or pending), and swipe **left** to delete with confirmation and Undo
- **Automated Voice Goal Creation:** Tap the mic button beside **New Goal** to speak your goal, timeline, daily time, level, and focus and automatically generate a plan, or tap the mic icon inside the **New Goal** text box
- **Professional Task Reminder Notifications:** Set due times from any task's three-dots menu (`Due` / `Overdue` badges). Reminders use polished, calm, professional copy tailored via your API key (with personalized offline fallbacks), and automatically cancel when tasks are completed or deleted
- **Adaptive Productivity Insights:** New card on the **Activity** tab tracking completion rate, peak focus window, strongest task type, and tailored coaching — fed into future typed and voice plans
- **Richer New Goal Setup:** Collects timeline, daily time, current level, focus style, and optional notes or weak areas
- **Dark & Light Theme Toggle:** Switch strictly between pure black OLED matte emerald (**Dark**) and clean **Light** mode in **Settings**
- **Smooth Tab Swiping:** Swipe horizontally across **Missions**, **Execute**, **Activity**, and **Settings**
- **Backup & Restore:** Manual **Save Backup** (`Downloads/AgentX/agentx_backup.json`), one-tap **Restore** picker, automatic daily backup with a **Daily auto-backup** toggle, and Android Auto Backup enabled (API key excluded from portable backups)
- **Direct API Key Setup Link:** **Get your Gemini API key** link right below **Test Connection** inside the Settings API key dialog
- **Fixes:** Preloaded *Python Exam Prep* mission stays permanently deleted after restart, and fixed Activity log card border painting when swiping across tabs

## Build From Source

Requires Flutter 3.24+ and Android SDK 36.

```bash
flutter pub get
flutter test
flutter build apk --release
```

Output: `build/app/outputs/flutter-apk/app-release.apk`
