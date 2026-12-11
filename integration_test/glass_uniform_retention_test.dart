import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as lgw;
import 'package:wenku8_flutter/easy_glass.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'liquid_glass_widgets preserves live pixels across transforms, opacity and movement',
    (tester) async {
      await lgw.LiquidGlassWidgets.initialize(enablePerformanceMonitor: false);
      expect(ui.ImageFilter.isShaderFilterSupported, true);
      final boundary = GlobalKey();
      final source = ValueNotifier(0.0);
      final move = ValueNotifier(0.0);
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: MaterialApp(
            home: Scaffold(
              body: Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(painter: _LiveBackground(source)),
                  ),
                  Positioned(
                    top: 140,
                    left: 40,
                    child: AnimatedBuilder(
                      animation: move,
                      child: lgw.GlassBackdropGroup(
                        child: const SizedBox(
                          width: 260,
                          height: 150,
                          child: EasyGlassSurface(
                            radius: 28,
                            thickness: 20,
                            blur: 8,
                            refractiveIndex: 1.45,
                            tint: Color(0x0afffdf8),
                            emission: 0,
                            activation: 0,
                            child: SizedBox.expand(),
                          ),
                        ),
                      ),
                      builder: (_, child) => Transform.translate(
                        offset: Offset(move.value, 0),
                        child: child,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      Future<List<int>> pixels() async {
        final image =
            await (boundary.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary)
                .toImage(pixelRatio: 1);
        final data = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!.buffer.asUint8List().toList();
        image.dispose();
        return data;
      }

      final initial = await pixels();
      for (var i = 1; i <= 8; i++) {
        source.value = i / 8;
        await tester.pump(const Duration(milliseconds: 16));
      }
      final live = await pixels();
      expect(
        live,
        isNot(initial),
        reason: 'Live glass must keep sampling changing background content.',
      );
      move.value = 17.3;
      await tester.pumpAndSettle();
      final moved = await pixels();
      expect(moved, isNot(live));
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      source.dispose();
      move.dispose();
    },
  );
}

class _LiveBackground extends CustomPainter {
  _LiveBackground(this.phase) : super(repaint: phase);
  final ValueNotifier<double> phase;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(
      Color.lerp(
        const Color(0xff193044),
        const Color(0xffdc5471),
        phase.value,
      )!,
      BlendMode.src,
    );
    for (var y = 0.0; y < size.height; y += 20) {
      canvas.drawRect(
        Rect.fromLTWH(phase.value * 28, y, size.width * .7, 7),
        Paint()..color = const Color(0xffe6d59a),
      );
    }
  }

  @override
  bool shouldRepaint(_LiveBackground old) => old.phase != phase;
}
