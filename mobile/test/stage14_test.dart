import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final dark in [false, true]) {
    testWidgets('Android 隱私頁離線可讀、權限與授權入口，大字 dark=$dark', (t) async {
      t.view.physicalSize = const Size(360, 800);
      t.view.devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = 1.8;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      SharedPreferences.setMockInitialValues({'dark': dark});
      final prefs = await SharedPreferences.getInstance();
      const channel = MethodChannel('greenway/ride');
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        expect(call.method, 'appVersion');
        return '1.0.0（24056）';
      });
      addTearDown(
        () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      await t.pumpWidget(
        GreenWay(
          prefs: prefs,
          query: (_, _) async => throw StateError('離線頁不可查詢交通服務'),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(NavigationDestination, '我的'));
      await t.pumpAndSettle();
      Future<void> show(String text) async {
        await t.scrollUntilVisible(
          find.text(text),
          270,
          scrollable: find
              .descendant(
                of: find.byType(ListView).last,
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await t.pumpAndSettle();
      }

      await show('隱私與應用程式資訊');
      await t.tap(find.text('隱私與應用程式資訊'));
      await t.pumpAndSettle();
      expect(find.text('搭搭虎'), findsOneWidget);
      expect(find.text('1.0.0（24056）'), findsOneWidget);
      expect(find.text('位置與查車'), findsOneWidget);
      expect(
        Theme.of(t.element(find.text('位置與查車'))).brightness,
        dark ? Brightness.dark : Brightness.light,
      );
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(t, meetsGuideline(textContrastGuideline));
      await show('開啟 Android 應用程式資訊');
      await show('開放原始碼授權');
      await expectLater(t, meetsGuideline(androidTapTargetGuideline));
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(t, meetsGuideline(textContrastGuideline));
      await t.tap(find.text('開放原始碼授權'));
      await t.pumpAndSettle();
      expect(find.byType(LicensePage), findsOneWidget);
      final strings = MaterialLocalizations.of(
        t.element(find.byType(LicensePage)),
      );
      expect(strings.backButtonTooltip, '返回');
      expect(find.text(strings.licensesPageTitle), findsOneWidget);
      await t.tap(find.byTooltip('返回'));
      await t.pumpAndSettle();
      expect(find.text('隱私與應用程式資訊'), findsOneWidget);
    });
  }
}
