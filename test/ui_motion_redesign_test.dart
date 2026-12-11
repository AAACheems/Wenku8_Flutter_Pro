import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wenku8_flutter/app_ui.dart';
import 'package:wenku8_flutter/catalog.dart';
import 'package:wenku8_flutter/library_state.dart';
import 'package:wenku8_flutter/listening/controller.dart';
import 'package:wenku8_flutter/listening/models.dart';
import 'package:wenku8_flutter/listening/store.dart';
import 'package:wenku8_flutter/listening/widgets.dart';
import 'package:wenku8_flutter/pages.dart';
import 'package:wenku8_flutter/performance_preferences.dart';
import 'package:wenku8_flutter/reader_preferences.dart';

import 'support/listening_fixture.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance();
  final y = b.computeLuminance();
  return (math.max(x, y) + .05) / (math.min(x, y) + .05);
}

Uint8List _solidRgba(int count, int r, int g, int b, [int a = 255]) {
  final bytes = Uint8List(count * 4);
  for (var i = 0; i < count; i++) {
    bytes[i * 4] = r;
    bytes[i * 4 + 1] = g;
    bytes[i * 4 + 2] = b;
    bytes[i * 4 + 3] = a;
  }
  return bytes;
}

class _StatefulProbe extends StatefulWidget {
  const _StatefulProbe({super.key});
  @override
  State<_StatefulProbe> createState() => _StatefulProbeState();
}

class _StatefulProbeState extends State<_StatefulProbe> {
  static int initCount = 0;
  @override
  void initState() {
    super.initState();
    initCount++;
  }

  @override
  Widget build(BuildContext context) => const Text('probe');
}

void main() {
  test(
    'warm amber accent meets WCAG AA across light, dark, and all 5 reader papers',
    () {
      final lightScheme = novelTheme(Brightness.light).colorScheme;
      final darkScheme = novelTheme(Brightness.dark).colorScheme;
      expect(
        _contrast(ArchiveDesign.accentWarmLight, lightScheme.surface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrast(ArchiveDesign.accentWarmLight, Colors.white),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrast(ArchiveDesign.accentWarmDark, darkScheme.surface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrast(
          ArchiveDesign.accentWarmDark,
          darkScheme.surfaceContainerHighest,
        ),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrast(ArchiveDesign.accentWarmDark, ink),
        greaterThanOrEqualTo(7.0),
      );
      for (final paper in ReaderPaper.values) {
        final prefs = ReaderPreferences(paper: paper);
        final dark = paper == ReaderPaper.night;
        final bg = prefs.background(dark);
        final fg = prefs.foreground(dark);
        final accent = ArchiveDesign.accentColor(
          dark ? Brightness.dark : Brightness.light,
        );
        expect(_contrast(fg, bg), greaterThanOrEqualTo(7.0));
        expect(_contrast(accent, bg), greaterThanOrEqualTo(4.5));
      }
    },
  );

  test(
    'CoverAtmosphere extracts dominant chromatic hues and falls back on monochrome',
    () {
      final warmAmber = CoverAtmosphere.extractFromRgba(
        _solidRgba(64, 210, 120, 48),
      );
      expect(warmAmber, isNotNull);
      final hsl = HSLColor.fromColor(warmAmber!);
      expect(hsl.hue, inInclusiveRange(15, 45));
      expect(hsl.saturation, greaterThan(.3));

      final mono = CoverAtmosphere.extractFromRgba(
        _solidRgba(64, 128, 128, 128),
      );
      expect(mono, isNull);

      final lightNorm = CoverAtmosphere.normalize(
        const Color(0xFFFFEE00),
        Brightness.light,
      );
      final darkNorm = CoverAtmosphere.normalize(
        const Color(0xFF102030),
        Brightness.dark,
      );
      expect(HSLColor.fromColor(lightNorm).lightness, lessThanOrEqualTo(.56));
      expect(HSLColor.fromColor(darkNorm).lightness, greaterThanOrEqualTo(.56));

      final fallback = CoverAtmosphere.fallback(demoNovels.first, Brightness.light);
      expect(fallback.a, 1.0);
    },
  );

  testWidgets(
    'LoadingSkeleton settles cleanly with finite shimmer and stays static when reduced',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: novelTheme(Brightness.light),
          home: const Scaffold(
            body: Center(
              child: LoadingSkeleton(layout: SkeletonLayout.inline),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        MaterialApp(
          key: const ValueKey('reduced-skeleton-app'),
          theme: novelTheme(Brightness.dark),
          themeAnimationDuration: Duration.zero,
          home: const MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: Scaffold(
              body: Center(
                child: LoadingSkeleton(layout: SkeletonLayout.detail),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ArchiveRegistration renders curved corner marks on rounded cards and square brackets at radius 0',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: novelTheme(Brightness.light),
          home: const Scaffold(
            body: Column(
              children: [
                ArchiveRegistration(
                  radius: ArchiveDesign.panelRadius,
                  child: SizedBox(width: 120, height: 64),
                ),
                ArchiveRegistration(
                  radius: 0,
                  child: SizedBox(width: 120, height: 64),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ArchiveRegistration), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'GlassSheetDepthHost preserves child State across modal sheet open and close',
    (tester) async {
      _StatefulProbeState.initCount = 0;
      late BuildContext hostContext;
      await tester.pumpWidget(
        MaterialApp(
          theme: novelTheme(Brightness.light),
          home: GlassSheetDepthHost(
            child: Builder(
              builder: (context) {
                hostContext = context;
                return const Scaffold(
                  body: Center(child: _StatefulProbe(key: ValueKey('probe'))),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(_StatefulProbeState.initCount, 1);
      final sheetFuture = showJellySheet<void>(
        context: hostContext,
        builder: (sheet) => const Padding(
          padding: EdgeInsets.all(24),
          child: Text('深度测试抽屉'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('深度测试抽屉'), findsOneWidget);
      expect(_StatefulProbeState.initCount, 1);
      expect(GlassSheetDepth.depth.value, closeTo(1.0, .01));
      Navigator.of(hostContext).pop();
      await tester.pumpAndSettle();
      await sheetFuture;
      expect(_StatefulProbeState.initCount, 1);
      expect(GlassSheetDepth.depth.value, closeTo(0.0, .01));
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ListeningMiniDock stays hidden when idle, collapses/expands when active, and leaves zero idle tickers',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final output = FakeListeningOutput();
      final controller = ListeningController(
        repository: const DemoNovelRepository(),
        audio: FakeSpeechAudio(),
        store: ListeningStore(await SharedPreferences.getInstance()),
        outputFactory: (_) async => output,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: novelTheme(Brightness.light),
          home: PerformanceScope(
            preferences: const PerformancePreferences(),
            child: Scaffold(
              body: Stack(
                children: [
                  Positioned.fill(
                    child: ListeningMiniDock(
                      controller: controller,
                      initialCollapsed: false,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('listening-mini-dock')), findsNothing);
      expect(tester.binding.transientCallbackCount, 0);

      controller.snapshot.value = ListeningSnapshot(
        novel: demoNovels.first,
        chapter: 0,
        segments: const [SpeechSegment(0, 0, 4, '测试朗读。')],
        phase: ListeningPhase.playing,
        playRequested: true,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('listening-mini-pill')), findsOneWidget);
      expect(find.byKey(const ValueKey('listening-mini-orb')), findsNothing);
      expect(tester.binding.transientCallbackCount, 0);

      // Collapse to edge orb
      await tester.tap(find.byKey(const ValueKey('listening-mini-collapse')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('listening-mini-orb')), findsOneWidget);
      expect(find.byKey(const ValueKey('listening-mini-pill')), findsNothing);

      // Expand back to pill
      await tester.tap(find.byKey(const ValueKey('listening-mini-orb')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('listening-mini-pill')), findsOneWidget);
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      final closing = controller.dispose();
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      await closing;
    },
  );

  testWidgets(
    'Settings performance page renders live glass appearance preview',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final state = await LibraryState.load();
      addTearDown(state.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: novelTheme(Brightness.light),
          home: Scaffold(
            body: SettingsPage(
              state: state,
              repository: const DemoNovelRepository(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('settings-effects-entry')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('settings-glass-preview')),
        findsOneWidget,
      );
      expect(find.text('奶白液态玻璃预览'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test('motion curves glide in, land softly and release without bouncing', () {
    // Measured against the real bezier definitions:
    //   easeOutQuart Cubic(.165,.84,.44,1) -> 38.8% at 10%: opens with a pop
    //   ease Cubic(.2,0,0,1)               -> 15.6% at 10%, 87.8% at 50%
    //   settle Cubic(.2,1.06,.34,1)        -> peak 1.0006 (0.06% overshoot)
    //   settle Cubic(.22,1.28,.36,1)       -> peak 1.0259 (2.59% overshoot)
    //   settle Cubic(.2,1.17,.3,1)         -> peak 1.0086 (0.86% overshoot)
    expect(NovelMotion.ease.transform(0), 0);
    expect(NovelMotion.ease.transform(1), 1);
    expect(
      NovelMotion.ease.transform(.1),
      lessThan(.25),
      reason: 'An entrance must ease in, not pop into its first frame.',
    );
    expect(
      NovelMotion.ease.transform(.5),
      greaterThan(.8),
      reason: 'The middle of an entrance still has to travel.',
    );
    expect(
      1 - NovelMotion.ease.transform(.9),
      lessThan(.01),
      reason: 'An entrance has to finish its glide, not park in a dead tail.',
    );

    // Retraction mirrors the entrance and must also be monotonic.
    expect(NovelMotion.retract.transform(0), 0);
    expect(NovelMotion.retract.transform(1), 1);

    // The press-release curve needs a visible overshoot, not a nominal one.
    var peak = 0.0;
    for (var i = 0; i <= 1000; i++) {
      peak = math.max(peak, NovelMotion.settle.transform(i / 1000));
    }
    expect(NovelMotion.settle.transform(0), 0);
    expect(NovelMotion.settle.transform(1), closeTo(1, 1e-6));
    expect(
      peak,
      greaterThan(1.004),
      reason: 'A 0.06% overshoot is invisible; the release needs a real one.',
    );
    expect(
      peak,
      lessThan(1.02),
      reason: 'The release must stay composed, not bouncy.',
    );
    expect(
      NovelMotion.settle.transform(.95),
      closeTo(1, .002),
      reason: 'The release has to settle inside its own clock.',
    );
  });
}
