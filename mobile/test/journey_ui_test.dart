import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'mascot_finder.dart';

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

  for (final width in [320.0, 390.0]) {
    testWidgets('通勤設定與接力說明的車長雙手跨過標頭下緣 ($width)', (t) async {
      phone(t);
      t.view.physicalSize = Size(width, 844);
      await t.pumpWidget(GreenWay(query: previewQuery));
      await t.pumpAndSettle();

      void checkPaws() {
        final image = resizedAsset(
          const AssetImage('assets/mascot/station_master.png'),
        );
        final header = find
            .ancestor(of: image, matching: find.byType(ColoredBox))
            .first;
        final bottom = t.getBottomLeft(header).dy;
        final rect = t.getRect(image);
        expect(rect.bottom - bottom, inInclusiveRange(2.5, 4.0));
      }

      checkPaws();
      await t.tap(find.byTooltip('什麼是接力？'));
      await t.pumpAndSettle();
      checkPaws();
    });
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
    expect(find.text('234 m'), findsOneWidget);
    expect(find.text('約 101 + 133 m'), findsOneWidget);
    await tap(t, '信義幹線');
    expect(find.text('行程詳情'), findsOneWidget);
    expect(find.text('看路線'), findsNWidgets(2));
    expect(find.text('開始步行導引'), findsOneWidget);
    await t.tap(find.byTooltip('返回'));
    await t.pumpAndSettle();
    await tap(t, '更多偏好');
    await tap(t, '僅公車');
    await tap(t, '優先使用電梯／手扶梯');
    await tap(t, '套用偏好');
    expect(request!['modes'], ['BUS']);
    expect(prefs.getBool('preferLifts'), true);
    expect(request!['sortBy'], 'LEAST_WALK');
  });
  testWidgets('公告範圍不明且無其他班次，保留候選並提示查證', (t) async {
    phone(t);
    await t.pumpWidget(
      GreenWay(
        query: (path, body) async {
          final result = await previewQuery(path, body);
          if (path != 'journey/realtime-board') return result;
          final bus = (result['candidates'] as List).cast<Json>().firstWhere(
            (r) => r['liveBoard'] == true,
          );
          return {
            'source': 'Tdx',
            'precaution': {'tpe307': '307 · 公告範圍待確認'},
            'excluded': <String, String>{},
            'candidates': [
              <String, dynamic>{
                ...bus,
                'demo': false,
                'candidateId': 'tpe307',
                'routeTitle': '公車 307 · 往臺北車站',
              },
            ],
          };
        },
      ),
    );
    await t.pumpAndSettle();
    await tap(t, '規劃');
    await tap(t, '搜尋路線');
    expect(find.textContaining('保留原候選'), findsOneWidget);
    expect(find.text('307'), findsOneWidget);
    expect(find.textContaining('已重新規劃'), findsNothing);
  });
  for (final cause in ['停駛', '末班車已過']) {
    testWidgets('直達公車$cause 後自動切換到可搭路線', (t) async {
      phone(t);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      var outage = false;
      await t.pumpWidget(
        GreenWay(
          query: (path, body) async {
            final result = await previewQuery(path, body);
            if (path != 'journey/realtime-board') return result;
            final bus = (result['candidates'] as List).cast<Json>().firstWhere(
              (r) => r['liveBoard'] == true,
            );
            final route = outage ? '885' : '260';
            return {
              'source': 'Tdx',
              'uncheckedSystems': [],
              'excluded': {if (outage) '260': '260 $cause'},
              'candidates': [
                <String, dynamic>{
                  ...bus,
                  'demo': false,
                  'candidateId': route,
                  'routeTitle': '公車 $route · 往臺北車站',
                  'catchability': <String, dynamic>{
                    'status': 'CATCHABLE',
                    'etaSeconds': 600,
                    'note': '可趕上',
                  },
                },
              ],
            };
          },
        ),
      );
      await t.pumpAndSettle();
      await tap(t, '規劃');
      await tap(t, '搜尋路線');
      await tap(t, '260');
      outage = true;
      await t.pump(const Duration(seconds: 135));
      await t.pumpAndSettle();
      expect(find.textContaining('已改搭 公車 885'), findsOneWidget);
    });
  }
  testWidgets('額度恢復後自動補查一次，260 末班車已過不引導乘車', (t) async {
    phone(t);
    var calls = 0;
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpWidget(
      GreenWay(
        query: (path, body) async {
          if (path != 'journey/realtime-board') return previewQuery(path, body);
          final result = await previewQuery(path, body);
          final bus = (result['candidates'] as List).cast<Json>().firstWhere(
            (r) => r['liveBoard'] == true,
          );
          calls++;
          return {
            'source': 'Tdx',
            'fallback': true,
            'retryAfterSeconds': 3,
            'candidates': [
              if (calls > 1)
                <String, dynamic>{
                  ...bus,
                  'routeTitle': '公車 260 · 往華中河濱公園',
                  'catchability': <String, dynamic>{
                    'status': 'SERVICE_ENDED',
                    'note': '末班車已過',
                  },
                },
            ],
          };
        },
      ),
    );
    await t.pumpAndSettle();
    await tap(t, '規劃');
    await tap(t, '搜尋路線');
    expect(calls, 1);
    expect(find.text('查無符合條件的路線'), findsNothing);
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    expect(calls, 2);
    expect(find.text('末班車已過'), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
    expect(calls, 2);
    await tap(t, '260');
    expect(find.text('末班車已過'), findsOneWidget);
    expect(find.text('返回查看其他路線'), findsOneWidget);
    expect(find.text('開始步行導引'), findsNothing);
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
    expect(find.text('其他已過站點'), findsOneWidget);
    expect(find.text('預估位置'), findsOneWidget);
    expect(find.text('五峰國中'), findsNothing);
    final before = t.getCenter(find.text('我已下車'));
    await tap(t, '全部站序');
    expect(find.text('五峰國中'), findsOneWidget);
    await t.drag(find.byType(ListView).last, const Offset(0, -260));
    await t.pumpAndSettle();
    expect(t.getCenter(find.text('我已下車')), before);
    await tap(t, '我已下車');
    expect(find.text('確認抵達目的地'), findsOneWidget);
    final image = resizedAsset(
      const AssetImage('assets/mascot/station_master.png'),
    );
    final panel = find.ancestor(of: image, matching: find.byType(Stack)).first;
    final line = find.descendant(of: panel, matching: find.byType(Divider));
    expect(
      t.getRect(image).bottom - t.getRect(line).bottom,
      inInclusiveRange(4.0, 6.0),
    );
  });
}
