import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final width in [390.0, 320.0]) {
    testWidgets('規劃頁 $width dp：出門提示、長地名和歷史清除', (t) async {
      final compact = width == 320;
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, 844);
      t.platformDispatcher.textScaleFactorTestValue = compact ? 1.6 : 1;
      addTearDown(() {
        t.view.resetPhysicalSize();
        t.view.resetDevicePixelRatio();
        t.platformDispatcher.clearTextScaleFactorTestValue();
      });
      const name = '測試園區第一辦公大樓地下連通道北側出入口';
      SharedPreferences.setMockInitialValues({
        if (compact)
          '公司': jsonEncode({'label': name, 'lat': 25.04, 'lng': 121.57}),
      });
      await t.pumpWidget(
        GreenWay(
          query: previewQuery,
          prefs: await SharedPreferences.getInstance(),
          latestDepartureFromLocation: compact
              ? null
              : const TimeOfDay(hour: 0, minute: 7),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(NavigationDestination, '規劃'));
      await t.pumpAndSettle();
      expect(find.text('最近搜尋'), findsNothing);
      expect(
        find.text(compact ? '查看離線時刻表與末班車倒數' : '從目前位置出發 · 最晚 00:07 出門'),
        findsOneWidget,
      );
      if (compact) {
        await t.ensureVisible(find.text(name));
        await t.tap(find.text(name));
        await t.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byTooltip('選擇終點'),
            matching: find.text(name),
          ),
          findsOneWidget,
        );
      } else {
        expect(
          t.getSize(find.widgetWithText(FilledButton, '搜尋路線')),
          const Size(358, 50),
        );
        expect(t.getSize(find.widgetWithText(ActionChip, '路網選站')).height, 36);
      }
      await t.ensureVisible(find.text('搜尋路線'));
      await t.tap(find.text('搜尋路線'));
      await t.pumpAndSettle();
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('最近搜尋'), findsOneWidget);
      if (compact) expect(find.textContaining('→ $name'), findsOneWidget);
      await t.ensureVisible(find.text('清除'));
      await t.pumpAndSettle();
      await t.tap(find.text('清除'));
      await t.pumpAndSettle();
      expect(find.text('最近搜尋'), findsNothing);
      expect(find.text('快速查詢'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  }
}
