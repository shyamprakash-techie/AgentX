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
      return true;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  testWidgets('AgentX app boots and displays brand header', (tester) async {
    await tester.pumpWidget(const AgentXApp());
    await tester.pumpAndSettle();

    expect(find.text('AgentX'), findsWidgets);
    expect(find.text('Python Exam Prep Sprint'), findsWidgets);

    // Navigate to Execute tab
    await tester.tap(find.text('Execute'));
    await tester.pumpAndSettle();
    expect(find.text('TASK PIPELINE'), findsOneWidget);
    expect(find.text('Build 3-Day Python Study Schedule'), findsOneWidget);
  });
}
