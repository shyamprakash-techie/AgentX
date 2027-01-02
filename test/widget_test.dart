import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:agentx/engine.dart';
import 'package:agentx/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('agentx/platform');
  String? savedJson;
  String? localBackupJson;
  bool permRequested = false;

  Future<void> settle(WidgetTester tester, {int ticks = 8}) async {
    await tester.pump();
    for (var i = 0; i < ticks; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  setUp(() {
    savedJson = null;
    localBackupJson = null;
    permRequested = false;
    agentXTheme.value = 'dark';
    agentXDarkMode.value = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'loadState') return savedJson;
      if (call.method == 'saveState') {
        final args = call.arguments as Map<dynamic, dynamic>;
        savedJson = args['data'] as String?;
        return true;
      }
      if (call.method == 'checkLocalBackup') return localBackupJson;
      if (call.method == 'setAutoBackupEnabled') return true;
      if (call.method == 'getLastBackupLabel') return '';
      if (call.method == 'saveBackup') return 'Downloads/AgentX/agentx_backup.json';
      if (call.method == 'shareBackupToDrive') return 'drive';
      if (call.method == 'sharePdfReport') return 'AgentX_Report.pdf';
      if (call.method == 'scheduleTaskNotification') return 'exact';
      if (call.method == 'cancelTaskNotification') return true;
      if (call.method == 'requestNotificationPermission') {
        permRequested = true;
        return 'granted';
      }
      if (call.method == 'sendTestNotification') return 'sent';
      if (call.method == 'startVoiceRecording') return 'started';
      if (call.method == 'stopVoiceRecording') return null;
      if (call.method == 'cancelVoiceRecording') return true;
      if (call.method == 'getVoiceAmplitude') return 0;
      if (call.method == 'getAppVersion') return '1.4.3';
      if (call.method == 'consumePendingLaunchAction') return null;
      if (call.method == 'listenForSpeech') {
        return 'Prepare for DBMS exam in 5 days 2 hours daily beginner';
      }
      return true;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  testWidgets('Fresh start, notification dialog, voice orb, swipes, help, 4 themes & neat settings', (tester) async {
    await tester.pumpWidget(const AgentXApp());
    await settle(tester);

    // First-run name onboarding includes optional focus chips & Restore Backup button
    expect(find.text('Welcome to AgentX'), findsOneWidget);
    expect(find.text('Your focus (optional)'), findsOneWidget);
    expect(find.text('Already used AgentX? Restore Backup'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Shyam');
    await tester.pump();
    await tester.tap(find.text('Student'));
    await tester.pump();
    await tester.tap(find.text('Get Started'));
    await settle(tester);

    // First-run notification permission dialog box
    expect(find.text('Enable Task Reminders?'), findsOneWidget);
    await tester.tap(find.text('Allow Notifications'));
    await settle(tester);
    expect(permRequested, isTrue);

    // Completely clean start — NO preloaded Python Exam Prep demo mission
    expect(find.text('Hey Shyam'), findsOneWidget);
    expect(find.text('These are your missions'), findsOneWidget);
    expect(find.text('Python Exam Prep'), findsNothing);
    expect(find.text('No missions yet'), findsOneWidget);

    // Tapping top AgentX logo opens minimal full-screen About page
    await tester.tap(find.byTooltip('About AgentX'));
    await settle(tester);
    expect(find.text('AgentX'), findsOneWidget);
    expect(find.text('v1.4.3'), findsOneWidget);
    expect(find.textContaining('turns any goal into a structured'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await settle(tester);
    expect(find.text('Hey Shyam'), findsOneWidget);

    // Top-right Help Assistant button opens enhanced interactive Q&A sheet
    await tester.tap(find.byTooltip('App help assistant'));
    await settle(tester);
    expect(find.text('AgentX Help Assistant'), findsOneWidget);
    expect(find.text('Set up'), findsOneWidget);
    await tester.tap(find.text('API key setup'));
    await settle(tester);
    await tester.drag(find.byType(ListView).last, const Offset(0, -300));
    await settle(tester);
    expect(find.textContaining('Step-by-step AI Key setup'), findsOneWidget);
    await tester.tap(find.text('Home widgets'));
    await settle(tester);
    await tester.drag(find.byType(ListView).last, const Offset(0, -400));
    await settle(tester);
    expect(find.textContaining('AgentX Mission Tasks'), findsOneWidget);
    await tester.drag(find.text('Home widgets').first, const Offset(-420, 0));
    await settle(tester);
    await tester.tap(find.text('Swipe gestures'));
    await settle(tester);
    await tester.drag(find.byType(ListView).last, const Offset(0, -500));
    await settle(tester);
    expect(find.textContaining('swipe RIGHT on any task'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await settle(tester);

    // Streamlined New Goal sheet opens cleanly without Error recovery demo and builds a mission
    await tester.tap(find.text('New Goal'));
    await settle(tester);
    expect(find.text('Build My Plan'), findsOneWidget);
    expect(find.textContaining('Personalize plan'), findsOneWidget);
    expect(find.text('Error recovery demo'), findsNothing);
    await tester.tap(find.text('Exam prep'));
    await settle(tester);
    await tester.tap(find.text('Build My Plan'));
    await settle(tester);
    expect(find.text('Execute'), findsOneWidget);
    expect(find.text('PENDING (5)'), findsOneWidget);

    // Tapping Voice Orb without an API key prompts to add AI key (NO Google Speech Services popup)
    await tester.tap(find.byTooltip('Voice command'));
    await settle(tester);
    expect(find.text('Get your Gemini API key'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);

    // Visible bell icon button on task row opens reminder sheet
    expect(find.byTooltip('Set reminder').first, findsOneWidget);

    // Tapping a task opens detailed Action Guide & Resources card
    await tester.tap(find.byType(Dismissible).first);
    await settle(tester);
    expect(find.text('Action Guide & Resources'), findsOneWidget);
    expect(find.textContaining('WHAT TO DO'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await settle(tester);

    // Swipe right on first task marks it completed
    await tester.drag(find.byType(Dismissible).first, const Offset(420, 0));
    await settle(tester);
    expect(find.text('PENDING (4)'), findsOneWidget);

    // Swipe left deletes IMMEDIATELY with NO confirmation dialog + Undo snackbar
    await tester.drag(find.byType(Dismissible).first, const Offset(-420, 0));
    await settle(tester);
    expect(find.text('Delete task?'), findsNothing);
    expect(find.text('PENDING (3)'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await settle(tester);
    expect(find.text('PENDING (4)'), findsOneWidget);

    // Long press STILL opens confirmation dialog
    await tester.longPress(find.byType(Dismissible).first);
    await settle(tester);
    expect(find.text('Delete task?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);

    // Scroll down to confirm completed section shows COMPLETED (1)
    await tester.drag(find.byKey(const ValueKey('exec-checklist')), const Offset(0, -400));
    await settle(tester);
    expect(find.text('COMPLETED (1)'), findsOneWidget);
    await tester.drag(find.byKey(const ValueKey('exec-checklist')), const Offset(0, 400));
    await settle(tester);

    // Activity tab renders Productivity Insights without border paint errors
    await tester.tap(find.text('Activity'));
    await settle(tester);
    expect(find.text('Productivity Insights'), findsOneWidget);
    expect(find.text('PEAK WINDOW'), findsOneWidget);
    expect(find.text('STRONGEST TYPE'), findsOneWidget);

    // Jump to redesigned Settings tab
    await tester.tap(find.text('Settings'));
    await settle(tester);
    expect(find.text('APPEARANCE'), findsOneWidget);
    expect(find.text('GENERAL'), findsOneWidget);
    expect(find.text('Dark'), findsOneWidget);
    expect(find.text('Light'), findsOneWidget);
    expect(find.text('Royal'), findsOneWidget);
    expect(find.text('Frost'), findsOneWidget);
    expect(find.text('Graphite'), findsNothing);
    expect(find.text('Dusk'), findsNothing);

    // Cycle through all 4 matte themes (2 dark + 2 light) smoothly
    await tester.tap(find.text('Light'));
    await settle(tester);
    expect(agentXTheme.value, 'light');
    expect(agentXDarkMode.value, isFalse);

    await tester.tap(find.text('Royal'));
    await settle(tester);
    expect(agentXTheme.value, 'royal_dark');
    expect(agentXDarkMode.value, isTrue);

    await tester.tap(find.text('Frost'));
    await settle(tester);
    expect(agentXTheme.value, 'royal_light');
    expect(agentXDarkMode.value, isFalse);

    await tester.tap(find.text('Dark'));
    await settle(tester);
    expect(agentXTheme.value, 'dark');
    expect(agentXDarkMode.value, isTrue);

    // Your Focus inside General card shows selected category & lets existing users change it
    expect(find.text('Your Focus'), findsOneWidget);
    expect(find.text('Student'), findsOneWidget);
    await tester.tap(find.text('Your Focus'));
    await settle(tester);
    await tester.tap(find.text('Traveler'));
    await settle(tester);
    expect(find.text('Traveler'), findsOneWidget);

    // Notifications inside General card (Test Alert removed cleanly)
    expect(find.text('Notifications'), findsOneWidget);
    expect(find.text('Allow Alerts'), findsOneWidget);
    expect(find.text('Test Alert'), findsNothing);
    expect(find.text('Allow Exact-Time Alarms'), findsOneWidget);

    // Backup & Restore section
    await tester.scrollUntilVisible(
      find.text('BACKUP & RESTORE'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    await Scrollable.ensureVisible(
      tester.element(find.text('BACKUP & RESTORE')),
      alignment: 0.1,
    );
    await settle(tester);
    expect(find.text('BACKUP & RESTORE'), findsOneWidget);
    expect(find.text('Auto-backup (every change & hourly)'), findsOneWidget);
    expect(find.text('Save Backup'), findsOneWidget);
    expect(find.text('Restore'), findsOneWidget);
    expect(find.text('Save to Google Drive'), findsOneWidget);

    // Support & Data section has collapsible Built-in Tools
    await tester.scrollUntilVisible(
      find.text('Built-in Tools'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    await settle(tester);
    expect(find.text('SUPPORT & DATA'), findsOneWidget);
    expect(find.text('Built-in Tools'), findsOneWidget);

    // Scroll back up to AI Planner and open AI Key dialog
    await tester.drag(find.byType(ListView).last, const Offset(0, 600));
    await settle(tester);
    await tester.tap(find.text('Add AI Key'));
    await settle(tester);
    expect(find.text('Get your Gemini API key'), findsOneWidget);

    // Flush debounced auto-backup timer before test completes
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('Fresh reinstall detects local backup before name prompt and restores everything', (tester) async {
    final sampleMission = await AgentXEngine.createMission(
      goal: 'Plan Goa trip in 3 days',
      horizonDays: 3,
    );
    localBackupJson = jsonEncode({
      'format': 'agentx-backup-v1',
      'exportedAt': '2027-01-01T10:00:00Z',
      'userName': 'Shyam',
      'themeMode': 'light',
      'autoDailyBackup': true,
      'hasSeededDemo': true,
      'selectedMissionId': sampleMission.id,
      'missions': [sampleMission.toJson()],
      'checklistState': {},
      'quizAnswers': {},
    });

    await tester.pumpWidget(const AgentXApp());
    await settle(tester);

    // Backup Found appears FIRST — NEVER asks for name first
    expect(find.text('Backup Found'), findsOneWidget);
    expect(find.text('Welcome to AgentX'), findsNothing);
    expect(find.text('Shyam'), findsOneWidget);
    expect(find.textContaining('1 mission saved'), findsOneWidget);

    // Tap Restore My Data → restores name, theme, and missions seamlessly
    await tester.tap(find.text('Restore My Data'));
    await settle(tester);

    // Dismiss optional notification prompt if shown
    if (find.text('Enable Task Reminders?').evaluate().isNotEmpty) {
      await tester.tap(find.text('Not Now'));
      await settle(tester);
    }

    expect(find.text('Hey Shyam'), findsOneWidget);
    expect(find.text(sampleMission.title), findsAtLeastNWidgets(1));
    expect(agentXTheme.value, 'light');
    expect(agentXDarkMode.value, isFalse);
  });

  test('Professional reminder copy, voice goal parser & command router', () async {
    final copy = await AgentXEngine.generateCustomReminderCopy(
      userName: 'Shyam',
      missionTitle: 'DBMS Prep',
      taskTitle: 'Solve normalization quiz',
    );
    expect(copy.title, isNotEmpty);
    expect(copy.body, contains('Shyam'));
    expect(copy.body.toLowerCase(), isNot(contains('gemini')));

    final parsed = AgentXEngine.parseVoiceGoal(
      'Study DBMS exam in 5 days for 2 hours daily as a beginner',
    );
    expect(parsed.horizonDays, 5);
    expect(parsed.dailyMinutes, 120);
    expect(parsed.skillLevel, 'Beginner');
    expect(parsed.focusStyle, 'Exam Prep');

    expect((await AgentXEngine.interpretVoiceCommand('Switch to light mode')).action, 'switch_theme');
    expect((await AgentXEngine.interpretVoiceCommand('change to light')).target, 'light');
    expect((await AgentXEngine.interpretVoiceCommand('change to light')).action, 'switch_theme');
    expect((await AgentXEngine.interpretVoiceCommand('Switch to royal')).target, 'royal_dark');
    expect((await AgentXEngine.interpretVoiceCommand('Switch to frost')).target, 'royal_light');
    expect((await AgentXEngine.interpretVoiceCommand('settings')).action, 'navigate_tab');
    expect((await AgentXEngine.interpretVoiceCommand('checklist')).action, 'execute_section');
    expect((await AgentXEngine.interpretVoiceCommand('report')).action, 'execute_section');
    expect((await AgentXEngine.interpretVoiceCommand('go back')).action, 'navigate_tab');
    expect((await AgentXEngine.interpretVoiceCommand('Book a flight to Goa in 3 days')).action, 'create_mission');
    expect((await AgentXEngine.interpretVoiceCommand('Add task revise SQL joins')).action, 'add_task');
    expect((await AgentXEngine.interpretVoiceCommand('Mark task 1 done')).action, 'complete_task');
    expect((await AgentXEngine.interpretVoiceCommand('Save backup to Google Drive')).action, 'backup_drive');
    expect((await AgentXEngine.interpretVoiceCommand('Remind me about quiz in 2 hours')).offsetMinutes, 120);
    expect((await AgentXEngine.interpretVoiceCommand('Remind me about flights in 1 minute')).offsetMinutes, 1);
    expect((await AgentXEngine.interpretVoiceCommand('Open help')).action, 'open_help');
    expect((await AgentXEngine.interpretVoiceCommand('Run all pending')).action, 'run_all_pending');
    expect((await AgentXEngine.interpretVoiceCommand('Open Goa mission')).action, 'switch_mission');
    expect((await AgentXEngine.interpretVoiceCommand('Show plan and tools')).action, 'execute_section');
    expect((await AgentXEngine.interpretVoiceCommand('Turn off auto backup')).action, 'toggle_auto_backup');
    expect((await AgentXEngine.interpretVoiceCommand('Call me Rahul')).action, 'rename_user');
    expect((await AgentXEngine.interpretVoiceCommand('Add task 2 to calendar')).action, 'add_to_calendar');
    expect((await AgentXEngine.interpretVoiceCommand('Open API key')).action, 'open_api_key');

    // Multi-step chained commands execute sequentially
    final chain = await AgentXEngine.interpretVoiceCommands(
      'Add task pack charger and switch to light mode and remind me about charger in 30 minutes',
    );
    expect(chain.length, 3);
    expect(chain[0].action, 'add_task');
    expect(chain[1].action, 'switch_theme');
    expect(chain[1].target, 'light');
    expect(chain[2].action, 'set_reminder');
    expect(chain[2].offsetMinutes, 30);

    // Normal compound goal stays ONE create_mission
    final singleGoal = await AgentXEngine.interpretVoiceCommands(
      'Learn Python and SQL in 5 days',
    );
    expect(singleGoal.length, 1);
    expect(singleGoal.first.action, 'create_mission');
  });
}
