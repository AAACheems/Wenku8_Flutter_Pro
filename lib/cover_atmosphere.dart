import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'archive_design.dart';
import 'catalog.dart';
import 'legacy_cover.dart';
import 'local_book_media.dart';

/// Extracts and caches calm editorial ambient hues from book covers.
/// Never blocks layout/paint: renders immediately with a normalized fallback
/// from [Novel.colors] and cross-fades once decoded thumbnail bytes settle.
abstract final class CoverAtmosphere {
  static final _cache = <_AtmosphereKey, Color?>{};
  static final _pending = <_AtmosphereKey, Future<Color?>>{};
  static const _maxEntries = 64;

  static Color accentFallback(Brightness brightness) =>
      ArchiveDesign.accentColor(brightness);

  /// Clamps any vivid or dark artwork color into a restrained editorial range.
  static Color normalize(Color color, Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final hsl = HSLColor.fromColor(color);
    if (hsl.saturation < 0.06) {
      return accentFallback(brightness);
    }
    return hsl
        .withSaturation(hsl.saturation.clamp(dark ? 0.28 : 0.24, dark ? 0.50 : 0.44))
        .withLightness(hsl.lightness.clamp(dark ? 0.56 : 0.42, dark ? 0.72 : 0.58))
        .toColor();
  }

  /// Immediate synchronous hue before any cover bitmap is decoded.
  static Color fallback(Novel novel, Brightness brightness) {
    for (final candidate in novel.colors) {
      final hsl = HSLColor.fromColor(candidate);
      if (hsl.saturation >= 0.08) return normalize(candidate, brightness);
    }
    return accentFallback(brightness);
  }

  static Color? peek(Novel novel, Brightness brightness, {Uint8List? bytes}) {
    final source = bytes ?? _peekBytes(novel);
    if (source == null) return null;
    final key = _AtmosphereKey.of(novel.id, source);
    if (!_cache.containsKey(key)) return null;
    final raw = _cache.remove(key);
    _cache[key] = raw;
    return raw == null ? null : normalize(raw, brightness);
  }

  static Future<Color> resolve(
    Novel novel,
    Brightness brightness, {
    Uint8List? bytes,
  }) async {
    final source = bytes ?? _peekBytes(novel);
    if (source == null || source.isEmpty) return fallback(novel, brightness);
    final key = _AtmosphereKey.of(novel.id, source);
    if (_cache.containsKey(key)) {
      final raw = _cache.remove(key);
      _cache[key] = raw;
      return raw == null ? fallback(novel, brightness) : normalize(raw, brightness);
    }
    final raw = await _pending.putIfAbsent(key, () => _decodeDominant(source));
    _pending.remove(key);
    _remember(key, raw);
    return raw == null ? fallback(novel, brightness) : normalize(raw, brightness);
  }

  static void clearCache() {
    _cache.clear();
    _pending.clear();
  }

  static Uint8List? _peekBytes(Novel novel) =>
      LocalBookMedia.peek(novel.coverUrl) ?? LegacyCover.peek(novel.id);

  static void _remember(_AtmosphereKey key, Color? value) {
    _cache.remove(key);
    _cache[key] = value;
    while (_cache.length > _maxEntries) {
      _cache.remove(_cache.keys.first);
    }
  }

  static Future<Color?> _decodeDominant(Uint8List bytes) async {
    ui.Codec? codec;
    ui.Image? image;
    try {
      codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: 24,
        targetHeight: 32,
      );
      final frame = await codec.getNextFrame();
      image = frame.image;
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (data == null) return null;
      return extractFromRgba(data.buffer.asUint8List());
    } catch (_) {
      return null;
    } finally {
      image?.dispose();
      codec?.dispose();
    }
  }

  /// Pure chromatic bucket extractor suitable for unit tests and fast downsampled frames.
  static Color? extractFromRgba(Uint8List rgba) {
    if (rgba.length < 4) return null;
    final weights = List<double>.filled(12, 0);
    final sinSum = List<double>.filled(12, 0);
    final cosSum = List<double>.filled(12, 0);
    final satSum = List<double>.filled(12, 0);
    final lightSum = List<double>.filled(12, 0);

    for (var i = 0; i + 3 < rgba.length; i += 4) {
      final a = rgba[i + 3];
      if (a < 128) continue;
      final r = rgba[i] / 255.0;
      final g = rgba[i + 1] / 255.0;
      final b = rgba[i + 2] / 255.0;
      final maxC = math.max(r, math.max(g, b));
      final minC = math.min(r, math.min(g, b));
      final l = (maxC + minC) / 2.0;
      if (l < 0.08 || l > 0.92) continue;
      final delta = maxC - minC;
      if (delta < 0.04) continue;
      final s = l > 0.5 ? delta / (2.0 - maxC - minC) : delta / (maxC + minC);
      if (s < 0.12) continue;

      double hue;
      if (maxC == r) {
        hue = ((g - b) / delta) % 6.0;
      } else if (maxC == g) {
        hue = (b - r) / delta + 2.0;
      } else {
        hue = (r - g) / delta + 4.0;
      }
      hue *= 60.0;
      if (hue < 0) hue += 360.0;

      final bucket = (hue ~/ 30) % 12;
      final weight = (0.18 + s * 1.45) * (1.0 - (l - 0.5).abs() * 1.25);
      if (weight <= 0) continue;
      final radians = hue * math.pi / 180.0;
      weights[bucket] += weight;
      sinSum[bucket] += math.sin(radians) * weight;
      cosSum[bucket] += math.cos(radians) * weight;
      satSum[bucket] += s * weight;
      lightSum[bucket] += l * weight;
    }

    var best = -1;
    var bestWeight = 0.0;
    for (var b = 0; b < 12; b++) {
      if (weights[b] > bestWeight) {
        bestWeight = weights[b];
        best = b;
      }
    }
    if (best < 0 || bestWeight <= 0) return null;
    var meanHue =
        math.atan2(sinSum[best], cosSum[best]) * 180.0 / math.pi;
    if (meanHue < 0) meanHue += 360.0;
    final meanSat = (satSum[best] / bestWeight).clamp(0.0, 1.0);
    final meanLight = (lightSum[best] / bestWeight).clamp(0.0, 1.0);
    return HSLColor.fromAHSL(1.0, meanHue, meanSat, meanLight).toColor();
  }
}

@immutable
class _AtmosphereKey {
  const _AtmosphereKey(this.bookId, this.length, this.head, this.mid, this.tail);
  final int bookId, length, head, mid, tail;

  factory _AtmosphereKey.of(int bookId, Uint8List bytes) => _AtmosphereKey(
    bookId,
    bytes.length,
    bytes.isEmpty ? 0 : bytes.first,
    bytes.isEmpty ? 0 : bytes[bytes.length >> 1],
    bytes.isEmpty ? 0 : bytes.last,
  );

  @override
  bool operator ==(Object other) =>
      other is _AtmosphereKey &&
      other.bookId == bookId &&
      other.length == length &&
      other.head == head &&
      other.mid == mid &&
      other.tail == tail;

  @override
  int get hashCode => Object.hash(bookId, length, head, mid, tail);
}

/// Provides a smoothly animated ambient color tied to [novel]'s cover artwork.
class CoverAtmosphereBuilder extends StatefulWidget {
  const CoverAtmosphereBuilder({
    super.key,
    required this.novel,
    required this.builder,
    this.bytes,
    this.duration = const Duration(milliseconds: 480),
  });

  final Novel novel;
  final Uint8List? bytes;
  final Duration duration;
  final Widget Function(BuildContext context, Color atmosphere) builder;

  @override
  State<CoverAtmosphereBuilder> createState() => _CoverAtmosphereBuilderState();
}

class _CoverAtmosphereBuilderState extends State<CoverAtmosphereBuilder> {
  Color? _resolved;
  int _ticket = 0;
  Animation<double>? _deferredRouteAnimation;
  VoidCallback? _deferredRun;

  void _cancelDeferred() {
    _deferredRouteAnimation?.removeStatusListener(_onRouteStatus);
    _deferredRouteAnimation = null;
    _deferredRun = null;
  }

  void _onRouteStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed ||
        status == AnimationStatus.dismissed) {
      final run = _deferredRun;
      _cancelDeferred();
      if (mounted) run?.call();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(CoverAtmosphereBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.novel.id != widget.novel.id ||
        oldWidget.novel.coverUrl != widget.novel.coverUrl ||
        !identical(oldWidget.bytes, widget.bytes)) {
      _sync();
    }
  }

  @override
  void dispose() {
    _cancelDeferred();
    super.dispose();
  }

  void _sync() {
    _cancelDeferred();
    final brightness = Theme.of(context).brightness;
    final cached = CoverAtmosphere.peek(
      widget.novel,
      brightness,
      bytes: widget.bytes,
    );
    if (cached != null) {
      _resolved = cached;
      return;
    }
    _resolved = CoverAtmosphere.fallback(widget.novel, brightness);
    final ticket = ++_ticket;
    void resolveNow() {
      unawaited(
        CoverAtmosphere.resolve(
          widget.novel,
          brightness,
          bytes: widget.bytes,
        ).then((color) {
          if (mounted && ticket == _ticket && color != _resolved) {
            setState(() => _resolved = color);
          }
        }),
      );
    }

    // Defer GPU->CPU cover bitmap readback (toByteData) until an active route
    // push/pop settles so transition frames never stall on texture readback.
    final routeAnimation = ModalRoute.of(context)?.animation;
    if (routeAnimation != null &&
        (routeAnimation.status == AnimationStatus.forward ||
            routeAnimation.status == AnimationStatus.reverse)) {
      _deferredRouteAnimation = routeAnimation;
      _deferredRun = resolveNow;
      routeAnimation.addStatusListener(_onRouteStatus);
      return;
    }
    resolveNow();
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final target = _resolved ?? CoverAtmosphere.fallback(widget.novel, brightness);
    final reduce = MediaQuery.disableAnimationsOf(context);
    if (reduce) return widget.builder(context, target);
    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: target),
      duration: widget.duration,
      curve: Curves.easeOutCubic,
      builder: (context, value, _) => widget.builder(context, value ?? target),
    );
  }
}

/// Pure radial ambient gradient driven by [color]; no ImageFilter blur cost.
class CoverAmbientHalo extends StatelessWidget {
  const CoverAmbientHalo({
    super.key,
    required this.color,
    this.center = const Alignment(0, -0.15),
    this.radius = 0.88,
    this.strength = 1.0,
  });

  final Color color;
  final Alignment center;
  final double radius;
  final double strength;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final peak = ((dark ? 0.22 : 0.16) * strength).clamp(0.0, 0.35);
    return IgnorePointer(
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: center,
                radius: radius,
                colors: [
                  color.withValues(alpha: peak),
                  color.withValues(alpha: peak * 0.36),
                  color.withValues(alpha: 0),
                ],
                stops: const [0.0, 0.52, 1.0],
              ),
            ),
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
  }
}
