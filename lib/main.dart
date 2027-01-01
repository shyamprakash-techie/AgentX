import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/home_shell.dart';
import 'theme.dart';

final ValueNotifier<bool> agentXDarkMode = ValueNotifier<bool>(true);

void applySystemBarStyle(bool isDark) {
  AgentXColors.isDark = isDark;
  SystemChrome.setSystemUIOverlayStyle(
    SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      systemNavigationBarColor: AgentXColors.navBar,
      systemNavigationBarIconBrightness:
          isDark ? Brightness.light : Brightness.dark,
    ),
  );
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  applySystemBarStyle(true);
  runApp(const AgentXApp());
}

class AgentXApp extends StatelessWidget {
  const AgentXApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: agentXDarkMode,
      builder: (context, isDark, _) {
        applySystemBarStyle(isDark);
        return MaterialApp(
          title: 'AgentX',
          debugShowCheckedModeBanner: false,
          theme: buildAgentXTheme(isDark: isDark),
          home: const HomeShell(),
        );
      },
    );
  }
}
