import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as lgw;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wenku8_flutter/app_ui.dart';
import 'package:wenku8_flutter/catalog.dart';
import 'package:wenku8_flutter/cloud_library_page.dart';
import 'package:wenku8_flutter/cloud_sources.dart';
import 'package:wenku8_flutter/feature_pages.dart';
import 'package:wenku8_flutter/legacy_transport.dart';
import 'package:wenku8_flutter/library_state.dart';
import 'package:wenku8_flutter/main.dart';
import 'package:wenku8_flutter/pages.dart';
import 'package:wenku8_flutter/reading_history.dart';
import 'package:wenku8_flutter/review_pages.dart';
import 'package:wenku8_flutter/updates/update_page.dart';
import 'package:wenku8_flutter/wenku_account.dart';
import 'package:wenku8_flutter/wenku_reviews.dart';

import 'feature_completion_state_test.dart' show profileXml;
import 'support/visual_review.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadReviewFonts);

  testWidgets('TabSpatialTransition glides in click direction with zero rebuilds', (
    tester,
  ) async {
    final clock = AnimationController(
      vsync: tester,
      duration: NovelMotion.tabSwitch,
    );
    var builds = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 320,
            height: 500,
            child: TabSpatialTransition(
              animation: clock,
              outgoing: false,
              direction: 1,
              child: Builder(
                builder: (_) {
                  builds++;
                  return const ColoredBox(color: Colors.white);
                },
              ),
            ),
          ),
        ),
      ),
    );
    final render = tester.renderObject<TabSpatialRender>(
      find.byType(TabSpatialTransition),
    );
    clock.value = 0.25;
    await tester.pump();
    // Clicking a tab to the right (+1) brings incoming page from the right (+x)
    // using pure opaque translation (zero OpacityLayer saveLayer, scale == 1).
    expect(render.debugUsesOpacityLayer, isFalse);
    expect(render.displacement.dx, greaterThan(0));
    expect(render.scale, 1.0);
    expect(render.scrimAlpha, 0.0);
    clock.value = 1.0;
    await tester.pump();
    expect(render.displacement, Offset.zero);
    expect(render.scale, 1.0);
    expect(render.scrimAlpha, 0.0);
    expect(builds, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    clock.dispose();
  });

  testWidgets('secondary route adds depth parallax and respects reduceMotion', (
    tester,
  ) async {
    late BuildContext homeContext;
    await tester.pumpWidget(
      MaterialApp(
        theme: novelTheme(Brightness.dark),
        home: Scaffold(
          body: Builder(
            builder: (context) {
              homeContext = context;
              return const Center(child: Text('首页'));
            },
          ),
        ),
      ),
    );
    Navigator.of(homeContext).push(
      softRoute<void>(
        const Scaffold(body: Center(child: Text('二级页'))),
        reduceMotion: false,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 160));
    expect(find.text('二级页'), findsOneWidget);
    await tester.pumpAndSettle();
    Navigator.of(homeContext).pop();
    await tester.pumpAndSettle();
    expect(find.text('二级页'), findsNothing);

    Navigator.of(homeContext).push(
      softRoute<void>(
        const Scaffold(body: Center(child: Text('无动效页'))),
        reduceMotion: true,
      ),
    );
    await tester.pump();
    expect(find.text('无动效页'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final brightness in Brightness.values) {
    testWidgets(
      'render and audit all core app pages (${brightness.name})',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        SharedPreferences.setMockInitialValues({
          'reduceMotion': true,
          'theme': brightness == Brightness.dark ? 'dark' : 'light',
          'readerChromeVisible': true,
          'readerChromeHintSeen': true,
        });
        final state = await LibraryState.load();
        await state.setTheme(
          brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
        );
        await state.toggleShelf(demoNovels[0].id);
        await state.toggleShelf(demoNovels[1].id);
        await state.rememberNovel(demoNovels[0]);
        await state.rememberNovel(demoNovels[1]);
        await state.savePosition(
          novel: demoNovels[0],
          chapter: 0,
          offset: 120,
          maximum: 360,
          width: 340,
          paragraphIndex: 2,
        );
        await state.addBookmark(
          novel: demoNovels[0],
          quote: '在静谧的书库里，光线顺着玻璃边缘微微折弯，文字像纸页上的刻痕一样清晰。',
          position: ReadingPosition(
            chapter: 0,
            chapterId: demoNovels[0].chapters.first.id,
            paragraphIndex: 1,
            textOffset: 0,
            offset: 60,
            fraction: 0.18,
            fontSize: 18,
            lineHeight: 1.75,
            width: 340,
            updatedAt: 1796790000000,
          ),
        );

        final boundary = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundary,
            child: NovelApp(
              state: state,
              repository: const DemoNovelRepository(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('轻小说文库'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await captureReview(tester, boundary, '01-discover-${brightness.name}');

        // 02: Shelf tab
        await tester.tap(
          find.byKey(const ValueKey('dock-tab-1')),
          warnIfMissed: false,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await captureReview(tester, boundary, '02-shelf-${brightness.name}');

        // 03: My tab
        await tester.tap(
          find.byKey(const ValueKey('dock-tab-3')),
          warnIfMissed: false,
        );
        await tester.pumpAndSettle();
        await tester.runAsync(
          () => precacheImage(
            // MyPage decodes the icon through a 56pt ResizeImage, so the bare
            // AssetImage resolves a different cache key and the capture can
            // still show an undecoded frame.
            ResizeImage(
              const AssetImage('assets/branding/app-icon.png'),
              width: (56 * tester.view.devicePixelRatio).round(),
              height: (56 * tester.view.devicePixelRatio).round(),
            ),
            tester.element(find.byKey(const ValueKey('my-account'))),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('my-settings')), findsOneWidget);
        expect(tester.takeException(), isNull);
        await captureReview(tester, boundary, '03-my-${brightness.name}');

        // 04: Settings hub
        await tester.tap(find.byKey(const ValueKey('my-settings')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('settings-effects-entry')), findsOneWidget);
        expect(tester.takeException(), isNull);
        await captureReview(
          tester,
          boundary,
          '04-settings-hub-${brightness.name}',
        );

        // 05: Settings -> Performance & Effects (live glass preview + sliders)
        await tester.tap(find.byKey(const ValueKey('settings-effects-entry')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('settings-glass-preview')), findsOneWidget);
        expect(tester.takeException(), isNull);
        await captureReview(
          tester,
          boundary,
          '05-settings-effects-${brightness.name}',
        );

        // Pop back to My -> Bookmarks -> About
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();

        // 06: Bookmarks page
        await tester.tap(find.byKey(const ValueKey('my-bookmarks')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('bookmark-search')), findsOneWidget);
        expect(tester.takeException(), isNull);
        await captureReview(
          tester,
          boundary,
          '06-bookmarks-${brightness.name}',
        );

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();

        // Standalone renders of Detail, Reader, History, Account (signed-out & signed-in), About
        Widget wrap(Widget page) => RepaintBoundary(
          key: boundary,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: novelTheme(brightness),
            home: lgw.GlassTheme(
              data: lgw.GlassThemeData.ios26(brightness: brightness),
              child: GlassAppearance(
                blur: state.glassBlur,
                opacity: state.glassOpacity,
                child: page,
              ),
            ),
          ),
        );

        // 07: Detail page
        await tester.pumpWidget(
          wrap(
            DetailPage(
              novel: demoNovels[0],
              state: state,
              repository: const DemoNovelRepository(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('detail-read-button')), findsOneWidget);
        expect(tester.takeException(), isNull);
        await captureReview(tester, boundary, '07-detail-${brightness.name}');

        // 08: Reader page with chrome visible
        await tester.pumpWidget(
          wrap(
            ReaderPage(
              novel: demoNovels[0],
              state: state,
              repository: const DemoNovelRepository(),
              initialChapter: 0,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('reader-liquid-dock')), findsOneWidget);
        expect(tester.takeException(), isNull);
        await captureReview(tester, boundary, '08-reader-${brightness.name}');

        // 09: Reading history page
        await tester.pumpWidget(
          wrap(
            ReadingHistoryPage(
              state: state,
              repository: const DemoNovelRepository(),
              onOpen: (_, _, _) {},
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('最近阅读'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await captureReview(tester, boundary, '09-history-${brightness.name}');

        // 10: Wenku Account logged-out & logged-in + About page
        final loggedOut = WenkuAccount(
          hasSession: () async => false,
          clearSession: () async {},
          loginRequest: (_) async => '1',
          request: (_) async => profileXml,
        );
        await loggedOut.initialize();
        await tester.pumpWidget(
          wrap(
            WenkuAccountPage(
              account: loggedOut,
              state: state,
              repository: const DemoNovelRepository(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.runAsync(
          () => precacheImage(
            ResizeImage(
              const AssetImage('assets/branding/app-icon.png'),
              width: 44,
              height: 44,
            ),
            tester.element(find.byType(WenkuAccountPage)),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('account-web-login')), findsOneWidget);
        expect(tester.takeException(), isNull);
        await captureReview(
          tester,
          boundary,
          '10-account-login-${brightness.name}',
        );

        final loggedIn = WenkuAccount(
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
        await loggedIn.initialize();
        await tester.pumpWidget(
          wrap(
            WenkuAccountPage(
              account: loggedIn,
              state: state,
              repository: const DemoNovelRepository(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('测试连接'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await captureReview(
          tester,
          boundary,
          '11-account-signed-${brightness.name}',
        );

        // 12: About page
        await tester.pumpWidget(wrap(const AppUpdatePage(updates: null)));
        await tester.pumpAndSettle();
        expect(find.text('关于轻小说文库'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await captureReview(tester, boundary, '12-about-${brightness.name}');

        // 13: Cloud sources page
        final cloudSettings = CloudSourceSettings();
        await tester.pumpWidget(
          wrap(
            CloudLibraryPage(
              settings: cloudSettings,
              onImport: (_, _) async => demoNovels.first,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('网盘导入'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await captureReview(
          tester,
          boundary,
          '13-cloud-sources-${brightness.name}',
        );

        // 14: Reviews page
        final reviewFeed = WenkuReviewFeed(
          id: demoNovels.first.id,
          request: (_) async =>
              '<result><page num="1"/><item rid="81" timestamp="20261201120000" replies="3"><user uid="81">读者甲</user><title>第一卷观感</title><content>节奏明快，氛围渲染很出色。</content></item></result>',
        );
        await tester.pumpWidget(
          wrap(
            WenkuReviewsPage(
              novel: demoNovels.first,
              account: loggedOut,
              state: state,
              repository: const DemoNovelRepository(),
              feed: reviewFeed,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('作品评论'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await captureReview(tester, boundary, '14-reviews-${brightness.name}');

        await tester.pumpWidget(const SizedBox());
        cloudSettings.dispose();
        reviewFeed.dispose();
        loggedOut.dispose();
        loggedIn.dispose();
        state.dispose();
      },
    );
  }
}
