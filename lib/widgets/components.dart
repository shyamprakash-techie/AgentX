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
        borderRadius: BorderRadius.circular(size * 0.28),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AgentXColors.cyan, AgentXColors.blue],
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        'AX',
        style: TextStyle(
          color: const Color(0xFF06101F),
          fontSize: size * 0.42,
          fontWeight: FontWeight.w900,
          letterSpacing: -0.8,
        ),
      ),
    );
  }
}

class StatusBadge extends StatelessWidget {
  final String status;
  const StatusBadge({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    Color fg;
    switch (status) {
      case 'verified':
      case 'completed':
        fg = AgentXColors.verified;
        break;
      case 'failed':
      case 'attention':
        fg = AgentXColors.error;
        break;
      case 'adapted':
        fg = AgentXColors.warn;
        break;
      case 'in_progress':
        fg = AgentXColors.cyan;
        break;
      default:
        fg = AgentXColors.textSecondary;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: fg.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        status.replaceAll('_', ' ').toUpperCase(),
        style: TextStyle(
          color: fg,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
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
    final activeColor = color ?? (percent == 100 ? AgentXColors.verified : AgentXColors.cyan);
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RingPainter(percent / 100.0, activeColor),
        child: Center(
          child: Text(
            '$percent%',
            style: TextStyle(
              color: AgentXColors.textPrimary,
              fontWeight: FontWeight.w800,
              fontSize: size * 0.23,
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double value;
  final Color color;
  _RingPainter(this.value, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.1;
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

class LoopPipelineBar extends StatelessWidget {
  final String activeStage;
  final bool hasFailure;

  const LoopPipelineBar({
    super.key,
    required this.activeStage,
    required this.hasFailure,
  });

  static const _stages = [
    ('UNDERSTAND', '01'),
    ('PLAN', '02'),
    ('EXECUTE', '03'),
    ('VERIFY', '04'),
    ('ADAPT', '05'),
  ];

  @override
  Widget build(BuildContext context) {
    final activeIdx = activeStage == 'REPORT'
        ? _stages.length
        : _stages.indexWhere((s) => s.$1 == activeStage);

    return SizedBox(
      height: 58,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _stages.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, idx) {
          final stage = _stages[idx];
          final isCurrent = stage.$1 == activeStage;
          final isDone = activeIdx > idx;
          final isWarn = isCurrent && stage.$1 == 'ADAPT' && hasFailure;

          final borderColor = isWarn
              ? AgentXColors.warn
              : isCurrent
                  ? AgentXColors.cyan
                  : isDone
                      ? AgentXColors.verified.withValues(alpha: 0.45)
                      : AgentXColors.borderSoft;

          final bgColor = isWarn
              ? AgentXColors.warn.withValues(alpha: 0.14)
              : isCurrent
                  ? AgentXColors.elevated
                  : AgentXColors.card;

          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor, width: isCurrent ? 1.4 : 1),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  stage.$2,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: isCurrent ? AgentXColors.cyan : AgentXColors.textMuted,
                    fontFamily: 'monospace',
                  ),
                ),
                Text(
                  stage.$1,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                    color: AgentXColors.textPrimary,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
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
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF0B1427),
        borderRadius: BorderRadius.circular(14),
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
                  style: const TextStyle(
                    color: AgentXColors.cyan,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (artifact.kind == 'notes')
                TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: AgentXColors.textPrimary,
                  ),
                  onPressed: () {
                    final pts = (artifact.content['points'] as List<dynamic>? ?? []);
                    final code = artifact.content['code'] as String? ?? '';
                    final text = [
                      '# ${artifact.title}',
                      '',
                      ...pts.map((p) => '- $p'),
                      if (code.isNotEmpty) ...['', '```python', code, '```'],
                    ].join('\n');
                    PlatformBridge.shareText(title: artifact.title, text: text);
                  },
                  icon: const Icon(Icons.share_rounded, size: 15),
                  label: const Text('Share', style: TextStyle(fontSize: 12)),
                ),
            ],
          ),
          const SizedBox(height: 8),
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
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 96,
                    child: Text(
                      b['slot']?.toString() ?? '',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11.5,
                        color: AgentXColors.cyan,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      b['focus']?.toString() ?? '',
                      style: const TextStyle(fontSize: 12.5, color: AgentXColors.textPrimary),
                    ),
                  ),
                  Text(
                    '${b['min'] ?? 60}m',
                    style: const TextStyle(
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
                padding: const EdgeInsets.only(bottom: 5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('•  ', style: TextStyle(color: AgentXColors.cyan)),
                    Expanded(
                      child: Text(
                        pt.toString(),
                        style: const TextStyle(fontSize: 12.5, color: AgentXColors.textSecondary, height: 1.4),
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
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF070D1B),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  code,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11.5,
                    color: Color(0xFFCBE3FF),
                    height: 1.45,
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
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      checked ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                      size: 19,
                      color: checked ? AgentXColors.verified : AgentXColors.textMuted,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        item['text']?.toString() ?? '',
                        style: TextStyle(
                          fontSize: 12.5,
                          decoration: checked ? TextDecoration.lineThrough : null,
                          color: checked ? AgentXColors.textMuted : AgentXColors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      (item['priority']?.toString() ?? 'med').toUpperCase(),
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: AgentXColors.warn,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        );

      case 'reminder':
        final eventTitle = artifact.content['eventTitle']?.toString() ?? artifact.title;
        final whenLabel = artifact.content['whenLabel']?.toString() ?? 'Upcoming';
        final offsetHours = artifact.content['offsetHours'] as int? ?? 12;
        final durationMinutes = artifact.content['durationMinutes'] as int? ?? 45;
        final ics = artifact.content['ics']?.toString() ?? '';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Event: $eventTitle',
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AgentXColors.textPrimary),
            ),
            const SizedBox(height: 3),
            Text(
              'Scheduled: $whenLabel',
              style: const TextStyle(fontSize: 12, color: AgentXColors.textSecondary),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    backgroundColor: AgentXColors.cyan,
                    foregroundColor: const Color(0xFF06101F),
                  ),
                  onPressed: () => PlatformBridge.addToCalendar(
                    title: eventTitle,
                    description: 'Scheduled by AgentX verified task loop.',
                    offsetHours: offsetHours,
                    durationMinutes: durationMinutes,
                  ),
                  icon: const Icon(Icons.event_available_rounded, size: 16),
                  label: const Text('Add to Calendar', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: AgentXColors.textPrimary,
                    side: const BorderSide(color: AgentXColors.border),
                  ),
                  onPressed: () => PlatformBridge.shareText(title: '$eventTitle (.ics)', text: ics),
                  icon: const Icon(Icons.share_rounded, size: 15),
                  label: const Text('Share .ics', style: TextStyle(fontSize: 12)),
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
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: AgentXColors.card,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AgentXColors.borderSoft),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Q${qi + 1}. ${q['prompt']}',
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AgentXColors.textPrimary),
                  ),
                  const SizedBox(height: 8),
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
                      padding: const EdgeInsets.only(bottom: 6),
                      child: InkWell(
                        onTap: () => onPickQuiz(key, oi),
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: bg,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: border),
                          ),
                          child: Text(
                            opts[oi].toString(),
                            style: TextStyle(fontSize: 12, color: fg, fontWeight: FontWeight.w500),
                          ),
                        ),
                      ),
                    );
                  }),
                  if (picked != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        '${picked == answerIdx ? "Correct — " : "Check — "}${q['explanation']}',
                        style: const TextStyle(fontSize: 11.5, color: AgentXColors.textSecondary),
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
                  padding: const EdgeInsets.only(bottom: 5),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.verified_rounded, size: 15, color: AgentXColors.verified),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          s.toString(),
                          style: const TextStyle(fontSize: 12.5, color: AgentXColors.textSecondary),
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
