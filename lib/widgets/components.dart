import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../models.dart';
import '../platform_bridge.dart';
import '../theme.dart';

class AgentXLogo extends StatelessWidget {
  final double size;
  const AgentXLogo({super.key, this.size = 38});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AgentXColors.logoTileBg,
        borderRadius: BorderRadius.circular(size * 0.28),
        border: Border.all(
          color: AgentXColors.logoTileBorder,
          width: 1.2,
        ),
      ),
      padding: EdgeInsets.all(size * 0.22),
      child: CustomPaint(
        painter: _AgentXMarkPainter(AgentXColors.isDark),
      ),
    );
  }
}

class _AgentXMarkPainter extends CustomPainter {
  final bool isDark;
  _AgentXMarkPainter(this.isDark);
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final strokeW = w * 0.22;

    final whiteStroke = Paint()
      ..color = AgentXColors.textPrimary
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeCap = StrokeCap.round;

    final emeraldStroke = Paint()
      ..shader = LinearGradient(
        begin: Alignment.bottomLeft,
        end: Alignment.topRight,
        colors: [AgentXColors.blue, AgentXColors.verified],
      ).createShader(Rect.fromLTWH(0, 0, w, h))
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeCap = StrokeCap.round;

    // Interlocked geometric X mark
    canvas.drawLine(Offset(w * 0.14, h * 0.14), Offset(w * 0.86, h * 0.86), whiteStroke);
    canvas.drawLine(Offset(w * 0.14, h * 0.86), Offset(w * 0.86, h * 0.14), emeraldStroke);

    // Subtle matte center node for crisp precision depth
    canvas.drawCircle(
      Offset(w * 0.5, h * 0.5),
      w * 0.145,
      Paint()..color = AgentXColors.logoTileBg,
    );
    canvas.drawCircle(
      Offset(w * 0.5, h * 0.5),
      w * 0.08,
      Paint()..color = AgentXColors.cyan,
    );
  }

  @override
  bool shouldRepaint(covariant _AgentXMarkPainter oldDelegate) => oldDelegate.isDark != isDark;
}

class StatusBadge extends StatelessWidget {
  final String status;
  const StatusBadge({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    Color fg;
    String label;
    switch (status) {
      case 'verified':
        fg = AgentXColors.verified;
        label = 'Done';
        break;
      case 'completed':
        fg = AgentXColors.verified;
        label = 'Completed';
        break;
      case 'failed':
      case 'attention':
        fg = AgentXColors.error;
        label = 'Needs Retry';
        break;
      case 'adapted':
        fg = AgentXColors.warn;
        label = 'Updated';
        break;
      case 'in_progress':
        fg = AgentXColors.cyan;
        label = 'In Progress';
        break;
      case 'next':
        fg = AgentXColors.cyan;
        label = 'Next';
        break;
      default:
        fg = AgentXColors.textSecondary;
        label = 'Ready';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
      decoration: BoxDecoration(
        color: fg.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: fg,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}

class ProgressRing extends StatelessWidget {
  final int percent;
  final double size;
  final Color? color;

  const ProgressRing({
    super.key,
    required this.percent,
    this.size = 76,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final activeColor =
        color ?? (percent == 100 ? AgentXColors.verified : AgentXColors.cyan);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: (percent / 100.0).clamp(0.0, 1.0)),
      duration: const Duration(milliseconds: 520),
      curve: Curves.easeOutCubic,
      builder: (context, animatedVal, _) {
        final shown = (animatedVal * 100).round();
        return SizedBox(
          width: size,
          height: size,
          child: CustomPaint(
            painter: _RingPainter(animatedVal, activeColor),
            child: Center(
              child: Text(
                '$shown%',
                style: TextStyle(
                  color: AgentXColors.textPrimary,
                  fontWeight: FontWeight.w800,
                  fontSize: size * 0.23,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class AnimatedProgressBar extends StatelessWidget {
  final double value;
  final double height;
  final Color? color;

  const AnimatedProgressBar({
    super.key,
    required this.value,
    this.height = 5,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final clamped = value.clamp(0.0, 1.0);
    return Container(
      height: height,
      width: double.infinity,
      decoration: BoxDecoration(
        color: AgentXColors.elevated,
        borderRadius: BorderRadius.circular(99),
      ),
      alignment: Alignment.centerLeft,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: clamped),
        duration: const Duration(milliseconds: 480),
        curve: Curves.easeOutCubic,
        builder: (context, v, _) {
          return FractionallySizedBox(
            widthFactor: v,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
          );
        },
      ),
    );
  }
}

class FadeSlideIn extends StatelessWidget {
  final Widget child;
  final int index;

  const FadeSlideIn({super.key, required this.child, this.index = 0});

  @override
  Widget build(BuildContext context) {
    final ms = 220 + (index.clamp(0, 6) * 45);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: ms),
      curve: Curves.easeOutCubic,
      builder: (context, v, c) => Opacity(
        opacity: v,
        child: Transform.translate(
          offset: Offset(0, (1 - v) * 10),
          child: c,
        ),
      ),
      child: child,
    );
  }
}

class _RingPainter extends CustomPainter {
  final double value;
  final Color color;
  _RingPainter(this.value, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.095;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - stroke) / 2;

    final trackPaint = Paint()
      ..color = AgentXColors.elevated
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, radius, trackPaint);

    final arcPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * value.clamp(0.0, 1.0),
      false,
      arcPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) =>
      oldDelegate.value != value || oldDelegate.color != color;
}

class ArtifactPanel extends StatelessWidget {
  final TaskArtifact artifact;
  final Map<String, bool> checklistState;
  final Map<String, int> quizAnswers;
  final void Function(String key, bool value) onToggleCheck;
  final void Function(String key, int optionIdx) onPickQuiz;
  final String keyPrefix;

  const ArtifactPanel({
    super.key,
    required this.artifact,
    required this.checklistState,
    required this.quizAnswers,
    required this.onToggleCheck,
    required this.onPickQuiz,
    required this.keyPrefix,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AgentXColors.canvas,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AgentXColors.borderSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  artifact.title,
                  style: TextStyle(
                    color: AgentXColors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (artifact.kind == 'notes')
                TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: AgentXColors.cyan,
                  ),
                  onPressed: () {
                    final pts =
                        (artifact.content['points'] as List<dynamic>? ?? []);
                    final code = artifact.content['code'] as String? ?? '';
                    final text = [
                      '# ${artifact.title}',
                      '',
                      ...pts.map((p) => '- $p'),
                      if (code.isNotEmpty) ...['', '```', code, '```'],
                    ].join('\n');
                    PlatformBridge.shareText(title: artifact.title, text: text);
                  },
                  icon: const Icon(Icons.share_rounded, size: 15),
                  label: const Text('Share', style: TextStyle(fontSize: 12)),
                ),
            ],
          ),
          const SizedBox(height: 10),
          _buildBody(context),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    switch (artifact.kind) {
      case 'schedule':
        final blocks = artifact.content['blocks'] as List<dynamic>? ?? [];
        return Column(
          children: blocks.map((raw) {
            final b = raw as Map;
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AgentXColors.card,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AgentXColors.borderSoft),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 98,
                    child: Text(
                      b['slot']?.toString() ?? '',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11.5,
                        color: AgentXColors.cyan,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      b['focus']?.toString() ?? '',
                      style: TextStyle(
                        fontSize: 13,
                        color: AgentXColors.textPrimary,
                        height: 1.35,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${b['min'] ?? 60}m',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11.5,
                      color: AgentXColors.textMuted,
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        );

      case 'notes':
        final pts = artifact.content['points'] as List<dynamic>? ?? [];
        final code = artifact.content['code'] as String? ?? '';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ...pts.map(
              (pt) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: CircleAvatar(
                        radius: 2.5,
                        backgroundColor: AgentXColors.cyan,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        pt.toString(),
                        style: TextStyle(
                          fontSize: 13.5,
                          color: AgentXColors.textSecondary,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (code.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AgentXColors.card,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AgentXColors.border),
                ),
                child: Text(
                  code,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    color: AgentXColors.textPrimary,
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ],
        );

      case 'checklist':
        final items = artifact.content['items'] as List<dynamic>? ?? [];
        return Column(
          children: List.generate(items.length, (idx) {
            final item = items[idx] as Map;
            final key = '$keyPrefix-chk-$idx';
            final checked = checklistState[key] ?? false;
            return InkWell(
              onTap: () => onToggleCheck(key, !checked),
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      checked
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 20,
                      color: checked
                          ? AgentXColors.verified
                          : AgentXColors.textMuted,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        item['text']?.toString() ?? '',
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.35,
                          decoration:
                              checked ? TextDecoration.lineThrough : null,
                          color: checked
                              ? AgentXColors.textMuted
                              : AgentXColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        );

      case 'reminder':
        final eventTitle =
            artifact.content['eventTitle']?.toString() ?? artifact.title;
        final whenLabel =
            artifact.content['whenLabel']?.toString() ?? 'Upcoming';
        final offsetHours = artifact.content['offsetHours'] as int? ?? 12;
        final durationMinutes =
            artifact.content['durationMinutes'] as int? ?? 45;
        final ics = artifact.content['ics']?.toString() ?? '';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              eventTitle,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AgentXColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              whenLabel,
              style: TextStyle(
                fontSize: 13,
                color: AgentXColors.textSecondary,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AgentXColors.cyan,
                      foregroundColor: AgentXColors.onAccent,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () => PlatformBridge.addToCalendar(
                      title: eventTitle,
                      description: 'Scheduled by AgentX.',
                      offsetHours: offsetHours,
                      durationMinutes: durationMinutes,
                    ),
                    icon: const Icon(Icons.event_available_rounded, size: 17),
                    label: const Text(
                      'Add to Calendar',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AgentXColors.textPrimary,
                    side: BorderSide(color: AgentXColors.border),
                    padding: const EdgeInsets.symmetric(
                        vertical: 12, horizontal: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () => PlatformBridge.shareText(
                    title: '$eventTitle (.ics)',
                    text: ics,
                  ),
                  child: const Icon(Icons.share_rounded, size: 18),
                ),
              ],
            ),
          ],
        );

      case 'quiz':
        final qs = artifact.content['questions'] as List<dynamic>? ?? [];
        return Column(
          children: List.generate(qs.length, (qi) {
            final q = qs[qi] as Map;
            final key = '$keyPrefix-q-$qi';
            final picked = quizAnswers[key];
            final answerIdx = q['answerIndex'] as int? ?? 0;
            final opts = q['options'] as List<dynamic>? ?? [];

            return Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AgentXColors.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AgentXColors.borderSoft),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Q${qi + 1}. ${q['prompt']}',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AgentXColors.textPrimary,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 10),
                  ...List.generate(opts.length, (oi) {
                    Color border = AgentXColors.borderSoft;
                    Color fg = AgentXColors.textSecondary;
                    Color bg = AgentXColors.canvas;
                    if (picked != null) {
                      if (oi == answerIdx) {
                        border = AgentXColors.verified;
                        fg = AgentXColors.verified;
                        bg = AgentXColors.verified.withValues(alpha: 0.12);
                      } else if (oi == picked) {
                        border = AgentXColors.error;
                        fg = AgentXColors.error;
                        bg = AgentXColors.error.withValues(alpha: 0.12);
                      }
                    }
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 7),
                      child: InkWell(
                        onTap: () => onPickQuiz(key, oi),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: bg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: border),
                          ),
                          child: Text(
                            opts[oi].toString(),
                            style: TextStyle(
                              fontSize: 13,
                              color: fg,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                  if (picked != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        '${picked == answerIdx ? "Correct — " : "Hint — "}${q['explanation']}',
                        style: TextStyle(
                          fontSize: 12,
                          color: AgentXColors.textSecondary,
                          height: 1.35,
                        ),
                      ),
                    ),
                ],
              ),
            );
          }),
        );

      default:
        final sections = artifact.content['sections'] as List<dynamic>? ?? [];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: sections
              .map(
                (s) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.check_circle_rounded,
                        size: 17,
                        color: AgentXColors.verified,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          s.toString(),
                          style: TextStyle(
                            fontSize: 13.5,
                            color: AgentXColors.textSecondary,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              )
              .toList(),
        );
    }
  }
}

/// Sleek matte-emerald animated full-screen loader with orbital arc,
/// pulsing halo, cycling action labels, and bouncing dots.
class AgentXLoadingOverlay extends StatefulWidget {
  final String? label;
  final bool showBackdrop;

  const AgentXLoadingOverlay({
    super.key,
    this.label,
    this.showBackdrop = true,
  });

  @override
  State<AgentXLoadingOverlay> createState() => _AgentXLoadingOverlayState();
}

class _AgentXLoadingOverlayState extends State<AgentXLoadingOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  static const _messages = [
    'Understanding your goal...',
    'Building your plan...',
    'Preparing your steps...',
    'Organizing your checklist...',
  ];

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final content = AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final t = _ctrl.value;
        final pulse = (math.sin(t * 2 * math.pi) + 1) / 2;
        final msgIndex = (t * _messages.length).floor() % _messages.length;
        final displayLabel = widget.label ?? _messages[msgIndex];

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 112,
              height: 112,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Expanding matte-emerald pulse ring
                  Container(
                    width: 72 + (pulse * 34),
                    height: 72 + (pulse * 34),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AgentXColors.cyan
                            .withValues(alpha: (1 - pulse) * 0.35),
                        width: 1.4,
                      ),
                    ),
                  ),
                  // Secondary soft halo
                  Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AgentXColors.cyan
                          .withValues(alpha: 0.06 + pulse * 0.06),
                    ),
                  ),
                  // Rotating dual orbital arc
                  Transform.rotate(
                    angle: t * 2 * math.pi,
                    child: CustomPaint(
                      size: const Size(84, 84),
                      painter: _OrbitalArcPainter(),
                    ),
                  ),
                  const AgentXLogo(size: 46),
                ],
              ),
            ),
            const SizedBox(height: 20),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 280),
              child: Text(
                displayLabel,
                key: ValueKey(displayLabel),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AgentXColors.textPrimary,
                  letterSpacing: -0.2,
                ),
              ),
            ),
            const SizedBox(height: 12),
            const AgentXPulseDots(size: 7),
          ],
        );
      },
    );

    if (!widget.showBackdrop) {
      return Center(child: content);
    }

    return Container(
      color: AgentXColors.canvas.withValues(alpha: 0.90),
      child: Center(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 36),
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 30),
          decoration: BoxDecoration(
            color: AgentXColors.card,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AgentXColors.border),
          ),
          child: content,
        ),
      ),
    );
  }
}

class _OrbitalArcPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 3;

    final track = Paint()
      ..color = AgentXColors.border
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    canvas.drawCircle(center, radius, track);

    final primaryArc = Paint()
      ..color = AgentXColors.cyan
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.8
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      math.pi * 0.65,
      false,
      primaryArc,
    );

    final secondaryArc = Paint()
      ..color = AgentXColors.verified.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      math.pi * 0.65,
      math.pi * 0.35,
      false,
      secondaryArc,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Compact 3-dot wave loader for buttons and inline status states.
class AgentXPulseDots extends StatefulWidget {
  final double size;
  final Color? color;

  const AgentXPulseDots({
    super.key,
    this.size = 6,
    this.color,
  });

  @override
  State<AgentXPulseDots> createState() => _AgentXPulseDotsState();
}

class _AgentXPulseDotsState extends State<AgentXPulseDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (i) {
            final phase = (_ctrl.value + i * 0.22) % 1.0;
            final wave = math.sin(phase * math.pi);
            final scale = 0.65 + wave * 0.45;
            final opacity = 0.32 + wave * 0.68;
            return Container(
              margin: EdgeInsets.symmetric(horizontal: widget.size * 0.45),
              width: widget.size * scale,
              height: widget.size * scale,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: (widget.color ?? AgentXColors.cyan).withValues(alpha: opacity),
              ),
            );
          }),
        );
      },
    );
  }
}

/// Animated matte-emerald acoustic orb button for AgentX full-app voice control.
/// Replaces the plain mic glyph with a living 5-bar waveform, rotating orbital
/// sweep arc, and breathing pulse ring that speeds up while actively listening.
class AgentXVoiceOrb extends StatefulWidget {
  final VoidCallback? onPressed;
  final bool isActive;
  final String tooltip;
  final double size;
  final double audioLevel; // 0.0..1.0 normalized live mic energy

  const AgentXVoiceOrb({
    super.key,
    required this.onPressed,
    this.isActive = false,
    this.tooltip = 'Voice command',
    this.size = 56,
    this.audioLevel = 0.0,
  });

  @override
  State<AgentXVoiceOrb> createState() => _AgentXVoiceOrbState();
}

class _AgentXVoiceOrbState extends State<AgentXVoiceOrb>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: widget.isActive ? 1400 : 2800),
    )..repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disable = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disable && _ctrl.isAnimating) {
      _ctrl.stop();
    } else if (!disable && !_ctrl.isAnimating) {
      _ctrl.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant AgentXVoiceOrb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive != widget.isActive) {
      _ctrl.duration = Duration(milliseconds: widget.isActive ? 1400 : 2800);
      final disable = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
      if (!disable && !_ctrl.isAnimating) _ctrl.repeat();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final outer = widget.size + 10;

    return Tooltip(
      message: widget.tooltip,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: widget.tooltip,
        child: GestureDetector(
          onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
          onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
          onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
          onTap: widget.onPressed,
          child: AnimatedScale(
            scale: _pressed
                ? 0.92
                : (widget.isActive
                    ? 1.04 + (widget.audioLevel.clamp(0.0, 1.0) * 0.09)
                    : 1.0),
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOutCubic,
            child: AnimatedBuilder(
              animation: _ctrl,
              builder: (context, _) {
                final t = _ctrl.value;
                final lvl = widget.audioLevel.clamp(0.0, 1.0);
                return SizedBox(
                  width: outer,
                  height: outer,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CustomPaint(
                        size: Size(outer, outer),
                        painter: _VoiceOrbPainter(
                          phase: t,
                          isActive: widget.isActive,
                          accent: AgentXColors.cyan,
                          secondary: AgentXColors.verified,
                          orbFill: widget.isActive
                              ? AgentXColors.cyan
                                  .withValues(alpha: 0.18 + (lvl * 0.14))
                              : AgentXColors.elevated,
                          borderColor: AgentXColors.border,
                        ),
                      ),
                      SizedBox(
                        width: widget.size * 0.50,
                        height: widget.size * 0.44,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: List.generate(5, (i) {
                            const weights = [0.48, 0.78, 1.0, 0.78, 0.48];
                            final offset = i * 0.16;
                            final wave = 0.5 +
                                0.5 * math.sin((t + offset) * 2 * math.pi);
                            final minH = widget.isActive
                                ? (0.26 + lvl * 0.28 * weights[i])
                                : 0.24;
                            final maxH = widget.isActive
                                ? (weights[i] * (0.62 + lvl * 0.38))
                                : weights[i] * 0.80;
                            final hFrac =
                                (minH + (maxH - minH) * wave).clamp(0.20, 1.0);
                            final barColor = (i == 2 || widget.isActive)
                                ? AgentXColors.cyan
                                : AgentXColors.verified
                                    .withValues(alpha: 0.85);
                            return AnimatedContainer(
                              duration: const Duration(milliseconds: 90),
                              width: 3.1,
                              height: (widget.size * 0.42) * hFrac,
                              decoration: BoxDecoration(
                                color: enabled
                                    ? barColor
                                    : AgentXColors.textMuted
                                        .withValues(alpha: 0.5),
                                borderRadius: BorderRadius.circular(99),
                              ),
                            );
                          }),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _VoiceOrbPainter extends CustomPainter {
  final double phase;
  final bool isActive;
  final Color accent;
  final Color secondary;
  final Color orbFill;
  final Color borderColor;

  _VoiceOrbPainter({
    required this.phase,
    required this.isActive,
    required this.accent,
    required this.secondary,
    required this.orbFill,
    required this.borderColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final baseR = (size.width - 10) / 2;

    final pulseR = baseR + (phase * 5.0);
    final pulseAlpha = (1.0 - phase) * (isActive ? 0.55 : 0.26);
    canvas.drawCircle(
      center,
      pulseR,
      Paint()
        ..color = accent.withValues(alpha: pulseAlpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = isActive ? 1.8 : 1.2,
    );

    canvas.drawCircle(
      center,
      baseR,
      Paint()..color = orbFill,
    );

    canvas.drawCircle(
      center,
      baseR,
      Paint()
        ..shader = RadialGradient(
          colors: [
            accent.withValues(alpha: isActive ? 0.22 : 0.11),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: center, radius: baseR)),
    );

    canvas.drawCircle(
      center,
      baseR,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    final rect = Rect.fromCircle(center: center, radius: baseR);
    final angle = phase * 2 * math.pi;

    canvas.drawArc(
      rect,
      angle,
      math.pi * (isActive ? 0.95 : 0.62),
      false,
      Paint()
        ..color = accent.withValues(alpha: isActive ? 0.95 : 0.78)
        ..style = PaintingStyle.stroke
        ..strokeWidth = isActive ? 2.4 : 1.9
        ..strokeCap = StrokeCap.round,
    );

    canvas.drawArc(
      rect,
      angle + math.pi,
      math.pi * (isActive ? 0.55 : 0.34),
      false,
      Paint()
        ..color = secondary.withValues(alpha: isActive ? 0.75 : 0.50)
        ..style = PaintingStyle.stroke
        ..strokeWidth = isActive ? 2.0 : 1.5
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _VoiceOrbPainter old) =>
      old.phase != phase ||
      old.isActive != isActive ||
      old.accent != accent ||
      old.orbFill != orbFill;
}

