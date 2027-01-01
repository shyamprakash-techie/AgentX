import 'dart:convert';

import 'package:flutter/material.dart';

import '../engine.dart';
import '../models.dart';
import '../platform_bridge.dart';
import '../theme.dart';
import '../widgets/components.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;
  bool _loading = true;
  bool _busy = false;
  List<Mission> _missions = [];
  String? _selectedMissionId;
  String _logFilter = 'ALL';
  String _geminiKey = '';
  final Set<String> _expandedTasks = {};
  final Map<String, bool> _checklistState = {};
  final Map<String, int> _quizAnswers = {};

  Mission? get _activeMission {
    if (_missions.isEmpty) return null;
    return _missions.firstWhere(
      (m) => m.id == _selectedMissionId,
      orElse: () => _missions.first,
    );
  }

  @override
  void initState() {
    super.initState();
    _bootstrap();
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
        (decoded['checklistState'] as Map? ?? {}).forEach((k, v) {
          _checklistState[k.toString()] = v == true;
        });
        (decoded['quizAnswers'] as Map? ?? {}).forEach((k, v) {
          if (v is int) _quizAnswers[k.toString()] = v;
        });
      } catch (_) {
        _missions = [];
      }
    }

    if (_missions.isEmpty) {
      final seeded = await AgentXEngine.seedDemoMission();
      _missions = [seeded];
      _selectedMissionId = seeded.id;
      if (seeded.tasks.isNotEmpty) {
        _expandedTasks.add(seeded.tasks.first.id);
      }
      if (seeded.tasks.length > 1) {
        _expandedTasks.add(seeded.tasks[1].id);
      }
      await _persist();
    }

    if (mounted) {
      setState(() => _loading = false);
    }
  }

  Future<void> _persist() async {
    final payload = jsonEncode({
      'missions': _missions.map((m) => m.toJson()).toList(),
      'selectedMissionId': _selectedMissionId,
      'geminiKey': _geminiKey,
      'checklistState': _checklistState,
      'quizAnswers': _quizAnswers,
    });
    await PlatformBridge.saveState(payload);
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), duration: const Duration(seconds: 2)));
  }

  Future<void> _openNewMissionSheet() async {
    final goalCtrl = TextEditingController();
    int days = 3;
    int failIdx = 4;

    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AgentXColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AgentXColors.border,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Create New Mission',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Turn any natural-language goal into ordered, verifiable tasks.',
                      style: TextStyle(fontSize: 12.5, color: AgentXColors.textSecondary),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'QUICK PRESETS',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AgentXColors.textMuted,
                        letterSpacing: 0.7,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ('Python exam in 3 days', 'Prepare for a Python exam in 3 days', 3, 4),
                        ('DBMS viva in 4 days', 'Prepare for my DBMS viva exam in 4 days', 4, 3),
                        ('Hackathon MVP', 'Build a college hackathon MVP prototype in 2 days', 2, 3),
                        ('Campus workshop', 'Organize a college coding workshop in 5 days', 5, 0),
                      ].map((p) {
                        return ActionChip(
                          backgroundColor: AgentXColors.elevated,
                          side: const BorderSide(color: AgentXColors.borderSoft),
                          label: Text(p.$1, style: const TextStyle(fontSize: 12)),
                          onPressed: () {
                            setSheetState(() {
                              goalCtrl.text = p.$2;
                              days = p.$3;
                              failIdx = p.$4;
                            });
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: goalCtrl,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Your Goal',
                        hintText: 'e.g., Master Data Structures in 5 days',
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            initialValue: days,
                            dropdownColor: AgentXColors.elevated,
                            decoration: const InputDecoration(labelText: 'Horizon'),
                            items: [1, 2, 3, 4, 5, 7, 14]
                                .map((d) => DropdownMenuItem(value: d, child: Text('$d day${d > 1 ? "s" : ""}')))
                                .toList(),
                            onChanged: (v) => setSheetState(() => days = v ?? 3),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            initialValue: failIdx,
                            dropdownColor: AgentXColors.elevated,
                            decoration: const InputDecoration(labelText: 'Demo Failure'),
                            items: const [
                              DropdownMenuItem(value: 0, child: Text('None')),
                              DropdownMenuItem(value: 2, child: Text('Fail Task #2')),
                              DropdownMenuItem(value: 3, child: Text('Fail Task #3')),
                              DropdownMenuItem(value: 4, child: Text('Fail Task #4')),
                            ],
                            onChanged: (v) => setSheetState(() => failIdx = v ?? 0),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AgentXColors.cyan,
                          foregroundColor: const Color(0xFF06101F),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        onPressed: () {
                          if (goalCtrl.text.trim().length < 3) return;
                          Navigator.of(ctx).pop(true);
                        },
                        icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                        label: const Text('Generate Mission Plan', style: TextStyle(fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (created == true && goalCtrl.text.trim().isNotEmpty) {
      setState(() => _busy = true);
      final mission = await AgentXEngine.createMission(
        goal: goalCtrl.text.trim(),
        horizonDays: days,
        failOnTaskOrder: failIdx > 0 ? failIdx : null,
        geminiApiKey: _geminiKey,
      );
      setState(() {
        _missions.insert(0, mission);
        _selectedMissionId = mission.id;
        _tab = 1; // Jump straight into Execute view
        _busy = false;
      });
      await _persist();
      _toast('Mission planned with ${mission.totalTasks} tasks.');
    }
  }

  Future<void> _openGeminiKeyDialog() async {
    final ctrl = TextEditingController(text: _geminiKey);
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AgentXColors.card,
        title: const Text('Optional Gemini API Key'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Leave empty to use AgentX\'s built-in offline planner. Adding a key enables live Gemini 2.0 Flash mission planning directly from your phone.',
              style: TextStyle(fontSize: 12.5, color: AgentXColors.textSecondary),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'GEMINI_API_KEY',
                hintText: 'AIza...',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AgentXColors.cyan,
              foregroundColor: const Color(0xFF06101F),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (saved == true) {
      setState(() => _geminiKey = ctrl.text.trim());
      await _persist();
      _toast(_geminiKey.isEmpty ? 'Using offline Smart Local planner.' : 'Gemini API key saved on device.');
    }
  }

  Future<void> _runAllPending(Mission mission) async {
    final completedCleanly = AgentXEngine.runAllPending(mission);
    for (final t in mission.tasks) {
      if (t.status == 'failed') _expandedTasks.add(t.id);
    }
    setState(() {});
    await _persist();
    _toast(completedCleanly
        ? 'All pending tasks executed and verified!'
        : 'Paused — Verification caught a failure ready to recover.');
  }

  Future<void> _executeOne(Mission mission, AgentTask task, {bool fail = false}) async {
    AgentXEngine.executeTask(mission, task, forceFailure: fail);
    _expandedTasks.add(task.id);
    setState(() {});
    await _persist();
    _toast(fail ? 'Failure simulated — Verify blocked completion.' : 'Task executed and verified.');
  }

  Future<void> _recoverOne(Mission mission, AgentTask task) async {
    AgentXEngine.recoverTask(mission, task);
    _expandedTasks.add(task.id);
    setState(() {});
    await _persist();
    _toast('Adaptive recovery succeeded!');
  }

  Future<void> _adaptMission(Mission mission) async {
    AgentXEngine.adaptMission(mission);
    setState(() {});
    await _persist();
    _toast('Plan adapted with Catch-Up tasks.');
  }

  Future<void> _deleteMission(Mission mission) async {
    setState(() {
      _missions.removeWhere((m) => m.id == mission.id);
      _selectedMissionId = _missions.isNotEmpty ? _missions.first.id : null;
    });
    await _persist();
    _toast('Mission deleted.');
  }

  Future<void> _resetDemo() async {
    final seeded = await AgentXEngine.seedDemoMission();
    setState(() {
      _missions = [seeded];
      _selectedMissionId = seeded.id;
      _checklistState.clear();
      _quizAnswers.clear();
      _expandedTasks
        ..clear()
        ..add(seeded.tasks[0].id)
        ..add(seeded.tasks[1].id);
      _tab = 0;
    });
    await _persist();
    _toast('Demo mission reset.');
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AgentXLogo(size: 56),
              SizedBox(height: 16),
              CircularProgressIndicator(color: AgentXColors.cyan),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            IndexedStack(
              index: _tab,
              children: [
                _buildMissionsTab(),
                _buildExecuteTab(),
                _buildLogsTab(),
                _buildSystemTab(),
              ],
            ),
            if (_busy)
              Container(
                color: Colors.black54,
                child: const Center(child: CircularProgressIndicator(color: AgentXColors.cyan)),
              ),
          ],
        ),
      ),
      floatingActionButton: _tab == 0
          ? FloatingActionButton.extended(
              backgroundColor: AgentXColors.cyan,
              foregroundColor: const Color(0xFF06101F),
              onPressed: _openNewMissionSheet,
              icon: const Icon(Icons.add_rounded),
              label: const Text('New Mission', style: TextStyle(fontWeight: FontWeight.w800)),
            )
          : null,
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AgentXColors.borderSoft)),
        ),
        child: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.space_dashboard_outlined), selectedIcon: Icon(Icons.space_dashboard_rounded), label: 'Missions'),
            NavigationDestination(icon: Icon(Icons.play_circle_outline_rounded), selectedIcon: Icon(Icons.play_circle_rounded), label: 'Execute'),
            NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long_rounded), label: 'Logs'),
            NavigationDestination(icon: Icon(Icons.hub_outlined), selectedIcon: Icon(Icons.hub_rounded), label: 'System'),
          ],
        ),
      ),
    );
  }

  // TAB 0: MISSIONS HOME
  Widget _buildMissionsTab() {
    final totalTasks = _missions.fold<int>(0, (s, m) => s + m.totalTasks);
    final totalVerified = _missions.fold<int>(0, (s, m) => s + m.verifiedTasks);
    final totalFailed = _missions.fold<int>(0, (s, m) => s + m.failedTasks);
    final overallPct = totalTasks == 0 ? 0 : ((totalVerified / totalTasks) * 100).round();

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 96),
      children: [
        Row(
          children: [
            const AgentXLogo(size: 40),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('AgentX', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
                  Text(
                    'PLAN · EXECUTE · VERIFY · ADAPT',
                    style: TextStyle(fontSize: 10.5, letterSpacing: 1.0, color: AgentXColors.textMuted, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Gemini API Key',
              onPressed: _openGeminiKeyDialog,
              icon: Icon(
                Icons.key_rounded,
                color: _geminiKey.isNotEmpty ? AgentXColors.verified : AgentXColors.textSecondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        // Summary Hero Card
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [AgentXColors.elevated, AgentXColors.card],
            ),
            border: Border.all(color: AgentXColors.borderSoft),
          ),
          child: Row(
            children: [
              ProgressRing(percent: overallPct, size: 80),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Mission Control',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$totalVerified of $totalTasks tasks verified across ${_missions.length} mission${_missions.length == 1 ? "" : "s"}.',
                      style: const TextStyle(fontSize: 12.5, color: AgentXColors.textSecondary, height: 1.35),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: (_geminiKey.isNotEmpty ? AgentXColors.verified : AgentXColors.cyan).withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            _geminiKey.isNotEmpty ? 'Gemini Ready' : 'Offline AI Ready',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: _geminiKey.isNotEmpty ? AgentXColors.verified : AgentXColors.cyan,
                            ),
                          ),
                        ),
                        if (totalFailed > 0) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: AgentXColors.error.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              '$totalFailed Alert',
                              style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AgentXColors.error),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        const Text(
          'ACTIVE MISSIONS',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: AgentXColors.textMuted),
        ),
        const SizedBox(height: 10),
        if (_missions.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  const Text('No missions yet', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  const Text(
                    'Tap "New Mission" below to turn a goal into a verified execution plan.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12.5, color: AgentXColors.textSecondary),
                  ),
                ],
              ),
            ),
          )
        else
          ..._missions.map((m) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => setState(() {
                  _selectedMissionId = m.id;
                  _tab = 1;
                }),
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
                                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    m.goal,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12.5, color: AgentXColors.textSecondary),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            StatusBadge(status: m.computedStatus),
                          ],
                        ),
                        const SizedBox(height: 14),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: LinearProgressIndicator(
                            value: m.progressPercent / 100,
                            minHeight: 6,
                            backgroundColor: AgentXColors.canvas,
                            valueColor: AlwaysStoppedAnimation(
                              m.failedTasks > 0
                                  ? AgentXColors.warn
                                  : m.progressPercent == 100
                                      ? AgentXColors.verified
                                      : AgentXColors.cyan,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Text(
                              '${m.verifiedTasks}/${m.totalTasks} verified',
                              style: const TextStyle(fontSize: 12, color: AgentXColors.textSecondary, fontWeight: FontWeight.w600),
                            ),
                            const Spacer(),
                            Text(
                              '${m.category} · ${m.horizonDays}d',
                              style: const TextStyle(fontSize: 11.5, color: AgentXColors.textMuted),
                            ),
                            const SizedBox(width: 4),
                            const Icon(Icons.chevron_right_rounded, size: 18, color: AgentXColors.textMuted),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }

  // TAB 1: EXECUTE WORKSPACE
  Widget _buildExecuteTab() {
    final mission = _activeMission;
    if (mission == null) {
      return Center(
        child: FilledButton.icon(
          onPressed: _openNewMissionSheet,
          icon: const Icon(Icons.add_rounded),
          label: const Text('Create Your First Mission'),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 32),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                mission.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
              ),
            ),
            IconButton(
              tooltip: 'Share Report',
              onPressed: () => PlatformBridge.shareText(
                title: 'AgentX Report — ${mission.title}',
                text: AgentXEngine.buildMarkdownReport(mission),
              ),
              icon: const Icon(Icons.ios_share_rounded, color: AgentXColors.cyan),
            ),
            IconButton(
              tooltip: 'Delete Mission',
              onPressed: () => _deleteMission(mission),
              icon: const Icon(Icons.delete_outline_rounded, color: AgentXColors.error),
            ),
          ],
        ),
        const SizedBox(height: 8),
        LoopPipelineBar(
          activeStage: mission.activeStage,
          hasFailure: mission.failedTasks > 0,
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ProgressRing(
                      percent: mission.progressPercent,
                      size: 62,
                      color: mission.failedTasks > 0 ? AgentXColors.warn : null,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          StatusBadge(status: mission.computedStatus),
                          const SizedBox(height: 6),
                          Text(
                            mission.goal,
                            style: const TextStyle(fontSize: 13, color: AgentXColors.textSecondary, height: 1.35),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AgentXColors.cyan,
                          foregroundColor: const Color(0xFF06101F),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: mission.pendingTasks == 0 ? null : () => _runAllPending(mission),
                        icon: const Icon(Icons.play_arrow_rounded, size: 18),
                        label: const Text('Run Pending', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AgentXColors.warn,
                          side: BorderSide(color: AgentXColors.warn.withValues(alpha: 0.5)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () => _adaptMission(mission),
                        icon: const Icon(Icons.replay_rounded, size: 16),
                        label: const Text('Fell Behind', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            const Text(
              'TASK PIPELINE',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: AgentXColors.textMuted),
            ),
            const Spacer(),
            Text(
              '${mission.verifiedTasks}/${mission.totalTasks} verified · ${mission.adaptationCount} adapts',
              style: const TextStyle(fontSize: 11.5, color: AgentXColors.textMuted),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ...mission.tasks.map((task) => _buildTaskCard(mission, task)),
      ],
    );
  }

  Widget _buildTaskCard(Mission mission, AgentTask task) {
    final isExpanded = _expandedTasks.contains(task.id);
    final borderColor = task.status == 'failed'
        ? AgentXColors.error.withValues(alpha: 0.65)
        : task.status == 'verified'
            ? AgentXColors.verified.withValues(alpha: 0.35)
            : AgentXColors.borderSoft;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AgentXColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '#${task.order} · ${task.dayLabel}',
                style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5, color: AgentXColors.cyan, fontWeight: FontWeight.w700),
              ),
              const SizedBox(width: 8),
              if (task.simulateFailOnce)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: AgentXColors.warn.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    'FAIL DEMO',
                    style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: AgentXColors.warn),
                  ),
                ),
              const Spacer(),
              StatusBadge(status: task.status),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            task.title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AgentXColors.textPrimary),
          ),
          const SizedBox(height: 4),
          Text(
            task.description,
            style: const TextStyle(fontSize: 12.5, color: AgentXColors.textSecondary, height: 1.35),
          ),
          const SizedBox(height: 6),
          Text(
            'tool: ${task.toolName}()',
            style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: AgentXColors.textMuted),
          ),
          if (task.verification != null) ...[
            const SizedBox(height: 10),
            InkWell(
              onTap: () => setState(() {
                if (isExpanded) {
                  _expandedTasks.remove(task.id);
                } else {
                  _expandedTasks.add(task.id);
                }
              }),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                decoration: BoxDecoration(
                  color: AgentXColors.canvas,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Icon(
                      task.verification!.verified ? Icons.verified_user_rounded : Icons.error_outline_rounded,
                      size: 16,
                      color: task.verification!.verified ? AgentXColors.verified : AgentXColors.error,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        task.verification!.summary,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: task.verification!.verified ? AgentXColors.verified : AgentXColors.error,
                        ),
                      ),
                    ),
                    Icon(
                      isExpanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                      color: AgentXColors.textMuted,
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: task.status == 'failed'
                ? [
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        backgroundColor: AgentXColors.cyan,
                        foregroundColor: const Color(0xFF06101F),
                      ),
                      onPressed: () => _recoverOne(mission, task),
                      icon: const Icon(Icons.replay_rounded, size: 15),
                      label: const Text('Adapt & Retry', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                    ),
                  ]
                : [
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        backgroundColor: AgentXColors.cyan,
                        foregroundColor: const Color(0xFF06101F),
                      ),
                      onPressed: () => _executeOne(mission, task),
                      icon: const Icon(Icons.play_arrow_rounded, size: 16),
                      label: Text(
                        task.status == 'verified' ? 'Re-run' : 'Execute & Verify',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                      ),
                    ),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        foregroundColor: AgentXColors.error,
                        side: BorderSide(color: AgentXColors.error.withValues(alpha: 0.45)),
                      ),
                      onPressed: () => _executeOne(mission, task, fail: true),
                      child: const Text('Simulate Fail', style: TextStyle(fontSize: 12)),
                    ),
                  ],
          ),
          if (isExpanded && task.verification != null) ...[
            const SizedBox(height: 12),
            const Divider(color: AgentXColors.borderSoft, height: 1),
            const SizedBox(height: 10),
            ...task.verification!.checks.map(
              (c) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      c.passed ? Icons.check_circle_rounded : Icons.cancel_rounded,
                      size: 15,
                      color: c.passed ? AgentXColors.verified : AgentXColors.error,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: RichText(
                        text: TextSpan(
                          style: const TextStyle(fontSize: 12, color: AgentXColors.textSecondary, height: 1.35),
                          children: [
                            TextSpan(
                              text: '${c.name}: ',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: c.passed ? AgentXColors.verified : AgentXColors.error,
                              ),
                            ),
                            TextSpan(text: c.detail),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (task.artifact != null) ...[
              const SizedBox(height: 8),
              ArtifactPanel(
                artifact: task.artifact!,
                checklistState: _checklistState,
                quizAnswers: _quizAnswers,
                keyPrefix: task.id,
                onToggleCheck: (k, v) async {
                  setState(() => _checklistState[k] = v);
                  await _persist();
                },
                onPickQuiz: (k, idx) async {
                  setState(() => _quizAnswers[k] = idx);
                  await _persist();
                },
              ),
            ],
          ],
        ],
      ),
    );
  }

  // TAB 2: LOGS
  Widget _buildLogsTab() {
    final allLogs = <ExecutionLog>[];
    for (final m in _missions) {
      allLogs.addAll(m.logs);
    }
    final filtered = _logFilter == 'ALL'
        ? allLogs
        : allLogs.where((l) => l.stage == _logFilter).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
          child: Row(
            children: [
              const Expanded(
                child: Text('Execution Log', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              ),
              Text('${filtered.length} events', style: const TextStyle(fontFamily: 'monospace', fontSize: 12, color: AgentXColors.textMuted)),
            ],
          ),
        ),
        SizedBox(
          height: 38,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            children: ['ALL', 'UNDERSTAND', 'PLAN', 'EXECUTE', 'VERIFY', 'ADAPT'].map((stage) {
              final active = _logFilter == stage;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  selected: active,
                  selectedColor: AgentXColors.cyan,
                  backgroundColor: AgentXColors.card,
                  side: BorderSide(color: active ? AgentXColors.cyan : AgentXColors.borderSoft),
                  label: Text(
                    stage,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: active ? const Color(0xFF06101F) : AgentXColors.textSecondary,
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
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                decoration: BoxDecoration(
                  color: AgentXColors.card,
                  borderRadius: BorderRadius.circular(12),
                  border: Border(
                    left: BorderSide(color: accent, width: 3.5),
                    top: const BorderSide(color: AgentXColors.borderSoft),
                    right: const BorderSide(color: AgentXColors.borderSoft),
                    bottom: const BorderSide(color: AgentXColors.borderSoft),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          log.stage,
                          style: const TextStyle(fontFamily: 'monospace', fontSize: 11, fontWeight: FontWeight.w800, color: AgentXColors.cyan),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            log.missionTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11, color: AgentXColors.textMuted),
                          ),
                        ),
                        Text(
                          '${log.durationMs}ms · ${log.timestamp}',
                          style: const TextStyle(fontFamily: 'monospace', fontSize: 10.5, color: AgentXColors.textMuted),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      log.message,
                      style: const TextStyle(fontSize: 12.5, color: AgentXColors.textPrimary, height: 1.35),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // TAB 3: SYSTEM / ARCHITECTURE
  Widget _buildSystemTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 32),
      children: [
        const Text('System Architecture', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        const Text(
          'Modular on-device execution pipeline: Goal → Plan → Orchestrator → Tools → Verification → Adapt.',
          style: TextStyle(fontSize: 12.5, color: AgentXColors.textSecondary, height: 1.4),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('AI Planner Settings', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Text(
                  _geminiKey.isNotEmpty
                      ? 'Google Gemini API key configured on device (with offline Smart Local fallback).'
                      : 'Running offline with the built-in Smart Local Planner. Add an optional Gemini key anytime.',
                  style: const TextStyle(fontSize: 12.5, color: AgentXColors.textSecondary),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AgentXColors.cyan,
                        foregroundColor: const Color(0xFF06101F),
                      ),
                      onPressed: _openGeminiKeyDialog,
                      icon: const Icon(Icons.key_rounded, size: 16),
                      label: Text(_geminiKey.isNotEmpty ? 'Update Key' : 'Add Gemini Key'),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AgentXColors.textPrimary,
                        side: const BorderSide(color: AgentXColors.border),
                      ),
                      onPressed: _resetDemo,
                      icon: const Icon(Icons.refresh_rounded, size: 16),
                      label: const Text('Reset Demo Data'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        const Text(
          'REGISTERED TOOLS',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: AgentXColors.textMuted),
        ),
        const SizedBox(height: 10),
        ...registeredTools.map(
          (t) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${t.name}()',
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 12, color: AgentXColors.cyan, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(t.label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(t.description, style: const TextStyle(fontSize: 12, color: AgentXColors.textSecondary)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
