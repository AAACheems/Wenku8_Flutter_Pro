import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wenku8_flutter/app_ui.dart';
import 'package:wenku8_flutter/catalog.dart';
import 'package:wenku8_flutter/feature_pages.dart';
import 'package:wenku8_flutter/legacy_transport.dart';
import 'package:wenku8_flutter/library_state.dart';
import 'package:wenku8_flutter/wenku_account.dart';

import 'feature_completion_state_test.dart' show profileXml;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({'reduceMotion': true}));

  test('LegacyTransport surfaces concrete PlatformException messages', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(LegacyTransport.channel, (call) async {
          if (call.method == 'login') {
            throw PlatformException(
              code: 'CLOUDFLARE_CHALLENGE',
              message: '当前节点受安全验证拦截 (403)，请使用「在官网页面登录」',
            );
          }
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(LegacyTransport.channel, null),
    );

    await expectLater(
      LegacyTransport.login('action=login&username=u&password=p'),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('在官网页面登录'),
        ),
      ),
    );
  });

  test('WenkuAccount supports WebView login, line switching, keepLogin and offline init', () async {
    var line = 'net';
    var keep = false;
    var hasWebSession = false;

    final account = WenkuAccount(
      hasSession: () async => hasWebSession,
      clearSession: () async => hasWebSession = false,
      request: (action) async => action == 'action=userinfo' ? profileXml : '1',
      webViewLogin: ({String? line, bool verifyOnly = false}) async {
        hasWebSession = true;
        return true;
      },
      sessionInfoRequest: () async => WenkuSessionInfo(
        hasSession: hasWebSession,
        sessionKind: hasWebSession ? 'web' : 'none',
        siteLine: line,
        keepLogin: keep,
      ),
      setSiteLineRequest: (next) async => line = next,
      setKeepLoginRequest: (next) async => keep = next,
      testConnectionRequest: () async => WenkuConnectionResult(
        ok: true,
        message: '连接正常 (www.wenku8.$line, 42ms)',
        line: line,
      ),
    );

    await account.setSiteLine('cc');
    expect(account.siteLine, 'cc');
    await account.setKeepLogin(true);
    expect(account.keepLogin, true);
    final probe = await account.testConnection();
    expect(probe.ok, true);
    expect(probe.message, contains('www.wenku8.cc'));

    final loggedIn = await account.loginWithWebsite();
    expect(loggedIn, true);
    expect(account.authenticated, true);
    expect(account.profile?.id, 81);

    // Simulate offline app restart: existing session stays authenticated.
    final offlineAccount = WenkuAccount(
      hasSession: () async => true,
      clearSession: () async {},
      request: (_) async => throw const FormatException('连接超时'),
    );
    await offlineAccount.initialize();
    expect(offlineAccount.authenticated, true);
    expect(offlineAccount.error, isNull);
    account.dispose();
    offlineAccount.dispose();
  });

  testWidgets('WenkuAccountPage shows line switch, testConnection, web login and keepLogin controls', (
    tester,
  ) async {
    var line = 'net';
    var keep = false;
    final account = WenkuAccount(
      hasSession: () async => false,
      clearSession: () async {},
      request: (_) async => profileXml,
      sessionInfoRequest: () async => WenkuSessionInfo(
        hasSession: false,
        sessionKind: 'none',
        siteLine: line,
        keepLogin: keep,
      ),
      setSiteLineRequest: (next) async => line = next,
      setKeepLoginRequest: (next) async => keep = next,
      testConnectionRequest: () async => WenkuConnectionResult(
        ok: true,
        message: '连接正常 (www.wenku8.$line)',
        line: line,
      ),
      webViewLogin: ({String? line, bool verifyOnly = false}) async => true,
    );
    await account.initialize();
    final library = LibraryState(await SharedPreferences.getInstance());
    await tester.pumpWidget(
      MaterialApp(
        theme: novelTheme(Brightness.dark),
        home: WenkuAccountPage(
          account: account,
          state: library,
          repository: const DemoNovelRepository(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('account-test-connection')), findsOneWidget);
    expect(find.byKey(const ValueKey('account-site-line')), findsOneWidget);
    expect(find.byKey(const ValueKey('account-web-login')), findsOneWidget);
    expect(find.byKey(const ValueKey('account-keep-login')), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('account-site-line')));
    await tester.pumpAndSettle();
    final siteBtn = tester.widget<GlassTextButton>(
      find.byKey(const ValueKey('account-site-line')),
    );
    expect(siteBtn.onPressed, isNotNull);
    await tester.tap(find.byKey(const ValueKey('account-site-line')));
    await tester.pumpAndSettle();
    expect(account.siteLine, 'cc');

    await tester.tap(find.byKey(const ValueKey('account-test-connection')));
    await tester.pumpAndSettle();
    expect(find.text('连接正常 (www.wenku8.cc)'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('account-web-login')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('account-web-login')));
    await tester.pumpAndSettle();
    expect(account.authenticated, true);
    expect(find.byKey(const ValueKey('account-keep-login')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('account-keep-login')));
    await tester.pumpAndSettle();
    expect(keep, true);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    account.dispose();
    library.dispose();
  });

  testWidgets('logged-in website session hides signIn and exposes verify-only web login button', (
    tester,
  ) async {
    var verifiedOnly = false;
    var resolved = false;
    final account = WenkuAccount(
      hasSession: () async => true,
      clearSession: () async {},
      request: (action) async {
        if (!resolved) throw const FormatException('官网触发安全验证，请点击「在官网页面登录」完成验证');
        return profileXml;
      },
      sessionInfoRequest: () async => const WenkuSessionInfo(
        hasSession: true,
        sessionKind: 'web',
        siteLine: 'net',
        keepLogin: false,
      ),
      testConnectionRequest: () async => const WenkuConnectionResult(
        ok: false,
        message: '官网触发安全验证，请点击「在官网页面登录」完成验证',
        line: 'net',
        challengeRequired: true,
      ),
      webViewLogin: ({String? line, bool verifyOnly = false}) async {
        verifiedOnly = verifyOnly;
        resolved = true;
        return true;
      },
    );
    await account.initialize();
    final library = LibraryState(await SharedPreferences.getInstance());
    await tester.pumpWidget(
      MaterialApp(
        theme: novelTheme(Brightness.light),
        home: WenkuAccountPage(
          account: account,
          state: library,
          repository: const DemoNovelRepository(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('account-sign')), findsNothing);
    expect(find.byKey(const ValueKey('account-web-login')), findsOneWidget);

    // Diagnostics now sit below identity inside the same panel, so on this
    // 600px test viewport they need an explicit scroll like on a real phone.
    await tester.ensureVisible(
      find.byKey(const ValueKey('account-test-connection')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('account-test-connection')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('account-web-login-inline')), findsOneWidget);

    await tester.ensureVisible(
      find.byKey(const ValueKey('account-web-login-inline')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('account-web-login-inline')));
    await tester.pumpAndSettle();
    expect(verifiedOnly, true);
    expect(account.profile?.id, 81);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    account.dispose();
    library.dispose();
  });
}
