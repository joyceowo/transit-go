import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart' as app;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final font = File(
    Platform.environment['P1_TC_FONT'] ?? r'C:\Windows\Fonts\NotoSansTC-VF.ttf',
  );
  final sdk = File(Platform.resolvedExecutable).parent.parent.parent;
  final icons = File('${sdk.path}/material_fonts/MaterialIcons-Regular.otf');
  final available = font.existsSync() && icons.existsSync();
  setUpAll(() async {
    if (!available) return;
    Future<void> load(String family, File file) async {
      final loader = FontLoader(family)
        ..addFont(
          file.readAsBytes().then((bytes) => ByteData.sublistView(bytes)),
        );
      await loader.load();
    }

    await load('Roboto', font);
    await load('MaterialIcons', icons);
  });
  for (final (id, dark) in [('S01', false), ('S16', true)]) {
    testWidgets('接力首頁像素基準 $id', (tester) async {
      final original = app.transitData;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        app.transitData = original;
        app.replayClock = null;
      });
      SharedPreferences.setMockInitialValues({'dark': dark});
      final prefs = await SharedPreferences.getInstance();
      app.transitData = app.TransitData(app.DataMode.replay, id);
      await app.transitData.load();
      app.replayClock = app.ReplayClock(DateTime.utc(2026, 12, 17))
        ..pause()
        ..reset();
      const key = ValueKey('screen');
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: app.GreenWay(prefs: prefs),
        ),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byKey(key),
        matchesGoldenFile('goldens/relay_$id.png'),
      );
      if (!dark) {
        await tester.tap(find.text('路線').last);
        await tester.pumpAndSettle();
        expect(find.text('搜尋站名或站號'), findsOneWidget);
        await expectLater(
          find.byKey(key),
          matchesGoldenFile('goldens/network.png'),
        );
      }
      await tester.pumpWidget(const SizedBox());
    }, skip: !available);
  }
}
