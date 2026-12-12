import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as lgw;

import 'performance_preferences.dart';

/// Calibrated dual-theme liquid-glass optical profiles for
/// `liquid_glass_widgets`.
///
/// Maps Wenku8's warm archival milk-white (light) and quiet smoked-obsidian
/// (dark) surfaces onto both Impeller's 3D Snell refraction shader and Skia's
/// lightweight shader with balanced, low-glare specular lighting.
abstract final class EasyGlassOptics {
  static const ui.Color darkSmokedBase = ui.Color(0xFF2B2B29);
  static const ui.Color darkOverlayBase = ui.Color(0xFF232321);
  static const ui.Color lightMilkBase = ui.Color(0xFFFEFDF8);

  /// Resolving one surface's settings costs several `pow`/`lerp`/`clamp`
  /// passes, and a screen rebuilds the same button, pill and dock surfaces over
  /// and over with identical inputs. Memoize the pure result so repeated builds
  /// reuse one [lgw.LiquidGlassSettings] instance instead of recomputing it.
  static final _surfaceCache = <_SurfaceKey, lgw.LiquidGlassSettings>{};
  static final _controlCache = <_ControlKey, lgw.LiquidGlassSettings>{};
  static const _maxCacheEntries = 96;

  static int get debugCacheSize =>
      _surfaceCache.length + _controlCache.length;

  static void clearCache() {
    _surfaceCache.clear();
    _controlCache.clear();
  }

  static V _remember<K, V>(Map<K, V> cache, K key, V value) {
    if (cache.length >= _maxCacheEntries) cache.remove(cache.keys.first);
    cache[key] = value;
    return value;
  }

  static bool _isChromatic(ui.Color color) {
    final maxC = math.max(color.r, math.max(color.g, color.b));
    final minC = math.min(color.r, math.min(color.g, color.b));
    return (maxC - minC) > 0.04;
  }

  /// Perceptually uniform Weber-Fechner exponential curve mapping the user's
  /// `0..24` blur slider to optical Gaussian sigma (`0..maxSigma`).
  ///
  /// Equal slider increments multiply `(sigma + c)` by a constant ratio so
  /// fine glyphs soften gently in `0..8`, medium bands diffuse across `8..16`,
  /// and broad color fields keep deepening all the way through `16..24`.
  static double resolveBlurSigma(
    double sliderBlur, {
    double maxSigma = 28.0,
    double k = 3.2,
  }) {
    final t = (sliderBlur / 24.0).clamp(0.0, 1.0);
    if (t <= 0.0001) return 0.0;
    return maxSigma * (math.exp(k * t) - 1.0) / (math.exp(k) - 1.0);
  }

  /// Perceptually balanced power curve mapping the user's `0..1` opacity slider
  /// smoothly from crystal-clear (`0.0`) to solid opaque (`1.0`).
  ///
  /// Avoids an abrupt milky/smoked jump in `0%..25%` while preserving strong,
  /// continuous progression all the way through `65%..100%` (default `87%`
  /// resolves to `~0.75` dark / `~0.76` light).
  static double resolveBodyAlpha({
    required double rawOpacity,
    required bool isDark,
  }) {
    final o = rawOpacity.clamp(0.0, 1.0);
    if (o <= 0.0001) return 0.0;
    if (o >= 0.9999) return 1.0;
    return math.pow(o, isDark ? 2.05 : 1.95).toDouble().clamp(0.0, 1.0);
  }

  /// Resolves calibrated [lgw.LiquidGlassSettings] for an [EasyGlassSurface].
  static lgw.LiquidGlassSettings resolveSurfaceSettings({
    required ui.Color tint,
    required bool isDark,
    required double thickness,
    required double blur,
    required double refractiveIndex,
    required double emission,
    required double activation,
    required bool highContrast,
  }) {
    final key = _SurfaceKey(
      tint,
      isDark,
      thickness,
      blur,
      refractiveIndex,
      emission,
      activation,
      highContrast,
    );
    final cached = _surfaceCache[key];
    if (cached != null) return cached;
    return _remember(
      _surfaceCache,
      key,
      _resolveSurfaceSettings(
        tint: tint,
        isDark: isDark,
        thickness: thickness,
        blur: blur,
        refractiveIndex: refractiveIndex,
        emission: emission,
        activation: activation,
        highContrast: highContrast,
      ),
    );
  }

  static lgw.LiquidGlassSettings _resolveSurfaceSettings({
    required ui.Color tint,
    required bool isDark,
    required double thickness,
    required double blur,
    required double refractiveIndex,
    required double emission,
    required double activation,
    required bool highContrast,
  }) {
    final active = activation.clamp(0.0, 1.0);
    final rawOpacity = tint.a.clamp(0.0, 1.0);
    final chromatic = _isChromatic(tint);

    if (highContrast) {
      return lgw.LiquidGlassSettings(
        glassColor: tint.withValues(alpha: rawOpacity > 0 ? 1.0 : 0.0),
        bodyMode: lgw.GlassBodyMode.clear,
        thickness: 0.0,
        blur: 0.0,
        refractiveIndex: 1.0,
        lensModel: lgw.GlassLensModel.spherical,
        lightIntensity: 0.0,
        ambientStrength: 0.0,
        fresnelStrength: 0.0,
        rimLight: 0.0,
        rimShade: 0.0,
        edgeAbsorption: 0.0,
        chromaticAberration: 0.0,
        saturation: 1.0,
        glowIntensity: 0.0,
        shadowElevation: 0.0,
        shadow: const <BoxShadow>[],
      );
    }

    final effectiveBlur = resolveBlurSigma(blur);
    final blurFactor = (effectiveBlur / 28.0).clamp(0.0, 1.0);
    final bodyAlpha = resolveBodyAlpha(rawOpacity: rawOpacity, isDark: isDark);

    // Continuous color transition with blur (zero step jump at blur 0 -> 1).
    final neutralDark = ui.Color.lerp(
      darkSmokedBase,
      darkOverlayBase,
      blurFactor * 0.55,
    )!;
    final ui.Color baseRgb;
    if (chromatic) {
      baseRgb = isDark
          ? ui.Color.lerp(neutralDark, tint.withValues(alpha: 1.0), 0.42)!
          : tint.withValues(alpha: 1.0);
    } else {
      baseRgb = isDark ? neutralDark : lightMilkBase;
    }

    // Subtle press/activation emission lift scaled with bodyAlpha so near-clear
    // glass doesn't show a sudden threshold jump.
    final rawEmission = isDark
        ? (active * 0.032).clamp(0.0, 0.04)
        : (emission * 0.65 + active * 0.025).clamp(0.0, 0.045);
    final emissionLift = math.min(rawEmission, bodyAlpha * 0.35);
    final glassColor = emissionLift > 0.001 && bodyAlpha > 0.001
        ? ui.Color.alphaBlend(
            const ui.Color(0xFFFFFFFF).withValues(alpha: emissionLift),
            baseRgb.withValues(alpha: bodyAlpha),
          )
        : baseRgb.withValues(alpha: bodyAlpha);

    // Keep refracting bevels >= 30 pt (sizeAdaptive scales compact pills
    // proportionally) so Snell meniscus bending wraps cleanly along curved
    // rims and swells subtly under touch/drag.
    final effectiveThickness = thickness <= 0.01
        ? 0.0
        : (math.max(thickness, 30.0) + blurFactor * 4.0 + active * 6.0).clamp(
            0.0,
            42.0,
          );

    // Crown-glass Snell refraction (`~1.35` at rest, swelling toward `1.47`
    // under touch/drag) combined with subtle edge-weighted chromatic
    // dispersion (`0` in the flat interior, delicate prism bend only at the
    // curved rim) delivers physical liquid-glass edge deformation without
    // paraxial's bright dark-mode thumb washout.
    final effectiveIor = (1.0 + (refractiveIndex - 1.0) * 1.05 + active * 0.12)
        .clamp(1.18, 1.52);
    final edgeDispersion =
        ((isDark ? 0.045 : 0.035) + active * 0.045).clamp(0.0, 0.12);

    return lgw.LiquidGlassSettings(
      glassColor: glassColor,
      bodyMode: lgw.GlassBodyMode.clear,
      thickness: effectiveThickness,
      blur: effectiveBlur,
      refractiveIndex: effectiveIor,
      lensModel: lgw.GlassLensModel.spherical,
      sizeAdaptive: true,
      lightAngle: (42.0 + active * 8.0) * math.pi / 180.0,
      lightIntensity: (isDark ? 0.065 : 0.14) + active * (isDark ? 0.11 : 0.15),
      ambientStrength: isDark ? 0.014 : 0.055,
      fresnelStrength: (isDark ? 0.15 : 0.22) + active * (isDark ? 0.14 : 0.18),
      rimLight: (isDark ? 0.13 : 0.78) + active * (isDark ? 0.12 : 0.16),
      rimShade: isDark ? 0.0 : 0.15,
      rimShadeEnds: 0.30,
      edgeAbsorption: isDark ? 0.042 : 0.028,
      chromaticAberration: edgeDispersion,
      saturation: isDark ? 1.20 : 1.26,
      glowIntensity: (isDark ? 0.12 : 0.20) + active * (isDark ? 0.24 : 0.30),
      specularSharpness: lgw.GlassSpecularSharpness.medium,
      // LiquidGlass paints its own exterior even-odd drop shadow outside the
      // glass silhouette so the lens never refracts its own shadow.
      shadowElevation: 0.0,
      shadow: const <BoxShadow>[],
    );
  }

  /// Resolves calibrated [lgw.LiquidGlassSettings] for interactive package
  /// controls (`AppGlassSwitch`, `AppGlassSlider`, `AppGlassSegments`).
  static lgw.LiquidGlassSettings resolveControlSettings({
    required bool isDark,
    required double opacity,
    required double blur,
    required bool highContrast,
    bool plate = false,
    ui.Color? tint,
  }) {
    final key = _ControlKey(isDark, opacity, blur, highContrast, plate, tint);
    final cached = _controlCache[key];
    if (cached != null) return cached;
    return _remember(
      _controlCache,
      key,
      _resolveControlSettings(
        isDark: isDark,
        opacity: opacity,
        blur: blur,
        highContrast: highContrast,
        plate: plate,
        tint: tint,
      ),
    );
  }

  static lgw.LiquidGlassSettings _resolveControlSettings({
    required bool isDark,
    required double opacity,
    required double blur,
    required bool highContrast,
    required bool plate,
    ui.Color? tint,
  }) {
    if (highContrast) {
      return lgw.LiquidGlassSettings(
        glassColor: isDark ? darkSmokedBase : lightMilkBase,
        bodyMode: lgw.GlassBodyMode.clear,
        thickness: 0.0,
        blur: 0.0,
        refractiveIndex: 1.0,
        lensModel: lgw.GlassLensModel.spherical,
        lightIntensity: 0.0,
        ambientStrength: 0.0,
        fresnelStrength: 0.0,
        rimLight: 0.0,
        rimShade: 0.0,
        edgeAbsorption: 0.0,
        chromaticAberration: 0.0,
        saturation: 1.0,
        shadowElevation: 0.0,
        shadow: const <BoxShadow>[],
      );
    }

    // The reader injects a GlassPalette so controls follow the chosen paper.
    // Falling back to the fixed milk/smoked bases made the slider ignore
    // parchment, sage and night papers.
    final baseRgb = tint ?? (isDark ? darkSmokedBase : lightMilkBase);
    final alpha = plate
        ? resolveBodyAlpha(rawOpacity: opacity, isDark: isDark)
        : (isDark ? 0.10 : 0.16);
    return lgw.LiquidGlassSettings(
      glassColor: baseRgb.withValues(alpha: alpha),
      bodyMode: lgw.GlassBodyMode.clear,
      thickness: plate ? 30.0 : 22.0,
      blur: plate ? resolveBlurSigma(blur, maxSigma: 20.0, k: 3.0) : 0.0,
      refractiveIndex: plate ? 1.34 : 1.28,
      lensModel: lgw.GlassLensModel.spherical,
      sizeAdaptive: true,
      lightAngle: 42.0 * math.pi / 180.0,
      lightIntensity: isDark ? 0.07 : 0.14,
      ambientStrength: isDark ? 0.015 : 0.055,
      fresnelStrength: isDark ? 0.16 : 0.24,
      rimLight: isDark ? 0.14 : 0.70,
      rimShade: isDark ? 0.0 : 0.14,
      rimShadeEnds: 0.30,
      edgeAbsorption: isDark ? 0.036 : 0.024,
      chromaticAberration: isDark ? 0.035 : 0.025,
      saturation: isDark ? 1.18 : 1.24,
      shadowElevation: 0.0,
      shadow: const <BoxShadow>[],
    );
  }
}

@immutable
class _SurfaceKey {
  const _SurfaceKey(
    this.tint,
    this.isDark,
    this.thickness,
    this.blur,
    this.refractiveIndex,
    this.emission,
    this.activation,
    this.highContrast,
  );
  final ui.Color tint;
  final bool isDark, highContrast;
  final double thickness, blur, refractiveIndex, emission, activation;

  @override
  bool operator ==(Object other) =>
      other is _SurfaceKey &&
      tint == other.tint &&
      isDark == other.isDark &&
      thickness == other.thickness &&
      blur == other.blur &&
      refractiveIndex == other.refractiveIndex &&
      emission == other.emission &&
      activation == other.activation &&
      highContrast == other.highContrast;

  @override
  int get hashCode => Object.hash(
    tint,
    isDark,
    thickness,
    blur,
    refractiveIndex,
    emission,
    activation,
    highContrast,
  );
}

@immutable
class _ControlKey {
  const _ControlKey(
    this.isDark,
    this.opacity,
    this.blur,
    this.highContrast,
    this.plate,
    this.tint,
  );
  final bool isDark, highContrast, plate;
  final double opacity, blur;
  final ui.Color? tint;

  @override
  bool operator ==(Object other) =>
      other is _ControlKey &&
      isDark == other.isDark &&
      opacity == other.opacity &&
      blur == other.blur &&
      highContrast == other.highContrast &&
      plate == other.plate &&
      tint == other.tint;

  @override
  int get hashCode =>
      Object.hash(isDark, opacity, blur, highContrast, plate, tint);
}

/// Temporarily steps live liquid-glass surfaces down to
/// [lgw.GlassQuality.standard] (single-pass 2D shader) while an ancestor route
/// push/pop or tab transition is actively animating, then restores
/// [lgw.GlassQuality.premium] 3D refraction immediately once motion settles.
class GlassMotionQualityScope extends InheritedWidget {
  const GlassMotionQualityScope({
    super.key,
    required this.transitioning,
    required super.child,
  });

  final bool transitioning;

  static bool isTransitioning(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<GlassMotionQualityScope>()
          ?.transitioning ??
      false;

  @override
  bool updateShouldNotify(GlassMotionQualityScope oldWidget) =>
      transitioning != oldWidget.transitioning;
}

/// Observes a route's primary/secondary animations (plus an optional extra
/// controller such as a tab switch animation) and notifies
/// [GlassMotionQualityScope] ONLY when the boolean transitioning state flips
/// (`false -> true` at start, `true -> false` at settle — zero per-frame
/// rebuilds).
class RouteGlassMotionScope extends StatefulWidget {
  const RouteGlassMotionScope({
    super.key,
    required this.child,
    this.animation,
    this.secondaryAnimation,
    this.extraAnimation,
    this.extraAnimations,
    this.useModalRoute = true,
  });

  final Widget child;
  final Animation<double>? animation;
  final Animation<double>? secondaryAnimation;
  final Animation<double>? extraAnimation;
  final List<Animation<double>>? extraAnimations;
  final bool useModalRoute;

  @override
  State<RouteGlassMotionScope> createState() => _RouteGlassMotionScopeState();
}

class _RouteGlassMotionScopeState extends State<RouteGlassMotionScope> {
  Animation<double>? _primary;
  Animation<double>? _secondary;
  Animation<double>? _extra;
  List<Animation<double>> _extras = const [];
  bool _transitioning = false;

  static bool _isInFlight(Animation<double>? animation) {
    if (animation == null) return false;
    final status = animation.status;
    if (status == AnimationStatus.forward ||
        status == AnimationStatus.reverse) {
      return true;
    }
    final value = animation.value;
    return value > 0.001 && value < 0.999;
  }

  bool _computeTransitioning() =>
      _isInFlight(_primary) ||
      _isInFlight(_secondary) ||
      _isInFlight(_extra) ||
      _extras.any(_isInFlight);

  void _syncListeners(BuildContext context) {
    final route = widget.useModalRoute ? ModalRoute.of(context) : null;
    final nextPrimary = widget.animation ?? route?.animation;
    final nextSecondary = widget.secondaryAnimation ?? route?.secondaryAnimation;
    final nextExtra = widget.extraAnimation;
    final nextExtras = widget.extraAnimations ?? const <Animation<double>>[];
    _rebind(_primary, nextPrimary, (v) => _primary = v);
    _rebind(_secondary, nextSecondary, (v) => _secondary = v);
    _rebind(_extra, nextExtra, (v) => _extra = v);
    if (!_sameAnimations(_extras, nextExtras)) {
      for (final a in _extras) {
        a.removeListener(_handleTick);
        a.removeStatusListener(_handleStatus);
      }
      _extras = List<Animation<double>>.of(nextExtras);
      for (final a in _extras) {
        a.addListener(_handleTick);
        a.addStatusListener(_handleStatus);
      }
    }
    _transitioning = _computeTransitioning();
  }

  static bool _sameAnimations(
    List<Animation<double>> a,
    List<Animation<double>> b,
  ) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!identical(a[i], b[i])) return false;
    }
    return true;
  }

  void _rebind(
    Animation<double>? current,
    Animation<double>? next,
    void Function(Animation<double>?) assign,
  ) {
    if (identical(current, next)) return;
    current?.removeListener(_handleTick);
    current?.removeStatusListener(_handleStatus);
    assign(next);
    next?.addListener(_handleTick);
    next?.addStatusListener(_handleStatus);
  }

  void _handleStatus(AnimationStatus _) => _handleTick();

  void _handleTick() {
    if (!mounted) return;
    final next = _computeTransitioning();
    if (next != _transitioning) {
      setState(() => _transitioning = next);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncListeners(context);
  }

  @override
  void didUpdateWidget(RouteGlassMotionScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncListeners(context);
  }

  @override
  void dispose() {
    _primary?.removeListener(_handleTick);
    _primary?.removeStatusListener(_handleStatus);
    _secondary?.removeListener(_handleTick);
    _secondary?.removeStatusListener(_handleStatus);
    _extra?.removeListener(_handleTick);
    _extra?.removeStatusListener(_handleStatus);
    for (final a in _extras) {
      a.removeListener(_handleTick);
      a.removeStatusListener(_handleStatus);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GlassMotionQualityScope(
    transitioning: _transitioning,
    child: widget.child,
  );
}

/// Live liquid-glass surface powered by `liquid_glass_widgets`.
///
/// On Impeller (Android), [lgw.AdaptiveGlass] renders the package's full 3D
/// optical refraction and specular rim pipeline at rest, and steps down to
/// single-pass [lgw.GlassQuality.standard] while an ancestor transition is in
/// flight; on Skia/tests it degrades automatically to
/// [lgw.LightweightLiquidGlass] without exceptions or idle tickers. The app
/// continues to own gestures, layout, and menu motion.
class EasyGlassSurface extends StatelessWidget {
  const EasyGlassSurface({
    super.key,
    required this.child,
    required this.radius,
    required this.thickness,
    required this.blur,
    required this.refractiveIndex,
    required this.tint,
    required this.emission,
    required this.activation,
    this.independent = false,
    this.physicalOptics = false,
    this.dark,
  });

  final Widget child;
  final double radius;
  final double thickness;
  final double blur;
  final double refractiveIndex;
  final ui.Color tint;
  final double emission;
  final double activation;
  final bool independent;
  final bool physicalOptics;
  final bool? dark;

  @override
  Widget build(BuildContext context) {
    final active = activation.clamp(0.0, 1.0);
    final isDark = dark ?? (tint.computeLuminance() < 0.35);
    final highContrast = MediaQuery.highContrastOf(context);
    final perfGlass = PerformanceScope.of(context).glass;
    final quality = highContrast || !perfGlass
        ? lgw.GlassQuality.minimal
        : GlassMotionQualityScope.isTransitioning(context)
        ? lgw.GlassQuality.standard
        : lgw.GlassQuality.premium;

    final settings = EasyGlassOptics.resolveSurfaceSettings(
      tint: tint,
      isDark: isDark,
      thickness: thickness,
      blur: blur,
      refractiveIndex: refractiveIndex,
      emission: emission,
      activation: active,
      highContrast: highContrast,
    );

    final shape = lgw.LiquidRoundedSuperellipse(borderRadius: radius);

    // Nested controls inside a glass container get a fresh GlassBackdropGroup
    // so they share ONE read of the finished parent surface instead of
    // sampling the parent's pre-glass backdrop.
    final nestedChild = lgw.GlassBackdropGroup(child: child);

    final lens = lgw.AdaptiveGlass(
      shape: shape,
      settings: settings,
      quality: quality,
      useOwnLayer: true,
      clipExpansion: EdgeInsets.zero,
      glowIntensity: active * (isDark ? 0.28 : 0.40),
      isInteractive: active > 0,
      child: physicalOptics ? const SizedBox.expand() : nestedChild,
    );

    final surface = physicalOptics
        ? Stack(
            fit: StackFit.passthrough,
            children: [
              Positioned.fill(child: lens),
              nestedChild,
            ],
          )
        : lens;

    // GlassBackdropGroup keeps the same element subtree when `enabled` flips,
    // so an active TextField inside a morphing glass bar retains focus & state.
    return lgw.GlassBackdropGroup(
      enabled: !independent,
      joinEnclosing: true,
      child: surface,
    );
  }
}

/// Shares a single [BackdropKey] among non-overlapping top/bottom scroll edges
/// without mixing them into the page's glass control [lgw.GlassBackdropGroup].
///
/// For floating top/bottom glass chrome (such as a header + dock), wrap the
/// scrollable backdrop and floating overlay in [EasyGlassHoistedLayer] so all
/// non-overlapping glass controls share a single Pass-1/Pass-2 backdrop batch.
class EasyGlassHoistedLayer extends StatelessWidget {
  const EasyGlassHoistedLayer({
    super.key,
    required this.backdrop,
    required this.overlay,
    this.enabled = true,
  });

  final Widget backdrop;
  final Widget overlay;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final batch =
        enabled && const bool.fromEnvironment('GLASS_BATCH', defaultValue: true);
    return lgw.GlassBackdropGroup.hoisted(
      enabled: batch,
      backdrop: backdrop,
      overlay: overlay,
    );
  }
}

/// Shares a single [BackdropKey] among non-overlapping top/bottom scroll edges
/// without mixing them into the page's glass control [lgw.GlassBackdropGroup].
class EasyScrollEdgeGroup extends StatefulWidget {
  const EasyScrollEdgeGroup({
    super.key,
    required this.child,
    this.enabled = true,
  });

  final Widget child;
  final bool enabled;

  static BackdropKey? keyOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_EasyScrollEdgeScope>()
      ?.backdropKey;

  @override
  State<EasyScrollEdgeGroup> createState() => _EasyScrollEdgeGroupState();
}

class _EasyScrollEdgeGroupState extends State<EasyScrollEdgeGroup> {
  final BackdropKey _backdropKey = BackdropKey();

  @override
  Widget build(BuildContext context) {
    final existing = EasyScrollEdgeGroup.keyOf(context);
    final effectiveKey = widget.enabled ? (existing ?? _backdropKey) : null;
    return _EasyScrollEdgeScope(
      backdropKey: effectiveKey,
      child: widget.child,
    );
  }
}

class _EasyScrollEdgeScope extends InheritedWidget {
  const _EasyScrollEdgeScope({
    required this.backdropKey,
    required super.child,
  });

  final BackdropKey? backdropKey;

  @override
  bool updateShouldNotify(_EasyScrollEdgeScope oldWidget) =>
      backdropKey != oldWidget.backdropKey;
}

/// Graduated scroll-edge backdrop blur powered by `liquid_glass_widgets`'s
/// two-pass separable [lgw.ProgressiveBlur] shader (with uniform BackdropFilter
/// fallback on non-Impeller backends, and zero ShaderMask artifacts).
class EasyScrollEdge extends StatelessWidget {
  const EasyScrollEdge({
    super.key,
    required this.blur,
    required this.plateau,
    required this.fromBottom,
    required this.child,
  });

  final double blur, plateau;
  final bool fromBottom;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final edgeKey = EasyScrollEdgeGroup.keyOf(context);
    return Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(
          // Keep scroll edges completely off the page's glass control batch.
          child: lgw.GlassBackdropGroup(
            enabled: false,
            child: IgnorePointer(
              child: _ScrollEdgeBackdrop(
                blur: blur,
                plateau: plateau,
                fromBottom: fromBottom,
                sharedBackdropKey: edgeKey,
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class _ScrollEdgeBackdrop extends StatelessWidget {
  const _ScrollEdgeBackdrop({
    required this.blur,
    required this.plateau,
    required this.fromBottom,
    required this.sharedBackdropKey,
  });

  final double blur;
  final double plateau;
  final bool fromBottom;
  final BackdropKey? sharedBackdropKey;

  bool _hasTranslucentOpacityAncestor(BuildContext context) {
    var translucent = false;
    context.visitAncestorElements((element) {
      final widget = element.widget;
      if (widget is Opacity && widget.opacity < 1.0) {
        translucent = true;
        return false;
      }
      if (widget is FadeTransition && widget.opacity.value < 1.0) {
        translucent = true;
        return false;
      }
      final ro = element.renderObject;
      if (ro is RenderOpacity && ro.opacity < 1.0) {
        translucent = true;
        return false;
      }
      if (ro is RenderAnimatedOpacity && ro.opacity.value < 1.0) {
        translucent = true;
        return false;
      }
      return true;
    });
    return translucent;
  }

  @override
  Widget build(BuildContext context) {
    final canShare =
        sharedBackdropKey != null && !_hasTranslucentOpacityAncestor(context);
    // Steeper top falloff ensures Impeller's real progressive blur feathers out
    // cleanly above the first resting content card (toolbar + 20px) while still
    // softly obscuring content that scrolls underneath the header controls.
    final falloff = fromBottom
        ? (plateau >= 24 ? 1.55 : 1.85)
        : (plateau >= 24 ? 2.35 : 2.65);
    final effectiveSigma = fromBottom
        ? blur
        : EasyGlassOptics.resolveBlurSigma(blur, maxSigma: 36.0, k: 2.3);
    final edgeBlur = lgw.ProgressiveBlur(
      maxSigma: effectiveSigma,
      falloff: falloff,
      direction: fromBottom
          ? lgw.ProgressiveBlurDirection.bottomToTop
          : lgw.ProgressiveBlurDirection.topToBottom,
      backdropKey: canShare ? sharedBackdropKey : null,
    );
    if (ui.ImageFilter.isShaderFilterSupported) {
      return edgeBlur;
    }
    // On non-Impeller backends (Skia/headless tests), lgw.ProgressiveBlur falls
    // back to a uniform BackdropFilter across its entire bounds without fade.
    // Confine the fallback to the status/toolbar zone so resting page headers
    // and top cards are never smeared by a blunt rectangular blur band.
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxH = constraints.maxHeight;
        final fallbackHeight = maxH.isFinite
            ? math.min(maxH, plateau + (fromBottom ? 56.0 : 62.0))
            : plateau + (fromBottom ? 56.0 : 62.0);
        return Align(
          alignment: fromBottom ? Alignment.bottomCenter : Alignment.topCenter,
          child: SizedBox(
            width: double.infinity,
            height: fallbackHeight,
            child: edgeBlur,
          ),
        );
      },
    );
  }
}
