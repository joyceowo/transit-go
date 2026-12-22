import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('同班臺鐵晚點只延後轉乘，已下車或資料過期時不套用', () {
    final now = DateTime.utc(2026, 12, 15);
    final live = {
      'incomingArrival': now.add(const Duration(minutes: 5)).toIso8601String(),
      'incomingObservedAt': now.toIso8601String(),
    };
    expect(remainingToTransfer(120, live, now, onboard: true), 300);
    expect(remainingToTransfer(0, live, now, onboard: true), 300);
    expect(remainingToTransfer(0, live, now, onboard: false), 0);
    expect(remainingToTransfer(400, live, now, onboard: true), 400);
    expect(
      remainingToTransfer(
        120,
        live,
        now.add(const Duration(seconds: 91)),
        onboard: true,
      ),
      120,
    );
  });
  test('步道保留中間轉折、道路名稱，拒絕偏離端點', () {
    final a = place('甲', 25.04, 121.51), b = place('乙', 25.041, 121.511);
    final response = <String, dynamic>{
      'code': 'Ok',
      'routes': [
        {
          'geometry': {
            'coordinates': [
              [121.51, 25.04],
              [121.511, 25.04],
              [121.511, 25.041],
            ],
          },
          'distance': 215.2,
          'duration': 183,
          'legs': [
            {
              'steps': [
                {
                  'name': '站前路',
                  'distance': 110,
                  'maneuver': {'type': 'depart'},
                },
              ],
            },
          ],
        },
      ],
    };
    final path = parseFootRoute(response, a, b);
    expect(path['points'], hasLength(3));
    expect(path['minutes'], 4);
    expect(path['steps'].first, contains('站前路'));
    expect(
      () => parseFootRoute(response, a, place('遠', 25.06, 121.58)),
      throwsFormatException,
    );
  });
  test('以中途站時刻提前提醒，缺時刻以段長推算', () {
    final l = <String, dynamic>{
      'depart': '2026-12-10T07:00:00+08:00',
      'arrive': '2026-12-10T07:10:00+08:00',
      'waypoints': <Json>[
        {},
        {},
        {'scheduled': '2026-12-10T07:08:00+08:00'},
        {},
      ],
    };
    expect(rideOffsets(l), [0, 200, 480, 600]);
    expect(rideWarning(rideOffsets(l)), 480);
    expect(rideWarning([0, 220]), 130);
    expect(rideWarning([]), -1);
  });
  test('GPS 只向前比對，低精度不進站', () {
    final stops = [
      place('甲', 25.04, 121.51),
      place('乙', 25.05, 121.51),
      place('丙', 25.06, 121.51),
    ];
    expect(nearestRideStop(stops, 0, 25.05, 121.51, 10), 1);
    expect(nearestRideStop(stops, 0, 25.05, 121.51, 180), 0);
    expect(nearestRideStop(stops, 1, 25.04, 121.51, 10), 1);
  });
  testWidgets('錯過轉乘自動查詢，採用後保留已乘車段與原目的地', (t) async {
    t.view.physicalSize = const Size(390, 860);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final now = DateTime.now().toUtc();
    final start = place('起站', 25.013, 121.461);
    final next = place('轉乘站', 25.014, 121.465);
    final goal = place('終點', 25.025, 121.50);
    Json leg(String name, Json a, Json b, int minutes) => {
      'mode': 'BUS',
      'name': name,
      'depart': now.add(Duration(minutes: minutes)).toIso8601String(),
      'arrive': now.add(Duration(minutes: minutes + 20)).toIso8601String(),
      'waypoints': [a, b],
    };
    final first = leg('前段', start, next, -25);
    final missed = leg('307', next, goal, -1);
    final replacement = leg('235', next, goal, 8);
    final cases = <Json>[];
    SharedPreferences.setMockInitialValues({
      'activeRide': jsonEncode({
        'version': 1,
        'savedAt': now.toIso8601String(),
        'legs': [first, missed],
        'demo': false,
        'part': 1,
        'index': 0,
        'token': 'transfer-test',
        'source': '手動',
        'onboard': false,
        'walking': false,
        'notifications': false,
        'warned': false,
        'gps': false,
        'modes': ['BUS'],
      }),
    });
    final prefs = await SharedPreferences.getInstance();
    await t.pumpWidget(
      GreenWay(
        prefs: prefs,
        query: (path, body) async {
          if (path != 'journey/transfer') return previewQuery(path, body);
          cases.add(body!);
          final old = body['connection']['name'] == '307';
          return {
            'source': 'Tdx',
            'assessment': {
              'basis': 'SCHEDULE',
              'status': old ? 'MISSED' : 'CATCHABLE',
            },
            'alternativesStatus': old ? 'OK' : 'NOT_NEEDED',
            'candidates': [
              if (old)
                {
                  'routeTitle': '235',
                  'departure': replacement['depart'],
                  'arrival': replacement['arrive'],
                  'legs': [replacement],
                },
            ],
          };
        },
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('趕不上原班次'), findsOneWidget);
    expect(find.text('235'), findsOneWidget);
    expect(cases.first['origin']['label'], '轉乘站');
    expect(cases.first['destination']['label'], '終點');
    expect(cases.first['modes'], ['BUS']);
    await t.tap(find.text('採用'));
    await t.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp(r'第 2 / 2 段 · 235')), findsOneWidget);
    final saved = decodeRide(prefs.getString('activeRide')!, DateTime.now())!;
    expect(saved['legs'].map((l) => l['name']).toList(), ['前段', '235']);
  });
  testWidgets('無通知權限仍可前一站提醒、轉乘、下車及確認抵達', (t) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(const GreenWay(query: previewQuery));
    await t.pumpAndSettle();
    Future<void> tap(String text) async {
      final f = find.text(text).first;
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pumpAndSettle();
    }

    await tap('規劃');
    await tap('搜尋路線');
    await tap('轉乘示範 · 公車 → 捷運');
    await tap('開始導引');
    await tap('已上車，開始提醒');
    await tap('下一站');
    expect(find.text('轉乘通知'), findsOneWidget);
    expect(find.textContaining('預估剩 4 分'), findsOneWidget);
    expect(find.text('推估時間'), findsOneWidget);
    expect(find.text('接下來'), findsOneWidget);
    expect(find.textContaining('未啟用系統通知'), findsOneWidget);
    await tap('已下車，前往轉乘');
    await tap('已上車，開始提醒');
    for (int i = 0; i < 3; i++) {
      await tap('下一站');
    }
    expect(find.text('下車提醒'), findsOneWidget);
    await tap('我已下車');
    await tap('確認抵達目的地');
    expect(find.text('已抵達目的地'), findsOneWidget);
    await tap('返回首頁');
    expect(find.text('找出我的接力'), findsOneWidget);
  });
}
