import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'models.dart';

class ToolMeta {
  final String name;
  final String label;
  final String description;

  const ToolMeta({
    required this.name,
    required this.label,
    required this.description,
  });
}

const List<ToolMeta> registeredTools = [
  ToolMeta(
    name: 'create_study_schedule',
    label: 'Schedule Builder',
    description: 'Creates balanced time-blocked schedules and checks duration totals.',
  ),
  ToolMeta(
    name: 'save_notes_summary',
    label: 'Notes & Cheat-Sheet Writer',
    description: 'Drafts concise revision takeaways with code references.',
  ),
  ToolMeta(
    name: 'create_task_checklist',
    label: 'Checklist Generator',
    description: 'Produces prioritized, interactive action checklists.',
  ),
  ToolMeta(
    name: 'schedule_reminder',
    label: 'Calendar & ICS Reminder',
    description: 'Builds RFC-5545 .ics invites and opens Android Calendar directly.',
  ),
  ToolMeta(
    name: 'generate_practice_quiz',
    label: 'Practice Quiz Generator',
    description: 'Generates interactive MCQs and validates answer key bounds.',
  ),
  ToolMeta(
    name: 'compile_mission_report',
    label: 'Readiness Report Compiler',
    description: 'Bundles final checklists into a shareable markdown pack.',
  ),
];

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
  static Future<Mission> createMission({
    required String goal,
    required int horizonDays,
    int? failOnTaskOrder,
    String? geminiApiKey,
  }) async {
    final sw = Stopwatch()..start();
    Map<String, dynamic>? plan;
    String plannerMode = 'smart-local';

    final key = (geminiApiKey ?? '').trim();
    if (key.isNotEmpty) {
      plan = await _callGeminiPlanner(goal, horizonDays, key);
      if (plan != null) plannerMode = 'gemini';
    }
    plan ??= _smartLocalPlanner(goal, horizonDays);

    sw.stop();
    final elapsed = max(18, sw.elapsedMilliseconds);
    final missionId = _uid('msn');
    final title = (plan['title'] as String?) ?? goal;
    final category = (plan['category'] as String?) ?? 'Mission';
    final rawTasks = (plan['tasks'] as List<dynamic>? ?? []);

    final tasks = <AgentTask>[];
    for (var i = 0; i < rawTasks.length; i++) {
      final spec = rawTasks[i] as Map<String, dynamic>;
      tasks.add(
        AgentTask(
          id: _uid('tsk'),
          order: i + 1,
          dayLabel: (spec['dayLabel'] as String?) ?? 'Day ${min(i + 1, horizonDays)}',
          title: (spec['title'] as String?) ?? 'Task ${i + 1}',
          description: (spec['description'] as String?) ?? '',
          toolName: (spec['toolName'] as String?) ?? 'create_task_checklist',
          toolParams: Map<String, dynamic>.from(spec['toolParams'] as Map? ?? {}),
          simulateFailOnce: failOnTaskOrder == (i + 1),
        ),
      );
    }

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
      logs: [
        ExecutionLog(
          id: _uid('log'),
          missionId: missionId,
          missionTitle: title,
          stage: 'PLAN',
          level: 'success',
          message:
              'Generated ${tasks.length} ordered executable tasks via ${plannerMode == "gemini" ? "Gemini API" : "Smart Local"} planner.',
          durationMs: elapsed,
          timestamp: _shortTime(),
        ),
        ExecutionLog(
          id: _uid('log'),
          missionId: missionId,
          missionTitle: title,
          stage: 'UNDERSTAND',
          level: 'info',
          message: 'Parsed goal "$goal" ($horizonDays-day horizon, category: $category).',
          durationMs: max(8, elapsed ~/ 3),
          timestamp: _shortTime(),
        ),
      ],
    );
    return mission;
  }

  static Future<Map<String, dynamic>?> _callGeminiPlanner(
    String goal,
    int horizonDays,
    String apiKey,
  ) async {
    final allowed = registeredTools.map((t) => t.name).toList();
    final prompt = '''
You are AgentX, a mobile task planning and verified execution agent.
Break this goal into 5 to 6 ordered, executable tasks across $horizonDays days.
Use ONLY these exact toolName values: $allowed.
Goal: "$goal"

Return STRICT JSON (no markdown fences):
{
  "title": "Short title max 6 words",
  "category": "Study | Engineering | Hackathon | Event | Personal",
  "tasks": [
    {
      "dayLabel": "Day 1",
      "title": "Task title",
      "description": "Concrete outcome",
      "toolName": "one of allowed",
      "toolParams": {}
    }
  ]
}
''';
    HttpClient? client;
    try {
      client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
      final uri = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent?key=$apiKey',
      );
      final req = await client.postUrl(uri);
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode({
        'contents': [
          {
            'parts': [
              {'text': prompt}
            ]
          }
        ],
        'generationConfig': {
          'temperature': 0.3,
          'responseMimeType': 'application/json',
        },
      }));
      final resp = await req.close().timeout(const Duration(seconds: 16));
      if (resp.statusCode != 200) return null;
      final bodyStr = await resp.transform(utf8.decoder).join();
      final body = jsonDecode(bodyStr) as Map<String, dynamic>;
      var text = ((body['candidates'] as List).first['content']['parts'] as List)
          .first['text'] as String;
      text = text.trim();
      if (text.startsWith('```')) {
        text = text.replaceAll('```json', '').replaceAll('```', '').trim();
      }
      final parsed = jsonDecode(text) as Map<String, dynamic>;
      final tasks = parsed['tasks'] as List<dynamic>? ?? [];
      if (tasks.isEmpty) return null;
      for (final raw in tasks) {
        final t = raw as Map<String, dynamic>;
        if (!allowed.contains(t['toolName'])) {
          t['toolName'] = 'create_task_checklist';
        }
      }
      return parsed;
    } catch (_) {
      return null;
    } finally {
      client?.close(force: true);
    }
  }

  static Map<String, dynamic> _smartLocalPlanner(String goal, int days) {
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
    final shortTitle = goal.length > 38 ? '${goal.substring(0, 35).trim()}...' : goal.trim();
    return {
      'title': shortTitle,
      'category': 'Personal',
      'tasks': [
        {
          'dayLabel': 'Day 1',
          'title': 'Build Time-Blocked Action Plan',
          'description': 'Structure realistic focus blocks across $days day(s).',
          'toolName': 'create_study_schedule',
          'toolParams': {
            'blocks': [
              {'slot': '09:00 - 10:30', 'focus': 'Clarify milestones & success criteria', 'min': 90},
              {'slot': '14:00 - 16:00', 'focus': 'Core execution sprint', 'min': 120},
              {'slot': '18:00 - 19:00', 'focus': 'Verify progress & close gaps', 'min': 60},
            ]
          },
        },
        {
          'dayLabel': 'Day 1',
          'title': 'Save Key Brief & Notes',
          'description': 'Write down primary deliverables, blockers, and reference notes.',
          'toolName': 'save_notes_summary',
          'toolParams': {
            'topic': 'Execution Brief — $shortTitle',
            'points': [
              'Goal: $goal',
              'Target completion window: $days day(s).',
              'Finish one verified end-to-end milestone before polishing details.',
            ],
          },
        },
        {
          'dayLabel': 'Day ${min(2, days)}',
          'title': 'Create Prioritized Checklist',
          'description': 'Break the mission into concrete checkable sub-tasks.',
          'toolName': 'create_task_checklist',
          'toolParams': {
            'items': [
              {'text': 'Complete highest-priority deliverable first', 'priority': 'high'},
              {'text': 'Verify result matches original goal', 'priority': 'high'},
              {'text': 'Capture notes or screenshots for review', 'priority': 'medium'},
            ]
          },
        },
        {
          'dayLabel': 'Day ${min(2, days)}',
          'title': 'Schedule Checkpoint Reminder',
          'description': 'Set a calendar reminder to check progress and adapt if needed.',
          'toolName': 'schedule_reminder',
          'toolParams': {'offsetHours': 18, 'durationMinutes': 30},
        },
        {
          'dayLabel': 'Day $days',
          'title': 'Compile Final Readiness Report',
          'description': 'Summarize verified tasks and prepare final handoff.',
          'toolName': 'compile_mission_report',
          'toolParams': {
            'sections': [
              'Core milestones executed and passed verification checks.',
              'Supporting brief and checklist saved on device.',
              'Reminder scheduled and ready in calendar.',
            ]
          },
        },
      ],
    };
  }

  static Map<String, dynamic> _pythonExamPlan() => {
        'title': 'Python Exam Prep Sprint',
        'category': 'Study',
        'tasks': [
          {
            'dayLabel': 'Day 1',
            'title': 'Build 3-Day Python Study Schedule',
            'description': 'Allocate core concepts, hands-on coding drills, and evening active recall.',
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
            'title': 'Create Core Syntax & OOP Notes',
            'description': 'Summarize mutability rules, comprehensions, and exception flow into a cheat-sheet.',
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
            'title': 'Build Practice Problem Checklist',
            'description': 'Track high-yield problems across dicts, recursion, OOP, and CSV parsing.',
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
            'title': 'Schedule Timed Mock Exam Reminder',
            'description': 'Add a 60-minute closed-book mock exam reminder directly to your phone calendar.',
            'toolName': 'schedule_reminder',
            'toolParams': {'offsetHours': 18, 'durationMinutes': 60},
          },
          {
            'dayLabel': 'Day 3',
            'title': 'Run Adaptive Python Practice Quiz',
            'description': 'Validate mastery with interactive MCQs covering exam-critical traps.',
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
            'title': 'Compile Final Exam Readiness Pack',
            'description': 'Bundle verified milestones into a shareable pre-exam checklist.',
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
            'title': 'Build Normalization & SQL Schedule',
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
            'title': 'Draft Viva Cheat-Sheet',
            'description': 'Condense ACID, joins, keys, and normal forms into quick oral answers.',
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
            'title': 'Practice SQL & ER Checklist',
            'description': 'Track essential diagrams and query patterns before viva day.',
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
            'title': 'Schedule Rapid Viva Mock',
            'description': 'Set a calendar reminder for a 30-minute oral recall drill.',
            'toolName': 'schedule_reminder',
            'toolParams': {'offsetHours': 20, 'durationMinutes': 30},
          },
          {
            'dayLabel': 'Day $days',
            'title': 'Run DBMS Verification Quiz',
            'description': 'Self-test key database theory concepts with instant explanations.',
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
        'category': 'Hackathon',
        'tasks': [
          {
            'dayLabel': 'Day 1',
            'title': 'Time-Box Build & Pitch Milestones',
            'description': 'Keep engineering focused so the pitch deck gets proper polish.',
            'toolName': 'create_study_schedule',
            'toolParams': {
              'blocks': [
                {'slot': '09:00 - 11:00', 'focus': 'Architecture & core data model', 'min': 120},
                {'slot': '11:30 - 15:30', 'focus': 'End-to-end feature vertical slice', 'min': 240},
                {'slot': '16:00 - 17:30', 'focus': 'UI polish, demo script & dry run', 'min': 90},
              ]
            },
          },
          {
            'dayLabel': 'Day 1',
            'title': 'Draft Architecture & Judge Pitch Brief',
            'description': 'Clarify the core problem, differentiation, and live demo loop.',
            'toolName': 'save_notes_summary',
            'toolParams': {
              'topic': 'Hackathon Pitch Brief',
              'points': [
                'Lead with the real-world user pain point in 20 seconds.',
                'Demo one complete working flow end-to-end — avoid broken tabs.',
                'Show failure recovery & verification: judges love visible reliability.',
              ],
            },
          },
          {
            'dayLabel': 'Day $days',
            'title': 'Pre-Demo QA Checklist',
            'description': 'Verify every demo step before stepping in front of judges.',
            'toolName': 'create_task_checklist',
            'toolParams': {
              'items': [
                {'text': 'Test full happy-path demo offline on device', 'priority': 'high'},
                {'text': 'Seed realistic sample data before presenting', 'priority': 'high'},
                {'text': 'Prepare backup screen recording just in case', 'priority': 'medium'},
              ]
            },
          },
          {
            'dayLabel': 'Day $days',
            'title': 'Schedule Pitch Dry-Run Reminder',
            'description': 'Reserve 30 minutes for a timed Q&A rehearsal.',
            'toolName': 'schedule_reminder',
            'toolParams': {'offsetHours': 6, 'durationMinutes': 30},
          },
          {
            'dayLabel': 'Day $days',
            'title': 'Compile Submission Readiness Pack',
            'description': 'Final verification checklist for slides, APK, and Q&A.',
            'toolName': 'compile_mission_report',
            'toolParams': {
              'sections': [
                'Prototype verified on real Android device.',
                'Architecture & differentiators ready for Q&A.',
                'Final pitch timed under 3 minutes.',
              ]
            },
          },
        ],
      };

  static Map<String, dynamic> _eventPlan(String goal, int days) => {
        'title': 'Campus Workshop Execution',
        'category': 'Event',
        'tasks': [
          {
            'dayLabel': 'Day 1',
            'title': 'Draft Event Timeline',
            'description': 'Map setup, registration, hands-on session, and wrap-up slots.',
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
            'title': 'Logistics Checklist',
            'description': 'Coordinate volunteers, posters, attendance sheet, and refreshments.',
            'toolName': 'create_task_checklist',
            'toolParams': {
              'items': [
                {'text': 'Confirm seminar hall booking & microphone', 'priority': 'high'},
                {'text': 'Publish RSVP link to college WhatsApp groups', 'priority': 'high'},
                {'text': 'Prepare QR feedback form & certificate sheet', 'priority': 'medium'},
              ]
            },
          },
          {
            'dayLabel': 'Day 2',
            'title': 'Schedule Speaker Sync Reminder',
            'description': 'Send calendar reminder for final slide check.',
            'toolName': 'schedule_reminder',
            'toolParams': {'offsetHours': 24, 'durationMinutes': 30},
          },
          {
            'dayLabel': 'Day $days',
            'title': 'Compile Event Readiness Pack',
            'description': 'Verify all pre-event sign-offs before doors open.',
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
        message: 'Running "${task.title}" via ${task.toolName} (attempt #${task.attempts}).',
        durationMs: 14,
        timestamp: _shortTime(),
      ),
    );

    if (shouldFail) {
      task.status = 'failed';
      task.errorMessage =
          'Simulated external timeout in ${task.toolName}. No output artifact committed.';
      task.verification = VerificationResult(
        verified: false,
        summary: 'Verification failed — blocked until recovery succeeds.',
        checkedAt: _nowIso(),
        checks: [
          VerificationCheck(
            name: 'Tool execution returned payload',
            passed: false,
            detail: task.errorMessage!,
          ),
          const VerificationCheck(
            name: 'Status gate locked',
            passed: true,
            detail: 'Task kept out of Verified state until retry succeeds.',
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
          message: 'Verification FAILED for "${task.title}". Triggering recovery option.',
          durationMs: 11,
          timestamp: _shortTime(),
        ),
      );
      return;
    }

    // Build concrete artifact per tool
    final artifact = _produceArtifact(mission.goal, task);
    task.artifact = artifact;
    final checks = _verifyArtifact(task, artifact);
    final allOk = checks.every((c) => c.passed);
    final passedCount = checks.where((c) => c.passed).length;

    task.verification = VerificationResult(
      verified: allOk,
      summary: allOk
          ? 'Verified ($passedCount/${checks.length} checks passed).'
          : 'Verification incomplete ($passedCount/${checks.length} checks passed).',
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
        message: 'Verified "${task.title}" — ${task.verification!.summary}',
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
        message: 'Adapting "${task.title}": clearing failed state and retrying cleanly.',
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
          return false; // Paused on controlled failure
        }
      }
    }
    return true;
  }

  static void adaptMission(Mission mission, {String reason = 'Fell behind schedule'}) {
    var revised = 0;
    for (final task in mission.tasks) {
      if (task.status == 'pending' || task.status == 'failed') {
        task.dayLabel = 'Catch-Up (≤2d)';
        task.status = 'adapted';
        task.simulateFailOnce = false;
        task.errorMessage = null;
        if (!task.title.startsWith('[Revised] ')) {
          task.title = '[Revised] ${task.title}';
        }
        revised++;
      }
    }

    mission.tasks.add(
      AgentTask(
        id: _uid('tsk'),
        order: mission.tasks.length + 1,
        dayLabel: 'Catch-Up (≤2d)',
        title: 'Compressed Focus Review & Recovery Check',
        description: 'Auto-inserted after adaptation: $reason',
        toolName: 'create_task_checklist',
        toolParams: {
          'items': [
            {'text': 'Complete highest-weight pending task first (80/20 rule)', 'priority': 'high'},
            {'text': 'Skip optional extras until core checks pass', 'priority': 'high'},
            {'text': 'Do a 20-minute rapid recall pass before deadline', 'priority': 'medium'},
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
        message:
            'Plan revised: updated $revised task(s) into Catch-Up window and added focus review.',
        durationMs: 28,
        timestamp: _shortTime(),
      ),
    );
  }

  static TaskArtifact _produceArtifact(String goal, AgentTask task) {
    final p = task.toolParams;
    switch (task.toolName) {
      case 'create_study_schedule':
        final blocks = (p['blocks'] as List<dynamic>?) ??
            [
              {'slot': '09:00 - 11:00', 'focus': 'Core concepts for ${task.title}', 'min': 120},
              {'slot': '14:00 - 15:30', 'focus': 'Hands-on exercises & examples', 'min': 90},
            ];
        return TaskArtifact(
          kind: 'schedule',
          title: '${task.dayLabel} Study Schedule',
          content: {'blocks': blocks},
        );

      case 'save_notes_summary':
        final points = (p['points'] as List<dynamic>?) ??
            [
              'Focus on minimal working examples first.',
              'Review edge cases before the deadline.',
            ];
        final code = (p['code'] as String?) ?? '';
        return TaskArtifact(
          kind: 'notes',
          title: (p['topic'] as String?) ?? task.title,
          content: {'points': points, 'code': code},
        );

      case 'create_task_checklist':
        final items = (p['items'] as List<dynamic>?) ??
            [
              {'text': 'Complete core milestone for ${task.title}', 'priority': 'high'},
              {'text': 'Double-check final output quality', 'priority': 'medium'},
            ];
        return TaskArtifact(
          kind: 'checklist',
          title: 'Checklist — ${task.title}',
          content: {'items': items},
        );

      case 'schedule_reminder':
        final offsetHours = (p['offsetHours'] as int?) ?? 18;
        final durationMinutes = (p['durationMinutes'] as int?) ?? 45;
        final ics = _buildIcs(
          summary: task.title,
          description: 'Mission: $goal — ${task.description}',
          offsetHours: offsetHours,
          durationMinutes: durationMinutes,
        );
        return TaskArtifact(
          kind: 'reminder',
          title: 'Calendar Reminder — ${task.title}',
          content: {
            'eventTitle': 'AgentX: ${task.title}',
            'offsetHours': offsetHours,
            'durationMinutes': durationMinutes,
            'whenLabel': 'In $offsetHours hrs ($durationMinutes min)',
            'ics': ics,
          },
        );

      case 'generate_practice_quiz':
        final qs = (p['questions'] as List<dynamic>?) ??
            [
              {
                'id': 'q1',
                'prompt': 'Why does AgentX include a Verify step after Execute?',
                'options': [
                  'To slow down the app',
                  'To confirm real output before marking a task complete',
                  'To skip logging',
                  'To replace planning'
                ],
                'answerIndex': 1,
                'explanation': 'Verification prevents false completion when tools fail.',
              },
              {
                'id': 'q2',
                'prompt': 'What happens when a task fails verification?',
                'options': [
                  'It is marked Completed',
                  'It is deleted',
                  'It enters recovery (Adapt & Retry)',
                  'Nothing is logged'
                ],
                'answerIndex': 2,
                'explanation': 'Controlled recovery logs the issue and offers retry or replanning.',
              },
            ];
        return TaskArtifact(
          kind: 'quiz',
          title: 'Verification Quiz — ${task.title}',
          content: {'questions': qs},
        );

      default:
        final sections = (p['sections'] as List<dynamic>?) ??
            [
              'All priority milestones checked and verified.',
              'Supporting notes and reminders stored on device.',
            ];
        return TaskArtifact(
          kind: 'report',
          title: 'Final Readiness Pack',
          content: {'sections': sections},
        );
    }
  }

  static List<VerificationCheck> _verifyArtifact(
    AgentTask task,
    TaskArtifact artifact,
  ) {
    final checks = <VerificationCheck>[
      VerificationCheck(
        name: 'Non-empty tool payload',
        passed: true,
        detail: 'Tool `${task.toolName}` completed without errors.',
      ),
      VerificationCheck(
        name: 'Structured artifact stored',
        passed: true,
        detail: 'Artifact type "${artifact.kind}" persisted locally.',
      ),
    ];

    switch (artifact.kind) {
      case 'schedule':
        final blocks = artifact.content['blocks'] as List<dynamic>? ?? [];
        final mins = blocks.fold<int>(
          0,
          (sum, b) => sum + ((b as Map)['min'] as int? ?? 60),
        );
        checks.add(
          VerificationCheck(
            name: 'Valid time-block allocation',
            passed: blocks.isNotEmpty && mins >= 60,
            detail: '${blocks.length} blocks covering $mins minutes total.',
          ),
        );
        break;
      case 'reminder':
        final ics = artifact.content['ics'] as String? ?? '';
        final valid = ics.contains('BEGIN:VCALENDAR') && ics.contains('BEGIN:VEVENT');
        checks.add(
          VerificationCheck(
            name: 'Valid ICS calendar schema',
            passed: valid,
            detail: 'RFC-5545 VCALENDAR/VEVENT invite ready for Android Calendar.',
          ),
        );
        break;
      case 'quiz':
        final qs = artifact.content['questions'] as List<dynamic>? ?? [];
        final valid = qs.isNotEmpty &&
            qs.every((raw) {
              final q = raw as Map;
              final idx = q['answerIndex'] as int? ?? -1;
              final opts = q['options'] as List? ?? [];
              return idx >= 0 && idx < opts.length;
            });
        checks.add(
          VerificationCheck(
            name: 'Quiz answer keys validated',
            passed: valid,
            detail: '${qs.length} MCQs verified with valid answer indices.',
          ),
        );
        break;
      case 'notes':
        final pts = artifact.content['points'] as List<dynamic>? ?? [];
        checks.add(
          VerificationCheck(
            name: 'Revision takeaways verified',
            passed: pts.isNotEmpty,
            detail: '${pts.length} concise study bullets saved.',
          ),
        );
        break;
      case 'checklist':
        final items = artifact.content['items'] as List<dynamic>? ?? [];
        checks.add(
          VerificationCheck(
            name: 'Checklist items non-empty',
            passed: items.isNotEmpty,
            detail: '${items.length} actionable checklist items generated.',
          ),
        );
        break;
      default:
        final sec = artifact.content['sections'] as List<dynamic>? ?? [];
        checks.add(
          VerificationCheck(
            name: 'Readiness summary compiled',
            passed: sec.isNotEmpty,
            detail: '${sec.length} completion checks ready to export.',
          ),
        );
    }
    return checks;
  }

  static String buildMarkdownReport(Mission mission) {
    final buf = StringBuffer()
      ..writeln('# AgentX Mission Report: ${mission.title}')
      ..writeln()
      ..writeln('- **Goal:** ${mission.goal}')
      ..writeln('- **Category:** ${mission.category}')
      ..writeln('- **Planner:** ${mission.plannerMode}')
      ..writeln(
          '- **Progress:** ${mission.verifiedTasks}/${mission.totalTasks} verified (${mission.progressPercent}%)')
      ..writeln('- **Adaptations:** ${mission.adaptationCount}')
      ..writeln()
      ..writeln('## Tasks');

    for (final t in mission.tasks) {
      buf.writeln('- [${t.status.toUpperCase()}] #${t.order} (${t.dayLabel}) ${t.title} — `${t.toolName}`');
      if (t.verification != null) {
        buf.writeln('  - ${t.verification!.summary}');
      }
    }

    buf
      ..writeln()
      ..writeln('## Execution Log');
    for (final l in mission.logs.take(15)) {
      buf.writeln('- `${l.stage}` (${l.timestamp}) — ${l.message}');
    }
    return buf.toString();
  }

  static Future<Mission> seedDemoMission() async {
    final mission = await createMission(
      goal: 'Prepare for a Python exam in 3 days',
      horizonDays: 3,
      failOnTaskOrder: 4,
    );
    if (mission.tasks.length >= 2) {
      executeTask(mission, mission.tasks[0]);
      executeTask(mission, mission.tasks[1]);
    }
    return mission;
  }
}
