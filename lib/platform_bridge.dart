import 'dart:convert';

import 'package:flutter/services.dart';

import 'models.dart';

/// Native Android bridge via MethodChannel (zero external plugins needed).
class PlatformBridge {
  static const _channel = MethodChannel('agentx/platform');

  static Future<void> saveState(String jsonData) async {
    try {
      await _channel.invokeMethod('saveState', {'data': jsonData});
    } catch (_) {
      // Safe fallback during widget tests
    }
  }

  static Future<String?> loadState() async {
    try {
      return await _channel
          .invokeMethod<String>('loadState')
          .timeout(const Duration(seconds: 2), onTimeout: () => null);
    } catch (_) {
      return null;
    }
  }

  static Future<void> shareText({
    required String title,
    required String text,
  }) async {
    try {
      await _channel.invokeMethod('shareText', {'title': title, 'text': text});
    } catch (_) {}
  }

  static Future<String?> sharePdfReport({
    required Mission mission,
    required String Function(String toolName) typeLabel,
  }) async {
    final attempted =
        mission.tasks.where((t) => t.verification != null).length;
    final passed = mission.tasks
        .where((t) => t.verification?.verified == true)
        .length;
    final verifyRate =
        attempted == 0 ? 0 : ((passed / attempted) * 100).round();

    final payload = jsonEncode({
      'title': mission.title,
      'goal': mission.goal,
      'category': mission.category,
      'progressPercent': mission.progressPercent,
      'completed': mission.verifiedTasks,
      'pending': mission.pendingTasks,
      'failed': mission.failedTasks,
      'adaptations': mission.adaptationCount,
      'verifyRate': verifyRate,
      'tasks': mission.tasks
          .map((t) => {
                'order': t.order,
                'title': t.title,
                'day': t.dayLabel,
                'type': typeLabel(t.toolName),
                'status': t.status,
                'verificationSummary': t.verification?.summary ?? '',
              })
          .toList(),
      'logs': mission.logs
          .take(10)
          .map((l) => {
                'stage': l.stage,
                'timestamp': l.timestamp,
                'message': l.message,
              })
          .toList(),
    });

    try {
      return await _channel.invokeMethod<String>(
        'sharePdfReport',
        {'payload': payload},
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> addToCalendar({
    required String title,
    required String description,
    int offsetHours = 12,
    int durationMinutes = 45,
  }) async {
    try {
      await _channel.invokeMethod('addToCalendar', {
        'title': title,
        'description': description,
        'offsetHours': offsetHours,
        'durationMinutes': durationMinutes,
      });
    } catch (_) {}
  }
}
