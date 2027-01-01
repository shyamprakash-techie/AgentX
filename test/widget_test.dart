import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:agentx/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('agentx/platform');

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'loadState') return null;
      if (call.method == 'sharePdfReport') return 'AgentX_Report.pdf';
      return true;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  testWidgets('AgentX onboarding, greeting, and divided Execute flow', (tester) async {
    await tester.pumpWidget(const AgentXApp());
    await tester.pumpAndSettle();

    // First-run name onboarding
    expect(find.text('Welcome to AgentX'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Shyam');
    await tester.pump();
    await tester.tap(find.text('Get Started'));
    await tester.pumpAndSettle();

    // Personalized greeting on Missions tab
    expect(find.text('Hey Shyam'), findsOneWidget);
    expect(find.text('These are your missions'), findsOneWidget);
    expect(find.text('Python Exam Prep'), findsOneWidget);

    // Go to Execute -> Checklist division
    await tester.tap(find.text('Execute'));
    await tester.pumpAndSettle();
    expect(find.text('Checklist'), findsOneWidget);
    expect(find.text('Plan & Tools'), findsOneWidget);
    expect(find.text('Report'), findsOneWidget);
    expect(find.text('PENDING (4)'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('COMPLETED (2)'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('COMPLETED (2)'), findsOneWidget);

    // Switch to Plan & Tools division
    await tester.tap(find.text('Plan & Tools'));
    await tester.pumpAndSettle();
    expect(find.text('AGENTX EXECUTION LOOP'), findsOneWidget);
    expect(find.text('Revise Plan'), findsOneWidget);

    // Switch to Report division
    await tester.tap(find.text('Report').first);
    await tester.pumpAndSettle();
    expect(find.text('Export PDF'), findsOneWidget);
  });
}
