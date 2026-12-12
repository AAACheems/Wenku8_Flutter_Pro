import 'dart:async';
import 'dart:math' as math;
import 'library_reflow.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'dart:ui' show ImageFilter, TileMode;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as lgw;

import 'archive_design.dart';
import 'catalog.dart';
import 'easy_glass.dart';
import 'local_book_media.dart';
import 'cover_arrival.dart';
import 'glass_optics.dart';
import 'glass_palette.dart';
import 'glass_controls.dart';
import 'app_language.dart';
export 'app_language.dart';
import 'legacy_cover.dart';
import 'loading_ui.dart';
import 'motion_ui.dart';
import 'native_effects.dart';
import 'performance_preferences.dart';
import 'scroll_edge_blur.dart';
import 'ui_notifiers.dart';

export 'scroll_edge_blur.dart' show ProgressiveBlur, ScrollEdgeProfile;
export 'easy_glass.dart'
    show EasyGlassHoistedLayer, GlassMotionQualityScope, RouteGlassMotionScope;
export 'loading_ui.dart';
export 'motion_ui.dart';
export 'archive_design.dart';
export 'cover_atmosphere.dart';
export 'glass_controls.dart';

const ink = Color(0xFF181818);
const accent = Color(0xFF202020);
const canvas = ArchiveDesign.background;
const hairline = Color(0xFFD8DBD5);

/// Immutable source of live glass appearance settings placed above [Navigator].
/// Individual routes subscribe via [RouteGlassAppearance] only while visible
/// (`TickerMode` enabled), so dragging appearance sliders never triggers
/// background rebuilds across covered offstage routes.
class GlassAppearanceSource extends InheritedWidget {
  const GlassAppearanceSource({
    super.key,
    required this.changes,
    required this.blur,
    required this.opacity,
    required super.child,
  });

  final Listenable changes;
  final double Function() blur;
  final double Function() opacity;

  static GlassAppearanceSource? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<GlassAppearanceSource>();

  @override
  bool updateShouldNotify(GlassAppearanceSource oldWidget) =>
      !identical(changes, oldWidget.changes);
}

/// Bridges [GlassAppearanceSource] into a per-route [GlassAppearance] scoped by
/// [ActiveListenableBuilder] so covered routes stay completely quiet during
/// live appearance slider drags and sync once on returning to the foreground.
class RouteGlassAppearance extends StatelessWidget {
  const RouteGlassAppearance({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final source = GlassAppearanceSource.maybeOf(context);
    if (source == null) return child;
    return ActiveListenableBuilder(
      listenable: source.changes,
      builder: (context) => GlassAppearance(
        blur: source.blur(),
        opacity: source.opacity(),
        child: child,
      ),
    );
  }
}

/// Live appearance values are shared by controls, navigation and scroll edges.
class GlassAppearance extends InheritedWidget {
  const GlassAppearance({
    super.key,
    required super.child,
    this.blur = 8,
    this.opacity = .87,
  });

  final double blur;
  final double opacity;

  static GlassAppearance of(BuildContext context) {
    final direct = context
        .dependOnInheritedWidgetOfExactType<GlassAppearance>();
    if (direct != null) return direct;
    final source = GlassAppearanceSource.maybeOf(context);
    if (source != null) {
      return GlassAppearance(
        blur: source.blur(),
        opacity: source.opacity(),
        child: const SizedBox.shrink(),
      );
    }
    return const GlassAppearance(child: SizedBox.shrink());
  }

  static Color tintOf(BuildContext context, {required double opacity}) =>
      Theme.of(context).extension<GlassPalette>()?.tint ??
      ArchiveDesign.glassTint(Theme.of(context).brightness, opacity: opacity);

  @override
  bool updateShouldNotify(GlassAppearance oldWidget) =>
      blur != oldWidget.blur || opacity != oldWidget.opacity;
}

/// System icons follow the app's resolved theme, including a manual theme
/// choice that differs from Android's setting. Page backgrounds paint below
/// transparent bars; SafeArea only insets interactive/readable content.
SystemUiOverlayStyle novelSystemUiStyle(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
    statusBarBrightness: brightness,
    systemStatusBarContrastEnforced: false,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarDividerColor: Colors.transparent,
    systemNavigationBarIconBrightness: dark
        ? Brightness.light
        : Brightness.dark,
    systemNavigationBarContrastEnforced: false,
  );
}

ThemeData novelTheme(Brightness brightness, {String? fontFamily}) {
  final dark = brightness == Brightness.dark;
  final baseScheme = ColorScheme.fromSeed(
    seedColor: accent,
    brightness: brightness,
    dynamicSchemeVariant: DynamicSchemeVariant.monochrome,
    primary: dark ? Colors.white : ink,
    onPrimary: dark ? ink : Colors.white,
    surface: dark ? ArchiveDesign.darkSurface : ArchiveDesign.surface,
    onSurface: dark ? ArchiveDesign.darkInk : ink,
    onSurfaceVariant: dark ? ArchiveDesign.darkMuted : const Color(0xFF646B62),
  );
  final warmAccent = ArchiveDesign.accentColor(brightness);
  final warmSoft = ArchiveDesign.accentSoft(brightness);
  final scheme = dark
      ? baseScheme.copyWith(
          secondary: warmAccent,
          onSecondary: ink,
          secondaryContainer: warmSoft,
          onSecondaryContainer: ArchiveDesign.darkInk,
          surfaceDim: ArchiveDesign.darkBackground,
          surfaceBright: ArchiveDesign.darkRaisedHigh,
          surfaceContainerLowest: ArchiveDesign.darkBackground,
          surfaceContainerLow: ArchiveDesign.darkSurface,
          surfaceContainer: ArchiveDesign.darkRaised,
          surfaceContainerHigh: const Color(0xFF333333),
          surfaceContainerHighest: ArchiveDesign.darkRaisedHigh,
          outline: const Color(0xFF4A4A48),
          outlineVariant: ArchiveDesign.darkOutline,
          surfaceTint: Colors.transparent,
        )
      : baseScheme.copyWith(
          secondary: warmAccent,
          onSecondary: Colors.white,
          secondaryContainer: warmSoft,
          onSecondaryContainer: ink,
        );
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: dark ? ArchiveDesign.darkBackground : canvas,
    cupertinoOverrideTheme: CupertinoThemeData(
      brightness: brightness,
      primaryColor: scheme.primary,
      primaryContrastingColor: scheme.onPrimary,
      scaffoldBackgroundColor: scheme.surface,
    ),
    splashFactory: InkRipple.splashFactory,
    textTheme: ThemeData(brightness: brightness).textTheme.apply(
      fontFamily: fontFamily,
      bodyColor: dark ? ArchiveDesign.darkInk : ink,
      displayColor: dark ? ArchiveDesign.darkInk : ink,
    ),
    dividerColor: dark ? ArchiveDesign.darkOutline : hairline,
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
      },
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? const Color(0xFF1B1B1A) : scheme.surface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(ArchiveDesign.panelRadius),
        borderSide: BorderSide(
          color: dark ? Colors.white.withValues(alpha: .10) : hairline,
          width: .85,
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(ArchiveDesign.panelRadius),
        borderSide: BorderSide(
          color: dark ? Colors.white.withValues(alpha: .10) : hairline,
          width: .85,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(ArchiveDesign.panelRadius),
        borderSide: BorderSide(
          color: warmAccent.withValues(alpha: dark ? .72 : .60),
          width: 1.2,
        ),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(ArchiveDesign.panelRadius),
        borderSide: BorderSide(
          color: dark
              ? Colors.white.withValues(alpha: .05)
              : hairline.withValues(alpha: .6),
          width: .75,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(ArchiveDesign.panelRadius),
        borderSide: BorderSide(
          color: scheme.error.withValues(alpha: .72),
          width: .9,
        ),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(ArchiveDesign.panelRadius),
        borderSide: BorderSide(
          color: scheme.error.withValues(alpha: .88),
          width: 1.2,
        ),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      elevation: 0,
      backgroundColor: scheme.inverseSurface,
      contentTextStyle: TextStyle(color: scheme.onInverseSurface, height: 1.5),
      actionTextColor: scheme.onInverseSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(ArchiveDesign.panelRadius),
      ),
    ),
  );
}

/// The package's controls share the app's milk/stone palette and optics.
abstract final class AppControls {
  static Color _accent(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (MediaQuery.highContrastOf(context)) return const Color(0xFF747474);
    // Luminous warm amber control fills calibrated for glass switches & sliders.
    // Dark fill #AC7440 measures 3.13:1 against the #E7E5DF milk thumb and
    // 4.09:1 against the #212120 dark surface, both above WCAG SC 1.4.11 3.0:1.
    // The earlier #9C6635 was 0.168 luminance, just under the 0.18 floor the
    // control palette test requires.
    final warmFill = scheme.brightness == Brightness.dark
        ? const Color(0xFFAC7440)
        : const Color(0xFFB57845);
    if (theme.extension<GlassPalette>() != null &&
        scheme.brightness != Brightness.dark) {
      return Color.lerp(
        scheme.onSurface,
        warmFill,
        .56,
      )!;
    }
    return warmFill;
  }

  static Color _track(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Color.lerp(
      scheme.surface,
      scheme.onSurface,
      scheme.brightness == Brightness.dark ? .16 : .10,
    )!;
  }

  static lgw.GlassQuality _quality(BuildContext context) {
    final highContrast = MediaQuery.highContrastOf(context);
    if (!PerformanceScope.of(context).glass || highContrast) {
      return lgw.GlassQuality.minimal;
    }
    return GlassMotionQualityScope.isTransitioning(context)
        ? lgw.GlassQuality.standard
        : lgw.GlassQuality.premium;
  }

  static Color _thumb(BuildContext context) =>
      Theme.of(context).extension<GlassPalette>()?.thumb ??
      ArchiveDesign.milk;

  static lgw.LiquidGlassSettings _settings(
    BuildContext context, {
    bool plate = false,
  }) {
    final appearance = GlassAppearance.of(context);
    final highContrast = MediaQuery.highContrastOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return EasyGlassOptics.resolveControlSettings(
      isDark: dark,
      opacity: appearance.opacity,
      blur: appearance.blur,
      highContrast: highContrast,
      plate: plate,
      tint: GlassAppearance.tintOf(context, opacity: appearance.opacity),
    );
  }

  static AppGlassSwitch toggle(
    BuildContext context, {
    Key? key,
    required bool value,
    required FutureOr<void> Function(bool)? onChanged,
  }) {
    return AppGlassSwitch(
      key: key,
      value: value,
      onChanged: onChanged,
      activeColor: _accent(context),
      inactiveColor: _track(context),
      thumbColor: _thumb(context),
      settings: _settings(context),
      quality: _quality(context),
      reduceMotion: MediaQuery.disableAnimationsOf(context),
    );
  }

  static AppGlassSlider slider(
    BuildContext context, {
    Key? key,
    required double value,
    required ValueChanged<double>? onChanged,
    double min = 0,
    double max = 1,
    int? divisions,
    ValueChanged<double>? onChangeStart,
    ValueChanged<double>? onChangeEnd,
  }) {
    return AppGlassSlider(
      key: key,
      value: value,
      min: min,
      max: max,
      divisions: divisions,
      onChanged: onChanged,
      onChangeStart: onChangeStart,
      onChangeEnd: onChangeEnd,
      activeColor: _accent(context),
      inactiveColor: _track(context),
      thumbColor: _thumb(context),
      settings: _settings(context),
      quality: _quality(context),
      reduceMotion: MediaQuery.disableAnimationsOf(context),
      glassBlur: GlassAppearance.of(context).blur,
      glassOpacity: GlassAppearance.of(context).opacity,
    );
  }

  static Widget segments<T extends Object>(
    BuildContext context, {
    Key? key,
    required T? groupValue,
    required Map<T, Widget> children,
    required ValueChanged<T?> onValueChanged,
    Set<T> disabledChildren = const {},
  }) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final appearance = GlassAppearance.of(context);
    final highContrast = MediaQuery.highContrastOf(context);
    final trackBg = highContrast
        ? scheme.surface
        : dark
        ? const Color(0xFF1B1B1A).withValues(alpha: .76)
        : Color.lerp(
            GlassAppearance.tintOf(context, opacity: appearance.opacity),
            scheme.onSurface,
            .05,
          )!.withValues(alpha: .80);
    final pillBg = highContrast
        ? scheme.surfaceContainerHighest
        : dark
        ? const Color(0xFF343432).withValues(alpha: .88)
        : ArchiveDesign.milk.withValues(alpha: .94);
    return DefaultTextStyle.merge(
      style: TextStyle(
        color: scheme.onSurface,
        fontSize: 14,
        height: 1.4,
        fontWeight: FontWeight.w500,
      ),
      child: AppGlassSegments<T>(
        key: key,
        groupValue: groupValue,
        children: children,
        disabledChildren: disabledChildren,
        onValueChanged: onValueChanged,
        foregroundColor: scheme.onSurface,
        backgroundColor: trackBg,
        indicatorColor: pillBg,
        settings: _settings(context, plate: true),
        indicatorSettings: _settings(context),
        quality: _quality(context),
        reduceMotion: MediaQuery.disableAnimationsOf(context),
      ),
    );
  }
}

class Atmosphere extends StatelessWidget {
  const Atmosphere({
    super.key,
    required this.child,
    this.headerBackground,
    this.shareGlass = false,
    this.archiveBackdrop = true,
    this.shareScrollEdges = true,
    this.gradientBackdrop = true,
  });
  final Widget child;
  final Widget? headerBackground;
  final bool shareGlass;
  final bool archiveBackdrop;
  final bool shareScrollEdges;
  final bool gradientBackdrop;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final content = headerBackground == null
        ? child
        : Stack(
            fit: StackFit.expand,
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: RepaintBoundary(child: headerBackground),
                ),
              ),
              child,
            ],
          );
    final background = archiveBackdrop
        ? Stack(
            fit: StackFit.expand,
            children: [
              const Positioned.fill(child: ArchiveBackdrop()),
              content,
            ],
          )
        : content;
    final grouped = shareGlass
        ? NativeGlassGroup(child: background)
        : background;
    final layered = shareScrollEdges
        ? NativeScrollEdgeGroup(child: grouped)
        : grouped;
    if (!gradientBackdrop) {
      return ColoredBox(
        color: dark ? ArchiveDesign.darkBackground : ArchiveDesign.background,
        child: layered,
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? [ArchiveDesign.darkBackground, ArchiveDesign.darkSurface]
              : [ArchiveDesign.surface, ArchiveDesign.background],
        ),
      ),
      child: layered,
    );
  }
}

/// Route titles are centered on the navigation plane, not on the space left
/// over after the back button. Both sides reserve the wider control group.
class ArchiveHeaderBar extends StatelessWidget {
  const ArchiveHeaderBar({
    super.key,
    required this.title,
    required this.leading,
    this.actions = const [],
  });

  final Widget title;
  final Widget leading;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 48,
    child: CustomMultiChildLayout(
      delegate: _ArchiveHeaderLayout(),
      children: [
        LayoutId(id: 'leading', child: leading),
        LayoutId(id: 'title', child: title),
        LayoutId(
          id: 'actions',
          child: Row(mainAxisSize: MainAxisSize.min, children: actions),
        ),
      ],
    ),
  );
}

class _ArchiveHeaderLayout extends MultiChildLayoutDelegate {
  @override
  void performLayout(Size size) {
    final sideConstraints = BoxConstraints(
      maxWidth: size.width / 2,
      maxHeight: size.height,
    );
    final leading = layoutChild('leading', sideConstraints);
    final actions = layoutChild('actions', sideConstraints);
    positionChild('leading', Offset(0, (size.height - leading.height) / 2));
    positionChild(
      'actions',
      Offset(size.width - actions.width, (size.height - actions.height) / 2),
    );
    final gutter = math.max(leading.width, actions.width) + 8;
    final title = layoutChild(
      'title',
      BoxConstraints(
        maxWidth: math.max(0, size.width - gutter * 2),
        maxHeight: size.height,
      ),
    );
    positionChild(
      'title',
      Offset((size.width - title.width) / 2, (size.height - title.height) / 2),
    );
  }

  @override
  bool shouldRelayout(_ArchiveHeaderLayout oldDelegate) => false;
}

/// Content may bounce under this header; its controls never join the scroll
/// viewport's transform or stretching overscroll layer.
class FrostedHeader extends StatelessWidget {
  const FrostedHeader({
    super.key,
    required this.child,
    this.blurBackground = true,
  });

  static const toolbarHeight = 56.0;
  static const featherHeight = 56.0;
  final Widget child;
  final bool blurBackground;

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    // SafeArea can clear MediaQuery.padding, but the physical status bar still
    // needs a blurred backdrop. Insets are for controls, not the blur's clip.
    final view = View.of(context);
    final statusHeight = math.max(
      padding.top,
      view.viewPadding.top / view.devicePixelRatio,
    );
    final appearance = GlassAppearance.of(context);
    final highContrast = MediaQuery.highContrastOf(context);
    return SizedBox(
      key: const ValueKey('frosted-navigation-plane'),
      height: statusHeight + toolbarHeight + featherHeight,
      child: Stack(
        children: [
          if (!highContrast && blurBackground)
            Positioned.fill(
              child: ProgressiveBlur(
                maxSigma: appearance.blur,
                plateauHeight: statusHeight,
              ),
            ),
          if (highContrast)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: statusHeight + toolbarHeight,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    border: Border(
                      bottom: BorderSide(
                        color: Theme.of(context).dividerColor,
                        width: 1,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            top: statusHeight,
            left: padding.left + 24,
            right: padding.right + 24,
            height: toolbarHeight,
            child: NativeGlassGroup(child: GlassForeground(child: child)),
          ),
        ],
      ),
    );
  }
}

/// Reusable pinned navigation plane. The blur paints after the scrollable,
/// while its feather is pointer-transparent and never covers a button's hitbox.
class GlassHeaderLayout extends StatelessWidget {
  const GlassHeaderLayout({
    super.key,
    required this.body,
    required this.header,
    this.showHeader = true,
  });

  final Widget body;
  final Widget header;
  final bool showHeader;

  @override
  Widget build(BuildContext context) => !showHeader
      ? body
      : EasyGlassHoistedLayer(
          backdrop: Positioned.fill(child: body),
          overlay: Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: FrostedHeader(child: header),
          ),
        );
}

/// A light scroll-edge treatment below the dock, not another glass plate.
/// It extends to the gesture area without adding an opaque footer or hitbox.
class DockUnderlay extends StatelessWidget {
  const DockUnderlay({super.key});

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewPaddingOf(context).bottom;
    final blur = GlassAppearance.of(context).blur;
    return IgnorePointer(
      child: SizedBox(
        key: const ValueKey('dock-underlay'),
        height: bottom + 52,
        child: ProgressiveBlur(
          maxSigma: math.min(3, blur * .16),
          plateauHeight: bottom,
          fromBottom: true,
        ),
      ),
    );
  }
}

class NovelScrollBehavior extends MaterialScrollBehavior {
  const NovelScrollBehavior();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      getPlatform(context) == TargetPlatform.android
      ? const NovelAndroidScrollPhysics(
          parent: BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
        )
      : const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());
}

/// Keep the accepted edge bounce, but not iOS's extra motion restart dead zone
/// and carried fling acceleration on Android. Gesture-arena touch slop stays
/// unchanged; accepted drag deltas, including tiny restarts, pass through.
class NovelAndroidScrollPhysics extends ScrollPhysics {
  const NovelAndroidScrollPhysics({super.parent});
  @override
  NovelAndroidScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      NovelAndroidScrollPhysics(parent: buildParent(ancestor));
  @override
  double? get dragStartDistanceMotionThreshold => null;
  @override
  double carriedMomentum(double existingVelocity) => 0;
}

/// Foreground stays crisp; the glass material itself carries the emission.
class GlassForeground extends StatelessWidget {
  const GlassForeground({super.key, required this.child});
  final Widget child;

  static List<Shadow> shadowsOf(BuildContext context) => const [];

  @override
  Widget build(BuildContext context) => child;
}

/// Navigation typography uses the same crisp foreground as glass controls.
class GlassText extends StatelessWidget {
  const GlassText(
    this.data, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow,
    this.textAlign,
  });
  final String data;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;
  @override
  Widget build(BuildContext context) => AppText(
    data,
    maxLines: maxLines,
    overflow: overflow,
    textAlign: textAlign,
    style: (style ?? const TextStyle()).copyWith(
      shadows: GlassForeground.shadowsOf(context),
    ),
  );
}

class LiquidGlass extends StatefulWidget {
  const LiquidGlass({
    super.key,
    required this.child,
    this.radius = 28,
    this.padding = EdgeInsets.zero,
    this.onTap,
    this.semanticLabel,
    this.elevated = false,
    this.thickness = 20,
    this.blur,
    this.tintColor,
    this.tintOpacity,
    this.activation = 0,
    this.touchPosition = .5,
    this.shadowStrength = 1,
    this.preserveOptics = false,
    this.morph,
    this.transparent = false,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final String? semanticLabel;
  final bool elevated;
  final double thickness;
  final double? blur;
  final Color? tintColor;
  final double? tintOpacity;
  final double activation;
  final double touchPosition;
  final double shadowStrength;
  final bool preserveOptics;
  final NativeGlassMorph? morph;
  final bool transparent;

  @override
  State<LiquidGlass> createState() => _LiquidGlassState();
}

class _LiquidGlassState extends State<LiquidGlass> {
  bool _pressed = false;
  bool _cancelledPress = false;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final opaque = media.highContrast && !widget.transparent;
    final surface = Theme.of(context).colorScheme.surface;
    final appearance = GlassAppearance.of(context);
    final tintOpacity = widget.tintOpacity ?? appearance.opacity;
    final tint =
        widget.tintColor ??
        GlassAppearance.tintOf(context, opacity: tintOpacity);
    final effectiveActivation = opaque
        ? 0.0
        : math.max(widget.activation, _pressed ? .65 : 0.0);
    // In dark mode, resting inline glass buttons skip the external MaskFilter
    // cast shadow (visually absorbed by the obsidian canvas, saving an extra
    // evenOdd clip + blur pass per button). Elevated sheets/menus/docks retain
    // their cached cast shadow.
    final skipDarkInlineShadow =
        dark && !widget.elevated && widget.shadowStrength <= 1.0;
    final shadowAlpha =
        opaque ||
            widget.transparent ||
            widget.shadowStrength <= 0 ||
            skipDarkInlineShadow
        ? 0.0
        : ((widget.elevated ? (dark ? .24 : .085) : (dark ? .14 : .042)) *
              widget.shadowStrength)
            .clamp(0.0, .32);
    final backdrop = NativeBackdrop(
      bypass: widget.transparent,
      effect: NativeEffect.glass,
      radius: widget.radius,
      preserveOptics: widget.preserveOptics,
      morph: widget.morph,
      thickness: opaque || widget.transparent ? 0 : widget.thickness,
      // Small controls transmit the already-frosted live background without
      // two additional optical-blur passes. Overlays opt into their own
      // stronger softening; the page's scroll-edge blur remains independent.
      blur: opaque || widget.transparent ? 0 : widget.blur ?? 0,
      refractiveIndex: widget.transparent ? 1 : GlassOptics.refractiveIndex,
      activation: effectiveActivation,
      touchPosition: widget.touchPosition,
      emission: opaque || widget.transparent
          ? 0
          : (dark ? .024 : .010) *
                (1 + .16 * math.max(widget.activation, _pressed ? 1 : 0)),
      tint: (opaque ? surface : tint).withValues(
        alpha: widget.transparent
            ? 0
            : opaque
            ? 1
            : tintOpacity,
      ),
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          if (opaque)
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(widget.radius),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outline,
                    width: 1.2,
                  ),
                ),
              ),
            ),
          Material(
            color: Colors.transparent,
            child: Semantics(
              button: widget.onTap != null,
              label: widget.semanticLabel,
              child: InkWell(
                onTap: widget.onTap,
                onTapCancel: widget.onTap == null
                    ? null
                    : () => _cancelledPress = true,
                onHighlightChanged: widget.onTap == null
                    ? null
                    : (pressed) => setState(() {
                        _pressed = pressed;
                        if (pressed) _cancelledPress = false;
                      }),
                splashFactory: NoSplash.splashFactory,
                splashColor: Colors.transparent,
                highlightColor: Colors.transparent,
                hoverColor: Colors.transparent,
                child: Padding(
                  padding: widget.padding,
                  child: GlassForeground(child: widget.child),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    return AnimatedScale(
      scale: _pressed && !media.disableAnimations ? .965 : 1,
      duration: media.disableAnimations || _cancelledPress
          ? Duration.zero
          : _pressed
          ? NovelMotion.contact
          : NovelMotion.enter,
      curve: _pressed ? NovelMotion.ease : NovelMotion.settle,
      child: shadowAlpha > 0
          // Painted AFTER the glass, strictly outside its even-odd silhouette,
          // so the lens never refracts its own cast shadow into a dark rim.
          ? CustomPaint(
              foregroundPainter: GlassShadowPainter(
                radius: widget.radius,
                alpha: shadowAlpha,
              ),
              child: backdrop,
            )
          : backdrop,
    );
  }
}

/// A softly refracting meniscus, with no painted selection fill.
class DockSelectionLens extends StatelessWidget {
  const DockSelectionLens({
    super.key,
    this.radius = 29,
    this.thickness = 24,
    this.activation = 0,
  });

  final double radius;
  final double thickness;
  final double activation;

  @override
  Widget build(BuildContext context) => LiquidGlass(
    radius: radius,
    thickness: thickness,
    activation: activation,
    // No duplicate optical blur or tint over the plate's live background.
    tintOpacity: 0,
    elevated: activation > 0,
    shadowStrength: activation * .65,
    child: const SizedBox.expand(),
  );
}

/// Semantic visual weight for liquid-glass buttons without breaking optical
/// consistency or introducing opaque flat blocks.
enum GlassButtonTone { neutral, primary, destructive }

Color? _glassButtonTint(
  BuildContext context, {
  required GlassButtonTone tone,
  bool selected = false,
}) {
  final theme = Theme.of(context);
  final dark = theme.brightness == Brightness.dark;
  final base = GlassAppearance.tintOf(
    context,
    opacity: GlassAppearance.of(context).opacity,
  );
  if (tone == GlassButtonTone.primary) {
    return Color.lerp(
      base,
      ArchiveDesign.accentColor(theme.brightness),
      dark ? .30 : .20,
    );
  }
  if (tone == GlassButtonTone.destructive) {
    return Color.lerp(base, theme.colorScheme.error, dark ? .18 : .09);
  }
  if (selected) {
    return Color.lerp(
      base,
      ArchiveDesign.accentColor(theme.brightness),
      dark ? .22 : .14,
    );
  }
  return null;
}

Color _glassButtonForeground(
  BuildContext context, {
  required GlassButtonTone tone,
  required bool enabled,
  bool selected = false,
}) {
  final theme = Theme.of(context);
  final dark = theme.brightness == Brightness.dark;
  final alpha = enabled ? 1.0 : .45;
  return switch (tone) {
    GlassButtonTone.primary =>
      (dark ? const Color(0xFFFFF4E6) : const Color(0xFF62340F))
          .withValues(alpha: alpha),
    GlassButtonTone.destructive =>
      theme.colorScheme.error.withValues(alpha: alpha),
    GlassButtonTone.neutral =>
      selected
          ? ArchiveDesign.accentColor(theme.brightness).withValues(alpha: alpha)
          : theme.colorScheme.onSurface.withValues(alpha: alpha),
  };
}

class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.color,
    this.tone = GlassButtonTone.neutral,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final Color? color;
  final GlassButtonTone tone;

  @override
  Widget build(BuildContext context) {
    final tint = _glassButtonTint(context, tone: tone);
    final resolvedColor =
        color ??
        (tone == GlassButtonTone.neutral
            ? (onPressed == null ? Theme.of(context).disabledColor : null)
            : _glassButtonForeground(
                context,
                tone: tone,
                enabled: onPressed != null,
              ));
    return LibraryReflowPart(
      child: Semantics(
        button: true,
        enabled: onPressed != null,
        child: Tooltip(
          message: appText(context, label),
          triggerMode: TooltipTriggerMode.manual,
          excludeFromSemantics: true,
          child: LiquidGlass(
            radius: 24,
            elevated: false,
            tintColor: tint,
            semanticLabel: appText(context, label),
            onTap: onPressed == null
                ? null
                : () {
                    if (tone == GlassButtonTone.destructive) {
                      unawaited(HapticFeedback.mediumImpact());
                    } else {
                      unawaited(HapticFeedback.selectionClick());
                    }
                    onPressed!();
                  },
            child: SizedBox(
              width: 46,
              height: 46,
              child: AnimatedSwitcher(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : NovelMotion.micro,
                switchInCurve: Curves.easeOutBack,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: ScaleTransition(
                    scale: Tween<double>(begin: .76, end: 1).animate(animation),
                    child: child,
                  ),
                ),
                child: Icon(
                  icon,
                  key: ValueKey(icon.codePoint),
                  size: 21,
                  color: resolvedColor,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class GlassPillButton extends StatelessWidget {
  const GlassPillButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.tone = GlassButtonTone.neutral,
  });
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final GlassButtonTone tone;

  @override
  Widget build(BuildContext context) {
    final action = loading ? null : onPressed;
    final color = _glassButtonForeground(
      context,
      tone: tone,
      enabled: action != null,
    );
    return Semantics(
      button: true,
      enabled: action != null,
      child: LiquidGlass(
        radius: 27,
        thickness: 16,
        elevated: false,
        tintColor: _glassButtonTint(context, tone: tone),
        onTap: action == null
            ? null
            : () {
                if (tone == GlassButtonTone.destructive) {
                  unawaited(HapticFeedback.mediumImpact());
                } else {
                  unawaited(HapticFeedback.selectionClick());
                }
                action();
              },
        semanticLabel: loading ? '$label，正在加载' : null,
        // Fixed 196pt capsule. A min/max range let the pill grow with its
        // label, so a slightly wider font or one more character changed the
        // primary action's width on the detail page.
        child: SizedBox(
          width: 196,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 54),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: loading
                  ? const SizedBox(
                      width: 128,
                      height: 18,
                      child: ExcludeSemantics(
                        child: LoadingSkeleton(
                          layout: SkeletonLayout.button,
                          label: '正在加载阅读进度',
                        ),
                      ),
                    )
                  : ArchivePart(
                      start: .58,
                      end: 1,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          ExcludeSemantics(
                            child: Icon(icon, size: 18, color: color),
                          ),
                          const SizedBox(width: 9),
                          Flexible(
                            child: AppText(
                              label,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: color,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact secondary actions use the same material/press model, not a separate
/// stock button theme. Includes retry/reset without turning content cards glass.
class GlassTextButton extends StatelessWidget {
  const GlassTextButton({
    super.key,
    required this.child,
    required this.onPressed,
    this.compact = false,
    this.selected,
    this.tone = GlassButtonTone.neutral,
  });
  final Widget child;
  final VoidCallback? onPressed;
  final bool compact;
  final bool? selected;
  final GlassButtonTone tone;

  @override
  Widget build(BuildContext context) => Padding(
    // A shared vertical gutter also separates wrapped rows and consecutive
    // actions on secondary settings pages. The optical plates never touch.
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Semantics(
      button: true,
      enabled: onPressed != null,
      selected: selected,
      child: LiquidGlass(
        radius: 22,
        elevated: false,
        tintColor: _glassButtonTint(
          context,
          tone: tone,
          selected: selected == true,
        ),
        onTap: onPressed == null
            ? null
            : () {
                if (tone == GlassButtonTone.destructive) {
                  unawaited(HapticFeedback.mediumImpact());
                } else {
                  unawaited(HapticFeedback.selectionClick());
                }
                onPressed!();
              },
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: compact ? 48 : 64,
            minHeight: 48,
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 8 : 14,
              vertical: 10,
            ),
            child: Align(
              widthFactor: 1,
              heightFactor: 1,
              child: DefaultTextStyle.merge(
                style: TextStyle(
                  fontSize: 14,
                  height: 1.4,
                  fontWeight: tone == GlassButtonTone.primary
                      ? FontWeight.w700
                      : selected == true || tone == GlassButtonTone.destructive
                      ? FontWeight.w600
                      : FontWeight.w500,
                  color: _glassButtonForeground(
                    context,
                    tone: tone,
                    enabled: onPressed != null,
                    selected: selected == true,
                  ),
                ),
                child: child,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

Widget sectionHeader(BuildContext context, String title, String subtitle) =>
    ArchiveSection(
      title: title,
      subtitle: subtitle,
      code: switch (title) {
        '更多书籍' => '02 / ARCHIVE INDEX',
        '简介' => '01 / SYNOPSIS',
        '目录' => '02 / CONTENTS',
        '使用方式' => '00 / READING MODE',
        '阅读偏好' => '01 / READING PROFILE',
        '阅读记录' || '最近阅读' => '02 / READING LOG',
        '离线阅读' => '03 / LOCAL ARCHIVE',
        '玻璃外观' => '04 / OPTICAL SURFACE',
        '本地数据' => '05 / DATA MANAGEMENT',
        '性能诊断' => '06 / DIAGNOSTICS',
        _ => '01 / CATALOG',
      },
    );

class ContentPanel extends StatefulWidget {
  const ContentPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = ArchiveDesign.panelRadius,
    this.backgroundColor,
    this.onTap,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? backgroundColor;
  final VoidCallback? onTap;

  @override
  State<ContentPanel> createState() => _ContentPanelState();
}

class _ContentPanelState extends State<ContentPanel> {
  bool _pressed = false;
  bool _cancelledPress = false;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final radius = BorderRadius.circular(widget.radius);
    final interactive = widget.onTap != null;
    final pressed = interactive && _pressed;
    final inner = ArchiveRegistration(
      radius: widget.radius,
      child: Padding(padding: widget.padding, child: widget.child),
    );
    final panel = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: dark
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: pressed ? .18 : .26),
                  blurRadius: pressed ? 8 : 14,
                  offset: Offset(0, pressed ? 2 : 5),
                ),
              ]
            : [
                BoxShadow(
                  color: const Color(0xFF181818).withValues(
                    alpha: pressed ? .025 : .042,
                  ),
                  blurRadius: pressed ? 8 : 16,
                  offset: Offset(0, pressed ? 2 : 6),
                ),
                BoxShadow(
                  color: const Color(0xFF181818).withValues(alpha: .022),
                  blurRadius: 3,
                  offset: const Offset(0, 1),
                ),
              ],
      ),
      child: Material(
        color: widget.backgroundColor ?? theme.colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: dark
                ? Colors.white.withValues(alpha: .068)
                : theme.dividerColor.withValues(alpha: .82),
            width: .75,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: interactive
            ? InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  widget.onTap!();
                },
                onTapCancel: () => _cancelledPress = true,
                onHighlightChanged: (value) => setState(() {
                  _pressed = value;
                  if (value) _cancelledPress = false;
                }),
                splashFactory: NoSplash.splashFactory,
                highlightColor: Colors.transparent,
                child: inner,
              )
            : inner,
      ),
    );
    if (!interactive) return panel;
    return AnimatedScale(
      scale: pressed && !reduceMotion ? .975 : 1,
      duration: reduceMotion || _cancelledPress
          ? Duration.zero
          : pressed
          ? NovelMotion.contact
          : NovelMotion.enter,
      curve: pressed ? NovelMotion.ease : NovelMotion.settle,
      child: panel,
    );
  }
}

class JellyTapSurface extends StatefulWidget {
  const JellyTapSurface({super.key, required this.child, required this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  State<JellyTapSurface> createState() => _JellyTapSurfaceState();
}

class _JellyTapSurfaceState extends State<JellyTapSurface> {
  bool _pressed = false;
  bool _cancelledPress = false;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return AnimatedScale(
      scale: _pressed && !reduceMotion ? .985 : 1,
      // A scroll winning the gesture is not a released tap. Do not leave a
      // settling scale on the card while its list is already flinging.
      duration: reduceMotion || _cancelledPress
          ? Duration.zero
          : _pressed
          ? NovelMotion.contact
          : NovelMotion.enter,
      curve: _pressed ? NovelMotion.ease : NovelMotion.settle,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          splashFactory: NoSplash.splashFactory,
          highlightColor: Colors.transparent,
          onTapCancel: widget.onTap == null
              ? null
              : () => _cancelledPress = true,
          onHighlightChanged: widget.onTap == null
              ? null
              : (pressed) => setState(() {
                  _pressed = pressed;
                  if (pressed) _cancelledPress = false;
                }),
          onTap: widget.onTap == null
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  widget.onTap!();
                },
          child: widget.child,
        ),
      ),
    );
  }
}

/// Scope distinguishes discovery, shelf and search copies of the same book.
/// Only the tapped copy shares its identity with the destination cover.
/// Scoped Hero tag that avoids collisions across tabs and nested routes while
/// enabling shared-element flights on push, pop, swipe-back, and predictive back.
class SharedHeroTag {
  const SharedHeroTag(this.scope, this.kind, [this.id]);
  final Object scope;
  final String kind;
  final Object? id;

  @override
  bool operator ==(Object other) =>
      other is SharedHeroTag &&
      scope == other.scope &&
      kind == other.kind &&
      id == other.id;

  @override
  int get hashCode => Object.hash(scope, kind, id);
}

/// Shared-element Hero calibrated for Wenku8's motion grammar.
///
/// - Automatically omits [Hero] when [tag] is null or animations are disabled
///   (keeping reduce-motion accessibility and zero-Hero invariants intact).
/// - Uses curved [MaterialRectArcTween] flight and [transitionOnUserGestures]
///   so both edge swipe-back and Android predictive back fly elements home.
class SharedElementHero extends StatelessWidget {
  const SharedElementHero({
    super.key,
    required this.tag,
    required this.child,
    this.borderRadius,
    this.fitDuringFlight = false,
  });

  final Object? tag;
  final Widget child;
  final BorderRadius? borderRadius;
  final bool fitDuringFlight;

  /// Compact warm-tinted archive icon emblem shared between entry cards and
  /// destination headers.
  static Widget iconBadge(
    BuildContext context, {
    required IconData icon,
    required Object? tag,
    double size = 22,
    double iconSize = 13,
    double radius = 6,
  }) {
    final brightness = Theme.of(context).brightness;
    final badge = DecoratedBox(
      decoration: BoxDecoration(
        color: ArchiveDesign.accentSoft(brightness),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: SizedBox(
        width: size,
        height: size,
        child: Icon(
          icon,
          size: iconSize,
          color: ArchiveDesign.accentColor(brightness),
        ),
      ),
    );
    return SharedElementHero(
      tag: tag,
      fitDuringFlight: true,
      borderRadius: BorderRadius.circular(radius),
      child: badge,
    );
  }

  @override
  Widget build(BuildContext context) {
    final heroTag = tag;
    if (heroTag == null || MediaQuery.disableAnimationsOf(context)) {
      return child;
    }
    return Hero(
      tag: heroTag,
      transitionOnUserGestures: true,
      createRectTween: (begin, end) =>
          MaterialRectArcTween(begin: begin, end: end),
      flightShuttleBuilder:
          (
            flightContext,
            animation,
            flightDirection,
            fromHeroContext,
            toHeroContext,
          ) {
            final target = flightDirection == HeroFlightDirection.push
                ? toHeroContext.widget as Hero
                : fromHeroContext.widget as Hero;
            Widget shuttle = Material(
              type: MaterialType.transparency,
              child: target.child,
            );
            if (fitDuringFlight) {
              shuttle = FittedBox(fit: BoxFit.contain, child: shuttle);
            }
            if (borderRadius != null) {
              shuttle = ClipRRect(borderRadius: borderRadius!, child: shuttle);
            }
            return shuttle;
          },
      child: child,
    );
  }
}

class CoverHeroTag {
  const CoverHeroTag(this.source, this.bookId);
  final Object source;
  final int bookId;

  @override
  bool operator ==(Object other) =>
      other is CoverHeroTag &&
      identical(source, other.source) &&
      bookId == other.bookId;

  @override
  int get hashCode => Object.hash(identityHashCode(source), bookId);
}

class NovelCover extends StatelessWidget {
  const NovelCover(
    this.novel, {
    super.key,
    this.width = 120,
    this.height = 164,
    this.heroTag,
    this.isDetailCover = false,
    this.printArtworkText = true,
  });
  final Novel novel;
  final double width;
  final double height;
  final Object? heroTag;
  final bool isDetailCover;

  /// Whether the generated cover artwork prints the title and author.
  ///
  /// A thumbnail beside its own title row should not repeat it: at 44pt wide
  /// the text renders around 7pt, which is illegible and duplicated the
  /// adjacent heading for both readers and text finders.
  final bool printArtworkText;

  @override
  Widget build(BuildContext context) {
    final cover = _visual();
    if (heroTag == null || MediaQuery.disableAnimationsOf(context)) {
      return cover;
    }
    return Hero(
      tag: heroTag!,
      transitionOnUserGestures: true,
      createRectTween: (begin, end) => PaperCoverRectTween.toHero(
        context: context,
        begin: begin,
        end: end,
        returning: !isDetailCover,
      ),
      flightShuttleBuilder: (context, animation, direction, from, to) {
        final pushing = direction == HeroFlightDirection.push;
        // A list thumbnail is decoded at the small shelf size, so flying it
        // into the detail page would magnify a low-resolution bitmap and land
        // on a visibly softer cover. Measure both endpoints and decode at the
        // larger one, so the whole flight stays as sharp as its biggest frame.
        Size heroSize(BuildContext heroContext) {
          final box = heroContext.findRenderObject();
          return box is RenderBox && box.hasSize && !box.size.isEmpty
              ? box.size
              : Size(width, height);
        }

        final fromSize = heroSize(from);
        final toSize = heroSize(to);
        final larger = fromSize.width * fromSize.height >=
                toSize.width * toSize.height
            ? fromSize
            : toSize;
        final flightWidth = larger.width;
        final flightHeight = larger.height;
        return PaperCoverFlight(
          key: ValueKey('cover-flight-${novel.id}'),
          animation:
              ModalRoute.of(
                direction == HeroFlightDirection.push ? to : from,
              )?.animation ??
              animation,
          imageProvider: switch (LocalBookMedia.peek(novel.coverUrl) ??
              LegacyCover.peek(novel.id)) {
            final bytes? => MemoryImage(bytes),
            null => null,
          },
          faceSize: Size(flightWidth, flightHeight),
          beginPlane: PaperCoverPlane.fromHero(pushing ? from : to),
          endPlane: PaperCoverPlane.fromHero(pushing ? to : from),
          beginOcclusion: PaperCoverPlane.occlusionFromHero(
            pushing ? from : to,
          ),
          endOcclusion: PaperCoverPlane.occlusionFromHero(pushing ? to : from),
          backingColor: novel.coverUrl == null
              ? accent
              : Theme.of(context).colorScheme.surface,
          child: FittedBox(
            fit: BoxFit.fill,
            child: _visual(
              recordArrival: false,
              decodeWidth: flightWidth,
            ),
          ),
        );
      },
      child: cover,
    );
  }

  Widget _visual({
    bool clip = true,
    bool recordArrival = true,
    double? decodeWidth,
  }) {
    final fallback = Padding(
      padding: EdgeInsets.all(width * .11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          if (printArtworkText) ...[
            AppText(
              novel.title,
              // This is printed cover artwork; the adjacent book title still
              // follows the reader's accessibility text scale.
              textScaler: TextScaler.noScaling,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: width * .16,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 8),
            AppText(
              novel.author,
              textScaler: TextScaler.noScaling,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white.withValues(alpha: .75),
                fontSize: width * .085,
              ),
            ),
          ],
        ],
      ),
    );
    final face = novel.coverUrl == null
        ? fallback
        : Builder(
            builder: (context) {
              final placeholder = ColoredBox(
                color: Theme.of(context).colorScheme.surface,
                child: const LoadingSkeleton(
                  layout: SkeletonLayout.cover,
                  label: '正在载入封面',
                ),
              );
              return FutureBuilder<Uint8List>(
                key: ValueKey('cover-bytes-${novel.id}'),
                future: novel.coverUrl?.startsWith('wenku-local:') == true
                    ? LocalBookMedia.loadCover(novel.coverUrl!)
                    : LegacyCover.bytes(novel.id),
                initialData:
                    LocalBookMedia.peek(novel.coverUrl) ??
                    LegacyCover.peek(novel.id),
                builder: (context, snapshot) {
                  final bytes = snapshot.data;
                  if (bytes == null) {
                    return snapshot.hasError ? fallback : placeholder;
                  }
                  return Image.memory(
                    bytes,
                    // Width-only resize keeps the source aspect ratio; the
                    // cover crop is left to BoxFit.cover.
                    cacheWidth: ((decodeWidth ?? width) *
                            MediaQuery.devicePixelRatioOf(context))
                        .ceil()
                        .clamp(1, 1536),
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                    errorBuilder: (context, error, stack) => fallback,
                    frameBuilder: (context, child, frame, synchronous) =>
                        CoverArrival(
                          bytes: bytes,
                          ready: frame != null,
                          placeholder: placeholder,
                          recordArrival: recordArrival,
                          // Transparent PNGs keep the same substrate when the
                          // skeleton leaves; only the decorative bones vanish.
                          child: ColoredBox(
                            color: Theme.of(context).colorScheme.surface,
                            child: child,
                          ),
                        ),
                  );
                },
              );
            },
          );
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: accent,
        borderRadius: BorderRadius.circular(
          clip ? ArchiveDesign.coverRadius : 0,
        ),
      ),
      child: !clip
          ? face
          : ClipRRect(
              borderRadius: BorderRadius.circular(ArchiveDesign.coverRadius),
              child: face,
            ),
    );
  }
}

/// Extends subtle, low-saturation cover ambience behind floating controls.
class CoverGlow extends StatelessWidget {
  const CoverGlow(this.novel, {super.key});

  final Novel novel;

  @override
  Widget build(BuildContext context) {
    if (novel.coverUrl == null || !PerformanceScope.of(context).blur) {
      return const SizedBox.shrink();
    }
    final dark = Theme.of(context).brightness == Brightness.dark;
    final background = dark ? ArchiveDesign.darkBackground : ArchiveDesign.background;
    final local = novel.coverUrl!.startsWith('wenku-local:');
    return FutureBuilder<Uint8List?>(
      future: local
          ? LocalBookMedia.loadCover(novel.coverUrl!)
          : LegacyCover.bytes(novel.id),
      builder: (context, snapshot) {
        final bytes = snapshot.data;
        if (bytes == null || bytes.isEmpty) return const SizedBox.shrink();
        return ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (rect) {
            final top = MediaQuery.viewPaddingOf(context).top;
            // Fade within the header, while the layer itself spans the screen.
            // There is no fractional-height clipping edge below the app bar.
            return LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: const [
                Colors.white,
                Colors.white,
                Colors.transparent,
                Colors.transparent,
              ],
              stops: [
                0,
                ((top + 48) / rect.height).clamp(0.0, 1.0),
                ((top + 210) / rect.height).clamp(0.0, 1.0),
                1,
              ],
            ).createShader(rect);
          },
          child: ClipRect(
            child: Stack(
              fit: StackFit.expand,
              children: [
                ImageFiltered(
                  imageFilter: ImageFilter.blur(
                    sigmaX: 34,
                    sigmaY: 34,
                    tileMode: TileMode.clamp,
                  ),
                  // Preserve 44% editorial color saturation rather than harsh
                  // monochrome grayscale, letting cover hues softly bloom.
                  child: ColorFiltered(
                    colorFilter: const ColorFilter.matrix([
                      .5591, .4005, .0404, 0, 0,
                      .1191, .8405, .0404, 0, 0,
                      .1191, .4005, .4804, 0, 0,
                      0, 0, 0, 1, 0,
                    ]),
                    child: Image.memory(bytes, fit: BoxFit.cover),
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        background.withValues(alpha: dark ? .52 : .56),
                        background.withValues(alpha: dark ? .84 : .86),
                        background,
                      ],
                      stops: const [0, .58, 1],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Consistent recovery/empty states use the same typography, spacing and glass
/// action as the rest of the app, rather than unrelated stock dialog styles.
class ContentNotice extends StatelessWidget {
  const ContentNotice({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.onRetry,
    this.actionLabel = '重试',
    this.secondaryActionLabel,
    this.onSecondaryAction,
  });
  final IconData icon;
  final String title;
  final String? message;
  final VoidCallback? onRetry;
  final String actionLabel;
  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryAction;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: Icon(
              icon,
              size: 34,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          Semantics(
            header: true,
            child: AppText(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            ),
          ),
          if (message != null) ...[
            const SizedBox(height: 8),
            AppText(
              message!,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.6,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (onRetry != null ||
              (onSecondaryAction != null && secondaryActionLabel != null)) ...[
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                if (onRetry != null)
                  GlassTextButton(
                    tone: GlassButtonTone.primary,
                    onPressed: onRetry,
                    child: AppText(actionLabel),
                  ),
                if (onSecondaryAction != null && secondaryActionLabel != null)
                  GlassTextButton(
                    onPressed: onSecondaryAction,
                    child: AppText(secondaryActionLabel!),
                  ),
              ],
            ),
          ],
        ],
      ),
    ),
  );
}

PageRoute<T> softRoute<T>(
  Widget page, {
  bool reduceMotion = false,
  bool paperFlight = false,
  bool predictiveBack = true,
  Rect? originRect,
}) => _NovelPageRoute<T>(
  page: page,
  reduceMotion: reduceMotion,
  paperFlight: paperFlight,
  predictiveBack: predictiveBack,
  originRect: originRect,
);

/// Tracks active bottom-sheet presentation depth so the underlying page can
/// subtly recede in scale when a modal sheet rises (paused during live reader
/// previews and untouched by anchored dropdown menus).
abstract final class GlassSheetDepth {
  static final depth = ValueNotifier<double>(0);
  static final _sources = <ValueListenable<double>>[];

  static void attach(ValueListenable<double> source) {
    if (_sources.contains(source)) return;
    _sources.add(source);
    source.addListener(_recompute);
    _recompute();
  }

  static void detach(ValueListenable<double> source) {
    if (!_sources.remove(source)) return;
    source.removeListener(_recompute);
    _recompute();
  }

  static void _recompute() {
    var peak = 0.0;
    for (final source in _sources) {
      final value = source.value.clamp(0.0, 1.0);
      if (value > peak) peak = value;
    }
    if ((depth.value - peak).abs() > .0005 || (peak == 0 && depth.value != 0)) {
      depth.value = peak;
    }
  }
}

/// Applies subtle composited scale depth behind active modal sheets.
/// Uses a RenderProxyBox so the child widget tree never changes shape
/// (preserving child State) and incurs zero compositing cost at rest.
class GlassSheetDepthHost extends SingleChildRenderObjectWidget {
  const GlassSheetDepthHost({super.key, required super.child});

  bool _enabled(BuildContext context) =>
      !MediaQuery.disableAnimationsOf(context) &&
      PerformanceScope.of(context).motion;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderGlassSheetDepth(
        depth: GlassSheetDepth.depth,
        enabled: _enabled(context),
      );

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderObject renderObject,
  ) {
    (renderObject as _RenderGlassSheetDepth)
      ..depth = GlassSheetDepth.depth
      ..enabled = _enabled(context);
  }
}

class _RenderGlassSheetDepth extends RenderProxyBox {
  _RenderGlassSheetDepth({
    required ValueListenable<double> depth,
    required bool enabled,
  }) : _depth = depth,
       _enabled = enabled;

  ValueListenable<double> _depth;
  bool _enabled;
  final LayerHandle<TransformLayer> _transformLayer =
      LayerHandle<TransformLayer>();
  final LayerHandle<ClipRRectLayer> _clipLayer = LayerHandle<ClipRRectLayer>();

  set depth(ValueListenable<double> value) {
    if (identical(_depth, value)) return;
    if (attached) _depth.removeListener(markNeedsPaint);
    _depth = value;
    if (attached) _depth.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  set enabled(bool value) {
    if (_enabled == value) return;
    _enabled = value;
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _depth.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _depth.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void dispose() {
    _transformLayer.layer = null;
    _clipLayer.layer = null;
    super.dispose();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) return;
    final raw = _enabled ? _depth.value : 0.0;
    if (raw <= .001) {
      _transformLayer.layer = null;
      _clipLayer.layer = null;
      context.paintChild(child!, offset);
      return;
    }
    final eased = Curves.easeOutCubic.transform(raw.clamp(0.0, 1.0));
    final scale = 1 - .022 * eased;
    final cx = size.width / 2;
    final cy = size.height / 2;
    final matrix = Matrix4.identity()
      ..setEntry(0, 0, scale)
      ..setEntry(1, 1, scale)
      ..setEntry(0, 3, cx * (1 - scale))
      ..setEntry(1, 3, cy * (1 - scale));
    final bounds = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      bounds,
      Radius.circular(18 * eased),
    );
    _transformLayer.layer = context.pushTransform(
      needsCompositing,
      offset,
      matrix,
      (ctx, off) {
        _clipLayer.layer = ctx.pushClipRRect(
          needsCompositing,
          off,
          bounds,
          rrect,
          (inner, innerOffset) => inner.paintChild(child!, innerOffset),
          oldLayer: _clipLayer.layer,
        );
      },
      oldLayer: _transformLayer.layer,
    );
  }
}

enum _PredictiveBackPhase { idle, dragging, canceling, committing }

/// App-wide switch for Android 14+ predictive back.
///
/// Lives outside the widget tree so already-pushed routes observe a change
/// immediately, without needing a rebuild or an app restart. When off, an edge
/// swipe still pops the route through the regular interactive back gesture;
/// only the shrinking-card preview (which disables Heroes for the duration of
/// the drag) is skipped, so a shared-element flight keeps its own choreography.
abstract final class PredictiveBackPreference {
  static final enabled = ValueNotifier<bool>(true);

  /// Test seam: routes created before a preference change must keep their own
  /// captured value unless the global switch is adopted.
  static bool adoptGlobal = true;

  static void sync(bool value) {
    if (enabled.value != value) enabled.value = value;
  }
}

class _PredictiveBackRouteHost extends StatefulWidget {
  const _PredictiveBackRouteHost({
    required this.route,
    required this.animation,
    required this.secondaryAnimation,
    required this.reduceMotion,
    required this.predictiveBack,
    required this.standardChild,
    required this.rawChild,
  });

  final PageRoute<dynamic> route;
  final Animation<double> animation;
  final Animation<double> secondaryAnimation;
  final bool reduceMotion;
  final bool predictiveBack;
  final Widget standardChild;
  final Widget rawChild;

  @override
  State<_PredictiveBackRouteHost> createState() =>
      _PredictiveBackRouteHostState();
}

class _PredictiveBackRouteHostState extends State<_PredictiveBackRouteHost>
    with WidgetsBindingObserver {
  _PredictiveBackPhase _phase = _PredictiveBackPhase.idle;
  PredictiveBackEvent? _startEvent;
  PredictiveBackEvent? _currentEvent;
  double _commitStartScale = 1.0;
  Offset _commitStartOffset = Offset.zero;
  double _commitStartRadius = 0.0;
  double _commitEdgeDir = 1.0;
  bool _thresholdHapticFired = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.animation.addStatusListener(_onAnimationStatus);
    // Live preference changes must reach routes that are already on the stack.
    PredictiveBackPreference.enabled.addListener(_onPreferenceChanged);
  }

  void _onPreferenceChanged() {
    if (!mounted) return;
    // A running drag is finished by the platform; just re-evaluate eligibility.
    if (_phase != _PredictiveBackPhase.idle) return;
    setState(() {});
  }

  bool get _canPredict =>
      (PredictiveBackPreference.adoptGlobal
          ? PredictiveBackPreference.enabled.value
          : widget.predictiveBack) &&
      !widget.reduceMotion &&
      !MediaQuery.disableAnimationsOf(context) &&
      widget.route.isCurrent &&
      widget.route.popGestureEnabled;

  @override
  void didUpdateWidget(covariant _PredictiveBackRouteHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation) {
      oldWidget.animation.removeStatusListener(_onAnimationStatus);
      widget.animation.addStatusListener(_onAnimationStatus);
    }
  }

  void _onAnimationStatus(AnimationStatus status) {
    if (_phase == _PredictiveBackPhase.idle || !mounted) return;
    if (status == AnimationStatus.completed ||
        status == AnimationStatus.dismissed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || widget.route.popGestureInProgress) return;
        if (_phase != _PredictiveBackPhase.idle) {
          setState(() {
            _phase = _PredictiveBackPhase.idle;
            _startEvent = null;
            _currentEvent = null;
          });
        }
      });
    }
  }

  @override
  void dispose() {
    PredictiveBackPreference.enabled.removeListener(_onPreferenceChanged);
    widget.animation.removeStatusListener(_onAnimationStatus);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  bool handleStartBackGesture(PredictiveBackEvent backEvent) {
    if (backEvent.isButtonEvent || !mounted || !_canPredict) {
      return false;
    }
    widget.route.handleStartBackGesture(progress: 1.0 - backEvent.progress);
    _thresholdHapticFired = false;
    setState(() {
      _phase = _PredictiveBackPhase.dragging;
      _startEvent = backEvent;
      _currentEvent = backEvent;
    });
    return true;
  }

  @override
  void handleUpdateBackGestureProgress(PredictiveBackEvent backEvent) {
    if (_phase != _PredictiveBackPhase.dragging || !mounted) return;
    if (!_thresholdHapticFired && backEvent.progress >= 0.45) {
      _thresholdHapticFired = true;
      unawaited(HapticFeedback.lightImpact());
    }
    widget.route.handleUpdateBackGestureProgress(
      progress: 1.0 - backEvent.progress,
    );
    setState(() {
      _currentEvent = backEvent;
    });
  }

  @override
  void handleCancelBackGesture() {
    if (_phase == _PredictiveBackPhase.idle || !mounted) return;
    _thresholdHapticFired = false;
    widget.route.handleCancelBackGesture();
    setState(() {
      _phase = _PredictiveBackPhase.canceling;
    });
  }

  @override
  void handleCommitBackGesture() {
    if (_phase == _PredictiveBackPhase.idle || !mounted) return;
    final size = MediaQuery.sizeOf(context);
    final raw = (1.0 - widget.animation.value).clamp(0.0, 1.0);
    final eased = Curves.easeOutCubic.transform(raw);
    _commitEdgeDir = _currentEvent?.swipeEdge == SwipeEdge.right ? -1.0 : 1.0;
    _commitStartScale = 1.0 - 0.11 * eased;
    _commitStartOffset = _dragOffset(size, eased, _commitEdgeDir);
    _commitStartRadius = 30.0 * eased;
    setState(() {
      _phase = _PredictiveBackPhase.committing;
    });
    widget.route.handleCommitBackGesture();
  }

  Offset _dragOffset(Size size, double eased, double edgeDir) {
    final xShift = edgeDir * (size.width * 0.085) * eased;
    final startY = _startEvent?.touchOffset?.dy ?? 0.0;
    final currentY = _currentEvent?.touchOffset?.dy ?? startY;
    final rawDy = currentY - startY;
    final yMax = size.height * 0.055;
    final yNorm = (rawDy.abs() / math.max(1.0, size.height)).clamp(0.0, 1.0);
    // Multiply by eased so cancelling a diagonal swipe settles Y smoothly to 0.
    final yShift = Curves.easeOut.transform(yNorm) * rawDy.sign * yMax * eased;
    return Offset(xShift, yShift);
  }

  @override
  Widget build(BuildContext context) {
    final predictiveActive =
        _phase != _PredictiveBackPhase.idle &&
        widget.route.popGestureInProgress;
    if (!predictiveActive) {
      if (_phase != _PredictiveBackPhase.idle) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || widget.route.popGestureInProgress) return;
          if (_phase != _PredictiveBackPhase.idle) {
            setState(() {
              _phase = _PredictiveBackPhase.idle;
              _startEvent = null;
              _currentEvent = null;
            });
          }
        });
      }
      return widget.standardChild;
    }

    final dark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context);
    final deviceRadii = MediaQuery.displayCornerRadiiOf(context);
    final targetRadii = deviceRadii ?? BorderRadius.circular(30.0);

    return AnimatedBuilder(
      animation: widget.animation,
      child: HeroMode(enabled: false, child: widget.rawChild),
      builder: (context, content) {
        final raw = (1.0 - widget.animation.value).clamp(0.0, 1.0);
        final double scale;
        final Offset offset;
        final double radiusFactor;
        final double shadowAlpha;

        if (_phase == _PredictiveBackPhase.committing) {
          final commitT = Curves.easeInOutCubic.transform(raw);
          scale =
              _commitStartScale +
              (_commitStartScale * 0.92 - _commitStartScale) * commitT;
          // Slide completely past the trailing edge with opaque geometry — never
          // wrap live LiquidGlass/BackdropFilter chrome in an Opacity saveLayer.
          offset = Offset(
            _commitStartOffset.dx +
                _commitEdgeDir * (size.width * 1.08) * commitT,
            _commitStartOffset.dy * (1.0 - commitT * 0.35),
          );
          final startFactor = (_commitStartRadius / 30.0).clamp(0.0, 1.0);
          radiusFactor = startFactor + (1.0 - startFactor) * commitT;
          shadowAlpha = (1.0 - commitT) * (dark ? 0.44 : 0.20);
        } else {
          final eased = Curves.easeOutCubic.transform(raw);
          final edgeDir =
              _currentEvent?.swipeEdge == SwipeEdge.right ? -1.0 : 1.0;
          scale = 1.0 - 0.11 * eased;
          offset = _dragOffset(size, eased, edgeDir);
          radiusFactor = eased;
          shadowAlpha = eased * (dark ? 0.46 : 0.22);
        }

        final borderRadius =
            BorderRadius.lerp(BorderRadius.zero, targetRadii, radiusFactor)!;
        final Widget card = DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: borderRadius,
            boxShadow: shadowAlpha > 0.005
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: shadowAlpha),
                      blurRadius: 34,
                      spreadRadius: -2,
                      offset: const Offset(0, 10),
                    ),
                  ]
                : const [],
          ),
          child: ClipRRect(borderRadius: borderRadius, child: content),
        );
        return Transform.translate(
          offset: offset,
          child: Transform.scale(
            scale: scale,
            alignment: Alignment.center,
            child: card,
          ),
        );
      },
    );
  }
}

class _NovelPageRoute<T> extends CupertinoPageRoute<T> {
  _NovelPageRoute({
    required Widget page,
    required this.reduceMotion,
    required this.paperFlight,
    required this.predictiveBack,
    this.originRect,
  }) : super(
         builder: (_) => RouteGlassAppearance(
           child: RepaintBoundary(child: GlassSheetDepthHost(child: page)),
         ),
       );

  final bool reduceMotion;
  final bool paperFlight;
  final bool predictiveBack;
  final Rect? originRect;

  @override
  Duration get transitionDuration => reduceMotion
      ? Duration.zero
      : paperFlight
      ? NovelMotion.coverFlight
      : NovelMotion.routeEnter;

  @override
  Duration get reverseTransitionDuration => reduceMotion
      ? Duration.zero
      : paperFlight
      ? NovelMotion.coverReturn
      : NovelMotion.exit;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (reduceMotion || MediaQuery.disableAnimationsOf(context)) {
      return child;
    }
    final Widget standard;
    if (originRect != null) {
      // Seamless source-rect expansion (e.g., Detail cover -> Fullscreen cover
      // gallery) without nesting Hero widgets or wrapping live LiquidGlass
      // chrome in an Opacity saveLayer, while still supporting Android
      // Predictive Back via _PredictiveBackRouteHost below.
      final origin = originRect!;
      final screen = MediaQuery.sizeOf(context);
      final screenCenter = Offset(screen.width / 2, screen.height / 2);
      final originScale = math
          .min(
            origin.width / math.max(1.0, screen.width),
            origin.height / math.max(1.0, screen.height),
          )
          .clamp(0.18, 0.85);
      final delta = origin.center - screenCenter;
      standard = AnimatedBuilder(
        animation: animation,
        child: child,
        builder: (context, content) {
          final raw = animation.value.clamp(0.0, 1.0);
          final eased = Curves.easeOutCubic.transform(raw);
          final scale = originScale + (1.0 - originScale) * eased;
          final offset = Offset.lerp(delta, Offset.zero, eased)!;
          final radius = 14.0 * (1.0 - eased);
          Widget result = content!;
          if (radius > 0.2) {
            result = ClipRRect(
              borderRadius: BorderRadius.circular(radius),
              child: result,
            );
          }
          return Transform.translate(
            offset: offset,
            child: Transform.scale(scale: scale, child: result),
          );
        },
      );
    } else if (paperFlight) {
      standard = super.buildTransitions(
        context,
        animation,
        secondaryAnimation,
        child,
      );
    } else {
      // Preserve Cupertino's 1:1 interactive edge swipe-back gesture while
      // enriching standard route transitions via a single paint-only
      // RenderProxyBox: zero per-frame widget rebuilds, zero tree-shape
      // mutations, zero full-screen ClipRRect/BoxShadow saveLayers.
      final dark = Theme.of(context).brightness == Brightness.dark;
      final enhanced = _RouteDepthSurface(
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        dark: dark,
        child: child,
      );
      standard = super.buildTransitions(
        context,
        animation,
        secondaryAnimation,
        enhanced,
      );
    }
    // Hoist RouteGlassMotionScope ABOVE _PredictiveBackRouteHost so toggling
    // between standardChild and rawChild never disposes/remounts the scope.
    return RouteGlassMotionScope(
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      useModalRoute: false,
      child: _PredictiveBackRouteHost(
        route: this,
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        reduceMotion: reduceMotion,
        predictiveBack: predictiveBack,
        standardChild: standard,
        rawChild: child,
      ),
    );
  }
}

/// Paint-only depth parallax, dim veil, and leading-edge gradient shadow for
/// [_NovelPageRoute]. Avoids per-frame widget rebuilds and full-screen
/// [ClipRRect]/[BoxShadow] saveLayers over live liquid-glass surfaces.
class _RouteDepthSurface extends SingleChildRenderObjectWidget {
  const _RouteDepthSurface({
    required this.animation,
    required this.secondaryAnimation,
    required this.dark,
    required super.child,
  });

  final Animation<double> animation;
  final Animation<double> secondaryAnimation;
  final bool dark;

  @override
  _RenderRouteDepthSurface createRenderObject(BuildContext context) =>
      _RenderRouteDepthSurface(
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        dark: dark,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderRouteDepthSurface renderObject,
  ) {
    renderObject.update(
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      dark: dark,
    );
  }
}

class _RenderRouteDepthSurface extends RenderProxyBox {
  _RenderRouteDepthSurface({
    required Animation<double> animation,
    required Animation<double> secondaryAnimation,
    required bool dark,
  }) : _animation = animation,
       _secondaryAnimation = secondaryAnimation,
       _dark = dark;

  Animation<double> _animation;
  Animation<double> _secondaryAnimation;
  bool _dark;
  final _transformLayer = LayerHandle<TransformLayer>();

  void _tick() => markNeedsPaint();

  void update({
    required Animation<double> animation,
    required Animation<double> secondaryAnimation,
    required bool dark,
  }) {
    if (!identical(_animation, animation)) {
      if (attached) _animation.removeListener(_tick);
      _animation = animation;
      if (attached) _animation.addListener(_tick);
    }
    if (!identical(_secondaryAnimation, secondaryAnimation)) {
      if (attached) _secondaryAnimation.removeListener(_tick);
      _secondaryAnimation = secondaryAnimation;
      if (attached) _secondaryAnimation.addListener(_tick);
    }
    if (_dark != dark) {
      _dark = dark;
    }
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _animation.addListener(_tick);
    _secondaryAnimation.addListener(_tick);
  }

  @override
  void detach() {
    _animation.removeListener(_tick);
    _secondaryAnimation.removeListener(_tick);
    super.detach();
  }

  @override
  void dispose() {
    _transformLayer.layer = null;
    super.dispose();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null || size.isEmpty) return;
    final enter = _animation.value.clamp(0.0, 1.0);
    final leave = _secondaryAnimation.value.clamp(0.0, 1.0);
    final hasLeadingShadow = enter > 0.001 && enter < 0.999;
    final hasLeaveDepth = leave > 0.001;

    if (!hasLeadingShadow && !hasLeaveDepth) {
      _transformLayer.layer = null;
      super.paint(context, offset);
      return;
    }

    void paintWithEdgeShadow(PaintingContext ctx, Offset off) {
      if (hasLeadingShadow) {
        final edgeAlpha =
            math.sin(enter * math.pi) * (_dark ? 0.28 : 0.12);
        if (edgeAlpha > 0.002) {
          const shadowWidth = 18.0;
          final shadowRect = Rect.fromLTWH(
            off.dx - shadowWidth,
            off.dy,
            shadowWidth,
            size.height,
          );
          ctx.canvas.drawRect(
            shadowRect,
            Paint()
              ..shader = LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  Colors.transparent,
                  Colors.black.withValues(alpha: edgeAlpha),
                ],
              ).createShader(shadowRect),
          );
        }
      }
      super.paint(ctx, off);
    }

    if (!hasLeaveDepth) {
      _transformLayer.layer = null;
      paintWithEdgeShadow(context, offset);
      return;
    }

    final easedLeave = Curves.easeOutCubic.transform(leave);
    final depthScale = 1.0 - 0.024 * easedLeave;
    final scrimAlpha = easedLeave * (_dark ? 0.22 : 0.09);
    final cx = size.width / 2;
    final cy = size.height / 2;
    final matrix = Matrix4.identity()
      ..setEntry(0, 0, depthScale)
      ..setEntry(1, 1, depthScale)
      ..setEntry(0, 3, cx * (1.0 - depthScale))
      ..setEntry(1, 3, cy * (1.0 - depthScale));

    _transformLayer.layer = context.pushTransform(
      needsCompositing,
      offset,
      matrix,
      (ctx, off) {
        paintWithEdgeShadow(ctx, off);
        if (scrimAlpha > 0.002) {
          ctx.canvas.drawRect(
            off & size,
            Paint()..color = Colors.black.withValues(alpha: scrimAlpha),
          );
        }
      },
      oldLayer: _transformLayer.layer,
    );
  }
}

Future<T?> showJellySheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool reduceMotion = false,
  ValueListenable<bool>? previewing,
  double? heightFactor,
  Widget Function(Widget)? surfaceWrapper,
}) => _showGlassOverlay<T>(
  context: context,
  builder: builder,
  reduceMotion: reduceMotion,
  kind: GlassOverlayKind.sheet,
  previewing: previewing,
  heightFactor: heightFactor,
  surfaceWrapper: surfaceWrapper,
);

/// The trigger holds its layout slot while its material stretches into the
/// route. Restore it after the reverse transition, never behind a second lens.
///
/// Uses a zero-saveLayer [RenderProxyBox] paint skip rather than [Opacity],
/// keeping resting glass buttons inside their enclosing [lgw.GlassBackdropGroup].
class GlassMenuAnchor extends StatefulWidget {
  const GlassMenuAnchor({super.key, required this.child});
  final Widget child;

  /// Whether the enclosing [GlassMenuAnchor] is currently hiding its trigger
  /// slot (exposed for widget tests).
  static bool isOpenOf(BuildContext context) =>
      context.findAncestorStateOfType<_GlassMenuAnchorState>()?.open ?? false;

  @override
  State<GlassMenuAnchor> createState() => _GlassMenuAnchorState();
}

class _GlassMenuAnchorState extends State<GlassMenuAnchor> {
  bool open = false;

  void setOpen(bool value) {
    if (mounted && open != value) setState(() => open = value);
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: open,
    child: ExcludeFocus(
      excluding: open,
      child: ExcludeSemantics(
        excluding: open,
        child: _GlassMenuSlotHidden(hidden: open, child: widget.child),
      ),
    ),
  );
}

class _GlassMenuSlotHidden extends SingleChildRenderObjectWidget {
  const _GlassMenuSlotHidden({required this.hidden, required super.child});

  final bool hidden;

  @override
  _RenderGlassMenuSlotHidden createRenderObject(BuildContext context) =>
      _RenderGlassMenuSlotHidden(hidden: hidden);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderGlassMenuSlotHidden renderObject,
  ) {
    renderObject.hidden = hidden;
  }
}

class _RenderGlassMenuSlotHidden extends RenderProxyBox {
  _RenderGlassMenuSlotHidden({required bool hidden}) : _hidden = hidden;

  bool _hidden;
  bool get hidden => _hidden;
  set hidden(bool value) {
    if (_hidden == value) return;
    _hidden = value;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_hidden) return;
    super.paint(context, offset);
  }
}

final _activeGlassOverlays = Expando<bool>('active-glass-overlay');

Future<T?> showGlassMenu<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool reduceMotion = false,
}) async {
  if (!context.mounted) return null;
  if (_activeGlassOverlays[context] == true) return null;
  final owner = context.findAncestorStateOfType<_GlassMenuAnchorState>();
  if (owner?.open ?? false) return null;
  final navigator = Navigator.of(context);
  final box = context.findRenderObject();
  final overlay = navigator.overlay?.context.findRenderObject();
  if (box is! RenderBox ||
      overlay is! RenderBox ||
      !box.attached ||
      !box.hasSize ||
      box.size.isEmpty) {
    return null;
  }
  final appearance = GlassAppearance.of(context);
  GlassMenuSource? source;
  void capture(Element element) {
    if (source != null) return;
    final widget = element.widget;
    if (widget is LiquidGlass) {
      source = GlassMenuSource(
        radius: widget.radius,
        thickness: widget.thickness,
        blur: widget.blur ?? 0,
        foreground: InheritedTheme.capture(
          from: element,
          to: navigator.context,
        ).wrap(Padding(padding: widget.padding, child: widget.child)),
      );
      return;
    }
    element.visitChildElements(capture);
  }

  capture(context as Element);
  final route = _GlassOverlayRoute<T>(
    builder: builder,
    reduceMotion: reduceMotion || MediaQuery.disableAnimationsOf(context),
    appearance: appearance,
    themes: InheritedTheme.capture(from: context, to: navigator.context),
    kind: GlassOverlayKind.menu,
    // Layout, stretching and hit testing all use the owning Overlay's space.
    // A global offset is wrong for an inset/scaled/nested Navigator.
    anchor: MatrixUtils.transformRect(
      box.getTransformTo(overlay),
      Offset.zero & box.size,
    ),
    anchorBox: box,
    source: source,
  );
  owner?.setOpen(true);
  _activeGlassOverlays[context] = true;
  try {
    FocusManager.instance.primaryFocus?.unfocus();
    final result = await navigator.push<T>(route);
    await route.completed;
    return result;
  } finally {
    _activeGlassOverlays[context] = false;
    owner?.setOpen(false);
  }
}

Future<T?> _showGlassOverlay<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  required bool reduceMotion,
  required GlassOverlayKind kind,
  Rect? anchor,
  ValueListenable<bool>? previewing,
  double? heightFactor,
  Widget Function(Widget)? surfaceWrapper,
}) async {
  if (!context.mounted) return null;
  if (_activeGlassOverlays[context] == true) return null;
  final navigator = Navigator.of(context);
  final route = _GlassOverlayRoute<T>(
    builder: builder,
    kind: kind,
    anchor: anchor,
    reduceMotion: reduceMotion || MediaQuery.disableAnimationsOf(context),
    appearance: GlassAppearance.of(context),
    themes: InheritedTheme.capture(from: context, to: navigator.context),
    previewing: previewing,
    heightFactor: heightFactor,
    surfaceWrapper: surfaceWrapper,
  );
  _activeGlassOverlays[context] = true;
  try {
    FocusManager.instance.primaryFocus?.unfocus();
    final result = await navigator.push<T>(route);
    // Do not reflow/load the obscured page during the reverse animation.
    await route.completed;
    return result;
  } finally {
    _activeGlassOverlays[context] = false;
  }
}

class GlassOverlaySurface extends StatefulWidget {
  const GlassOverlaySurface({
    super.key,
    required this.child,
    this.preserveOptics = false,
    this.morph,
    this.transparent = false,
  });
  final Widget child;
  final bool preserveOptics;
  final NativeGlassMorph? morph;
  final bool transparent;

  @override
  State<GlassOverlaySurface> createState() => _GlassOverlaySurfaceState();
}

class _GlassOverlaySurfaceState extends State<GlassOverlaySurface> {
  // Keep the active slider/gesture state when switching between the filtered
  // surface and its transparent preview, including lightweight renderers.
  final _contentKey = GlobalKey();
  @override
  Widget build(BuildContext context) => LiquidGlass(
    transparent: widget.transparent,
    radius: 28,
    thickness: 20,
    elevated: true,
    preserveOptics: widget.preserveOptics,
    morph: widget.morph,
    // Panels pass the full slider blur (`0..24`) into EasyGlassOptics's
    // Weber-Fechner perceptual curve so softening progresses evenly from
    // `0` to `24` with no dead cap at the midpoint.
    blur: GlassAppearance.of(context).blur,
    child: KeyedSubtree(key: _contentKey, child: widget.child),
  );
}

class GlassMenuSource {
  const GlassMenuSource({
    required this.foreground,
    this.radius = 24,
    this.thickness = 20,
    this.blur = 0,
  });
  final Widget foreground;
  final double radius;
  final double thickness;
  final double blur;
}

/// Both the route and rendering fixtures use this same material/content split.
class GlassMenuSurface extends StatelessWidget {
  const GlassMenuSurface({
    super.key,
    required this.animation,
    required this.anchor,
    required this.child,
    this.source,
    this.reduceMotion = false,
  });
  final Animation<double> animation;
  final Rect anchor;
  final Widget child;
  final GlassMenuSource? source;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    final reduced = reduceMotion || MediaQuery.disableAnimationsOf(context);
    return GlassOverlaySurface(
      preserveOptics: true,
      morph: reduced
          ? null
          : NativeGlassMorph(
              animation: animation,
              radius: source?.radius ?? 24,
              thickness: source?.thickness ?? 20,
              blur: source?.blur ?? 0,
            ),
      child: reduced
          ? child
          : GlassMenuContents(
              animation: animation,
              sourceSize: anchor.size,
              sourceRadius: source?.radius ?? 24,
              source: source?.foreground ?? const SizedBox.shrink(),
              child: ArchiveMotionScope(animation: animation, child: child),
            ),
    );
  }
}

class GlassMenuItem extends StatelessWidget {
  const GlassMenuItem({
    super.key,
    required this.label,
    required this.onPressed,
    this.selected = false,
    this.destructive = false,
    this.order = 0,
  });
  final String label;
  final VoidCallback onPressed;
  final bool selected;
  final bool destructive;
  final int order;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accentFill = destructive
        ? scheme.error
        : ArchiveDesign.accentColor(scheme.brightness);
    final selectedForeground = destructive
        ? scheme.onError
        : (scheme.brightness == Brightness.dark ? ink : Colors.white);
    final normalColor = destructive ? scheme.error : null;
    return Semantics(
      button: true,
      selected: selected,
      child: JellyTapSurface(
        onTap: () {
          if (destructive) {
            unawaited(HapticFeedback.mediumImpact());
          } else {
            unawaited(HapticFeedback.selectionClick());
          }
          onPressed();
        },
        child: GlassForeground(
          child: ArchivePart(
            start: .05 + order.clamp(0, 8) * .028,
            end: .58 + order.clamp(0, 8) * .028,
            child: Container(
              constraints: const BoxConstraints(minHeight: 52),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: selected ? accentFill : Colors.transparent,
                borderRadius: BorderRadius.circular(ArchiveDesign.panelRadius),
              ),
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: SizedBox(
                      width: 4,
                      height: 4,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: selected
                              ? selectedForeground
                              : (destructive
                                    ? scheme.error.withValues(alpha: .8)
                                    : scheme.onSurfaceVariant.withValues(
                                        alpha: .7,
                                      )),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: AppText(
                      label,
                      style: TextStyle(
                        color: selected ? selectedForeground : normalColor,
                        fontSize: 14,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                  if (selected)
                    ExcludeSemantics(
                      child: Icon(
                        CupertinoIcons.check_mark,
                        size: 17,
                        color: selectedForeground,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GlassOverlayRoute<T> extends PopupRoute<T> {
  _GlassOverlayRoute({
    required this.builder,
    required this.kind,
    required this.reduceMotion,
    required this.appearance,
    required this.themes,
    this.anchor,
    this.anchorBox,
    this.source,
    this.previewing,
    this.heightFactor,
    this.surfaceWrapper,
  });
  final WidgetBuilder builder;
  final GlassOverlayKind kind;
  final bool reduceMotion;
  final GlassAppearance appearance;
  final CapturedThemes themes;
  final Rect? anchor;
  final RenderBox? anchorBox;
  final GlassMenuSource? source;
  final ValueListenable<bool>? previewing;
  final double? heightFactor;
  final Widget Function(Widget)? surfaceWrapper;

  final _sheetDepth = ValueNotifier<double>(0);
  double _sheetDragRatio = 0;

  void _syncSheetDepth() {
    if (kind != GlassOverlayKind.sheet || reduceMotion) {
      _sheetDepth.value = 0;
      return;
    }
    final base = (previewing?.value ?? false) ? 0.0 : (animation?.value ?? 0.0);
    _sheetDepth.value = (base * (1.0 - _sheetDragRatio)).clamp(0.0, 1.0);
  }

  void _onSheetDragProgress(double ratio) {
    final next = ratio.clamp(0.0, 1.0);
    if ((next - _sheetDragRatio).abs() < 0.002) return;
    _sheetDragRatio = next;
    _syncSheetDepth();
  }

  void _previewChanged() {
    _syncSheetDepth();
    changedInternalState();
  }

  @override
  void install() {
    super.install();
    previewing?.addListener(_previewChanged);
    if (kind == GlassOverlayKind.sheet && !reduceMotion) {
      animation?.addListener(_syncSheetDepth);
      GlassSheetDepth.attach(_sheetDepth);
    }
  }

  @override
  void dispose() {
    previewing?.removeListener(_previewChanged);
    animation?.removeListener(_syncSheetDepth);
    GlassSheetDepth.detach(_sheetDepth);
    _sheetDepth.dispose();
    super.dispose();
  }

  @override
  Duration get transitionDuration =>
      reduceMotion ? Duration.zero : NovelMotion.enter;
  @override
  Duration get reverseTransitionDuration =>
      reduceMotion ? Duration.zero : NovelMotion.exit;
  @override
  bool get barrierDismissible => true;
  @override
  Color get barrierColor {
    if (kind == GlassOverlayKind.menu || (previewing?.value ?? false)) {
      return Colors.transparent;
    }
    final brightness = navigator?.context != null
        ? Theme.of(navigator!.context).brightness
        : WidgetsBinding.instance.platformDispatcher.platformBrightness;
    return Colors.black.withValues(
      alpha: brightness == Brightness.dark ? .34 : .16,
    );
  }
  @override
  String get barrierLabel => '关闭弹层';

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final overlay =
        navigator!.overlay!.context.findRenderObject()! as RenderBox;
    final trigger = anchorBox;
    final origin = trigger != null && trigger.attached && trigger.hasSize
        ? MatrixUtils.transformRect(
            trigger.getTransformTo(overlay),
            Offset.zero & trigger.size,
          )
        : anchor;
    final material = GlassOverlayTransition(
      animation: animation,
      kind: kind,
      reduceMotion: reduceMotion,
      anchor: origin,
      coordinateSpace: overlay,
      child: kind == GlassOverlayKind.sheet
          ? _GlassSheet(
              reduceMotion: reduceMotion,
              previewing: previewing,
              onDragProgress: _onSheetDragProgress,
              child: ArchiveMotionScope(
                animation: animation,
                enabled: !reduceMotion,
                child: Builder(builder: builder),
              ),
            )
          : GlassMenuSurface(
              animation: animation,
              anchor: origin!,
              source: source,
              reduceMotion: reduceMotion,
              child: SingleChildScrollView(
                primary: false,
                padding: const EdgeInsets.all(8),
                child: ArchiveMotionScope(
                  animation: animation,
                  enabled: !reduceMotion,
                  child: Builder(builder: builder),
                ),
              ),
            ),
    );
    final surface = surfaceWrapper?.call(material) ?? material;
    return themes.wrap(
      RouteGlassMotionScope(
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        useModalRoute: false,
        child: GlassAppearance(
          blur: appearance.blur,
          opacity: appearance.opacity,
          child: Material(
          type: MaterialType.transparency,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final safe = _popupSafeRect(
                overlay,
                constraints.biggest,
                MediaQuery.of(context),
              );
              if (kind == GlassOverlayKind.menu) {
                return CustomSingleChildLayout(
                  delegate: _GlassMenuPlacement(origin!, safe),
                  child: surface,
                );
              }
              final width = math.min(440.0, math.max(0.0, safe.width - 24));
              final height = math.max(0.0, safe.height - 22);
              return Stack(
                children: [
                  Positioned(
                    left: safe.center.dx - width / 2,
                    bottom:
                        math.max(0, constraints.maxHeight - safe.bottom) + 10,
                    width: width,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: height),
                      child: heightFactor == null
                          ? surface
                          : SizedBox(
                              height: math.min(760, height * heightFactor!),
                              child: surface,
                            ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
      ),
    );
  }
}

// Window insets are expressed in view coordinates, not an inset Navigator's
// local coordinates. Intersect once; do not add keyboard + bottom safe area.
Rect _popupSafeRect(RenderBox overlay, Size size, MediaQueryData media) {
  final padding = media.padding;
  final keyboard = media.viewInsets;
  final left = math.max(padding.left, keyboard.left);
  final top = math.max(padding.top, keyboard.top);
  final global = Rect.fromLTRB(
    left,
    top,
    math.max(left, media.size.width - math.max(padding.right, keyboard.right)),
    math.max(
      top,
      media.size.height - math.max(padding.bottom, keyboard.bottom),
    ),
  );
  final inverse = Matrix4.tryInvert(overlay.getTransformTo(null));
  final local = inverse == null
      ? Rect.zero
      : MatrixUtils.transformRect(inverse, global);
  final clipped = local.intersect(Offset.zero & size);
  if (clipped.width >= 0 && clipped.height >= 0) return clipped;
  return Rect.fromLTWH(
    local.left.clamp(0, size.width),
    local.top.clamp(0, size.height),
    0,
    0,
  );
}

class _GlassMenuPlacement extends SingleChildLayoutDelegate {
  _GlassMenuPlacement(this.anchor, this.safe);
  final Rect anchor;
  final Rect safe;
  Rect get available => Rect.fromLTWH(
    safe.left + math.min(12, safe.width / 2),
    safe.top + math.min(12, safe.height / 2),
    math.max(0, safe.width - 24),
    math.max(0, safe.height - 24),
  );
  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(
        minWidth: math.min(248, available.width),
        maxWidth: math.min(248, available.width),
        maxHeight: available.height,
      );

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final area = available;
    final x = (anchor.right - childSize.width).clamp(
      area.left,
      math.max(area.left, area.right - childSize.width),
    );
    final below = anchor.top;
    final y = below + childSize.height <= area.bottom
        ? below
        : anchor.bottom - childSize.height;
    return Offset(
      x.toDouble(),
      y.clamp(area.top, math.max(area.top, area.bottom - childSize.height)),
    );
  }

  @override
  bool shouldRelayout(_GlassMenuPlacement oldDelegate) =>
      anchor != oldDelegate.anchor || safe != oldDelegate.safe;
}

class _GlassSheet extends StatefulWidget {
  const _GlassSheet({
    required this.child,
    required this.reduceMotion,
    this.previewing,
    this.onDragProgress,
  });
  final Widget child;
  final bool reduceMotion;
  final ValueListenable<bool>? previewing;
  final ValueChanged<double>? onDragProgress;
  @override
  State<_GlassSheet> createState() => _GlassSheetState();
}

class _GlassSheetState extends State<_GlassSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _drag = AnimationController.unbounded(
    vsync: this,
  )..addListener(_notifyDragProgress);
  final _surfaceKey = GlobalKey();
  bool _cancelled = false;

  void _notifyDragProgress() {
    final cb = widget.onDragProgress;
    if (cb == null) return;
    final box = _surfaceKey.currentContext?.findRenderObject() as RenderBox?;
    final height = box != null && box.hasSize ? box.size.height : 360.0;
    cb((_drag.value / math.max(120.0, height)).clamp(0.0, 1.0));
  }

  @override
  void dispose() {
    _drag.removeListener(_notifyDragProgress);
    _drag.dispose();
    super.dispose();
  }

  double _rawDrag = 0;
  int _restoreToken = 0;

  void _restore([double velocity = 0]) {
    _rawDrag = 0;
    final token = ++_restoreToken;
    if (widget.reduceMotion || MediaQuery.disableAnimationsOf(context)) {
      _drag.value = 0;
    } else {
      _drag
          .animateWith(
            SpringSimulation(
              NovelMotion.crispSpring,
              _drag.value,
              0,
              velocity.clamp(-2400.0, 2400.0),
            ),
          )
          .whenComplete(() {
            if (mounted && token == _restoreToken && _drag.value.abs() < .05) {
              _drag.value = 0;
            }
          });
    }
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _cancelled = false,
    onPointerCancel: (_) => _cancelled = true,
    child: GestureDetector(
      onVerticalDragStart: (_) {
        _restoreToken++;
        _drag.stop();
        _rawDrag = _drag.value;
      },
      onVerticalDragUpdate: (details) {
        _rawDrag += details.delta.dy;
        // Downward drag follows 1:1; upward overdrag yields rubber-band tension.
        _drag.value = _rawDrag >= 0
            ? _rawDrag
            : -20 * (1 - math.exp(_rawDrag / 85));
      },
      onVerticalDragEnd: (details) {
        if (_cancelled) {
          _restore();
          return;
        }
        final box =
            _surfaceKey.currentContext!.findRenderObject()! as RenderBox;
        final velocity = details.primaryVelocity ?? 0;
        if (velocity > 550 || _drag.value > box.size.height * .24) {
          Navigator.of(context).pop();
        } else {
          _restore(velocity);
        }
      },
      onVerticalDragCancel: _restore,
      child: AnimatedBuilder(
        animation: _drag,
        child: ValueListenableBuilder<bool>(
          valueListenable:
              widget.previewing ?? const AlwaysStoppedAnimation(false),
          builder: (context, previewing, child) => GlassOverlaySurface(
            key: _surfaceKey,
            transparent: previewing,
            child: child!,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 11),
              ValueListenableBuilder<bool>(
                valueListenable:
                    widget.previewing ?? const AlwaysStoppedAnimation(false),
                builder: (context, previewing, child) =>
                    Opacity(opacity: previewing ? 0 : 1, child: child),
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Theme.of(
                      context,
                    ).colorScheme.onSurface.withValues(alpha: .22),
                    borderRadius: BorderRadius.circular(2.5),
                  ),
                ),
              ),
              Flexible(child: widget.child),
            ],
          ),
        ),
        builder: (context, child) => Transform.translate(
          key: const ValueKey('glass-sheet-drag'),
          offset: Offset(0, _drag.value),
          child: child,
        ),
      ),
    ),
  );
}

Future<bool> confirmNovelAction(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = '取消',
  bool reduceMotion = false,
  bool destructive = true,
}) async =>
    await showJellySheet<bool>(
      context: context,
      reduceMotion: reduceMotion,
      builder: (sheet) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppText(
              title,
              style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 14),
            Flexible(
              fit: FlexFit.loose,
              child: SingleChildScrollView(
                child: AppText(
                  message,
                  style: const TextStyle(height: 1.6),
                ),
              ),
            ),
            const SizedBox(height: 24),
            GlassTextButton(
              tone: destructive
                  ? GlassButtonTone.destructive
                  : GlassButtonTone.primary,
              onPressed: () {
                if (destructive) unawaited(HapticFeedback.mediumImpact());
                Navigator.pop(sheet, true);
              },
              child: AppText(confirmLabel),
            ),
            const SizedBox(height: 8),
            GlassTextButton(
              onPressed: () => Navigator.pop(sheet, false),
              child: AppText(cancelLabel),
            ),
          ],
        ),
      ),
    ) ==
    true;
