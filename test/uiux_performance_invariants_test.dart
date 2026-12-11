import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as lgw;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wenku8_flutter/app_interactions.dart';
import 'package:wenku8_flutter/app_ui.dart';
import 'package:wenku8_flutter/catalog.dart';
import 'package:wenku8_flutter/easy_glass.dart';
import 'package:wenku8_flutter/glass_dock.dart';
import 'package:wenku8_flutter/glass_optics.dart';
import 'package:wenku8_flutter/legacy_transport.dart';
import 'package:wenku8_flutter/library_state.dart';
import 'package:wenku8_flutter/main.dart';
import 'package:wenku8_flutter/native_effects.dart';
import 'package:wenku8_flutter/review_pages.dart';
import 'package:wenku8_flutter/wenku_account.dart';
import 'package:wenku8_flutter/wenku_reviews.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'RouteGlassMotionScope steps glass to standard only while animating with zero per-frame rebuilds',
    (tester) async {
      final controller = AnimationController(
        vsync: tester,
        duration: const Duration(milliseconds: 300),
      );
      addTearDown(controller.dispose);
      var scopeBuilds = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: RouteGlassMotionScope(
            animation: controller,
            useModalRoute: false,
            child: Builder(
              builder: (context) {
                scopeBuilds++;
                final transitioning = GlassMotionQualityScope.isTransitioning(
                  context,
                );
                return Column(
                  children: [
                    Text(transitioning ? 'moving' : 'resting'),
                    EasyGlassSurface(
                      radius: 24,
                      thickness: 20,
                      blur: 8,
                      refractiveIndex: 1.33,
                      tint: const Color(0xDDFFFDF8),
                      emission: 0.01,
                      activation: 0,
                      child: const SizedBox(width: 80, height: 40),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      );

      expect(find.text('resting'), findsOneWidget);
      expect(
        tester.widget<lgw.AdaptiveGlass>(find.byType(lgw.AdaptiveGlass)).quality,
        lgw.GlassQuality.premium,
      );
      expect(scopeBuilds, 1);

      // Start animation: flips once to standard and stays at 1 rebuild across ticks.
      controller.forward();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('moving'), findsOneWidget);
      expect(
        tester.widget<lgw.AdaptiveGlass>(find.byType(lgw.AdaptiveGlass)).quality,
        lgw.GlassQuality.standard,
      );
      final movingBuilds = scopeBuilds;
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));
      expect(
        scopeBuilds,
        movingBuilds,
        reason: 'RouteGlassMotionScope must not rebuild per animation tick.',
      );

      // Complete animation: flips once back to premium.
      await tester.pumpAndSettle();
      expect(find.text('resting'), findsOneWidget);
      expect(
        tester.widget<lgw.AdaptiveGlass>(find.byType(lgw.AdaptiveGlass)).quality,
        lgw.GlassQuality.premium,
      );
    },
  );

  testWidgets(
    'HomeShell keeps GlassDock free of Opacity and shares backdrop batch with header buttons',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final state = await LibraryState.load();
      await tester.pumpWidget(
        NovelApp(state: state, repository: const DemoNovelRepository()),
      );
      await tester.pumpAndSettle();

      final dock = find.byKey(const ValueKey('liquid-dock'));
      expect(dock, findsOneWidget);
      expect(
        find.ancestor(of: dock, matching: find.byType(Opacity)),
        findsNothing,
        reason: 'Opacity at any value ejects GlassDock from GlassBackdropGroup.',
      );

      final dockSurface = find.byKey(const ValueKey('dock-fluid-surface'));
      final headerSearch = find.byWidgetPredicate(
        (w) => w is GlassIconButton && w.label == '搜索',
      );
      final dockKey = lgw.GlassBackdropGroup.keyOf(tester.element(dockSurface));
      final headerKey = lgw.GlassBackdropGroup.keyOf(
        tester.element(headerSearch),
      );
      expect(dockKey, isNotNull);
      expect(
        headerKey,
        same(dockKey),
        reason: 'Header buttons and GlassDock share one hoisted backdrop group.',
      );

      // Opening search still must not wrap live GlassDock in Opacity.
      await tester.tap(
        find.descendant(of: headerSearch, matching: find.byType(InkWell)).first,
      );
      await tester.pump(const Duration(milliseconds: 60));
      expect(
        find.ancestor(of: dock, matching: find.byType(Opacity)),
        findsNothing,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'TabSpatialTransition paints outgoing parallax + scrim with zero OpacityLayer',
    (tester) async {
      final clock = AnimationController(
        vsync: tester,
        duration: NovelMotion.tabSwitch,
      );
      addTearDown(clock.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: SizedBox(
            width: 400,
            height: 800,
            child: TabSpatialTransition(
              animation: clock,
              outgoing: true,
              direction: 1,
              child: const ColoredBox(color: Colors.white),
            ),
          ),
        ),
      );
      final render = tester.renderObject<TabSpatialRender>(
        find.byType(TabSpatialTransition),
      );
      clock.value = 0.5;
      await tester.pump();
      expect(render.debugUsesOpacityLayer, isFalse);
      expect(render.displacement.dx, lessThan(0));
      expect(render.scale, lessThan(1.0));
      expect(render.scrimAlpha, greaterThan(0.0));
    },
  );

  testWidgets(
    'GlassShadowPainter caches pictures and dark inline glass buttons skip cast shadow pass',
    (tester) async {
      GlassShadowPainter.clearCache();
      for (var i = 0; i < 4; i++) {
        final recorder = ui.PictureRecorder();
        const GlassShadowPainter(
          radius: 24,
          alpha: 0.042,
        ).paint(Canvas(recorder), const Size(46, 46));
        recorder.endRecording().dispose();
      }
      expect(GlassShadowPainter.debugCacheSize, 1);

      await tester.pumpWidget(
        MaterialApp(
          theme: novelTheme(Brightness.dark),
          home: Scaffold(
            body: Center(
              child: GlassIconButton(
                icon: CupertinoIcons.search,
                label: '搜索',
                onPressed: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is CustomPaint && w.foregroundPainter is GlassShadowPainter,
        ),
        findsNothing,
        reason: 'Dark-mode inline glass buttons skip absorbed external shadows.',
      );
    },
  );

  testWidgets(
    'ContentPanel omits AnimatedScale and InkWell when onTap is null',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: novelTheme(Brightness.light),
          home: const Scaffold(
            body: Column(
              children: [
                ContentPanel(
                  key: ValueKey('static-panel'),
                  child: Text('静态卡片'),
                ),
              ],
            ),
          ),
        ),
      );
      final panel = find.byKey(const ValueKey('static-panel'));
      expect(
        find.descendant(of: panel, matching: find.byType(AnimatedScale)),
        findsNothing,
      );
      expect(
        find.descendant(of: panel, matching: find.byType(InkWell)),
        findsNothing,
      );
    },
  );

  testWidgets(
    'RouteGlassAppearance keeps covered routes idle during live glass slider drags and syncs on pop',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final state = await LibraryState.load();
      var homeAppearanceBuilds = 0;
      late BuildContext homeContext;

      await tester.pumpWidget(
        MaterialApp(
          theme: novelTheme(Brightness.light),
          builder: (context, child) => GlassAppearanceSource(
            changes: state.glassChanges,
            blur: () => state.glassBlur,
            opacity: () => state.glassOpacity,
            child: child!,
          ),
          home: RouteGlassAppearance(
            child: Builder(
              builder: (context) {
                homeContext = context;
                homeAppearanceBuilds++;
                final appearance = GlassAppearance.of(context);
                return Scaffold(
                  body: Text(
                    'home:${appearance.blur.round()}:${(appearance.opacity * 100).round()}',
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('home:8:87'), findsOneWidget);

      // Push a secondary route covering home.
      pushNovelPage<void>(
        homeContext,
        Builder(
          builder: (context) {
            final appearance = GlassAppearance.of(context);
            return Scaffold(
              body: Text(
                'top:${appearance.blur.round()}:${(appearance.opacity * 100).round()}',
              ),
            );
          },
        ),
        reduceMotion: true,
      );
      await tester.pumpAndSettle();
      expect(find.text('top:8:87'), findsOneWidget);
      final buildsWhileCovered = homeAppearanceBuilds;

      // Rapid slider preview ticks must update top route without rebuilding home.
      for (final blur in [10.0, 14.0, 18.0, 22.0]) {
        await state.setGlassBlur(blur, persist: false);
        await tester.pump();
      }
      expect(find.text('top:22:87'), findsOneWidget);
      expect(
        homeAppearanceBuilds,
        buildsWhileCovered,
        reason: 'Covered offstage routes must stay idle during slider drags.',
      );

      // Pop back: home syncs immediately to the latest appearance.
      Navigator.of(homeContext).pop();
      await tester.pumpAndSettle();
      expect(find.text('home:22:87'), findsOneWidget);
    },
  );

  testWidgets(
    'NativeBackdrop stays batch-eligible even when activation > 0',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NativeBackdrop(
              effect: NativeEffect.glass,
              activation: 0.9,
              child: const SizedBox(width: 100, height: 48),
            ),
          ),
        ),
      );
      final easy = tester.widget<EasyGlassSurface>(
        find.byType(EasyGlassSurface),
      );
      expect(easy.independent, isFalse);
    },
  );

  testWidgets(
    'GlassDock tap cancel resets sliding pill to selectedIndex without sticking',
    (tester) async {
      var selected = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: novelTheme(Brightness.light),
          home: Scaffold(
            body: Center(
              child: StatefulBuilder(
                builder: (context, setState) => GlassDock(
                  selectedIndex: selected,
                  items: const [
                    GlassDockItem(CupertinoIcons.compass, '发现'),
                    GlassDockItem(CupertinoIcons.book, '书架'),
                    GlassDockItem(CupertinoIcons.person, '我的'),
                  ],
                  onSelected: (index) => setState(() => selected = index),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Press down on tab 2 then drag vertically off-dock to cancel tap.
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('dock-tab-2'))),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await gesture.moveBy(const Offset(0, -140));
      await tester.pump(const Duration(milliseconds: 50));
      await gesture.up();
      await tester.pumpAndSettle();

      expect(selected, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ArchiveMasthead, ArchiveSection and ContentNotice emit Semantics(header: true)',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          theme: novelTheme(Brightness.light),
          home: const Scaffold(
            body: Column(
              children: [
                ArchiveMasthead(title: '发现主标题', code: '01 / DISCOVER'),
                ArchiveSection(title: '分区标题', code: 'SECTION / A'),
                Expanded(
                  child: ContentNotice(
                    icon: CupertinoIcons.exclamationmark_triangle,
                    title: '提示标题',
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      for (final label in ['发现主标题', '分区标题', '提示标题']) {
        final node = tester.getSemantics(find.text(label));
        expect(
          node.flagsCollection.isHeader,
          isTrue,
          reason: '$label must expose heading semantics',
        );
      }
      semantics.dispose();
    },
  );

  testWidgets(
    'WenkuReviewsPage hides compose button in pure web session per Rule 2',
    (tester) async {
      SharedPreferences.setMockInitialValues({'reduceMotion': true});
      final state = await LibraryState.load();
      addTearDown(state.dispose);
      final account = WenkuAccount(
        hasSession: () async => true,
        clearSession: () async {},
        request: (_) async => '',
        sessionInfoRequest: () async => const WenkuSessionInfo(
          hasSession: true,
          siteLine: 'net',
          keepLogin: true,
          sessionKind: 'web',
        ),
      );
      await account.initialize();
      addTearDown(account.dispose);
      final feed = WenkuReviewFeed(
        id: 71,
        request: (_) async => '<result><page num="1"/></result>',
      );
      addTearDown(feed.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: novelTheme(Brightness.light),
          home: WenkuReviewsPage(
            novel: demoNovels.first,
            account: account,
            state: state,
            repository: const DemoNovelRepository(),
            feed: feed,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('review-compose')), findsNothing);
      expect(find.textContaining('官网会话'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
