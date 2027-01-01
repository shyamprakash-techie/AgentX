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
        color: AgentXColors.card,
        borderRadius: BorderRadius.circular(size * 0.28),
        border: Border.all(color: AgentXColors.cyan.withValues(alpha: 0.55), width: 1.4),
      ),
      alignment: Alignment.center,
      child: Text(
        'AX',
        style: TextStyle(
          color: AgentXColors.cyan,
          fontSize: size * 0.4,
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
                  style: const TextStyle(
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
                      style: const TextStyle(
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
                      style: const TextStyle(
                        fontSize: 13,
                        color: AgentXColors.textPrimary,
                        height: 1.35,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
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
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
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
                        style: const TextStyle(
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
                  style: const TextStyle(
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
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AgentXColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              whenLabel,
              style: const TextStyle(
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
                      foregroundColor: Colors.black,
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
                    side: const BorderSide(color: AgentXColors.border),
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
                    style: const TextStyle(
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
                        style: const TextStyle(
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
                      const Icon(
                        Icons.check_circle_rounded,
                        size: 17,
                        color: AgentXColors.verified,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          s.toString(),
                          style: const TextStyle(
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
