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

  static Future<String?> saveBackup(String jsonData) async {
    try {
      return await _channel.invokeMethod<String>(
        'saveBackup',
        {'data': jsonData},
      );
    } catch (_) {
      return null;
    }
  }

  static Future<String?> checkLocalBackup() async {
    try {
      return await _channel
          .invokeMethod<String>('checkLocalBackup')
          .timeout(const Duration(seconds: 2), onTimeout: () => null);
    } catch (_) {
      return null;
    }
  }

  static Future<void> setAutoBackupEnabled(bool enabled) async {
    try {
      await _channel.invokeMethod('setAutoBackupEnabled', {'enabled': enabled});
    } catch (_) {}
  }

  static Future<String?> getLastBackupLabel() async {
    try {
      return await _channel.invokeMethod<String>('getLastBackupLabel');
    } catch (_) {
      return null;
    }
  }

  static Future<String?> shareBackupToDrive(String jsonData) async {
    try {
      return await _channel.invokeMethod<String>(
        'shareBackupToDrive',
        {'data': jsonData},
      );
    } catch (_) {
      return null;
    }
  }

  static Future<String?> pickAndLoadBackup() async {
    try {
      return await _channel.invokeMethod<String>('pickAndLoadBackup');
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

  static Future<bool> openUrl(String url) async {
    try {
      final res = await _channel.invokeMethod<bool>('openUrl', {'url': url});
      return res == true;
    } catch (_) {
      return false;
    }
  }

  static Future<String> scheduleTaskNotification({
    required String taskId,
    required String taskTitle,
    required String missionTitle,
    required DateTime dueAt,
    String? notifTitle,
    String? notifBody,
  }) async {
    try {
      final res = await _channel.invokeMethod<dynamic>(
        'scheduleTaskNotification',
        {
          'taskId': taskId,
          'taskTitle': taskTitle,
          'missionTitle': missionTitle,
          'triggerAtMs': dueAt.millisecondsSinceEpoch,
          if (notifTitle != null && notifTitle.trim().isNotEmpty)
            'notifTitle': notifTitle.trim(),
          if (notifBody != null && notifBody.trim().isNotEmpty)
            'notifBody': notifBody.trim(),
        },
      );
      if (res is String) return res;
      if (res == true) return 'exact';
      return 'failed';
    } catch (_) {
      return 'failed';
    }
  }

  static Future<({bool enabled, bool exactAllowed})> getNotificationStatus() async {
    try {
      final res = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'getNotificationStatus',
      );
      if (res == null) return (enabled: true, exactAllowed: true);
      return (
        enabled: res['enabled'] == true,
        exactAllowed: res['exactAllowed'] != false,
      );
    } catch (_) {
      return (enabled: true, exactAllowed: true);
    }
  }

  static Future<void> openNotificationSettings() async {
    try {
      await _channel.invokeMethod('openNotificationSettings');
    } catch (_) {}
  }

  static Future<void> openExactAlarmSettings() async {
    try {
      await _channel.invokeMethod('openExactAlarmSettings');
    } catch (_) {}
  }

  static Future<void> cancelTaskNotification(String taskId) async {
    try {
      await _channel.invokeMethod('cancelTaskNotification', {'taskId': taskId});
    } catch (_) {}
  }

  static Future<String?> requestNotificationPermission() async {
    try {
      return await _channel.invokeMethod<String>('requestNotificationPermission');
    } catch (_) {
      return null;
    }
  }

  static Future<String?> sendTestNotification({
    String? notifTitle,
    String? notifBody,
  }) async {
    try {
      return await _channel.invokeMethod<String>(
        'sendTestNotification',
        {
          if (notifTitle != null && notifTitle.trim().isNotEmpty)
            'notifTitle': notifTitle.trim(),
          if (notifBody != null && notifBody.trim().isNotEmpty)
            'notifBody': notifBody.trim(),
        },
      );
    } catch (_) {
      return null;
    }
  }

  static Future<String?> listenForSpeech({
    String prompt = 'Speak your goal or plan',
  }) async {
    try {
      final text = await _channel.invokeMethod<String>(
        'listenForSpeech',
        {'prompt': prompt},
      );
      final cleaned = text?.trim();
      return (cleaned == null || cleaned.isEmpty) ? null : cleaned;
    } on PlatformException catch (e) {
      if (e.code == 'SPEECH_UNAVAILABLE') {
        rethrow;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  static Future<String> startVoiceRecording() async {
    try {
      final res = await _channel.invokeMethod<String>('startVoiceRecording');
      return res ?? 'error';
    } catch (_) {
      return 'error';
    }
  }

  static Future<String?> stopVoiceRecording() async {
    try {
      return await _channel.invokeMethod<String>('stopVoiceRecording');
    } catch (_) {
      return null;
    }
  }

  static Future<void> cancelVoiceRecording() async {
    try {
      await _channel.invokeMethod('cancelVoiceRecording');
    } catch (_) {}
  }

  static Future<int> getVoiceAmplitude() async {
    try {
      final amp = await _channel.invokeMethod<int>('getVoiceAmplitude');
      return amp ?? 0;
    } catch (_) {
      return 0;
    }
  }

  static Future<String> getAppVersion() async {
    try {
      final v = await _channel.invokeMethod<String>('getAppVersion');
      if (v != null && v.trim().isNotEmpty) return v.trim();
      return '1.4.3';
    } catch (_) {
      return '1.4.3';
    }
  }

  static Future<Map<String, String>?> consumePendingLaunchAction() async {
    try {
      final res = await _channel
          .invokeMethod<Map<dynamic, dynamic>>('consumePendingLaunchAction');
      if (res == null) return null;
      return res.map((k, v) => MapEntry(k.toString(), v.toString()));
    } catch (_) {
      return null;
    }
  }
}
