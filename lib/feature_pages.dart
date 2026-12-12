import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_interactions.dart';
import 'app_ui.dart';
import 'catalog.dart';
import 'library_state.dart';
import 'library_workspace.dart';
import 'novel_feed_controller.dart';
import 'pages.dart' show DiscoverPage, openDetail;
import 'publication_catalog.dart';
import 'wenku_account.dart';
import 'wenku_features.dart';
import 'web_publication_catalog.dart';

export 'app_ui.dart' show confirmNovelAction;

class ArchiveFeaturePage extends StatelessWidget {
  const ArchiveFeaturePage({
    super.key,
    required this.title,
    required this.code,
    required this.child,
    this.actions = const [],
    this.canPop = true,
    this.heroIcon,
    this.iconHeroTag,
  });
  final String title, code;
  final Widget child;
  final List<Widget> actions;
  final bool canPop;
  final IconData? heroIcon;
  final Object? iconHeroTag;
  @override
  Widget build(BuildContext context) => LibraryWorkspace(
    child: Scaffold(
      body: Atmosphere(
        child: GlassHeaderLayout(
          header: ArchiveHeaderBar(
            leading: GlassIconButton(
              icon: CupertinoIcons.back,
              label: '返回',
              onPressed: canPop ? () => Navigator.maybePop(context) : null,
            ),
            title: ArchiveRouteTitle(
              title: title,
              code: code,
              leadingBadge: heroIcon == null
                  ? null
                  : SharedElementHero.iconBadge(
                      context,
                      icon: heroIcon!,
                      tag: iconHeroTag,
                    ),
            ),
            actions: actions,
          ),
          body: child,
        ),
      ),
    ),
  );
}

EdgeInsets featurePadding(BuildContext context) {
  final media = MediaQuery.paddingOf(context);
  return EdgeInsets.fromLTRB(
    math.max(24, media.left + 16),
    media.top + FrostedHeader.toolbarHeight + 20,
    math.max(24, media.right + 16),
    media.bottom + 32,
  );
}

class FeatureEntry extends StatelessWidget {
  const FeatureEntry({
    super.key,
    required this.title,
    required this.icon,
    required this.onTap,
    this.subtitle,
    this.badge,
    this.iconHeroTag,
  });
  final String title;
  final String? subtitle;
  final IconData icon;
  final VoidCallback? onTap;
  final String? badge;
  final Object? iconHeroTag;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = ArchiveDesign.accentColor(scheme.brightness);
    return ContentPanel(
      onTap: onTap,
      child: Row(
        children: [
          SharedElementHero.iconBadge(
            context,
            icon: icon,
            tag: iconHeroTag,
            size: 36,
            iconSize: 19,
            radius: ArchiveDesign.chipRadius,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppText(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  AppText(
                    subtitle!,
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (badge != null) ...[
            const SizedBox(width: 8),
            DecoratedBox(
              decoration: BoxDecoration(
                color: ArchiveDesign.accentSoft(scheme.brightness),
                borderRadius: BorderRadius.circular(ArchiveDesign.chipRadius),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                child: AppText(
                  badge!,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: accent,
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(width: 8),
          Icon(
            CupertinoIcons.chevron_right,
            size: 14,
            color: scheme.onSurfaceVariant.withValues(alpha: .72),
          ),
        ],
      ),
    );
  }
}

class FeatureError extends StatelessWidget {
  const FeatureError(this.text, {super.key});
  final String? text;
  @override
  Widget build(BuildContext context) => text == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Semantics(
            liveRegion: true,
            child: AppText(
              text!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        );
}

class WenkuAccountPage extends StatefulWidget {
  const WenkuAccountPage({
    super.key,
    required this.account,
    required this.state,
    required this.repository,
    this.avatarHeroTag,
  });
  final WenkuAccount account;
  final LibraryState state;
  final NovelRepository repository;
  final Object? avatarHeroTag;
  @override
  State<WenkuAccountPage> createState() => _WenkuAccountPageState();
}

class _WenkuAccountPageState extends State<WenkuAccountPage> {
  final _username = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(widget.account.initialize());
    });
  }

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() work, String success) async {
    if (widget.account.busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      await work();
      if (mounted) showNovelFeedback(context, success);
    } catch (_) {
      /* The account's live region displays the concrete failure. */
    }
  }

  Future<void> _login() async {
    final account = widget.account;
    if (account.busy) return;
    final revision = account.sessionRevision;
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      await account.login(_username.text, _password.text);
      if (mounted) showNovelFeedback(context, '登录成功');
    } catch (_) {
      // The account's live region displays the concrete failure.
    } finally {
      if (mounted) {
        // Finish before clearing: the system must see the submitted password.
        // A successful API login still counts if only profile loading failed.
        TextInput.finishAutofillContext(
          shouldSave:
              account.authenticated && account.sessionRevision != revision,
        );
        _password.clear();
      }
    }
  }

  Future<void> _webViewLogin({bool verifyOnly = false}) async {
    final account = widget.account;
    if (account.busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      final ok = await account.loginWithWebsite(verifyOnly: verifyOnly);
      if (mounted && ok) {
        showNovelFeedback(context, verifyOnly ? '官网验证成功' : '官网登录成功');
      }
    } catch (_) {
      /* The account's live region displays the concrete failure. */
    }
  }

  Future<void> _switchLine(WenkuAccount account) async {
    final next = account.siteLine == 'cc' ? 'net' : 'cc';
    await account.setSiteLine(next);
    if (mounted) {
      showNovelFeedback(context, '已切换至 www.wenku8.$next');
    }
  }

  bool _needsWebVerify(WenkuAccount account) =>
      account.connectionChallengeRequired ||
      (account.connectionOk == false &&
          (account.connectionMessage?.contains('官网') ?? false)) ||
      (account.error?.contains('验证') ?? false) ||
      (account.error?.contains('官网') ?? false);

  Widget _connectionBar(WenkuAccount account) {
    final scheme = Theme.of(context).colorScheme;
    final showInlineChallenge =
        account.connectionChallengeRequired ||
        (account.connectionOk == false &&
            (account.connectionMessage?.contains('官网') ?? false));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              GlassTextButton(
                key: const ValueKey('account-test-connection'),
                onPressed: account.busy || account.testingConnection
                    ? null
                    : () => unawaited(account.testConnection()),
                child: AppText(
                  account.testingConnection ? '测试中…' : '测试连接',
                ),
              ),
              Semantics(
                label: '切换站点线路，当前 ${account.siteLine.toUpperCase()}',
                child: GlassTextButton(
                  key: const ValueKey('account-site-line'),
                  onPressed: account.busy
                      ? null
                      : () => unawaited(_switchLine(account)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppText(account.siteLine.toUpperCase()),
                      const SizedBox(width: 5),
                      const Icon(CupertinoIcons.arrow_2_circlepath, size: 13),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        if (account.connectionMessage != null) ...[
          const SizedBox(height: 8),
          Semantics(
            liveRegion: true,
            child: AppText(
              account.connectionMessage!,
              style: TextStyle(
                fontSize: 12,
                color: account.connectionOk == false
                    ? scheme.error
                    : scheme.onSurface.withValues(alpha: .72),
              ),
            ),
          ),
          if (showInlineChallenge) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: GlassTextButton(
                key: const ValueKey('account-web-login-inline'),
                onPressed: account.busy
                    ? null
                    : () => _webViewLogin(verifyOnly: account.authenticated),
                child: AppText(
                  account.authenticated ? '在官网页面验证' : '在官网页面登录',
                ),
              ),
            ),
          ],
        ],
      ],
    );
  }

  Widget _keepLoginRow(WenkuAccount account, {String? note}) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MergeSemantics(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: account.busy
                ? null
                : () => unawaited(account.setKeepLogin(!account.keepLogin)),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: [
                  const Expanded(child: AppText('保持登录')),
                  AppControls.toggle(
                    context,
                    key: const ValueKey('account-keep-login'),
                    value: account.keepLogin,
                    onChanged: account.busy
                        ? null
                        : (value) => unawaited(account.setKeepLogin(value)),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (note != null) ...[
          const SizedBox(height: 8),
          AppText(
            note,
            style: TextStyle(
              fontSize: 12,
              height: 1.45,
              color: scheme.onSurface.withValues(alpha: .66),
            ),
          ),
        ],
      ],
    );
  }

  Widget _sessionHealthBadge(BuildContext context, WenkuAccount account) {
    final theme = Theme.of(context);
    final needsVerify = _needsWebVerify(account);
    final isWeb = account.sessionKind == 'web';
    final Color fg = needsVerify
        ? theme.colorScheme.error
        : ArchiveDesign.accentColor(theme.brightness);
    final Color bg = needsVerify
        ? theme.colorScheme.error.withValues(
            alpha: theme.brightness == Brightness.dark ? .18 : .10,
          )
        : ArchiveDesign.accentSoft(theme.brightness);
    final IconData icon = needsVerify
        ? CupertinoIcons.exclamationmark_shield
        : isWeb
        ? CupertinoIcons.globe
        : CupertinoIcons.checkmark_shield;
    final String label = needsVerify
        ? '需安全验证'
        : isWeb
        ? '官网会话 · 正常'
        : '中继会话 · 正常';
    return DecoratedBox(
      key: const ValueKey('account-session-badge'),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: fg),
            const SizedBox(width: 5),
            AppText(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _logout() async {
    final confirmed = await confirmNovelAction(
      context,
      title: '退出账号？',
      message: '仅退出云端账号，本机书架、阅读进度、书签与离线章节均保留。',
      confirmLabel: '退出账号',
      reduceMotion: widget.state.reduceMotion,
    );
    if (confirmed) await _run(widget.account.logout, '已退出账号');
  }

  @override
  Widget build(BuildContext context) => AutofillGroup(
    // Leaving/cancelling the form must not offer to save unverified input.
    onDisposeAction: AutofillContextAction.cancel,
    child: AnimatedBuilder(
      animation: widget.account,
      builder: (context, _) {
        final account = widget.account;
        final profile = account.profile;
        return PopScope(
          canPop: !account.busy,
          child: ArchiveFeaturePage(
            title: '文库账号',
            code: 'ACCOUNT / PERSONAL ARCHIVE',
            canPop: !account.busy,
            child: LoadedContentSequence(
            generation: (account.authenticated, profile?.id),
            child: ListView(
              key: ValueKey(account.authenticated),
              padding: featurePadding(context),
              children: [
                LoadedContentItem(
                  index: 0,
                  child: Row(
                    children: [
                      SharedElementHero(
                        tag: widget.avatarHeroTag,
                        fitDuringFlight: true,
                        borderRadius: BorderRadius.circular(14),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: Theme.of(context)
                                  .colorScheme
                                  .outlineVariant
                                  .withValues(alpha: 0.72),
                            ),
                          ),
                          position: DecorationPosition.foreground,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: account.authenticated
                                ? SizedBox(
                                    width: 44,
                                    height: 44,
                                    child: account.avatar == null
                                        ? const Icon(
                                            CupertinoIcons.person_crop_circle,
                                            size: 32,
                                          )
                                        : Image.memory(
                                            account.avatar!,
                                            fit: BoxFit.cover,
                                            cacheWidth:
                                                (44 *
                                                        MediaQuery.devicePixelRatioOf(
                                                          context,
                                                        ))
                                                    .ceil(),
                                            errorBuilder: (_, _, _) =>
                                                const Icon(
                                                  CupertinoIcons
                                                      .person_crop_circle,
                                                  size: 32,
                                                ),
                                          ),
                                  )
                                : Image.asset(
                                    'assets/branding/app-icon.png',
                                    width: 44,
                                    height: 44,
                                    cacheWidth:
                                        (44 *
                                                MediaQuery.devicePixelRatioOf(
                                                  context,
                                                ))
                                            .ceil(),
                                    cacheHeight:
                                        (44 *
                                                MediaQuery.devicePixelRatioOf(
                                                  context,
                                                ))
                                            .ceil(),
                                  ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: AppText(
                          account.authenticated
                              ? profile?.displayName ?? '已登录'
                              : '连接你的文库',
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                AppText(
                  account.authenticated
                      ? '登录后自动同步收藏，本机阅读进度与原书保留。'
                      : '使用原版文库账号。未登录时仍可搜索、收藏到本机和离线阅读。',
                ),
                const SizedBox(height: 24),
                if (!account.authenticated)
                  ContentPanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _connectionBar(account),
                        const SizedBox(height: 16),
                        TextField(
                          key: const ValueKey('account-username'),
                          controller: _username,
                          enabled: !account.busy,
                          autocorrect: false,
                          enableSuggestions: false,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.username],
                          maxLength: 254,
                          decoration: InputDecoration(
                            labelText: appText(context, '用户名 / 邮箱'),
                            hintText: appText(context, '请输入用户名或邮箱'),
                            counterText: '',
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          key: const ValueKey('account-password'),
                          controller: _password,
                          enabled: !account.busy,
                          obscureText: _obscure,
                          autocorrect: false,
                          enableSuggestions: false,
                          keyboardType: TextInputType.visiblePassword,
                          textInputAction: TextInputAction.done,
                          autofillHints: const [AutofillHints.password],
                          smartDashesType: SmartDashesType.disabled,
                          smartQuotesType: SmartQuotesType.disabled,
                          maxLength: 30,
                          onSubmitted: (_) => _login(),
                          decoration: InputDecoration(
                            labelText: appText(context, '密码'),
                            hintText: appText(context, '请输入密码'),
                            counterText: '',
                            suffixIcon: IconButton(
                              tooltip: _obscure ? '显示密码' : '隐藏密码',
                              icon: Icon(
                                _obscure
                                    ? CupertinoIcons.eye
                                    : CupertinoIcons.eye_slash,
                              ),
                              onPressed: () =>
                                  setState(() => _obscure = !_obscure),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        FeatureError(account.error),
                        if (account.busy) ...[
                          const InlineSkeleton(label: '正在处理账号操作'),
                          const SizedBox(height: 8),
                          AppText(account.operation ?? ''),
                          const SizedBox(height: 12),
                        ],
                        GlassTextButton(
                          key: const ValueKey('account-login'),
                          tone: GlassButtonTone.primary,
                          onPressed: account.busy ? null : _login,
                          child: const AppText('登录'),
                        ),
                        const SizedBox(height: 12),
                        GlassTextButton(
                          key: const ValueKey('account-web-login'),
                          onPressed: account.busy ? null : _webViewLogin,
                          child: const AppText('在官网页面登录'),
                        ),
                        const SizedBox(height: 8),
                        AppText(
                          '若账号密码登录被安全验证拦截，请点此在内置网页中完成登录。',
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.45,
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurface.withValues(alpha: .66),
                          ),
                        ),
                        const SizedBox(height: 16),
                        _keepLoginRow(account),
                      ],
                    ),
                  )
                else ...[
                  LoadedContentItem(
                    index: 1,
                    child: ContentPanel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (profile == null && account.busy)
                            const SizedBox(
                              height: 72,
                              child: LoadingSkeleton(
                                layout: SkeletonLayout.actions,
                              ),
                            )
                          else ...[
                            Wrap(
                              spacing: 10,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                ArchiveCode(
                                  profile == null
                                      ? 'SESSION / READY'
                                      : 'UID / ${profile.id}',
                                ),
                                _sessionHealthBadge(context, account),
                              ],
                            ),
                            const SizedBox(height: 12),
                            if (profile != null) ...[
                              AppText(profile.username),
                              const SizedBox(height: 8),
                              AppText(
                                '${profile.rank}  ·  ${profile.score} 积分  ·  ${profile.experience} 经验',
                              ),
                            ],
                          ],
                          // Connection diagnostics answer "can this device
                          // reach the site?", not "who am I?". They used to
                          // open the panel, so a signed-in reader met a test
                          // button and a line switcher before their own name.
                          // Identity comes first now; diagnostics follow it
                          // under a quiet divider without a second heading, so
                          // the panel stays compact.
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              AppText(
                                '连接与诊断',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(width: 10),
                              const Expanded(child: Divider(height: 1)),
                            ],
                          ),
                          const SizedBox(height: 10),
                          _connectionBar(account),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 12,
                            runSpacing: 10,
                            children: [
                              if (account.sessionKind != 'web')
                                GlassTextButton(
                                  key: const ValueKey('account-sign'),
                                  onPressed: account.busy || account.signedToday
                                      ? null
                                      : () => _run(account.signIn, '今日签到已完成'),
                                  child: AppText(
                                    account.signedToday ? '今日已签到' : '每日签到',
                                  ),
                                ),
                              GlassTextButton(
                                onPressed: account.busy
                                    ? null
                                    : () =>
                                          _run(account.refreshProfile, '账号已更新'),
                                child: const AppText('刷新资料'),
                              ),
                              if (profile == null ||
                                  account.sessionKind == 'web' ||
                                  _needsWebVerify(account))
                                GlassTextButton(
                                  key: const ValueKey('account-web-login'),
                                  onPressed: account.busy
                                      ? null
                                      : () => _webViewLogin(verifyOnly: true),
                                  child: const AppText('在官网页面验证'),
                                ),
                            ],
                          ),
                          FeatureError(account.error),
                          if (account.busy) ...[
                            const SizedBox(height: 12),
                            const InlineSkeleton(label: '正在处理账号操作'),
                            const SizedBox(height: 8),
                            AppText(account.operation ?? ''),
                          ],
                          const SizedBox(height: 18),
                          _keepLoginRow(
                            account,
                            note: account.sessionKind == 'web'
                                ? '官网会话已保存在本机，过期或遇安全验证时可点击「在官网页面验证」；退出账号会清除会话。'
                                : account.keepLogin
                                ? '已开启保持登录，会话过期时将尝试自动重连；退出账号会清除凭据。'
                                : '未开启保持登录，会话过期后需重新登录；退出账号会清除凭据。',
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  LoadedContentItem(
                    index: 2,
                    child: FeatureEntry(
                      key: const ValueKey('account-cloud'),
                      title: '云书架',
                      subtitle: '收藏自动同步，查看云端书目',
                      icon: CupertinoIcons.cloud,
                      iconHeroTag: const SharedHeroTag('account', 'cloud'),
                      onTap: account.busy
                          ? null
                          : () => pushNovelPage<void>(
                              context,
                              CloudBookshelfPage(
                                account: account,
                                state: widget.state,
                                repository: widget.repository,
                                iconHeroTag: const SharedHeroTag(
                                  'account',
                                  'cloud',
                                ),
                              ),
                              reduceMotion: widget.state.reduceMotion,
                            ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  GlassTextButton(
                    key: const ValueKey('account-logout'),
                    tone: GlassButtonTone.destructive,
                    onPressed: account.busy ? null : _logout,
                    child: const AppText('退出账号'),
                  ),
                ],
              ],
            ),
          ),
          ),
        );
      },
    ),
  );
}

class CloudBookshelfPage extends StatefulWidget {
  const CloudBookshelfPage({
    super.key,
    required this.account,
    required this.state,
    required this.repository,
    this.iconHeroTag,
  });
  final WenkuAccount account;
  final LibraryState state;
  final NovelRepository repository;
  final Object? iconHeroTag;
  @override
  State<CloudBookshelfPage> createState() => _CloudBookshelfPageState();
}

class _CloudBookshelfPageState extends State<CloudBookshelfPage> {
  String? _localError;
  bool _merging = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_refresh());
    });
  }

  Future<void> _refresh() async {
    if (widget.account.busy) return;
    try {
      final sync = WenkuFeaturesScope.maybeOf(context)?.shelfSync;
      if (sync != null) {
        await sync.synchronize();
        return;
      }
      await widget.account.refreshCloud();
    } catch (_) {}
  }

  Future<void> _merge() async {
    if (_merging || widget.account.busy) return;
    final confirmed = await confirmNovelAction(
      context,
      title: '合并云书架到本机？',
      message: '添加云端收藏。本机已有书籍、进度、书签和缓存保持不变。',
      confirmLabel: '合并收藏',
      destructive: false,
      reduceMotion: widget.state.reduceMotion,
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _merging = true;
      _localError = null;
    });
    try {
      final count = await widget.account.mergeCloudToLocal(widget.state);
      if (mounted) showNovelFeedback(context, '已添加 $count 本云端收藏到本机');
    } catch (error) {
      if (mounted) {
        setState(() => _localError = WenkuAccount.describeError(error));
      }
    } finally {
      if (mounted) setState(() => _merging = false);
    }
  }

  Future<void> _upload() async {
    if (_merging || widget.account.busy) return;
    final confirmed = await confirmNovelAction(
      context,
      title: '合并本机收藏到云端？',
      message: '仅上传云端没有的本机收藏。不会删除云端书籍，也不上传正文或阅读记录。',
      confirmLabel: '合并到云端',
      destructive: false,
      reduceMotion: widget.state.reduceMotion,
    );
    if (!confirmed || !mounted) return;
    try {
      final result = await widget.account.uploadMissing(widget.state.shelf);
      if (mounted) {
        showNovelFeedback(
          context,
          result.remaining.isEmpty
              ? '云书架已合并 · 新增 ${result.uploaded.length} 本'
              : '已完成 ${result.uploaded.length} 本，剩余 ${result.remaining.length} 本可重试',
        );
      }
    } catch (_) {}
  }

  Future<void> _remove(CloudBook book) async {
    if (widget.account.busy || _merging) return;
    final confirmed = await confirmNovelAction(
      context,
      title: '移出云书架？',
      message:
          '「${book.title.isEmpty ? '书籍 ${book.id}' : book.title}」的本机收藏、进度及缓存仍保留。',
      confirmLabel: '移出云书架',
      reduceMotion: widget.state.reduceMotion,
    );
    if (!confirmed || !mounted) return;
    try {
      await widget.account.removeCloud(book.id);
      if (mounted) showNovelFeedback(context, '已移出云书架');
    } catch (error) {
      if (mounted) {
        setState(() => _localError = WenkuAccount.describeError(error));
      }
    }
  }

  Novel _novelFor(CloudBook book) =>
      widget.state.cachedNovel(book.id) ??
      Novel(
        id: book.id,
        title: book.title.isEmpty ? '书籍 ${book.id}' : book.title,
        author: '',
        genre: '轻小说',
        summary: '',
        colors: const [Color(0xFF202020), Color(0xFF333333)],
        lastUpdate: book.updated,
        coverUrl:
            'https://img.wenku8.com/image/${book.id ~/ 1000}/${book.id}/${book.id}s.jpg',
      );

  Future<void> _open(CloudBook book, {Object? coverHeroTag}) async {
    openDetail(
      context,
      _novelFor(book),
      widget.state,
      widget.repository,
      coverHeroTag: coverHeroTag,
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([
      widget.account,
      widget.state,
      ?WenkuFeaturesScope.maybeOf(context)?.shelfSync,
    ]),
    builder: (context, _) {
      final account = widget.account;
      final books = account.cloudBooks;
      final busy = account.busy || _merging;
      final sync = WenkuFeaturesScope.maybeOf(context)?.shelfSync;
      return ArchiveFeaturePage(
        title: '云书架',
        code: 'CLOUD / COLLECTION',
        heroIcon: CupertinoIcons.cloud,
        iconHeroTag: widget.iconHeroTag,
        actions: [
          GlassIconButton(
            icon: CupertinoIcons.refresh,
            label: '刷新云书架',
            onPressed: busy ? null : _refresh,
          ),
        ],
        child: LoadedContentSequence(
          generation: books,
          child: ListView.builder(
            padding: featurePadding(context),
            itemCount: 1 + (books?.length ?? 0),
            itemBuilder: (context, index) {
              if (index == 0) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    sectionHeader(
                      context,
                      '云端收藏',
                      books == null ? '' : '${books.length} 本',
                    ),
                    const SizedBox(height: 12),
                    AppText(
                      sync == null
                          ? '两端只合并收藏，阅读进度与本地文件保留。'
                          : sync.syncing
                          ? '正在自动同步收藏'
                          : sync.error != null
                          ? '自动同步待重试 · ${sync.error}'
                          : '收藏自动同步 · 联网或回到前台时自动更新',
                    ),
                    const SizedBox(height: 16),
                    if (sync == null)
                      Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        children: [
                          GlassTextButton(
                            key: const ValueKey('cloud-download'),
                            onPressed: busy || books == null ? null : _merge,
                            child: const AppText('合并到本机'),
                          ),
                          GlassTextButton(
                            key: const ValueKey('cloud-upload'),
                            onPressed: busy || books == null ? null : _upload,
                            child: const AppText('合并到云端'),
                          ),
                        ],
                      ),
                    FeatureError(_localError ?? account.error),
                    if (busy && books == null)
                      const BookCollectionSkeleton(rows: 4)
                    else if (busy)
                      const SizedBox(
                        height: 72,
                        child: LoadingSkeleton(layout: SkeletonLayout.actions),
                      ),
                    if (books?.isEmpty == true)
                      const ContentNotice(
                        icon: CupertinoIcons.cloud,
                        title: '云书架还没有收藏',
                        message: '打开书籍详情页点击云端收藏后，会同步到这里。',
                      ),
                    const SizedBox(height: 20),
                  ],
                );
              }
              final book = books![index - 1];
              final novel = _novelFor(book);
              final coverTag = CoverHeroTag(this, book.id);
              return LoadedContentItem(
                index: index,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: ContentPanel(
                    onTap: () => _open(book, coverHeroTag: coverTag),
                    child: Row(
                      children: [
                        NovelCover(
                          novel,
                          width: 44,
                          height: 62,
                          heroTag: coverTag,
                          printArtworkText: false,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AppText(
                                book.title.isEmpty
                                    ? '书籍 ${book.id}'
                                    : book.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (book.latestChapter.isNotEmpty) ...[
                                const SizedBox(height: 7),
                                AppText(
                                  book.latestChapter,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ],
                              const SizedBox(height: 6),
                              ArchiveCode(
                                '${book.updated}  /  ${widget.state.contains(book.id) ? 'LOCAL + CLOUD' : 'CLOUD'}',
                              ),
                            ],
                          ),
                        ),
                        GlassIconButton(
                          icon: CupertinoIcons.minus_circle,
                          tone: GlassButtonTone.destructive,
                          label:
                              '将《${book.title.isEmpty ? '书籍 ${book.id}' : book.title}》移出云书架',
                          onPressed: busy ? null : () => _remove(book),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      );
    },
  );
}

class PublicationLibraryPage extends StatefulWidget {
  const PublicationLibraryPage({
    super.key,
    required this.catalog,
    required this.repository,
    required this.state,
    this.account,
  });
  final PublicationCatalog catalog;
  final NovelRepository repository;
  final LibraryState state;
  final WenkuAccount? account;
  @override
  State<PublicationLibraryPage> createState() => _PublicationLibraryPageState();
}

class _PublicationLibraryPageState extends State<PublicationLibraryPage> {
  List<PublicationLibrary> _libraries = const [];
  PublicationLibrary? _selected;
  NovelFeedController? _feed;
  String? _error;
  late int _accountRevision;
  late int _publicationRevision;
  late bool _authenticated;
  bool _accountPageOpen = false;
  @override
  void initState() {
    super.initState();
    _accountRevision = widget.account?.sessionRevision ?? 0;
    _publicationRevision = widget.account?.publicationRevision ?? 0;
    _authenticated = widget.account?.authenticated ?? false;
    widget.account?.addListener(_accountChanged);
    unawaited(_load());
  }

  void _accountChanged() {
    final account = widget.account;
    if (account == null || !mounted || _accountPageOpen || account.busy) return;
    if (_accountRevision == account.sessionRevision &&
        _authenticated == account.authenticated &&
        _publicationRevision == account.publicationRevision) {
      return;
    }
    _accountRevision = account.sessionRevision;
    _publicationRevision = account.publicationRevision;
    _authenticated = account.authenticated;
    final library = _selected;
    if (library != null) _select(library, force: true);
  }

  @override
  void didUpdateWidget(PublicationLibraryPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.account != widget.account) {
      oldWidget.account?.removeListener(_accountChanged);
      widget.account?.addListener(_accountChanged);
      _accountChanged();
    }
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      // Restoring the shared account is part of entering this catalogue, not a
      // reason to issue a guest request and replace it again after restoration.
      await widget.account?.initialize();
      final libraries = await widget.catalog.publicationLibraries(
        refresh: true,
      );
      if (mounted) {
        _libraries = libraries;
        if (libraries.isNotEmpty) {
          _select(libraries.first);
        } else {
          setState(() => _error = '暂无可用的出版文库分类');
        }
      }
    } catch (error) {
      if (mounted) setState(() => _error = WenkuAccount.describeError(error));
    }
  }

  void _select(PublicationLibrary library, {bool force = false}) {
    if (!force && _selected?.id == library.id) return;
    _feed?.dispose();
    setState(() {
      _selected = library;
      _feed = NovelFeedController(
        PublicationNovelRepository(widget.repository, widget.catalog, library),
        initialItems: 60,
      );
    });
    if (force) {
      unawaited(_feed!.refresh());
    } else {
      _feed!.loadInitial();
    }
  }

  Future<void> _choose(BuildContext anchor) async {
    final selected = await showGlassMenu<PublicationLibrary>(
      context: anchor,
      reduceMotion: widget.state.reduceMotion,
      builder: (menuContext) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(menuContext).height * .62,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (index, library) in _libraries.indexed)
                GlassMenuItem(
                  order: index,
                  label: library.name,
                  selected: _selected?.id == library.id,
                  onPressed: () => Navigator.pop(menuContext, library),
                ),
            ],
          ),
        ),
      ),
    );
    if (mounted && selected != null) _select(selected);
  }

  Future<void> _loginForLibrary() async {
    final account = widget.account;
    if (account == null || _accountPageOpen) return;
    _accountPageOpen = true;
    try {
      await pushNovelPage<void>(
        context,
        WenkuAccountPage(
          account: account,
          state: widget.state,
          repository: widget.repository,
        ),
        reduceMotion: widget.state.reduceMotion,
      );
    } finally {
      if (mounted) {
        setState(() => _accountPageOpen = false);
        // One refresh, after login settles and this route becomes visible.
        // Returning early waits for the account's completion notification.
        _accountChanged();
      }
    }
  }

  Widget _catalogBody(BuildContext context) {
    final account = widget.account;
    if (account != null &&
        account.busy &&
        (_accountRevision != account.sessionRevision ||
            _authenticated != account.authenticated)) {
      return const LibrarySkeleton();
    }
    final failure = _feed?.error;
    if (failure is PublicationConnectionRequired && widget.account != null) {
      return ContentNotice(
        icon: CupertinoIcons.person_crop_circle,
        title: widget.account!.authenticated ? '出版分类暂时不可用' : '此分类需要文库账号',
        message: widget.account!.authenticated
            ? '已复用当前账号请求分类，但官网未接受这次会话。可稍后重试或前往账号页重新验证。'
            : '登录后可读取官网出版分类。搜索和排行榜仍可直接使用。',
        actionLabel: widget.account!.authenticated ? '重新加载' : '登录账号',
        onRetry: widget.account!.authenticated
            ? () => _select(_selected!, force: true)
            : _loginForLibrary,
        secondaryActionLabel: widget.account!.authenticated ? '前往账号验证' : null,
        onSecondaryAction:
            widget.account!.authenticated ? _loginForLibrary : null,
      );
    }
    if (failure is FormatException && _feed!.items.isEmpty) {
      return ContentNotice(
        icon: CupertinoIcons.wifi_exclamationmark,
        title: '出版分类暂时不可用',
        message: failure.message,
        onRetry: _feed!.retry,
      );
    }
    if (failure is WenkuApiError &&
        failure.code == 4 &&
        widget.account != null) {
      return ContentNotice(
        icon: widget.account!.authenticated
            ? CupertinoIcons.arrow_clockwise
            : CupertinoIcons.person_crop_circle,
        title: widget.account!.authenticated ? '分类暂未读取成功' : '此分类需要文库账号',
        message: widget.account!.authenticated
            ? '账号连接正常，分类服务暂未返回书目。可稍后重载或前往账号页重新验证。'
            : '登录后可读取出版分类。最近更新、排行榜和搜索仍可直接使用。',
        actionLabel: widget.account!.authenticated ? '重新加载' : '登录账号',
        onRetry: widget.account!.authenticated
            ? () => _select(_selected!, force: true)
            : _loginForLibrary,
        secondaryActionLabel: widget.account!.authenticated ? '前往账号验证' : null,
        onSecondaryAction:
            widget.account!.authenticated ? _loginForLibrary : null,
      );
    }
    return DiscoverPage(
      key: ValueKey(_selected!.id),
      books: const [],
      state: widget.state,
      repository: widget.repository,
      onSearch: () {},
      showHeader: false,
      feed: _feed,
      categoryTitle: _selected!.name,
      onChooseCategory: _choose,
    );
  }

  @override
  void dispose() {
    widget.account?.removeListener(_accountChanged);
    _feed?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ArchiveFeaturePage(
    title: '出版文库',
    code: 'CATALOG / PUBLICATION',
    heroIcon: CupertinoIcons.book,
    child: _selected == null
        ? (_error != null
              ? ContentNotice(
                  icon: CupertinoIcons.wifi_exclamationmark,
                  title: '文库分类加载失败',
                  message: _error!,
                  onRetry: _load,
                )
              : const LibrarySkeleton())
        : AnimatedBuilder(
            animation: _feed!,
            builder: (context, _) => _catalogBody(context),
          ),
  );
}
