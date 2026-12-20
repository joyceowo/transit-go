import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart' as app;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    for (final size in const [
      Size(320, 640),
      Size(360, 800),
      Size(412, 915),
      Size(768, 1024),
    ]) {
      for (final dark in [false, true]) {
        for (final scale in [1.0, 1.3, 1.6, 2.0]) {
          testWidgets(
            'P1 $platform ${size.width} dark=$dark scale=$scale S01–S20',
            (tester) async {
              tester.view.devicePixelRatio = 1;
              tester.view.physicalSize = size;
              tester.platformDispatcher.textScaleFactorTestValue = scale;
              debugDefaultTargetPlatformOverride = platform;
              final original = app.transitData;
              addTearDown(() {
                tester.view.resetPhysicalSize();
                tester.view.resetDevicePixelRatio();
                tester.platformDispatcher.clearTextScaleFactorTestValue();
                app.transitData = original;
                app.replayClock = null;
                debugDefaultTargetPlatformOverride = null;
              });
              SharedPreferences.setMockInitialValues({'dark': dark});
              final prefs = await SharedPreferences.getInstance();
              for (var i = 1; i <= 20; i++) {
                final id = 'S${i.toString().padLeft(2, '0')}';
                final data = app.TransitData(app.DataMode.replay, id);
                app.transitData = data;
                final scene = await data.load();
                app.replayClock = app.ReplayClock(
                  DateTime.parse(scene['start'] ?? '2026-12-17T08:00:00+08:00'),
                )..pause();
                await tester.pumpWidget(
                  app.GreenWay(key: ValueKey(id), prefs: prefs),
                );
                await tester.pump();
                await tester.pump(const Duration(milliseconds: 250));
                expect(tester.takeException(), isNull, reason: id);
                final context = tester.element(find.byType(Scaffold).first);
                expect(
                  Theme.of(context).brightness,
                  dark ? Brightness.dark : Brightness.light,
                );
                expect(
                  MediaQuery.textScalerOf(context).scale(10),
                  closeTo(scale * 10, .01),
                );
                if (i == 18) {
                  expect(find.byTooltip('什麼是接力？'), findsOneWidget);
                } else {
                  expect(
                    scene['error'] != null
                        ? find.textContaining(scene['error'])
                        : find.byKey(ValueKey('relay-$id')),
                    findsWidgets,
                    reason: id,
                  );
                }
                if (i == 19) {
                  await expectLater(
                    app.locateOnce(),
                    throwsA(app.LocationIssue.denied),
                  );
                }
                {
                  tester.view.physicalSize = Size(size.height, size.width);
                  await tester.pump();
                  await tester.pump(const Duration(milliseconds: 250));
                  expect(
                    MediaQuery.orientationOf(
                      tester.element(find.byType(Scaffold).first),
                    ),
                    Orientation.landscape,
                  );
                  expect(
                    tester.takeException(),
                    isNull,
                    reason: 'landscape $id',
                  );
                  tester.view.physicalSize = size;
                }
                await tester.pumpWidget(const SizedBox());
              }
              debugDefaultTargetPlatformOverride = null;
            },
          );
        }
      }
    }
  }
}
