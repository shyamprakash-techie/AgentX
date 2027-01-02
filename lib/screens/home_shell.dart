import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../engine.dart';
import '../models.dart';
import '../platform_bridge.dart';
import '../main.dart';
import '../theme.dart';
import '../widgets/components.dart';
import 'about_page.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _tab = 0;
  int _executeSection = 0; // 0 = Checklist, 1 = Plan & Tools, 2 = Report
  bool _loading = true;
  bool _busy = false;
  bool _voiceActive = false;
  bool _voiceRecording = false;
  bool _voiceThinking = false;
  int _voiceElapsedSec = 0;
  Timer? _voiceTimer;
  Timer? _ampTimer;
  double _voiceLevel = 0.0;
  bool _heardSpeech = false;
  int _quietTicks = 0;
  int _totalTicks = 0;
  int _speechTicks = 0;
  int _consecutiveLoudTicks = 0;
  bool _finishingSoon = false;
  final List<int> _noiseSamples = [];
  double _noiseFloor = 220.0;
  bool _backingUp = false;
  String _themeId = 'dark';
  bool get _isDarkTheme => resolveAgentXTheme(_themeId).isDark;
  bool _autoDailyBackup = true;
  String _lastBackupDate = '';
  String _lastBackupLabel = '';
  String? _detectedBackupRaw;
  bool _skipBackupPrompt = false;
  Timer? _backupDebounce;
  List<Mission> _missions = [];
  String? _selectedMissionId;
  String _logFilter = 'ALL';
  String _geminiKey = '';
  String _geminiModel = '';
  String _userName = '';
  String _userRole = 'General';
  static const List<({String id, String subtitle})> _roleOptions = [
    (id: 'General', subtitle: 'Everyday goals & everything'),
    (id: 'Student', subtitle: 'Exams, roadmaps & study plans'),
    (id: 'Professional', subtitle: 'Projects, interviews & upskilling'),
    (id: 'Traveler', subtitle: 'Trips, bookings & itineraries'),
    (id: 'Fitness', subtitle: 'Workouts, meals & habits'),
    (id: 'Creator', subtitle: 'Launches, content & side projects'),
  ];
  bool _hasSeededDemo = false;
  bool _askedNotifPermission = false;
  final PageController _pageCtrl = PageController(initialPage: 0);
  final ValueNotifier<bool> _lockPageSwipe = ValueNotifier<bool>(false);
  int _taskPointers = 0;
  final TextEditingController _nameCtrl = TextEditingController();
  final Map<String, bool> _checklistState = {};
  final Map<String, int> _quizAnswers = {};

  Mission? get _activeMission {
    if (_missions.isEmpty) return null;
    return _missions.firstWhere(
      (m) => m.id == _selectedMissionId,
      orElse: () => _missions.first,
    );
  }

  String _todayKey() {
    final now = DateTime.now();
    String p(int v) => v.toString().padLeft(2, '0');
    return '${now.year}-${p(now.month)}-${p(now.day)}';
  }

  String _nowLabel() {
    final now = DateTime.now();
    String p(int v) => v.toString().padLeft(2, '0');
    return '${now.year}-${p(now.month)}-${p(now.day)} · ${p(now.hour)}:${p(now.minute)}';
  }

  void _goToTab(int idx) {
    setState(() => _tab = idx);
    if (_pageCtrl.hasClients) {
      _pageCtrl.animateToPage(
        idx,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _bootstrap();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_loading) {
      _syncFromDiskAndHandleLaunch();
    }
  }

  Future<void> _syncFromDiskAndHandleLaunch() async {
    final raw = await PlatformBridge.loadState();
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        final missionsJson = decoded['missions'] as List<dynamic>? ?? [];
        final updatedMissions = missionsJson
            .map((e) => Mission.fromJson(e as Map<String, dynamic>))
            .toList();
        final updatedSelected = decoded['selectedMissionId'] as String?;
        final updatedTheme = resolveAgentXTheme(
          decoded['themeMode'] as String? ?? _themeId,
        );
        final updatedRole = _normalizeRole(decoded['userRole'] as String?);
        if (mounted) {
          setState(() {
            _missions = updatedMissions;
            _selectedMissionId = updatedSelected;
            _themeId = updatedTheme.id;
            _userRole = updatedRole;
          });
          agentXTheme.value = updatedTheme.id;
          agentXDarkMode.value = updatedTheme.isDark;
        }
      } catch (_) {}
    }
    await _handlePendingLaunchAction();
  }

  String _normalizeRole(String? raw) {
    final cleaned = (raw ?? '').trim().toLowerCase();
    for (final opt in _roleOptions) {
      if (opt.id.toLowerCase() == cleaned) return opt.id;
    }
    return 'General';
  }

  List<(String, String, int, String)> _starterChipsForRole(String role) {
    return switch (role) {
      'Student' => const [
          ('Exam prep', 'Prepare for my DBMS exam in 4 days', 4, 'Exam Prep'),
          ('Topic roadmap', 'Master SQL joins and indexing in 3 days', 3, 'Fast Basics'),
          ('Assignment', 'Complete my machine learning assignment in 2 days', 2, 'Hands-on Practice'),
          ('Revision plan', 'Revise core data structures in 5 days', 5, 'Exam Prep'),
        ],
      'Professional' => const [
          ('Interview prep', 'Prepare for a backend developer interview in 5 days', 5, 'Exam Prep'),
          ('Project sprint', 'Ship my Q1 feature spec in 3 days', 3, 'Hands-on Practice'),
          ('Upskill', 'Learn Docker basics for production in 4 days', 4, 'Fast Basics'),
          ('Presentation', 'Build an executive deck in 2 days', 2, 'Hands-on Practice'),
        ],
      'Traveler' => const [
          ('3-day trip', 'Plan a 3-day trip to Goa', 3, 'Fast Basics'),
          ('Packing list', 'Organize travel documents and packing in 2 days', 2, 'Hands-on Practice'),
          ('Budget trip', 'Plan a 5-day budget trip to Manali', 5, 'Fast Basics'),
          ('Weekend getaway', 'Plan a relaxing weekend trip in 2 days', 2, 'Fast Basics'),
        ],
      'Fitness' => const [
          ('7-day reset', 'Start a 7-day daily workout routine', 7, 'Hands-on Practice'),
          ('Meal prep', 'Plan healthy weekday meals for 5 days', 5, 'Fast Basics'),
          ('5K starter', 'Build a 14-day beginner running plan', 14, 'Hands-on Practice'),
          ('Sleep routine', 'Fix my sleep schedule in 7 days', 7, 'Fast Basics'),
        ],
      'Creator' => const [
          ('App launch', 'Launch my side project MVP in 7 days', 7, 'Hands-on Practice'),
          ('Content week', 'Plan and record 5 short videos in 5 days', 5, 'Hands-on Practice'),
          ('Portfolio', 'Build my personal portfolio site in 4 days', 4, 'Hands-on Practice'),
          ('Case study', 'Write and publish a product case study in 3 days', 3, 'Fast Basics'),
        ],
      _ => const [
          ('Exam prep', 'Prepare for my DBMS exam in 4 days', 4, 'Exam Prep'),
          ('3-day trip', 'Plan a 3-day trip to Goa', 3, 'Fast Basics'),
          ('Build project', 'Build a college prototype in 2 days', 2, 'Hands-on Practice'),
          ('Learn skill', 'Learn Python fundamentals in 5 days', 5, 'Fast Basics'),
        ],
    };
  }

  Future<void> _handlePendingLaunchAction() async {
    final action = await PlatformBridge.consumePendingLaunchAction();
    if (!mounted || action == null) return;
    final kind = action['action'];

    if (kind == 'open_task') {
      final taskId = action['taskId'] ?? '';
      if (taskId.isEmpty) return;
      for (final m in _missions) {
        for (final t in m.tasks) {
          if (t.id == taskId) {
            setState(() {
              _selectedMissionId = m.id;
              _executeSection = 0;
            });
            _goToTab(1);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _openStepDetailSheet(m, t);
            });
            return;
          }
        }
      }
      _toast('That reminder task is no longer in your missions.');
    } else if (kind == 'open_mission') {
      final missionId = action['missionId'] ?? '';
      if (missionId.isEmpty) return;
      final exists = _missions.any((m) => m.id == missionId);
      if (exists) {
        setState(() {
          _selectedMissionId = missionId;
          _executeSection = 0;
        });
        _goToTab(1);
      }
    } else if (kind == 'new_goal') {
      _goToTab(0);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openNewMissionSheet();
      });
    }
  }

  Future<void> _bootstrap() async {
    final raw = await PlatformBridge.loadState();
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        final missionsJson = decoded['missions'] as List<dynamic>? ?? [];
        _missions = missionsJson
            .map((e) => Mission.fromJson(e as Map<String, dynamic>))
            .toList();
        _selectedMissionId = decoded['selectedMissionId'] as String?;
        _geminiKey = decoded['geminiKey'] as String? ?? '';
        _geminiModel = decoded['geminiModel'] as String? ?? '';
        _userName = (decoded['userName'] as String? ?? '').trim();
        _userRole = _normalizeRole(decoded['userRole'] as String?);
        _themeId = resolveAgentXTheme(
          decoded['themeMode'] as String? ?? 'dark',
        ).id;
        _autoDailyBackup = decoded['autoDailyBackup'] as bool? ?? true;
        _lastBackupDate = decoded['lastBackupDate'] as String? ?? '';
        _lastBackupLabel = decoded['lastBackupLabel'] as String? ?? '';
        _hasSeededDemo = decoded['hasSeededDemo'] as bool? ?? true;
        _askedNotifPermission = decoded['askedNotifPermission'] as bool? ?? false;
        (decoded['checklistState'] as Map? ?? {}).forEach((k, v) {
          _checklistState[k.toString()] = v == true;
        });
        (decoded['quizAnswers'] as Map? ?? {}).forEach((k, v) {
          if (v is int) _quizAnswers[k.toString()] = v;
        });
      } catch (_) {
        _missions = [];
        _hasSeededDemo = false;
      }
    }

    agentXTheme.value = _themeId;
    agentXDarkMode.value = _isDarkTheme;

    // Sync hourly native backup schedule and latest background backup timestamp
    await PlatformBridge.setAutoBackupEnabled(_autoDailyBackup);
    final nativeLabel = await PlatformBridge.getLastBackupLabel();
    if (nativeLabel != null && nativeLabel.trim().isNotEmpty) {
      _lastBackupLabel = nativeLabel.trim();
    }

    // On a fresh install, look for an existing local backup BEFORE asking for name
    if (_userName.isEmpty && _missions.isEmpty) {
      final found = await PlatformBridge.checkLocalBackup();
      if (found != null && found.isNotEmpty) {
        try {
          final parsed = jsonDecode(found);
          if (parsed is Map<String, dynamic> && parsed['missions'] is List) {
            _detectedBackupRaw = found;
          }
        } catch (_) {
          // Ignore malformed backup files
        }
      }
    }

    if (!_hasSeededDemo) {
      _hasSeededDemo = true;
      await _persist(skipAutoBackup: true);
    }

    if (mounted) {
      setState(() => _loading = false);
      if (_userName.isNotEmpty && !_askedNotifPermission) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _maybePromptNotificationPermission();
        });
      }
      if (_userName.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _handlePendingLaunchAction();
        });
      }
      // Keep local backup fresh on startup when existing user data is present
      if (_autoDailyBackup && (_userName.isNotEmpty || _missions.isNotEmpty)) {
        if (_lastBackupDate != _todayKey() || _lastBackupLabel.isEmpty) {
          await _saveBackupFile(silent: true);
        }
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _backupDebounce?.cancel();
    _voiceTimer?.cancel();
    _ampTimer?.cancel();
    if (_voiceRecording) PlatformBridge.cancelVoiceRecording();
    _lockPageSwipe.dispose();
    _pageCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  String _buildBackupJson() {
    // Exclude private API key from portable backup files
    return jsonEncode({
      'format': 'agentx-backup-v1',
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'userName': _userName,
      'userRole': _userRole,
      'themeMode': _themeId,
      'autoDailyBackup': _autoDailyBackup,
      'hasSeededDemo': _hasSeededDemo,
      'selectedMissionId': _selectedMissionId,
      'missions': _missions.map((m) => m.toJson()).toList(),
      'checklistState': _checklistState,
      'quizAnswers': _quizAnswers,
    });
  }

  Future<void> _saveBackupFile({bool silent = false}) async {
    if (_backingUp) return;
    if (!silent && mounted) setState(() => _backingUp = true);
    final savedPath = await PlatformBridge.saveBackup(_buildBackupJson());
    if (savedPath != null && savedPath.isNotEmpty) {
      _lastBackupDate = _todayKey();
      _lastBackupLabel = _nowLabel();
      await _persist(skipAutoBackup: true);
      if (mounted) {
        setState(() => _backingUp = false);
        if (!silent) _toast('Backup saved to $savedPath');
      }
    } else {
      if (mounted) {
        setState(() => _backingUp = false);
        if (!silent) _toast('Could not save backup file.');
      }
    }
  }

  Future<void> _saveBackupToDrive() async {
    final res = await PlatformBridge.shareBackupToDrive(_buildBackupJson());
    if (!mounted) return;
    if (res == 'drive') {
      _toast('Opening Google Drive to save your backup...');
    } else if (res == 'chooser') {
      _toast('Choose Google Drive or cloud storage to save your backup.');
    } else {
      _toast('Could not launch Google Drive export.');
    }
  }

  Future<void> _openHelpAssistantSheet() async {
    final qCtrl = TextEditingController();
    final needsKey = _geminiKey.trim().isEmpty;
    final messages = <({bool isUser, String text})>[
      (
        isUser: false,
        text: needsKey
            ? 'Hi${_userName.isNotEmpty ? ' $_userName' : ''}! I can walk you through AgentX step by step — even before you add an API key. Tap "API key setup" or "Getting started" below, or ask me anything!'
            : 'Hi${_userName.isNotEmpty ? ' $_userName' : ''}! Ask me anything about AgentX — voice assistant, home screen widgets, swipe gestures, reminders, backup, or themes.',
      ),
    ];
    bool answering = false;
    const quickTopics = [
      'Getting started',
      'API key setup',
      'Home widgets',
      'Voice assistant',
      'Swipe gestures',
      'Reminders',
      'Backup & restore',
      'PDF report',
      'Themes',
    ];

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          Future<void> askQuestion(String raw) async {
            final q = raw.trim();
            if (q.isEmpty || answering) return;
            qCtrl.clear();
            setSheetState(() {
              messages.add((isUser: true, text: q));
              answering = true;
            });
            final reply = await AgentXEngine.answerAppHelp(
              question: q,
              userName: _userName,
              geminiApiKey: _geminiKey,
            );
            if (!ctx.mounted) return;
            setSheetState(() {
              messages.add((isUser: false, text: reply));
              answering = false;
            });
          }

          return Padding(
            padding: EdgeInsets.fromLTRB(
              18,
              14,
              18,
              MediaQuery.of(ctx).viewInsets.bottom + 20,
            ),
            child: SizedBox(
              height: MediaQuery.of(ctx).size.height * 0.62,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AgentXColors.border,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Icon(
                        Icons.support_agent_rounded,
                        color: AgentXColors.cyan,
                        size: 22,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'AgentX Help Assistant',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        icon: Icon(
                          Icons.close_rounded,
                          color: AgentXColors.textMuted,
                        ),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 34,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: quickTopics.map((topic) {
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ActionChip(
                            backgroundColor: AgentXColors.elevated,
                            side: BorderSide(color: AgentXColors.borderSoft),
                            label: Text(
                              topic,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: AgentXColors.textPrimary,
                              ),
                            ),
                            onPressed: () => askQuestion(topic),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  if (needsKey) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AgentXColors.cyan.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AgentXColors.cyan.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.key_rounded,
                            size: 16,
                            color: AgentXColors.cyan,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'No AI key set up yet — unlock voice & custom plans',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: AgentXColors.textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          TextButton(
                            style: TextButton.styleFrom(
                              foregroundColor: AgentXColors.cyan,
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                            ),
                            onPressed: () {
                              Navigator.pop(ctx);
                              _openGeminiKeyDialog();
                            },
                            child: const Text(
                              'Set up',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Expanded(
                    child: ListView.builder(
                      itemCount: messages.length + (answering ? 1 : 0),
                      itemBuilder: (_, idx) {
                        if (idx == messages.length) {
                          return Align(
                            alignment: Alignment.centerLeft,
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: AgentXColors.elevated,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: AgentXColors.borderSoft,
                                ),
                              ),
                              child: AgentXPulseDots(
                                size: 5,
                                color: AgentXColors.cyan,
                              ),
                            ),
                          );
                        }
                        final msg = messages[idx];
                        return Align(
                          alignment: msg.isUser
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            constraints: BoxConstraints(
                              maxWidth: MediaQuery.of(ctx).size.width * 0.78,
                            ),
                            decoration: BoxDecoration(
                              color: msg.isUser
                                  ? AgentXColors.cyan.withValues(alpha: 0.18)
                                  : AgentXColors.elevated,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: msg.isUser
                                    ? AgentXColors.cyan.withValues(alpha: 0.45)
                                    : AgentXColors.borderSoft,
                              ),
                            ),
                            child: Text(
                              msg.text,
                              style: TextStyle(
                                fontSize: 13,
                                color: AgentXColors.textPrimary,
                                height: 1.4,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: qCtrl,
                          textInputAction: TextInputAction.send,
                          onSubmitted: askQuestion,
                          decoration: const InputDecoration(
                            hintText: 'Ask how to use any feature...',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        style: IconButton.styleFrom(
                          backgroundColor: AgentXColors.cyan,
                          foregroundColor: AgentXColors.onAccent,
                        ),
                        tooltip: 'Send question',
                        icon: const Icon(Icons.send_rounded, size: 18),
                        onPressed:
                            answering ? null : () => askQuestion(qCtrl.text),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    qCtrl.dispose();
  }

  Future<bool> _applyBackupJson(String raw, {bool showToast = true}) async {
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      if (decoded['missions'] is! List) {
        if (showToast) _toast('Selected file is not a valid AgentX backup.');
        return false;
      }
      final missionsJson = decoded['missions'] as List<dynamic>;
      final restoredMissions = missionsJson
          .map((e) => Mission.fromJson(e as Map<String, dynamic>))
          .toList();
      final restoredTheme = resolveAgentXTheme(
        decoded['themeMode'] as String? ?? 'dark',
      );
      final nextChecks = <String, bool>{};
      (decoded['checklistState'] as Map? ?? {}).forEach((k, v) {
        nextChecks[k.toString()] = v == true;
      });
      final nextQuiz = <String, int>{};
      (decoded['quizAnswers'] as Map? ?? {}).forEach((k, v) {
        if (v is int) nextQuiz[k.toString()] = v;
      });

      final restoredName = (decoded['userName'] as String? ?? '').trim();
      final restoredRole = _normalizeRole(decoded['userRole'] as String?);
      setState(() {
        _missions = restoredMissions;
        _selectedMissionId = decoded['selectedMissionId'] as String? ??
            (restoredMissions.isNotEmpty ? restoredMissions.first.id : null);
        if (restoredName.isNotEmpty) _userName = restoredName;
        _userRole = restoredRole;
        _themeId = restoredTheme.id;
        _autoDailyBackup =
            decoded['autoDailyBackup'] as bool? ?? _autoDailyBackup;
        _hasSeededDemo = true;
        _detectedBackupRaw = null;
        _skipBackupPrompt = false;
        _checklistState
          ..clear()
          ..addAll(nextChecks);
        _quizAnswers
          ..clear()
          ..addAll(nextQuiz);
      });
      agentXTheme.value = restoredTheme.id;
      agentXDarkMode.value = restoredTheme.isDark;
      await PlatformBridge.setAutoBackupEnabled(_autoDailyBackup);
      await _persist(skipAutoBackup: true);

      // Reschedule pending future reminders from the restored backup
      final now = DateTime.now();
      for (final mission in restoredMissions) {
        for (final task in mission.tasks) {
          if (task.status == 'verified' || task.dueAtIso == null) continue;
          final due = DateTime.tryParse(task.dueAtIso!);
          if (due != null && due.isAfter(now)) {
            await PlatformBridge.scheduleTaskNotification(
              taskId: task.id,
              taskTitle: task.title,
              missionTitle: mission.title,
              dueAt: due,
              notifTitle: task.reminderTitle,
              notifBody: task.reminderBody,
            );
          }
        }
      }

      if (showToast) {
        _toast(
          'Backup restored (${restoredMissions.length} mission${restoredMissions.length == 1 ? "" : "s"}).',
        );
      }
      return true;
    } catch (_) {
      if (showToast) _toast('Could not read backup file.');
      return false;
    }
  }

  Future<void> _restoreFromBackup() async {
    final raw = await PlatformBridge.pickAndLoadBackup();
    if (raw == null || raw.isEmpty) return;
    await _applyBackupJson(raw, showToast: true);
  }

  Future<void> _setThemeId(String id) async {
    final preset = resolveAgentXTheme(id);
    setState(() => _themeId = preset.id);
    agentXTheme.value = preset.id;
    agentXDarkMode.value = preset.isDark;
    await _persist();
  }

  Future<void> _persist({bool skipAutoBackup = false}) async {
    final payload = jsonEncode({
      'missions': _missions.map((m) => m.toJson()).toList(),
      'selectedMissionId': _selectedMissionId,
      'geminiKey': _geminiKey,
      'geminiModel': _geminiModel,
      'userName': _userName,
      'userRole': _userRole,
      'themeMode': _themeId,
      'autoDailyBackup': _autoDailyBackup,
      'lastBackupDate': _lastBackupDate,
      'lastBackupLabel': _lastBackupLabel,
      'hasSeededDemo': _hasSeededDemo,
      'askedNotifPermission': _askedNotifPermission,
      'checklistState': _checklistState,
      'quizAnswers': _quizAnswers,
    });
    await PlatformBridge.saveState(payload);
    if (!skipAutoBackup &&
        _autoDailyBackup &&
        (_userName.isNotEmpty || _missions.isNotEmpty)) {
      _backupDebounce?.cancel();
      _backupDebounce = Timer(const Duration(seconds: 2), () {
        if (mounted) _saveBackupFile(silent: true);
      });
    }
  }

  Future<void> _maybePromptNotificationPermission() async {
    if (_askedNotifPermission || !mounted) return;
    _askedNotifPermission = true;
    await _persist(skipAutoBackup: true);
    if (!mounted) return;
    final allow = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(
              Icons.notifications_active_rounded,
              color: AgentXColors.cyan,
              size: 22,
            ),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Enable Task Reminders?',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        content: Text(
          'Allow AgentX to send timely, professional mobile notifications when scheduled tasks reach their due time so nothing slips past you.',
          style: TextStyle(
            fontSize: 13.5,
            color: AgentXColors.textSecondary,
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AgentXColors.cyan,
              foregroundColor: AgentXColors.onAccent,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Allow Notifications',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
    if (allow == true) {
      final res = await PlatformBridge.requestNotificationPermission();
      if (mounted) {
        _toast(
          res == 'granted'
              ? 'Task reminders enabled.'
              : 'Confirm the system prompt to enable notifications.',
        );
      }
    }
  }

  Future<void> _saveUserName(String raw) async {
    final cleaned = raw.trim();
    if (cleaned.isEmpty) return;
    final wasFirstRun = _userName.isEmpty;
    setState(() => _userName = cleaned);
    await _persist();
    if (wasFirstRun && mounted) {
      await _maybePromptNotificationPermission();
    }
  }

  Future<void> _openEditRoleDialog() async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AgentXColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: AgentXColors.border,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              Text(
                'Your Focus',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AgentXColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Tailors starter suggestions and AI plans. You can still plan any goal.',
                style: TextStyle(
                  fontSize: 12.5,
                  color: AgentXColors.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              ..._roleOptions.map((opt) {
                final selected = opt.id == _userRole;
                return ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  title: Text(
                    opt.id,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                      color: selected
                          ? AgentXColors.cyan
                          : AgentXColors.textPrimary,
                    ),
                  ),
                  subtitle: Text(
                    opt.subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color: AgentXColors.textMuted,
                    ),
                  ),
                  trailing: selected
                      ? Icon(
                          Icons.check_rounded,
                          color: AgentXColors.cyan,
                          size: 20,
                        )
                      : null,
                  onTap: () => Navigator.pop(ctx, opt.id),
                );
              }),
            ],
          ),
        ),
      ),
    );
    if (chosen != null && chosen != _userRole) {
      setState(() => _userRole = chosen);
      await _persist();
      if (mounted) _toast('Focus updated to $chosen.');
    }
  }

  Future<void> _openEditNameDialog() async {
    final ctrl = TextEditingController(text: _userName);
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'Your Name',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        content: TextField(
          controller: ctrl,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Name',
            hintText: 'e.g., Shyam',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AgentXColors.cyan,
              foregroundColor: AgentXColors.onAccent,
            ),
            onPressed: () {
              if (ctrl.text.trim().isEmpty) return;
              Navigator.pop(ctx, true);
            },
            child: const Text(
              'Save',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
    if (saved == true && ctrl.text.trim().isNotEmpty) {
      await _saveUserName(ctrl.text);
      _toast('Updated name to ${ctrl.text.trim()}.');
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 3)),
      );
  }

  Future<void> _openGeminiKeyDialog() async {
    final ctrl = TextEditingController(text: _geminiKey);
    bool testing = false;
    GeminiTestResult? status;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text(
            'AI Planner Setup',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Paste your API key so AgentX can build custom plans for any goal you enter.',
                  style: TextStyle(
                    fontSize: 13,
                    color: AgentXColors.textSecondary,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: ctrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'API Key',
                    hintText: 'AIza...',
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AgentXColors.cyan,
                      side: BorderSide(
                        color: AgentXColors.cyan.withValues(alpha: 0.5),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: testing
                        ? null
                        : () async {
                            setDialogState(() {
                              testing = true;
                              status = null;
                            });
                            final res =
                                await AgentXEngine.testGeminiKey(ctrl.text);
                            setDialogState(() {
                              testing = false;
                              status = res;
                            });
                          },
                    icon: testing
                        ? const AgentXPulseDots(size: 5)
                        : const Icon(Icons.bolt_rounded, size: 17),
                    label: Text(
                      testing ? 'Testing connection...' : 'Test Connection',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  width: double.infinity,
                  child: TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: AgentXColors.cyan,
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () async {
                      final ok = await PlatformBridge.openUrl(
                        'https://aistudio.google.com/apikey',
                      );
                      if (!ok) {
                        _toast('Open aistudio.google.com/apikey in your browser.');
                      }
                    },
                    icon: const Icon(Icons.open_in_new_rounded, size: 15),
                    label: const Text(
                      'Get your Gemini API key',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                if (status != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: (status!.ok
                              ? AgentXColors.verified
                              : AgentXColors.error)
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: (status!.ok
                                ? AgentXColors.verified
                                : AgentXColors.error)
                            .withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          status!.ok
                              ? Icons.check_circle_rounded
                              : Icons.error_outline_rounded,
                          size: 16,
                          color: status!.ok
                              ? AgentXColors.verified
                              : AgentXColors.error,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            status!.message,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: status!.ok
                                  ? AgentXColors.verified
                                  : AgentXColors.error,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            if (_geminiKey.isNotEmpty)
              TextButton(
                onPressed: () {
                  ctrl.clear();
                  Navigator.pop(ctx, true);
                },
                child: Text(
                  'Clear',
                  style: TextStyle(color: AgentXColors.error),
                ),
              ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AgentXColors.cyan,
                foregroundColor: AgentXColors.onAccent,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text(
                'Save',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      final newKey = ctrl.text.trim();
      setState(() {
        _geminiKey = newKey;
        if (newKey.isEmpty) {
          _geminiModel = '';
        } else if (status?.ok == true && status?.model != null) {
          _geminiModel = status!.model!;
        }
      });
      await _persist();
      if (newKey.isEmpty) {
        _toast('API key cleared — using offline mode.');
      } else if (status?.ok == true) {
        _toast('Connected and ready.');
      } else {
        _toast('Key saved. Tap Test Connection to verify anytime.');
      }
    }
  }

  AgentTask? _matchTaskByQuery(Mission mission, String rawQuery) {
    if (mission.tasks.isEmpty) return null;
    final q = rawQuery.toLowerCase().trim();
    if (q.isEmpty) return null;

    // Numeric / ordinal match (e.g. "first", "2", "task 3")
    final ordinals = {
      'first': 1,
      '1st': 1,
      'one': 1,
      'second': 2,
      '2nd': 2,
      'two': 2,
      'third': 3,
      '3rd': 3,
      'three': 3,
      'fourth': 4,
      '4th': 4,
      'four': 4,
      'fifth': 5,
      '5th': 5,
      'five': 5,
      'sixth': 6,
      '6th': 6,
      'six': 6,
    };
    final numMatch = RegExp(r'\b(\d{1,2})\b').firstMatch(q);
    if (numMatch != null) {
      final idx = int.tryParse(numMatch.group(1)!);
      if (idx != null && idx >= 1 && idx <= mission.tasks.length) {
        return mission.tasks[idx - 1];
      }
    }
    for (final entry in ordinals.entries) {
      if (RegExp('\\b${entry.key}\\b').hasMatch(q) &&
          entry.value <= mission.tasks.length) {
        return mission.tasks[entry.value - 1];
      }
    }

    // Direct substring match
    for (final t in mission.tasks) {
      if (t.title.toLowerCase().contains(q)) return t;
    }

    // Word overlap scoring
    final words = q
        .split(RegExp(r'\W+'))
        .where((w) => w.length >= 3)
        .toSet();
    if (words.isEmpty) return null;
    AgentTask? best;
    int bestScore = 0;
    for (final t in mission.tasks) {
      final titleLower = t.title.toLowerCase();
      int score = 0;
      for (final w in words) {
        if (titleLower.contains(w)) score++;
      }
      if (score > bestScore) {
        bestScore = score;
        best = t;
      }
    }
    return bestScore > 0 ? best : null;
  }

  Mission? _matchMissionByQuery(String rawQuery) {
    if (_missions.isEmpty) return null;
    final q = rawQuery.toLowerCase().trim();
    if (q.isEmpty) return _activeMission;

    final ordinals = {
      'first': 1,
      '1st': 1,
      'one': 1,
      'second': 2,
      '2nd': 2,
      'two': 2,
      'third': 3,
      '3rd': 3,
      'three': 3,
      'fourth': 4,
      '4th': 4,
      'fifth': 5,
      '5th': 5,
    };
    final numMatch = RegExp(r'\b(\d{1,2})\b').firstMatch(q);
    if (numMatch != null) {
      final idx = int.tryParse(numMatch.group(1)!);
      if (idx != null && idx >= 1 && idx <= _missions.length) {
        return _missions[idx - 1];
      }
    }
    for (final entry in ordinals.entries) {
      if (RegExp('\\b${entry.key}\\b').hasMatch(q) &&
          entry.value <= _missions.length) {
        return _missions[entry.value - 1];
      }
    }
    for (final m in _missions) {
      if (m.title.toLowerCase().contains(q) || m.goal.toLowerCase().contains(q)) {
        return m;
      }
    }
    final words = q.split(RegExp(r'\W+')).where((w) => w.length >= 3).toSet();
    if (words.isEmpty) return null;
    Mission? best;
    int bestScore = 0;
    for (final m in _missions) {
      final hay = '${m.title} ${m.goal}'.toLowerCase();
      int score = 0;
      for (final w in words) {
        if (hay.contains(w)) score++;
      }
      if (score > bestScore) {
        bestScore = score;
        best = m;
      }
    }
    return bestScore > 0 ? best : null;
  }

  Future<void> _runVoiceAutomation() async {
    if (_busy || _voiceThinking) return;
    if (_voiceRecording) {
      await _finishVoiceRecording();
      return;
    }
    if (_geminiKey.trim().isEmpty) {
      _toast('Add an AI key in Settings → AI Planner to use the voice assistant.');
      _openGeminiKeyDialog();
      return;
    }

    final status = await PlatformBridge.startVoiceRecording();
    if (!mounted) return;
    if (status == 'denied') {
      _toast('Allow microphone permission to talk to the AgentX assistant.');
      return;
    }
    if (status != 'started') {
      _toast('Could not start microphone recording on this device.');
      return;
    }

    _voiceTimer?.cancel();
    _ampTimer?.cancel();
    _resetVoiceVad();
    setState(() {
      _voiceActive = true;
      _voiceRecording = true;
      _voiceThinking = false;
      _voiceElapsedSec = 0;
      _voiceLevel = 0.0;
    });
    _voiceTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !_voiceRecording) return;
      setState(() => _voiceElapsedSec++);
      if (_voiceElapsedSec >= 45) {
        _finishVoiceRecording();
      }
    });
    var ampBusy = false;
    _ampTimer = Timer.periodic(const Duration(milliseconds: 180), (_) async {
      if (ampBusy || !mounted || !_voiceRecording) return;
      ampBusy = true;
      try {
        final amp = await PlatformBridge.getVoiceAmplitude();
        if (!mounted || !_voiceRecording) return;
        _totalTicks++;

        // Calibrate room noise floor from initial ambient samples (ignore loud speech)
        if (_totalTicks <= 5 && !_heardSpeech && amp > 0 && amp <= 2400) {
          _noiseSamples.add(amp);
          final sorted = List<int>.from(_noiseSamples)..sort();
          _noiseFloor = sorted[sorted.length ~/ 2].toDouble().clamp(120.0, 1600.0);
        }

        final speechThreshold = (_noiseFloor * 2.5).clamp(900.0, 4200.0);
        final silenceThreshold = (_noiseFloor * 1.55).clamp(550.0, 2600.0);

        final norm = ((amp - _noiseFloor * 0.5) / 13000.0).clamp(0.0, 1.0);
        final smoothed = (_voiceLevel * 0.40) + (norm * 0.60);
        final wasHeard = _heardSpeech;
        final wasFinishing = _finishingSoon;

        if (amp >= speechThreshold) {
          _consecutiveLoudTicks++;
          _speechTicks++;
          _quietTicks = 0;
          if (_consecutiveLoudTicks >= 2) {
            _heardSpeech = true;
          }
        } else if (amp >= silenceThreshold) {
          // Soft continuation or syllable — reset pause counter so mid-sentence never clips
          _consecutiveLoudTicks = 0;
          _quietTicks = 0;
        } else {
          _consecutiveLoudTicks = 0;
          if (_heardSpeech) {
            _quietTicks++;
          }
        }

        _finishingSoon = _heardSpeech && _quietTicks >= 5;

        if ((smoothed - _voiceLevel).abs() > 0.04 ||
            wasHeard != _heardSpeech ||
            wasFinishing != _finishingSoon) {
          setState(() => _voiceLevel = smoothed);
        }

        // Send only after ~2.2s continuous true silence following confirmed speech
        if (_heardSpeech && _speechTicks >= 2 && _quietTicks >= 12) {
          await _finishVoiceRecording();
        } else if (!_heardSpeech && _totalTicks >= 55) {
          await _cancelVoiceRecording();
          if (mounted) {
            _toast('No speech detected — tap the orb to try again.');
          }
        }
      } finally {
        ampBusy = false;
      }
    });
  }

  void _resetVoiceVad() {
    _heardSpeech = false;
    _quietTicks = 0;
    _totalTicks = 0;
    _speechTicks = 0;
    _consecutiveLoudTicks = 0;
    _finishingSoon = false;
    _noiseSamples.clear();
    _noiseFloor = 220.0;
  }

  Future<void> _cancelVoiceRecording() async {
    _voiceTimer?.cancel();
    _voiceTimer = null;
    _ampTimer?.cancel();
    _ampTimer = null;
    await PlatformBridge.cancelVoiceRecording();
    if (mounted) {
      setState(() {
        _voiceRecording = false;
        _voiceThinking = false;
        _voiceActive = false;
        _voiceElapsedSec = 0;
        _voiceLevel = 0.0;
        _resetVoiceVad();
      });
    }
  }

  Future<void> _finishVoiceRecording() async {
    if (!_voiceRecording) return;
    _voiceTimer?.cancel();
    _voiceTimer = null;
    _ampTimer?.cancel();
    _ampTimer = null;
    setState(() {
      _voiceRecording = false;
      _voiceThinking = true;
      _voiceActive = true;
      _voiceLevel = 0.0;
      _finishingSoon = false;
    });

    try {
      final audioBase64 = await PlatformBridge.stopVoiceRecording();
      if (!mounted) return;
      if (audioBase64 == null || audioBase64.isEmpty) {
        _toast('Recording was too short. Tap the orb and speak naturally.');
        return;
      }

      final result = await AgentXEngine.interpretVoiceAudioCommands(
        audioBase64: audioBase64,
        geminiApiKey: _geminiKey,
        userName: _userName,
        missionTitles: _missions.map((m) => m.title).toList(),
        activeTaskTitles:
            _activeMission?.tasks.map((t) => t.title).toList() ?? const [],
      );
      if (!mounted) return;

      if (result.error != null) {
        _toast(result.error!);
        return;
      }
      if (result.commands.isEmpty) {
        _toast(
          result.reply.isNotEmpty
              ? result.reply
              : 'I couldn\'t catch a command. Please try again.',
        );
        return;
      }

      await _executeVoiceCommands(
        result.commands,
        assistantReply: result.reply,
        transcript: result.transcript,
      );
    } finally {
      if (mounted) {
        setState(() {
          _voiceThinking = false;
          _voiceRecording = false;
          _voiceActive = false;
          _voiceElapsedSec = 0;
          _voiceLevel = 0.0;
          _resetVoiceVad();
        });
      }
    }
  }

  Future<void> _executeVoiceCommands(
    List<VoiceCommand> commands, {
    String assistantReply = '',
    String transcript = '',
  }) async {
    if (!mounted || commands.isEmpty) return;

    final summaries = <String>[];
    for (final cmd in commands) {
      if (!mounted) break;
      final mission = _activeMission;

      switch (cmd.action) {
        case 'switch_theme':
          final preset = resolveAgentXTheme(cmd.target);
          await _setThemeId(preset.id);
          summaries.add('${preset.label} theme');
          break;

        case 'navigate_tab':
          final idx = switch (cmd.target) {
            'execute' => 1,
            'activity' => 2,
            'settings' => 3,
            _ => 0,
          };
          _goToTab(idx);
          summaries.add('Opened ${cmd.target}');
          break;

        case 'execute_section':
          final sec = switch (cmd.target) {
            'plan' => 1,
            'report' => 2,
            _ => 0,
          };
          setState(() => _executeSection = sec);
          _goToTab(1);
          summaries.add('Opened ${cmd.target}');
          break;

        case 'log_filter':
          setState(() => _logFilter = cmd.target.isNotEmpty ? cmd.target : 'ALL');
          _goToTab(2);
          summaries.add('Filtered $_logFilter');
          break;

        case 'rename_user':
          if (cmd.query.trim().isNotEmpty) {
            await _saveUserName(cmd.query.trim());
            summaries.add('Renamed to ${cmd.query.trim()}');
          }
          break;

        case 'open_api_key':
          await _openGeminiKeyDialog();
          summaries.add('Opened AI Key');
          break;

        case 'allow_notifications':
          final res = await PlatformBridge.requestNotificationPermission();
          _askedNotifPermission = true;
          await _persist(skipAutoBackup: true);
          if (res == 'disabled') {
            await PlatformBridge.openNotificationSettings();
          }
          summaries.add(
            res == 'granted' ? 'Alerts enabled' : 'Opened alert prompt',
          );
          break;

        case 'exact_alarm_settings':
          await PlatformBridge.openExactAlarmSettings();
          summaries.add('Opened exact alarms');
          break;

        case 'toggle_auto_backup':
          final on = cmd.target != 'off';
          setState(() => _autoDailyBackup = on);
          if (!on) _backupDebounce?.cancel();
          await PlatformBridge.setAutoBackupEnabled(on);
          await _persist(skipAutoBackup: !on);
          summaries.add('Auto-backup ${on ? "ON" : "OFF"}');
          break;

        case 'restore_backup':
          await _restoreFromBackup();
          summaries.add('Opened restore');
          break;

        case 'backup_local':
          await _saveBackupFile();
          summaries.add('Saved local backup');
          break;

        case 'backup_drive':
          await _saveBackupToDrive();
          summaries.add('Opening Google Drive');
          break;

        case 'export_pdf':
          if (mission == null) {
            _toast('Create a mission first to export a PDF report.');
            break;
          }
          final name = await PlatformBridge.sharePdfReport(
            mission: mission,
            typeLabel: toolShortLabel,
          );
          summaries.add(name != null ? 'Prepared PDF' : 'PDF failed');
          break;

        case 'share_summary':
          if (mission == null) {
            _toast('Create a mission first to share a summary.');
            break;
          }
          final lines = <String>[
            'AgentX — ${mission.title}',
            'Goal: ${mission.goal}',
            'Progress: ${mission.progressPercent}% (${mission.verifiedTasks}/${mission.totalTasks} done)',
            '',
            ...mission.tasks.map(
              (t) => '${t.status == "verified" ? "[x]" : "[ ]"} ${t.dayLabel}: ${t.title}',
            ),
          ];
          await PlatformBridge.shareText(
            title: mission.title,
            text: lines.join('\n'),
          );
          summaries.add('Shared summary');
          break;

        case 'open_help':
          await _openHelpAssistantSheet();
          summaries.add('Opened Help');
          break;

        case 'switch_mission':
          final match = _matchMissionByQuery(cmd.query);
          if (match == null) {
            _toast('Could not find a mission matching "${cmd.query}".');
            break;
          }
          setState(() {
            _selectedMissionId = match.id;
            _executeSection = 0;
          });
          _goToTab(1);
          await _persist(skipAutoBackup: true);
          summaries.add('Opened ${match.title}');
          break;

        case 'delete_mission':
          final match = _matchMissionByQuery(cmd.query);
          if (match == null) {
            _toast('No matching mission to delete.');
            break;
          }
          await _deleteMission(match);
          summaries.add('Deleted ${match.title}');
          break;

        case 'clear_all_missions':
          await _resetDemo();
          summaries.add('Clear confirmation opened');
          break;

        case 'run_all_pending':
          if (mission == null) {
            _toast('No active mission found.');
            break;
          }
          _goToTab(1);
          await _runAllPending(mission);
          summaries.add('Ran all pending tasks');
          break;

        case 'adapt_mission':
          if (mission == null) {
            _toast('No active mission found.');
            break;
          }
          _goToTab(1);
          await _adaptMission(mission);
          summaries.add('Adapted mission');
          break;

        case 'add_task':
          if (mission == null) {
            _toast('Create a mission first before adding a task.');
            break;
          }
          final title =
              cmd.query.trim().isNotEmpty ? cmd.query.trim() : transcript.trim();
          if (title.isEmpty) break;
          AgentXEngine.addCustomTask(
            mission,
            title: title,
            dayLabel: 'Custom',
            toolName: 'create_task_checklist',
          );
          setState(() => _executeSection = 0);
          _goToTab(1);
          await _persist();
          summaries.add('Added "$title"');
          break;

        case 'open_task':
          if (mission == null) {
            _toast('No active mission found.');
            break;
          }
          final target = _matchTaskByQuery(mission, cmd.query) ??
              (mission.tasks.isNotEmpty ? mission.tasks.first : null);
          if (target == null) break;
          _goToTab(1);
          await _openStepDetailSheet(mission, target);
          summaries.add('Opened "${target.title}"');
          break;

        case 'complete_task':
        case 'uncomplete_task':
          if (mission == null) {
            _toast('No active mission found.');
            break;
          }
          final target = _matchTaskByQuery(mission, cmd.query);
          if (target == null) {
            _toast('Could not find a task matching "${cmd.query}".');
            break;
          }
          _goToTab(1);
          await _toggleCheckbox(mission, target, cmd.action == 'complete_task');
          summaries.add(
            '${cmd.action == "complete_task" ? "Completed" : "Reopened"} "${target.title}"',
          );
          break;

        case 'delete_task':
          if (mission == null) {
            _toast('No active mission found.');
            break;
          }
          final target = _matchTaskByQuery(mission, cmd.query);
          if (target == null) {
            _toast('Could not find a task matching "${cmd.query}".');
            break;
          }
          _goToTab(1);
          await _deleteTaskImmediately(mission, target);
          summaries.add('Deleted "${target.title}"');
          break;

        case 'set_reminder':
          if (mission == null) {
            _toast('No active mission found.');
            break;
          }
          final target = _matchTaskByQuery(mission, cmd.query) ??
              mission.tasks.firstWhere(
                (t) => t.status != 'verified',
                orElse: () => mission.tasks.first,
              );
          final due = DateTime.now().add(Duration(minutes: cmd.offsetMinutes));
          _goToTab(1);
          await _setTaskDueTime(mission, target, due);
          summaries.add('Reminder set on "${target.title}"');
          break;

        case 'clear_reminder':
          if (mission == null) {
            _toast('No active mission found.');
            break;
          }
          final target = _matchTaskByQuery(mission, cmd.query) ??
              mission.tasks.firstWhere(
                (t) => t.dueAtIso != null,
                orElse: () => mission.tasks.first,
              );
          await _setTaskDueTime(mission, target, null);
          summaries.add('Cleared reminder');
          break;

        case 'add_to_calendar':
          if (mission == null) {
            _toast('No active mission found.');
            break;
          }
          final target = _matchTaskByQuery(mission, cmd.query) ??
              (mission.tasks.isNotEmpty ? mission.tasks.first : null);
          if (target == null) break;
          await PlatformBridge.addToCalendar(
            title: 'AgentX: ${target.title}',
            description:
                '${mission.title} (${target.dayLabel}) — ${target.description}',
            offsetHours: 2,
            durationMinutes: 45,
          );
          summaries.add('Calendar opened');
          break;

        case 'create_mission':
        default:
          final goalText = cmd.query.trim().isNotEmpty
              ? cmd.query.trim()
              : transcript.trim();
          if (goalText.isEmpty) break;
          setState(() => _busy = true);
          final res = await AgentXEngine.createMissionWithFeedback(
            goal: goalText,
            horizonDays: cmd.horizonDays,
            dailyMinutes: cmd.dailyMinutes,
            skillLevel: cmd.skillLevel,
            focusStyle: cmd.focusStyle,
            userPatternSummary:
                AgentXEngine.analyzeProductivity(_missions).promptSummary,
            userRole: _userRole,
            geminiApiKey: _geminiKey,
          );
          if (!mounted) return;
          setState(() {
            _missions.insert(0, res.mission);
            _selectedMissionId = res.mission.id;
            if (res.modelUsed != null) _geminiModel = res.modelUsed!;
            _executeSection = 0;
            _busy = false;
          });
          _goToTab(1);
          await _persist();
          summaries.add('Built "${res.mission.title}"');
          break;
      }
    }

    if (!mounted) return;
    if (assistantReply.isNotEmpty) {
      _toast(
        transcript.isNotEmpty
            ? '“$transcript” — $assistantReply'
            : assistantReply,
      );
    } else if (summaries.length > 1) {
      _toast('Done (${summaries.length}): ${summaries.join(" · ")}');
    } else if (summaries.length == 1 &&
        commands.first.action == 'create_mission') {
      _toast('Created mission: ${summaries.first}');
    }
  }

  Future<void> _openNewMissionSheet() async {
    final goalCtrl = TextEditingController();
    final contextCtrl = TextEditingController();
    int days = 3;
    int dailyMinutes = 90;
    String skillLevel = 'Intermediate';
    String focusStyle = 'Hands-on Practice';
    bool showPersonalize = false;

    final submitted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final canSubmit = goalCtrl.text.trim().length >= 3;
          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 14,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 22,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AgentXColors.border,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'New Goal',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                          ),
                        ),
                      ),
                      InkWell(
                        borderRadius: BorderRadius.circular(99),
                        onTap: () {
                          Navigator.pop(ctx, false);
                          _openGeminiKeyDialog();
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: (_geminiKey.isNotEmpty
                                    ? AgentXColors.verified
                                    : AgentXColors.warn)
                                .withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _geminiKey.isNotEmpty
                                    ? Icons.auto_awesome_rounded
                                    : Icons.key_rounded,
                                size: 13,
                                color: _geminiKey.isNotEmpty
                                    ? AgentXColors.verified
                                    : AgentXColors.warn,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                _geminiKey.isNotEmpty
                                    ? 'AI Ready'
                                    : 'Add AI Key',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: _geminiKey.isNotEmpty
                                      ? AgentXColors.verified
                                      : AgentXColors.warn,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  // Clean primary goal input card
                  Container(
                    padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                    decoration: BoxDecoration(
                      color: AgentXColors.canvas,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: canSubmit
                            ? AgentXColors.cyan.withValues(alpha: 0.55)
                            : AgentXColors.border,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: goalCtrl,
                            maxLines: 3,
                            minLines: 2,
                            onChanged: (_) => setSheetState(() {}),
                            decoration: InputDecoration(
                              hintText:
                                  'What do you want to achieve?\ne.g., Prepare for DBMS exam in 5 days',
                              hintStyle: TextStyle(
                                fontSize: 14,
                                color: AgentXColors.textMuted,
                                height: 1.4,
                              ),
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              filled: false,
                              contentPadding: EdgeInsets.zero,
                              isDense: true,
                            ),
                            style: const TextStyle(
                              fontSize: 15,
                              height: 1.4,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Speak your goal',
                          style: IconButton.styleFrom(
                            backgroundColor:
                                AgentXColors.cyan.withValues(alpha: 0.14),
                            foregroundColor: AgentXColors.cyan,
                          ),
                          icon: const Icon(Icons.graphic_eq_rounded, size: 20),
                          onPressed: () async {
                            try {
                              final spoken =
                                  await PlatformBridge.listenForSpeech(
                                prompt: 'Speak your goal or plan',
                              );
                              if (spoken != null && spoken.isNotEmpty) {
                                final parsed =
                                    AgentXEngine.parseVoiceGoal(spoken);
                                setSheetState(() {
                                  goalCtrl.text = parsed.goal;
                                  days = [1, 2, 3, 4, 5, 7, 14].reduce((a, b) =>
                                      (a - parsed.horizonDays).abs() <=
                                              (b - parsed.horizonDays).abs()
                                          ? a
                                          : b);
                                  dailyMinutes = [30, 60, 90, 120, 180].reduce(
                                      (a, b) => (a - parsed.dailyMinutes)
                                                  .abs() <=
                                              (b - parsed.dailyMinutes).abs()
                                          ? a
                                          : b);
                                  skillLevel = parsed.skillLevel;
                                  focusStyle = parsed.focusStyle;
                                });
                              }
                            } on PlatformException {
                              _toast(
                                'Voice input is unavailable on this device.',
                              );
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  // Light 1-tap starter chips
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: _starterChipsForRole(_userRole).map((p) {
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ActionChip(
                            visualDensity: VisualDensity.compact,
                            backgroundColor: AgentXColors.elevated,
                            side: BorderSide(color: AgentXColors.borderSoft),
                            label: Text(
                              p.$1,
                              style: TextStyle(
                                fontSize: 12,
                                color: AgentXColors.textSecondary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            onPressed: () {
                              setSheetState(() {
                                goalCtrl.text = p.$2;
                                days = p.$3;
                                focusStyle = p.$4;
                              });
                            },
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  // Compact single-bar Timeline + Daily Time picker
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AgentXColors.canvas,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AgentXColors.borderSoft),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<int>(
                              value: days,
                              isExpanded: true,
                              dropdownColor: AgentXColors.elevated,
                              icon: Icon(
                                Icons.keyboard_arrow_down_rounded,
                                size: 18,
                                color: AgentXColors.textMuted,
                              ),
                              items: [1, 2, 3, 4, 5, 7, 14]
                                  .map((d) => DropdownMenuItem(
                                        value: d,
                                        child: Text(
                                          '$d day${d > 1 ? "s" : ""}',
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ))
                                  .toList(),
                              onChanged: (v) =>
                                  setSheetState(() => days = v ?? 3),
                            ),
                          ),
                        ),
                        Container(
                          width: 1,
                          height: 24,
                          margin: const EdgeInsets.symmetric(horizontal: 12),
                          color: AgentXColors.borderSoft,
                        ),
                        Expanded(
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<int>(
                              value: dailyMinutes,
                              isExpanded: true,
                              dropdownColor: AgentXColors.elevated,
                              icon: Icon(
                                Icons.keyboard_arrow_down_rounded,
                                size: 18,
                                color: AgentXColors.textMuted,
                              ),
                              items: const [
                                DropdownMenuItem(
                                  value: 30,
                                  child: Text('30 min/day',
                                      style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700)),
                                ),
                                DropdownMenuItem(
                                  value: 60,
                                  child: Text('1 hr/day',
                                      style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700)),
                                ),
                                DropdownMenuItem(
                                  value: 90,
                                  child: Text('90 min/day',
                                      style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700)),
                                ),
                                DropdownMenuItem(
                                  value: 120,
                                  child: Text('2 hrs/day',
                                      style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700)),
                                ),
                                DropdownMenuItem(
                                  value: 180,
                                  child: Text('3 hrs/day',
                                      style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700)),
                                ),
                              ],
                              onChanged: (v) =>
                                  setSheetState(() => dailyMinutes = v ?? 90),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  // Collapsible optional personalization (keeps sheet calm!)
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => setSheetState(
                      () => showPersonalize = !showPersonalize,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.tune_rounded,
                            size: 16,
                            color: AgentXColors.cyan,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Personalize plan · $skillLevel · $focusStyle',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: AgentXColors.textSecondary,
                              ),
                            ),
                          ),
                          Icon(
                            showPersonalize
                                ? Icons.keyboard_arrow_up_rounded
                                : Icons.keyboard_arrow_down_rounded,
                            size: 18,
                            color: AgentXColors.textMuted,
                          ),
                        ],
                      ),
                    ),
                  ),
                  AnimatedCrossFade(
                    duration: const Duration(milliseconds: 220),
                    crossFadeState: showPersonalize
                        ? CrossFadeState.showSecond
                        : CrossFadeState.showFirst,
                    firstChild: const SizedBox.shrink(),
                    secondChild: Padding(
                      padding: const EdgeInsets.only(top: 6, bottom: 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: AgentXColors.canvas,
                              borderRadius: BorderRadius.circular(11),
                              border:
                                  Border.all(color: AgentXColors.borderSoft),
                            ),
                            child: Row(
                              children: ['Beginner', 'Intermediate', 'Advanced']
                                  .map((lvl) {
                                final active = skillLevel == lvl;
                                return Expanded(
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(8),
                                    onTap: () =>
                                        setSheetState(() => skillLevel = lvl),
                                    child: AnimatedContainer(
                                      duration:
                                          const Duration(milliseconds: 180),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: active
                                            ? AgentXColors.cyan
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      alignment: Alignment.center,
                                      child: Text(
                                        lvl,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: active
                                              ? FontWeight.w800
                                              : FontWeight.w600,
                                          color: active
                                              ? AgentXColors.onAccent
                                              : AgentXColors.textSecondary,
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              'Fast Basics',
                              'Hands-on Practice',
                              'Exam Prep',
                              'Deep Mastery',
                            ].map((style) {
                              final active = focusStyle == style;
                              return ChoiceChip(
                                visualDensity: VisualDensity.compact,
                                selected: active,
                                selectedColor: AgentXColors.cyan,
                                backgroundColor: AgentXColors.elevated,
                                side: BorderSide(
                                  color: active
                                      ? AgentXColors.cyan
                                      : AgentXColors.borderSoft,
                                ),
                                label: Text(
                                  style,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: active
                                        ? AgentXColors.onAccent
                                        : AgentXColors.textSecondary,
                                  ),
                                ),
                                onSelected: (_) =>
                                    setSheetState(() => focusStyle = style),
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: contextCtrl,
                            maxLines: 2,
                            decoration: const InputDecoration(
                              labelText: 'Topics or constraints (optional)',
                              hintText: 'e.g., Weak at SQL joins; morning slots',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AgentXColors.cyan,
                        foregroundColor: AgentXColors.onAccent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: canSubmit
                          ? () => Navigator.of(ctx).pop(true)
                          : null,
                      icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                      label: const Text(
                        'Build My Plan',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    if (submitted == true && goalCtrl.text.trim().isNotEmpty) {
      setState(() {
        _busy = true;
      });
      final res = await AgentXEngine.createMissionWithFeedback(
        goal: goalCtrl.text.trim(),
        horizonDays: days,
        dailyMinutes: dailyMinutes,
        skillLevel: skillLevel,
        focusStyle: focusStyle,
        extraContext: contextCtrl.text.trim(),
        userPatternSummary:
            AgentXEngine.analyzeProductivity(_missions).promptSummary,
        userRole: _userRole,
        geminiApiKey: _geminiKey,
      );
      setState(() {
        _missions.insert(0, res.mission);
        _selectedMissionId = res.mission.id;
        if (res.modelUsed != null) _geminiModel = res.modelUsed!;
        _executeSection = 0; // Land directly on Checklist
        _busy = false;
      });
      _goToTab(1);
      await _persist();
      _toast(
        res.notice ??
            'Created ${res.mission.totalTasks} steps for your goal.',
      );
    }
  }

  Future<void> _openAddCustomTaskDialog(Mission mission) async {
    final titleCtrl = TextEditingController();
    final dayCtrl = TextEditingController(text: 'Day 1');
    String selectedTool = 'create_task_checklist';

    final added = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text(
            'Add Custom Task',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Task title',
                  hintText: 'e.g., Revise Chapter 4 formulas',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: dayCtrl,
                      decoration: const InputDecoration(labelText: 'Day / Group'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: selectedTool,
                      dropdownColor: AgentXColors.elevated,
                      decoration: const InputDecoration(labelText: 'Type'),
                      items: registeredTools
                          .map((t) => DropdownMenuItem(
                                value: t.name,
                                child: Text(t.shortType),
                              ))
                          .toList(),
                      onChanged: (v) => setDialogState(
                        () => selectedTool = v ?? 'create_task_checklist',
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AgentXColors.cyan,
                foregroundColor: AgentXColors.onAccent,
              ),
              onPressed: () {
                if (titleCtrl.text.trim().isEmpty) return;
                Navigator.pop(ctx, true);
              },
              child: const Text(
                'Add',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    );

    if (added == true && titleCtrl.text.trim().isNotEmpty) {
      AgentXEngine.addCustomTask(
        mission,
        title: titleCtrl.text.trim(),
        dayLabel: dayCtrl.text.trim().isNotEmpty ? dayCtrl.text.trim() : 'Custom',
        toolName: selectedTool,
      );
      setState(() {});
      await _persist();
      _toast('Added "${titleCtrl.text.trim()}" to Pending.');
    }
  }

  Future<void> _openStepDetailSheet(Mission mission, AgentTask task) async {
    bool loadingGuide = false;
    bool autoRequested = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          Future<void> loadGuide({bool force = false}) async {
            if (loadingGuide) return;
            if (!force &&
                task.detailGuide != null &&
                task.detailGuide!.trim().isNotEmpty) {
              return;
            }
            setSheetState(() => loadingGuide = true);
            final guide = await AgentXEngine.generateTaskGuide(
              missionTitle: mission.title,
              missionGoal: mission.goal,
              taskTitle: task.title,
              taskDescription: task.description,
              geminiApiKey: _geminiKey,
            );
            task.detailGuide = guide;
            await _persist(skipAutoBackup: true);
            if (!ctx.mounted) return;
            setSheetState(() => loadingGuide = false);
          }

          if (!autoRequested) {
            autoRequested = true;
            if (task.detailGuide == null || task.detailGuide!.trim().isEmpty) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (ctx.mounted) loadGuide();
              });
            }
          }

          final isOk = task.verification?.verified == true;
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.78,
            minChildSize: 0.48,
            maxChildSize: 0.95,
            builder: (ctx, scrollCtrl) => ListView(
              controller: scrollCtrl,
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AgentXColors.border,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Text(
                      '${task.dayLabel.toUpperCase()} · ${toolShortLabel(task.toolName).toUpperCase()}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.9,
                        color: AgentXColors.cyan,
                      ),
                    ),
                    const Spacer(),
                    StatusBadge(status: task.status),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  task.title,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  task.description,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: AgentXColors.textSecondary,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AgentXColors.card,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AgentXColors.cyan.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.menu_book_rounded,
                            size: 16,
                            color: AgentXColors.cyan,
                          ),
                          const SizedBox(width: 7),
                          Text(
                            'Action Guide & Resources',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: AgentXColors.textPrimary,
                            ),
                          ),
                          const Spacer(),
                          IconButton(
                            tooltip: 'Refresh guide',
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints(
                              minWidth: 30,
                              minHeight: 30,
                            ),
                            padding: EdgeInsets.zero,
                            icon: Icon(
                              Icons.refresh_rounded,
                              size: 17,
                              color: AgentXColors.textMuted,
                            ),
                            onPressed: loadingGuide
                                ? null
                                : () => loadGuide(force: true),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (loadingGuide)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(
                            children: [
                              AgentXPulseDots(
                                size: 4.5,
                                color: AgentXColors.cyan,
                              ),
                              const SizedBox(width: 10),
                              Text(
                                'Preparing detailed guide...',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: AgentXColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        Text(
                          (task.detailGuide ?? '').trim().isNotEmpty
                              ? task.detailGuide!
                              : 'Tap refresh to load detailed steps, resources, and tips for this task.',
                          style: TextStyle(
                            fontSize: 12.8,
                            color: AgentXColors.textPrimary,
                            height: 1.48,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (task.artifact != null)
                  ArtifactPanel(
                    artifact: task.artifact!,
                    checklistState: _checklistState,
                    quizAnswers: _quizAnswers,
                    keyPrefix: task.id,
                    onToggleCheck: (k, v) async {
                      setState(() => _checklistState[k] = v);
                      setSheetState(() {});
                      await _persist();
                    },
                    onPickQuiz: (k, idx) async {
                      setState(() => _quizAnswers[k] = idx);
                      setSheetState(() {});
                      await _persist();
                    },
                  )
                else
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AgentXColors.canvas,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AgentXColors.borderSoft),
                    ),
                    child: Text(
                      'Run or tick this task to generate its result and verification checks.',
                      style: TextStyle(
                        fontSize: 13,
                        color: AgentXColors.textSecondary,
                      ),
                    ),
                  ),
                if (task.verification != null) ...[
                  const SizedBox(height: 14),
                  Theme(
                    data: Theme.of(ctx).copyWith(dividerColor: Colors.transparent),
                    child: Container(
                      decoration: BoxDecoration(
                        color: AgentXColors.canvas,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AgentXColors.borderSoft),
                      ),
                      child: ExpansionTile(
                        tilePadding: const EdgeInsets.symmetric(horizontal: 14),
                        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                        leading: Icon(
                          isOk
                              ? Icons.verified_rounded
                              : Icons.error_outline_rounded,
                          color: isOk
                              ? AgentXColors.verified
                              : AgentXColors.error,
                          size: 20,
                        ),
                        title: Text(
                          task.verification!.summary,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: isOk
                                ? AgentXColors.verified
                                : AgentXColors.error,
                          ),
                        ),
                        children: task.verification!.checks
                            .map(
                              (c) => Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      c.passed
                                          ? Icons.check_rounded
                                          : Icons.close_rounded,
                                      size: 16,
                                      color: c.passed
                                          ? AgentXColors.verified
                                          : AgentXColors.error,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        '${c.name}: ${c.detail}',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: AgentXColors.textSecondary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                            .toList(),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                if (task.status == 'failed')
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AgentXColors.cyan,
                        foregroundColor: AgentXColors.onAccent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () async {
                        Navigator.pop(ctx);
                        await _recoverOne(mission, task);
                      },
                      icon: const Icon(Icons.replay_rounded),
                      label: const Text(
                        'Fix & Retry',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  )
                else if (task.status != 'verified')
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AgentXColors.cyan,
                        foregroundColor: AgentXColors.onAccent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () async {
                        AgentXEngine.executeTask(mission, task);
                        setState(() {});
                        setSheetState(() {});
                        await _persist();
                      },
                      icon: const Icon(Icons.check_rounded),
                      label: const Text(
                        'Run & Mark Complete',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  String _formatDueLabel(String iso) {
    final dt = DateTime.tryParse(iso);
    if (dt == null) return '';
    String p(int v) => v.toString().padLeft(2, '0');
    final now = DateTime.now();
    final sameDay = dt.year == now.year && dt.month == now.month && dt.day == now.day;
    final hhmm = '${p(dt.hour)}:${p(dt.minute)}';
    return sameDay ? 'Due $hhmm' : 'Due ${dt.day}/${dt.month} $hhmm';
  }

  Future<void> _setTaskDueTime(
    Mission mission,
    AgentTask task,
    DateTime? dueAt,
  ) async {
    if (dueAt == null) {
      setState(() {
        task.dueAtIso = null;
        task.reminderTitle = null;
        task.reminderBody = null;
      });
      await _persist();
      await PlatformBridge.cancelTaskNotification(task.id);
      _toast('Reminder cleared.');
      return;
    }

    setState(() {
      task.dueAtIso = dueAt.toIso8601String();
    });
    await _persist();

    if (task.status == 'verified') {
      await PlatformBridge.cancelTaskNotification(task.id);
      _toast('Due time saved (task already done).');
      return;
    }

    final initialCopy = await AgentXEngine.generateCustomReminderCopy(
      userName: _userName,
      missionTitle: mission.title,
      taskTitle: task.title,
      taskDescription: task.description,
      dueAt: dueAt,
      geminiApiKey: '',
    );

    setState(() {
      task.reminderTitle = initialCopy.title;
      task.reminderBody = initialCopy.body;
    });
    await _persist();

    final result = await PlatformBridge.scheduleTaskNotification(
      taskId: task.id,
      taskTitle: task.title,
      missionTitle: mission.title,
      dueAt: dueAt,
      notifTitle: initialCopy.title,
      notifBody: initialCopy.body,
    );
    if (!mounted) return;
    if (result == 'disabled') {
      _toast('Notifications are off — enable them in Settings → Notifications.');
      await PlatformBridge.openNotificationSettings();
    } else if (result == 'inexact') {
      _toast(
        'Reminder set (${_formatDueLabel(dueAt.toIso8601String())}). Allow Exact Alarms in Settings for exact timing.',
      );
    } else if (result == 'past') {
      _toast('Pick a time slightly further in the future.');
    } else if (result == 'failed') {
      _toast('Could not schedule alarm on this device.');
    } else {
      _toast('Exact reminder set for ${_formatDueLabel(dueAt.toIso8601String())}.');
    }

    // Refine the scheduled notification text asynchronously with the API key
    if (_geminiKey.isNotEmpty && (result == 'exact' || result == 'inexact')) {
      final scheduledIso = dueAt.toIso8601String();
      AgentXEngine.generateCustomReminderCopy(
        userName: _userName,
        missionTitle: mission.title,
        taskTitle: task.title,
        taskDescription: task.description,
        dueAt: dueAt,
        geminiApiKey: _geminiKey,
      ).then((aiCopy) async {
        if (task.status == 'verified' || task.dueAtIso != scheduledIso) return;
        if (aiCopy.title == initialCopy.title && aiCopy.body == initialCopy.body) {
          return;
        }
        task.reminderTitle = aiCopy.title;
        task.reminderBody = aiCopy.body;
        await _persist(skipAutoBackup: true);
        if (dueAt.isAfter(DateTime.now().add(const Duration(seconds: 2)))) {
          await PlatformBridge.scheduleTaskNotification(
            taskId: task.id,
            taskTitle: task.title,
            missionTitle: mission.title,
            dueAt: dueAt,
            notifTitle: aiCopy.title,
            notifBody: aiCopy.body,
          );
        }
      });
    }
  }

  Future<void> _openSetReminderSheet(Mission mission, AgentTask task) async {
    final now = DateTime.now();
    final tomorrow9 = DateTime(now.year, now.month, now.day + 1, 9, 0);
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: AgentXColors.border,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Set Reminder Notification',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              'If "${task.title}" isn\'t finished by this time, AgentX will send a tailored reminder to your phone.',
              style: TextStyle(
                fontSize: 12.5,
                color: AgentXColors.textSecondary,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ('In 1 min', now.add(const Duration(minutes: 1))),
                ('In 5 min', now.add(const Duration(minutes: 5))),
                ('In 30 min', now.add(const Duration(minutes: 30))),
                ('In 1 hr', now.add(const Duration(hours: 1))),
                ('In 3 hrs', now.add(const Duration(hours: 3))),
                ('Tomorrow 9 AM', tomorrow9),
              ].map((opt) {
                return ActionChip(
                  backgroundColor: AgentXColors.elevated,
                  side: BorderSide(color: AgentXColors.border),
                  label: Text(
                    opt.$1,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AgentXColors.textPrimary,
                    ),
                  ),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _setTaskDueTime(mission, task, opt.$2);
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.schedule_rounded, color: AgentXColors.cyan),
              title: const Text(
                'Pick custom date & time',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              onTap: () async {
                Navigator.pop(ctx);
                final pickedDate = await showDatePicker(
                  context: context,
                  initialDate: now,
                  firstDate: now,
                  lastDate: now.add(const Duration(days: 365)),
                );
                if (pickedDate == null || !mounted) return;
                final pickedTime = await showTimePicker(
                  context: context,
                  initialTime: TimeOfDay.fromDateTime(
                    now.add(const Duration(hours: 1)),
                  ),
                );
                if (pickedTime == null) return;
                final due = DateTime(
                  pickedDate.year,
                  pickedDate.month,
                  pickedDate.day,
                  pickedTime.hour,
                  pickedTime.minute,
                );
                if (due.isBefore(DateTime.now())) {
                  _toast('Pick a time in the future.');
                  return;
                }
                await _setTaskDueTime(mission, task, due);
              },
            ),
            if (task.dueAtIso != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  Icons.notifications_off_outlined,
                  color: AgentXColors.error,
                ),
                title: Text(
                  'Clear reminder',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AgentXColors.error,
                  ),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _setTaskDueTime(mission, task, null);
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _toggleCheckbox(
    Mission mission,
    AgentTask task,
    bool completed,
  ) async {
    AgentXEngine.toggleTaskCompleted(mission, task, completed);
    setState(() {});
    await _persist();
    if (task.status == 'verified') {
      await PlatformBridge.cancelTaskNotification(task.id);
    } else if (!completed && task.dueAtIso != null) {
      final due = DateTime.tryParse(task.dueAtIso!);
      if (due != null && due.isAfter(DateTime.now())) {
        await PlatformBridge.scheduleTaskNotification(
          taskId: task.id,
          taskTitle: task.title,
          missionTitle: mission.title,
          dueAt: due,
          notifTitle: task.reminderTitle,
          notifBody: task.reminderBody,
        );
      }
    }
    if (task.status == 'failed') {
      _toast('Check failed — tap Fix & Retry.');
    } else if (completed) {
      _toast('Completed & verified: ${task.title}');
    } else {
      _toast('Moved back to Pending.');
    }
  }

  Future<void> _executeOne(
    Mission mission,
    AgentTask task, {
    bool fail = false,
    bool openSheet = true,
  }) async {
    AgentXEngine.executeTask(mission, task, forceFailure: fail);
    setState(() {});
    await _persist();
    if (task.status == 'verified') {
      await PlatformBridge.cancelTaskNotification(task.id);
    }
    if (fail) {
      _toast('Simulated failure — blocked from Completed.');
    } else if (openSheet && mounted) {
      await _openStepDetailSheet(mission, task);
    }
  }

  Future<void> _recoverOne(Mission mission, AgentTask task) async {
    AgentXEngine.recoverTask(mission, task);
    setState(() {});
    await _persist();
    if (task.status == 'verified') {
      await PlatformBridge.cancelTaskNotification(task.id);
    }
    _toast('Recovered and marked Completed.');
  }

  Future<void> _runAllPending(Mission mission) async {
    final ok = AgentXEngine.runAllPending(mission);
    setState(() {});
    await _persist();
    for (final t in mission.tasks) {
      if (t.status == 'verified') {
        await PlatformBridge.cancelTaskNotification(t.id);
      }
    }
    _toast(ok
        ? 'All pending tasks completed & verified!'
        : 'Paused — verification caught a failed task.');
  }

  Future<void> _adaptMission(Mission mission) async {
    AgentXEngine.adaptMission(mission);
    setState(() {
      _executeSection = 0;
    });
    await _persist();
    _toast('Revised remaining tasks into Catch-Up.');
  }

  Future<void> _deleteMission(Mission mission) async {
    final removedTaskIds = mission.tasks.map((t) => t.id).toSet();
    for (final id in removedTaskIds) {
      await PlatformBridge.cancelTaskNotification(id);
    }
    setState(() {
      _hasSeededDemo = true;
      _missions.removeWhere((m) => m.id == mission.id);
      _checklistState.removeWhere(
        (k, _) => removedTaskIds.any((id) => k.startsWith('$id-')),
      );
      _quizAnswers.removeWhere(
        (k, _) => removedTaskIds.any((id) => k.startsWith('$id-')),
      );
      _selectedMissionId = _missions.isNotEmpty ? _missions.first.id : null;
    });
    await _persist();
    _toast('Mission deleted.');
  }

  Future<void> _confirmDeleteTask(Mission mission, AgentTask task) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'Delete task?',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        content: Text(
          'Remove "${task.title}" from this mission?',
          style: TextStyle(
            fontSize: 13.5,
            color: AgentXColors.textSecondary,
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AgentXColors.error,
              foregroundColor: AgentXColors.onAccent,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Delete',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _deleteTaskImmediately(mission, task);
  }

  Future<void> _deleteTaskImmediately(Mission mission, AgentTask task) async {
    final removedIdx = AgentXEngine.deleteTask(mission, task);
    if (removedIdx == -1) return;
    await PlatformBridge.cancelTaskNotification(task.id);
    setState(() {});
    await _persist();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 4),
          content: Text('Deleted "${task.title}".'),
          action: SnackBarAction(
            label: 'Undo',
            textColor: AgentXColors.cyan,
            onPressed: () async {
              AgentXEngine.restoreTask(mission, task, removedIdx);
              if (task.status != 'verified' && task.dueAtIso != null) {
                final due = DateTime.tryParse(task.dueAtIso!);
                if (due != null && due.isAfter(DateTime.now())) {
                  await PlatformBridge.scheduleTaskNotification(
                    taskId: task.id,
                    taskTitle: task.title,
                    missionTitle: mission.title,
                    dueAt: due,
                    notifTitle: task.reminderTitle,
                    notifBody: task.reminderBody,
                  );
                }
              }
              setState(() {});
              await _persist();
            },
          ),
        ),
      );
  }

  Future<void> _resetDemo() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: AgentXColors.warn, size: 22),
            const SizedBox(width: 8),
            const Text(
              'Clear all missions?',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ],
        ),
        content: Text(
          'Are you sure you want to clear everything? This removes all missions, checklists, quiz answers, and scheduled task reminders. Your name and theme stay saved.',
          style: TextStyle(
            fontSize: 13.5,
            color: AgentXColors.textSecondary,
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AgentXColors.error,
              foregroundColor: AgentXColors.onAccent,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Clear All',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    for (final m in _missions) {
      for (final t in m.tasks) {
        await PlatformBridge.cancelTaskNotification(t.id);
      }
    }
    setState(() {
      _hasSeededDemo = true;
      _missions.clear();
      _selectedMissionId = null;
      _checklistState.clear();
      _quizAnswers.clear();
      _executeSection = 0;
    });
    _goToTab(0);
    await _persist();
    _toast('All missions cleared.');
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: AgentXLoadingOverlay(
          label: 'Preparing AgentX...',
          showBackdrop: false,
        ),
      );
    }

    if (_detectedBackupRaw != null &&
        !_skipBackupPrompt &&
        _userName.isEmpty &&
        _missions.isEmpty) {
      String foundName = '';
      int foundCount = 0;
      String foundWhen = '';
      try {
        final decoded = jsonDecode(_detectedBackupRaw!) as Map<String, dynamic>;
        foundName = (decoded['userName'] as String? ?? '').trim();
        final list = decoded['missions'];
        if (list is List) foundCount = list.length;
        final exportedAt = decoded['exportedAt'] as String?;
        if (exportedAt != null && exportedAt.isNotEmpty) {
          final dt = DateTime.tryParse(exportedAt)?.toLocal();
          if (dt != null) {
            String p(int v) => v.toString().padLeft(2, '0');
            foundWhen =
                '${dt.year}-${p(dt.month)}-${p(dt.day)} · ${p(dt.hour)}:${p(dt.minute)}';
          }
        }
      } catch (_) {}

      return Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
              child: FadeSlideIn(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const AgentXLogo(size: 62),
                    const SizedBox(height: 24),
                    Text(
                      'Backup Found',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.6,
                        color: AgentXColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'We found a previous AgentX backup on this device. Restore it to bring back your name, theme, missions, checklists, reminders, and settings.',
                      style: TextStyle(
                        fontSize: 14,
                        color: AgentXColors.textSecondary,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 22),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AgentXColors.card,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: AgentXColors.cyan.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.restore_rounded,
                                color: AgentXColors.cyan,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  foundName.isNotEmpty
                                      ? foundName
                                      : 'AgentX Backup',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: AgentXColors.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            '$foundCount mission${foundCount == 1 ? "" : "s"} saved${foundWhen.isNotEmpty ? " · $foundWhen" : ""}',
                            style: TextStyle(
                              fontSize: 13,
                              color: AgentXColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Downloads/AgentX/agentx_backup.json',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AgentXColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AgentXColors.cyan,
                          foregroundColor: AgentXColors.onAccent,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: () async {
                          final raw = _detectedBackupRaw;
                          if (raw != null) {
                            await _applyBackupJson(raw, showToast: true);
                          }
                        },
                        icon: const Icon(Icons.restore_rounded, size: 19),
                        label: const Text(
                          'Restore My Data',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AgentXColors.textSecondary,
                          side: BorderSide(color: AgentXColors.border),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: () =>
                            setState(() => _skipBackupPrompt = true),
                        child: const Text(
                          'Start Fresh',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    if (_userName.isEmpty) {
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
              child: FadeSlideIn(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const AgentXLogo(size: 62),
                    const SizedBox(height: 24),
                    Text(
                      'Welcome to AgentX',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.6,
                        color: AgentXColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Turn any goal into an actionable checklist and track every step cleanly.',
                      style: TextStyle(
                        fontSize: 14,
                        color: AgentXColors.textSecondary,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 28),
                    TextField(
                      controller: _nameCtrl,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.done,
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (val) => _saveUserName(val),
                      decoration: const InputDecoration(
                        labelText: 'What should we call you?',
                        hintText: 'Enter your name',
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      'Your focus (optional)',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AgentXColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _roleOptions.map((opt) {
                        final selected = opt.id == _userRole;
                        return ChoiceChip(
                          label: Text(
                            opt.id,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                              color: selected
                                  ? AgentXColors.onAccent
                                  : AgentXColors.textSecondary,
                            ),
                          ),
                          selected: selected,
                          selectedColor: AgentXColors.cyan,
                          backgroundColor: AgentXColors.card,
                          showCheckmark: false,
                          side: BorderSide(
                            color: selected
                                ? AgentXColors.cyan
                                : AgentXColors.border,
                          ),
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          onSelected: (_) =>
                              setState(() => _userRole = opt.id),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 22),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AgentXColors.cyan,
                          foregroundColor: AgentXColors.onAccent,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: _nameCtrl.text.trim().isEmpty
                            ? null
                            : () => _saveUserName(_nameCtrl.text),
                        icon: const Icon(Icons.arrow_forward_rounded, size: 19),
                        label: const Text(
                          'Get Started',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AgentXColors.cyan,
                          side: BorderSide(
                            color: AgentXColors.cyan.withValues(alpha: 0.45),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: _restoreFromBackup,
                        icon: const Icon(Icons.restore_rounded, size: 18),
                        label: const Text(
                          'Already used AgentX? Restore Backup',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            ValueListenableBuilder<bool>(
              valueListenable: _lockPageSwipe,
              builder: (_, locked, child) => PageView(
                controller: _pageCtrl,
                physics: locked
                    ? const NeverScrollableScrollPhysics()
                    : const BouncingScrollPhysics(),
                onPageChanged: (i) => setState(() => _tab = i),
                children: [
                  _buildMissionsTab(),
                  _buildExecuteTab(),
                  _buildLogsTab(),
                  _buildSystemTab(),
                ],
              ),
            ),
            if (_busy)
              const AgentXLoadingOverlay(),
            if (_voiceRecording || _voiceThinking)
              Positioned(
                left: 16,
                right: 16,
                bottom: 84,
                child: Center(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: AgentXColors.card,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: AgentXColors.cyan.withValues(alpha: 0.65),
                        width: 1.3,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: AgentXColors.isDark ? 0.45 : 0.14,
                          ),
                          blurRadius: 18,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        AgentXPulseDots(
                          size: 6,
                          color: AgentXColors.cyan,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _voiceThinking
                                    ? 'Understanding your voice...'
                                    : 'Listening... ${_voiceElapsedSec ~/ 60}:${(_voiceElapsedSec % 60).toString().padLeft(2, '0')}',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: AgentXColors.textPrimary,
                                ),
                              ),
                              Text(
                                _voiceThinking
                                    ? 'AgentX Assistant is running your request'
                                    : (_finishingSoon
                                        ? 'Finishing soon — keep speaking to continue'
                                        : (_heardSpeech
                                            ? 'Hearing you — sends after a short pause'
                                            : 'Speak naturally — sends automatically when done')),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: AgentXColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (_voiceRecording)
                          IconButton(
                            tooltip: 'Cancel recording',
                            visualDensity: VisualDensity.compact,
                            onPressed: _cancelVoiceRecording,
                            icon: Icon(
                              Icons.close_rounded,
                              size: 20,
                              color: AgentXColors.textSecondary,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      floatingActionButtonLocation: _tab == 0
          ? FloatingActionButtonLocation.centerFloat
          : FloatingActionButtonLocation.endFloat,
      floatingActionButton: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AgentXVoiceOrb(
            isActive: _voiceActive,
            audioLevel: _voiceLevel,
            tooltip: 'Voice command',
            onPressed: _busy ? null : _runVoiceAutomation,
          ),
          if (_tab == 0) ...[
            const SizedBox(width: 10),
            FloatingActionButton.extended(
              heroTag: 'new_goal_fab',
              backgroundColor: AgentXColors.cyan,
              foregroundColor: AgentXColors.onAccent,
              elevation: 0,
              onPressed: _openNewMissionSheet,
              icon: const Icon(Icons.add_rounded),
              label: const Text(
                'New Goal',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: AgentXColors.borderSoft)),
        ),
        child: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: _goToTab,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.grid_view_rounded),
              label: 'Missions',
            ),
            NavigationDestination(
              icon: Icon(Icons.checklist_rounded),
              label: 'Execute',
            ),
            NavigationDestination(
              icon: Icon(Icons.history_rounded),
              label: 'Activity',
            ),
            NavigationDestination(
              icon: Icon(Icons.tune_rounded),
              label: 'Settings',
            ),
          ],
        ),
      ),
    );
  }

  // TAB 0: MISSIONS HOME
  Widget _buildMissionsTab() {
    final totalTasks = _missions.fold<int>(0, (s, m) => s + m.totalTasks);
    final totalDone = _missions.fold<int>(0, (s, m) => s + m.verifiedTasks);
    final overallPct =
        totalTasks == 0 ? 0 : ((totalDone / totalTasks) * 100).round();

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 96),
      children: [
        Row(
          children: [
            Tooltip(
              message: 'About AgentX',
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () {
                  Navigator.of(context).push(
                    PageRouteBuilder<void>(
                      transitionDuration: const Duration(milliseconds: 220),
                      reverseTransitionDuration: const Duration(milliseconds: 180),
                      pageBuilder: (_, _, _) => AboutAgentXPage(
                        onOpenHelp: _openHelpAssistantSheet,
                      ),
                      transitionsBuilder: (_, anim, _, child) =>
                          FadeTransition(opacity: anim, child: child),
                    ),
                  );
                },
                child: const AgentXLogo(size: 40),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Hey $_userName',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                  Text(
                    'These are your missions',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AgentXColors.textSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            InkWell(
              borderRadius: BorderRadius.circular(99),
              onTap: _openGeminiKeyDialog,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                decoration: BoxDecoration(
                  color: AgentXColors.card,
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(
                    color: _geminiKey.isNotEmpty
                        ? AgentXColors.verified.withValues(alpha: 0.45)
                        : AgentXColors.border,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(
                      radius: 3.5,
                      backgroundColor: _geminiKey.isNotEmpty
                          ? AgentXColors.verified
                          : AgentXColors.warn,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _geminiKey.isNotEmpty ? 'AI Ready' : 'AI Setup',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AgentXColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            InkWell(
              borderRadius: BorderRadius.circular(99),
              onTap: _openHelpAssistantSheet,
              child: Tooltip(
                message: 'App help assistant',
                child: Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: AgentXColors.card,
                    shape: BoxShape.circle,
                    border: Border.all(color: AgentXColors.border),
                  ),
                  child: Icon(
                    Icons.help_outline_rounded,
                    size: 17,
                    color: AgentXColors.cyan,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                ProgressRing(percent: overallPct, size: 74),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$totalDone of $totalTasks tasks done',
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${totalTasks - totalDone} pending across ${_missions.length} mission${_missions.length == 1 ? "" : "s"}.',
                        style: TextStyle(
                          fontSize: 13,
                          color: AgentXColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        Text(
          'YOUR MISSIONS',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.0,
            color: AgentXColors.textMuted,
          ),
        ),
        const SizedBox(height: 10),
        if (_missions.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  const Text(
                    'No missions yet',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Tap "New Goal" below to generate a checklist plan.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: AgentXColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          ..._missions.map(
            (m) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () {
                  setState(() => _selectedMissionId = m.id);
                  _goToTab(1);
                },
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    m.title,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    m.goal,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: AgentXColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            StatusBadge(status: m.computedStatus),
                          ],
                        ),
                        const SizedBox(height: 14),
                        AnimatedProgressBar(
                          value: m.progressPercent / 100,
                          height: 5.5,
                          color: m.failedTasks > 0
                              ? AgentXColors.error
                              : m.progressPercent == 100
                                  ? AgentXColors.verified
                                  : AgentXColors.cyan,
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Text(
                              '${m.verifiedTasks} done · ${m.pendingTasks} pending',
                              style: TextStyle(
                                fontSize: 12,
                                color: AgentXColors.textSecondary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const Spacer(),
                            Icon(
                              Icons.arrow_forward_ios_rounded,
                              size: 13,
                              color: AgentXColors.textMuted,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  // TAB 1: DIVIDED EXECUTE WORKSPACE (Checklist | Plan & Tools | Report)
  Widget _buildExecuteTab() {
    final mission = _activeMission;
    if (mission == null) {
      return Center(
        child: FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: AgentXColors.cyan,
            foregroundColor: AgentXColors.onAccent,
          ),
          onPressed: _openNewMissionSheet,
          icon: const Icon(Icons.add_rounded),
          label: const Text(
            'Create First Mission',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
      );
    }

    return Column(
      children: [
        // Pinned top header + segmented division switcher
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 10, 0),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      mission.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${mission.verifiedTasks} completed · ${mission.pendingTasks} pending${mission.failedTasks > 0 ? " · ${mission.failedTasks} retry" : ""}',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AgentXColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Export PDF Report',
                onPressed: () async {
                  final name = await PlatformBridge.sharePdfReport(
                    mission: mission,
                    typeLabel: toolShortLabel,
                  );
                  if (name == null) {
                    _toast('Could not generate PDF report.');
                  }
                },
                icon: Icon(
                  Icons.picture_as_pdf_rounded,
                  size: 20,
                  color: AgentXColors.textSecondary,
                ),
              ),
              IconButton(
                tooltip: 'Delete Mission',
                onPressed: () => _deleteMission(mission),
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 21,
                  color: AgentXColors.textMuted,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
          child: AnimatedProgressBar(
            value: mission.progressPercent / 100,
            height: 5.5,
            color: mission.failedTasks > 0
                ? AgentXColors.error
                : mission.progressPercent == 100
                    ? AgentXColors.verified
                    : AgentXColors.cyan,
          ),
        ),
        // Segmented Divisions
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 12),
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AgentXColors.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AgentXColors.borderSoft),
            ),
            child: Row(
              children: [
                _buildSegmentPill('Checklist', 0),
                _buildSegmentPill('Plan & Tools', 1),
                _buildSegmentPill('Report', 2),
              ],
            ),
          ),
        ),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.02),
                  end: Offset.zero,
                ).animate(anim),
                child: child,
              ),
            ),
            child: _executeSection == 0
                ? _buildChecklistSection(mission)
                : _executeSection == 1
                    ? _buildPlanToolsSection(mission)
                    : _buildReportSection(mission),
          ),
        ),
      ],
    );
  }

  Widget _buildSegmentPill(String label, int index) {
    final active = _executeSection == index;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => setState(() => _executeSection = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: active ? AgentXColors.elevated : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: active ? AgentXColors.border : Colors.transparent,
            ),
          ),
          alignment: Alignment.center,
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 180),
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: active ? FontWeight.w800 : FontWeight.w600,
              color: active ? AgentXColors.textPrimary : AgentXColors.textMuted,
            ),
            child: Text(label),
          ),
        ),
      ),
    );
  }

  // EXECUTE DIVISION 1: INTERACTIVE CHECKLIST (Pending vs Completed)
  Widget _buildChecklistSection(Mission mission) {
    final failed = mission.tasks.where((t) => t.status == 'failed').toList();
    final pending = mission.tasks
        .where((t) => t.status == 'pending' || t.status == 'adapted')
        .toList();
    final completed =
        mission.tasks.where((t) => t.status == 'verified').toList();

    return ListView(
      key: const ValueKey('exec-checklist'),
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 32),
      children: [
        // Quick action row
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AgentXColors.cyan,
                  foregroundColor: AgentXColors.onAccent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () => _openAddCustomTaskDialog(mission),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text(
                  'Add Task',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AgentXColors.textPrimary,
                  side: BorderSide(color: AgentXColors.border),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed:
                    pending.isEmpty ? null : () => _runAllPending(mission),
                icon: const Icon(Icons.done_all_rounded, size: 17),
                label: const Text(
                  'Run Pending',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
              ),
            ),
          ],
        ),

        if (failed.isNotEmpty) ...[
          const SizedBox(height: 18),
          _sectionHeader('NEEDS RETRY (${failed.length})', AgentXColors.error),
          const SizedBox(height: 8),
          ...failed.map((t) => _buildCheckRow(mission, t)),
        ],

        const SizedBox(height: 18),
        _sectionHeader('PENDING (${pending.length})', AgentXColors.cyan),
        const SizedBox(height: 8),
        if (pending.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AgentXColors.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AgentXColors.borderSoft),
            ),
            child: Text(
              'All tasks are ticked off! Great work.',
              style: TextStyle(
                fontSize: 13,
                color: AgentXColors.verified,
                fontWeight: FontWeight.w600,
              ),
            ),
          )
        else
          ...pending.map((t) => _buildCheckRow(mission, t)),

        const SizedBox(height: 22),
        _sectionHeader(
          'COMPLETED (${completed.length})',
          AgentXColors.verified,
        ),
        const SizedBox(height: 8),
        if (completed.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AgentXColors.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AgentXColors.borderSoft),
            ),
            child: Text(
              'Tick any checkbox above when a task is done.',
              style: TextStyle(
                fontSize: 13,
                color: AgentXColors.textMuted,
              ),
            ),
          )
        else
          ...completed.map((t) => _buildCheckRow(mission, t)),
      ],
    );
  }

  Widget _sectionHeader(String title, Color color) {
    return Row(
      children: [
        CircleAvatar(radius: 3.5, backgroundColor: color),
        const SizedBox(width: 8),
        Text(
          title,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.9,
            color: color,
          ),
        ),
      ],
    );
  }

  Widget _buildCheckRow(Mission mission, AgentTask task) {
    final isDone = task.status == 'verified';
    final isFailed = task.status == 'failed';

    return Listener(
      onPointerDown: (_) {
        _taskPointers++;
        if (!_lockPageSwipe.value) _lockPageSwipe.value = true;
      },
      onPointerUp: (_) {
        if (_taskPointers > 0) _taskPointers--;
        if (_taskPointers == 0 && _lockPageSwipe.value) {
          _lockPageSwipe.value = false;
        }
      },
      onPointerCancel: (_) {
        if (_taskPointers > 0) _taskPointers--;
        if (_taskPointers == 0 && _lockPageSwipe.value) {
          _lockPageSwipe.value = false;
        }
      },
      child: Dismissible(
      key: ValueKey('dismiss-${task.id}'),
      direction: DismissDirection.horizontal,
      dismissThresholds: const {
        DismissDirection.startToEnd: 0.28,
        DismissDirection.endToStart: 0.28,
      },
      background: Container(
        margin: const EdgeInsets.only(bottom: 9),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        alignment: Alignment.centerLeft,
        decoration: BoxDecoration(
          color: (isDone ? AgentXColors.warn : AgentXColors.verified)
              .withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(15),
          border: Border.all(
            color: (isDone ? AgentXColors.warn : AgentXColors.verified)
                .withValues(alpha: 0.45),
          ),
        ),
        child: Row(
          children: [
            Icon(
              isDone ? Icons.replay_rounded : Icons.check_circle_rounded,
              color: isDone ? AgentXColors.warn : AgentXColors.verified,
              size: 22,
            ),
            const SizedBox(width: 8),
            Text(
              isDone ? 'Mark Pending' : 'Complete',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: isDone ? AgentXColors.warn : AgentXColors.verified,
              ),
            ),
          ],
        ),
      ),
      secondaryBackground: Container(
        margin: const EdgeInsets.only(bottom: 9),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        alignment: Alignment.centerRight,
        decoration: BoxDecoration(
          color: AgentXColors.error.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(15),
          border: Border.all(
            color: AgentXColors.error.withValues(alpha: 0.45),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(
              'Delete',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: AgentXColors.error,
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              Icons.delete_outline_rounded,
              color: AgentXColors.error,
              size: 22,
            ),
          ],
        ),
      ),
      confirmDismiss: (dir) async {
        if (dir == DismissDirection.startToEnd) {
          await _toggleCheckbox(mission, task, !isDone);
        } else if (dir == DismissDirection.endToStart) {
          await _deleteTaskImmediately(mission, task);
        }
        return false;
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 9),
        decoration: BoxDecoration(
          color: AgentXColors.card,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(
            color: isFailed
                ? AgentXColors.error.withValues(alpha: 0.55)
                : isDone
                    ? AgentXColors.verified.withValues(alpha: 0.25)
                    : AgentXColors.borderSoft,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
          // Big tappable tick box
          InkWell(
            borderRadius: BorderRadius.circular(15),
            onTap: isFailed
                ? () => _recoverOne(mission, task)
                : () => _toggleCheckbox(mission, task, !isDone),
            onLongPress: () => _confirmDeleteTask(mission, task),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 16, 10, 16),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 240),
                switchInCurve: Curves.easeOutBack,
                switchOutCurve: Curves.easeIn,
                transitionBuilder: (child, anim) => ScaleTransition(
                  scale: anim,
                  child: FadeTransition(opacity: anim, child: child),
                ),
                child: Icon(
                  isDone
                      ? Icons.check_box_rounded
                      : isFailed
                          ? Icons.error_outline_rounded
                          : Icons.check_box_outline_blank_rounded,
                  key: ValueKey('${task.id}-${task.status}'),
                  size: 26,
                  color: isDone
                      ? AgentXColors.verified
                      : isFailed
                          ? AgentXColors.error
                          : AgentXColors.textMuted,
                ),
              ),
            ),
          ),
          // Task body (tap opens details, long-press deletes)
          Expanded(
            child: InkWell(
              onTap: () => _openStepDetailSheet(mission, task),
              onLongPress: () => _confirmDeleteTask(mission, task),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, 13, 4, 13),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.title,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        decoration: isDone ? TextDecoration.lineThrough : null,
                        decorationColor: AgentXColors.textMuted,
                        color: isDone
                            ? AgentXColors.textSecondary
                            : AgentXColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Wrap(
                      spacing: 8,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '${task.dayLabel} · ${toolShortLabel(task.toolName)}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AgentXColors.textMuted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (task.isOverdue)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: AgentXColors.error.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              'Overdue',
                              style: TextStyle(
                                fontSize: 10.5,
                                color: AgentXColors.error,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          )
                        else if (!isDone && task.dueAtIso != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: AgentXColors.cyan.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              _formatDueLabel(task.dueAtIso!),
                              style: TextStyle(
                                fontSize: 10.5,
                                color: AgentXColors.cyan,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        if (isFailed)
                          Text(
                            'Tap to retry',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AgentXColors.error,
                              fontWeight: FontWeight.w700,
                            ),
                          )
                        else if (task.artifact != null)
                          Text(
                            'View result',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AgentXColors.cyan,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: task.dueAtIso != null ? 'Edit reminder' : 'Set reminder',
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
            padding: EdgeInsets.zero,
            icon: Icon(
              task.dueAtIso != null && !isDone
                  ? Icons.notifications_active_rounded
                  : Icons.notifications_none_rounded,
              size: 18,
              color: task.isOverdue
                  ? AgentXColors.error
                  : (task.dueAtIso != null && !isDone
                      ? AgentXColors.cyan
                      : AgentXColors.textMuted),
            ),
            onPressed: () => _openSetReminderSheet(mission, task),
          ),
          PopupMenuButton<String>(
            icon: Icon(
              Icons.more_vert_rounded,
              size: 18,
              color: AgentXColors.textMuted,
            ),
            color: AgentXColors.elevated,
            onSelected: (action) {
              if (action == 'open') _openStepDetailSheet(mission, task);
              if (action == 'reminder') _openSetReminderSheet(mission, task);
              if (action == 'calendar') {
                final rawOffset = task.artifact?.content['offsetHours'] ??
                    task.toolParams['offsetHours'] ??
                    task.toolParams['offset_hours'];
                final rawDur = task.artifact?.content['durationMinutes'] ??
                    task.toolParams['durationMinutes'] ??
                    task.toolParams['duration_minutes'];
                final offsetHours = rawOffset is num ? rawOffset.round() : 12;
                final durationMinutes = rawDur is num ? rawDur.round() : 45;
                PlatformBridge.addToCalendar(
                  title: 'AgentX: ${task.title}',
                  description:
                      '${mission.title} (${task.dayLabel}) — ${task.description}',
                  offsetHours: offsetHours,
                  durationMinutes: durationMinutes,
                );
                _toast('Opening calendar...');
              }
              if (action == 'fail') {
                _executeOne(mission, task, fail: true, openSheet: false);
              }
              if (action == 'toggle') {
                _toggleCheckbox(mission, task, !isDone);
              }
              if (action == 'delete') {
                _confirmDeleteTask(mission, task);
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'open', child: Text('Open details')),
              PopupMenuItem(
                value: 'toggle',
                child: Text(isDone ? 'Mark pending' : 'Mark completed'),
              ),
              PopupMenuItem(
                value: 'reminder',
                child: Row(
                  children: [
                    Icon(
                      Icons.notifications_active_outlined,
                      size: 18,
                      color: AgentXColors.cyan,
                    ),
                    const SizedBox(width: 8),
                    Text(task.dueAtIso != null ? 'Edit reminder' : 'Set reminder'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'calendar',
                child: Row(
                  children: [
                    Icon(
                      Icons.event_available_rounded,
                      size: 18,
                      color: AgentXColors.cyan,
                    ),
                    const SizedBox(width: 8),
                    const Text('Add to calendar'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'fail',
                child: Text(
                  'Simulate failure',
                  style: TextStyle(color: AgentXColors.warn),
                ),
              ),
              const PopupMenuDivider(),
              PopupMenuItem(
                value: 'delete',
                child: Row(
                  children: [
                    Icon(Icons.delete_outline_rounded,
                        size: 18, color: AgentXColors.error),
                    SizedBox(width: 8),
                    Text(
                      'Delete task',
                      style: TextStyle(color: AgentXColors.error),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      ),
    ),
    );
  }

  // EXECUTE DIVISION 2: PLAN & TOOLS (All PPT Features!)
  Widget _buildPlanToolsSection(Mission mission) {
    final stages = [
      ('01', 'Understand', 'Goal parsed: "${mission.goal}"', true),
      (
        '02',
        'Plan',
        'Created ${mission.totalTasks} tasks for your goal.',
        true,
      ),
      (
        '03',
        'Execute',
        '${mission.verifiedTasks} tool action(s) executed on device.',
        mission.verifiedTasks > 0,
      ),
      (
        '04',
        'Verify',
        mission.failedTasks > 0
            ? '${mission.failedTasks} task blocked by verification check.'
            : 'All completed tasks passed post-condition checks.',
        mission.verifiedTasks > 0 && mission.failedTasks == 0,
      ),
      (
        '05',
        'Adapt',
        mission.adaptationCount > 0
            ? 'Plan adapted ${mission.adaptationCount} time(s).'
            : 'Ready to retry failures or revise schedule.',
        mission.adaptationCount > 0,
      ),
      (
        '06',
        'Report',
        '${mission.progressPercent}% complete · ready to export.',
        mission.progressPercent == 100,
      ),
    ];

    // Group tasks by dayLabel
    final grouped = <String, List<AgentTask>>{};
    for (final t in mission.tasks) {
      grouped.putIfAbsent(t.dayLabel, () => []).add(t);
    }

    return ListView(
      key: const ValueKey('exec-plan'),
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 32),
      children: [
        _sectionHeader('AGENTX EXECUTION LOOP', AgentXColors.cyan),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: List.generate(stages.length, (i) {
                final s = stages[i];
                final done = s.$4;
                final isWarn = s.$2 == 'Verify' && mission.failedTasks > 0;
                final dotColor = isWarn
                    ? AgentXColors.error
                    : done
                        ? AgentXColors.verified
                        : AgentXColors.textMuted;
                return Padding(
                  padding: EdgeInsets.only(bottom: i == stages.length - 1 ? 0 : 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: dotColor.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          s.$1,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: dotColor,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.$2,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              s.$3,
                              style: TextStyle(
                                fontSize: 12,
                                color: AgentXColors.textSecondary,
                                height: 1.3,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ),
          ),
        ),
        const SizedBox(height: 20),
        _sectionHeader('ADAPT & RECOVERY', AgentXColors.warn),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Fell behind or testing recovery?',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  'Revise pending tasks into a focused Catch-Up plan, or simulate a tool failure to demo verification.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AgentXColors.textSecondary,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AgentXColors.warn,
                          side: BorderSide(
                            color: AgentXColors.warn.withValues(alpha: 0.5),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () => _adaptMission(mission),
                        icon: const Icon(Icons.replay_rounded, size: 16),
                        label: const Text(
                          'Revise Plan',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AgentXColors.error,
                          side: BorderSide(
                            color: AgentXColors.error.withValues(alpha: 0.45),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: mission.tasks.isEmpty
                            ? null
                            : () {
                                final target = mission.tasks.firstWhere(
                                  (t) => t.status != 'failed',
                                  orElse: () => mission.tasks.first,
                                );
                                _executeOne(
                                  mission,
                                  target,
                                  fail: true,
                                  openSheet: false,
                                );
                                setState(() => _executeSection = 0);
                              },
                        icon: const Icon(Icons.bug_report_outlined, size: 16),
                        label: const Text(
                          'Demo Failure',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        _sectionHeader('SCHEDULE BY DAY', AgentXColors.cyan),
        const SizedBox(height: 10),
        ...grouped.entries.map(
          (entry) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.key,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AgentXColors.cyan,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...entry.value.map(
                      (t) => Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          children: [
                            Icon(
                              t.status == 'verified'
                                  ? Icons.check_circle_rounded
                                  : t.status == 'failed'
                                      ? Icons.error_outline_rounded
                                      : Icons.radio_button_unchecked_rounded,
                              size: 16,
                              color: t.status == 'verified'
                                  ? AgentXColors.verified
                                  : t.status == 'failed'
                                      ? AgentXColors.error
                                      : AgentXColors.textMuted,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                t.title,
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                            Text(
                              toolShortLabel(t.toolName),
                              style: TextStyle(
                                fontSize: 11,
                                color: AgentXColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // EXECUTE DIVISION 3: REPORT (Slide 7 Step 6)
  Widget _buildReportSection(Mission mission) {
    final attempted =
        mission.tasks.where((t) => t.verification != null).length;
    final passed = mission.tasks
        .where((t) => t.verification?.verified == true)
        .length;
    final verifyPct = attempted == 0 ? 0 : ((passed / attempted) * 100).round();

    return ListView(
      key: const ValueKey('exec-report'),
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 32),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                ProgressRing(percent: mission.progressPercent, size: 78),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        mission.progressPercent == 100
                            ? 'Mission Complete'
                            : 'Mission In Progress',
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Verification pass rate: $verifyPct% ($passed/$attempted checked).',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AgentXColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          backgroundColor: AgentXColors.cyan,
                          foregroundColor: AgentXColors.onAccent,
                        ),
                        onPressed: () async {
                          final name = await PlatformBridge.sharePdfReport(
                            mission: mission,
                            typeLabel: toolShortLabel,
                          );
                          if (name == null) {
                            _toast('Could not generate PDF report.');
                          }
                        },
                        icon: const Icon(Icons.picture_as_pdf_rounded, size: 16),
                        label: const Text(
                          'Export PDF',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            _metricTile('Completed', '${mission.verifiedTasks}', AgentXColors.verified),
            const SizedBox(width: 10),
            _metricTile('Pending', '${mission.pendingTasks}', AgentXColors.cyan),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            _metricTile('Needs Retry', '${mission.failedTasks}', AgentXColors.error),
            const SizedBox(width: 10),
            _metricTile('Adaptations', '${mission.adaptationCount}', AgentXColors.warn),
          ],
        ),
        const SizedBox(height: 20),
        _sectionHeader('RECENT ACTIVITY', AgentXColors.cyan),
        const SizedBox(height: 10),
        ...mission.logs.take(12).map(
              (log) => Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AgentXColors.card,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AgentXColors.borderSoft),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          log.stage,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: AgentXColors.cyan,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          log.timestamp,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            color: AgentXColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      log.message,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AgentXColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }

  Widget _metricTile(String label, String value, Color color) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label.toUpperCase(),
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.7,
                  color: AgentXColors.textMuted,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // TAB 2: ACTIVITY LOG & PRODUCTIVITY INSIGHTS
  Widget _buildLogsTab() {
    final allLogs = <ExecutionLog>[];
    for (final m in _missions) {
      allLogs.addAll(m.logs);
    }
    final filtered = _logFilter == 'ALL'
        ? allLogs
        : allLogs.where((l) => l.stage == _logFilter).toList();
    final insights = AgentXEngine.analyzeProductivity(_missions);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Activity',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                ),
              ),
              Text(
                '${filtered.length} events',
                style: TextStyle(
                  fontSize: 12,
                  color: AgentXColors.textMuted,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.insights_rounded,
                        size: 16,
                        color: AgentXColors.cyan,
                      ),
                      const SizedBox(width: 7),
                      Text(
                        'Productivity Insights',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: AgentXColors.textPrimary,
                        ),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: AgentXColors.cyan.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          '${insights.completionRate}% done',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: AgentXColors.cyan,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'PEAK WINDOW',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: AgentXColors.textMuted,
                                letterSpacing: 0.4,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              insights.peakWindow,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: AgentXColors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'STRONGEST TYPE',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: AgentXColors.textMuted,
                                letterSpacing: 0.4,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              insights.strongestType,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: AgentXColors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 9),
                  Text(
                    insights.recommendation,
                    style: TextStyle(
                      fontSize: 12,
                      color: AgentXColors.textSecondary,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        SizedBox(
          height: 38,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            children: ['ALL', 'PLAN', 'EXECUTE', 'VERIFY', 'ADAPT'].map((stage) {
              final active = _logFilter == stage;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  selected: active,
                  selectedColor: AgentXColors.cyan,
                  backgroundColor: AgentXColors.card,
                  side: BorderSide(
                    color: active ? AgentXColors.cyan : AgentXColors.borderSoft,
                  ),
                  label: Text(
                    stage,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: active ? AgentXColors.onAccent : AgentXColors.textSecondary,
                    ),
                  ),
                  onSelected: (_) => setState(() => _logFilter = stage),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
            itemCount: filtered.length,
            itemBuilder: (ctx, i) {
              final log = filtered[i];
              Color accent = AgentXColors.border;
              if (log.level == 'success') accent = AgentXColors.verified;
              if (log.level == 'warning') accent = AgentXColors.warn;
              if (log.level == 'error') accent = AgentXColors.error;

              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: AgentXColors.card,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AgentXColors.borderSoft),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(13),
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(width: 3.5, color: accent),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.all(13),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                    Row(
                      children: [
                        Text(
                          log.stage,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: AgentXColors.cyan,
                            letterSpacing: 0.4,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            log.missionTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AgentXColors.textMuted,
                            ),
                          ),
                        ),
                        Text(
                          log.timestamp,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            color: AgentXColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                                Text(
                                  log.message,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: AgentXColors.textPrimary,
                                    height: 1.35,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _settingsSectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.0,
          color: AgentXColors.textMuted,
        ),
      ),
    );
  }

  // TAB 3: SETTINGS & TOOLS
  Widget _buildSystemTab() {
    final activePreset = resolveAgentXTheme(_themeId);
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 96),
      children: [
        Row(
          children: [
            const Text(
              'Settings',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
            ),
            const Spacer(),
            IconButton(
              tooltip: 'App help assistant',
              onPressed: _openHelpAssistantSheet,
              icon: Icon(
                Icons.help_outline_rounded,
                color: AgentXColors.cyan,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // 1. APPEARANCE (Original Dark & Light + Graphite & Dusk)
        _settingsSectionLabel('Appearance'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      activePreset.isDark
                          ? Icons.dark_mode_rounded
                          : Icons.light_mode_rounded,
                      color: AgentXColors.cyan,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${activePreset.label} · ${activePreset.tagline}',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AgentXColors.textPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                for (var row = 0; row < agentXThemes.length; row += 2) ...[
                  if (row > 0) const SizedBox(height: 8),
                  Row(
                    children: [
                      for (var col = 0; col < 2; col++) ...[
                        if (col > 0) const SizedBox(width: 8),
                        if (row + col < agentXThemes.length)
                          Expanded(
                            child: Builder(
                              builder: (_) {
                                final preset = agentXThemes[row + col];
                                final selected = preset.id == _themeId;
                                return InkWell(
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: () => _setThemeId(preset.id),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 200),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 11,
                                    ),
                                    decoration: BoxDecoration(
                                      color: selected
                                          ? AgentXColors.elevated
                                          : AgentXColors.canvas,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: selected
                                            ? AgentXColors.cyan
                                            : AgentXColors.borderSoft,
                                        width: selected ? 1.6 : 1.0,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 24,
                                          height: 24,
                                          decoration: BoxDecoration(
                                            color: preset.canvas,
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: preset.border,
                                              width: 1.2,
                                            ),
                                          ),
                                          child: Center(
                                            child: Container(
                                              width: 10,
                                              height: 10,
                                              decoration: BoxDecoration(
                                                color: preset.cyan,
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                preset.label,
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: selected
                                                      ? FontWeight.w800
                                                      : FontWeight.w600,
                                                  color: selected
                                                      ? AgentXColors.textPrimary
                                                      : AgentXColors
                                                          .textSecondary,
                                                ),
                                              ),
                                              Text(
                                                preset.tagline,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 10.5,
                                                  color: AgentXColors.textMuted,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (selected)
                                          Icon(
                                            Icons.check_circle_rounded,
                                            size: 16,
                                            color: AgentXColors.cyan,
                                          ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),

        // 2. GENERAL (Profile, AI Planner & Notifications grouped neatly)
        _settingsSectionLabel('General'),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: Icon(
                  Icons.person_outline_rounded,
                  color: AgentXColors.cyan,
                  size: 21,
                ),
                title: const Text(
                  'Your Name',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  _userName.isNotEmpty ? _userName : 'Tap to set your name',
                  style: TextStyle(
                    fontSize: 12,
                    color: AgentXColors.textMuted,
                  ),
                ),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: AgentXColors.textMuted,
                ),
                onTap: _openEditNameDialog,
              ),
              const Divider(height: 1, indent: 56, endIndent: 16),
              ListTile(
                leading: Icon(
                  Icons.tune_rounded,
                  color: AgentXColors.cyan,
                  size: 21,
                ),
                title: const Text(
                  'Your Focus',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  _userRole,
                  style: TextStyle(
                    fontSize: 12,
                    color: AgentXColors.textMuted,
                  ),
                ),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: AgentXColors.textMuted,
                ),
                onTap: _openEditRoleDialog,
              ),
              const Divider(height: 1, indent: 56, endIndent: 16),
              ListTile(
                leading: Icon(
                  _geminiKey.isNotEmpty
                      ? Icons.auto_awesome_rounded
                      : Icons.key_rounded,
                  color: _geminiKey.isNotEmpty
                      ? AgentXColors.verified
                      : AgentXColors.cyan,
                  size: 21,
                ),
                title: const Text(
                  'AI Planner',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  _geminiKey.isNotEmpty
                      ? 'Key saved · Tap to test or update'
                      : 'Add a key for custom AI plans',
                  style: TextStyle(
                    fontSize: 12,
                    color: AgentXColors.textMuted,
                  ),
                ),
                trailing: Text(
                  _geminiKey.isNotEmpty ? 'Manage' : 'Add AI Key',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: _geminiKey.isNotEmpty
                        ? AgentXColors.verified
                        : AgentXColors.cyan,
                  ),
                ),
                onTap: _openGeminiKeyDialog,
              ),
              const Divider(height: 1, indent: 56, endIndent: 16),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.notifications_active_outlined,
                          color: AgentXColors.cyan,
                          size: 20,
                        ),
                        const SizedBox(width: 16),
                        const Expanded(
                          child: Text(
                            'Notifications',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: AgentXColors.cyan,
                              foregroundColor: AgentXColors.onAccent,
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(11),
                              ),
                            ),
                            onPressed: () async {
                              final res = await PlatformBridge
                                  .requestNotificationPermission();
                              _askedNotifPermission = true;
                              await _persist(skipAutoBackup: true);
                              if (res == 'granted') {
                                _toast('Notifications are enabled.');
                              } else if (res == 'disabled') {
                                _toast('Opening Notification Settings...');
                                await PlatformBridge.openNotificationSettings();
                              } else {
                                _toast(
                                  'Tap Allow on the system prompt to enable alerts.',
                                );
                              }
                            },
                            icon: const Icon(
                              Icons.notifications_active_rounded,
                              size: 16,
                            ),
                            label: const Text(
                              'Allow Alerts',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AgentXColors.textPrimary,
                              side: BorderSide(color: AgentXColors.border),
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(11),
                              ),
                            ),
                            onPressed: () async {
                              await PlatformBridge.openExactAlarmSettings();
                            },
                            icon: const Icon(Icons.alarm_on_rounded, size: 16),
                            label: const Text(
                              'Allow Exact-Time Alarms',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // 3. BACKUP & RESTORE
        _settingsSectionLabel('Backup & Restore'),
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeThumbColor: AgentXColors.cyan,
                  title: const Text(
                    'Auto-backup (every change & hourly)',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    _lastBackupLabel.isNotEmpty
                        ? 'Last saved: $_lastBackupLabel'
                        : 'Downloads/AgentX/agentx_backup.json',
                    style: TextStyle(
                      fontSize: 12,
                      color: AgentXColors.textMuted,
                    ),
                  ),
                  value: _autoDailyBackup,
                  onChanged: (val) async {
                    setState(() => _autoDailyBackup = val);
                    if (!val) _backupDebounce?.cancel();
                    await PlatformBridge.setAutoBackupEnabled(val);
                    await _persist(skipAutoBackup: !val);
                    _toast(val
                        ? 'Auto-backup enabled (on change & hourly).'
                        : 'Auto-backup turned off.');
                  },
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AgentXColors.cyan,
                          foregroundColor: AgentXColors.onAccent,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                          ),
                        ),
                        onPressed: _backingUp ? null : () => _saveBackupFile(),
                        icon: _backingUp
                            ? AgentXPulseDots(
                                size: 4.5,
                                color: AgentXColors.onAccent,
                              )
                            : const Icon(Icons.save_alt_rounded, size: 17),
                        label: Text(
                          _backingUp ? 'Saving...' : 'Save Backup',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AgentXColors.textPrimary,
                          side: BorderSide(color: AgentXColors.border),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                          ),
                        ),
                        onPressed: _restoreFromBackup,
                        icon: const Icon(Icons.restore_rounded, size: 17),
                        label: const Text(
                          'Restore',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AgentXColors.cyan,
                      side: BorderSide(
                        color: AgentXColors.cyan.withValues(alpha: 0.45),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                    ),
                    onPressed: _saveBackupToDrive,
                    icon: const Icon(Icons.add_to_drive_rounded, size: 17),
                    label: const Text(
                      'Save to Google Drive',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),

        // 4. SUPPORT & DATA
        _settingsSectionLabel('Support & Data'),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: Icon(
                  Icons.support_agent_rounded,
                  color: AgentXColors.cyan,
                  size: 21,
                ),
                title: const Text(
                  'Help Assistant',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  'Guides for gestures, voice, backup & reminders.',
                  style: TextStyle(
                    fontSize: 12,
                    color: AgentXColors.textMuted,
                  ),
                ),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: AgentXColors.textMuted,
                ),
                onTap: _openHelpAssistantSheet,
              ),
              const Divider(height: 1, indent: 56, endIndent: 16),
              Theme(
                data: Theme.of(context)
                    .copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  leading: Icon(
                    Icons.build_outlined,
                    color: AgentXColors.cyan,
                    size: 20,
                  ),
                  title: const Text(
                    'Built-in Tools',
                    style:
                        TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '${registeredTools.length} planners & generators ready',
                    style: TextStyle(
                      fontSize: 12,
                      color: AgentXColors.textMuted,
                    ),
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  children: registeredTools
                      .map(
                        (t) => Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      t.label,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: AgentXColors.textPrimary,
                                      ),
                                    ),
                                    Text(
                                      t.description,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: AgentXColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                t.shortType,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: AgentXColors.cyan,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
              const Divider(height: 1, indent: 56, endIndent: 16),
              ListTile(
                leading: Icon(
                  Icons.delete_sweep_outlined,
                  color: AgentXColors.error,
                  size: 21,
                ),
                title: Text(
                  'Clear All Missions',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: AgentXColors.error,
                  ),
                ),
                subtitle: Text(
                  'Removes missions, checklists, and quiz answers.',
                  style: TextStyle(
                    fontSize: 12,
                    color: AgentXColors.textMuted,
                  ),
                ),
                onTap: _resetDemo,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
