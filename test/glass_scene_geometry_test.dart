import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as lgw;
import 'package:wenku8_flutter/easy_glass.dart';

void main() {
  testWidgets(
    'liquid_glass_widgets surfaces track transforms, opacity and filtered ancestors without idle tickers',
    (tester) async {
      final pose = ValueNotifier((alpha: 1.0, filter: false, x: 0.0));
      addTearDown(pose.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: ValueListenableBuilder(
                valueListenable: pose,
                builder: (context, value, _) => Transform.translate(
                  offset: Offset(value.x, 3.25),
                  child: Opacity(
                    opacity: value.alpha,
                    child: ImageFiltered(
                      enabled: value.filter,
                      imageFilter: ui.ImageFilter.blur(sigmaX: 2, sigmaY: 2),
                      child: lgw.GlassBackdropGroup(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var i = 0; i < 4; i++)
                              Transform.rotate(
                                angle: i * .01,
                                child: const SizedBox(
                                  width: 120,
                                  height: 36,
                                  child: EasyGlassSurface(
                                    radius: 16,
                                    thickness: 18,
                                    blur: 6,
                                    refractiveIndex: 1.45,
                                    tint: Color(0xddfffdf8),
                                    emission: .01,
                                    activation: 0,
                                    child: Center(child: Text('玻璃')),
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
          ),
        ),
      );
      for (final value in [
        (alpha: 1.0, filter: false, x: 7.5),
        (alpha: .5, filter: false, x: -9.25),
        (alpha: .8, filter: true, x: 31.75),
        (alpha: 1.0, filter: false, x: -14.5),
      ]) {
        pose.value = value;
        await tester.pumpAndSettle();
        expect(find.byType(lgw.AdaptiveGlass), findsNWidgets(4));
        expect(tester.binding.transientCallbackCount, 0);
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
