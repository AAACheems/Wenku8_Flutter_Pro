import 'package:flutter/services.dart';

class WenkuSessionInfo {
  const WenkuSessionInfo({
    required this.hasSession,
    required this.sessionKind,
    required this.siteLine,
    required this.keepLogin,
  });

  final bool hasSession;
  final String sessionKind;
  final String siteLine;
  final bool keepLogin;

  factory WenkuSessionInfo.fromMap(Map<Object?, Object?>? raw) =>
      WenkuSessionInfo(
        hasSession: raw?['hasSession'] == true,
        sessionKind: (raw?['sessionKind'] as String?) ?? 'none',
        siteLine: (raw?['siteLine'] as String?) ?? 'net',
        keepLogin: raw?['keepLogin'] == true,
      );
}

class WenkuConnectionResult {
  const WenkuConnectionResult({
    required this.ok,
    required this.message,
    required this.line,
    this.challengeRequired = false,
  });

  final bool ok;
  final String message;
  final String line;
  final bool challengeRequired;

  factory WenkuConnectionResult.fromMap(Map<Object?, Object?>? raw) =>
      WenkuConnectionResult(
        ok: raw?['ok'] == true,
        message: (raw?['message'] as String?) ?? '连接状态未知',
        line: (raw?['line'] as String?) ?? 'net',
        challengeRequired: raw?['challengeRequired'] == true,
      );
}

/// The same v1.30 POST bridge. Account cookies never cross into Dart or backups.
abstract final class LegacyTransport {
  static const channel = MethodChannel('org.mewx.wenku8/legacy_api');

  static const _surfaceErrorCodes = {
    'WEB_LOGIN_FAILED',
    'WEB_LOGIN_REQUIRED',
    'WEB_UNAVAILABLE',
    'WEB_CHALLENGE',
    'WEB_SESSION_EXPIRED',
    'WEB_RESPONSE',
    'CLOUDFLARE_CHALLENGE',
    'NETWORK_TIMEOUT',
    'NETWORK_ERROR',
    'HTTP_STATUS',
    'LEGACY_API_RUNTIME',
    'MISSING_SESSION',
    'NO_ACTIVITY',
    'WEB_LOGIN_BUSY',
    'LEGACY_API_ERROR',
  };

  static Object _mapPlatformError(PlatformException failure) {
    final msg = failure.message;
    if (msg != null &&
        msg.isNotEmpty &&
        (_surfaceErrorCodes.contains(failure.code) ||
            failure.code.startsWith('WEB_'))) {
      return FormatException(msg);
    }
    return failure;
  }

  static Future<void> setUpdatePriority(bool enabled) async {
    try {
      await channel.invokeMethod<void>('updatePriority', {'enabled': enabled});
    } on MissingPluginException {
      // Non-Android clients keep the original transport.
    }
  }

  static Future<String> request(String action) => _text('request', action);
  static Future<String> accountRequest(String action) =>
      _text('accountRequest', action);

  /// Read-only routes which the service may gate behind a signed-in session.
  /// Public discovery/search remain independent from account cookies.
  static Future<String> sessionRead(String action) async =>
      await hasSession() ? accountRequest(action) : request(action);
  static Future<String> login(String action) => _text('login', action);
  static Future<Uint8List> accountAvatar() async {
    final bytes = await channel.invokeMethod<Uint8List>('accountAvatar');
    if (bytes == null || bytes.isEmpty) throw const FormatException('账号暂无头像');
    return bytes;
  }

  static Future<String> _text(String method, String action) async {
    try {
      final text = await channel.invokeMethod<String>(method, {
        'action': action,
      });
      if (text == null || text.trim().isEmpty) {
        throw const FormatException('接口返回空内容');
      }
      return text;
    } on PlatformException catch (failure) {
      throw _mapPlatformError(failure);
    }
  }

  static Future<bool> hasSession() async =>
      await channel.invokeMethod<bool>('hasSession') ?? false;
  static Future<void> clearSession() =>
      channel.invokeMethod<void>('clearSession');

  static Future<bool> webViewLogin({
    String? line,
    bool verifyOnly = false,
  }) async {
    try {
      return await channel.invokeMethod<bool>('webViewLogin', {
            'line': ?line,
            'verifyOnly': verifyOnly,
          }) ??
          false;
    } on PlatformException catch (failure) {
      throw _mapPlatformError(failure);
    }
  }

  static Future<WenkuSessionInfo> sessionInfo() async {
    try {
      final raw = await channel.invokeMethod<Map<Object?, Object?>>(
        'sessionInfo',
      );
      return WenkuSessionInfo.fromMap(raw);
    } on MissingPluginException {
      return const WenkuSessionInfo(
        hasSession: false,
        sessionKind: 'none',
        siteLine: 'net',
        keepLogin: false,
      );
    }
  }

  static Future<String> setSiteLine(String line) async {
    try {
      return await channel.invokeMethod<String>('setSiteLine', {
            'line': line,
          }) ??
          line;
    } on MissingPluginException {
      return line;
    } on PlatformException catch (failure) {
      throw _mapPlatformError(failure);
    }
  }

  static Future<WenkuConnectionResult> testConnection() async {
    try {
      final raw = await channel.invokeMethod<Map<Object?, Object?>>(
        'testConnection',
      );
      return WenkuConnectionResult.fromMap(raw);
    } on MissingPluginException {
      return const WenkuConnectionResult(
        ok: false,
        message: '当前平台暂不支持连接测试',
        line: 'net',
      );
    } on PlatformException catch (failure) {
      throw _mapPlatformError(failure);
    }
  }

  static Future<bool> setKeepLogin(bool enabled) async {
    try {
      return await channel.invokeMethod<bool>('setKeepLogin', {
            'enabled': enabled,
          }) ??
          enabled;
    } on MissingPluginException {
      return enabled;
    } on PlatformException catch (failure) {
      throw _mapPlatformError(failure);
    }
  }

  static Future<void> connectPublications(
    String username,
    String password,
  ) async {
    try {
      await channel.invokeMethod<void>('webLogin', {
        'username': username,
        'password': password,
      });
    } on PlatformException catch (failure) {
      if (failure.code.startsWith('WEB_')) {
        throw FormatException(failure.message ?? '分类连接未成功');
      }
      throw _mapPlatformError(failure);
    }
  }

  static Future<String> publicationPage(int library, int page) async =>
      (await channel.invokeMethod<String>('publicationPage', {
        'library': library,
        'page': page,
      })) ??
      '';
  static Future<Uint8List> illustration(String url) async {
    final bytes = await channel.invokeMethod<Uint8List>('illustration', {
      'url': url,
    });
    if (bytes == null || bytes.isEmpty) throw const FormatException('插图内容为空');
    return bytes;
  }

  static Future<void> clearIllustrations() =>
      channel.invokeMethod<void>('clearIllustrations');
  static Future<String> encodeReview(String text) async {
    try {
      final encoded = await channel.invokeMethod<String>('encodeReview', {
        'text': text,
      });
      if (encoded == null || encoded.isEmpty) {
        throw const FormatException('书评编码返回空内容');
      }
      return encoded;
    } on PlatformException catch (error) {
      if (error.code == 'REVIEW_ENCODING') {
        throw const FormatException('原版书评接口使用 GBK，请移除表情或特殊字符后重试；草稿仍保留');
      }
      rethrow;
    }
  }
}
