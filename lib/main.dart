import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/home_shell.dart';
import 'theme.dart';

final ValueNotifier<String> agentXTheme = ValueNotifier<String>('dark');
final ValueNotifier<bool> agentXDarkMode = ValueNotifier<bool>(true);

void applySystemBarStyle(String themeId) {
  final preset = resolveAgentXTheme(themeId);
  AgentXColors.current = preset;
  agentXDarkMode.value = preset.isDark;
  SystemChrome.setSystemUIOverlayStyle(
    SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness:
          preset.isDark ? Brightness.light : Brightness.dark,
      systemNavigationBarColor: preset.navBar,
      systemNavigationBarIconBrightness:
          preset.isDark ? Brightness.light : Brightness.dark,
    ),
  );
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  applySystemBarStyle('dark');
  runApp(const AgentXApp());
}

class AgentXApp extends StatelessWidget {
  const AgentXApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: agentXTheme,
      builder: (context, themeId, _) {
        applySystemBarStyle(themeId);
        return MaterialApp(
          title: 'AgentX',
          debugShowCheckedModeBanner: false,
          theme: buildAgentXTheme(themeId: themeId),
          home: const HomeShell(),
        );
      },
    );
  }
}
