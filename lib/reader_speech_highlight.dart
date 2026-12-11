import 'package:flutter/material.dart';

import 'archive_design.dart';

/// A persistent, clearly visible paragraph marker. No blur, glow or ticker.
@immutable
class ReaderSpeechHighlightStyle {
  const ReaderSpeechHighlightStyle({required this.fill, required this.rule});
  factory ReaderSpeechHighlightStyle.of(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final accent = ArchiveDesign.accentColor(theme.brightness);
    return ReaderSpeechHighlightStyle(
      fill: accent.withValues(alpha: dark ? .23 : .13),
      rule: accent.withValues(alpha: dark ? .92 : .85),
    );
  }
  final Color fill, rule;

  void paint(
    Canvas canvas,
    Rect rect, {
    bool vertical = false,
    double opacity = 1.0,
  }) {
    final clamped = opacity.clamp(0.0, 1.0);
    if (clamped <= .001) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(6)),
      Paint()..color = fill.withValues(alpha: fill.a * clamped),
    );
    final x = vertical ? rect.right - 1.4 : rect.left + 1.4;
    canvas.drawLine(
      Offset(x, rect.top + 3),
      Offset(x, rect.bottom - 3),
      Paint()
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round
        ..color = rule.withValues(alpha: rule.a * clamped),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ReaderSpeechHighlightStyle &&
      fill == other.fill &&
      rule == other.rule;
  @override
  int get hashCode => Object.hash(fill, rule);
}
