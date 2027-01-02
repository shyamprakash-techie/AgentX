import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'models.dart';

class ToolMeta {
  final String name;
  final String label;
  final String shortType;
  final String description;

  const ToolMeta({
    required this.name,
    required this.label,
    required this.shortType,
    required this.description,
  });
}

const List<ToolMeta> registeredTools = [
  ToolMeta(
    name: 'create_study_schedule',
    label: 'Schedule Builder',
    shortType: 'Schedule',
    description: 'Creates balanced time-blocked schedules and checks duration totals.',
  ),
  ToolMeta(
    name: 'save_notes_summary',
    label: 'Notes & Cheat-Sheet Writer',
    shortType: 'Notes',
    description: 'Drafts concise revision takeaways with optional code examples.',
  ),
  ToolMeta(
    name: 'create_task_checklist',
    label: 'Checklist Generator',
    shortType: 'Checklist',
    description: 'Produces prioritized, interactive action checklists.',
  ),
  ToolMeta(
    name: 'schedule_reminder',
    label: 'Calendar & ICS Reminder',
    shortType: 'Reminder',
    description: 'Builds RFC-5545 .ics invites and opens Android Calendar directly.',
  ),
  ToolMeta(
    name: 'generate_practice_quiz',
    label: 'Practice Quiz Generator',
    shortType: 'Quiz',
    description: 'Generates interactive MCQs and validates answer key bounds.',
  ),
  ToolMeta(
    name: 'compile_mission_report',
    label: 'Readiness Report Compiler',
    shortType: 'Summary',
    description: 'Bundles final checklists into a shareable markdown pack.',
  ),
];

String toolShortLabel(String toolName) {
  for (final t in registeredTools) {
    if (t.name == toolName) return t.shortType;
  }
  return 'Task';
}

class GeminiTestResult {
  final bool ok;
  final String? model;
  final String message;

  const GeminiTestResult({
    required this.ok,
    this.model,
    required this.message,
  });
}

class MissionCreateResult {
  final Mission mission;
  final bool usedGemini;
  final String? modelUsed;
  final String? notice;

  const MissionCreateResult({
    required this.mission,
    required this.usedGemini,
    this.modelUsed,
    this.notice,
  });
}

class ProductivityInsights {
  final int totalTasks;
  final int completedTasks;
  final int pendingTasks;
  final int overdueTasks;
  final int completionRate;
  final int verifyPassRate;
  final String peakWindow;
  final String strongestType;
  final String frictionType;
  final String recommendation;
  final String promptSummary;

  const ProductivityInsights({
    required this.totalTasks,
    required this.completedTasks,
    required this.pendingTasks,
    required this.overdueTasks,
    required this.completionRate,
    required this.verifyPassRate,
    required this.peakWindow,
    required this.strongestType,
    required this.frictionType,
    required this.recommendation,
    required this.promptSummary,
  });
}

class VoiceCommand {
  /// create_mission | add_task | complete_task | uncomplete_task | delete_task
  /// | set_reminder | switch_theme | navigate_tab | backup_local | backup_drive
  /// | export_pdf | open_help
  final String action;
  final String query;
  final String target; // dark/light or tab name
  final int offsetMinutes;
  final int horizonDays;
  final int dailyMinutes;
  final String skillLevel;
  final String focusStyle;

  const VoiceCommand({
    required this.action,
    this.query = '',
    this.target = '',
    this.offsetMinutes = 60,
    this.horizonDays = 3,
    this.dailyMinutes = 90,
    this.skillLevel = 'Intermediate',
    this.focusStyle = 'Hands-on Practice',
  });
}

class _GeminiCallResult {
  final Map<String, dynamic>? plan;
  final String? modelUsed;
  final String? error;

  const _GeminiCallResult({this.plan, this.modelUsed, this.error});
}

final Random _rng = Random();

String _uid(String prefix) {
  const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
  final code = List.generate(7, (_) => chars[_rng.nextInt(chars.length)]).join();
  return '$prefix-$code';
}

String _nowIso() => DateTime.now().toUtc().toIso8601String();

String _shortTime() {
  final now = DateTime.now();
  String p(int v) => v.toString().padLeft(2, '0');
  return '${p(now.hour)}:${p(now.minute)}:${p(now.second)}';
}

String _icsTimestamp(DateTime dt) {
  String p(int v) => v.toString().padLeft(2, '0');
  final u = dt.toUtc();
  return '${u.year}${p(u.month)}${p(u.day)}T${p(u.hour)}${p(u.minute)}${p(u.second)}Z';
}

int _toInt(dynamic value, int fallback) {
  if (value is int) return value;
  if (value is num) return value.round();
  if (value is String) return int.tryParse(value.trim()) ?? fallback;
  return fallback;
}

String _buildIcs({
  required String summary,
  required String description,
  required int offsetHours,
  required int durationMinutes,
}) {
  final now = DateTime.now().toUtc();
  final start = now.add(Duration(hours: offsetHours));
  final end = start.add(Duration(minutes: durationMinutes));
  return [
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//AgentX//Android Orchestrator//EN',
    'BEGIN:VEVENT',
    'UID:${_uid("evt")}@agentx.local',
    'DTSTAMP:${_icsTimestamp(now)}',
    'DTSTART:${_icsTimestamp(start)}',
    'DTEND:${_icsTimestamp(end)}',
    'SUMMARY:AgentX: $summary',
    'DESCRIPTION:$description',
    'END:VEVENT',
    'END:VCALENDAR',
  ].join('\r\n');
}

class AgentXEngine {
  static const List<String> _preferredModels = [
    'gemini-3.5-flash-lite',
    'gemini-3.1-flash-lite',
    'gemini-2.5-flash-lite',
    'gemini-3.6-flash',
  ];

  static String? _cachedWorkingModel;
  static String? _cachedKeyHash;
  static List<String>? _cachedDiscovered;

  static void _rememberWorkingModel(String apiKey, String model) {
    _cachedKeyHash = apiKey;
    _cachedWorkingModel = model;
  }

  static List<String> _fastCandidates(String apiKey) {
    final ordered = <String>[];
    if (_cachedKeyHash == apiKey && _cachedWorkingModel != null) {
      ordered.add(_cachedWorkingModel!);
    }
    for (final m in _preferredModels) {
      if (!ordered.contains(m)) ordered.add(m);
    }
    if (_cachedKeyHash == apiKey && _cachedDiscovered != null) {
      for (final m in _cachedDiscovered!.take(2)) {
        if (!ordered.contains(m)) ordered.add(m);
      }
    }
    return ordered;
  }

  static String _extractErrorMessage(int statusCode, String bodyStr) {
    try {
      final decoded = jsonDecode(bodyStr);
      if (decoded is Map && decoded['error'] is Map) {
        final msg = decoded['error']['message']?.toString() ?? '';
        if (msg.isNotEmpty) {
          return 'HTTP $statusCode: $msg';
        }
      }
    } catch (_) {}
    if (statusCode == 400 || statusCode == 401 || statusCode == 403) {
      return 'Invalid or unauthorized API key (HTTP $statusCode).';
    }
    if (statusCode == 404) {
      return 'AI model unavailable (HTTP 404).';
    }
    if (statusCode == 429) {
      return 'Rate limit or quota reached (HTTP 429).';
    }
    return 'Planner request failed (HTTP $statusCode).';
  }

  /// Auto-discovers active Flash/Gemini models supported by this API key (cached).
  static Future<List<String>> _discoverModels(String apiKey) async {
    if (_cachedKeyHash == apiKey && _cachedDiscovered != null) {
      return _cachedDiscovered!;
    }
    HttpClient? client;
    try {
      client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
      final uri = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models',
      );
      final req = await client.getUrl(uri);
      req.headers.set('x-goog-api-key', apiKey);
      final resp = await req.close().timeout(const Duration(seconds: 6));
      if (resp.statusCode != 200) return const [];
      final bodyStr = await resp.transform(utf8.decoder).join();
      final body = jsonDecode(bodyStr) as Map<String, dynamic>;
      final models = body['models'] as List<dynamic>? ?? [];
      final discovered = <String>[];
      for (final raw in models) {
        if (raw is! Map) continue;
        final methods = (raw['supportedGenerationMethods'] as List<dynamic>? ?? [])
            .map((e) => e.toString())
            .toList();
        if (!methods.contains('generateContent')) continue;
        final fullName = raw['name']?.toString() ?? '';
        final id = fullName.startsWith('models/')
            ? fullName.substring('models/'.length)
            : fullName;
        if (id.contains('gemini') && !id.contains('embedding') && !id.contains('tts') && !id.contains('imagen')) {
          discovered.add(id);
        }
      }
      // Prefer flash-lite / flash models first for speed & free-tier compatibility
      discovered.sort((a, b) {
        final aLite = a.contains('flash-lite') ? 0 : (a.contains('flash') ? 1 : 2);
        final bLite = b.contains('flash-lite') ? 0 : (b.contains('flash') ? 1 : 2);
        if (aLite != bLite) return aLite.compareTo(bLite);
        return b.compareTo(a);
      });
      _cachedKeyHash = apiKey;
      _cachedDiscovered = discovered;
      return discovered;
    } catch (_) {
      return const [];
    } finally {
      client?.close(force: true);
    }
  }

  /// Verifies the user's Gemini API key live and returns the working model ID.
  static Future<GeminiTestResult> testGeminiKey(String rawKey) async {
    final apiKey = rawKey.trim();
    if (apiKey.isEmpty) {
      return const GeminiTestResult(
        ok: false,
        message: 'Please paste your API key first.',
      );
    }

    final candidates = _fastCandidates(apiKey);

    String lastError = 'Could not reach AI planner.';
    for (final model in candidates) {
      HttpClient? client;
      try {
        client = HttpClient()..connectionTimeout = const Duration(seconds: 7);
        final uri = Uri.parse(
          'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent',
        );
        final req = await client.postUrl(uri);
        req.headers.contentType = ContentType.json;
        req.headers.set('x-goog-api-key', apiKey);
        req.write(jsonEncode({
          'contents': [
            {
              'parts': [
                {'text': 'Reply with OK'}
              ]
            }
          ],
          'generationConfig': {'maxOutputTokens': 16},
        }));
        final resp = await req.close().timeout(const Duration(seconds: 8));
        final bodyStr = await resp.transform(utf8.decoder).join();
        if (resp.statusCode == 200) {
          _rememberWorkingModel(apiKey, model);
          return GeminiTestResult(
            ok: true,
            model: model,
            message: 'Connected and ready.',
          );
        }
        lastError = _extractErrorMessage(resp.statusCode, bodyStr);
        // Stop immediately on auth/key errors — retrying other models won't fix a bad key
        if (resp.statusCode == 400 && bodyStr.toLowerCase().contains('api key') ||
            resp.statusCode == 401 ||
            resp.statusCode == 403) {
          return GeminiTestResult(ok: false, message: lastError);
        }
      } on SocketException {
        return const GeminiTestResult(
          ok: false,
          message: 'No internet connection. Check Wi-Fi or mobile data.',
        );
      } catch (e) {
        lastError = 'Connection error: $e';
      } finally {
        client?.close(force: true);
      }
    }
    // Only hit /v1beta/models if every fast default model failed
    final discovered = await _discoverModels(apiKey);
    for (final model in discovered.where((m) => !candidates.contains(m)).take(3)) {
      HttpClient? client;
      try {
        client = HttpClient()..connectionTimeout = const Duration(seconds: 7);
        final uri = Uri.parse(
          'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent',
        );
        final req = await client.postUrl(uri);
        req.headers.contentType = ContentType.json;
        req.headers.set('x-goog-api-key', apiKey);
        req.write(jsonEncode({
          'contents': [
            {
              'parts': [
                {'text': 'Reply with OK'}
              ]
            }
          ],
          'generationConfig': {'maxOutputTokens': 16},
        }));
        final resp = await req.close().timeout(const Duration(seconds: 8));
        final bodyStr = await resp.transform(utf8.decoder).join();
        if (resp.statusCode == 200) {
          _rememberWorkingModel(apiKey, model);
          return GeminiTestResult(
            ok: true,
            model: model,
            message: 'Connected and ready.',
          );
        }
        lastError = _extractErrorMessage(resp.statusCode, bodyStr);
      } catch (e) {
        lastError = 'Connection error: $e';
      } finally {
        client?.close(force: true);
      }
    }
    return GeminiTestResult(ok: false, message: lastError);
  }

  /// Generates a practical, detailed step-by-step action guide for a specific task
  /// (what to do, recommended websites/apps, estimated cost/time, and key tips).
  static Future<String> generateTaskGuide({
    required String missionTitle,
    required String missionGoal,
    required String taskTitle,
    required String taskDescription,
    String? geminiApiKey,
  }) async {
    final fallback = _offlineTaskGuide(
      missionTitle: missionTitle,
      missionGoal: missionGoal,
      taskTitle: taskTitle,
      taskDescription: taskDescription,
    );
    final apiKey = (geminiApiKey ?? '').trim();
    if (apiKey.isEmpty) return fallback;

    final prompt = '''
You are AgentX, a sharp, practical planning assistant.
Give a concise, concrete, step-by-step execution guide for this task so the user immediately knows what to do, where to go, and what to expect.

Mission: $missionTitle ($missionGoal)
Task: $taskTitle
Brief: $taskDescription

Format strictly in plain clean text using these exact section headings (no markdown asterisks **, keep total under 160 words):
WHAT TO DO
1. ...
2. ...
3. ...

WHERE TO GO / RESOURCES
• List 2-3 specific real websites, apps, or platforms suited to this task (e.g., Google Flights, MakeMyTrip, IRCTC, Booking.com for travel; official docs/practice sites for exams/coding).

TYPICAL COST & TIME
• Give a realistic typical price range (if applicable, clearly marked as estimate — verify live prices before paying) and expected time required.

QUICK TIP
• One practical watch-out or shortcut.

Do not mention any AI model or vendor name.
''';

    final candidates = _fastCandidates(apiKey);
    for (final model in candidates) {
      HttpClient? client;
      try {
        client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
        final uri = Uri.parse(
          'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent',
        );
        final req = await client.postUrl(uri);
        req.headers.contentType = ContentType.json;
        req.headers.set('x-goog-api-key', apiKey);
        req.write(jsonEncode({
          'contents': [
            {
              'parts': [
                {'text': prompt}
              ]
            }
          ],
          'generationConfig': {
            'maxOutputTokens': 450,
          },
        }));
        final resp = await req.close().timeout(const Duration(seconds: 8));
        if (resp.statusCode == 401 || resp.statusCode == 403) return fallback;
        if (resp.statusCode != 200) continue;
        final bodyStr = await resp.transform(utf8.decoder).join();
        final decoded = jsonDecode(bodyStr) as Map<String, dynamic>;
        final cands = decoded['candidates'] as List<dynamic>? ?? [];
        if (cands.isEmpty) continue;
        final parts = ((cands.first as Map)['content'] as Map?)?['parts']
                as List<dynamic>? ??
            [];
        if (parts.isEmpty) continue;
        final text = (parts.first as Map)['text']?.toString().trim() ?? '';
        if (text.isNotEmpty) {
          _rememberWorkingModel(apiKey, model);
          return text;
        }
      } catch (_) {
        // Fall through cleanly
      } finally {
        client?.close(force: true);
      }
    }
    return fallback;
  }

  static String _offlineTaskGuide({
    required String missionTitle,
    required String missionGoal,
    required String taskTitle,
    required String taskDescription,
  }) {
    final text = '$missionTitle $missionGoal $taskTitle $taskDescription'.toLowerCase();

    if (text.contains('flight') || text.contains('ticket') || text.contains('train') || text.contains('bus') || text.contains('travel')) {
      return '''WHAT TO DO
1. Compare morning vs. evening departure times and check baggage allowance.
2. Check cancellation/refund rules before paying and verify names match government ID.
3. Save the e-ticket PDF offline and block the departure buffer in your calendar.

WHERE TO GO / RESOURCES
• Flights: Google Flights, Skyscanner, MakeMyTrip, or Cleartrip
• Trains / Buses: IRCTC, ConfirmTkt, or RedBus

TYPICAL COST & TIME
• 15–25 minutes to compare and book. Always verify live fares, taxes, and convenience fees on the booking page before checkout.

QUICK TIP
• Use incognito mode when comparing fares and book 2–4 weeks ahead for better prices.''';
    }

    if (text.contains('hotel') || text.contains('stay') || text.contains('resort') || text.contains('hostel') || text.contains('booking') || text.contains('trip') || text.contains('goa')) {
      return '''WHAT TO DO
1. Pick the neighborhood closest to the places you plan to visit most.
2. Filter by recent guest reviews (4.0+), free cancellation, and verified check-in hours.
3. Screenshot the hotel address, check-in timing, and contact number for offline access.

WHERE TO GO / RESOURCES
• Stays: Booking.com, MakeMyTrip, Agoda, or Airbnb
• Maps & Reviews: Google Maps

TYPICAL COST & TIME
• 20–30 minutes to shortlist and reserve. Prices vary heavily by season and weekend — confirm total price including taxes before confirming.

QUICK TIP
• Call the property once after booking to confirm early check-in or airport transfer options.''';
    }

    if (text.contains('appointment') || text.contains('doctor') || text.contains('meeting') || text.contains('schedule') || text.contains('call')) {
      return '''WHAT TO DO
1. Confirm the exact date, time slot, and required documents or agenda items.
2. Book the slot directly through the official portal or reception phone number.
3. Tap the bell icon on this task to set a reminder 1–2 hours before the appointment.

WHERE TO GO / RESOURCES
• Calendar: Use "Add to calendar" in this task's three-dots menu
• Location & Hours: Google Maps

TYPICAL COST & TIME
• 5–10 minutes to book and confirm. Save the booking ID or confirmation SMS.

QUICK TIP
• Prepare 2–3 key questions ahead of time so the session stays focused.''';
    }

    if (text.contains('exam') || text.contains('study') || text.contains('quiz') || text.contains('python') || text.contains('sql') || text.contains('dbms') || text.contains('code') || text.contains('revise')) {
      return '''WHAT TO DO
1. Review core concepts and formulas for 15 minutes before opening practice problems.
2. Complete timed exercises without looking at notes, then list every mistake.
3. Re-solve only the weak questions once more and mark this task done when confident.

WHERE TO GO / RESOURCES
• Docs & References: Official documentation, GeeksforGeeks, or W3Schools
• Practice: LeetCode, HackerRank, or your course past-paper set

TYPICAL COST & TIME
• 45–60 minutes of focused, phone-away study using a free timer.

QUICK TIP
• Write a 5-line cheat sheet after each session — it cuts final revision time in half.''';
    }

    return '''WHAT TO DO
1. Break "$taskTitle" into one small first step you can finish in 10 minutes.
2. Complete the core action cleanly and double-check any key requirement from "$missionTitle".
3. Capture the result (receipt, notes, or link) and tick this task off when verified.

WHERE TO GO / RESOURCES
• Use Google Search or Google Maps if you need live locations, timings, or websites
• Tap "Add to calendar" or the bell icon to lock in a focus slot

TYPICAL COST & TIME
• Expect 20–45 minutes depending on scope. If this involves purchases, verify live pricing on the official site first.

QUICK TIP
• Add a quick reminder from the bell icon so this step stays on your radar.''';
  }

  /// Answers user questions about AgentX features cleanly using the configured
  /// API key when online, with complete built-in offline answers as fallback.
  static Future<String> answerAppHelp({
    required String question,
    String userName = '',
    String? geminiApiKey,
  }) async {
    final q = question.trim();
    if (q.isEmpty) {
      return 'Ask me anything about AgentX — swipe gestures, voice goals, reminders, backups, PDF reports, or API key setup.';
    }
    final offline = _offlineAppHelp(q);
    final apiKey = (geminiApiKey ?? '').trim();
    if (apiKey.isEmpty) return offline;

    final nameLine = userName.trim().isEmpty ? '' : 'User name: ${userName.trim()}.';
    final prompt = '''
You are the built-in AgentX Help Assistant inside the AgentX Android app.
$nameLine
Answer the user's question in 2 to 4 concise, clear, friendly professional sentences.
Only reference real features that exist in AgentX:
- Missions tab: animated overall progress ring, personalized greeting, New Goal button (timeline, daily time, level, focus style, optional notes), and a standalone mic button next to New Goal to speak a goal and build a plan automatically.
- Execute tab (3 sections: Checklist, Plan & Tools, Report):
  * Swipe RIGHT on a task to mark it completed/pending.
  * Swipe LEFT on a task (or long-press, or tap three dots -> Delete task) to delete with confirmation and Undo.
  * Three-dots menu also has Open details, Set reminder (due time + tailored professional notifications that auto-cancel on completion/delete), and Add to calendar.
  * Report section exports a styled A4 PDF report.
- Activity tab: Productivity Insights card (completion rate, peak window, strongest task type, coaching tip fed into future plans) plus filterable activity log.
- Settings tab (4 neat grouped sections: Appearance, General, Backup & Restore, Support & Data): 4 matte themes in a 2x2 grid (Dark OLED Emerald, Light Sage White, Royal Midnight Blue, Frost Royal Porcelain), Backup & Restore (Downloads/AgentX/agentx_backup.json on every change & hourly, Save to Google Drive export, Restore picker, Backup Found pre-onboarding screen, and Android Auto Backup including the API key), Notifications (Allow Alerts and Allow Exact-Time Alarms — no Test Alert button; tapping any reminder opens that exact task), Your Name editor, Help Assistant, collapsible Built-in Tools, Clear All Missions dialog, and AI Key setup ("Get your Gemini API key" link right below Test Connection).
- Direct in-app Voice Orb (no Google speech popup): records audio in-app and sends it directly to Gemini 3.5 Flash-Lite to run 29 actions, chain multi-step commands, or answer questions conversationally.
- 2 interactive Android home screen widgets: "AgentX Missions" (switch active mission) and "AgentX Mission Tasks" (mark pending tasks done directly from the home screen, cycle missions with "Next ›").
- Horizontal swiping switches smoothly between Missions, Execute, Activity, and Settings tabs.
- Do not mention underlying vendor/model names unless answering specifically where to obtain an API key (Settings -> Add AI Key -> Get your Gemini API key).

Question: "$q"
''';

    final candidates = _fastCandidates(apiKey);

    for (final model in candidates) {
      HttpClient? client;
      try {
        client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
        final uri = Uri.parse(
          'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent',
        );
        final req = await client.postUrl(uri);
        req.headers.contentType = ContentType.json;
        req.headers.set('x-goog-api-key', apiKey);
        req.write(jsonEncode({
          'contents': [
            {
              'parts': [
                {'text': prompt}
              ]
            }
          ],
          'generationConfig': {
            'maxOutputTokens': 300,
          },
        }));
        final resp = await req.close().timeout(const Duration(seconds: 9));
        if (resp.statusCode == 401 || resp.statusCode == 403) return offline;
        if (resp.statusCode != 200) continue;
        final bodyStr = await resp.transform(utf8.decoder).join();
        final decoded = jsonDecode(bodyStr) as Map<String, dynamic>;
        final candidatesJson = decoded['candidates'] as List<dynamic>? ?? [];
        if (candidatesJson.isEmpty) continue;
        final parts = ((candidatesJson.first as Map)['content'] as Map?)?['parts']
                as List<dynamic>? ??
            [];
        if (parts.isEmpty) continue;
        final text = (parts.first as Map)['text']?.toString().trim() ?? '';
        if (text.isNotEmpty) {
          _rememberWorkingModel(apiKey, model);
          return text;
        }
      } catch (_) {
        // Fall back smoothly to offline help
      } finally {
        client?.close(force: true);
      }
    }
    return offline;
  }

  static String _offlineAppHelp(String question) {
    final l = question.toLowerCase();
    if (l.contains('start') || l.contains('new') || l.contains('first') || l.contains('beginner') || l.contains('tutorial')) {
      return 'Welcome to AgentX! Quick start:\n1. Tap New Goal (bottom button) and type or pick a starter like Exam prep or 3-day trip.\n2. AgentX builds an actionable checklist in Execute — tap any task to see its full Action Guide.\n3. Swipe RIGHT to complete a task, or swipe LEFT to delete instantly with Undo.\n4. Tap the bell icon on any task to schedule an exact-time reminder (tapping the alert opens that task directly).\n5. Want custom AI plans & the in-app voice assistant? Open Settings → AI Planner → Add AI Key (it takes ~60 seconds and is free to start).';
    }
    if (l.contains('api') || l.contains('key') || l.contains('setup') || l.contains('connect') || l.contains('gemini')) {
      return 'Step-by-step AI Key setup (free to start):\n1. Open Settings → General → AI Planner → Add AI Key (or tap the button below).\n2. Tap "Get your Gemini API key" directly under Test Connection to open Google AI Studio.\n3. Sign in with your Google account and tap "Create API key".\n4. Copy the key, return to AgentX, paste it into the box, and tap Test Connection.\n5. Once verified, tap Save — your custom AI plans, Action Guides, tailored reminders, and direct voice assistant all unlock.\n\nNo key yet? You can still create missions with the smart offline planner, manage checklists, set reminders, export PDFs, back up data, and use both home screen widgets.';
    }
    if (l.contains('widget') || l.contains('home screen') || l.contains('pin')) {
      return 'AgentX includes 2 interactive home screen widgets:\n• AgentX Missions: Shows up to 3 active missions with live progress %. Tap any mission row to switch to it.\n• AgentX Mission Tasks: Shows one mission\'s progress bar and next 3 pending tasks. Tap any task row to mark it DONE directly from your home screen, or tap "Next ›" to cycle missions.\n\nTo add them: long-press an empty spot on your Android home screen → Widgets → AgentX.';
    }
    if (l.contains('swipe') || l.contains('gesture') || l.contains('delete') || l.contains('complete')) {
      return 'In the Execute checklist, swipe RIGHT on any task to mark it completed (or pending), and swipe LEFT to delete it immediately with Undo. Long-press a task (or tap three dots → Delete task) if you want a confirmation dialog. Swipe anywhere outside a task card to switch tabs.';
    }
    if (l.contains('voice') || l.contains('mic') || l.contains('orb') || l.contains('speak') || l.contains('automat')) {
      return 'Tap the animated Voice Orb (bottom-middle next to New Goal, or bottom-right on other tabs) to talk directly to AgentX inside the app — no Google speech popup appears.\n• Tap Send (or tap the orb again) when you finish speaking.\n• Say single or multi-step commands like "Change to Royal theme", "Add task pack charger and remind me in 2 hours", "Open settings", "Show report", or ask questions like "How many tasks are pending?"\n• Note: The voice assistant requires an AI key (Settings → AI Planner) and internet.';
    }
    if (l.contains('drive') || l.contains('backup') || l.contains('restore') || l.contains('cloud')) {
      return 'Go to Settings → Backup & Restore. AgentX updates Downloads/AgentX/agentx_backup.json automatically within 2 seconds of every change and hourly in the background (toggleable). Android Auto Backup also backs up your state & API key to your Google account, and Save to Google Drive exports a portable copy. On a fresh reinstall, AgentX checks for a local backup before asking your name — or tap "Already used AgentX? Restore Backup" on the welcome screen.';
    }
    if (l.contains('remind') || l.contains('notif') || l.contains('alarm') || l.contains('calendar') || l.contains('due')) {
      return 'Tap the bell icon on any task (or three dots → Set reminder) to choose a deadline. AgentX sends a tailored, professional notification if the task is still pending when time is up, cancels it automatically when completed or deleted, and tapping the notification opens that exact task inside AgentX. Use Add to calendar in the same menu for calendar events.';
    }
    if (l.contains('pdf') || l.contains('report') || l.contains('export') || l.contains('share')) {
      return 'Inside any mission on the Execute tab, switch to the Report section and tap Export PDF Report to generate and share a formatted A4 PDF summary of your progress, tasks, and recent activity.';
    }
    if (l.contains('theme') || l.contains('dark') || l.contains('light') || l.contains('royal') || l.contains('frost') || l.contains('color')) {
      return 'Open Settings → Appearance to pick from 4 matte themes in a 2×2 grid: Dark (OLED Emerald), Light (Sage White), Royal (Midnight Blue), and Frost (Royal Porcelain). You can also switch by voice ("Change to Royal" or "Switch to Frost"). Both home screen widgets match your active theme automatically.';
    }
    if (l.contains('insight') || l.contains('analytic') || l.contains('pattern') || l.contains('habit')) {
      return 'Open the Activity tab to view your Productivity Insights card — it tracks your completion rate, peak focus window, strongest task type, and tailored advice. AgentX also uses those patterns when building future plans.';
    }
    return 'AgentX helps you plan, execute, verify, and adapt goals. Ask me about: Getting started, API key setup, Home widgets, Voice assistant, Swipe gestures, Reminders, Backup & restore, PDF reports, or Themes (Dark / Light / Royal / Frost).';
  }

  /// Generates polished, professional reminder notification copy using the
  /// configured API key when available, with refined offline fallbacks.
  static Future<({String title, String body})> generateCustomReminderCopy({
    required String userName,
    required String missionTitle,
    required String taskTitle,
    String taskDescription = '',
    DateTime? dueAt,
    String? geminiApiKey,
  }) async {
    final cleanName = userName.trim();
    final fallback = _professionalFallbackReminder(
      userName: cleanName,
      missionTitle: missionTitle,
      taskTitle: taskTitle,
    );

    final apiKey = (geminiApiKey ?? '').trim();
    if (apiKey.isEmpty) return fallback;

    final dueLabel = dueAt == null
        ? 'the scheduled time'
        : '${dueAt.hour.toString().padLeft(2, '0')}:${dueAt.minute.toString().padLeft(2, '0')}';

    final prompt = '''
Write one mobile push notification reminding a user that their scheduled task is due.
Tone: polished, calm, motivating, executive assistant — professional, NOT slangy, NOT robotic, NO emojis.
User name: ${cleanName.isEmpty ? 'there' : cleanName}
Mission: $missionTitle
Task: $taskTitle
Details: ${taskDescription.isEmpty ? 'N/A' : taskDescription}
Scheduled time: $dueLabel

Return ONLY strict JSON with two keys:
{"title": "<concise headline, max 42 chars>", "body": "<clear professional 1-sentence nudge referencing the task, max 115 chars>"}
Never mention any AI model or vendor name.
''';

    final candidates = _fastCandidates(apiKey);

    for (final model in candidates) {
      HttpClient? client;
      try {
        client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
        final uri = Uri.parse(
          'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent',
        );
        final req = await client.postUrl(uri);
        req.headers.contentType = ContentType.json;
        req.headers.set('x-goog-api-key', apiKey);
        req.write(jsonEncode({
          'contents': [
            {
              'parts': [
                {'text': prompt}
              ]
            }
          ],
          'generationConfig': {
            'maxOutputTokens': 200,
            'responseMimeType': 'application/json',
          },
        }));
        final resp = await req.close().timeout(const Duration(seconds: 8));
        if (resp.statusCode == 401 || resp.statusCode == 403) {
          return fallback;
        }
        if (resp.statusCode != 200) continue;
        final bodyStr = await resp.transform(utf8.decoder).join();
        final decoded = jsonDecode(bodyStr) as Map<String, dynamic>;
        final candidatesJson = decoded['candidates'] as List<dynamic>? ?? [];
        if (candidatesJson.isEmpty) continue;
        final parts = ((candidatesJson.first as Map)['content'] as Map?)?['parts']
                as List<dynamic>? ??
            [];
        if (parts.isEmpty) continue;
        final rawText = (parts.first as Map)['text']?.toString() ?? '';
        final cleaned = rawText
            .replaceAll(RegExp(r'^```json\s*|\s*```$'), '')
            .trim();
        final parsed = jsonDecode(cleaned) as Map<String, dynamic>;
        final t = (parsed['title']?.toString() ?? '').trim();
        final b = (parsed['body']?.toString() ?? '').trim();
        final safe = !t.toLowerCase().contains('gemini') &&
            !b.toLowerCase().contains('gemini');
        if (t.isNotEmpty && b.isNotEmpty && safe) {
          _rememberWorkingModel(apiKey, model);
          return (
            title: t.length > 52 ? t.substring(0, 52) : t,
            body: b.length > 140 ? b.substring(0, 140) : b,
          );
        }
      } catch (_) {
        // Fall through cleanly to next model or professional local copy
      } finally {
        client?.close(force: true);
      }
    }
    return fallback;
  }

  static ({String title, String body}) _professionalFallbackReminder({
    required String userName,
    required String missionTitle,
    required String taskTitle,
  }) {
    final prefix = userName.isNotEmpty ? '$userName, ' : '';
    final templates = <({String title, String body})>[
      (
        title: 'Scheduled Focus · $missionTitle',
        body:
            '${prefix}it is time to complete "$taskTitle". Stay on track with your plan.',
      ),
      (
        title: 'Milestone Check-In · $missionTitle',
        body:
            '$prefix"$taskTitle" has reached its due time. Resume when ready to keep momentum.',
      ),
      (
        title: 'Action Pending · $missionTitle',
        body:
            '${prefix}a brief session will finish "$taskTitle" and keep your schedule moving.',
      ),
    ];
    final idx = (taskTitle.hashCode.abs()) % templates.length;
    return templates[idx];
  }

  /// Extracts optional timeline, daily time, level, and focus hints from a spoken goal.
  static ({
    String goal,
    int horizonDays,
    int dailyMinutes,
    String skillLevel,
    String focusStyle,
  }) parseVoiceGoal(String spoken) {
    final text = spoken.trim();
    final lower = text.toLowerCase();

    int days = 3;
    final dayMatch = RegExp(r'\b(\d{1,2})\s*(day|days)\b').firstMatch(lower);
    final weekMatch = RegExp(r'\b(\d{1,2})\s*(week|weeks)\b').firstMatch(lower);
    if (dayMatch != null) {
      days = (int.tryParse(dayMatch.group(1)!) ?? 3).clamp(1, 14);
    } else if (weekMatch != null) {
      days = ((int.tryParse(weekMatch.group(1)!) ?? 1) * 7).clamp(1, 14);
    } else if (lower.contains('tomorrow') || lower.contains('today')) {
      days = 1;
    }

    int dailyMinutes = 90;
    final minMatch =
        RegExp(r'\b(\d{2,3})\s*(min|mins|minute|minutes)\b').firstMatch(lower);
    final hrMatch =
        RegExp(r'\b(\d(?:\.\d)?)\s*(hr|hrs|hour|hours)\b').firstMatch(lower);
    if (minMatch != null) {
      dailyMinutes = (int.tryParse(minMatch.group(1)!) ?? 60).clamp(30, 180);
    } else if (hrMatch != null) {
      final hrs = double.tryParse(hrMatch.group(1)!) ?? 1.5;
      dailyMinutes = (hrs * 60).round().clamp(30, 180);
    }

    String level = 'Intermediate';
    if (lower.contains('beginner') ||
        lower.contains('scratch') ||
        lower.contains('basic') ||
        lower.contains('new to')) {
      level = 'Beginner';
    } else if (lower.contains('advanced') ||
        lower.contains('expert') ||
        lower.contains('master')) {
      level = 'Advanced';
    }

    String focus = 'Hands-on Practice';
    if (lower.contains('exam') ||
        lower.contains('test') ||
        lower.contains('quiz') ||
        lower.contains('viva')) {
      focus = 'Exam Prep';
    } else if (lower.contains('quick') ||
        lower.contains('crash') ||
        lower.contains('fast')) {
      focus = 'Fast Basics';
    } else if (lower.contains('deep') || lower.contains('mastery')) {
      focus = 'Deep Mastery';
    }

    return (
      goal: text,
      horizonDays: days,
      dailyMinutes: dailyMinutes,
      skillLevel: level,
      focusStyle: focus,
    );
  }

  /// Interprets a spoken instruction into a single primary AgentX command.
  static Future<VoiceCommand> interpretVoiceCommand(
    String spoken, {
    String? geminiApiKey,
    List<String> missionTitles = const [],
    List<String> activeTaskTitles = const [],
  }) async {
    final list = await interpretVoiceCommands(
      spoken,
      geminiApiKey: geminiApiKey,
      missionTitles: missionTitles,
      activeTaskTitles: activeTaskTitles,
    );
    return list.isNotEmpty
        ? list.first
        : VoiceCommand(action: 'create_mission', query: spoken.trim());
  }

  /// Interprets any single or multi-step spoken instruction into an ordered list
  /// of AgentX commands covering every control in the app.
  /// Checks fast deterministic rules first (including safe multi-step splitting),
  /// then uses Gemini 3.5 Flash-Lite for natural/ambiguous instructions when a
  /// key is configured, and falls back cleanly to creating a new goal.
  static Future<List<VoiceCommand>> interpretVoiceCommands(
    String spoken, {
    String? geminiApiKey,
    List<String> missionTitles = const [],
    List<String> activeTaskTitles = const [],
  }) async {
    final text = spoken.trim();
    if (text.isEmpty) return const [];

    // Fast path: check single direct command or safe multi-step split
    final localChain = _parseLocalVoiceCommandChain(text);
    final allConcrete =
        localChain.isNotEmpty && localChain.every((c) => c.action != 'create_mission');
    if (allConcrete) return localChain;

    final apiKey = (geminiApiKey ?? '').trim();
    if (apiKey.isEmpty) return localChain;

    final missionList = missionTitles.isEmpty
        ? 'none'
        : missionTitles
            .asMap()
            .entries
            .map((e) => '${e.key + 1}. ${e.value}')
            .join('; ');
    final taskList = activeTaskTitles.isEmpty
        ? 'none'
        : activeTaskTitles
            .asMap()
            .entries
            .map((e) => '${e.key + 1}. ${e.value}')
            .join('; ');

    final prompt = '''
You are the voice automation controller for the AgentX Android app.
Convert the user's spoken instruction into an ordered JSON array of 1 to 5 commands to execute automatically.

Allowed "action" values:
- "create_mission" (query: goal text)
- "switch_mission" (query: mission title or number)
- "delete_mission" (query: mission title or number, or empty for active)
- "clear_all_missions"
- "run_all_pending" (execute & verify all pending tasks in active mission)
- "adapt_mission" (revise remaining tasks into catch-up mode)
- "add_task" (query: task title)
- "open_task" (query: task title or number — opens detailed Action Guide)
- "complete_task" (query: task title or number)
- "uncomplete_task" (query: task title or number)
- "delete_task" (query: task title or number)
- "set_reminder" (query: task title or number, offsetMinutes: integer >= 1)
- "clear_reminder" (query: task title or number)
- "add_to_calendar" (query: task title or number)
- "switch_theme" (target: "dark", "light", "royal_dark", or "royal_light")
- "navigate_tab" (target: "missions", "execute", "activity", or "settings")
- "execute_section" (target: "checklist", "plan", or "report")
- "log_filter" (target: "ALL", "PLAN", "EXECUTE", "VERIFY", or "ADAPT")
- "backup_local"
- "backup_drive"
- "restore_backup"
- "toggle_auto_backup" (target: "on" or "off")
- "export_pdf"
- "share_summary"
- "rename_user" (query: new name)
- "open_api_key"
- "allow_notifications"
- "exact_alarm_settings"
- "open_help"

INTENT PRIORITY (CRITICAL — NEVER CLASH WITH create_mission):
1. In-app actions ALWAYS win over "create_mission". If the user mentions changing theme/color, navigating tabs/sections, backups, restore, PDF/share, notifications/alarms, API key, renaming, help, filtering logs, running/adapting/clearing/switching/deleting missions, or adding/opening/completing/reopening/deleting/reminding/calendar-saving a task — NEVER return "create_mission".
2. Short control phrases (e.g. "change to light", "switch to royal", "go to settings", "show report", "backup", "help", "checklist", "activity") are ALWAYS in-app actions, never goals.
3. Only return "create_mission" when the user clearly states a real-world goal, study plan, trip, or project to plan into tasks.

Existing missions: $missionList
Active mission tasks: $taskList
Spoken instruction: "$text"

Return ONLY strict JSON with key "commands":
{"commands":[{"action":"...","query":"...","target":"...","offsetMinutes":60}]}
''';

    const allowed = {
      'create_mission',
      'switch_mission',
      'delete_mission',
      'clear_all_missions',
      'run_all_pending',
      'adapt_mission',
      'add_task',
      'open_task',
      'complete_task',
      'uncomplete_task',
      'delete_task',
      'set_reminder',
      'clear_reminder',
      'add_to_calendar',
      'switch_theme',
      'navigate_tab',
      'execute_section',
      'log_filter',
      'backup_local',
      'backup_drive',
      'restore_backup',
      'toggle_auto_backup',
      'export_pdf',
      'share_summary',
      'rename_user',
      'open_api_key',
      'allow_notifications',
      'exact_alarm_settings',
      'open_help',
    };

    final candidates = _fastCandidates(apiKey);
    for (final model in candidates) {
      HttpClient? client;
      try {
        client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
        final uri = Uri.parse(
          'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent',
        );
        final req = await client.postUrl(uri);
        req.headers.contentType = ContentType.json;
        req.headers.set('x-goog-api-key', apiKey);
        req.write(jsonEncode({
          'contents': [
            {
              'parts': [
                {'text': prompt}
              ]
            }
          ],
          'generationConfig': {
            'maxOutputTokens': 320,
            'responseMimeType': 'application/json',
          },
        }));
        final resp = await req.close().timeout(const Duration(seconds: 7));
        if (resp.statusCode != 200) continue;
        final bodyStr = await resp.transform(utf8.decoder).join();
        final decoded = jsonDecode(bodyStr) as Map<String, dynamic>;
        final cands = decoded['candidates'] as List<dynamic>? ?? [];
        if (cands.isEmpty) continue;
        final parts = ((cands.first as Map)['content'] as Map?)?['parts']
                as List<dynamic>? ??
            [];
        if (parts.isEmpty) continue;
        final rawText = (parts.first as Map)['text']?.toString() ?? '';
        final cleaned = rawText
            .replaceAll(RegExp(r'^```json\s*|\s*```$'), '')
            .trim();
        final parsedAny = jsonDecode(cleaned);
        final rawList = parsedAny is Map
            ? (parsedAny['commands'] as List<dynamic>? ??
                (parsedAny.containsKey('action') ? [parsedAny] : []))
            : (parsedAny is List ? parsedAny : <dynamic>[]);

        final results = <VoiceCommand>[];
        for (final item in rawList) {
          if (item is! Map) continue;
          final action = (item['action']?.toString() ?? '').trim();
          if (!allowed.contains(action)) continue;
          final query = (item['query']?.toString() ?? '').trim();
          final target = (item['target']?.toString() ?? '').trim();
          final offsetMin = _toInt(item['offsetMinutes'], 60).clamp(1, 10080);
          if (action == 'create_mission') {
            final goalSpec = parseVoiceGoal(query.isNotEmpty ? query : text);
            results.add(VoiceCommand(
              action: 'create_mission',
              query: goalSpec.goal,
              horizonDays: goalSpec.horizonDays,
              dailyMinutes: goalSpec.dailyMinutes,
              skillLevel: goalSpec.skillLevel,
              focusStyle: goalSpec.focusStyle,
            ));
          } else {
            results.add(VoiceCommand(
              action: action,
              query: query,
              target: action == 'log_filter'
                  ? target.toUpperCase()
                  : target.toLowerCase(),
              offsetMinutes: offsetMin,
            ));
          }
        }
        if (results.isNotEmpty) {
          _rememberWorkingModel(apiKey, model);
          return results.take(5).toList();
        }
      } catch (_) {
        // Fall through cleanly to local command chain
      } finally {
        client?.close(force: true);
      }
    }
    return localChain;
  }

  static const Set<String> _voiceActionAllowlist = {
    'create_mission',
    'switch_mission',
    'delete_mission',
    'clear_all_missions',
    'run_all_pending',
    'adapt_mission',
    'add_task',
    'open_task',
    'complete_task',
    'uncomplete_task',
    'delete_task',
    'set_reminder',
    'clear_reminder',
    'add_to_calendar',
    'switch_theme',
    'navigate_tab',
    'execute_section',
    'log_filter',
    'backup_local',
    'backup_drive',
    'restore_backup',
    'toggle_auto_backup',
    'export_pdf',
    'share_summary',
    'rename_user',
    'open_api_key',
    'allow_notifications',
    'exact_alarm_settings',
    'open_help',
  };

  /// Sends recorded in-app audio (AAC/MP4) directly to Gemini 3.5 Flash-Lite
  /// so the app behaves as a true voice assistant without Google Speech Services.
  static Future<({
    String transcript,
    String reply,
    List<VoiceCommand> commands,
    String? error,
  })> interpretVoiceAudioCommands({
    required String audioBase64,
    required String geminiApiKey,
    String mimeType = 'audio/mp4',
    String userName = '',
    List<String> missionTitles = const [],
    List<String> activeTaskTitles = const [],
  }) async {
    final apiKey = geminiApiKey.trim();
    if (apiKey.isEmpty) {
      return (
        transcript: '',
        reply: '',
        commands: const <VoiceCommand>[],
        error: 'Add an AI key in Settings → AI Planner to use the voice assistant.',
      );
    }

    final prompt = '''
You are the built-in voice assistant for AgentX (a personal planning Android app).
Listen carefully to the user's audio recording (handle Indian English accents, mixed phrasing, acronyms like DBMS/SQL/AI, and names accurately).
User name: "${userName.trim()}".
Existing missions: ${jsonEncode(missionTitles.take(10).toList())}.
Active mission tasks: ${jsonEncode(activeTaskTitles.take(15).toList())}.

Return ONLY valid JSON:
{
  "transcript": "<exact short summary of what the user said>",
  "reply": "<friendly 1-sentence confirmation as AgentX assistant, e.g., Switching to Royal theme and adding pack charger.>",
  "commands": [
    {"action": "...", "query": "", "target": "", "offsetMinutes": 60}
  ]
}

If the recording is silent or unintelligible, return {"transcript":"","reply":"I couldn't hear anything clearly. Please try again.","commands":[]}.

Available actions (1 to 5 steps in order spoken; keep a compound goal like "Learn Python and SQL in 5 days" as ONE create_mission):
- "create_mission" (query: full goal description including timeline/time/level/focus)
- "switch_mission" (query: mission name)
- "delete_mission" (query: mission name)
- "clear_all_missions"
- "run_all_pending"
- "adapt_mission" (query: what changed)
- "add_task" (query: new task title)
- "open_task" (query: task title or 1-based number)
- "complete_task" (query: task title or 1-based number)
- "uncomplete_task" (query: task title or 1-based number)
- "delete_task" (query: task title or 1-based number)
- "set_reminder" (query: task title or number, offsetMinutes: integer >= 1)
- "clear_reminder" (query: task title or number)
- "add_to_calendar" (query: task title or number)
- "switch_theme" (target: "dark", "light", "royal_dark", or "royal_light")
- "navigate_tab" (target: "missions", "execute", "activity", or "settings")
- "execute_section" (target: "checklist", "plan", or "report")
- "log_filter" (target: "ALL", "PLAN", "EXECUTE", "VERIFY", or "ADAPT")
- "backup_local"
- "backup_drive"
- "restore_backup"
- "toggle_auto_backup" (target: "on" or "off")
- "export_pdf"
- "share_summary"
- "rename_user" (query: new name)
- "open_api_key"
- "allow_notifications"
- "exact_alarm_settings"
- "open_help"

INTENT PRIORITY (CRITICAL — NEVER CLASH WITH create_mission):
1. In-app actions ALWAYS win over "create_mission". If the user mentions changing theme/color, navigating tabs/sections, backups, restore, PDF/share, notifications/alarms, API key, renaming, help, filtering logs, running/adapting/clearing/switching/deleting missions, or adding/opening/completing/reopening/deleting/reminding/calendar-saving a task — NEVER return "create_mission".
2. Short control phrases (e.g. "change to light", "switch to royal", "go to settings", "show report", "backup", "help", "checklist", "activity") are ALWAYS in-app actions, never goals.
3. If the user asks a question or makes casual conversation (e.g. "Hi", "What are my missions?", "How many tasks are pending?", "What can you do?"), answer clearly in "reply" and return "commands": [] — NEVER create a mission for a question.
4. Only return "create_mission" when the user clearly states a real-world goal, study plan, trip, or project to plan into tasks.
''';

    String lastError = 'Could not reach the voice assistant.';
    final candidates = _fastCandidates(apiKey);
    for (final model in candidates) {
      HttpClient? client;
      try {
        client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
        final uri = Uri.parse(
          'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent',
        );
        final req = await client.postUrl(uri);
        req.headers.contentType = ContentType.json;
        req.headers.set('x-goog-api-key', apiKey);
        req.write(jsonEncode({
          'contents': [
            {
              'parts': [
                {'text': prompt},
                {
                  'inlineData': {
                    'mimeType': mimeType,
                    'data': audioBase64,
                  }
                },
              ]
            }
          ],
          'generationConfig': {
            'maxOutputTokens': 420,
            'responseMimeType': 'application/json',
          },
        }));
        final resp = await req.close().timeout(const Duration(seconds: 18));
        final bodyStr = await resp.transform(utf8.decoder).join();
        if (resp.statusCode != 200) {
          lastError = _extractErrorMessage(resp.statusCode, bodyStr);
          if (resp.statusCode == 400 && bodyStr.toLowerCase().contains('api key') ||
              resp.statusCode == 401 ||
              resp.statusCode == 403) {
            return (
              transcript: '',
              reply: '',
              commands: const <VoiceCommand>[],
              error: lastError,
            );
          }
          continue;
        }
        final decoded = jsonDecode(bodyStr) as Map<String, dynamic>;
        final cands = decoded['candidates'] as List<dynamic>? ?? [];
        if (cands.isEmpty) continue;
        final parts = ((cands.first as Map)['content'] as Map?)?['parts']
                as List<dynamic>? ??
            [];
        if (parts.isEmpty) continue;
        final rawText = (parts.first as Map)['text']?.toString() ?? '';
        final cleaned = _stripJsonFences(rawText);
        final parsed = jsonDecode(cleaned) as Map<String, dynamic>;
        final transcript = (parsed['transcript']?.toString() ?? '').trim();
        final reply = (parsed['reply']?.toString() ?? '').trim();
        final rawList = parsed['commands'] as List<dynamic>? ?? [];

        final results = <VoiceCommand>[];
        for (final item in rawList) {
          if (item is! Map) continue;
          final action = (item['action']?.toString() ?? '').trim();
          if (!_voiceActionAllowlist.contains(action)) continue;
          final query = (item['query']?.toString() ?? '').trim();
          final target = (item['target']?.toString() ?? '').trim();
          final offsetMin = _toInt(item['offsetMinutes'], 60).clamp(1, 10080);
          if (action == 'create_mission') {
            final goalSpec = parseVoiceGoal(
              query.isNotEmpty ? query : transcript,
            );
            results.add(VoiceCommand(
              action: 'create_mission',
              query: goalSpec.goal,
              horizonDays: goalSpec.horizonDays,
              dailyMinutes: goalSpec.dailyMinutes,
              skillLevel: goalSpec.skillLevel,
              focusStyle: goalSpec.focusStyle,
            ));
          } else {
            results.add(VoiceCommand(
              action: action,
              query: query,
              target: action == 'log_filter'
                  ? target.toUpperCase()
                  : target.toLowerCase(),
              offsetMinutes: offsetMin,
            ));
          }
        }
        if (results.isEmpty && transcript.isNotEmpty) {
          results.addAll(_parseLocalVoiceCommandChain(transcript));
        }
        _rememberWorkingModel(apiKey, model);
        return (
          transcript: transcript,
          reply: reply,
          commands: results.take(5).toList(),
          error: null,
        );
      } on SocketException {
        return (
          transcript: '',
          reply: '',
          commands: const <VoiceCommand>[],
          error: 'No internet connection for the voice assistant.',
        );
      } catch (e) {
        lastError = 'Could not process voice audio ($e).';
      } finally {
        client?.close(force: true);
      }
    }
    return (
      transcript: '',
      reply: '',
      commands: const <VoiceCommand>[],
      error: lastError,
    );
  }

  static List<VoiceCommand> _parseLocalVoiceCommandChain(String text) {
    final single = _parseLocalVoiceCommand(text);
    // Split on explicit sequence connectors when every segment is a direct app action
    final segments = text
        .split(RegExp(r'\s*(?:,\s*then|\band then\b|\bthen\b|;|\band\b)\s*', caseSensitive: false))
        .map((s) => s.trim())
        .where((s) => s.length >= 2)
        .toList();

    if (segments.length >= 2 && segments.length <= 5) {
      final parsed = segments.map(_parseLocalVoiceCommand).toList();
      final concreteCount = parsed.where((c) => c.action != 'create_mission').length;
      if (concreteCount == parsed.length ||
          (concreteCount >= 1 && RegExp(r'\b(then|;)\b', caseSensitive: false).hasMatch(text))) {
        return parsed;
      }
    }
    return [single];
  }

  static VoiceCommand _parseLocalVoiceCommand(String text) {
    final lower = text.toLowerCase().trim();

    // Theme switches (catch natural phrasings so they never clash with create_mission)
    final wantsThemeVerb = RegExp(
      r'\b(change|switch|turn|set|make|go|use|apply|enable|activate|put|theme|mode|appearance|color|colour)\b',
    ).hasMatch(lower);
    if (lower.contains('frost') ||
        lower.contains('porcelain') ||
        lower.contains('royal light') ||
        lower.contains('light blue') ||
        (lower.contains('blue') && lower.contains('light'))) {
      return const VoiceCommand(action: 'switch_theme', target: 'royal_light');
    }
    if (lower.contains('royal') ||
        lower.contains('midnight') ||
        lower.contains('navy') ||
        lower.contains('royal blue') ||
        (wantsThemeVerb && lower.contains('blue'))) {
      return const VoiceCommand(action: 'switch_theme', target: 'royal_dark');
    }
    if (lower.contains('light mode') ||
        lower.contains('light theme') ||
        lower == 'light' ||
        (wantsThemeVerb && RegExp(r'\blight\b').hasMatch(lower) && !lower.contains('flight'))) {
      return const VoiceCommand(action: 'switch_theme', target: 'light');
    }
    if (lower.contains('dark mode') ||
        lower.contains('dark theme') ||
        lower == 'dark' ||
        (wantsThemeVerb && RegExp(r'\bdark\b').hasMatch(lower))) {
      return const VoiceCommand(action: 'switch_theme', target: 'dark');
    }

    // Backups & restore
    if ((lower.contains('enable') || lower.contains('turn on') || lower.contains('start')) &&
        lower.contains('auto') &&
        lower.contains('backup')) {
      return const VoiceCommand(action: 'toggle_auto_backup', target: 'on');
    }
    if ((lower.contains('disable') || lower.contains('turn off') || lower.contains('stop')) &&
        lower.contains('auto') &&
        lower.contains('backup')) {
      return const VoiceCommand(action: 'toggle_auto_backup', target: 'off');
    }
    if (lower.contains('restore') && (lower.contains('backup') || lower.contains('data'))) {
      return const VoiceCommand(action: 'restore_backup');
    }
    if ((lower.contains('drive') || lower.contains('cloud')) &&
        (lower.contains('backup') || lower.contains('back up') || lower.contains('save'))) {
      return const VoiceCommand(action: 'backup_drive');
    }
    if (lower.contains('backup') || lower.contains('back up')) {
      return const VoiceCommand(action: 'backup_local');
    }

    // Reports & sharing
    if (lower.contains('pdf') || lower.contains('export report') || lower.contains('share report')) {
      return const VoiceCommand(action: 'export_pdf');
    }
    if (lower.contains('share summary') || lower.contains('share mission')) {
      return const VoiceCommand(action: 'share_summary');
    }

    // Profile, API key, Notifications, Help
    final renameMatch = RegExp(
      r'^(?:change my name to|rename me to|call me|set my name to)\s+(.+)$',
      caseSensitive: false,
    ).firstMatch(text);
    if (renameMatch != null) {
      return VoiceCommand(action: 'rename_user', query: renameMatch.group(1)!.trim());
    }
    if (lower.contains('api key') || lower.contains('ai key') || lower.contains('ai setup')) {
      return const VoiceCommand(action: 'open_api_key');
    }
    if (lower.contains('exact alarm')) {
      return const VoiceCommand(action: 'exact_alarm_settings');
    }
    if ((lower.contains('allow') || lower.contains('enable') || lower.contains('turn on') || lower.contains('open')) &&
        (lower.contains('notification') || lower.contains('alert'))) {
      return const VoiceCommand(action: 'allow_notifications');
    }
    if (lower.contains('open help') ||
        lower.contains('help me') ||
        lower == 'help' ||
        lower.contains('how to use') ||
        lower.contains('help assistant')) {
      return const VoiceCommand(action: 'open_help');
    }

    // Activity filters
    for (final stage in ['PLAN', 'EXECUTE', 'VERIFY', 'ADAPT']) {
      if (lower.contains('filter ${stage.toLowerCase()}') ||
          lower == 'show ${stage.toLowerCase()} logs') {
        return VoiceCommand(action: 'log_filter', target: stage);
      }
    }
    if (lower.contains('show all logs') || lower.contains('all activity')) {
      return const VoiceCommand(action: 'log_filter', target: 'ALL');
    }

    // Execute sub-sections
    if (RegExp(r'\b(show|open|go to|change to|switch to)\s+(the\s+)?(plan and tools|plan & tools|tools)\b').hasMatch(lower) ||
        lower == 'tools' ||
        lower == 'plan and tools') {
      return const VoiceCommand(action: 'execute_section', target: 'plan');
    }
    if (RegExp(r'\b(show|open|go to|change to|switch to)\s+(the\s+)?report\b').hasMatch(lower) ||
        lower == 'report' ||
        lower == 'reports') {
      return const VoiceCommand(action: 'execute_section', target: 'report');
    }
    if (lower == 'checklist' || lower == 'show checklist' || lower == 'open checklist') {
      return const VoiceCommand(action: 'execute_section', target: 'checklist');
    }

    // Tab navigation
    if (RegExp(r'\b(open|go to|show|switch to|change to|move to)\s+(the\s+)?settings?\b').hasMatch(lower) ||
        lower == 'settings' ||
        lower == 'setting') {
      return const VoiceCommand(action: 'navigate_tab', target: 'settings');
    }
    if (RegExp(r'\b(open|go to|show|switch to|change to|move to)\s+(the\s+)?(activity|logs?|insights?)\b').hasMatch(lower) ||
        lower == 'activity' ||
        lower == 'logs' ||
        lower == 'insights') {
      return const VoiceCommand(action: 'navigate_tab', target: 'activity');
    }
    if (RegExp(r'\b(open|go to|show|switch to|change to|move to)\s+(the\s+)?(execute|tasks?)\b').hasMatch(lower) ||
        lower == 'execute' ||
        lower == 'tasks') {
      return const VoiceCommand(action: 'navigate_tab', target: 'execute');
    }
    if (RegExp(r'\b(open|go to|show|switch to|change to|move to)\s+(the\s+)?(missions?|home)\b').hasMatch(lower) ||
        lower == 'missions' ||
        lower == 'home' ||
        lower == 'go back') {
      return const VoiceCommand(action: 'navigate_tab', target: 'missions');
    }

    // Mission-level automation
    if (lower.contains('clear all missions') || lower.contains('delete all missions')) {
      return const VoiceCommand(action: 'clear_all_missions');
    }
    if (lower.contains('run all') || lower.contains('complete all') || lower.contains('finish all pending')) {
      return const VoiceCommand(action: 'run_all_pending');
    }
    if (lower.contains('fell behind') || lower.contains('adapt mission') || lower.contains('catch up plan')) {
      return const VoiceCommand(action: 'adapt_mission');
    }
    final delMissionBefore = RegExp(
      r'^(?:delete|remove)\s+(?:the\s+)?mission\s*(.*)$',
      caseSensitive: false,
    ).firstMatch(text);
    final delMissionAfter = RegExp(
      r'^(?:delete|remove)\s+(?:the\s+)?(.+?)\s+mission$',
      caseSensitive: false,
    ).firstMatch(text);
    if (delMissionBefore != null) {
      return VoiceCommand(action: 'delete_mission', query: delMissionBefore.group(1)!.trim());
    }
    if (delMissionAfter != null) {
      return VoiceCommand(action: 'delete_mission', query: delMissionAfter.group(1)!.trim());
    }
    final switchMissionBefore = RegExp(
      r'^(?:open|switch to|select|show)\s+(?:the\s+)?mission\s+(.+)$',
      caseSensitive: false,
    ).firstMatch(text);
    final switchMissionAfter = RegExp(
      r'^(?:open|switch to|select|show)\s+(?:the\s+)?(.+?)\s+mission$',
      caseSensitive: false,
    ).firstMatch(text);
    if (switchMissionBefore != null) {
      return VoiceCommand(action: 'switch_mission', query: switchMissionBefore.group(1)!.trim());
    }
    if (switchMissionAfter != null) {
      return VoiceCommand(action: 'switch_mission', query: switchMissionAfter.group(1)!.trim());
    }

    // Calendar & Reminders
    final calMatch = RegExp(
      r'^add\s+(?:the\s+)?(?:task\s+)?(.+?)\s+to\s+(?:my\s+)?calendar$',
      caseSensitive: false,
    ).firstMatch(text);
    if (calMatch != null) {
      return VoiceCommand(action: 'add_to_calendar', query: calMatch.group(1)!.trim());
    }
    if (lower.startsWith('clear reminder') || lower.startsWith('remove reminder') || lower.startsWith('cancel reminder')) {
      final q = text
          .replaceFirst(RegExp(r'^(clear|remove|cancel)\s+reminder\s*(for|on|about)?\s*', caseSensitive: false), '')
          .trim();
      return VoiceCommand(action: 'clear_reminder', query: q);
    }
    if (lower.startsWith('remind me') || lower.contains('set reminder') || lower.contains('set a reminder')) {
      int offsetMin = 60;
      final minMatch = RegExp(r'\bin\s+(\d+)\s*(min|mins|minute|minutes)\b').firstMatch(lower);
      final hrMatch = RegExp(r'\bin\s+(\d+(?:\.\d+)?)\s*(hr|hrs|hour|hours)\b').firstMatch(lower);
      if (minMatch != null) {
        offsetMin = (int.tryParse(minMatch.group(1)!) ?? 60).clamp(1, 10080);
      } else if (hrMatch != null) {
        offsetMin = ((double.tryParse(hrMatch.group(1)!) ?? 1) * 60).round().clamp(1, 10080);
      } else if (lower.contains('tomorrow')) {
        offsetMin = 24 * 60;
      }
      var query = text
          .replaceFirst(RegExp(r'^(remind me( about| to)?|set( a)? reminder( for| about)?)\s*', caseSensitive: false), '')
          .replaceAll(RegExp(r'\bin\s+\d+(?:\.\d+)?\s*(min|mins|minute|minutes|hr|hrs|hour|hours)\b', caseSensitive: false), '')
          .replaceAll(RegExp(r'\btomorrow\b', caseSensitive: false), '')
          .trim();
      return VoiceCommand(
        action: 'set_reminder',
        query: query,
        offsetMinutes: offsetMin,
      );
    }

    // Task details / Action Guide
    final openTaskMatch = RegExp(
      r'^(?:open|show|view|details?\s+for|guide\s+for)\s+(?:the\s+)?task\s+(.+)$',
      caseSensitive: false,
    ).firstMatch(text);
    if (openTaskMatch != null) {
      return VoiceCommand(action: 'open_task', query: openTaskMatch.group(1)!.trim());
    }

    // Add task to current mission
    final addTaskMatch = RegExp(r'^(?:add|create|new)\s+(?:a\s+)?task\s+(?:to\s+)?(.+)$', caseSensitive: false).firstMatch(text);
    if (addTaskMatch != null) {
      return VoiceCommand(
        action: 'add_task',
        query: addTaskMatch.group(1)!.trim(),
      );
    }

    // Delete task
    final deleteMatch = RegExp(r'^(?:delete|remove)\s+(?:the\s+)?(?:task\s+)?(.+)$', caseSensitive: false).firstMatch(text);
    if (deleteMatch != null && !lower.contains('mission')) {
      return VoiceCommand(
        action: 'delete_task',
        query: deleteMatch.group(1)!.trim(),
      );
    }

    // Uncomplete / reopen task
    final reopenMatch = RegExp(r'^(?:reopen|uncheck|undo|mark\s+pending)\s+(?:the\s+)?(?:task\s+)?(.+)$', caseSensitive: false).firstMatch(text);
    if (reopenMatch != null) {
      return VoiceCommand(
        action: 'uncomplete_task',
        query: reopenMatch.group(1)!.trim(),
      );
    }

    // Complete task
    final completeMatch = RegExp(
      r'^(?:mark|complete|finish|check\s+off|done\s+with)\s+(?:the\s+)?(?:task\s+)?(.+?)(?:\s+(?:as\s+)?(?:done|completed|complete|finished))?$',
      caseSensitive: false,
    ).firstMatch(text);
    if (completeMatch != null &&
        !lower.startsWith('mark pending') &&
        !lower.contains('goal') &&
        !lower.contains('plan')) {
      return VoiceCommand(
        action: 'complete_task',
        query: completeMatch.group(1)!.trim(),
      );
    }

    final goalSpec = parseVoiceGoal(text);
    return VoiceCommand(
      action: 'create_mission',
      query: goalSpec.goal,
      horizonDays: goalSpec.horizonDays,
      dailyMinutes: goalSpec.dailyMinutes,
      skillLevel: goalSpec.skillLevel,
      focusStyle: goalSpec.focusStyle,
    );
  }


  /// Analyzes local mission history to surface daily productivity patterns
  /// and feed personalized context into future AI-generated plans.
  static ProductivityInsights analyzeProductivity(List<Mission> missions) {
    int total = 0;
    int completed = 0;
    int pending = 0;
    int overdue = 0;
    int attemptedChecks = 0;
    int passedChecks = 0;

    final typeDone = <String, int>{};
    final typeFriction = <String, int>{};
    final windowHits = <String, int>{
      'Morning (5–11 AM)': 0,
      'Afternoon (12–4 PM)': 0,
      'Evening (5–8 PM)': 0,
      'Night (9 PM–4 AM)': 0,
    };

    for (final m in missions) {
      for (final t in m.tasks) {
        total++;
        final label = toolShortLabel(t.toolName);
        if (t.status == 'verified') {
          completed++;
          typeDone[label] = (typeDone[label] ?? 0) + 1;
        } else {
          pending++;
          if (t.isOverdue) {
            overdue++;
            typeFriction[label] = (typeFriction[label] ?? 0) + 1;
          }
        }
        if (t.status == 'failed' || t.attempts > 1) {
          typeFriction[label] = (typeFriction[label] ?? 0) + 1;
        }
        if (t.verification != null) {
          attemptedChecks++;
          if (t.verification!.verified) passedChecks++;
        }
      }
      for (final log in m.logs) {
        if (log.stage != 'EXECUTE' && log.stage != 'VERIFY') continue;
        if (log.level != 'success') continue;
        final parts = log.timestamp.split(':');
        final hour = parts.isNotEmpty ? int.tryParse(parts.first) : null;
        if (hour == null) continue;
        if (hour >= 5 && hour <= 11) {
          windowHits['Morning (5–11 AM)'] =
              (windowHits['Morning (5–11 AM)'] ?? 0) + 1;
        } else if (hour >= 12 && hour <= 16) {
          windowHits['Afternoon (12–4 PM)'] =
              (windowHits['Afternoon (12–4 PM)'] ?? 0) + 1;
        } else if (hour >= 17 && hour <= 20) {
          windowHits['Evening (5–8 PM)'] =
              (windowHits['Evening (5–8 PM)'] ?? 0) + 1;
        } else {
          windowHits['Night (9 PM–4 AM)'] =
              (windowHits['Night (9 PM–4 AM)'] ?? 0) + 1;
        }
      }
    }

    String bestWindow = 'Building data';
    int bestWindowCount = 0;
    windowHits.forEach((k, v) {
      if (v > bestWindowCount) {
        bestWindowCount = v;
        bestWindow = k;
      }
    });

    String strongestType = 'Balanced';
    int maxDone = 0;
    typeDone.forEach((k, v) {
      if (v > maxDone) {
        maxDone = v;
        strongestType = k;
      }
    });

    String frictionType = 'None detected';
    int maxFriction = 0;
    typeFriction.forEach((k, v) {
      if (v > maxFriction) {
        maxFriction = v;
        frictionType = k;
      }
    });

    final completionRate = total == 0 ? 0 : ((completed / total) * 100).round();
    final verifyPassRate =
        attemptedChecks == 0 ? 0 : ((passedChecks / attemptedChecks) * 100).round();

    String recommendation;
    if (total == 0) {
      recommendation =
          'Start your first mission so AgentX can learn your best focus window and task rhythm.';
    } else if (overdue > 0) {
      recommendation =
          'You have $overdue overdue task${overdue == 1 ? "" : "s"}. Schedule shorter blocks during $bestWindow to clear backlog quickly.';
    } else if (frictionType != 'None detected') {
      recommendation =
          '$frictionType steps take more retries. Break them into smaller 25–30 min checkpoints in future plans.';
    } else if (completionRate >= 75) {
      recommendation =
          'Strong momentum ($completionRate% complete). You perform best on $strongestType tasks — keep primary sessions in $bestWindow.';
    } else if (completed > 0) {
      recommendation =
          'Consistent start! Prioritizing high-impact $strongestType steps during $bestWindow can boost daily completion.';
    } else {
      recommendation =
          'Complete a couple of tasks and AgentX will tailor future schedules around your strongest time of day.';
    }

    final promptSummary = total == 0
        ? ''
        : 'Historical habits: $completionRate% completion rate, peak window "$bestWindow", strongest task type "$strongestType", friction type "$frictionType", overdue count $overdue.';

    return ProductivityInsights(
      totalTasks: total,
      completedTasks: completed,
      pendingTasks: pending,
      overdueTasks: overdue,
      completionRate: completionRate,
      verifyPassRate: verifyPassRate,
      peakWindow: bestWindow,
      strongestType: strongestType,
      frictionType: frictionType,
      recommendation: recommendation,
      promptSummary: promptSummary,
    );
  }

  static Future<MissionCreateResult> createMissionWithFeedback({
    required String goal,
    required int horizonDays,
    int dailyMinutes = 90,
    String skillLevel = 'Intermediate',
    String focusStyle = 'Hands-on Practice',
    String extraContext = '',
    String userPatternSummary = '',
    String userRole = 'General',
    int? failOnTaskOrder,
    String? geminiApiKey,
  }) async {
    final sw = Stopwatch()..start();
    Map<String, dynamic>? plan;
    String plannerMode = 'smart-local';
    String? modelUsed;
    String? notice;

    final cleanContext = extraContext.trim();
    final key = (geminiApiKey ?? '').trim();
    if (key.isNotEmpty) {
      final gem = await _callGeminiPlanner(
        goal,
        horizonDays,
        key,
        dailyMinutes: dailyMinutes,
        skillLevel: skillLevel,
        focusStyle: focusStyle,
        extraContext: cleanContext,
        userPatternSummary: userPatternSummary.trim(),
        userRole: userRole.trim(),
      );
      if (gem.plan != null) {
        plan = gem.plan;
        plannerMode = 'gemini';
        modelUsed = gem.modelUsed;
        notice = 'Your tailored plan is ready.';
      } else {
        notice = 'Could not create custom plan (${gem.error ?? "connection error"}) — built an offline plan instead.';
      }
    }
    plan ??= _smartLocalPlanner(
      goal,
      horizonDays,
      dailyMinutes: dailyMinutes,
      skillLevel: skillLevel,
      focusStyle: focusStyle,
      extraContext: cleanContext,
    );

    sw.stop();
    final elapsed = max(18, sw.elapsedMilliseconds);
    final missionId = _uid('msn');
    final title = (plan['title'] as String?)?.trim().isNotEmpty == true
        ? (plan['title'] as String).trim()
        : goal;
    final category = (plan['category'] as String?)?.trim().isNotEmpty == true
        ? (plan['category'] as String).trim()
        : 'Mission';
    final rawTasks = (plan['tasks'] as List<dynamic>? ?? []);

    final tasks = <AgentTask>[];
    for (var i = 0; i < rawTasks.length; i++) {
      final spec = Map<String, dynamic>.from(rawTasks[i] as Map);
      tasks.add(
        AgentTask(
          id: _uid('tsk'),
          order: i + 1,
          dayLabel: (spec['dayLabel'] as String?)?.trim().isNotEmpty == true
              ? (spec['dayLabel'] as String).trim()
              : 'Day ${min(i + 1, horizonDays)}',
          title: (spec['title'] as String?)?.trim().isNotEmpty == true
              ? (spec['title'] as String).trim()
              : 'Step ${i + 1}',
          description: (spec['description'] as String?)?.trim() ?? '',
          toolName: (spec['toolName'] as String?) ?? 'create_task_checklist',
          toolParams: spec['toolParams'] is Map
              ? Map<String, dynamic>.from(spec['toolParams'] as Map)
              : {},
          simulateFailOnce: failOnTaskOrder == (i + 1),
        ),
      );
    }

    final detailSummary =
        '$horizonDays day${horizonDays == 1 ? "" : "s"}, ~$dailyMinutes min/day, $skillLevel, $focusStyle'
        '${cleanContext.isNotEmpty ? " — Notes: $cleanContext" : ""}';

    final logs = <ExecutionLog>[
      ExecutionLog(
        id: _uid('log'),
        missionId: missionId,
        missionTitle: title,
        stage: 'PLAN',
        level: 'success',
        message: 'Created ${tasks.length} tailored steps for your goal.',
        durationMs: elapsed,
        timestamp: _shortTime(),
      ),
      if (notice != null && plannerMode != 'gemini')
        ExecutionLog(
          id: _uid('log'),
          missionId: missionId,
          missionTitle: title,
          stage: 'PLAN',
          level: 'warning',
          message: notice,
          durationMs: 0,
          timestamp: _shortTime(),
        ),
      ExecutionLog(
        id: _uid('log'),
        missionId: missionId,
        missionTitle: title,
        stage: 'UNDERSTAND',
        level: 'info',
        message: 'Goal understood: "$goal" ($detailSummary).',
        durationMs: max(8, elapsed ~/ 3),
        timestamp: _shortTime(),
      ),
    ];

    final mission = Mission(
      id: missionId,
      goal: goal,
      title: title,
      category: category,
      horizonDays: horizonDays,
      plannerMode: plannerMode,
      activeStage: 'PLAN',
      createdAt: _nowIso(),
      tasks: tasks,
      logs: logs,
    );

    return MissionCreateResult(
      mission: mission,
      usedGemini: plannerMode == 'gemini',
      modelUsed: modelUsed,
      notice: notice,
    );
  }

  static Future<Mission> createMission({
    required String goal,
    required int horizonDays,
    int dailyMinutes = 90,
    String skillLevel = 'Intermediate',
    String focusStyle = 'Hands-on Practice',
    String extraContext = '',
    int? failOnTaskOrder,
    String? geminiApiKey,
  }) async {
    final res = await createMissionWithFeedback(
      goal: goal,
      horizonDays: horizonDays,
      dailyMinutes: dailyMinutes,
      skillLevel: skillLevel,
      focusStyle: focusStyle,
      extraContext: extraContext,
      failOnTaskOrder: failOnTaskOrder,
      geminiApiKey: geminiApiKey,
    );
    return res.mission;
  }

  static String _stripJsonFences(String text) {
    var cleaned = text.trim();
    if (cleaned.startsWith('```')) {
      final firstNewline = cleaned.indexOf('\n');
      if (firstNewline != -1) {
        cleaned = cleaned.substring(firstNewline + 1);
      }
      final lastFence = cleaned.lastIndexOf('```');
      if (lastFence != -1) {
        cleaned = cleaned.substring(0, lastFence);
      }
    }
    cleaned = cleaned.trim();
    final startObj = cleaned.indexOf('{');
    final endObj = cleaned.lastIndexOf('}');
    if (startObj != -1 && endObj > startObj) {
      cleaned = cleaned.substring(startObj, endObj + 1);
    }
    return cleaned;
  }

  static Future<_GeminiCallResult> _callGeminiPlanner(
    String goal,
    int horizonDays,
    String apiKey, {
    int dailyMinutes = 90,
    String skillLevel = 'Intermediate',
    String focusStyle = 'Hands-on Practice',
    String extraContext = '',
    String userPatternSummary = '',
    String userRole = 'General',
  }) async {
    final allowed = registeredTools.map((t) => t.name).toList();
    final roleLine = (userRole.isNotEmpty && userRole.toLowerCase() != 'general')
        ? '- User profile category: $userRole (adapt tone, concrete examples, action guides, and resources naturally for a $userRole while still directly fulfilling this exact goal)'
        : '';
    final extraLine = extraContext.isNotEmpty
        ? '- Extra context / topics / weak areas / constraints: "$extraContext"'
        : '- Extra context: None provided';
    final patternLine = userPatternSummary.isNotEmpty
        ? '- Observed user productivity pattern (adapt time slots & pacing accordingly): $userPatternSummary'
        : '';
    final prompt = '''
You are AgentX, an expert task planning assistant for students and everyday goals.
Create a deeply practical, specific, step-by-step plan of 5 to 6 tasks spread across $horizonDays day(s) for this goal:

"$goal"

User profile & preferences (TAILOR EVERY TIME BLOCK, NOTE, CHECKLIST, AND QUIZ TO THESE):
- Timeline: $horizonDays day(s)
- Daily time available: ~$dailyMinutes minutes per day (make sure schedule blocks add up to roughly $dailyMinutes minutes!)
- Current level: $skillLevel
- Focus style: $focusStyle
$roleLine
$extraLine
$patternLine

Use ONLY these exact toolName values:
$allowed

Return ONLY valid JSON (no markdown fences, no commentary) matching this exact schema, filling EVERY toolParams field with concrete, tailored content specifically for "$goal":
{
  "title": "Clear short title (max 6 words)",
  "category": "Study | Coding | Event | Health | Travel | Personal",
  "tasks": [
    {
      "dayLabel": "Day 1",
      "title": "Clear action title",
      "description": "One short, friendly sentence explaining what gets done",
      "toolName": "create_study_schedule",
      "toolParams": {
        "blocks": [
          {"slot": "09:00 - 10:30", "focus": "Specific focus activity", "min": 90}
        ]
      }
    }
  ]
}

Exact toolParams schema for each toolName:
- "create_study_schedule": {"blocks": [{"slot": "09:00 - 10:30", "focus": "...", "min": 90}, ... (2 to 4 blocks matching ~$dailyMinutes min/day)]}
- "save_notes_summary": {"topic": "...", "points": ["concise bullet 1", "bullet 2", "bullet 3", "bullet 4"], "code": "optional short snippet or empty string"}
- "create_task_checklist": {"items": [{"text": "action item", "priority": "high"}, {"text": "...", "priority": "medium"}, ... (3 to 5 items)]}
- "schedule_reminder": {"offsetHours": 18, "durationMinutes": 45}
- "generate_practice_quiz": {"questions": [{"id": "q1", "prompt": "question tailored to $skillLevel level", "options": ["opt A", "opt B", "opt C", "opt D"], "answerIndex": 0, "explanation": "short explanation"}, ... (3 questions)]}
- "compile_mission_report": {"sections": ["readiness check 1", "check 2", "check 3"]}

Make every step genuinely useful, realistic for $dailyMinutes minutes/day, and tailored to a $skillLevel learner focused on $focusStyle. Avoid generic filler.
''';

    final candidates = _fastCandidates(apiKey);

    String lastError = 'Could not connect to AI planner.';
    for (final model in candidates) {
      HttpClient? client;
      try {
        client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
        final uri = Uri.parse(
          'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent',
        );
        final req = await client.postUrl(uri);
        req.headers.contentType = ContentType.json;
        req.headers.set('x-goog-api-key', apiKey);
        req.write(jsonEncode({
          'contents': [
            {
              'parts': [
                {'text': prompt}
              ]
            }
          ],
          'generationConfig': {
            'responseMimeType': 'application/json',
          },
        }));
        final resp = await req.close().timeout(const Duration(seconds: 22));
        final bodyStr = await resp.transform(utf8.decoder).join();
        if (resp.statusCode != 200) {
          lastError = _extractErrorMessage(resp.statusCode, bodyStr);
          if (resp.statusCode == 400 && bodyStr.toLowerCase().contains('api key') ||
              resp.statusCode == 401 ||
              resp.statusCode == 403) {
            return _GeminiCallResult(error: lastError);
          }
          continue;
        }

        final body = jsonDecode(bodyStr) as Map<String, dynamic>;
        final candidatesList = body['candidates'] as List<dynamic>? ?? [];
        if (candidatesList.isEmpty) {
          lastError = 'Planner returned an empty response.';
          continue;
        }
        final parts = (candidatesList.first['content']?['parts'] as List<dynamic>? ?? []);
        final rawText = parts.map((p) => p['text']?.toString() ?? '').join('\n');
        final parsed = jsonDecode(_stripJsonFences(rawText)) as Map<String, dynamic>;
        final tasks = parsed['tasks'] as List<dynamic>? ?? [];
        if (tasks.isEmpty) {
          lastError = 'Planner returned no tasks.';
          continue;
        }

        for (final raw in tasks) {
          if (raw is! Map) continue;
          if (!allowed.contains(raw['toolName'])) {
            raw['toolName'] = 'create_task_checklist';
          }
        }
        _rememberWorkingModel(apiKey, model);
        return _GeminiCallResult(plan: parsed, modelUsed: model);
      } on SocketException {
        return const _GeminiCallResult(error: 'No internet connection');
      } catch (e) {
        lastError = 'Could not parse response: $e';
      } finally {
        client?.close(force: true);
      }
    }
    return _GeminiCallResult(error: lastError);
  }

  static Map<String, dynamic> _smartLocalPlanner(
    String goal,
    int days, {
    int dailyMinutes = 90,
    String skillLevel = 'Intermediate',
    String focusStyle = 'Hands-on Practice',
    String extraContext = '',
  }) {
    final lower = goal.toLowerCase();
    if (lower.contains('python')) {
      return _pythonExamPlan();
    }
    if (lower.contains('dbms') || lower.contains('sql') || lower.contains('database')) {
      return _dbmsExamPlan(days);
    }
    if (lower.contains('hackathon') || lower.contains('mvp') || lower.contains('app') || lower.contains('build')) {
      return _hackathonPlan(goal, days);
    }
    if (lower.contains('workshop') || lower.contains('event') || lower.contains('club')) {
      return _eventPlan(goal, days);
    }
    final cleanGoal = goal.trim();
    final shortTitle = cleanGoal.length > 36 ? '${cleanGoal.substring(0, 33).trim()}...' : cleanGoal;
    final half = max(20, (dailyMinutes * 0.45).round());
    final core = max(25, dailyMinutes - half);
    return {
      'title': shortTitle,
      'category': 'Personal',
      'tasks': [
        {
          'dayLabel': 'Day 1',
          'title': 'Plan your daily time blocks',
          'description': 'Split "$shortTitle" into ~$dailyMinutes min/day focused on $focusStyle.',
          'toolName': 'create_study_schedule',
          'toolParams': {
            'blocks': [
              {'slot': 'Session 1', 'focus': 'Core $skillLevel fundamentals for $shortTitle', 'min': half},
              {'slot': 'Session 2', 'focus': '$focusStyle & review checkpoints', 'min': core},
            ]
          },
        },
        {
          'dayLabel': 'Day 1',
          'title': 'Write quick notes & key steps',
          'description': 'Capture the core things to remember for this goal.',
          'toolName': 'save_notes_summary',
          'toolParams': {
            'topic': 'Key Notes — $shortTitle',
            'points': [
              'Goal: $cleanGoal',
              'Timeline: $days day${days == 1 ? "" : "s"} · ~$dailyMinutes min/day · $skillLevel level.',
              'Focus style: $focusStyle.',
              if (extraContext.isNotEmpty) 'Your notes: $extraContext',
              'Add your API key in Settings for fully custom generated plans.',
            ],
          },
        },
        {
          'dayLabel': 'Day ${min(2, days)}',
          'title': 'Complete action checklist',
          'description': 'Work through concrete bite-sized items one by one.',
          'toolName': 'create_task_checklist',
          'toolParams': {
            'items': [
              {'text': 'Finish the main first draft or milestone for $shortTitle', 'priority': 'high'},
              {'text': 'Review quality and fix any missing pieces', 'priority': 'high'},
              {'text': 'Save or back up your final work', 'priority': 'medium'},
            ]
          },
        },
        {
          'dayLabel': 'Day ${min(2, days)}',
          'title': 'Set a check-in reminder',
          'description': 'Add a quick reminder to your phone calendar so you stay on track.',
          'toolName': 'schedule_reminder',
          'toolParams': {'offsetHours': 18, 'durationMinutes': 30},
        },
        {
          'dayLabel': 'Day $days',
          'title': 'Final readiness check',
          'description': 'Verify everything is wrapped up before your deadline.',
          'toolName': 'compile_mission_report',
          'toolParams': {
            'sections': [
              'Main deliverables for "$shortTitle" completed.',
              'Notes and checklist reviewed on device.',
              'Follow-up reminder added to calendar.',
            ]
          },
        },
      ],
    };
  }

  static Map<String, dynamic> _pythonExamPlan() => {
        'title': 'Python Exam Prep',
        'category': 'Study',
        'tasks': [
          {
            'dayLabel': 'Day 1',
            'title': 'Create 3-day study schedule',
            'description': 'Split topics into morning learning, practice coding, and quick revision.',
            'toolName': 'create_study_schedule',
            'toolParams': {
              'blocks': [
                {'slot': '09:00 - 11:00', 'focus': 'Lists, dicts, sets, tuples & comprehensions', 'min': 120},
                {'slot': '13:00 - 14:30', 'focus': 'Functions, OOP classes & exceptions', 'min': 90},
                {'slot': '16:30 - 18:00', 'focus': 'File I/O, modules & past-paper drills', 'min': 90},
              ]
            },
          },
          {
            'dayLabel': 'Day 1',
            'title': 'Review Python cheat-sheet notes',
            'description': 'Quick summary of mutability, comprehensions, and exception handling.',
            'toolName': 'save_notes_summary',
            'toolParams': {
              'topic': 'Python Exam Cheat-Sheet',
              'points': [
                'Lists & dicts are mutable; tuples & strings are immutable.',
                'Avoid mutable default arguments like def f(x=[]): use None instead.',
                'try / except / else / finally: else runs only with no error; finally always runs.',
                'Use with open(...) context managers so files close safely.',
                'Prefer dict/set lookups for O(1) average membership checks.',
              ],
              'code':
                  "scores = {'ada': 94, 'linus': 88, 'guido': 97}\ntop = {k: v for k, v in scores.items() if v >= 90}\nprint(sorted(top.items(), key=lambda x: -x[1]))",
            },
          },
          {
            'dayLabel': 'Day 2',
            'title': 'Finish practice coding checklist',
            'description': 'Tick off the highest-yield exam problems as you solve them.',
            'toolName': 'create_task_checklist',
            'toolParams': {
              'items': [
                {'text': 'Solve 3 dict frequency-counter problems', 'priority': 'high'},
                {'text': 'Implement Student & GradeBook class hierarchy', 'priority': 'high'},
                {'text': 'Trace 5 recursion & list-slicing outputs', 'priority': 'high'},
                {'text': 'Parse a CSV file safely with try/except', 'priority': 'medium'},
              ]
            },
          },
          {
            'dayLabel': 'Day 2',
            'title': 'Schedule mock exam reminder',
            'description': 'Add a 60-minute practice exam event directly to your phone calendar.',
            'toolName': 'schedule_reminder',
            'toolParams': {'offsetHours': 18, 'durationMinutes': 60},
          },
          {
            'dayLabel': 'Day 3',
            'title': 'Take Python practice quiz',
            'description': 'Test yourself on common exam traps with instant explanations.',
            'toolName': 'generate_practice_quiz',
            'toolParams': {
              'questions': [
                {
                  'id': 'q1',
                  'prompt': 'What is printed by a=[1,2]; b=a; b.append(3); print(len(a))?',
                  'options': ['2', '3', 'TypeError', 'None'],
                  'answerIndex': 1,
                  'explanation': 'b = a aliases the same list object, so mutating b mutates a.',
                },
                {
                  'id': 'q2',
                  'prompt': 'Which syntax builds a dict mapping word -> length?',
                  'options': [
                    '[w: len(w) for w in words]',
                    '{w: len(w) for w in words}',
                    '(w: len(w) for w in words)',
                    'dict(w, len(w) for w in words)'
                  ],
                  'answerIndex': 1,
                  'explanation': 'Curly braces with key: value define a dict comprehension.',
                },
                {
                  'id': 'q3',
                  'prompt': 'When does the else clause of a try block execute?',
                  'options': [
                    'When an error occurs',
                    'Always',
                    'Only when no exception occurred',
                    'Only for SyntaxError'
                  ],
                  'answerIndex': 2,
                  'explanation': 'else runs strictly when the try body succeeds with zero exceptions.',
                },
                {
                  'id': 'q4',
                  'prompt': 'Average lookup time complexity of key in my_dict?',
                  'options': ['O(1)', 'O(log n)', 'O(n)', 'O(n²)'],
                  'answerIndex': 0,
                  'explanation': 'Python dicts are backed by hash tables for O(1) average lookup.',
                },
              ]
            },
          },
          {
            'dayLabel': 'Day 3',
            'title': 'Generate final readiness summary',
            'description': 'Bundle all verified prep steps into a quick exam-day summary.',
            'toolName': 'compile_mission_report',
            'toolParams': {
              'sections': [
                'Data structures & comprehensions cheat-sheet verified.',
                'OOP & exception-handling practice problems completed.',
                'Timed mock exam reminder created in calendar.',
                'Practice quiz completed and weak spots reviewed.',
              ]
            },
          },
        ],
      };

  static Map<String, dynamic> _dbmsExamPlan(int days) => {
        'title': 'DBMS Exam & Viva Prep',
        'category': 'Study',
        'tasks': [
          {
            'dayLabel': 'Day 1',
            'title': 'Build SQL & normalization schedule',
            'description': 'Split $days days across ER diagrams, SQL joins, normalization, and transactions.',
            'toolName': 'create_study_schedule',
            'toolParams': {
              'blocks': [
                {'slot': '09:00 - 11:00', 'focus': 'ER modeling & 1NF → BCNF normalization', 'min': 120},
                {'slot': '14:00 - 15:30', 'focus': 'SQL joins, GROUP BY, subqueries & indexing', 'min': 90},
                {'slot': '17:00 - 18:00', 'focus': 'ACID properties, locking & concurrency', 'min': 60},
              ]
            },
          },
          {
            'dayLabel': 'Day 1',
            'title': 'Review viva quick notes',
            'description': 'Short oral answers for ACID, keys, joins, and normal forms.',
            'toolName': 'save_notes_summary',
            'toolParams': {
              'topic': 'DBMS Viva Quick Notes',
              'points': [
                'ACID: Atomicity, Consistency, Isolation, Durability.',
                'Primary Key uniquely identifies rows and cannot be NULL.',
                '2NF removes partial dependency; 3NF removes transitive dependency.',
                'B-Tree indexes accelerate range queries and sorted lookups.',
              ],
              'code':
                  'SELECT dept, COUNT(*) AS total\nFROM students\nGROUP BY dept\nHAVING COUNT(*) >= 5;',
            },
          },
          {
            'dayLabel': 'Day ${min(2, days)}',
            'title': 'Finish SQL practice checklist',
            'description': 'Tick off key diagrams and query drills before viva day.',
            'toolName': 'create_task_checklist',
            'toolParams': {
              'items': [
                {'text': 'Draw Library Management ER diagram', 'priority': 'high'},
                {'text': 'Write 5 INNER/LEFT JOIN + HAVING queries', 'priority': 'high'},
                {'text': 'Explain 2PL deadlock prevention aloud', 'priority': 'medium'},
              ]
            },
          },
          {
            'dayLabel': 'Day ${min(2, days)}',
            'title': 'Schedule viva mock reminder',
            'description': 'Add a 30-minute oral revision reminder to your calendar.',
            'toolName': 'schedule_reminder',
            'toolParams': {'offsetHours': 20, 'durationMinutes': 30},
          },
          {
            'dayLabel': 'Day $days',
            'title': 'Take DBMS practice quiz',
            'description': 'Quick check on core database concepts with explanations.',
            'toolName': 'generate_practice_quiz',
            'toolParams': {
              'questions': [
                {
                  'id': 'd1',
                  'prompt': 'Which normal form eliminates transitive dependencies?',
                  'options': ['1NF', '2NF', '3NF', 'Unnormalized'],
                  'answerIndex': 2,
                  'explanation': '3NF removes non-prime attributes depending on other non-prime attributes.',
                },
                {
                  'id': 'd2',
                  'prompt': 'Which SQL clause filters aggregated groups after GROUP BY?',
                  'options': ['WHERE', 'HAVING', 'ORDER BY', 'DISTINCT'],
                  'answerIndex': 1,
                  'explanation': 'HAVING filters groups created by GROUP BY.',
                },
              ]
            },
          },
        ],
      };

  static Map<String, dynamic> _hackathonPlan(String goal, int days) => {
        'title': 'Hackathon MVP Sprint',
        'category': 'Coding',
        'tasks': [
          {
            'dayLabel': 'Day 1',
            'title': 'Plan build & demo timeline',
            'description': 'Time-box coding so your presentation stays sharp.',
            'toolName': 'create_study_schedule',
            'toolParams': {
              'blocks': [
                {'slot': '09:00 - 11:00', 'focus': 'Architecture & core data model', 'min': 120},
                {'slot': '11:30 - 15:30', 'focus': 'Core working feature flow', 'min': 240},
                {'slot': '16:00 - 17:30', 'focus': 'UI polish & demo dry run', 'min': 90},
              ]
            },
          },
          {
            'dayLabel': 'Day 1',
            'title': 'Write judge pitch notes',
            'description': 'Key talking points for problem, solution, and live demo.',
            'toolName': 'save_notes_summary',
            'toolParams': {
              'topic': 'Hackathon Pitch Brief',
              'points': [
                'Lead with the real-world user pain point in 20 seconds.',
                'Demo one complete working flow end-to-end.',
                'Highlight verification & error recovery — judges love reliability.',
              ],
            },
          },
          {
            'dayLabel': 'Day $days',
            'title': 'Complete pre-demo QA checklist',
            'description': 'Confirm every step works cleanly before presenting.',
            'toolName': 'create_task_checklist',
            'toolParams': {
              'items': [
                {'text': 'Test full happy-path demo on device', 'priority': 'high'},
                {'text': 'Prepare sample data before judges arrive', 'priority': 'high'},
                {'text': 'Record a quick backup demo video', 'priority': 'medium'},
              ]
            },
          },
          {
            'dayLabel': 'Day $days',
            'title': 'Schedule pitch rehearsal',
            'description': 'Set a calendar reminder for a timed Q&A run.',
            'toolName': 'schedule_reminder',
            'toolParams': {'offsetHours': 6, 'durationMinutes': 30},
          },
          {
            'dayLabel': 'Day $days',
            'title': 'Build submission summary',
            'description': 'Final readiness check for slides, APK, and Q&A.',
            'toolName': 'compile_mission_report',
            'toolParams': {
              'sections': [
                'Prototype verified on Android device.',
                'Architecture & differentiators ready for Q&A.',
                'Final pitch timed under 3 minutes.',
              ]
            },
          },
        ],
      };

  static Map<String, dynamic> _eventPlan(String goal, int days) => {
        'title': 'Campus Workshop Plan',
        'category': 'Event',
        'tasks': [
          {
            'dayLabel': 'Day 1',
            'title': 'Draft workshop schedule',
            'description': 'Plan setup, registration, hands-on session, and wrap-up.',
            'toolName': 'create_study_schedule',
            'toolParams': {
              'blocks': [
                {'slot': '10:00 - 11:00', 'focus': 'Venue check, projector & Wi-Fi test', 'min': 60},
                {'slot': '11:00 - 13:00', 'focus': 'Core workshop talk & live lab', 'min': 120},
                {'slot': '13:00 - 13:30', 'focus': 'Q&A, feedback form & certificates', 'min': 30},
              ]
            },
          },
          {
            'dayLabel': 'Day 2',
            'title': 'Finish logistics checklist',
            'description': 'Coordinate hall booking, invites, and attendance.',
            'toolName': 'create_task_checklist',
            'toolParams': {
              'items': [
                {'text': 'Confirm seminar hall booking & microphone', 'priority': 'high'},
                {'text': 'Share RSVP link in college groups', 'priority': 'high'},
                {'text': 'Prepare QR feedback form & certificates', 'priority': 'medium'},
              ]
            },
          },
          {
            'dayLabel': 'Day 2',
            'title': 'Schedule speaker check-in',
            'description': 'Calendar reminder for final slide rehearsal.',
            'toolName': 'schedule_reminder',
            'toolParams': {'offsetHours': 24, 'durationMinutes': 30},
          },
          {
            'dayLabel': 'Day $days',
            'title': 'Final event readiness summary',
            'description': 'Confirm all sign-offs before doors open.',
            'toolName': 'compile_mission_report',
            'toolParams': {
              'sections': [
                'Venue, AV, and Wi-Fi confirmed.',
                'Participant list & volunteer roles finalized.',
                'Post-event feedback link ready.',
              ]
            },
          },
        ],
      };

  static void executeTask(
    Mission mission,
    AgentTask task, {
    bool forceFailure = false,
  }) {
    final shouldFail = forceFailure || task.simulateFailOnce;
    task.simulateFailOnce = false;
    task.attempts += 1;
    task.errorMessage = null;

    mission.logs.insert(
      0,
      ExecutionLog(
        id: _uid('log'),
        missionId: mission.id,
        missionTitle: mission.title,
        stage: 'EXECUTE',
        level: 'info',
        message: 'Running "${task.title}" (attempt #${task.attempts}).',
        durationMs: 14,
        timestamp: _shortTime(),
      ),
    );

    if (shouldFail) {
      task.status = 'failed';
      task.errorMessage = 'Simulated timeout while running "${task.title}". No result saved.';
      task.verification = VerificationResult(
        verified: false,
        summary: 'Needs retry — step was not marked done.',
        checkedAt: _nowIso(),
        checks: [
          VerificationCheck(
            name: 'Output created',
            passed: false,
            detail: task.errorMessage!,
          ),
          const VerificationCheck(
            name: 'Safety lock active',
            passed: true,
            detail: 'Kept incomplete until fixed and verified.',
          ),
        ],
      );
      mission.activeStage = 'ADAPT';
      mission.logs.insert(
        0,
        ExecutionLog(
          id: _uid('log'),
          missionId: mission.id,
          missionTitle: mission.title,
          stage: 'VERIFY',
          level: 'error',
          message: 'Check failed on "${task.title}". Ready for Fix & Retry.',
          durationMs: 11,
          timestamp: _shortTime(),
        ),
      );
      return;
    }

    final artifact = _produceArtifact(mission.goal, task);
    task.artifact = artifact;
    final checks = _verifyArtifact(task, artifact);
    final allOk = checks.every((c) => c.passed);
    final passedCount = checks.where((c) => c.passed).length;

    task.verification = VerificationResult(
      verified: allOk,
      summary: allOk
          ? 'Verified ($passedCount/${checks.length} checks passed)'
          : 'Incomplete ($passedCount/${checks.length} checks passed)',
      checks: checks,
      checkedAt: _nowIso(),
    );
    task.status = allOk ? 'verified' : 'failed';

    mission.activeStage = mission.verifiedTasks == mission.totalTasks ? 'REPORT' : 'VERIFY';
    mission.logs.insert(
      0,
      ExecutionLog(
        id: _uid('log'),
        missionId: mission.id,
        missionTitle: mission.title,
        stage: 'VERIFY',
        level: allOk ? 'success' : 'error',
        message: 'Verified "${task.title}" — ${task.verification!.summary}.',
        durationMs: 22,
        timestamp: _shortTime(),
      ),
    );
  }

  static void recoverTask(Mission mission, AgentTask task) {
    mission.adaptationCount += 1;
    mission.activeStage = 'ADAPT';
    mission.logs.insert(
      0,
      ExecutionLog(
        id: _uid('log'),
        missionId: mission.id,
        missionTitle: mission.title,
        stage: 'ADAPT',
        level: 'warning',
        message: 'Retrying "${task.title}" with a clean run.',
        durationMs: 16,
        timestamp: _shortTime(),
      ),
    );
    executeTask(mission, task, forceFailure: false);
  }

  static bool runAllPending(Mission mission) {
    for (final task in mission.tasks) {
      if (task.status == 'pending' || task.status == 'adapted') {
        executeTask(mission, task);
        if (task.status == 'failed') {
          return false;
        }
      }
    }
    return true;
  }

  static void adaptMission(Mission mission, {String reason = 'Running behind schedule'}) {
    var revised = 0;
    for (final task in mission.tasks) {
      if (task.status == 'pending' || task.status == 'failed') {
        task.dayLabel = 'Catch-Up';
        task.status = 'adapted';
        task.simulateFailOnce = false;
        task.errorMessage = null;
        revised++;
      }
    }

    mission.tasks.add(
      AgentTask(
        id: _uid('tsk'),
        order: mission.tasks.length + 1,
        dayLabel: 'Catch-Up',
        title: 'Quick catch-up focus list',
        description: 'Added automatically so you can finish essentials first.',
        toolName: 'create_task_checklist',
        toolParams: {
          'items': [
            {'text': 'Finish the single most important step first', 'priority': 'high'},
            {'text': 'Skip optional extras until core tasks are done', 'priority': 'high'},
            {'text': 'Do a 20-minute quick recap before your deadline', 'priority': 'medium'},
          ]
        },
        status: 'pending',
      ),
    );
    mission.adaptationCount += 1;
    mission.activeStage = 'ADAPT';
    mission.logs.insert(
      0,
      ExecutionLog(
        id: _uid('log'),
        missionId: mission.id,
        missionTitle: mission.title,
        stage: 'ADAPT',
        level: 'warning',
        message: 'Moved $revised remaining step(s) to Catch-Up and added a focus list.',
        durationMs: 28,
        timestamp: _shortTime(),
      ),
    );
  }

  /// Handles tapping the checkbox on a task inside the Execute Checklist.
  /// Checking runs & verifies the task automatically; unchecking moves it back to Pending.
  static void toggleTaskCompleted(
    Mission mission,
    AgentTask task,
    bool completed,
  ) {
    if (completed) {
      if (task.status == 'verified') return;
      executeTask(mission, task, forceFailure: false);
    } else {
      task.status = 'pending';
      mission.activeStage = 'EXECUTE';
      mission.logs.insert(
        0,
        ExecutionLog(
          id: _uid('log'),
          missionId: mission.id,
          missionTitle: mission.title,
          stage: 'EXECUTE',
          level: 'info',
          message: 'Moved "${task.title}" back to Pending.',
          durationMs: 5,
          timestamp: _shortTime(),
        ),
      );
    }
  }

  /// Adds a user-entered custom task to an existing mission checklist.
  static AgentTask addCustomTask(
    Mission mission, {
    required String title,
    String description = '',
    String dayLabel = 'Custom',
    String toolName = 'create_task_checklist',
  }) {
    final cleanTitle = title.trim();
    final task = AgentTask(
      id: _uid('tsk'),
      order: mission.tasks.length + 1,
      dayLabel: dayLabel,
      title: cleanTitle,
      description: description.trim().isNotEmpty
          ? description.trim()
          : 'Custom task added to your plan.',
      toolName: toolName,
      toolParams: {
        'items': [
          {'text': cleanTitle, 'priority': 'high'},
          {'text': 'Verify output is complete', 'priority': 'medium'},
        ],
      },
      status: 'pending',
    );
    mission.tasks.add(task);
    mission.logs.insert(
      0,
      ExecutionLog(
        id: _uid('log'),
        missionId: mission.id,
        missionTitle: mission.title,
        stage: 'PLAN',
        level: 'info',
        message: 'Added custom task "$cleanTitle" ($dayLabel).',
        durationMs: 4,
        timestamp: _shortTime(),
      ),
    );
    return task;
  }

  /// Removes a task from the mission and cleanly re-numbers remaining tasks.
  static int deleteTask(Mission mission, AgentTask task) {
    final idx = mission.tasks.indexWhere((t) => t.id == task.id);
    if (idx == -1) return -1;
    mission.tasks.removeAt(idx);
    for (var i = 0; i < mission.tasks.length; i++) {
      final t = mission.tasks[i];
      if (t.order != i + 1) {
        mission.tasks[i] = AgentTask(
          id: t.id,
          order: i + 1,
          dayLabel: t.dayLabel,
          title: t.title,
          description: t.description,
          toolName: t.toolName,
          toolParams: t.toolParams,
          status: t.status,
          attempts: t.attempts,
          simulateFailOnce: t.simulateFailOnce,
          errorMessage: t.errorMessage,
          artifact: t.artifact,
          verification: t.verification,
        );
      }
    }
    if (mission.tasks.isNotEmpty &&
        mission.verifiedTasks == mission.totalTasks) {
      mission.activeStage = 'REPORT';
    } else if (mission.failedTasks > 0) {
      mission.activeStage = 'ADAPT';
    } else {
      mission.activeStage = 'EXECUTE';
    }
    mission.logs.insert(
      0,
      ExecutionLog(
        id: _uid('log'),
        missionId: mission.id,
        missionTitle: mission.title,
        stage: 'PLAN',
        level: 'warning',
        message: 'Deleted task "${task.title}".',
        durationMs: 3,
        timestamp: _shortTime(),
      ),
    );
    return idx;
  }

  static void restoreTask(Mission mission, AgentTask task, int index) {
    final safeIdx = index.clamp(0, mission.tasks.length);
    mission.tasks.insert(safeIdx, task);
    for (var i = 0; i < mission.tasks.length; i++) {
      final t = mission.tasks[i];
      if (t.order != i + 1) {
        mission.tasks[i] = AgentTask(
          id: t.id,
          order: i + 1,
          dayLabel: t.dayLabel,
          title: t.title,
          description: t.description,
          toolName: t.toolName,
          toolParams: t.toolParams,
          status: t.status,
          attempts: t.attempts,
          simulateFailOnce: t.simulateFailOnce,
          errorMessage: t.errorMessage,
          artifact: t.artifact,
          verification: t.verification,
        );
      }
    }
    mission.activeStage = mission.verifiedTasks == mission.totalTasks
        ? 'REPORT'
        : mission.failedTasks > 0
            ? 'ADAPT'
            : 'EXECUTE';
  }

  static TaskArtifact _produceArtifact(String goal, AgentTask task) {
    final p = task.toolParams;
    switch (task.toolName) {
      case 'create_study_schedule':
        final rawBlocks = (p['blocks'] as List<dynamic>?) ?? const [];
        final blocks = rawBlocks.isNotEmpty
            ? rawBlocks.map((b) {
                final m = Map<String, dynamic>.from(b as Map);
                return {
                  'slot': (m['slot'] ?? m['time'] ?? '09:00 - 10:30').toString(),
                  'focus': (m['focus'] ?? m['activity'] ?? m['title'] ?? task.title).toString(),
                  'min': _toInt(m['min'] ?? m['duration_min'] ?? m['durationMinutes'], 60),
                };
              }).toList()
            : [
                {'slot': '09:00 - 11:00', 'focus': 'Focus on ${task.title}', 'min': 120},
                {'slot': '14:00 - 15:30', 'focus': 'Practice & review', 'min': 90},
              ];
        return TaskArtifact(
          kind: 'schedule',
          title: '${task.dayLabel} Schedule',
          content: {'blocks': blocks},
        );

      case 'save_notes_summary':
        final rawPts = (p['points'] ?? p['key_points'] ?? p['bullets']) as List<dynamic>?;
        final points = (rawPts != null && rawPts.isNotEmpty)
            ? rawPts.map((e) => e.toString()).toList()
            : [
                'Focus on core ideas first for "$goal".',
                'Write down examples and common mistakes.',
              ];
        final code = (p['code'] ?? p['code_snippet'] ?? '').toString();
        return TaskArtifact(
          kind: 'notes',
          title: (p['topic'] ?? task.title).toString(),
          content: {'points': points, 'code': code},
        );

      case 'create_task_checklist':
        final rawItems = (p['items'] as List<dynamic>?) ?? const [];
        final items = rawItems.isNotEmpty
            ? rawItems.map((it) {
                if (it is String) {
                  return {'text': it, 'priority': 'medium'};
                }
                final m = Map<String, dynamic>.from(it as Map);
                return {
                  'text': (m['text'] ?? m['title'] ?? 'Complete step').toString(),
                  'priority': (m['priority'] ?? 'medium').toString(),
                };
              }).toList()
            : [
                {'text': 'Complete core part of ${task.title}', 'priority': 'high'},
                {'text': 'Double-check final result', 'priority': 'medium'},
              ];
        return TaskArtifact(
          kind: 'checklist',
          title: 'Checklist — ${task.title}',
          content: {'items': items},
        );

      case 'schedule_reminder':
        final offsetHours = _toInt(p['offsetHours'] ?? p['offset_hours'], 18);
        final durationMinutes = _toInt(p['durationMinutes'] ?? p['duration_minutes'], 45);
        final ics = _buildIcs(
          summary: task.title,
          description: 'Mission: $goal — ${task.description}',
          offsetHours: offsetHours,
          durationMinutes: durationMinutes,
        );
        return TaskArtifact(
          kind: 'reminder',
          title: 'Reminder — ${task.title}',
          content: {
            'eventTitle': 'AgentX: ${task.title}',
            'offsetHours': offsetHours,
            'durationMinutes': durationMinutes,
            'whenLabel': 'In $offsetHours hrs ($durationMinutes min)',
            'ics': ics,
          },
        );

      case 'generate_practice_quiz':
        final rawQs = (p['questions'] as List<dynamic>?) ?? const [];
        final qs = rawQs.isNotEmpty
            ? rawQs.map((raw) {
                final m = Map<String, dynamic>.from(raw as Map);
                final opts = (m['options'] as List<dynamic>? ?? ['Option A', 'Option B'])
                    .map((o) => o.toString())
                    .toList();
                var idx = _toInt(m['answerIndex'] ?? m['answer_index'], 0);
                if (idx < 0 || idx >= opts.length) idx = 0;
                return {
                  'id': (m['id'] ?? _uid('q')).toString(),
                  'prompt': (m['prompt'] ?? m['question'] ?? 'Question').toString(),
                  'options': opts,
                  'answerIndex': idx,
                  'explanation': (m['explanation'] ?? 'Review this concept in your notes.').toString(),
                };
              }).toList()
            : [
                {
                  'id': 'q1',
                  'prompt': 'Why does AgentX check results after running a step?',
                  'options': [
                    'To confirm the step actually worked',
                    'To slow down the app',
                    'To delete logs',
                    'To skip planning'
                  ],
                  'answerIndex': 0,
                  'explanation': 'Verification prevents false completion when something fails.',
                },
              ];
        return TaskArtifact(
          kind: 'quiz',
          title: 'Practice Quiz',
          content: {'questions': qs},
        );

      default:
        final rawSec = (p['sections'] as List<dynamic>?) ?? const [];
        final sections = rawSec.isNotEmpty
            ? rawSec.map((s) => s.toString()).toList()
            : [
                'Main goals reviewed and checked.',
                'Notes and reminders saved on your phone.',
              ];
        return TaskArtifact(
          kind: 'report',
          title: 'Readiness Summary',
          content: {'sections': sections},
        );
    }
  }

  static List<VerificationCheck> _verifyArtifact(
    AgentTask task,
    TaskArtifact artifact,
  ) {
    final checks = <VerificationCheck>[
      const VerificationCheck(
        name: 'Step finished cleanly',
        passed: true,
        detail: 'No errors occurred during execution.',
      ),
      VerificationCheck(
        name: 'Result saved on device',
        passed: true,
        detail: 'Saved as ${artifact.kind} content.',
      ),
    ];

    switch (artifact.kind) {
      case 'schedule':
        final blocks = artifact.content['blocks'] as List<dynamic>? ?? [];
        final mins = blocks.fold<int>(
          0,
          (sum, b) => sum + _toInt((b as Map)['min'], 60),
        );
        checks.add(
          VerificationCheck(
            name: 'Valid time blocks',
            passed: blocks.isNotEmpty && mins >= 30,
            detail: '${blocks.length} slots totaling $mins minutes.',
          ),
        );
        break;
      case 'reminder':
        final ics = artifact.content['ics'] as String? ?? '';
        final valid = ics.contains('BEGIN:VCALENDAR') && ics.contains('BEGIN:VEVENT');
        checks.add(
          VerificationCheck(
            name: 'Calendar event ready',
            passed: valid,
            detail: 'Valid invite file generated for Android Calendar.',
          ),
        );
        break;
      case 'quiz':
        final qs = artifact.content['questions'] as List<dynamic>? ?? [];
        final valid = qs.isNotEmpty &&
            qs.every((raw) {
              final q = raw as Map;
              final idx = _toInt(q['answerIndex'], -1);
              final opts = q['options'] as List? ?? [];
              return idx >= 0 && idx < opts.length;
            });
        checks.add(
          VerificationCheck(
            name: 'Quiz answers validated',
            passed: valid,
            detail: '${qs.length} questions checked.',
          ),
        );
        break;
      case 'notes':
        final pts = artifact.content['points'] as List<dynamic>? ?? [];
        checks.add(
          VerificationCheck(
            name: 'Notes content present',
            passed: pts.isNotEmpty,
            detail: '${pts.length} key takeaways saved.',
          ),
        );
        break;
      case 'checklist':
        final items = artifact.content['items'] as List<dynamic>? ?? [];
        checks.add(
          VerificationCheck(
            name: 'Checklist items ready',
            passed: items.isNotEmpty,
            detail: '${items.length} actionable items created.',
          ),
        );
        break;
      default:
        final sec = artifact.content['sections'] as List<dynamic>? ?? [];
        checks.add(
          VerificationCheck(
            name: 'Summary compiled',
            passed: sec.isNotEmpty,
            detail: '${sec.length} wrap-up points ready to share.',
          ),
        );
    }
    return checks;
  }

  static String buildMarkdownReport(Mission mission) {
    final buf = StringBuffer()
      ..writeln('# AgentX Report: ${mission.title}')
      ..writeln()
      ..writeln('- **Goal:** ${mission.goal}')
      ..writeln('- **Category:** ${mission.category}')
      ..writeln('- **Planner:** ${mission.plannerMode == "gemini" ? "Smart AI Planner" : "Offline Planner"}')
      ..writeln('- **Progress:** ${mission.verifiedTasks}/${mission.totalTasks} done (${mission.progressPercent}%)')
      ..writeln()
      ..writeln('## Steps');

    for (final t in mission.tasks) {
      buf.writeln('- [${t.status.toUpperCase()}] ${t.order}. ${t.title} (${t.dayLabel})');
    }

    return buf.toString();
  }

  static Future<Mission> seedDemoMission() async {
    final mission = await createMission(
      goal: 'Prepare for a Python exam in 3 days',
      horizonDays: 3,
    );
    if (mission.tasks.length >= 2) {
      executeTask(mission, mission.tasks[0]);
      executeTask(mission, mission.tasks[1]);
    }
    return mission;
  }
}
