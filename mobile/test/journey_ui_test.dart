import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<void> tap(WidgetTester t, String label) async {
    final match = find.text(label).last;
    await t.ensureVisible(match);
    await t.pumpAndSettle();
    await t.tap(match);
    await t.pumpAndSettle();
  }

  void phone(WidgetTester t) {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
  }

  testWidgets('直達結果保留未知到站與可搭班次，偏好套用後更新運具', (t) async {
    phone(t);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    Json? request;
    await t.pumpWidget(
      GreenWay(
        prefs: prefs,
        query: (path, body) async {
          if (path != 'journey/realtime-board') return previewQuery(path, body);
          request = body;
          final result = await previewQuery(path, body);
          final bus = (result['candidates'] as List).cast<Json>().firstWhere(
            (r) => r['liveBoard'] == true,
          );
          return {
            'source': 'Tdx',
            'candidates': [
              for (final first in [true, false])
                <String, dynamic>{
                  ...bus,
                  'routeTitle': first
                      ? '公車 臺北觀光巴士紅線 · 往臺北車站（忠孝）'
                      : '公車 信義幹線 · 往威爾科技總部大樓',
                  'boardingStop': {
                    'name': '臺北車站（忠孝）',
                    'walkMeters': first ? 101 : 114,
                  },
                  'alightingStop': {
                    'name': '101國際購物中心',
                    'walkMeters': first ? 133 : 123,
                  },
                  'catchability': <String, dynamic>{
                    'status': first ? 'UNAVAILABLE' : 'CATCHABLE',
                    'etaSeconds': first ? null : 600,
                    'note': first ? '尚無預估到站時間' : '步行 2 分 · 約 10 分後進站 · 可趕上',
                  },
                },
            ],
          };
        },
      ),
    );
    await t.pumpAndSettle();
    await tap(t, '規劃');
    await tap(t, '最少步行');
    await tap(t, '搜尋路線');
    expect(find.text('到站時間未知'), findsOneWidget);
    expect(find.textContaining('可趕上'), findsOneWidget);
    expect(find.text('步行合計約 234 m'), findsOneWidget);
    await tap(t, '更多偏好');
    await tap(t, '僅公車');
    await tap(t, '優先使用電梯／手扶梯');
    await tap(t, '套用偏好');
    expect(request!['modes'], ['BUS']);
    expect(prefs.getBool('preferLifts'), true);
    expect(request!['sortBy'], 'LEAST_WALK');
  });
  testWidgets('復原末站時收合已過站點並固定下車按鈕', (t) async {
    phone(t);
    final now = DateTime.now().toUtc();
    final start = now.subtract(const Duration(minutes: 15)).toIso8601String();
    final end = now.toIso8601String();
    final points = [
      for (final name in [
        '中興路一段',
        '五峰國中',
        '中興中正路口',
        '中興路二段',
        '寶興路口',
        '寶橋路口',
        '捷運大坪林站（民權路）',
      ])
        {'name': name, 'lat': 25.0, 'lng': 121.5},
    ];
    SharedPreferences.setMockInitialValues({
      'activeRide': jsonEncode({
        'version': 1,
        'savedAt': end,
        'part': 0,
        'index': 6,
        'token': 'test',
        'source': '時間推算',
        'onboard': true,
        'boarded': start,
        'walking': false,
        'notifications': true,
        'warned': true,
        'gps': false,
        'demo': false,
        'legs': [
          {
            'mode': 'BUS',
            'name': '綠3',
            'depart': start,
            'arrive': end,
            'waypoints': points,
          },
        ],
      }),
    });
    await t.pumpWidget(
      GreenWay(
        prefs: await SharedPreferences.getInstance(),
        query: previewQuery,
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('預估已到站'), findsOneWidget);
    expect(find.text('0 分'), findsNothing);
    expect(find.text('五峰國中'), findsNothing);
    final before = t.getCenter(find.text('我已下車'));
    await tap(t, '全部站序');
    expect(find.text('五峰國中'), findsOneWidget);
    await t.drag(find.byType(ListView).last, const Offset(0, -260));
    await t.pumpAndSettle();
    expect(t.getCenter(find.text('我已下車')), before);
    await tap(t, '我已下車');
    expect(find.text('確認抵達目的地'), findsOneWidget);
  });
}
