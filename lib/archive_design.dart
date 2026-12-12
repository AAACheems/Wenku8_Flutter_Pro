import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'app_language.dart';

import 'archive_motion.dart';
import 'library_reflow.dart';

/// The archive vocabulary is foreground geometry, not another filter layer.
/// Codes, rules and registration marks are static and carry no idle ticker.
abstract final class ArchiveDesign {
  static const background = Color(0xFFF4F3EF);
  static const surface = Color(0xFFFDFCFA);
  static const milk = Color(0xFFFEFDF8);
  // Neutral charcoal. The glass migration warmed these by one step in blue,
  // which broke the neutral-rgb contract dark_palette_test asserts and left
  // the dark surfaces reading slightly tinted next to pure grey content.
  static const darkBackground = Color(0xFF191919);
  static const darkSurface = Color(0xFF242424);
  static const darkRaised = Color(0xFF2D2D2D);
  static const darkRaisedHigh = Color(0xFF3A3A3A);
  static const darkOutline = Color(0xFF3C3C3C);
  static const darkInk = Color(0xFFF2F2F2);
  static const darkMuted = Color(0xFFB7B7B7);
  static const darkMilk = Color(0xFFF6F6F6);
  // Warm amber-ink editorial accent (WCAG AA >= 4.8:1 across all 5 papers).
  static const accentWarmLight = Color(0xFF8C5324);
  static const accentWarmDark = Color(0xFFD99F6B);
  static const panelRadius = 12.0;
  static const coverRadius = 6.0;
  static const chipRadius = 10.0;

  static Color accentColor(Brightness brightness) =>
      brightness == Brightness.dark ? accentWarmDark : accentWarmLight;

  static Color accentSoft(Brightness brightness) =>
      accentColor(brightness).withValues(
        alpha: brightness == Brightness.dark ? .16 : .10,
      );

  /// A thin neutral milk layer, not a white opaque sheet or another blur pass.
  static Color glassTint(Brightness brightness, {required double opacity}) =>
      brightness == Brightness.dark
      // Keep white labels legible even at the user's opaque endpoint.
      ? Color.lerp(darkMilk, darkSurface, opacity.clamp(0.0, 1.0))!
      : milk;

  static TextStyle codeStyle(BuildContext context, {Color? color}) => TextStyle(
    fontFamily: 'monospace',
    // 9pt is the size the reader catalogue header was laid out against. At
    // 10.5pt the address row grew enough to push the chapter search field
    // into a 12px overflow on a large-text, small-keyboard viewport.
    fontSize: 9,
    // 1.15 keeps the address line at the 12pt the reader catalogue header was
    // laid out against. At 1.35 the row grew 3pt and pushed the chapter search
    // field into an overflow on a large-text, small-keyboard viewport.
    height: 1.15,
    // Wide tracking on a medium weight made the archive address read like a
    // label competing with the Chinese heading right below it. Keeping the
    // full `onSurfaceVariant` (5.4:1 in light, comfortably AA) preserves
    // legibility; the lighter weight and tighter tracking lower its visual
    // prominence instead of lowering contrast.
    letterSpacing: 0.45,
    fontWeight: FontWeight.w400,
    color: color ?? Theme.of(context).colorScheme.onSurfaceVariant,
  );

  static String fileCode(int id) => 'WK-${id.toString().padLeft(5, '0')}';
}

class ArchiveMasthead extends StatelessWidget {
  const ArchiveMasthead({
    super.key,
    required this.title,
    required this.code,
    this.brand = false,
  });
  final String title;
  final String code;
  final bool brand;

  @override
  Widget build(BuildContext context) => LibraryReflowPart(
    child: Row(
      children: [
        if (brand) ...[
          ExcludeSemantics(
            child: Container(
              width: 30,
              height: 34,
              alignment: Alignment.center,
              color: Theme.of(context).colorScheme.onSurface,
              child: AppText(
                'W8',
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.surface,
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                  letterSpacing: -.7,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          // Keep the fixed 56 px toolbar usable with large system text, without
          // shrinking any reading content or enlarging its pinned hitbox plane.
          child: Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Semantics(
                    header: true,
                    child: AppText(
                      title,
                      maxLines: 1,
                      style: const TextStyle(
                        fontSize: 23,
                        height: 1.18,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -.7,
                        shadows: [],
                      ),
                    ),
                  ),
                  const SizedBox(height: 3),
                  ArchivePart(
                    start: .10,
                    end: .78,
                    axis: ArchiveRevealAxis.horizontal,
                    travel: const Offset(10, 0),
                    child: ArchiveCode(code),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class ArchiveCode extends StatelessWidget {
  const ArchiveCode(this.text, {super.key, this.inverse = false, this.color});
  final String text;
  final bool inverse;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final label = AppText(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textScaler: MediaQuery.textScalerOf(
        context,
      ).clamp(minScaleFactor: 1.0, maxScaleFactor: 1.25),
      style: ArchiveDesign.codeStyle(
        context,
        color: color ?? (inverse ? scheme.surface : null),
      ),
    );
    return ExcludeSemantics(
      child: inverse
          ? ColoredBox(
              color: scheme.onSurface,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                child: label,
              ),
            )
          : label,
    );
  }
}

class ArchiveSection extends StatelessWidget {
  const ArchiveSection({
    super.key,
    required this.title,
    required this.code,
    this.subtitle = '',
  });
  final String title;
  final String code;
  final String subtitle;

  @override
  Widget build(BuildContext context) => LibraryReflowPart(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        LayoutBuilder(
          builder: (context, constraints) => Row(
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: math.max(0, constraints.maxWidth - 17),
                ),
                child: ArchivePart(
                  start: .1,
                  end: .68,
                  child: ArchiveCode(code),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: const ArchivePart(
                  start: 0,
                  end: .46,
                  child: ExcludeSemantics(
                    child: Divider(height: 1, thickness: .6),
                  ),
                ),
              ),
              const SizedBox(width: 5),
              ExcludeSemantics(
                child: SizedBox(
                  width: 3,
                  height: 3,
                  child: ColoredBox(
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 7),
        ArchivePart(
          start: .16,
          end: .82,
          child: Semantics(
            header: true,
            child: AppText(
              title,
              style: const TextStyle(
                fontSize: 18,
                height: 1.25,
                fontWeight: FontWeight.w700,
                letterSpacing: -.3,
              ),
            ),
          ),
        ),
        if (subtitle.isNotEmpty) ...[
          const SizedBox(height: 5),
          AppText(
            subtitle,
            style: TextStyle(
              fontSize: 12,
              height: 1.5,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    ),
  );
}

/// Readable route title plus a restrained archive address below it.
class ArchiveRouteTitle extends StatelessWidget {
  const ArchiveRouteTitle({
    super.key,
    required this.title,
    required this.code,
    this.leadingBadge,
  });
  final String title;
  final String code;
  final Widget? leadingBadge;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => FittedBox(
      fit: BoxFit.scaleDown,
      child: SizedBox(
        width: constraints.maxWidth,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (leadingBadge != null) ...[
                  leadingBadge!,
                  const SizedBox(width: 7),
                ],
                Flexible(
                  child: Semantics(
                    header: true,
                    child: AppText(
                      title,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ),
                if (leadingBadge != null) const SizedBox(width: 29),
              ],
            ),
            const SizedBox(height: 3),
            ArchiveCode(code),
          ],
        ),
      ),
    ),
  );
}

class ArchiveRegistration extends StatelessWidget {
  const ArchiveRegistration({
    super.key,
    required this.child,
    this.inset = 0,
    this.radius = ArchiveDesign.panelRadius,
  });
  final Widget child;
  final double inset;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return CustomPaint(
      foregroundPainter: _RegistrationPainter(
        color: Theme.of(
          context,
        ).colorScheme.onSurface.withValues(alpha: dark ? .11 : .18),
        inset: inset,
        radius: radius,
      ),
      child: child,
    );
  }
}

class _RegistrationPainter extends CustomPainter {
  const _RegistrationPainter({
    required this.color,
    required this.inset,
    required this.radius,
  });
  final Color color;
  final double inset;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final paint = Paint()
      ..color = color
      ..strokeWidth = .85
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final r = (Offset.zero & size).deflate(inset + .5);
    if (r.width <= 4 || r.height <= 4) return;
    final effectiveRadius = math.min(
      radius,
      math.min(r.width, r.height) / 2,
    );
    if (effectiveRadius >= 6.0) {
      // Curved corner registration marks that hug rounded archive cards.
      final diameter = effectiveRadius * 2;
      const sweep = math.pi * .36;
      const offset = (math.pi * .5 - sweep) / 2;
      for (final (rect, start) in [
        (Rect.fromLTWH(r.left, r.top, diameter, diameter), math.pi + offset),
        (
          Rect.fromLTWH(r.right - diameter, r.top, diameter, diameter),
          -math.pi / 2 + offset,
        ),
        (
          Rect.fromLTWH(r.right - diameter, r.bottom - diameter, diameter, diameter),
          offset,
        ),
        (
          Rect.fromLTWH(r.left, r.bottom - diameter, diameter, diameter),
          math.pi / 2 + offset,
        ),
      ]) {
        canvas.drawArc(rect, start, sweep, false, paint);
      }
      return;
    }
    final length = math.min(7.0, math.min(r.width, r.height) / 3);
    if (length <= 0) return;
    for (final (corner, dx, dy) in [
      (r.topLeft, 1.0, 1.0),
      (r.topRight, -1.0, 1.0),
      (r.bottomLeft, 1.0, -1.0),
      (r.bottomRight, -1.0, -1.0),
    ]) {
      canvas.drawPath(
        Path()
          ..moveTo(corner.dx + dx * length, corner.dy)
          ..lineTo(corner.dx, corner.dy)
          ..lineTo(corner.dx, corner.dy + dy * length),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_RegistrationPainter oldDelegate) =>
      color != oldDelegate.color ||
      inset != oldDelegate.inset ||
      radius != oldDelegate.radius;
}

/// The diagram is limited to the header margin. The reading canvas stays plain.
class ArchiveBackdrop extends StatelessWidget {
  const ArchiveBackdrop({super.key});

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: Align(
        alignment: Alignment.topCenter,
        // Bound the raster-cache candidate to the diagram itself, rather than
        // allocating a full-screen layer for an almost empty static painter.
        child: SizedBox(
          width: double.infinity,
          height: MediaQuery.viewPaddingOf(context).top + 240,
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _ArchiveBackdropPainter(
                color: Theme.of(context).colorScheme.onSurface,
                top: MediaQuery.viewPaddingOf(context).top,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ),
    ),
  );
}

class _ArchiveBackdropPainter extends CustomPainter {
  const _ArchiveBackdropPainter({required this.color, required this.top});
  final Color color;
  final double top;

  @override
  void paint(Canvas canvas, Size size) {
    final bottom = math.min(size.height, top + 240);
    final dark = color.computeLuminance() > .5;
    final film = Paint()
      ..color = ArchiveDesign.milk.withValues(alpha: dark ? .018 : .42);
    // Two restrained frosted file planes in the existing small header raster.
    // They are paint geometry: no backdrop filter, full-screen layer or ticker.
    canvas.drawPath(
      Path()
        ..moveTo(size.width * .42, top)
        ..lineTo(size.width, top)
        ..lineTo(size.width, bottom * .82)
        ..lineTo(size.width * .78, bottom * .82)
        ..close(),
      film,
    );
    film.color = ArchiveDesign.milk.withValues(alpha: dark ? .012 : .28);
    canvas.drawPath(
      Path()
        ..moveTo(size.width * .60, top + 18)
        ..lineTo(size.width, top + 18)
        ..lineTo(size.width, bottom)
        ..lineTo(size.width * .92, bottom)
        ..close(),
      film,
    );
    final paint = Paint()
      ..color = color.withValues(alpha: .045)
      ..strokeWidth = .5;
    for (var x = 24.0; x < size.width; x += 48) {
      canvas.drawLine(Offset(x, 0), Offset(x, bottom), paint);
    }
    for (var y = top + 4; y < bottom; y += 48) {
      canvas.drawLine(Offset(24, y), Offset(size.width - 24, y), paint);
    }
    paint.color = color.withValues(alpha: .15);
    final y = top + 60;
    for (final x in [24.0, size.width - 24]) {
      canvas.drawLine(Offset(x - 3, y), Offset(x + 3, y), paint);
      canvas.drawLine(Offset(x, y - 3), Offset(x, y + 3), paint);
    }
  }

  @override
  bool shouldRepaint(_ArchiveBackdropPainter oldDelegate) =>
      color != oldDelegate.color || top != oldDelegate.top;
}
