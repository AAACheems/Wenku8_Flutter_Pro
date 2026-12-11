import 'package:flutter/material.dart';
import 'app_language.dart';
import 'archive_design.dart';

class BookSourceBadge extends StatelessWidget {
  const BookSourceBadge(this.label, {super.key});
  final String label;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final accent = ArchiveDesign.accentColor(colors.brightness);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface.withValues(alpha: dark ? .92 : .95),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: accent.withValues(alpha: dark ? .36 : .24),
          width: .65,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? .24 : .08),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        child: AppText(
          label,
          maxLines: 1,
          style: TextStyle(
            color: colors.onSurface,
            fontSize: 9,
            height: 1.2,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
