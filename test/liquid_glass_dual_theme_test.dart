import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as lgw;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wenku8_flutter/app_ui.dart';
import 'package:wenku8_flutter/catalog.dart';
import 'package:wenku8_flutter/easy_glass.dart';
import 'package:wenku8_flutter/feature_pages.dart';
import 'package:wenku8_flutter/glass_dock.dart';
import 'package:wenku8_flutter/glass_optics.dart';
import 'package:wenku8_flutter/legacy_transport.dart';
import 'package:wenku8_flutter/library_state.dart';
import 'package:wenku8_flutter/wenku_account.dart';

import 'feature_completion_state_test.dart' show profileXml;
import 'support/visual_review.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadReviewFonts);
  setUp(() => SharedPreferences.setMockInitialValues({'reduceMotion': true}));

  test('dark glass uses quiet smoked translucent optics without white halo', () {
    final tint = ArchiveDesign.glassTint(
      Brightness.dark,
      opacity: 0.87,
    ).withValues(alpha: 0.87);
    final settings = EasyGlassOptics.resolveSurfaceSettings(
      tint: tint,
      isDark: true,
      thickness: 20,
      blur: 0,
      refractiveIndex: GlassOptics.refractiveIndex,
      emission: 0.024,
      activation: 0,
      highContrast: false,
    );

    expect(settings.lensModel, lgw.GlassLensModel.spherical);
    expect(settings.bodyMode, lgw.GlassBodyMode.clear);
    expect(settings.sizeAdaptive, isTrue);
    expect(settings.glassColor.a, inInclusiveRange(0.70, 0.80));
    expect(
      settings.glassColor.withValues(alpha: 1.0).computeLuminance(),
      lessThan(0.04),
    );
    expect(settings.lightIntensity, lessThan(0.10));
    expect(settings.ambientStrength, lessThan(0.03));
    expect(settings.fresnelStrength, lessThan(0.22));
    expect(settings.rimLight, lessThan(0.20));
    expect(settings.rimShade, 0.0);
    expect(settings.edgeAbsorption, greaterThan(0.03));
    expect(settings.thickness, greaterThanOrEqualTo(30.0));
    expect(settings.refractiveIndex, inInclusiveRange(1.32, 1.40));
    expect(settings.chromaticAberration, inInclusiveRange(0.03, 0.06));

    // Pressing/dragging swells refraction, bevel thickness, and edge dispersion.
    final pressed = EasyGlassOptics.resolveSurfaceSettings(
      tint: tint,
      isDark: true,
      thickness: 20,
      blur: 0,
      refractiveIndex: GlassOptics.refractiveIndex,
      emission: 0.024,
      activation: 1.0,
      highContrast: false,
    );
    expect(pressed.refractiveIndex, greaterThan(settings.refractiveIndex + 0.08));
    expect(pressed.thickness, greaterThan(settings.thickness + 4.0));
    expect(pressed.chromaticAberration, greaterThan(settings.chromaticAberration));
  });

  test('light glass preserves luminous translucent warm milk optics', () {
    final tint = ArchiveDesign.glassTint(
      Brightness.light,
      opacity: 0.87,
    ).withValues(alpha: 0.87);
    final settings = EasyGlassOptics.resolveSurfaceSettings(
      tint: tint,
      isDark: false,
      thickness: 20,
      blur: 0,
      refractiveIndex: GlassOptics.refractiveIndex,
      emission: 0.010,
      activation: 0,
      highContrast: false,
    );

    expect(settings.lensModel, lgw.GlassLensModel.spherical);
    expect(settings.glassColor.a, inInclusiveRange(0.70, 0.80));
    expect(
      settings.glassColor.withValues(alpha: 1.0).computeLuminance(),
      greaterThan(0.95),
    );
    expect(settings.rimLight, greaterThanOrEqualTo(0.70));
    expect(settings.rimShade, inInclusiveRange(0.10, 0.20));
    expect(settings.edgeAbsorption, inInclusiveRange(0.01, 0.04));
  });

  test('opacity and blur curves stay perceptually uniform across 0..100%', () {
    for (final isDark in [false, true]) {
      final a0 = EasyGlassOptics.resolveBodyAlpha(rawOpacity: 0.0, isDark: isDark);
      final a20 = EasyGlassOptics.resolveBodyAlpha(rawOpacity: 0.2, isDark: isDark);
      final a40 = EasyGlassOptics.resolveBodyAlpha(rawOpacity: 0.4, isDark: isDark);
      final a60 = EasyGlassOptics.resolveBodyAlpha(rawOpacity: 0.6, isDark: isDark);
      final a80 = EasyGlassOptics.resolveBodyAlpha(rawOpacity: 0.8, isDark: isDark);
      final a100 = EasyGlassOptics.resolveBodyAlpha(rawOpacity: 1.0, isDark: isDark);
      expect(a0, 0.0);
      expect(a100, 1.0);
      // Gentle onset near 0% (no abrupt jump), strong back-end progression.
      expect(a20 - a0, lessThan(0.06));
      expect(a40 - a20, greaterThan(a20 - a0));
      expect(a60 - a40, greaterThan(a40 - a20));
      expect(a80 - a60, greaterThan(a60 - a40));
      expect(a100 - a80, greaterThan(0.30));

      // Zero step jump in alpha when blur moves from 0 to 1.
      final tint = const Color(0xFF2B2B29).withValues(alpha: 0.75);
      final blur0 = EasyGlassOptics.resolveSurfaceSettings(
        tint: tint,
        isDark: isDark,
        thickness: 20,
        blur: 0,
        refractiveIndex: 1.33,
        emission: 0.02,
        activation: 0,
        highContrast: false,
      );
      final blur1 = EasyGlassOptics.resolveSurfaceSettings(
        tint: tint,
        isDark: isDark,
        thickness: 20,
        blur: 1,
        refractiveIndex: 1.33,
        emission: 0.02,
        activation: 0,
        highContrast: false,
      );
      expect((blur1.glassColor.a - blur0.glassColor.a).abs(), lessThan(0.005));
      expect(blur1.blur, inInclusiveRange(0.10, 0.30));

      final hc = EasyGlassOptics.resolveSurfaceSettings(
        tint: const Color(0xFF242424).withValues(alpha: 0.87),
        isDark: isDark,
        thickness: 20,
        blur: 8,
        refractiveIndex: 1.33,
        emission: 0.02,
        activation: 0.5,
        highContrast: true,
      );
      expect(hc.thickness, 0.0);
      expect(hc.blur, 0.0);
      expect(hc.lightIntensity, 0.0);
      expect(hc.fresnelStrength, 0.0);
      expect(hc.rimLight, 0.0);
      expect(hc.glassColor.a, 1.0);
    }

    // Weber-Fechner blur curve keeps expanding across 0..24 with no cap at 12.
    final b0 = EasyGlassOptics.resolveBlurSigma(0);
    final b4 = EasyGlassOptics.resolveBlurSigma(4);
    final b8 = EasyGlassOptics.resolveBlurSigma(8);
    final b12 = EasyGlassOptics.resolveBlurSigma(12);
    final b16 = EasyGlassOptics.resolveBlurSigma(16);
    final b20 = EasyGlassOptics.resolveBlurSigma(20);
    final b24 = EasyGlassOptics.resolveBlurSigma(24);
    expect(b0, 0.0);
    expect(b4, inInclusiveRange(0.5, 1.2));
    expect(b8, inInclusiveRange(1.8, 3.0));
    expect(b12, inInclusiveRange(4.0, 5.5));
    expect(b16, greaterThan(b12 + 3.0));
    expect(b20, greaterThan(b16 + 5.0));
    expect(b24, closeTo(28.0, 0.01));
  });

  test('dark chromatic selected glass keeps warm amber hue over smoked base', () {
    final selectedTint = Color.lerp(
      ArchiveDesign.glassTint(Brightness.dark, opacity: 0.87),
      ArchiveDesign.accentWarmDark,
      0.22,
    )!.withValues(alpha: 0.87);
    final settings = EasyGlassOptics.resolveSurfaceSettings(
      tint: selectedTint,
      isDark: true,
      thickness: 20,
      blur: 0,
      refractiveIndex: 1.33,
      emission: 0.024,
      activation: 0,
      highContrast: false,
    );
    expect(settings.glassColor.r, greaterThan(settings.glassColor.b));
    expect(settings.glassColor.a, inInclusiveRange(0.70, 0.80));
  });

  test('dark InputDecorationTheme sets explicit quiet enabled and warm focused borders', () {
    final theme = novelTheme(Brightness.dark);
    final enabled = theme.inputDecorationTheme.enabledBorder as OutlineInputBorder?;
    final focused = theme.inputDecorationTheme.focusedBorder as OutlineInputBorder?;
    expect(enabled, isNotNull);
    expect(focused, isNotNull);
    expect(enabled!.borderSide.color.a, lessThanOrEqualTo(0.15));
    expect(focused!.borderSide.color.r, greaterThan(focused.borderSide.color.b));
  });

  for (final brightness in Brightness.values) {
    testWidgets(
      'dual-theme logged-in account and glass showcase render cleanly (${brightness.name})',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final account = WenkuAccount(
          hasSession: () async => true,
          clearSession: () async {},
          loginRequest: (_) async => '1',
          request: (_) async => profileXml,
          sessionInfoRequest: () async => const WenkuSessionInfo(
            hasSession: true,
            siteLine: 'net',
            keepLogin: true,
            sessionKind: 'web',
          ),
        );
        await account.initialize();
        final library = LibraryState(await SharedPreferences.getInstance());
        final accountBoundary = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: accountBoundary,
            child: MaterialApp(
              theme: novelTheme(brightness),
              home: lgw.GlassTheme(
                data: lgw.GlassThemeData.ios26(brightness: brightness),
                child: GlassAppearance(
                  blur: 8,
                  opacity: 0.87,
                  child: WenkuAccountPage(
                    account: account,
                    state: library,
                    repository: const DemoNovelRepository(),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('测试连接'), findsOneWidget);
        expect(find.text('退出账号'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await captureReview(
          tester,
          accountBoundary,
          'account-signed-in-${brightness.name}',
        );

        final showcaseBoundary = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: showcaseBoundary,
            child: MaterialApp(
              theme: novelTheme(brightness),
              home: lgw.GlassTheme(
                data: lgw.GlassThemeData.ios26(brightness: brightness),
                child: GlassAppearance(
                  blur: 8,
                  opacity: 0.87,
                  child: Scaffold(
                    body: Stack(
                      fit: StackFit.expand,
                      children: [
                        Positioned(
                          left: -30,
                          top: 120,
                          child: Container(
                            width: 240,
                            height: 240,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: ArchiveDesign.accentColor(
                                brightness,
                              ).withValues(alpha: brightness == Brightness.dark ? 0.14 : 0.12),
                            ),
                          ),
                        ),
                        SafeArea(
                          child: ListView(
                            padding: const EdgeInsets.fromLTRB(20, 16, 20, 110),
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  GlassIconButton(
                                    icon: CupertinoIcons.back,
                                    label: '返回',
                                    onPressed: () {},
                                  ),
                                  GlassTextButton(
                                    onPressed: () {},
                                    child: const AppText('普通按钮'),
                                  ),
                                  GlassTextButton(
                                    selected: true,
                                    onPressed: () {},
                                    child: const AppText('已选中'),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 18),
                              ContentPanel(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    const TextField(
                                      decoration: InputDecoration(
                                        labelText: '用户名 / 邮箱',
                                        hintText: '请输入用户名或邮箱',
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        const AppText('保持登录'),
                                        Builder(
                                          builder: (context) =>
                                              AppControls.toggle(
                                                context,
                                                value: true,
                                                onChanged: (_) {},
                                              ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Builder(
                                      builder: (context) => AppControls.slider(
                                        context,
                                        value: 0.65,
                                        onChanged: (_) {},
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Builder(
                                      builder: (context) =>
                                          AppControls.segments<int>(
                                            context,
                                            groupValue: 1,
                                            onValueChanged: (_) {},
                                            children: const {
                                              0: AppText('浅色'),
                                              1: AppText('深色'),
                                              2: AppText('跟随'),
                                            },
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 18),
                              Center(
                                child: GlassPillButton(
                                  icon: CupertinoIcons.book,
                                  label: '继续阅读',
                                  onPressed: () {},
                                ),
                              ),
                              const SizedBox(height: 18),
                              const GlassOverlaySurface(
                                child: Padding(
                                  padding: EdgeInsets.all(16),
                                  child: AppText('磨砂玻璃浮层面板'),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 18,
                          child: Center(
                            child: GlassDock(
                              selectedIndex: 1,
                              reduceMotion: true,
                              onSelected: (_) {},
                              items: const [
                                GlassDockItem(CupertinoIcons.house, '发现'),
                                GlassDockItem(CupertinoIcons.book, '书架'),
                                GlassDockItem(CupertinoIcons.person, '我的'),
                              ],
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
        await tester.pumpAndSettle();
        expect(find.byType(lgw.AdaptiveGlass), findsWidgets);
        expect(tester.takeException(), isNull);
        await captureReview(
          tester,
          showcaseBoundary,
          'glass-showcase-${brightness.name}',
        );

        // Render real Flutter slider progression matrices (Blur 0..24 and
        // Opacity 0%..100%) over multi-scale archival calibration backgrounds.
        Widget calibrationSwatch({
          required String label,
          required double blur,
          required double opacity,
        }) {
          final isDark = brightness == Brightness.dark;
          final accent = ArchiveDesign.accentColor(brightness);
          final onSurface = isDark ? ArchiveDesign.darkInk : ink;
          return ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              height: 82,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: ColoredBox(
                          color: isDark
                              ? const Color(0xFF2C2118)
                              : const Color(0xFFEAD7BF),
                        ),
                      ),
                      Expanded(
                        child: ColoredBox(
                          color: isDark
                              ? const Color(0xFF1D2733)
                              : const Color(0xFFD0DAE4),
                        ),
                      ),
                    ],
                  ),
                  Align(
                    alignment: const Alignment(-0.28, -0.15),
                    child: Container(
                      width: 66,
                      height: 66,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: accent.withValues(alpha: isDark ? .82 : .72),
                      ),
                    ),
                  ),
                  Align(
                    alignment: const Alignment(0.32, 0.25),
                    child: Container(
                      width: 72,
                      height: 54,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        color: isDark
                            ? const Color(0xFF4F6B88).withValues(alpha: .85)
                            : const Color(0xFF33495E).withValues(alpha: .68),
                      ),
                    ),
                  ),
                  Center(
                    child: Transform.rotate(
                      angle: -.22,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 16,
                            height: 112,
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFFF0E0CC).withValues(alpha: .62)
                                  : const Color(0xFF1E1D1B).withValues(alpha: .50),
                              borderRadius: BorderRadius.circular(5),
                            ),
                          ),
                          const SizedBox(width: 20),
                          Container(
                            width: 13,
                            height: 112,
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: isDark ? .78 : .66),
                              borderRadius: BorderRadius.circular(5),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Center(
                    child: AppText(
                      'ARCHIVE · 01 02 03 · 光学折射标尺',
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      style: TextStyle(
                        fontSize: 11,
                        letterSpacing: 1.4,
                        fontWeight: FontWeight.w700,
                        color: onSurface.withValues(alpha: isDark ? .76 : .64),
                      ),
                    ),
                  ),
                  Center(
                    child: LiquidGlass(
                      radius: 20,
                      elevated: true,
                      blur: blur,
                      tintOpacity: opacity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 9,
                      ),
                      child: AppText(
                        label,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        final blurMatrixBoundary = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: blurMatrixBoundary,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: novelTheme(brightness),
              home: lgw.GlassTheme(
                data: lgw.GlassThemeData.ios26(brightness: brightness),
                child: Scaffold(
                  body: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AppText(
                          '模糊度分段实测（0 → 24，不透明度固定 55%）· ${brightness == Brightness.dark ? "深色" : "浅色"}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 12),
                        for (final b in [0.0, 4.0, 8.0, 12.0, 16.0, 20.0, 24.0]) ...[
                          calibrationSwatch(
                            label:
                                '模糊度 ${b.round()}  →  σ = ${EasyGlassOptics.resolveBlurSigma(b).toStringAsFixed(1)}',
                            blur: b,
                            opacity: 0.55,
                          ),
                          const SizedBox(height: 10),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await captureReview(
          tester,
          blurMatrixBoundary,
          'blur-progression-${brightness.name}',
        );

        final opacityMatrixBoundary = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: opacityMatrixBoundary,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: novelTheme(brightness),
              home: lgw.GlassTheme(
                data: lgw.GlassThemeData.ios26(brightness: brightness),
                child: Scaffold(
                  body: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AppText(
                          '不透明度分段实测（0% → 100%，模糊度固定 8）· ${brightness == Brightness.dark ? "深色" : "浅色"}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 12),
                        for (final o in [0.0, 0.20, 0.40, 0.60, 0.80, 0.87, 1.0]) ...[
                          calibrationSwatch(
                            label:
                                '不透明度 ${(o * 100).round()}%${o == 0.87 ? " (默认)" : ""}  →  α = ${(EasyGlassOptics.resolveBodyAlpha(rawOpacity: o, isDark: brightness == Brightness.dark) * 100).round()}%',
                            blur: 8.0,
                            opacity: o,
                          ),
                          const SizedBox(height: 10),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await captureReview(
          tester,
          opacityMatrixBoundary,
          'opacity-progression-${brightness.name}',
        );

        await tester.pumpWidget(const SizedBox());
        account.dispose();
        library.dispose();
      },
    );
  }
}
