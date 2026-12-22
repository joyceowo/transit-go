import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart';

void main() {
  testWidgets('附近看板依距離排序，刷新沿用座標，點站開啟實際路線', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    t.view.padding = const FakeViewPadding(top: 22, bottom: 4);
    t.view.viewPadding = const FakeViewPadding(top: 22, bottom: 4);
    addTearDown(() {
      t.view.resetPadding();
      t.view.resetViewPadding();
      t.view.resetDevicePixelRatio();
      t.view.resetPhysicalSize();
    });
    var fixes = 0;
    final calls = <String>[];
    final bodies = <Json>[];
    await t.pumpWidget(
      GreenWay(
        locate: () async {
          fixes++;
          return place('測試', 25.0, 121.5);
        },
        query: (path, body) async {
          calls.add(path);
          if (path != 'stops/board') return {'stops': [], 'candidates': []};
          bodies.add(body!);
          return {
            'source': 'Tdx',
            'groups': [
              for (final m in [250, 100])
                {
                  'system': 'BUS',
                  'id': 'Taipei/647',
                  'label': '647',
                  'meters': m,
                  'rows': [
                    {
                      'name': '站$m',
                      'direction': 1,
                      'directionHint': '往西',
                      'etaSeconds': 300 - m,
                      'nextMinutes': 9,
                      'updatedAt': DateTime.now().toIso8601String(),
                    },
                  ],
                },
            ],
          };
        },
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('即時'));
    await t.pumpAndSettle();
    expect(bodies.single, {'lat': 25.0, 'lng': 121.5, 'radius': 500});
    final heading = find.text('附近站點');
    final distance = find.text('依距離');
    expect(t.getTopLeft(heading).dx, closeTo(18, 2));
    expect(t.getCenter(heading).dy, closeTo(178, 2));
    expect(t.getTopRight(distance).dx, closeTo(372, 2));
    expect(t.getCenter(distance).dy, closeTo(178, 2));
    expect(t.getTopLeft(find.byType(Card).first).dy, closeTo(197, 2));
    expect(find.byType(ChoiceChip), findsNWidgets(4));
    final chips = find.byType(ChoiceChip);
    for (var i = 0; i < 4; i++) {
      final chip = chips.at(i);
      expect(t.getTopLeft(chip).dy, closeTo(104, 2));
      expect(t.getTopLeft(chip).dx, closeTo(16 + 62 * i, 2));
      expect(t.getSize(chip).width, closeTo(54, 2));
      expect(t.getSize(chip).height, closeTo(36, 2));
    }
    expect(t.getTopLeft(find.byType(Card).first).dx, closeTo(14, 2));
    expect(t.getSize(find.byType(Card).first).width, closeTo(362, 2));
    expect(find.byTooltip('切換深淺色'), findsNothing);
    expect(
      find.descendant(of: find.byType(AppBar), matching: find.byTooltip('更新')),
      findsOneWidget,
    );
    expect(find.text('軌道'), findsOneWidget);
    expect(find.text('下一班 9 分'), findsNWidgets(2));
    expect(find.textContaining('目前位置周邊'), findsOneWidget);
    expect(find.byTooltip('更新'), findsOneWidget);
    await t.tap(find.text('軌道'));
    await t.pumpAndSettle();
    expect(find.textContaining('站100'), findsNothing);
    await t.tap(find.text('全部'));
    await t.pumpAndSettle();
    final near = find.textContaining('站100');
    final far = find.textContaining('站250');
    expect(t.getTopLeft(near).dy, lessThan(t.getTopLeft(far).dy));
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump(const Duration(seconds: 31));
    await t.pumpAndSettle();
    expect(bodies.length, 2);
    expect(fixes, 1);
    await t.tap(find.byTooltip('距離與排序'));
    await t.pumpAndSettle();
    await t.tap(find.text('改為最快到站'));
    await t.pumpAndSettle();
    expect(t.getTopLeft(far).dy, lessThan(t.getTopLeft(near).dy));
    expect(fixes, 1);
    await t.tap(near);
    await t.pumpAndSettle();
    expect(calls.last, 'bus/Taipei/647');
  });

  testWidgets('拒絕定位後可手動選站，未選擇前不查附近', (t) async {
    Json? request;
    await t.pumpWidget(
      GreenWay(
        locate: () async => throw LocationIssue.denied,
        query: (path, body) async {
          if (path == 'stops/board') request = body;
          return {'groups': [], 'candidates': []};
        },
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('即時'));
    await t.pumpAndSettle();
    expect(find.textContaining('未授權定位'), findsOneWidget);
    expect(request, isNull);
    await t.tap(find.text('選擇查詢地點'));
    await t.pumpAndSettle();
    await t.tap(find.text('臺北車站').first);
    await t.pumpAndSettle();
    expect(request?['lat'], 25.0458);
    expect(find.textContaining('附近暫無班次'), findsOneWidget);
  });
  testWidgets('附近看板載入、錯誤、重試與不同長度及筆數', (t) async {
    addTearDown(() {
      t.view.resetPhysicalSize();
      t.view.resetDevicePixelRatio();
      t.platformDispatcher.clearTextScaleFactorTestValue();
    });
    t.view.devicePixelRatio = 1;
    for (final width in [320, 390, 768]) {
      t.view.physicalSize = Size(width.toDouble(), 844);
      t.platformDispatcher.textScaleFactorTestValue = width == 320 ? 1.6 : 1;
      final pending = Completer<Json>();
      var attempts = 0;
      await t.pumpWidget(
        GreenWay(
          key: ValueKey(width),
          locate: () async => place('測試', 25, 121.5),
          query: (path, body) async {
            if (path != 'stops/board') return {'stops': [], 'candidates': []};
            if (++attempts == 1) return pending.future;
            return {
              'groups': [
                for (var n = 0; n < (width == 390 ? 1 : 9); n++)
                  {
                    'system': 'TRTC',
                    'id': 'BL12',
                    'label': '捷運',
                    'meters': 100 + n,
                    'rows': [
                      {
                        'name': n == 0 ? '測試長站名與轉乘通道（東側出口）第二月臺' : '測試站',
                        'destination': '多行測試終點站與其他轉乘路線',
                        'etaSeconds': 180,
                        'updatedAt': DateTime.now().toIso8601String(),
                        if (n == 0) 'lines': ['R', 'BL', 'A', 'G', 'BR', 'O'],
                      },
                    ],
                  },
              ],
            };
          },
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('即時'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      pending.completeError(const FormatException('測試：資料尚未就緒'));
      await t.pumpAndSettle();
      expect(find.textContaining('資料尚未就緒'), findsOneWidget);
      await t.ensureVisible(find.text('重新載入'));
      await t.tap(find.text('重新載入'));
      await t.pumpAndSettle();
      expect(find.textContaining('測試長站名'), findsOneWidget);
      expect(find.text('BR'), findsOneWidget);
      expect(find.text('測試站'), findsNWidgets(width == 390 ? 0 : 8));
      expect(t.takeException(), isNull);
    }
  });
}
