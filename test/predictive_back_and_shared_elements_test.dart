import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wenku8_flutter/app_interactions.dart';
import 'package:wenku8_flutter/app_ui.dart';
import 'package:wenku8_flutter/bookmark_library_page.dart';
import 'package:wenku8_flutter/catalog.dart';
import 'package:wenku8_flutter/library_state.dart';
import 'package:wenku8_flutter/main.dart';
import 'package:wenku8_flutter/pages.dart';
import 'package:wenku8_flutter/quote_card.dart';
import 'package:wenku8_flutter/reading_history.dart';

Future<Object?> _sendBackGesture(
  WidgetTester tester,
  String method, [
  Map<String, Object?>? arguments,
]) async {
  Object? reply;
  final message = const StandardMethodCodec().encodeMethodCall(
    MethodCall(method, arguments),
  );
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'flutter/backgesture',
    message,
    (ByteData? data) {
      if (data != null) {
        reply = const StandardMethodCodec().decodeEnvelope(data);
      }
    },
  );
  return reply;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'predictive back tracks left/right edge drag, peeks under-route, cancels and commits cleanly',
    (tester) async {
      late BuildContext homeContext;
      await tester.pumpWidget(
        MaterialApp(
          theme: novelTheme(Brightness.dark),
          home: Scaffold(
            body: Builder(
              builder: (context) {
                homeContext = context;
                return const Center(child: Text('主页面'));
              },
            ),
          ),
        ),
      );

      final routeFuture = pushNovelPage<void>(
        homeContext,
        const Scaffold(body: Center(child: Text('预测返回测试页'))),
        reduceMotion: false,
      );
      await tester.pumpAndSettle();
      expect(find.text('预测返回测试页'), findsOneWidget);

      final route =
          ModalRoute.of(tester.element(find.text('预测返回测试页')))!
              as PageRoute<dynamic>;

      // Button back events must NOT enter predictive drag mode.
      await _sendBackGesture(tester, 'startBackGesture', <String, Object?>{
        'touchOffset': null,
        'progress': 0.0,
        'swipeEdge': 0,
      });
      await tester.pump();
      expect(route.popGestureInProgress, isFalse);

      // Start a genuine left-edge Android predictive back gesture.
      await _sendBackGesture(tester, 'startBackGesture', <String, Object?>{
        'touchOffset': <double>[8.0, 400.0],
        'progress': 0.05,
        'swipeEdge': 0, // left
      });
      await tester.pump();
      expect(route.popGestureInProgress, isTrue);

      // Pull back 55% and drift downward vertically.
      await _sendBackGesture(
        tester,
        'updateBackGestureProgress',
        <String, Object?>{
          'touchOffset': <double>[180.0, 480.0],
          'progress': 0.55,
          'swipeEdge': 0,
        },
      );
      await tester.pump();
      expect(route.animation!.value, closeTo(0.45, 0.01));

      // Cancel gesture: route must remain open and cleanly reset to idle.
      await _sendBackGesture(tester, 'cancelBackGesture');
      await tester.pumpAndSettle();
      expect(find.text('预测返回测试页'), findsOneWidget);
      expect(route.popGestureInProgress, isFalse);
      expect(route.animation!.value, closeTo(1.0, 0.001));

      // Commit from RIGHT edge (Android supports both left & right edges).
      await _sendBackGesture(tester, 'startBackGesture', <String, Object?>{
        'touchOffset': <double>[382.0, 410.0],
        'progress': 0.08,
        'swipeEdge': 1, // right
      });
      await tester.pump();
      expect(route.popGestureInProgress, isTrue);

      await _sendBackGesture(
        tester,
        'updateBackGestureProgress',
        <String, Object?>{
          'touchOffset': <double>[210.0, 390.0],
          'progress': 0.62,
          'swipeEdge': 1,
        },
      );
      await tester.pump();
      expect(route.animation!.value, closeTo(0.38, 0.01));

      await _sendBackGesture(tester, 'commitBackGesture');
      await tester.pumpAndSettle();
      await routeFuture;

      expect(find.text('预测返回测试页'), findsNothing);
      expect(find.text('主页面'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('predictive back respects reduceMotion', (tester) async {
    late BuildContext homeContext;
    await tester.pumpWidget(
      MaterialApp(
        theme: novelTheme(Brightness.light),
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
        const Scaffold(body: Center(child: Text('无动效二级页'))),
        reduceMotion: true,
      ),
    );
    await tester.pumpAndSettle();
    final route =
        ModalRoute.of(tester.element(find.text('无动效二级页')))!
            as PageRoute<dynamic>;
    await _sendBackGesture(tester, 'startBackGesture', <String, Object?>{
      'touchOffset': <double>[10.0, 350.0],
      'progress': 0.1,
      'swipeEdge': 0,
    });
    await tester.pump();
    expect(route.popGestureInProgress, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'disabling predictive back keeps the route but skips the card preview',
    (tester) async {
      addTearDown(() => PredictiveBackPreference.sync(true));
      PredictiveBackPreference.sync(false);

      late BuildContext homeContext;
      await tester.pumpWidget(
        MaterialApp(
          theme: novelTheme(Brightness.dark),
          home: Scaffold(
            body: Builder(
              builder: (context) {
                homeContext = context;
                return const Center(child: Text('开关关闭首页'));
              },
            ),
          ),
        ),
      );

      final routeFuture = pushNovelPage<void>(
        homeContext,
        const Scaffold(body: Center(child: Text('开关关闭二级页'))),
        reduceMotion: false,
      );
      await tester.pumpAndSettle();
      expect(find.text('开关关闭二级页'), findsOneWidget);
      final route =
          ModalRoute.of(tester.element(find.text('开关关闭二级页')))!
              as PageRoute<dynamic>;

      // A genuine edge gesture must not start a predictive drag at all.
      await _sendBackGesture(tester, 'startBackGesture', <String, Object?>{
        'touchOffset': <double>[8.0, 400.0],
        'progress': 0.05,
        'swipeEdge': 0,
      });
      await tester.pump();
      expect(route.popGestureInProgress, isFalse);
      expect(route.animation!.value, closeTo(1.0, 0.001));

      // The route is still fully functional: a normal pop still works.
      Navigator.of(tester.element(find.text('开关关闭二级页'))).pop();
      await tester.pumpAndSettle();
      await routeFuture;
      expect(find.text('开关关闭二级页'), findsNothing);
      expect(find.text('开关关闭首页'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'toggling the preference reaches an already-pushed route without a restart',
    (tester) async {
      addTearDown(() => PredictiveBackPreference.sync(true));
      PredictiveBackPreference.sync(true);

      late BuildContext homeContext;
      await tester.pumpWidget(
        MaterialApp(
          theme: novelTheme(Brightness.light),
          home: Scaffold(
            body: Builder(
              builder: (context) {
                homeContext = context;
                return const Center(child: Text('热生效首页'));
              },
            ),
          ),
        ),
      );
      pushNovelPage<void>(
        homeContext,
        const Scaffold(body: Center(child: Text('热生效二级页'))),
        reduceMotion: false,
      );
      await tester.pumpAndSettle();
      final route =
          ModalRoute.of(tester.element(find.text('热生效二级页')))!
              as PageRoute<dynamic>;

      // Enabled: the edge gesture drives the predictive preview.
      await _sendBackGesture(tester, 'startBackGesture', <String, Object?>{
        'touchOffset': <double>[8.0, 400.0],
        'progress': 0.05,
        'swipeEdge': 0,
      });
      await tester.pump();
      expect(route.popGestureInProgress, isTrue);
      await _sendBackGesture(tester, 'cancelBackGesture');
      await tester.pumpAndSettle();
      expect(route.popGestureInProgress, isFalse);

      // Flip the switch while the route stays on the stack.
      PredictiveBackPreference.sync(false);
      await tester.pump();
      await _sendBackGesture(tester, 'startBackGesture', <String, Object?>{
        'touchOffset': <double>[8.0, 400.0],
        'progress': 0.05,
        'swipeEdge': 0,
      });
      await tester.pump();
      expect(
        route.popGestureInProgress,
        isFalse,
        reason: 'A live switch change must reach routes already on the stack.',
      );
      expect(find.text('热生效二级页'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test('predictive back preference persists and defaults to enabled', () async {
    SharedPreferences.setMockInitialValues({});
    final fresh = await LibraryState.load();
    expect(fresh.predictiveBack, isTrue);
    await fresh.setPredictiveBack(false);
    fresh.dispose();

    final restored = await LibraryState.load();
    expect(restored.predictiveBack, isFalse);
    await restored.setPredictiveBack(true);
    restored.dispose();

    final reEnabled = await LibraryState.load();
    expect(reEnabled.predictiveBack, isTrue);
    reEnabled.dispose();
  });

  testWidgets(
    'shared element heroes connect My -> Settings -> Effects and Bookmarks -> QuoteCard',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues({'reduceMotion': false});
      final state = await LibraryState.load();
      await state.addBookmark(
        novel: demoNovels[0],
        quote: '在静谧的书库里，共用元素在页面之间自然滑行。',
        position: ReadingPosition(
          chapter: 0,
          chapterId: demoNovels[0].chapters.first.id,
          paragraphIndex: 0,
          textOffset: 0,
          offset: 0,
          fraction: 0.2,
          fontSize: 18,
          lineHeight: 1.75,
          width: 340,
          updatedAt: 1796790000000,
        ),
      );

      await tester.pumpWidget(
        NovelApp(state: state, repository: const DemoNovelRepository()),
      );
      await tester.pumpAndSettle();

      // Switch to My tab
      await tester.tap(
        find.byKey(const ValueKey('dock-tab-3')),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();

      // Verify MyPage exposes shared element heroes for avatar and settings.
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Hero &&
              w.tag == const SharedHeroTag('my', 'settings') &&
              w.transitionOnUserGestures,
        ),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Hero && w.tag == const SharedHeroTag('my', 'account-avatar'),
        ),
        findsOneWidget,
      );

      // Push Settings -> mid-flight Hero shuttle runs cleanly without error.
      await tester.tap(find.byKey(const ValueKey('my-settings')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();

      // Verify Settings -> Effects shared icon Hero exists and flies cleanly.
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Hero &&
              w.tag == const SharedHeroTag('settings', 'section', 'effects'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('settings-effects-entry')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('settings-glass-preview')),
        findsOneWidget,
      );

      // Predictive back commit from Settings Effects -> Settings
      await _sendBackGesture(tester, 'startBackGesture', <String, Object?>{
        'touchOffset': <double>[12.0, 400.0],
        'progress': 0.1,
        'swipeEdge': 0,
      });
      await tester.pump();
      await _sendBackGesture(
        tester,
        'updateBackGestureProgress',
        <String, Object?>{
          'touchOffset': <double>[160.0, 420.0],
          'progress': 0.5,
          'swipeEdge': 0,
        },
      );
      await tester.pump();
      await _sendBackGesture(tester, 'commitBackGesture');
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('settings-effects-entry')),
        findsOneWidget,
      );

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // My -> Bookmarks -> QuoteCardPage shared quote Hero flight
      await tester.tap(find.byKey(const ValueKey('my-bookmarks')));
      await tester.pumpAndSettle();
      expect(find.byType(BookmarkLibraryPage), findsOneWidget);

      final shareBtn = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('bookmark-share-'),
      );
      expect(shareBtn, findsOneWidget);
      await tester.tap(shareBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(find.byType(QuoteCardPage), findsOneWidget);
      expect(find.byKey(const ValueKey('quote-card-preview')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ReadingHistoryPage displays NovelCover with CoverHeroTag and triggers PaperCoverFlight',
    (tester) async {
      SharedPreferences.setMockInitialValues({'reduceMotion': false});
      final state = await LibraryState.load();
      await state.rememberNovel(demoNovels[0]);
      await state.savePosition(
        novel: demoNovels[0],
        chapter: 0,
        offset: 120,
        maximum: 360,
        width: 340,
        paragraphIndex: 2,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: novelTheme(Brightness.dark),
          home: ReadingHistoryPage(
            state: state,
            repository: const DemoNovelRepository(),
            onOpenWithCover: (ctx, id, novel, tag) => openDetail(
              ctx,
              novel,
              state,
              const DemoNovelRepository(),
              coverHeroTag: tag,
            ),
            onOpen: (_, _, _) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      final cover = find.byWidgetPredicate(
        (w) => w is NovelCover && w.heroTag is CoverHeroTag,
      );
      expect(cover, findsOneWidget);

      await tester.tap(find.text(demoNovels[0].title).last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(
        find.byKey(ValueKey('cover-flight-${demoNovels[0].id}')),
        findsOneWidget,
      );
      await tester.pumpAndSettle();
      expect(find.byType(DetailPage), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('SharedElementHero omits Hero when animations are disabled', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: MaterialApp(
          home: SharedElementHero(
            tag: SharedHeroTag('test', 'badge'),
            child: Icon(CupertinoIcons.book),
          ),
        ),
      ),
    );
    expect(find.byType(Hero), findsNothing);
    expect(find.byIcon(CupertinoIcons.book), findsOneWidget);
  });

  testWidgets(
    'ReaderPage arms predictive back after first back notice and commits on second edge swipe',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'readerChromeVisible': true,
        'readerChromeHintSeen': true,
        'reduceMotion': false,
      });
      final state = await LibraryState.load();
      addTearDown(state.dispose);

      late BuildContext homeContext;
      await tester.pumpWidget(
        MaterialApp(
          theme: novelTheme(Brightness.light),
          home: Scaffold(
            body: Builder(
              builder: (context) {
                homeContext = context;
                return const Center(child: Text('详情主页'));
              },
            ),
          ),
        ),
      );

      final future = pushNovelPage<void>(
        homeContext,
        ReaderPage(
          novel: demoNovels.first,
          state: state,
          repository: const DemoNovelRepository(),
          initialChapter: 0,
        ),
        reduceMotion: false,
      );
      await tester.pumpAndSettle();
      expect(find.byType(ReaderPage), findsOneWidget);

      final route =
          ModalRoute.of(tester.element(find.byType(ReaderPage)))!
              as PageRoute<dynamic>;

      // Before first back, ReaderPage guards against accidental exits.
      expect(route.popGestureEnabled, isFalse);

      // First back shows transient notice and arms predictive back.
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.text('再滑动一次退出阅读'), findsOneWidget);
      expect(route.popGestureEnabled, isTrue);

      // Second gesture uses real Android predictive back drag -> commit!
      await _sendBackGesture(tester, 'startBackGesture', <String, Object?>{
        'touchOffset': <double>[10.0, 420.0],
        'progress': 0.08,
        'swipeEdge': 0,
      });
      await tester.pump();
      expect(route.popGestureInProgress, isTrue);

      await _sendBackGesture(
        tester,
        'updateBackGestureProgress',
        <String, Object?>{
          'touchOffset': <double>[190.0, 440.0],
          'progress': 0.56,
          'swipeEdge': 0,
        },
      );
      await tester.pump();
      expect(route.animation!.value, closeTo(0.44, 0.02));

      await _sendBackGesture(tester, 'commitBackGesture');
      await tester.pumpAndSettle();
      await future;

      expect(find.byType(ReaderPage), findsNothing);
      expect(find.text('再滑动一次退出阅读'), findsNothing);
      expect(find.text('详情主页'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'GlassButtonTone applies semantic tint/foreground and originRect zoom supports predictive back',
    (tester) async {
      late BuildContext homeContext;
      for (final brightness in Brightness.values) {
        await tester.pumpWidget(
          MaterialApp(
            theme: novelTheme(brightness),
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  homeContext = context;
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      GlassPillButton(
                        icon: CupertinoIcons.book,
                        label: '继续阅读',
                        tone: GlassButtonTone.primary,
                        onPressed: () {},
                      ),
                      GlassTextButton(
                        tone: GlassButtonTone.destructive,
                        onPressed: () {},
                        child: const AppText('退出账号'),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final primaryGlass = tester.widget<LiquidGlass>(
          find.descendant(
            of: find.byType(GlassPillButton),
            matching: find.byType(LiquidGlass),
          ),
        );
        final destructiveGlass = tester.widget<LiquidGlass>(
          find.descendant(
            of: find.byType(GlassTextButton),
            matching: find.byType(LiquidGlass),
          ),
        );
        expect(primaryGlass.tintColor, isNotNull);
        expect(destructiveGlass.tintColor, isNotNull);
        expect(primaryGlass.tintColor, isNot(destructiveGlass.tintColor));
      }

      // Origin-rect zoom route (Detail cover -> Fullscreen cover) + Predictive Back
      final zoomFuture = pushNovelPage<void>(
        homeContext,
        const Scaffold(body: Center(child: Text('封面大图'))),
        reduceMotion: false,
        originRect: const Rect.fromLTWH(24, 100, 118, 166),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      expect(find.text('封面大图'), findsOneWidget);
      await tester.pumpAndSettle();

      await _sendBackGesture(tester, 'startBackGesture', <String, Object?>{
        'touchOffset': <double>[380.0, 420.0],
        'progress': 0.1,
        'swipeEdge': 1,
      });
      await tester.pump();
      await _sendBackGesture(tester, 'commitBackGesture');
      await tester.pumpAndSettle();
      await zoomFuture;
      expect(find.text('封面大图'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
