import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as lgw;
import 'package:path_provider/path_provider.dart';
import 'package:wenku8_flutter/easy_glass.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('package optics retain pixels across shapes, blur and transforms', (
    tester,
  ) async {
    await lgw.LiquidGlassWidgets.initialize(enablePerformanceMonitor: false);
    expect(ui.ImageFilter.isShaderFilterSupported, isTrue);
    final key = GlobalKey();
    for (final (name, radius, blur, scale, angle, batch) in [
      ('clear', 28.0, 0.0, 1.0, 0.0, false),
      ('frosted', 28.0, 8.0, 1.0, 0.0, false),
      ('batched-frosted', 28.0, 8.0, 1.0, 0.0, true),
      ('continuous', 32.0, 0.0, 1.0, 0.0, false),
      ('squircle-moving', 36.0, 3.0, .53, .18, false),
      ('small-morph', 36.0, 1.0, .12, 0.0, false),
    ]) {
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: Scaffold(
              body: lgw.GlassBackdropGroup(
                enabled: batch,
                child: Stack(
                  children: [
                    const Positioned.fill(
                      child: CustomPaint(painter: _Pattern()),
                    ),
                    Positioned(
                      left: 35.17,
                      top: 170.29,
                      child: Transform.rotate(
                        angle: angle,
                        child: Transform.scale(
                          scale: scale,
                          alignment: Alignment.topLeft,
                          child: SizedBox(
                            width: 270,
                            height: 164,
                            child: EasyGlassSurface(
                              key: ValueKey(name),
                              radius: radius,
                              thickness: 20,
                              blur: blur,
                              refractiveIndex: 1.45,
                              tint: const Color(0x0afffdf8),
                              emission: 0,
                              activation: 0,
                              independent: !batch,
                              child: const SizedBox.expand(),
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
      );
      await tester.pumpAndSettle();
      final boundary =
          key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(
        pixelRatio: tester.view.devicePixelRatio,
      );
      final file = File(
        '${(await getTemporaryDirectory()).path}/ui-refinement/easy-glass-$name.png',
      );
      await file.parent.create(recursive: true);
      await file.writeAsBytes(
        (await image.toByteData(
          format: ui.ImageByteFormat.png,
        ))!.buffer.asUint8List(),
      );
      debugPrint('UI_REFINEMENT_CAPTURE=${file.path}');
      image.dispose();
      expect(tester.takeException(), isNull);
      expect(
        tester.binding.transientCallbackCount,
        0,
        reason: 'Resting glass must not keep a ticker alive.',
      );
    }
  });
}

class _Pattern extends CustomPainter {
  const _Pattern();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(const Color(0xffe7e5df), BlendMode.src);
    const colors = [
      Color(0xff173044),
      Color(0xffdb5471),
      Color(0xff639d83),
      Color(0xffead194),
    ];
    for (var y = 0.0; y < size.height; y += 11) {
      for (var x = 0.0; x < size.width; x += 14) {
        canvas.drawRect(
          Rect.fromLTWH(x, y, 6, 7),
          Paint()..color = colors[((x / 14).floor() + (y / 11).floor()) % 4],
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Pattern oldDelegate) => false;
}
