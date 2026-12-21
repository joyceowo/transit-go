import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart';

void main() {
  test('地圖依方向、子路線、時效過濾，採經緯度順序且無虛構路徑', () async {
    final data = await previewQuery('bus/Taipei/307/vehicles', null);
    final now = DateTime.now();
    final points = freshDetails(data, now, direction: 1);
    expect(points.length, 2);
    expect(points.every((p) => p['direction'] == 1), isTrue);
    expect(freshDetails(data, now, direction: 0, pattern: 'other'), isEmpty);
    expect(
      freshDetails(data, now.add(const Duration(seconds: 91)), direction: 1),
      isEmpty,
    );
    final style = jsonDecode(vehicleStyle(points));
    expect(style['sources']['vehicles']['data']['type'], 'MultiPoint');
    expect(style['sources']['vehicles']['data']['coordinates'][0], [
      points.first['lng'],
      points.first['lat'],
    ]);
  });
  testWidgets('看板入口、返程位置無資料、捷運四級與未知值', (t) async {
    String path = '';
    await t.pumpWidget(
      GreenWay(
        query: (p, b) async {
          path = p;
          if (p.endsWith('/vehicles')) {
            return {'source': 'Tdx', 'rows': <Json>[]};
          }
          return previewQuery(p, b);
        },
      ),
    );
    await t.pumpAndSettle();
    Future<void> tap(String label) async {
      if (find.text(label).hitTestable().evaluate().isEmpty) {
        await t.ensureVisible(find.text(label));
      }
      await t.tap(find.text(label));
      await t.pumpAndSettle();
    }

    await tap('即時');
    await t.tap(find.widgetWithText(ActionChip, '公車'));
    await t.pumpAndSettle();
    await tap('返程');
    await tap('公車車輛位置');
    expect(path, 'bus/Taipei/307/vehicles');
    expect(find.text('307 · 返程'), findsOneWidget);
    expect(find.text('此方向暫無有效車輛定位'), findsOneWidget);
    await t.tap(find.byTooltip('返回'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('切換看板'));
    await t.pumpAndSettle();
    await tap('捷運');
    await tap('月臺與車廂擁擠度');
    expect(path, 'rail/TRTC/ALL/crowding');
    expect(find.text('示範資料 · 非即時資訊'), findsOneWidget);
    expect(find.text('1月臺 · 普通'), findsOneWidget);
    final firstCarriage = find.ancestor(
      of: find.text('5 車 · 無資料'),
      matching: find.byType(Card),
    );
    for (final label in [
      '1 車 · 舒適',
      '2 車 · 普通',
      '3 車 · 略多',
      '4 車 · 人多',
      '5 車 · 無資料',
    ]) {
      expect(
        find.descendant(of: firstCarriage, matching: find.text(label)),
        findsOneWidget,
      );
    }
  });
  testWidgets('人潮未授權及錯誤重試不顯示示範值', (t) async {
    int calls = 0;
    await t.pumpWidget(
      MaterialApp(
        home: LiveDetailPage(
          path: 'rail/TRTC/BL12',
          direction: 0,
          query: (p, b) async {
            if (++calls == 1) throw Exception();
            return {'source': 'Unavailable', 'rows': []};
          },
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('查詢失敗'), findsOneWidget);
    await t.tap(find.byTooltip('重新查詢'));
    await t.pumpAndSettle();
    expect(find.text('車廂資料待北捷授權'), findsOneWidget);
    expect(find.text('月臺資料待北捷確認可否提供'), findsOneWidget);
    expect(find.textContaining('舒適'), findsNothing);
  });

  testWidgets('TDX 選站後分開顯示文湖線車廂與缺少的月臺資料', (t) async {
    final paths = <String>[];
    await t.pumpWidget(
      MaterialApp(
        home: LiveDetailPage(
          path: 'rail/TRTC/ALL',
          direction: 0,
          query: (path, _) async {
            paths.add(path);
            if (path.startsWith('official/')) {
              return {
                'rows': [
                  {'id': 'BR10', 'name': '忠孝復興'},
                ],
              };
            }
            if (path.contains('/BR10/')) {
              return {
                'carriage': {
                  'source': 'Snapshot',
                  'rows': [
                    {
                      'stationId': 'BR10',
                      'destination': '南港展覽館',
                      'cars': [1, null, 3, 4],
                      'updatedAt': DateTime.now().toIso8601String(),
                    },
                  ],
                },
                'platform': {'source': 'Unavailable', 'rows': []},
              };
            }
            return {'source': 'Unavailable', 'rows': []};
          },
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('目前有資料的車站'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'br10');
    await t.pumpAndSettle();
    await t.tap(find.text('BR10 · 忠孝復興'));
    await t.pumpAndSettle();
    expect(paths, [
      'rail/TRTC/ALL/crowding',
      'official/rail/TRTC/stations',
      'rail/TRTC/BR10/crowding',
    ]);
    expect(find.text('1 車 · 舒適'), findsOneWidget);
    expect(find.text('2 車 · 無資料'), findsOneWidget);
    expect(find.text('月臺資料待北捷確認可否提供'), findsOneWidget);
  });
}
