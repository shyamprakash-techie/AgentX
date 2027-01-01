import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:agentx/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('agentx/platform');

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'loadState') return null;
      return true;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  testWidgets('AgentX v1.1 divided Execute checklist works cleanly', (tester) async {
    await tester.pumpWidget(const AgentXApp());
    await tester.pumpAndSettle();

    expect(find.text('AgentX'), findsOneWidget);
    expect(find.text('Python Exam Prep'), findsOneWidget);

    // Go to Execute -> Checklist division
    await tester.tap(find.text('Execute'));
    await tester.pumpAndSettle();
    expect(find.text('Checklist'), findsOneWidget);
    expect(find.text('Plan & Tools'), findsOneWidget);
    expect(find.text('Report'), findsOneWidget);
    expect(find.text('PENDING (4)'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('COMPLETED (2)'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('COMPLETED (2)'), findsOneWidget);

    // Switch to Plan & Tools division
    await tester.tap(find.text('Plan & Tools'));
    await tester.pumpAndSettle();
    expect(find.text('AGENTX EXECUTION LOOP'), findsOneWidget);
    expect(find.text('Revise Plan'), findsOneWidget);

    // Switch to Report division
    await tester.tap(find.text('Report').first);
    await tester.pumpAndSettle();
    expect(find.text('Share Report'), findsOneWidget);
  });
}
