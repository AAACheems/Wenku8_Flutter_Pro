import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app_ui.dart';
import 'local_platform.dart';

/// Only this small status line updates on a system time/battery broadcast. Reading
/// text, pagination and glass never rebuild to tick a clock.
class ReaderStatusFooter extends StatefulWidget {
  const ReaderStatusFooter({super.key});
  static const height = 24.0;
  // Reuse the cutout/status band, not another row below it. Time and battery
  // sit at opposite edges, leaving the camera/sensor area in the middle clear.
  static double heightFor(BuildContext context) => math.max(
    MediaQuery.viewPaddingOf(context).top,
    (MediaQuery.textScalerOf(context).scale(11) * 1.4 + 4).clamp(
      height,
      double.infinity,
    ),
  );
  static const events = EventChannel('org.mewx.wenku8/reader_status');
  @override
  State<ReaderStatusFooter> createState() => _ReaderStatusFooterState();
}

class _ReaderStatusFooterState extends State<ReaderStatusFooter>
    with WidgetsBindingObserver {
  StreamSubscription<dynamic>? _subscription;
  late DateTime _time = DateTime.now();
  int? _battery;
  bool _charging = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _listen();
  }

  void _listen() {
    if (!LocalPlatform.android || _subscription != null) return;
    _subscription = ReaderStatusFooter.events.receiveBroadcastStream().listen((
      value,
    ) {
      if (!mounted || value is! Map) return;
      final milliseconds = value['time'];
      final battery = value['battery'];
      setState(() {
        if (milliseconds is int) {
          _time = DateTime.fromMillisecondsSinceEpoch(milliseconds);
        }
        _battery = battery is int && battery >= 0 && battery <= 100
            ? battery
            : null;
        _charging = value['charging'] == true;
      });
    }, onError: (Object _) {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _listen();
    } else {
      _subscription?.cancel();
      _subscription = null;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _subscription?.cancel();
    super.dispose();
  }

  IconData _batteryIcon(int level) {
    if (level >= 85) return CupertinoIcons.battery_100;
    if (level >= 55) return CupertinoIcons.battery_75_percent;
    if (level >= 20) return CupertinoIcons.battery_25;
    return CupertinoIcons.battery_0;
  }

  @override
  Widget build(BuildContext context) {
    final time =
        '${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')}';
    final scheme = Theme.of(context).colorScheme;
    final lowBattery = _battery != null && _battery! <= 15 && !_charging;
    final batteryColor = lowBattery ? scheme.error : scheme.onSurfaceVariant;
    return ExcludeSemantics(
      child: IgnorePointer(
        child: SizedBox(
          key: const ValueKey('reader-system-footer'),
          height: ReaderStatusFooter.heightFor(context),
          child: DefaultTextStyle.merge(
            style: TextStyle(
              fontSize: 11,
              height: 1.3,
              color: scheme.onSurfaceVariant,
            ),
            child: Row(
              children: [
                AppText(time, key: const ValueKey('reader-status-time')),
                const Spacer(),
                if (_charging)
                  Icon(
                    CupertinoIcons.bolt_fill,
                    size: 11,
                    color: ArchiveDesign.accentColor(scheme.brightness),
                  ),
                if (_battery != null) ...[
                  Icon(_batteryIcon(_battery!), size: 15, color: batteryColor),
                  const SizedBox(width: 5),
                  AppText(
                    '$_battery%',
                    key: const ValueKey('reader-status-battery'),
                    style: lowBattery ? TextStyle(color: batteryColor) : null,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
