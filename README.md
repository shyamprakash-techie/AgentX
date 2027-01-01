# AgentX — Android App

> **PLAN. EXECUTE. VERIFY. ADAPT.**
> From AI-generated plans to verified task execution — right on your Android phone.

## Download APK (v1.4.0)

Tap here to download **`AgentX.apk`** (`v1.4.0`, `versionCode 6`, Android 7.0+ / API 24–36) directly to your Android phone:

- **[Download AgentX.apk (v1.4.0)](https://github.com/shyamprakash-techie/AgentX/raw/refs/heads/download/AgentX.apk)**
- Release page: [AgentX v1.4.0](https://github.com/shyamprakash-techie/AgentX/releases/tag/v1.4.0)

> Tip: When installing a sideloaded college project build, allow *"Install unknown apps"* for your browser/Files app if prompted, and tap **Install anyway** if Google Play Protect asks.

## What's New in v1.4.0

- **Rebuilt Exact Notification System:** Fresh high-importance channel (`agentx_reminders_v2`, sound, vibration, lights, public lockscreen visibility), `AlarmManager.setAlarmClock` for exact-second delivery even in deep Doze, `BootReceiver` to reschedule pending alerts after reboots/updates, `In 1 min` & `In 5 min` quick presets, instant alarm scheduling with background copy refinement, and **Enable Task Reminders?** prompt for both fresh installs and upgrades. Removed the `Test Alert` button from **Settings → Notifications** (kept **Allow Alerts** and **Allow Exact-Time Alarms**).
- **Bottom-Middle Voice Command Button:** Crisp circular matte-emerald mic icon positioned bottom-middle just left of **New Goal** on Missions (and bottom-right on other tabs) to execute spoken instructions automatically across the whole app.
- **Detailed Action Guide on Every Task Tap:** Tapping any task shows an **`Action Guide & Resources`** card (**WHAT TO DO**, **WHERE TO GO / RESOURCES**, **TYPICAL COST & TIME**, **QUICK TIP**), cached per task with smart offline guides for travel/flights, stays/trips, appointments, study/exams, and general tasks.
- **Instant Swipe-Left Delete:** Swiping left deletes a task immediately with an **Undo** snackbar (no dialog); **long-press** and three-dots → **Delete task** still ask for confirmation. Swiping right completes/reopens without triggering outer tab swiping.
- **Faster AI Responses:** Prioritizes `gemini-2.5-flash-lite`, caches the working model in memory, and eliminates the extra `/v1beta/models` round-trip from normal calls.
- **Clean Fresh Start & Help Assistant:** Starts empty with no preloaded *Python Exam Prep* mission, **Clear All Missions** warning dialog, **AgentX Help Assistant** (top-right `?` on Missions and in Settings), and **Save to Google Drive** export alongside local daily backup and Android Auto Backup.

## Core Features

- **Dark & Light Theme Toggle:** Strictly **Dark** (pure black OLED + matte emerald) and **Light** mode in **Settings**
- **Adaptive Productivity Insights:** Live completion rate, peak focus window, strongest task type, and coaching on **Activity**
- **A4 PDF Report Export & Calendar Integration:** Styled mission PDF export and **Add to calendar** on every task
- **Direct API Key Setup Link:** **Get your Gemini API key** link directly below **Test Connection** inside Settings

## Build From Source

Requires Flutter 3.24+ and Android SDK 36.

```bash
flutter pub get
flutter test
flutter build apk --release
```

Output: `build/app/outputs/flutter-apk/app-release.apk`
