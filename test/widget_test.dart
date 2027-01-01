import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:agentx/engine.dart';
import 'package:agentx/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('agentx/platform');
  String? savedJson;
  bool permRequested = false;

  setUp(() {
    savedJson = null;
    permRequested = false;
    agentXDarkMode.value = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'loadState') return savedJson;
      if (call.method == 'saveState') {
        final args = call.arguments as Map<dynamic, dynamic>;
        savedJson = args['data'] as String?;
        return true;
      }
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

  testWidgets('Fresh start, notification dialog, voice, swipes, help, Drive & settings', (tester) async {
    await tester.pumpWidget(const AgentXApp());
    await tester.pumpAndSettle();

    // First-run name onboarding
    expect(find.text('Welcome to AgentX'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Shyam');
    await tester.pump();
    await tester.tap(find.text('Get Started'));
    await tester.pumpAndSettle();

    // First-run notification permission dialog box
    expect(find.text('Enable Task Reminders?'), findsOneWidget);
    await tester.tap(find.text('Allow Notifications'));
    await tester.pumpAndSettle();
    expect(permRequested, isTrue);

    // Completely clean start — NO preloaded Python Exam Prep demo mission
    expect(find.text('Hey Shyam'), findsOneWidget);
    expect(find.text('These are your missions'), findsOneWidget);
    expect(find.text('Python Exam Prep'), findsNothing);
    expect(find.text('No missions yet'), findsOneWidget);

    // Top-right Help Assistant button opens interactive Q&A sheet
    await tester.tap(find.byTooltip('App help assistant'));
    await tester.pumpAndSettle();
    expect(find.text('AgentX Help Assistant'), findsOneWidget);
    await tester.tap(find.text('Swipe gestures'));
    await tester.pumpAndSettle();
    expect(find.textContaining('swipe RIGHT on any task'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    // Automated Voice Command button creates mission directly when given a goal
    await tester.tap(find.byTooltip('Voice command'));
    await tester.pumpAndSettle();
    expect(find.text('Execute'), findsOneWidget);
    expect(find.text('PENDING (5)'), findsOneWidget);

    // Visible bell icon button on task row opens reminder sheet
    expect(find.byTooltip('Set reminder').first, findsOneWidget);

    // Tapping a task opens detailed Action Guide & Resources card
    await tester.tap(find.byType(Dismissible).first);
    await tester.pumpAndSettle();
    expect(find.text('Action Guide & Resources'), findsOneWidget);
    expect(find.textContaining('WHAT TO DO'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    // Swipe right on first task marks it completed
    await tester.drag(find.byType(Dismissible).first, const Offset(420, 0));
    await tester.pumpAndSettle();
    expect(find.text('PENDING (4)'), findsOneWidget);

    // Swipe left deletes IMMEDIATELY with NO confirmation dialog + Undo snackbar
    await tester.drag(find.byType(Dismissible).first, const Offset(-420, 0));
    await tester.pumpAndSettle();
    expect(find.text('Delete task?'), findsNothing);
    expect(find.text('PENDING (3)'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('PENDING (4)'), findsOneWidget);

    // Long press STILL opens confirmation dialog
    await tester.longPress(find.byType(Dismissible).first);
    await tester.pumpAndSettle();
    expect(find.text('Delete task?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // Scroll down to confirm completed section shows COMPLETED (1)
    await tester.drag(find.byKey(const ValueKey('exec-checklist')), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(find.text('COMPLETED (1)'), findsOneWidget);
    await tester.drag(find.byKey(const ValueKey('exec-checklist')), const Offset(0, 400));
    await tester.pumpAndSettle();

    // Activity tab renders Productivity Insights without border paint errors
    await tester.tap(find.text('Activity'));
    await tester.pumpAndSettle();
    expect(find.text('Productivity Insights'), findsOneWidget);
    expect(find.text('PEAK WINDOW'), findsOneWidget);
    expect(find.text('STRONGEST TYPE'), findsOneWidget);

    // Jump to Settings tab
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('Dark'), findsOneWidget);
    expect(find.text('Light'), findsOneWidget);
    expect(find.text('Backup & Restore'), findsOneWidget);
    expect(find.text('Daily auto-backup'), findsOneWidget);
    expect(find.text('Save Backup'), findsOneWidget);
    expect(find.text('Restore'), findsOneWidget);
    expect(find.text('Save to Google Drive'), findsOneWidget);

    // Toggle to Light mode and back
    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(agentXDarkMode.value, isFalse);

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(agentXDarkMode.value, isTrue);

    // Notifications card (Test Alert removed cleanly)
    await tester.scrollUntilVisible(
      find.text('Notifications'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Allow Alerts'), findsOneWidget);
    expect(find.text('Test Alert'), findsNothing);
    expect(find.text('Allow Exact-Time Alarms'), findsOneWidget);

    // Scroll Settings so Add AI Key is centered in viewport, then open AI Key dialog
    await tester.scrollUntilVisible(
      find.text('Add AI Key'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    await Scrollable.ensureVisible(
      tester.element(find.text('Add AI Key').last),
      alignment: 0.5,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add AI Key').last);
    await tester.pumpAndSettle();
    expect(find.text('Get your Gemini API key'), findsOneWidget);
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
    expect((await AgentXEngine.interpretVoiceCommand('Add task revise SQL joins')).action, 'add_task');
    expect((await AgentXEngine.interpretVoiceCommand('Mark task 1 done')).action, 'complete_task');
    expect((await AgentXEngine.interpretVoiceCommand('Save backup to Google Drive')).action, 'backup_drive');
    expect((await AgentXEngine.interpretVoiceCommand('Remind me about quiz in 2 hours')).offsetMinutes, 120);
    expect((await AgentXEngine.interpretVoiceCommand('Open help')).action, 'open_help');
  });
}
