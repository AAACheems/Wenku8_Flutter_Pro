import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as lgw;

import 'app_language.dart';
import 'easy_glass.dart';
import 'performance_preferences.dart';

/// App adapters add controlled values, disabled states and accessibility to
/// `liquid_glass_widgets`'s interactive glass controls; the package owns touch
/// physics, refraction, and lifted liquid-lens motion.
class AppGlassSwitch extends StatefulWidget {
  const AppGlassSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    required this.activeColor,
    required this.inactiveColor,
    required this.thumbColor,
    required this.settings,
    required this.reduceMotion,
    this.quality = lgw.GlassQuality.premium,
  });

  final bool value, reduceMotion;
  final FutureOr<void> Function(bool)? onChanged;
  final Color activeColor, inactiveColor, thumbColor;
  final lgw.LiquidGlassSettings settings;
  final lgw.GlassQuality quality;

  @override
  State<AppGlassSwitch> createState() => _AppGlassSwitchState();
}

class _AppGlassSwitchState extends State<AppGlassSwitch> {
  bool? _pending;
  int _request = 0;

  bool get _value => _pending ?? widget.value;

  Future<void> _change(bool value) async {
    final action = widget.onChanged;
    if (action == null) return;
    final request = ++_request;
    setState(() => _pending = value);
    try {
      await action(value);
    } finally {
      if (mounted && request == _request) setState(() => _pending = null);
    }
  }

  void _released(PointerEvent _) {
    // A cancelled save can finish while the finger still owns the thumb.
    // Reconcile the controlled value once pointer ownership ends.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onChanged != null;
    final highContrast = MediaQuery.highContrastOf(context);
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      toggled: _value,
      enabled: enabled,
      onTap: enabled ? () => _change(!_value) : null,
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.space): () {
            if (enabled) _change(!_value);
          },
          const SingleActivator(LogicalKeyboardKey.enter): () {
            if (enabled) _change(!_value);
          },
        },
        child: Focus(
          canRequestFocus: enabled,
          descendantsAreFocusable: false,
          descendantsAreTraversable: false,
          onFocusChange: (focused) {
            if (_focused != focused) setState(() => _focused = focused);
          },
          child: IgnorePointer(
            ignoring: !enabled,
            child: ExcludeSemantics(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: enabled ? () => _change(!_value) : null,
                child: Listener(
                  onPointerUp: _released,
                  onPointerCancel: _released,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      border: _focused
                          ? Border.all(color: scheme.primary, width: 2)
                          : null,
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Padding(
                        // Reserve horizontal room for the lifted liquid-lens bloom
                        // so the thumb never clips or overlaps adjacent row text.
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Center(
                          widthFactor: 1,
                          child: lgw.GlassAccessibilityScope(
                            reduceMotion: widget.reduceMotion,
                            reduceTransparency: highContrast,
                            child: lgw.GlassSwitch(
                              value: _value,
                              onChanged: enabled ? _change : null,
                              activeColor: widget.activeColor,
                              inactiveColor: widget.inactiveColor,
                              thumbColor: widget.thumbColor,
                              width: 54,
                              height: 26,
                              useOwnLayer: true,
                              settings: widget.settings,
                              quality: widget.quality,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AppGlassSlider extends StatefulWidget {
  const AppGlassSlider({
    super.key,
    required this.value,
    required this.onChanged,
    this.onChangeStart,
    this.onChangeEnd,
    this.min = 0,
    this.max = 1,
    this.divisions,
    required this.activeColor,
    required this.inactiveColor,
    required this.thumbColor,
    required this.settings,
    required this.reduceMotion,
    this.quality = lgw.GlassQuality.premium,
    this.glassBlur,
    this.glassOpacity,
  });

  final double value, min, max;
  final int? divisions;
  final ValueChanged<double>? onChanged, onChangeStart, onChangeEnd;
  final Color activeColor, inactiveColor, thumbColor;
  final lgw.LiquidGlassSettings settings;
  final bool reduceMotion;
  final lgw.GlassQuality quality;

  /// Live appearance for the frosted glass thumb. Null keeps the plain
  /// package thumb (high contrast, low-performance mode, test seams).
  final double? glassBlur;
  final double? glassOpacity;

  @override
  State<AppGlassSlider> createState() => _AppGlassSliderState();
}

class _AppGlassSliderState extends State<AppGlassSlider> {
  static const double _thumbRadius = 15.0;

  /// The package thumb is a 37x24 stadium at rest (radius 15) and grows 1.55x
  /// while dragging. The frosted overlay mirrors that geometry so the white
  /// core it refracts stays exactly inside the glass.
  static const double _thumbHeight = _thumbRadius * 1.6;
  static const double _thumbWidth = _thumbHeight * 37.0 / 24.0;

  late double _draft = _quantize(widget.value);
  bool _dragging = false;
  bool _focused = false;
  double? _lastPointerLocalDx;

  double _quantize(double value) {
    final span = widget.max - widget.min;
    final steps = widget.divisions;
    if (steps != null && steps > 0 && span > 0) {
      value =
          widget.min +
          ((value - widget.min) / span * steps).round() / steps * span;
    }
    return value.clamp(widget.min, widget.max);
  }

  void _change(double value) {
    final next = _quantize(value);
    if (next == _draft) return;
    setState(() => _draft = next);
    widget.onChanged?.call(next);
  }

  void _start(double _, [double? maxWidth]) {
    if (_dragging) return;
    _dragging = true;
    widget.onChangeStart?.call(_draft);
    // HorizontalDragGestureRecognizer consumes the first arena-winning
    // PointerMoveEvent in onStart without emitting onUpdate. Apply the
    // already-recorded pointer coordinate immediately so single-move drags
    // preview without waiting for a second move event.
    final localDx = _lastPointerLocalDx;
    if (localDx != null && maxWidth != null) {
      final next = _valueFromLocalDx(localDx, maxWidth);
      if (next != null) _change(next);
    }
  }

  void _end(double value) {
    final next = _quantize(value);
    _change(next);
    if (_dragging) {
      setState(() => _dragging = false);
      widget.onChangeEnd?.call(next);
    }
    _lastPointerLocalDx = null;
  }

  double? _valueFromLocalDx(double localDx, double maxWidth) {
    final trackWidth = maxWidth - (_thumbRadius * 2);
    if (trackWidth <= 0) return null;
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final raw = ((localDx - _thumbRadius) / trackWidth).clamp(0.0, 1.0);
    final normalized = isRtl ? 1.0 - raw : raw;
    return _quantize(widget.min + normalized * (widget.max - widget.min));
  }

  void _handlePointerDown(PointerDownEvent event) {
    _lastPointerLocalDx = event.localPosition.dx;
  }

  void _handlePointerMove(PointerMoveEvent event, double maxWidth) {
    _lastPointerLocalDx = event.localPosition.dx;
    if (!_dragging || widget.onChanged == null) return;
    final next = _valueFromLocalDx(event.localPosition.dx, maxWidth);
    if (next != null) _change(next);
  }

  void _handlePointerCancel(PointerCancelEvent _) {
    // GlassSlider only calls onChangeEnd on drag end, not on drag cancel.
    // Commit once when an active horizontal drag is cancelled (never on
    // vertical scroll takeover, where _start/_dragging never activated).
    if (_dragging) {
      _end(_draft);
    }
    _lastPointerLocalDx = null;
  }

  void _handleTapUp(TapUpDetails details, double maxWidth) {
    if (widget.onChanged == null) return;
    final next = _valueFromLocalDx(details.localPosition.dx, maxWidth);
    if (next == null) return;
    _start(_draft);
    _change(next);
    _end(next);
  }

  void _adjust(double direction) {
    if (widget.onChanged == null) return;
    _start(_draft);
    _change(_adjusted(direction));
    _end(_draft);
  }

  double _adjusted(double direction) => _quantize(
    _draft + (widget.max - widget.min) / (widget.divisions ?? 20) * direction,
  );

  bool _showsGlassThumb(BuildContext context, bool highContrast) =>
      !highContrast &&
      widget.glassBlur != null &&
      PerformanceScope.of(context).glass;

  /// A real frosted, refracting lens over the package thumb.
  ///
  /// `GlassSlider` resolves its thumb settings with `blur: 0` and `frost: 0`
  /// unconditionally, and hides that clear lens behind an opaque white pill
  /// at rest, so the thumb can never read as glass the way the dock does.
  /// This overlay samples that pill and the track through the same
  /// [EasyGlassSurface] pipeline the dock uses, so the thumb shares the
  /// user's blur and opacity instead of standing apart from every other
  /// glass surface in the app.
  Widget _frostedThumb(double maxWidth, bool isRtl) {
    final travel = maxWidth - (_thumbRadius * 2);
    if (travel <= 0) return const SizedBox.shrink();
    final span = widget.max - widget.min;
    final normalized = span > 0
        ? ((_draft - widget.min) / span).clamp(0.0, 1.0)
        : 0.0;
    final centerX =
        _thumbRadius + travel * (isRtl ? 1 - normalized : normalized);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Positioned(
      left: centerX - _thumbWidth / 2,
      top: 0,
      bottom: 0,
      child: Center(
        child: IgnorePointer(
          child: ExcludeSemantics(
            child: AnimatedScale(
              scale: _dragging ? 1.3 : 1.0,
              duration: Duration(milliseconds: widget.reduceMotion ? 0 : 180),
              curve: Curves.easeOutCubic,
              child: SizedBox(
                width: _thumbWidth,
                height: _thumbHeight,
                child: EasyGlassSurface(
                  radius: _thumbHeight / 2,
                  thickness: 18,
                  blur: widget.glassBlur ?? 0,
                  refractiveIndex: 1.33,
                  tint: widget.thumbColor.withValues(
                    alpha: widget.glassOpacity ?? .87,
                  ),
                  emission: 0,
                  activation: _dragging ? 1 : 0,
                  independent: true,
                  dark: dark,
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  void didUpdateWidget(AppGlassSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_dragging) _draft = _quantize(widget.value);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onChanged != null;
    final highContrast = MediaQuery.highContrastOf(context);
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final scheme = Theme.of(context).colorScheme;
    final span = widget.max - widget.min;
    String percent(double value) =>
        '${(span > 0 ? (value - widget.min) / span * 100 : 0).round()}%';
    return Semantics(
      slider: true,
      enabled: enabled,
      value: percent(_draft),
      increasedValue: enabled && _draft < widget.max
          ? percent(_adjusted(1))
          : null,
      decreasedValue: enabled && _draft > widget.min
          ? percent(_adjusted(-1))
          : null,
      onIncrease: enabled && _draft < widget.max ? () => _adjust(1) : null,
      onDecrease: enabled && _draft > widget.min ? () => _adjust(-1) : null,
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
              _adjust(isRtl ? -1 : 1),
          const SingleActivator(LogicalKeyboardKey.arrowUp): () => _adjust(1),
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
              _adjust(isRtl ? 1 : -1),
          const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
              _adjust(-1),
        },
        child: Focus(
          canRequestFocus: enabled,
          descendantsAreFocusable: false,
          descendantsAreTraversable: false,
          onFocusChange: (focused) {
            if (_focused != focused) setState(() => _focused = focused);
          },
          child: IgnorePointer(
            ignoring: !enabled,
            child: ExcludeSemantics(
              child: LayoutBuilder(
                builder: (context, constraints) => Listener(
                  onPointerDown: _handlePointerDown,
                  onPointerMove: (event) =>
                      _handlePointerMove(event, constraints.maxWidth),
                  onPointerCancel: _handlePointerCancel,
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTapUp: enabled
                        ? (details) =>
                              _handleTapUp(details, constraints.maxWidth)
                        : null,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        border: _focused
                            ? Border.all(color: scheme.primary, width: 2)
                            : null,
                      ),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Center(
                          child: SizedBox(
                            width: constraints.maxWidth,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                lgw.GlassAccessibilityScope(
                            reduceMotion: widget.reduceMotion,
                            reduceTransparency: highContrast,
                            child: lgw.GlassSlider(
                              value: _draft,
                              min: widget.min,
                              max: widget.max,
                              divisions: widget.divisions,
                              onChanged: enabled ? _change : null,
                              onChangeStart: enabled
                                  ? (v) => _start(v, constraints.maxWidth)
                                  : null,
                              onChangeEnd: enabled ? _end : null,
                              activeColor: widget.activeColor,
                              inactiveColor: widget.inactiveColor,
                              thumbColor: widget.thumbColor,
                              trackHeight: 6,
                              thumbRadius: _thumbRadius,
                              useOwnLayer: true,
                              interactionBehavior: widget.reduceMotion
                                  ? lgw.GlassInteractionBehavior.none
                                  : lgw.GlassInteractionBehavior.full,
                              settings: widget.settings,
                              quality: widget.quality,
                            ),
                                ),
                                if (_showsGlassThumb(context, highContrast))
                                  _frostedThumb(constraints.maxWidth, isRtl),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AppGlassSegments<T extends Object> extends StatelessWidget {
  const AppGlassSegments({
    super.key,
    required this.groupValue,
    required this.children,
    required this.onValueChanged,
    required this.foregroundColor,
    required this.backgroundColor,
    required this.indicatorColor,
    required this.settings,
    required this.indicatorSettings,
    required this.reduceMotion,
    this.quality = lgw.GlassQuality.premium,
    this.disabledChildren = const {},
  });

  final T? groupValue;
  final Map<T, Widget> children;
  final ValueChanged<T?> onValueChanged;
  final Set<T> disabledChildren;
  final Color foregroundColor;
  final Color backgroundColor;
  final Color indicatorColor;
  final lgw.LiquidGlassSettings settings;
  final lgw.LiquidGlassSettings indicatorSettings;
  final bool reduceMotion;
  final lgw.GlassQuality quality;

  String _extractLabel(BuildContext context, Widget child) {
    if (child is AppText) return appText(context, child.data);
    if (child is Text) return child.data ?? '';
    return '';
  }

  lgw.GlassSegment _buildSegment(
    BuildContext context,
    T key,
    Widget child,
    bool enabled,
  ) {
    final label = _extractLabel(context, child);
    final plainAppText =
        child is AppText && child.key == null && child.style == null;
    final plainText = child is Text && child.key == null && child.style == null;
    if ((plainAppText || plainText) && label.isNotEmpty) {
      return lgw.GlassSegment(
        label: label,
        semanticLabel: label,
        enabled: enabled,
      );
    }
    return lgw.GlassSegment(
      icon: child,
      semanticLabel: label.isNotEmpty ? label : null,
      enabled: enabled,
    );
  }

  static final _heightCache = <(String, int, double, double, String?, double?), ({double height, bool overflow})>{};

  static ({double height, bool overflow}) _measureLayout({
    required List<String> labels,
    required TextStyle textStyle,
    required double cellWidth,
    required TextScaler textScaler,
    required TextDirection textDirection,
  }) {
    final key = (
      labels.join('\u0000'),
      cellWidth.round(),
      textScaler.scale(14),
      textStyle.fontSize ?? 14.0,
      textStyle.fontFamily,
      textStyle.height,
    );
    final cached = _heightCache.remove(key);
    if (cached != null) {
      _heightCache[key] = cached;
      return cached;
    }
    // The package control adds its own 3pt padding around the plate, so this
    // only has to cover the label block. Reserving 20pt of chrome here made
    // the control 8pt taller than the layout the reader catalogue was built
    // against, which overflowed the chapter search field by 12px on a
    // large-text, small-keyboard viewport.
    var height = 46.0;
    final availableLabelWidth = math.max(12.0, cellWidth - 16.0);
    for (final label in labels) {
      if (label.isEmpty) continue;
      final painter = TextPainter(
        text: TextSpan(text: label, style: textStyle),
        textScaler: textScaler,
        textDirection: textDirection,
        maxLines: 2,
      )..layout(maxWidth: availableLabelWidth);
        height = math.max(height, painter.height + 12.0);
      painter.dispose();
    }
    final result = (height: height, overflow: false);
    _heightCache[key] = result;
    if (_heightCache.length > 32) {
      _heightCache.remove(_heightCache.keys.first);
    }
    return result;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final keys = children.keys.toList();
      final highContrast = MediaQuery.highContrastOf(context);
      final labels = [
        for (final child in children.values) _extractLabel(context, child),
      ];
      final textStyle = DefaultTextStyle.of(
        context,
      ).style.copyWith(fontSize: 14, height: 1.4, color: foregroundColor);
      final width = math.max(1.0, constraints.maxWidth - 8.0);
      final cellWidth = math.max(1.0, (width - 8.0) / math.max(1, keys.length));
      final measured = _measureLayout(
        labels: labels,
        textStyle: textStyle,
        cellWidth: cellWidth,
        textScaler: MediaQuery.textScalerOf(context),
        textDirection: Directionality.of(context),
      );
      final height = measured.height;
      final segments = [
        for (final key in keys)
          _buildSegment(
            context,
            key,
            children[key]!,
            !disabledChildren.contains(key),
          ),
      ];
      final selectedIndex = math.max(
        0,
        keys.indexWhere((key) => key == groupValue),
      );
      void handleSelect(int index) {
        if (index < 0 || index >= keys.length) return;
        final chosen = keys[index];
        if (!disabledChildren.contains(chosen)) {
          onValueChanged(chosen);
        }
      }

      final selectedStyle = textStyle.copyWith(
        color: foregroundColor,
        fontWeight: FontWeight.w600,
      );
      final unselectedStyle = textStyle.copyWith(
        color: foregroundColor.withValues(alpha: .72),
        fontWeight: FontWeight.w500,
      );

      final reduced = reduceMotion || MediaQuery.disableAnimationsOf(context);
      final jelly = reduced ? lgw.IndicatorJellyPhysics.disabled : null;
      final interaction = reduced
          ? lgw.GlassInteractionBehavior.none
          : lgw.GlassInteractionBehavior.full;
      final useScrollable = keys.length < 2 || keys.length > 6;

      final Widget control = !useScrollable
          ? lgw.GlassSegmentedControl(
              segments: segments,
              selectedIndex: selectedIndex,
              onSegmentSelected: handleSelect,
              height: height,
              padding: const EdgeInsets.all(3),
              backgroundColor: backgroundColor,
              indicatorColor: indicatorColor,
              indicatorJelly: jelly,
              interactionBehavior: interaction,
              selectedTextStyle: selectedStyle,
              unselectedTextStyle: unselectedStyle,
              selectedIconColor: foregroundColor,
              unselectedIconColor: foregroundColor.withValues(alpha: .72),
              settings: settings,
              indicatorSettings: indicatorSettings,
              indicatorExpansion: const EdgeInsets.symmetric(
                horizontal: 6,
                vertical: 4,
              ),
              useOwnLayer: true,
              quality: quality,
            )
          : lgw.GlassSegmentedControl.scrollable(
              segments: segments,
              selectedIndex: selectedIndex,
              onSegmentSelected: handleSelect,
              height: height,
              padding: const EdgeInsets.all(3),
              backgroundColor: backgroundColor,
              indicatorColor: indicatorColor,
              selectedTextStyle: selectedStyle,
              unselectedTextStyle: unselectedStyle,
              selectedIconColor: foregroundColor,
              unselectedIconColor: foregroundColor.withValues(alpha: .72),
              settings: settings,
              indicatorSettings: indicatorSettings,
              indicatorExpansion: const EdgeInsets.symmetric(
                horizontal: 6,
                vertical: 4,
              ),
              useOwnLayer: true,
              quality: quality,
            );

      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: lgw.GlassAccessibilityScope(
          reduceMotion: reduced,
          reduceTransparency: highContrast,
          child: control,
        ),
      );
    },
  );
}
