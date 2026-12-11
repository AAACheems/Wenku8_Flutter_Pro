import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import '../app_interactions.dart';
import '../app_ui.dart';
import 'controller.dart';
import 'custom_tts.dart';
import 'models.dart';

class CustomSpeechPage extends StatefulWidget {
  const CustomSpeechPage({
    super.key,
    required this.settings,
    required this.controller,
    this.client,
  });
  final CustomSpeechSettings settings;
  final ListeningController controller;
  final CustomSpeechClient? client;
  @override
  State<CustomSpeechPage> createState() => _CustomSpeechPageState();
}

class _CustomSpeechPageState extends State<CustomSpeechPage> {
  final _endpoint = TextEditingController(),
      _voice = TextEditingController(),
      _locale = TextEditingController(),
      _label = TextEditingController(),
      _secret = TextEditingController();
  final _endpointFocus = FocusNode(),
      _voiceFocus = FocusNode(),
      _labelFocus = FocusNode(),
      _localeFocus = FocusNode(),
      _secretFocus = FocusNode();
  SpeechAuthentication _auth = SpeechAuthentication.none;
  SpeechCancellation? _previewCancel;
  bool _previewing = false;
  bool _revealSecret = false;
  bool _busy = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    final config = widget.settings.config;
    _endpoint.text = config?.endpoint.toString() ?? '';
    _voice.text = config?.voiceId ?? 'zh-CN-XiaoxiaoNeural';
    _locale.text = config?.locale ?? 'zh-CN';
    _label.text = config?.label ?? '自定义音色';
    _auth = config?.authentication ?? SpeechAuthentication.none;
    _secret.text = config?.secret ?? '';
    _error = widget.settings.error;
  }

  CustomSpeechConfig _draft() {
    final config = makeCustomSpeechConfig(
      endpoint: _endpoint.text,
      voice: _voice.text,
      locale: _locale.text,
      label: _label.text,
      authentication: _auth,
      secret: _auth == SpeechAuthentication.none ? '' : _secret.text,
    );
    config.validate();
    return config;
  }

  Future<void> _run(Future<void> Function() work) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await work();
    } on SpeechCancelled {
      // Stopping a preview or leaving this page is not an interface failure.
    } catch (failure) {
      if (mounted) {
        setState(
          () => _error = failure is FormatException
              ? failure.message
              : failure is SpeechFailure
              ? failure.message
              : '接口操作未完成，请检查配置后重试',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() => _run(() async {
    final config = _draft();
    await widget.settings.save(config);
    await widget.controller.setVoice(config.voice);
    if (mounted) Navigator.pop(context);
  });
  Future<void> _preview() => _run(() async {
    final draft = _draft();
    final cancel = _previewCancel = SpeechCancellation();
    if (mounted) setState(() => _previewing = true);
    Directory? folder;
    AudioPlayer? player;
    try {
      await cancel.wait(widget.controller.pause());
      final bytes = await cancel.wait(
        (widget.client ?? CustomSpeechClient()).synthesize(
          '你好，欢迎来到轻小说文库。让故事陪伴每一次阅读。',
          draft,
          cancel,
        ),
      );
      cancel.check();
      folder = await Directory(
        (await getTemporaryDirectory()).path,
      ).createTemp('wenku-speech-preview-');
      final file = File('${folder.path}/sample.mp3');
      await file.writeAsBytes(bytes, flush: true);
      cancel.check();
      player = AudioPlayer();
      await cancel.wait(player.setFilePath(file.path));
      cancel.check();
      await cancel.wait(player.play());
    } finally {
      try {
        await player?.dispose();
      } finally {
        if (folder != null) {
          await folder
              .delete(recursive: true)
              .catchError((Object _) => folder!);
        }
        _previewCancel = null;
        if (mounted) {
          setState(() => _previewing = false);
        } else {
          _previewing = false;
        }
      }
    }
  });
  Future<void> _reset() async {
    final confirmed = await confirmNovelAction(
      context,
      title: '移除自定义语音接口',
      message: '将清除已保存的自定义接口地址与密钥，并切回默认自然在线语音。',
      confirmLabel: '移除自定义接口',
    );
    if (!confirmed || !mounted) return;
    await _run(() async {
      await widget.controller.setVoice(defaultEdgeVoice);
      await widget.settings.save(null);
      if (mounted) {
        showNovelFeedback(context, '已移除自定义接口，使用自然在线');
        Navigator.pop(context);
      }
    });
  }

  @override
  void dispose() {
    _previewCancel?.cancel();
    for (final c in [_endpoint, _voice, _locale, _label, _secret]) {
      c.dispose();
    }
    for (final f in [
      _endpointFocus,
      _voiceFocus,
      _labelFocus,
      _localeFocus,
      _secretFocus,
    ]) {
      f.dispose();
    }
    super.dispose();
  }

  Widget _field(
    String title,
    TextEditingController controller, {
    required FocusNode focusNode,
    FocusNode? nextFocus,
    String? hint,
    bool secret = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(ArchiveDesign.panelRadius);
    final outline = BorderSide(
      color: scheme.outlineVariant.withValues(alpha: .72),
    );
    final focusedOutline = BorderSide(
      color: ArchiveDesign.accentColor(scheme.brightness),
      width: 1.3,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppText(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          TextField(
            controller: controller,
            focusNode: focusNode,
            enabled: !_busy,
            obscureText: secret && !_revealSecret,
            autocorrect: false,
            enableSuggestions: !secret,
            keyboardType: title.contains('地址')
                ? TextInputType.url
                : TextInputType.text,
            textInputAction: nextFocus != null
                ? TextInputAction.next
                : TextInputAction.done,
            onSubmitted: (_) {
              if (nextFocus != null) {
                nextFocus.requestFocus();
              } else {
                FocusScope.of(context).unfocus();
              }
            },
            style: TextStyle(fontSize: 14, color: scheme.onSurface),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(
                color: scheme.onSurfaceVariant.withValues(alpha: .76),
              ),
              filled: true,
              fillColor: scheme.onSurface.withValues(alpha: .045),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 14,
              ),
              border: OutlineInputBorder(
                borderRadius: radius,
                borderSide: outline,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: radius,
                borderSide: outline,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: radius,
                borderSide: focusedOutline,
              ),
              disabledBorder: OutlineInputBorder(
                borderRadius: radius,
                borderSide: outline.copyWith(
                  color: scheme.outlineVariant.withValues(alpha: .35),
                ),
              ),
              suffixIcon: secret
                  ? IconButton(
                      onPressed: _busy
                          ? null
                          : () => setState(
                              () => _revealSecret = !_revealSecret,
                            ),
                      tooltip: _revealSecret ? '隐藏密钥' : '显示密钥',
                      icon: Icon(
                        _revealSecret
                            ? CupertinoIcons.eye_slash
                            : CupertinoIcons.eye,
                        size: 18,
                      ),
                    )
                  : null,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.paddingOf(context);
    final saving = _busy && !_previewing;
    return PopScope(
      canPop: !saving,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _previewCancel?.cancel();
      },
      child: Scaffold(
        body: Atmosphere(
          child: GlassHeaderLayout(
            header: ArchiveHeaderBar(
              leading: GlassIconButton(
                icon: CupertinoIcons.back,
                label: '返回',
                onPressed: saving ? null : () => Navigator.maybePop(context),
              ),
              title: const ArchiveRouteTitle(
                title: '自定义语音接口',
                code: 'READER / SPEECH ENDPOINT',
              ),
            ),
            body: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: EdgeInsets.fromLTRB(
                    math.max(24, media.left + 16),
                    media.top + FrostedHeader.toolbarHeight + 20,
                    math.max(24, media.right + 16),
                    media.bottom + 24,
                  ),
                  children: [
                    const ArchiveSection(
                      title: '用自己的声音服务',
                      code: 'MICROSOFT SSML / HTTPS',
                    ),
                    const SizedBox(height: 14),
                    const AppText(
                      '支持 Microsoft Azure 及兼容的 SSML 合成接口。填写完整的 POST 地址，输出格式为 MP3。',
                      style: TextStyle(height: 1.65),
                    ),
                    const SizedBox(height: 22),
                    _field(
                      '合成地址',
                      _endpoint,
                      focusNode: _endpointFocus,
                      nextFocus: _voiceFocus,
                      hint: 'https://服务地址/cognitiveservices/v1',
                    ),
                    _field(
                      '音色 ID',
                      _voice,
                      focusNode: _voiceFocus,
                      nextFocus: _labelFocus,
                      hint: '例如 zh-CN-XiaoxiaoNeural',
                    ),
                    _field(
                      '显示名称',
                      _label,
                      focusNode: _labelFocus,
                      nextFocus: _localeFocus,
                      hint: '自定义音色',
                    ),
                    _field(
                      '语言',
                      _locale,
                      focusNode: _localeFocus,
                      nextFocus: _auth == SpeechAuthentication.none
                          ? null
                          : _secretFocus,
                      hint: '例如 zh-CN',
                    ),
                    const AppText(
                      '认证方式',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    AppControls.segments<SpeechAuthentication>(
                      context,
                      groupValue: _auth,
                      children: const {
                        SpeechAuthentication.none: AppText('无认证'),
                        SpeechAuthentication.subscriptionKey: AppText(
                          'Azure Key',
                        ),
                        SpeechAuthentication.bearer: AppText('Bearer'),
                      },
                      onValueChanged: (value) {
                        if (!_busy && value != null) {
                          setState(() => _auth = value);
                        }
                      },
                    ),
                    const SizedBox(height: 18),
                    AnimatedOptionSection(
                      expanded: _auth != SpeechAuthentication.none,
                      child: _field(
                        _auth == SpeechAuthentication.subscriptionKey
                            ? '订阅密钥'
                            : '访问令牌',
                        _secret,
                        focusNode: _secretFocus,
                        hint: '仅加密保存在本机',
                        secret: true,
                      ),
                    ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Semantics(
                          liveRegion: true,
                          child: AppText(
                            _error!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                      ),
                    GlassPillButton(
                      icon: CupertinoIcons.checkmark,
                      tone: GlassButtonTone.primary,
                      label: saving ? '正在保存' : '保存并使用',
                      onPressed: _busy ? null : _save,
                    ),
                    GlassTextButton(
                      onPressed: _busy ? null : _preview,
                      child: AppText(_previewing ? '正在试听' : '试听接口'),
                    ),
                    if (_previewing)
                      GlassTextButton(
                        onPressed: () => _previewCancel?.cancel(),
                        child: const AppText('停止试听'),
                      ),
                    AppText(
                      '试听会发送一条测试句；接口可能按提供方规则计费。密钥仅加密保存在本机，不进入书库备份与云同步。',
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.6,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (widget.settings.config != null) ...[
                      const SizedBox(height: 8),
                      GlassTextButton(
                        tone: GlassButtonTone.destructive,
                        onPressed: _busy ? null : _reset,
                        child: const AppText('移除自定义接口'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
