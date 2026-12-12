import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../app_interactions.dart';
import '../app_ui.dart';
import '../catalog.dart';
import '../performance_preferences.dart';
import '../reader_tools.dart' show ReaderValueSlider;
import '../reader_speech_highlight.dart';
import '../ui_notifiers.dart';
import 'controller.dart';
import 'models.dart';
import 'custom_tts_page.dart';

class ListeningScope extends InheritedWidget {
  const ListeningScope({
    super.key,
    required this.controller,
    required super.child,
  });
  final ListeningController? controller;
  static ListeningController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ListeningScope>()?.controller;
  @override
  bool updateShouldNotify(ListeningScope oldWidget) =>
      controller != oldWidget.controller;
}

Future<void> showListeningPanel(
  BuildContext context, {
  required ListeningController controller,
  required Novel novel,
  required int chapter,
  int paragraph = 0,
  bool reduceMotion = false,
  Widget Function(Widget)? surfaceWrapper,
}) => showJellySheet<void>(
  context: context,
  reduceMotion: reduceMotion,
  heightFactor: .86,
  surfaceWrapper: surfaceWrapper,
  builder: (_) => ListeningPanel(
    controller: controller,
    novel: novel,
    chapter: chapter,
    paragraph: paragraph,
    reduceMotion: reduceMotion,
  ),
);

class ListeningPanel extends StatefulWidget {
  const ListeningPanel({
    super.key,
    required this.controller,
    required this.novel,
    required this.chapter,
    this.paragraph = 0,
    this.embedded = false,
    this.reduceMotion = false,
  });
  final ListeningController controller;
  final Novel novel;
  final int chapter, paragraph;
  final bool embedded;
  final bool reduceMotion;
  @override
  State<ListeningPanel> createState() => _ListeningPanelState();
}

class _ListeningPanelState extends State<ListeningPanel> {
  int? _sleepMinutes;

  Future<void> _configureCustom() async {
    final settings = widget.controller.customSpeech;
    if (settings == null) return;
    await pushNovelPage<void>(
      context,
      CustomSpeechPage(settings: settings, controller: widget.controller),
      reduceMotion: MediaQuery.disableAnimationsOf(context),
    );
  }

  Future<void> _act(Future<void> Function() action) async {
    try {
      await action();
    } catch (error) {
      if (mounted) {
        showNovelFeedback(
          context,
          error is SpeechFailure ? error.message : '设置暂未保存，请重试',
        );
      }
    }
  }

  Future<void> _voice(SpeechVoice voice) async {
    await _act(() => widget.controller.setVoice(voice));
  }

  Future<void> _playUsingSource(Future<void> Function() action) => _act(action);

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    key: const ValueKey('listening-panel-scroll'),
    primary: false,
    padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
    child: ValueListenableBuilder<ListeningSnapshot>(
      valueListenable: widget.controller.snapshot,
      child: _preferences(),
      builder: (context, state, preferences) {
        final own = state.novel?.id == widget.novel.id;
        final cursor = widget.controller.savedCursor(widget.novel.id);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!widget.embedded) ...[
              Row(
                children: [
                  const Expanded(
                    child: ArchiveSection(
                      title: '听书',
                      code: 'READER / AUDIO ARCHIVE',
                    ),
                  ),
                  GlassIconButton(
                    icon: CupertinoIcons.xmark,
                    label: '关闭听书面板',
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 14),
            ],
            _ListeningHeaderCard(
              novel: own && state.active ? state.novel! : widget.novel,
              sourceText:
                  '当前音源 · ${switch (state.voice.source) {
                    ListeningSource.system => '系统离线',
                    ListeningSource.custom => '自定义接口',
                    _ => '自然在线',
                  }} · ${state.voice.label}',
              chapterText: own && state.current != null
                  ? '第 ${state.chapter + 1} 章 · ${state.chapterTitle}'
                  : '从第 ${widget.chapter + 1} 章当前段落开始',
              playing: own && state.requestingPlayback,
              progress: widget.controller.progress,
            ),
            if (own && state.active)
              _ListeningTransportStatus(phase: state.phase),
            if (own && state.error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Semantics(
                  liveRegion: true,
                  child: AppText(
                    state.error!,
                    style: TextStyle(
                      fontSize: 13,
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              ),
            if (own && state.skippedSegments > 0)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: AppText(
                  '已跳过 ${state.skippedSegments} 个未生成语音的语段',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            if (own && state.current != null)
              GlassTextButton(
                key: const ValueKey('listening-skip-segment'),
                onPressed: () => _act(widget.controller.skipSegment),
                child: const AppText('跳过当前语段'),
              ),
            if (own && state.current != null) ...[
              const SizedBox(height: 12),
              SizedBox(
                height: MediaQuery.textScalerOf(context).scale(13) * 1.6 * 2,
                child: AppText(
                  state.current!.text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.6,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              AppText(
                '语段 ${state.segment + 1} / ${state.segments.length}',
                style: ArchiveDesign.codeStyle(context),
              ),
            ],
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                GlassIconButton(
                  icon: CupertinoIcons.backward_end,
                  label: '听上一段',
                  onPressed:
                      own &&
                          state.current != null &&
                          state.phase != ListeningPhase.preparing
                      ? () => _act(() => widget.controller.moveParagraph(-1))
                      : null,
                ),
                GlassIconButton(
                  key: const ValueKey('listening-play-pause'),
                  tone: GlassButtonTone.primary,
                  icon: own && (state.requestingPlayback)
                      ? CupertinoIcons.pause_fill
                      : CupertinoIcons.play_fill,
                  label: own && (state.requestingPlayback) ? '暂停听书' : '开始听书',
                  onPressed: () => own && state.requestingPlayback
                      ? _act(widget.controller.pause)
                      : _playUsingSource(
                          () => own && state.active
                              ? widget.controller.resume()
                              : widget.controller.start(
                                  widget.novel,
                                  chapter: widget.chapter,
                                  paragraph: widget.paragraph,
                                  resume: cursor != null,
                                ),
                        ),
                ),
                GlassIconButton(
                  icon: CupertinoIcons.forward_end,
                  label: '听下一段',
                  onPressed:
                      own &&
                          state.current != null &&
                          state.phase != ListeningPhase.preparing
                      ? () => _act(() => widget.controller.moveParagraph(1))
                      : null,
                ),
                GlassIconButton(
                  key: const ValueKey('listening-stop'),
                  icon: CupertinoIcons.stop_fill,
                  label: '停止听书',
                  onPressed: state.active
                      ? () => _act(widget.controller.stop)
                      : null,
                ),
              ],
            ),
            if (own && state.current != null)
              ValueListenableBuilder<ListeningChapterProgress>(
                valueListenable: widget.controller.chapterProgress,
                builder: (context, progress, _) =>
                    TweenAnimationBuilder<double>(
                      tween: Tween(end: progress.fraction),
                      duration: widget.reduceMotion ||
                              MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 240),
                      curve: Curves.easeOutCubic,
                      builder: (context, fraction, _) => ReaderValueSlider(
                        key: ValueKey((state.novel?.id, state.chapter)),
                        sliderKey: const ValueKey('listening-position'),
                        label: '本章进度',
                        value: fraction,
                        min: 0,
                        max: 1,
                        format: (value) =>
                            '${(value * 100).toStringAsFixed(1)}%',
                        onCommitted: (value) => _act(
                          () => widget.controller.seekChapterFraction(value),
                        ),
                      ),
                    ),
              ),
            if (own && state.current != null)
              SelectedValueBuilder<
                ListeningProgress,
                ({int position, int duration})
              >(
                listenable: widget.controller.progress,
                select: (progress) => (
                  position: progress.position.inSeconds,
                  duration: progress.duration.inSeconds,
                ),
                builder: (context, progress, _) => AppText(
                  state.phase == ListeningPhase.preparing
                      ? '当前语段 · 准备中'
                      : '当前语段 · ${_time(progress.position)} / ${_time(progress.duration)}',
                  style: TextStyle(
                    fontSize: 12,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              children: [
                GlassTextButton(
                  key: const ValueKey('listening-from-here'),
                  onPressed: () => _playUsingSource(
                    () => widget.controller.start(
                      widget.novel,
                      chapter: widget.chapter,
                      paragraph: widget.paragraph,
                    ),
                  ),
                  child: const AppText('从阅读位置听起'),
                ),
                if (cursor != null)
                  GlassTextButton(
                    key: const ValueKey('listening-resume'),
                    onPressed: () => _playUsingSource(
                      () => widget.controller.start(
                        widget.novel,
                        chapter: cursor.chapter,
                        resume: true,
                      ),
                    ),
                    child: AppText('续听 · 第 ${cursor.chapter + 1} 章'),
                  ),
              ],
            ),
            if (state.novel != null && !own && state.active)
              AppText(
                '另一部作品正在听书，开始后将切换到本书',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            const Divider(height: 28),
            preferences!,
          ],
        );
      },
    ),
  );

  // The settings stay mounted while the transport changes clips. A paragraph
  // handoff must not rebuild sliders, switches or the entire voice catalogue.
  Widget _preferences() =>
      SelectedValueBuilder<
        ListeningSnapshot,
        ({
          SpeechVoice voice,
          double speed,
          bool follow,
          DateTime? sleepUntil,
          bool sleepAfterChapter,
        })
      >(
        listenable: widget.controller.snapshot,
        select: (state) => (
          voice: state.voice,
          speed: state.speed,
          follow: state.follow,
          sleepUntil: state.sleepUntil,
          sleepAfterChapter: state.sleepAfterChapter,
        ),
        builder: (context, state, _) {
          final source = state.voice.source;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              ReaderValueSlider(
                sliderKey: const ValueKey('listening-speed'),
                label: '语速',
                value: state.speed,
                min: listeningMinimumSpeed,
                max: listeningMaximumSpeed,
                divisions: 50,
                format: (value) => '${value.toStringAsFixed(2)}×',
                onCommitted: (value) =>
                    _act(() => widget.controller.setSpeed(value)),
              ),
              Row(
                children: [
                  const Expanded(child: AppText('跟随朗读段落')),
                  AppControls.toggle(
                    context,
                    key: const ValueKey('listening-follow'),
                    value: state.follow,
                    onChanged: (value) =>
                        _act(() => widget.controller.setFollow(value)),
                  ),
                ],
              ),
              AppText(
                '手动滑动会暂停自动跟随；双击其他段落仍会平滑定位，持续跟读可在这里重新开启',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.5,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 18),
              const AppText(
                '睡眠定时',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final minutes in [15, 30, 60])
                    GlassTextButton(
                      selected:
                          !state.sleepAfterChapter &&
                          state.sleepUntil != null &&
                          (_sleepMinutes == minutes ||
                              (_sleepMinutes == null &&
                                  (state.sleepUntil!
                                              .difference(DateTime.now())
                                              .inMinutes -
                                          minutes)
                                      .abs() <=
                                      1)),
                      onPressed: () {
                        setState(() => _sleepMinutes = minutes);
                        widget.controller.setSleep(
                          duration: Duration(minutes: minutes),
                        );
                      },
                      child: AppText('$minutes 分钟'),
                    ),
                  GlassTextButton(
                    selected: state.sleepAfterChapter,
                    onPressed: () {
                      setState(() => _sleepMinutes = null);
                      widget.controller.setSleep(afterChapter: true);
                    },
                    child: const AppText('本章结束'),
                  ),
                  GlassTextButton(
                    selected:
                        !state.sleepAfterChapter && state.sleepUntil == null,
                    onPressed: () {
                      setState(() => _sleepMinutes = null);
                      widget.controller.setSleep();
                    },
                    child: const AppText('关闭定时'),
                  ),
                ],
              ),
              AppText(
                state.sleepAfterChapter
                    ? '将在本章结束后暂停'
                    : state.sleepUntil != null
                    ? '${state.sleepUntil!.hour.toString().padLeft(2, '0')}:${state.sleepUntil!.minute.toString().padLeft(2, '0')} 暂停'
                    : '当前未设置定时',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const Divider(height: 28),
              const AppText(
                '音源与音色',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              AppControls.segments<ListeningSource>(
                context,
                groupValue: source,
                disabledChildren: const {ListeningSource.system},
                children: {
                  ListeningSource.edge: const AppText(
                    '自然在线',
                    textAlign: TextAlign.center,
                  ),
                  if (widget.controller.customSpeech != null)
                    ListeningSource.custom: const AppText(
                      '自定义',
                      textAlign: TextAlign.center,
                    ),
                  ListeningSource.system: const AppText(
                    '系统离线 · 待开发',
                    textAlign: TextAlign.center,
                  ),
                },
                onValueChanged: (source) async {
                  if (source == ListeningSource.edge) {
                    await _voice(defaultEdgeVoice);
                  }
                  if (source == ListeningSource.custom) {
                    final config = widget.controller.customSpeech?.config;
                    if (config == null) {
                      await _configureCustom();
                    } else {
                      await _voice(config.voice);
                    }
                  }
                },
              ),
              const SizedBox(height: 12),
              AppText(
                source == ListeningSource.custom
                    ? '使用你配置的 Microsoft SSML 兼容接口。'
                    : 'Edge 神经网络音色 · 免费，无需登录。未缓存语段需联网生成；已生成语音可直接复用。',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.6,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              if (widget.controller.customSpeech != null)
                GlassTextButton(
                  key: const ValueKey('listening-custom-endpoint'),
                  onPressed: _configureCustom,
                  child: const AppText('配置自定义语音接口'),
                ),
              AnimatedOptionSection(
                expanded: source == ListeningSource.edge,
                child: ValueListenableBuilder<ListeningVoiceCatalog>(
                  valueListenable: widget.controller.voices,
                  builder: (context, catalog, _) {
                    final available = catalog.online;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (catalog.loading)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: InlineSkeleton(
                              width: double.infinity,
                              height: 36,
                            ),
                          ),
                        if (catalog.message != null &&
                            catalog.messageSource == source)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: AppText(
                              catalog.message!,
                              style: const TextStyle(fontSize: 12, height: 1.6),
                            ),
                          ),
                        for (final voice in available)
                          Builder(
                            builder: (context) {
                              final chosen =
                                  state.voice.id == voice.id &&
                                  state.voice.engine == voice.engine;
                              return GlassTextButton(
                                key: ValueKey(
                                  'listening-voice-${voice.engine}-${voice.id}',
                                ),
                                selected: chosen,
                                onPressed: () => _voice(voice),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: AppText(
                                        voice.label,
                                        style: const TextStyle(fontSize: 13),
                                      ),
                                    ),
                                    SizedBox(
                                      width: 20,
                                      child: chosen
                                          ? ExcludeSemantics(
                                              child: Icon(
                                                CupertinoIcons.checkmark,
                                                size: 16,
                                                color:
                                                    ArchiveDesign.accentColor(
                                                      Theme.of(
                                                        context,
                                                      ).brightness,
                                                    ),
                                              ),
                                            )
                                          : null,
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        GlassTextButton(
                          onPressed: catalog.loading
                              ? null
                              : () => _act(
                                  () => widget.controller.refreshVoices(),
                                ),
                          child: const AppText('获取更多在线音色'),
                        ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              AppText(
                '双击正在朗读的段落可暂停／继续，双击其他文字段落从那里听起。自动跳过插图和纯符号；个别语段合成失败后继续，连续失败时暂停提示。支持锁屏、耳机按键与后台听书。',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.6,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          );
        },
      );
  static String _time(int seconds) =>
      '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
}

/// Short decoder handoffs keep the same line and height. Only a sustained wait
/// changes the status, so changing paragraphs never inserts/removes a skeleton.
class _ListeningTransportStatus extends StatefulWidget {
  const _ListeningTransportStatus({required this.phase});
  final ListeningPhase phase;
  @override
  State<_ListeningTransportStatus> createState() =>
      _ListeningTransportStatusState();
}

class _ListeningTransportStatusState extends State<_ListeningTransportStatus> {
  Timer? _timer;
  bool _waiting = false;
  @override
  void initState() {
    super.initState();
    _update();
  }

  @override
  void didUpdateWidget(_ListeningTransportStatus oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.phase != widget.phase) _update();
  }

  void _update() {
    _timer?.cancel();
    _waiting = false;
    if (widget.phase == ListeningPhase.preparing) {
      _timer = Timer(const Duration(milliseconds: 500), () {
        if (mounted) setState(() => _waiting = true);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: AppText(
      _waiting
          ? '正在缓冲语音…'
          : widget.phase == ListeningPhase.paused
          ? '已暂停'
          : widget.phase == ListeningPhase.failed
          ? '播放暂未完成'
          : '正在朗读',
      style: TextStyle(
        fontSize: 12,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );
}

/// The current paragraph keeps its solid registration plane while paused too.
class ListeningParagraphHighlight extends StatelessWidget {
  const ListeningParagraphHighlight({
    super.key,
    required this.controller,
    required this.novelId,
    required this.chapter,
    required this.paragraph,
    required this.child,
    this.interactive = true,
    this.onDoubleTap,
  });
  final ListeningController controller;
  final int novelId, chapter, paragraph;
  final Widget child;
  final bool interactive;
  final Future<void> Function()? onDoubleTap;
  @override
  Widget build(BuildContext context) =>
      SelectedValueBuilder<
        ListeningSnapshot,
        ({bool own, bool current, bool playing})
      >(
        listenable: controller.snapshot,
        select: (state) {
          final own = state.active && state.novel?.id == novelId;
          final current =
              own &&
              state.chapter == chapter &&
              state.current?.paragraph == paragraph;
          return (
            own: own,
            current: current,
            playing: current && state.requestingPlayback,
          );
        },
        child: child,
        builder: (context, state, child) {
          final style = ReaderSpeechHighlightStyle.of(context);
          final reduceMotion = MediaQuery.disableAnimationsOf(context);
          final plane = TweenAnimationBuilder<double>(
            tween: Tween(end: state.current ? 1.0 : 0.0),
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: child,
            builder: (context, weight, child) => CustomPaint(
              key: ValueKey('listening-highlight-$paragraph'),
              painter: _ListeningPlane(
                active: state.current,
                weight: weight,
                style: style,
              ),
              child: child,
            ),
          );
          if (!state.own || !interactive) return plane;
          void activate() {
            unawaited(
              (onDoubleTap?.call() ??
                      controller.paragraphDoubleTap(
                        novelId: novelId,
                        chapter: chapter,
                        paragraph: paragraph,
                      ))
                  .catchError((Object error) {
                    if (context.mounted) {
                      showNovelFeedback(
                        context,
                        error is SpeechFailure ? error.message : '听书操作暂未完成，请重试',
                      );
                    }
                  }),
            );
          }

          return Semantics(
            onTap: activate,
            hint: state.current
                ? (state.playing ? '双击暂停朗读' : '双击继续朗读')
                : '双击从这一段开始朗读',
            child: GestureDetector(
              key: ValueKey('listening-paragraph-gesture-$paragraph'),
              behavior: HitTestBehavior.translucent,
              excludeFromSemantics: true,
              onDoubleTap: activate,
              child: plane,
            ),
          );
        },
      );
}

class _ListeningPlane extends CustomPainter {
  const _ListeningPlane({
    required this.active,
    required this.style,
    this.weight = 1.0,
  });
  final bool active;
  final double weight;
  final ReaderSpeechHighlightStyle style;
  @override
  void paint(Canvas canvas, Size size) {
    if (weight <= .001) return;
    final rect = Rect.fromLTWH(-8, -3, size.width + 16, size.height + 6);
    style.paint(canvas, rect, opacity: weight);
  }

  @override
  bool shouldRepaint(_ListeningPlane oldDelegate) =>
      active != oldDelegate.active ||
      weight != oldDelegate.weight ||
      style != oldDelegate.style;
}

/// Four-bar editorial audio equalizer. Reacts smoothly to playback progress ticks
/// plus a finite rhythmic entrance burst on play, leaving zero idle tickers.
class ListeningWaveform extends StatefulWidget {
  const ListeningWaveform({
    super.key,
    required this.playing,
    this.progress,
    this.color,
    this.height = 16,
  });
  final bool playing;
  final ValueListenable<ListeningProgress>? progress;
  final Color? color;
  final double height;

  @override
  State<ListeningWaveform> createState() => _ListeningWaveformState();
}

class _ListeningWaveformState extends State<ListeningWaveform>
    with SingleTickerProviderStateMixin {
  late final AnimationController _burst;
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    _burst = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
      value: 1,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion =
        MediaQuery.disableAnimationsOf(context) ||
        !PerformanceScope.of(context).motion;
    if (_reduceMotion) {
      _burst.stop();
      _burst.value = 1;
    }
  }

  @override
  void didUpdateWidget(ListeningWaveform oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.playing && !oldWidget.playing && !_reduceMotion) {
      _burst.forward(from: 0);
    } else if (!widget.playing && oldWidget.playing) {
      _burst.stop();
      _burst.value = 1;
    }
  }

  @override
  void dispose() {
    _burst.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color =
        widget.color ?? ArchiveDesign.accentColor(Theme.of(context).brightness);
    final listenable = widget.progress != null
        ? Listenable.merge([_burst, widget.progress!])
        : _burst;
    return SizedBox(
      width: 18,
      height: widget.height,
      child: AnimatedBuilder(
        animation: listenable,
        builder: (context, _) {
          final ms = widget.progress?.value.position.inMilliseconds ?? 0;
          final phase = _reduceMotion
              ? 0.0
              : (ms / 260.0) + _burst.value * math.pi * 2;
          return CustomPaint(
            painter: _WaveformPainter(
              playing: widget.playing,
              phase: phase,
              color: color,
              staticPose: _reduceMotion,
            ),
          );
        },
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  const _WaveformPainter({
    required this.playing,
    required this.phase,
    required this.color,
    required this.staticPose,
  });
  final bool playing;
  final double phase;
  final Color color;
  final bool staticPose;

  static const _rest = [.30, .54, .38, .26];
  static const _freqs = [1.0, 1.42, 1.18, 1.65];
  static const _offsets = [0.0, 1.2, 2.5, 3.8];

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    const count = 4;
    final step = size.width / count;
    for (var i = 0; i < count; i++) {
      final level = !playing
          ? _rest[i]
          : staticPose
          ? (.38 + (i.isOdd ? .36 : .18))
          : (.26 +
                .68 *
                    (.5 + .5 * math.sin(phase * _freqs[i] + _offsets[i])));
      final barH = (size.height * level).clamp(3.0, size.height);
      final x = step * (i + .5);
      final cy = size.height / 2;
      canvas.drawLine(
        Offset(x, cy - barH / 2),
        Offset(x, cy + barH / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_WaveformPainter old) =>
      playing != old.playing ||
      phase != old.phase ||
      color != old.color ||
      staticPose != old.staticPose;
}

class _ListeningHeaderCard extends StatelessWidget {
  const _ListeningHeaderCard({
    required this.novel,
    required this.sourceText,
    required this.chapterText,
    required this.playing,
    required this.progress,
  });
  final Novel novel;
  final String sourceText;
  final String chapterText;
  final bool playing;
  final ValueListenable<ListeningProgress> progress;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    return CoverAtmosphereBuilder(
      novel: novel,
      builder: (context, accent) => Container(
        constraints: const BoxConstraints(minHeight: 88),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(ArchiveDesign.panelRadius),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              accent.withValues(alpha: dark ? .22 : .16),
              scheme.surface.withValues(alpha: dark ? .64 : .86),
            ],
          ),
          border: Border.all(
            color: accent.withValues(alpha: dark ? .28 : .22),
            width: .7,
          ),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(ArchiveDesign.coverRadius),
              child: NovelCover(
                novel,
                width: 46,
                height: 66,
                printArtworkText: false,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: AppText(
                          novel.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ListeningWaveform(
                        playing: playing,
                        progress: progress,
                        color: ArchiveDesign.accentColor(scheme.brightness),
                        height: 15,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  AppText(
                    sourceText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: scheme.onSurface.withValues(alpha: dark ? .78 : .82),
                    ),
                  ),
                  const SizedBox(height: 3),
                  AppText(
                    chapterText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Draggable, edge-collapsible floating listening orb / pill that persists
/// across both Home and Reader while a listening session is active, and
/// disappears completely with zero cost when idle.
class ListeningMiniDock extends StatefulWidget {
  const ListeningMiniDock({
    super.key,
    required this.controller,
    this.reduceMotion = false,
    this.initialCollapsed = false,
    this.initialYFraction = .76,
    this.onOpenPanel,
  });

  final ListeningController controller;
  final bool reduceMotion;
  final bool initialCollapsed;
  final double initialYFraction;
  final VoidCallback? onOpenPanel;

  @override
  State<ListeningMiniDock> createState() => _ListeningMiniDockState();
}

class _ListeningMiniDockState extends State<ListeningMiniDock>
    with SingleTickerProviderStateMixin {
  late bool _collapsed = widget.initialCollapsed;
  bool _dockRight = true;
  late double _yFraction = widget.initialYFraction.clamp(0.0, 1.0);
  Offset _drag = Offset.zero;
  AnimationController? _snap;
  Offset _snapStart = Offset.zero;

  bool get _reduced =>
      widget.reduceMotion || MediaQuery.disableAnimationsOf(context);

  void _snapTick() {
    final snap = _snap;
    if (snap == null || !mounted) return;
    // SpringSimulation (NovelMotion.crispSpring) is underdamped and naturally
    // overshoots > 1.0; never feed it into Curves.easeOutCubic.transform().
    final t = snap.value;
    setState(() => _drag = _snapStart * (1.0 - t));
  }

  void _animateSnapBack([double velocity = 0]) {
    if (_reduced || _drag == Offset.zero) {
      setState(() => _drag = Offset.zero);
      return;
    }
    final snap = _snap ??=
        AnimationController(vsync: this, duration: NovelMotion.enter)
          ..addListener(_snapTick);
    _snapStart = _drag;
    snap.stop();
    snap.value = 0;
    snap.animateWith(
      SpringSimulation(
        NovelMotion.crispSpring,
        0,
        1,
        (velocity / 800).clamp(-3.0, 3.0),
      ),
    );
  }

  void _toggleCollapse(bool collapsed) {
    if (_collapsed == collapsed) return;
    HapticFeedback.selectionClick();
    setState(() => _collapsed = collapsed);
  }

  void _open(BuildContext context, ListeningSnapshot session) {
    if (widget.onOpenPanel != null) {
      widget.onOpenPanel!();
      return;
    }
    if (session.novel == null || !session.active) return;
    showListeningPanel(
      context,
      controller: widget.controller,
      novel: session.novel!,
      chapter: session.chapter,
      paragraph: session.current?.paragraph ?? 0,
      reduceMotion: widget.reduceMotion,
    );
  }

  Future<void> _togglePlayback(ListeningSnapshot session) async {
    HapticFeedback.selectionClick();
    try {
      if (session.requestingPlayback) {
        await widget.controller.pause();
      } else {
        await widget.controller.resume();
      }
    } catch (_) {
      if (mounted) showNovelFeedback(context, '听书操作暂未完成，请重试');
    }
  }

  @override
  void dispose() {
    _snap?.removeListener(_snapTick);
    _snap?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SelectedValueBuilder<
    ListeningSnapshot,
    ({bool active, Novel? novel, int chapter, String title, bool playing})
  >(
    listenable: widget.controller.snapshot,
    select: (s) => (
      active: s.active,
      novel: s.novel,
      chapter: s.chapter,
      title: s.chapterTitle,
      playing: s.requestingPlayback,
    ),
    builder: (context, state, _) {
      if (!state.active || state.novel == null) {
        return const SizedBox.shrink();
      }
      final novel = state.novel!;
      final media = MediaQuery.of(context);
      final size = media.size;
      final topMin = media.padding.top + FrostedHeader.toolbarHeight + 16;
      final bottomReserve = math.max(
        media.padding.bottom + 128,
        media.viewInsets.bottom + 68,
      );
      final bottomMax = math.max(topMin, size.height - bottomReserve);
      final band = math.max(1.0, bottomMax - topMin);
      final baseY = topMin + band * _yFraction;
      final minLeft = media.padding.left + 4.0;
      final maxRightInset = media.padding.right + 4.0;
      final usableWidth = math.max(180.0, size.width - minLeft - maxRightInset);
      final pillWidth = math.min(256.0, math.max(204.0, usableWidth - 24));
      final edgeInset = _collapsed ? 8.0 : 14.0;
      final width = _collapsed ? 48.0 : pillWidth;
      final height = _collapsed ? 48.0 : 52.0;
      final baseX = _dockRight
          ? size.width - media.padding.right - width - edgeInset
          : media.padding.left + edgeInset;
      final left = (baseX + _drag.dx)
          .clamp(minLeft, math.max(minLeft, size.width - maxRightInset - width))
          .toDouble();
      final top = (baseY + _drag.dy).clamp(topMin, bottomMax).toDouble();
      final scheme = Theme.of(context).colorScheme;
      final dark = scheme.brightness == Brightness.dark;
      final accent = ArchiveDesign.accentColor(scheme.brightness);

      return Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: left,
            top: top,
            child: GestureDetector(
          key: const ValueKey('listening-mini-dock'),
          onPanStart: (_) {
            _snap?.stop();
          },
          onPanUpdate: (details) {
            setState(() {
              _drag += details.delta;
            });
          },
          onPanEnd: (details) {
            final finalY = (baseY + _drag.dy).clamp(topMin, bottomMax);
            final newFraction = ((finalY - topMin) / band).clamp(0.0, 1.0);
            final vx = details.velocity.pixelsPerSecond.dx;
            var nextDockRight = _dockRight;
            var nextCollapsed = _collapsed;
            // Swiping horizontally toward the anchored edge collapses into orb;
            // swiping away expands; crossing midpoint flips side.
            final towardEdge = _dockRight ? _drag.dx : -_drag.dx;
            final edgeVel = _dockRight ? vx : -vx;
            if (!nextCollapsed && (towardEdge > 36 || edgeVel > 420)) {
              nextCollapsed = true;
              HapticFeedback.selectionClick();
            } else if (nextCollapsed && (towardEdge < -32 || edgeVel < -380)) {
              nextCollapsed = false;
              HapticFeedback.selectionClick();
            } else if ((baseX + _drag.dx + width / 2) < size.width / 2) {
              nextDockRight = false;
            } else {
              nextDockRight = true;
            }
            final nextWidth = nextCollapsed ? 48.0 : pillWidth;
            final nextEdge = nextCollapsed ? 8.0 : 14.0;
            final targetX = nextDockRight
                ? size.width - media.padding.right - nextWidth - nextEdge
                : media.padding.left + nextEdge;
            final residualX = (left - targetX).clamp(-size.width, size.width);
            setState(() {
              _yFraction = newFraction;
              _dockRight = nextDockRight;
              _collapsed = nextCollapsed;
              _drag = Offset(residualX, 0);
            });
            _animateSnapBack(vx);
          },
          onPanCancel: () => _animateSnapBack(),
          child: CoverAtmosphereBuilder(
            novel: novel,
            builder: (context, ambient) {
              final tint = Color.lerp(
                GlassAppearance.tintOf(
                  context,
                  opacity: GlassAppearance.of(context).opacity,
                ),
                ambient,
                dark ? .24 : .14,
              );
              // Keep ONE persistent live LiquidGlass container and morph its
              // bounds directly — never wrap live LiquidGlass in AnimatedSwitcher
              // (FadeTransition / OpacityLayer) on Impeller.
              return TweenAnimationBuilder<double>(
                tween: Tween<double>(end: _collapsed ? 0.0 : 1.0),
                duration: _reduced ? Duration.zero : NovelMotion.micro,
                curve: Curves.easeOutCubic,
                builder: (context, openT, _) {
                  final morphWidth = 48.0 + (pillWidth - 48.0) * openT;
                  final morphHeight = 48.0 + (height - 48.0) * openT;
                  final morphRadius = 24.0 + (26.0 - 24.0) * openT;
                  return LiquidGlass(
                    radius: morphRadius,
                    elevated: true,
                    tintColor: tint,
                    onTap: _collapsed ? () => _toggleCollapse(false) : null,
                    child: ClipRect(
                      child: SizedBox(
                        width: morphWidth,
                        height: morphHeight,
                        child: _collapsed
                            ? Semantics(
                                key: const ValueKey('listening-mini-orb'),
                                button: true,
                                label: '展开听书控制条 · ${novel.title}',
                                child: Center(
                                  child: ListeningWaveform(
                                    playing: state.playing,
                                    progress: widget.controller.progress,
                                    color: accent,
                                    height: 15,
                                  ),
                                ),
                              )
                            : Semantics(
                                key: const ValueKey('listening-mini-pill'),
                                label: '正在听书 · ${novel.title}',
                                child: MediaQuery(
                                  data: media.copyWith(
                                    textScaler: media.textScaler.clamp(
                                      maxScaleFactor: 1.25,
                                    ),
                                  ),
                                  child: OverflowBox(
                                    alignment: Alignment.centerLeft,
                                    minWidth: pillWidth,
                                    maxWidth: pillWidth,
                                    minHeight: 52,
                                    maxHeight: 52,
                                    child: Padding(
                                      padding: const EdgeInsets.only(
                                        left: 8,
                                        right: 4,
                                      ),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Semantics(
                                              button: true,
                                              label: '打开听书面板 · ${novel.title}',
                                              child: GestureDetector(
                                                behavior:
                                                    HitTestBehavior.opaque,
                                                onTap: () {
                                                  HapticFeedback
                                                      .selectionClick();
                                                  _open(
                                                    context,
                                                    widget
                                                        .controller
                                                        .snapshot
                                                        .value,
                                                  );
                                                },
                                                child: Row(
                                                  children: [
                                                    ExcludeSemantics(
                                                      child: ClipRRect(
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(6),
                                                        child: NovelCover(
                                                          novel,
                                                          width: 28,
                                                          height: 36,
                                                        ),
                                                      ),
                                                    ),
                                                    const SizedBox(width: 8),
                                                    Expanded(
                                                      child: Column(
                                                        mainAxisAlignment:
                                                            MainAxisAlignment
                                                                .center,
                                                        crossAxisAlignment:
                                                            CrossAxisAlignment
                                                                .start,
                                                        children: [
                                                          Row(
                                                            children: [
                                                              ListeningWaveform(
                                                                playing: state
                                                                    .playing,
                                                                progress: widget
                                                                    .controller
                                                                    .progress,
                                                                color: accent,
                                                                height: 11,
                                                              ),
                                                              const SizedBox(
                                                                width: 5,
                                                              ),
                                                              Expanded(
                                                                child: AppText(
                                                                  novel.title,
                                                                  maxLines: 1,
                                                                  overflow:
                                                                      TextOverflow
                                                                          .ellipsis,
                                                                  style:
                                                                      const TextStyle(
                                                                        fontSize:
                                                                            12,
                                                                        fontWeight:
                                                                            FontWeight.w600,
                                                                        height:
                                                                            1.2,
                                                                      ),
                                                                ),
                                                              ),
                                                            ],
                                                          ),
                                                          const SizedBox(
                                                            height: 1,
                                                          ),
                                                          AppText(
                                                            '第 ${state.chapter + 1} 章',
                                                            maxLines: 1,
                                                            overflow:
                                                                TextOverflow
                                                                    .ellipsis,
                                                            style: TextStyle(
                                                              fontSize: 10.5,
                                                              color: scheme
                                                                  .onSurfaceVariant,
                                                              height: 1.2,
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                          Semantics(
                                            button: true,
                                            label: state.playing
                                                ? '暂停听书'
                                                : '继续听书',
                                            child: GestureDetector(
                                              key: const ValueKey(
                                                'listening-mini-play-pause',
                                              ),
                                              behavior: HitTestBehavior.opaque,
                                              onTap: () => _togglePlayback(
                                                widget
                                                    .controller
                                                    .snapshot
                                                    .value,
                                              ),
                                              child: SizedBox(
                                                width: 44,
                                                height: 48,
                                                child: Center(
                                                  child: AnimatedSwitcher(
                                                    duration: _reduced
                                                        ? Duration.zero
                                                        : NovelMotion.contact,
                                                    child: Icon(
                                                      key: ValueKey(
                                                        state.playing,
                                                      ),
                                                      state.playing
                                                          ? CupertinoIcons
                                                                .pause_fill
                                                          : CupertinoIcons
                                                                .play_fill,
                                                      size: 16,
                                                      color: accent,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 2),
                                          Semantics(
                                            button: true,
                                            label: '贴边收起听书胶囊',
                                            child: GestureDetector(
                                              key: const ValueKey(
                                                'listening-mini-collapse',
                                              ),
                                              behavior: HitTestBehavior.opaque,
                                              onTap: () =>
                                                  _toggleCollapse(true),
                                              child: SizedBox(
                                                width: 38,
                                                height: 48,
                                                child: Center(
                                                  child: Icon(
                                                    _dockRight
                                                        ? CupertinoIcons
                                                              .chevron_right
                                                        : CupertinoIcons
                                                              .chevron_left,
                                                    size: 14,
                                                    color:
                                                        scheme.onSurfaceVariant,
                                                  ),
                                                ),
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
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
        ],
      );
    },
  );
}
