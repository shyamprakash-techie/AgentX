import 'package:flutter/material.dart';

import '../platform_bridge.dart';
import '../theme.dart';
import '../widgets/components.dart';

/// Minimal full-screen About page opened by tapping the AgentX logo in the header.
class AboutAgentXPage extends StatefulWidget {
  final VoidCallback onOpenHelp;

  const AboutAgentXPage({
    super.key,
    required this.onOpenHelp,
  });

  @override
  State<AboutAgentXPage> createState() => _AboutAgentXPageState();
}

class _AboutAgentXPageState extends State<AboutAgentXPage> {
  String _version = '';

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    final v = await PlatformBridge.getAppVersion();
    if (mounted) {
      setState(() => _version = v);
    }
  }

  Widget _factRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 82,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AgentXColors.textMuted,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AgentXColors.textPrimary,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AgentXColors.canvas,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Back',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(
                      Icons.arrow_back_rounded,
                      color: AgentXColors.textPrimary,
                    ),
                  ),
                  const Spacer(),
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(28, 8, 28, 28),
                  child: FadeSlideIn(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const AgentXLogo(size: 76),
                        const SizedBox(height: 18),
                        Text(
                          'AgentX',
                          style: TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.8,
                            color: AgentXColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AgentXColors.card,
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(color: AgentXColors.border),
                          ),
                          child: Text(
                            _version.isEmpty ? 'Android App' : 'v$_version',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: AgentXColors.cyan,
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          'AgentX turns any goal into a structured, step-by-step mission — with detailed action guides, hands-free voice control, exact reminders, home-screen widgets, and private local backups.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.55,
                            color: AgentXColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 28),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AgentXColors.card,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: AgentXColors.border),
                          ),
                          child: Column(
                            children: [
                              _factRow('AI Engine', 'Gemini 3.5 Flash-Lite (your key)'),
                              Divider(
                                height: 1,
                                color: AgentXColors.border,
                              ),
                              _factRow('Privacy', 'Local-first · Zero ads'),
                              Divider(
                                height: 1,
                                color: AgentXColors.border,
                              ),
                              _factRow('Cost', 'Free · No in-app credits'),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            TextButton.icon(
                              onPressed: () {
                                Navigator.of(context).pop();
                                widget.onOpenHelp();
                              },
                              icon: Icon(
                                Icons.help_outline_rounded,
                                size: 17,
                                color: AgentXColors.cyan,
                              ),
                              label: Text(
                                'Help',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AgentXColors.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            TextButton.icon(
                              onPressed: () => PlatformBridge.openUrl(
                                'https://github.com/shyamprakash-techie/AgentX',
                              ),
                              icon: Icon(
                                Icons.open_in_new_rounded,
                                size: 16,
                                color: AgentXColors.textMuted,
                              ),
                              label: Text(
                                'GitHub',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AgentXColors.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
