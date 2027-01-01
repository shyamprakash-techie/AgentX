/// Core data models for AgentX Android app.
class VerificationCheck {
  final String name;
  final bool passed;
  final String detail;

  const VerificationCheck({
    required this.name,
    required this.passed,
    required this.detail,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'passed': passed,
        'detail': detail,
      };

  factory VerificationCheck.fromJson(Map<String, dynamic> json) =>
      VerificationCheck(
        name: json['name'] as String? ?? '',
        passed: json['passed'] as bool? ?? false,
        detail: json['detail'] as String? ?? '',
      );
}

class VerificationResult {
  final bool verified;
  final String summary;
  final List<VerificationCheck> checks;
  final String checkedAt;

  const VerificationResult({
    required this.verified,
    required this.summary,
    required this.checks,
    required this.checkedAt,
  });

  Map<String, dynamic> toJson() => {
        'verified': verified,
        'summary': summary,
        'checks': checks.map((c) => c.toJson()).toList(),
        'checkedAt': checkedAt,
      };

  factory VerificationResult.fromJson(Map<String, dynamic> json) =>
      VerificationResult(
        verified: json['verified'] as bool? ?? false,
        summary: json['summary'] as String? ?? '',
        checks: (json['checks'] as List<dynamic>? ?? [])
            .map((e) => VerificationCheck.fromJson(e as Map<String, dynamic>))
            .toList(),
        checkedAt: json['checkedAt'] as String? ?? '',
      );
}

class TaskArtifact {
  final String kind; // schedule | checklist | reminder | notes | quiz | report
  final String title;
  final Map<String, dynamic> content;

  const TaskArtifact({
    required this.kind,
    required this.title,
    required this.content,
  });

  Map<String, dynamic> toJson() => {
        'kind': kind,
        'title': title,
        'content': content,
      };

  factory TaskArtifact.fromJson(Map<String, dynamic> json) => TaskArtifact(
        kind: json['kind'] as String? ?? 'notes',
        title: json['title'] as String? ?? '',
        content: Map<String, dynamic>.from(json['content'] as Map? ?? {}),
      );
}

class AgentTask {
  final String id;
  final int order;
  String dayLabel;
  String title;
  final String description;
  final String toolName;
  final Map<String, dynamic> toolParams;
  String status; // pending | running | verified | failed | adapted
  int attempts;
  bool simulateFailOnce;
  String? errorMessage;
  String? dueAtIso;
  String? reminderTitle;
  String? reminderBody;
  String? detailGuide;
  TaskArtifact? artifact;
  VerificationResult? verification;

  AgentTask({
    required this.id,
    required this.order,
    required this.dayLabel,
    required this.title,
    required this.description,
    required this.toolName,
    required this.toolParams,
    this.status = 'pending',
    this.attempts = 0,
    this.simulateFailOnce = false,
    this.errorMessage,
    this.dueAtIso,
    this.reminderTitle,
    this.reminderBody,
    this.detailGuide,
    this.artifact,
    this.verification,
  });

  bool get isOverdue {
    if (status == 'verified' || dueAtIso == null || dueAtIso!.isEmpty) {
      return false;
    }
    final due = DateTime.tryParse(dueAtIso!);
    if (due == null) return false;
    return DateTime.now().isAfter(due);
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'order': order,
        'dayLabel': dayLabel,
        'title': title,
        'description': description,
        'toolName': toolName,
        'toolParams': toolParams,
        'status': status,
        'attempts': attempts,
        'simulateFailOnce': simulateFailOnce,
        'errorMessage': errorMessage,
        'dueAtIso': dueAtIso,
        'reminderTitle': reminderTitle,
        'reminderBody': reminderBody,
        'detailGuide': detailGuide,
        'artifact': artifact?.toJson(),
        'verification': verification?.toJson(),
      };

  factory AgentTask.fromJson(Map<String, dynamic> json) => AgentTask(
        id: json['id'] as String,
        order: json['order'] as int? ?? 1,
        dayLabel: json['dayLabel'] as String? ?? 'Day 1',
        title: json['title'] as String? ?? '',
        description: json['description'] as String? ?? '',
        toolName: json['toolName'] as String? ?? 'create_task_checklist',
        toolParams:
            Map<String, dynamic>.from(json['toolParams'] as Map? ?? {}),
        status: json['status'] as String? ?? 'pending',
        attempts: json['attempts'] as int? ?? 0,
        simulateFailOnce: json['simulateFailOnce'] as bool? ?? false,
        errorMessage: json['errorMessage'] as String?,
        dueAtIso: json['dueAtIso'] as String?,
        reminderTitle: json['reminderTitle'] as String?,
        reminderBody: json['reminderBody'] as String?,
        detailGuide: json['detailGuide'] as String?,
        artifact: json['artifact'] != null
            ? TaskArtifact.fromJson(json['artifact'] as Map<String, dynamic>)
            : null,
        verification: json['verification'] != null
            ? VerificationResult.fromJson(
                json['verification'] as Map<String, dynamic>)
            : null,
      );
}

class ExecutionLog {
  final String id;
  final String missionId;
  final String missionTitle;
  final String stage; // UNDERSTAND | PLAN | EXECUTE | VERIFY | ADAPT | REPORT
  final String level; // info | success | warning | error
  final String message;
  final int durationMs;
  final String timestamp;

  const ExecutionLog({
    required this.id,
    required this.missionId,
    required this.missionTitle,
    required this.stage,
    required this.level,
    required this.message,
    required this.durationMs,
    required this.timestamp,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'missionId': missionId,
        'missionTitle': missionTitle,
        'stage': stage,
        'level': level,
        'message': message,
        'durationMs': durationMs,
        'timestamp': timestamp,
      };

  factory ExecutionLog.fromJson(Map<String, dynamic> json) => ExecutionLog(
        id: json['id'] as String,
        missionId: json['missionId'] as String? ?? '',
        missionTitle: json['missionTitle'] as String? ?? '',
        stage: json['stage'] as String? ?? 'PLAN',
        level: json['level'] as String? ?? 'info',
        message: json['message'] as String? ?? '',
        durationMs: json['durationMs'] as int? ?? 0,
        timestamp: json['timestamp'] as String? ?? '',
      );
}

class Mission {
  final String id;
  final String goal;
  final String title;
  final String category;
  final int horizonDays;
  final String plannerMode; // gemini | smart-local
  String activeStage;
  int adaptationCount;
  final String createdAt;
  final List<AgentTask> tasks;
  final List<ExecutionLog> logs;

  Mission({
    required this.id,
    required this.goal,
    required this.title,
    required this.category,
    required this.horizonDays,
    required this.plannerMode,
    required this.activeStage,
    this.adaptationCount = 0,
    required this.createdAt,
    required this.tasks,
    required this.logs,
  });

  int get totalTasks => tasks.length;
  int get verifiedTasks => tasks.where((t) => t.status == 'verified').length;
  int get failedTasks => tasks.where((t) => t.status == 'failed').length;
  int get pendingTasks =>
      tasks.where((t) => t.status == 'pending' || t.status == 'adapted').length;
  int get progressPercent =>
      totalTasks == 0 ? 0 : ((verifiedTasks / totalTasks) * 100).round();

  String get computedStatus {
    if (tasks.isEmpty) return 'ready';
    if (failedTasks > 0) return 'attention';
    if (verifiedTasks == totalTasks) return 'completed';
    if (verifiedTasks > 0 || tasks.any((t) => t.status == 'adapted')) {
      return 'in_progress';
    }
    return 'ready';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'goal': goal,
        'title': title,
        'category': category,
        'horizonDays': horizonDays,
        'plannerMode': plannerMode,
        'activeStage': activeStage,
        'adaptationCount': adaptationCount,
        'createdAt': createdAt,
        'tasks': tasks.map((t) => t.toJson()).toList(),
        'logs': logs.map((l) => l.toJson()).toList(),
      };

  factory Mission.fromJson(Map<String, dynamic> json) => Mission(
        id: json['id'] as String,
        goal: json['goal'] as String? ?? '',
        title: json['title'] as String? ?? '',
        category: json['category'] as String? ?? 'Mission',
        horizonDays: json['horizonDays'] as int? ?? 3,
        plannerMode: json['plannerMode'] as String? ?? 'smart-local',
        activeStage: json['activeStage'] as String? ?? 'PLAN',
        adaptationCount: json['adaptationCount'] as int? ?? 0,
        createdAt: json['createdAt'] as String? ?? '',
        tasks: (json['tasks'] as List<dynamic>? ?? [])
            .map((e) => AgentTask.fromJson(e as Map<String, dynamic>))
            .toList(),
        logs: (json['logs'] as List<dynamic>? ?? [])
            .map((e) => ExecutionLog.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}
