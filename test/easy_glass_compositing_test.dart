import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as lgw;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wenku8_flutter/easy_glass.dart';
import 'package:wenku8_flutter/library_state.dart';
import 'package:wenku8_flutter/native_effects.dart';

EasyGlassSurface _glass(Widget child, {bool independent = false}) =>
    EasyGlassSurface(
      radius: 24,
      thickness: 20,
      blur: 8,
      refractiveIndex: 1.45,
      tint: const Color(0xddfffdf8),
      emission: .01,
      activation: 0,
      independent: independent,
      child: child,
    );

void main() {
  testWidgets('sheet buttons share the finished parent glass, not its input', (
    tester,
  ) async {
    BackdropKey? page, first, second, foreground;
    await tester.pumpWidget(
      MaterialApp(
        home: lgw.GlassBackdropGroup(
          child: Builder(
            builder: (context) {
              page = lgw.GlassBackdropGroup.keyOf(context);
              return Center(
                child: _glass(
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Builder(
                        builder: (context) {
                          first = lgw.GlassBackdropGroup.keyOf(context);
                          return _glass(
                            Builder(
                              builder: (context) {
                                foreground = lgw.GlassBackdropGroup.keyOf(
                                  context,
                                );
                                return const Text('播放');
                              },
                            ),
                          );
                        },
                      ),
                      Builder(
                        builder: (context) {
                          second = lgw.GlassBackdropGroup.keyOf(context);
                          return _glass(const Text('下一段'));
                        },
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(first, isNotNull);
    expect(second, same(first));
    expect(first, isNot(same(page)));
    expect(foreground, isNot(same(first)));
    expect(find.byType(lgw.AdaptiveGlass), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('changing batch isolation preserves the lens and active input', (
    tester,
  ) async {
    final isolated = ValueNotifier(false);
    addTearDown(isolated.dispose);
    BackdropKey? parent;
    await tester.pumpWidget(
      MaterialApp(
        home: lgw.GlassBackdropGroup(
          child: Builder(
            builder: (context) {
              parent = lgw.GlassBackdropGroup.keyOf(context);
              return ValueListenableBuilder<bool>(
                valueListenable: isolated,
                builder: (_, independent, child) =>
                    _glass(child!, independent: independent),
                child: const Material(child: TextField()),
              );
            },
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), '输入不被动效打断');
    final lens = find.byType(lgw.AdaptiveGlass);
    final originalLens = tester.element(lens);
    final originalInput = tester.state<EditableTextState>(
      find.byType(EditableText),
    );
    expect(parent, isNotNull);
    for (final value in [true, false, true, false]) {
      isolated.value = value;
      await tester.pumpAndSettle();
      expect(identical(tester.element(lens), originalLens), isTrue);
      expect(
        identical(tester.state(find.byType(EditableText)), originalInput),
        isTrue,
      );
      expect(
        lgw.GlassBackdropGroup.keyOf(tester.element(lens)),
        value ? isNull : same(parent),
      );
      expect(originalInput.widget.focusNode.hasFocus, isTrue);
      expect(tester.testTextInput.isVisible, isTrue);
      expect(find.text('输入不被动效打断'), findsOneWidget);
    }
  });

  testWidgets('opposite scroll edges stay off the page glass batch', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: lgw.GlassBackdropGroup(
          child: Stack(
            children: [
              const Positioned.fill(child: ColoredBox(color: Colors.white)),
              for (final bottom in [false, true])
                Positioned(
                  top: bottom ? null : 0,
                  bottom: bottom ? 0 : null,
                  left: 0,
                  right: 0,
                  height: 100,
                  child: NativeBackdrop(
                    effect: NativeEffect.progressive,
                    blur: 8,
                    plateau: 20,
                    fromBottom: bottom,
                    child: const SizedBox.expand(),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final edges = find.byType(lgw.ProgressiveBlur);
    expect(edges, findsNWidgets(2));
    for (final element in edges.evaluate()) {
      expect(lgw.GlassBackdropGroup.keyOf(element), isNull);
    }
    expect(find.byType(ShaderMask), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test(
    'opacity defaults to 87 percent without replacing a saved choice',
    () async {
      SharedPreferences.setMockInitialValues({});
      final fresh = await LibraryState.load();
      expect(fresh.glassOpacity, .87);
      await fresh.setGlassOpacity(.42);
      fresh.dispose();
      final restored = await LibraryState.load();
      expect(restored.glassOpacity, .42);
      restored.dispose();
    },
  );

  test('optics settings are memoized without changing their resolved values', () {
    EasyGlassOptics.clearCache();
    expect(EasyGlassOptics.debugCacheSize, 0);

    const tint = Color(0xDDFFFDF8);
    final first = EasyGlassOptics.resolveSurfaceSettings(
      tint: tint,
      isDark: false,
      thickness: 20,
      blur: 8,
      refractiveIndex: 1.45,
      emission: .01,
      activation: 0,
      highContrast: false,
    );
    final second = EasyGlassOptics.resolveSurfaceSettings(
      tint: tint,
      isDark: false,
      thickness: 20,
      blur: 8,
      refractiveIndex: 1.45,
      emission: .01,
      activation: 0,
      highContrast: false,
    );
    // Identical inputs reuse one instance instead of re-running the curves.
    expect(identical(first, second), isTrue);
    expect(EasyGlassOptics.debugCacheSize, 1);

    // A different input still resolves independently and correctly.
    final pressed = EasyGlassOptics.resolveSurfaceSettings(
      tint: tint,
      isDark: false,
      thickness: 20,
      blur: 8,
      refractiveIndex: 1.45,
      emission: .01,
      activation: 1,
      highContrast: false,
    );
    expect(identical(pressed, first), isFalse);
    expect(pressed.refractiveIndex, greaterThan(first.refractiveIndex));
    expect(EasyGlassOptics.debugCacheSize, 2);

    // Control settings are cached separately and stay bounded.
    final control = EasyGlassOptics.resolveControlSettings(
      isDark: true,
      opacity: .87,
      blur: 8,
      highContrast: false,
      plate: true,
    );
    expect(
      identical(
        control,
        EasyGlassOptics.resolveControlSettings(
          isDark: true,
          opacity: .87,
          blur: 8,
          highContrast: false,
          plate: true,
        ),
      ),
      isTrue,
    );
    for (var i = 0; i < 400; i++) {
      EasyGlassOptics.resolveControlSettings(
        isDark: i.isEven,
        opacity: (i % 100) / 100,
        blur: (i % 24).toDouble(),
        highContrast: false,
        plate: i % 3 == 0,
      );
    }
    expect(
      EasyGlassOptics.debugCacheSize,
      lessThanOrEqualTo(200),
      reason: 'Each optics cache stays bounded under continuous input churn.',
    );
    EasyGlassOptics.clearCache();
    expect(EasyGlassOptics.debugCacheSize, 0);
  });
}
