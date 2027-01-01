import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:agentx/engine.dart';
import 'package:agentx/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('agentx/platform');
  String? savedJson;

  setUp(() {
    savedJson = null;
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
      if (call.method == 'sharePdfReport') return 'AgentX_Report.pdf';
      if (call.method == 'scheduleTaskNotification') return true;
      if (call.method == 'cancelTaskNotification') return true;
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

  testWidgets('Onboarding, insights, reminders, Dark/Light, backup & API key link', (tester) async {
    await tester.pumpWidget(const AgentXApp());
    await tester.pumpAndSettle();

    // First-run name onboarding
    expect(find.text('Welcome to AgentX'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Shyam');
    await tester.pump();
    await tester.tap(find.text('Get Started'));
    await tester.pumpAndSettle();

    expect(find.text('Hey Shyam'), findsOneWidget);
    expect(find.text('These are your missions'), findsOneWidget);

    // Automated Voice Goal capture button creates mission directly
    await tester.tap(find.byTooltip('Speak a goal'));
    await tester.pumpAndSettle();
    expect(find.text('Execute'), findsOneWidget);
    expect(find.text('PENDING (5)'), findsOneWidget);

    // Swipe right on first task marks it completed
    await tester.drag(find.byType(Dismissible).first, const Offset(420, 0));
    await tester.pumpAndSettle();
    expect(find.text('PENDING (4)'), findsOneWidget);

    // Swipe left on first pending task opens delete confirmation dialog
    await tester.drag(find.byType(Dismissible).first, const Offset(-420, 0));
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

    // Three-dots menu exposes Set reminder
    await tester.tap(find.byIcon(Icons.more_vert_rounded).first);
    await tester.pumpAndSettle();
    expect(find.text('Set reminder'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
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

    // Toggle to Light mode and back
    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(agentXDarkMode.value, isFalse);

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(agentXDarkMode.value, isTrue);

    // Scroll Settings so Add AI Key is centered in the viewport, then open AI Key dialog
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

  testWidgets('Deleted preloaded Python Exam Prep stays deleted after restart', (tester) async {
    await tester.pumpWidget(const AgentXApp());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Shyam');
    await tester.pump();
    await tester.tap(find.text('Get Started'));
    await tester.pumpAndSettle();
    expect(find.text('Python Exam Prep'), findsOneWidget);

    await tester.tap(find.text('Execute'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete Mission'));
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pumpWidget(const AgentXApp());
    await tester.pumpAndSettle();

    expect(find.text('Python Exam Prep'), findsNothing);
    expect(find.text('No missions yet'), findsOneWidget);
  });

  test('Professional reminder copy and voice goal parser', () async {
    final copy = await AgentXEngine.generateCustomReminderCopy(
      userName: 'Shyam',
      missionTitle: 'Python Exam Prep',
      taskTitle: 'Solve recursion quiz',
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
  });
}
