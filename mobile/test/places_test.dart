import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart';
import 'package:geocoding/geocoding.dart' as geo;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:maplibre_gl/maplibre_gl.dart' as maps;

import 'map_stub.dart';

import 'mascot_finder.dart';

void main() {
  setUp(stubMapView);

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f.first);
    await t.tap(f.first);
    await t.pumpAndSettle();
  }

  test('優先採用地標，門牌數字須搭配路名', () {
    expect(
      placemarkName(const geo.Placemark(name: '景安站', street: '景平路486號')),
      '景安站',
    );
    expect(
      placemarkName(
        const geo.Placemark(
          name: '486',
          locality: '中和區',
          thoroughfare: '景平路',
          subThoroughfare: '486',
        ),
      ),
      '中和區景平路486號',
    );
    expect(
      placemarkName(const geo.Placemark(name: '25.01000, 121.51111')),
      isNull,
    );
  });

  testWidgets('舊座標與收藏提醒一起改名，斷線仍可手動命名', (t) async {
    final home = place('地圖 · 25.04000, 121.50000', 25.04, 121.5);
    final work = place('地圖 · 25.03000, 121.56000', 25.03, 121.56);
    final key = pairKey(home, work);
    SharedPreferences.setMockInitialValues({
      '住家': jsonEncode(home),
      '公司': jsonEncode(work),
      'pairs': [key],
      'journeyPins': [
        jsonEncode({
          'key': key,
          'name': '上班',
          'days': [1],
          'id': 1,
          'leave': false,
        }),
      ],
    });
    final prefs = await SharedPreferences.getInstance();
    await t.pumpWidget(
      GreenWay(
        prefs: prefs,
        query: previewQuery,
        reverse: (lat, lng) async {
          if (lat == 25.04) return '景安站';
          throw StateError('offline');
        },
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('25.03000'), findsNothing);
    expect(jsonDecode(prefs.getString('住家')!)['label'], '景安站');
    await tap(t, find.text('我的'));
    final beforeEdit = prefs.getStringList('pairs')!.single;
    await tap(t, find.byTooltip('編輯常用地點 · 常用終點'));
    expect(find.text('建立接力'), findsOneWidget);
    await tap(t, find.byTooltip('編輯常用終點名稱'));
    await t.enterText(find.byType(TextFormField), '公司北門');
    await t.pumpAndSettle();
    await tap(t, find.text('儲存').hitTestable());
    expect(prefs.getStringList('pairs')!.single, beforeEdit);
    await tap(t, find.text('儲存'));
    final updated = prefs.getStringList('pairs')!.single;
    expect(readPair(updated).last, place('公司北門', 25.03, 121.56));
    expect(
      jsonDecode(prefs.getStringList('journeyPins')!.single)['key'],
      updated,
    );
    expect(jsonDecode(prefs.getString('公司')!), readPair(updated).last);
  });

  testWidgets('地圖停留後反查，先前位置的回覆不能蓋掉新地標', (t) async {
    final old = Completer<String?>();
    final calls = <double>[];
    await t.pumpWidget(
      GreenWay(
        query: previewQuery,
        reverse: (lat, lng) async {
          calls.add(lat);
          if (lat == 25.04) return old.future;
          return '景安站';
        },
      ),
    );
    await t.pumpAndSettle();
    await tap(t, find.text('規劃'));
    await tap(t, find.byTooltip('選擇終點'));
    await tap(
      t,
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('地圖選點'),
      ),
    );
    final map = t.widget<maps.MapLibreMap>(find.byType(maps.MapLibreMap));
    void move(double lat) {
      map.onCameraMove!(
        maps.CameraPosition(target: maps.LatLng(lat, 121.52), zoom: 15),
      );
      map.onCameraIdle!();
    }

    move(25.01);
    await t.pump(const Duration(milliseconds: 500));
    expect(calls, isEmpty);
    move(25.04);
    await t.pump(const Duration(milliseconds: 810));
    move(25.03);
    await t.pump(const Duration(milliseconds: 810));
    old.complete('原先地點');
    await t.pumpAndSettle();
    expect(calls, [25.04, 25.03]);
    expect(find.text('景安站'), findsOneWidget);
    expect(find.text('原先地點'), findsNothing);
  });

  testWidgets('地圖搜尋可預覽車站和地址，確認後才套用座標', (t) async {
    Json? last;
    await t.pumpWidget(
      GreenWay(
        search: (q) async => [
          place('測試公園', 25.05, 121.55),
          place('區外', 23, 120),
        ],
        query: (path, body) {
          last = body;
          return previewQuery(path, body);
        },
      ),
    );
    await t.pumpAndSettle();
    await tap(t, find.text('規劃'));
    await tap(t, find.byTooltip('選擇終點'));
    await tap(
      t,
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('地圖選點'),
      ),
    );
    await t.enterText(find.byType(TextField), '臺北101');
    await t.pump();
    await tap(t, find.widgetWithText(ListTile, '台北101／世貿').last);
    expect(find.text('台北101／世貿'), findsOneWidget);
    await t.enterText(find.byType(TextField), '公園');
    await t.pump();
    await tap(t, find.byTooltip('搜尋地址'));
    expect(find.text('區外'), findsNothing);
    await tap(t, find.text('測試公園'));
    expect(find.text('測試公園'), findsOneWidget);
    expect(last, isNull);
    await tap(t, find.byTooltip('編輯地點名稱'));
    await t.enterText(find.byType(TextFormField), '公園南門');
    await tap(t, find.text('儲存'));
    expect(find.text('公園南門'), findsOneWidget);
    await tap(t, find.text('確認此位置'));
    expect(last, isNull);
    await tap(t, find.text('搜尋路線'));
    expect(last!['destination']['lat'], 25.05);
    expect(last.toString(), isNot(contains('測試公園')));
  });

  testWidgets('永久拒絕定位可開設定，離線仍能從內建車站選點', (t) async {
    await t.pumpWidget(
      GreenWay(
        locate: () async => throw LocationIssue.blocked,
        search: (_) async => throw StateError('offline'),
        query: previewQuery,
      ),
    );
    await t.pumpAndSettle();
    await tap(t, find.text('規劃'));
    await tap(t, find.byTooltip('選擇起點'));
    await tap(t, find.text('目前位置'));
    expect(find.text('開啟設定'), findsOneWidget);
    await tap(
      t,
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('地圖選點'),
      ),
    );
    await t.enterText(find.byType(TextField), '101');
    await t.pump();
    await tap(t, find.byTooltip('搜尋地址'));
    await tap(t, find.widgetWithText(ListTile, '台北101／世貿').last);
    await tap(t, find.text('確認此位置'));
    expect(find.text('台北101／世貿'), findsOneWidget);
    expect(find.text('搜尋路線'), findsOneWidget);
  });
  testWidgets('拒絕定位仍可手選，起終點不重複', (t) async {
    Json? last;
    await t.pumpWidget(
      GreenWay(
        locate: () async => throw LocationIssue.denied,
        query: (path, b) async {
          last = b;
          return previewQuery(path, b);
        },
      ),
    );
    await t.pumpAndSettle();
    await tap(t, find.text('規劃'));
    await tap(t, find.byTooltip('選擇起點'));
    await tap(t, find.text('目前位置'));
    expect(find.textContaining('未授權'), findsOneWidget);
    await tap(
      t,
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('台北101／世貿'),
      ),
    );
    expect(last, isNull);
    await tap(t, find.text('搜尋路線'));
    expect(last!['destination']['label'], '臺北車站');
    expect(last!['origin']['label'], '台北101／世貿');
  });
  testWidgets('定位與地址先確認再查詢，不傳原始地址，手動收藏可還原', (t) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    Json? last;
    await t.pumpWidget(
      GreenWay(
        prefs: prefs,
        locate: () async => place('目前位置', 25.02, 121.45),
        reverse: (lat, lng) async => '定位測試',
        search: (q) async => [place(q, 25.05, 121.55)],
        query: (path, b) async {
          last = b;
          return previewQuery(path, b);
        },
      ),
    );
    await t.pumpAndSettle();
    await tap(t, find.text('規劃'));
    await tap(t, find.byTooltip('選擇起點'));
    await tap(t, find.text('目前位置'));
    expect(last, isNull);
    await tap(t, find.text('定位測試'));
    await tap(t, find.byTooltip('選擇終點'));
    await t.enterText(find.byType(TextField), '測試地址');
    await t.pump();
    await tap(t, find.byTooltip('搜尋地址'));
    await tap(t, find.widgetWithText(ListTile, '測試地址'));
    expect(last, isNull);
    await tap(t, find.text('搜尋路線'));
    expect(last!['origin']['lng'], 121.45);
    expect(last!['destination']['lat'], 25.05);
    expect(last.toString(), isNot(contains('測試地址')));
    expect(prefs.getStringList('pairs'), isNull);
    await tap(t, find.byTooltip('修改搜尋條件'));
    await tap(t, find.byTooltip('收藏起訖點'));
    expect(
      readPair(prefs.getStringList('pairs')!.single).last['label'],
      '測試地址',
    );
    await tap(t, find.byTooltip('交換起訖點'));
    expect(last!['origin']['lng'], 121.45);
    await tap(t, find.text('搜尋路線'));
    expect(last!['origin']['lat'], 25.05);
  });
  testWidgets('住家、公司設定與回家捷徑', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    Json? requested;
    await t.pumpWidget(
      GreenWay(
        query: (path, body) {
          requested = body;
          return previewQuery(path, body);
        },
      ),
    );
    await t.pumpAndSettle();
    const mark = AssetImage('assets/mascot/station_master.png');
    expect(resizedAsset(mark), findsOneWidget);
    expect(
      resizedAsset(const AssetImage('assets/mascot/app_icon.png')),
      findsOneWidget,
    );
    expect(find.byType(Image), findsNWidgets(2));
    await tap(t, find.byTooltip('什麼是接力？'));
    expect(find.text('接得上'), findsOneWidget);
    expect(resizedAsset(mark), findsOneWidget);
    await tap(t, find.byType(BackButton));
    await tap(t, find.text('找出我的接力'));
    for (final name in ['住家', '公司']) {
      expect(find.text(name == '住家' ? '選擇起點' : '選擇終點'), findsOneWidget);
      await tap(t, find.text(name == '住家' ? '西門' : '南京復興'));
    }
    expect(find.textContaining('西門 → 南京復興'), findsOneWidget);
    expect(find.text('開始導引'), findsOneWidget);
    await tap(t, find.text('返程'));
    expect(requested!['origin']['label'], '南京復興');
    expect(requested!['destination']['label'], '西門');
    expect(find.textContaining('南京復興 → 西門'), findsOneWidget);
    await tap(t, find.text('常用行程'));
    await tap(t, find.text('其他路線'));
    await tap(t, find.textContaining('抵達 · 公車'));
    expect(find.textContaining('全程 31 分'), findsOneWidget);
    await tap(t, find.text('其他路線'));
    await tap(t, find.text('查看其他班次'));
    expect(find.text('南京復興'), findsWidgets);
    await tap(t, find.text('我的'));
    await tap(t, find.byTooltip('前往南京復興'));
    expect(find.text('南京復興'), findsWidgets);
    await tap(t, find.text('我的'));
    await tap(t, find.byTooltip('前往西門'));
    expect(find.text('西門'), findsWidgets);
  });
  testWidgets('換一班依路線方向分組，展開可選其他站牌', (t) async {
    SharedPreferences.setMockInitialValues({
      '住家': jsonEncode(place('測試住家', 25.04, 121.50)),
      '公司': jsonEncode(place('測試公司', 25.03, 121.56)),
    });
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now().toUtc();
    Json bus(String stop, int eta, {String direction = '臺北車站', int? arrival}) =>
        {
          'badgeType': 'BUS_DIRECT',
          'routeTitle': '公車 648 · 往$direction',
          'boardingStop': {'name': stop, 'walkMinutes': 4},
          'catchability': {
            'etaSeconds': eta * 60,
            'updatedAt': now.toIso8601String(),
          },
          if (arrival != null)
            'arrival': now.add(Duration(minutes: arrival)).toIso8601String(),
        };
    await t.pumpWidget(
      GreenWay(
        prefs: prefs,
        query: (_, body) async => {
          'source': 'Demo',
          'candidates': [
            bus('甲站', 2, arrival: 15),
            bus('乙站', 9, arrival: 30),
            bus('丙站', 12, arrival: 25),
            bus('丁站', 10, direction: '新店'),
          ],
        },
      ),
    );
    await t.pumpAndSettle();
    await tap(t, find.text('其他路線'));
    expect(find.textContaining('丙站 · 預估'), findsOneWidget);
    expect(find.textContaining('丁站 · 預估'), findsOneWidget);
    expect(find.textContaining('乙站 · 預估'), findsNothing);
    await tap(t, find.byTooltip('展開其他站牌與班次'));
    expect(find.textContaining('甲站 · 預估'), findsOneWidget);
    await tap(t, find.textContaining('乙站 · 預估'));
    expect(find.text('乙站'), findsWidgets);
  });
  testWidgets('接力首頁依查詢結果排列三段交通、步行及抵達時間', (t) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    SharedPreferences.setMockInitialValues({
      '住家': jsonEncode(place('測試住家', 25.04, 121.50)),
      '公司': jsonEncode(place('測試公司', 25.03, 121.56)),
    });
    final prefs = await SharedPreferences.getInstance();
    final start = DateTime.now().toUtc().add(const Duration(minutes: 1));
    String at(int minutes) =>
        start.add(Duration(minutes: minutes)).toIso8601String();
    Json leg(
      String mode,
      String name,
      String from,
      String to,
      int depart,
      int arrive,
    ) => {
      'mode': mode,
      'name': name,
      'from': from,
      'to': to,
      'depart': at(depart),
      'arrive': at(arrive),
      'waypoints': [
        {'name': from},
        {'name': to},
      ],
    };

    await t.pumpWidget(
      GreenWay(
        prefs: prefs,
        query: (path, body) async {
          expect(path, 'journey/realtime-board');
          return {
            'source': 'Tdx',
            'candidates': [
              {
                'badgeType': 'MAAS',
                'routeTitle': '三段接力',
                'departure': at(0),
                'arrival': at(37),
                'totalDurationMinutes': 37,
                'legs': [
                  leg('WALK', '步行', '住家', '候車站', 0, 2),
                  leg('BUS', '測試公車', '候車站', '下車站', 6, 12),
                  leg('WALK', '步行', '下車站', '上車月臺', 12, 14),
                  leg('TRA', '測試臺鐵', '上車月臺', '轉乘站', 18, 24),
                  leg('METRO', '測試捷運', '轉乘站', '捷運出口', 28, 34),
                  leg('WALK', '步行', '捷運出口', '公司', 34, 37),
                ],
                'legChecks': [
                  {'legIndex': 3, 'status': 'CHECKED', 'trainNo': '4201'},
                ],
              },
            ],
          };
        },
      ),
    );
    await t.pumpAndSettle();
    expect(
      find.text('${taipei(at(37))} 抵達', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('3 段都接得上'), findsOneWidget);
    expect(find.text('接得上 · 緩衝 4 分'), findsNWidgets(2));
    expect(find.text('測試臺鐵 4201'), findsOneWidget);
    await t.ensureVisible(find.text('開始導引'));
    expect(find.text('共 37 分'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('公車接力依站牌分組、續查五班、保留手選與重新定位', (t) async {
    t.view.physicalSize = const Size(390, 1500);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({
      '住家': jsonEncode(place('住家', 25.04, 121.50)),
      '公司': jsonEncode(place('公司', 25.03, 121.56)),
    });
    final prefs = await SharedPreferences.getInstance();
    final start = DateTime.now().toUtc().add(const Duration(seconds: 30));
    String at(int minutes) =>
        start.add(Duration(minutes: minutes)).toIso8601String();
    Json plan(int minute) => {
      'routeTitle': '綠3',
      'departure': at(minute - 2),
      'arrival': at(minute + 12),
      'totalDurationMinutes': 14,
      'legs': [
        {
          'mode': 'WALK',
          'depart': at(minute - 2),
          'arrive': at(minute),
          'meters': 150,
        },
        {
          'mode': 'BUS',
          'name': '綠3',
          'headsign': '區公所',
          'from': '中興路一段',
          'to': '公司',
          'depart': at(minute),
          'arrive': at(minute + 12),
          'waypoints': [
            {
              'name': '中興路一段',
              'lat': minute == 11 ? 25.041 : 25.042,
              'lng': 121.50,
            },
            {'name': '公司', 'lat': 25.03, 'lng': 121.56},
          ],
        },
      ],
    };
    var initial = 0;
    Json? last;
    await t.pumpWidget(
      GreenWay(
        prefs: prefs,
        locate: () async => place('定位點', 25.042, 121.50),
        query: (path, body) async {
          last = body!;
          final cursor = DateTime.tryParse(body['depart'] ?? '');
          if (cursor == null) initial++;
          final minute = [3, 7, 11, 15, 19]
              .where(
                (m) =>
                    cursor == null || DateTime.parse(at(m - 2)).isAfter(cursor),
              )
              .firstOrNull;
          return {
            'source': 'Tdx',
            'maasStatus': 'OK',
            'candidates': [if (minute != null) plan(minute)],
          };
        },
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('綠3 往區公所'), findsOneWidget);
    expect(last!['depart'], isNull);
    await tap(t, find.text('查詢後續班次'));
    expect(find.text('綠3 往區公所'), findsNWidgets(3));
    expect(find.byTooltip('步行地圖與導航'), findsNWidgets(2));
    expect(
      find.text('${taipei(at(19))} 抵達', findRichText: true),
      findsOneWidget,
    );
    await tap(t, find.text('更多班次'));
    expect(find.text('綠3 往區公所'), findsNWidgets(5));
    await tap(t, find.text('預留 2 分'));
    await tap(t, find.text('趕時間 · 0 分'));
    expect(prefs.getInt('relayReserve'), 0);
    expect(
      find.text('${taipei(at(15))} 抵達', findRichText: true),
      findsOneWidget,
    );
    await tap(t, find.text('綠3 往區公所').last);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump(const Duration(seconds: 31));
    await t.pumpAndSettle();
    expect(initial, 2);
    expect(find.textContaining('已選 · 表定'), findsOneWidget);
    await tap(t, find.byTooltip('從目前位置出發'));
    expect(last!['origin']['lat'], 25.042);
    await tap(t, find.text('返程'));
    expect(last!['destination']['lat'], 25.04);
    expect(t.takeException(), isNull);
  });

  testWidgets('斷網重開仍可看收藏站序，取消最後一站移除快取', (t) async {
    final stop = jsonEncode({
      'route': 'Taipei/307',
      'direction': 0,
      'pattern': '主線',
      'uid': 'b',
      'name': '臺北車站',
    });
    SharedPreferences.setMockInitialValues({
      'stops': [stop],
    });
    final prefs = await SharedPreferences.getInstance();
    await saveStopSequence(prefs, jsonDecode(stop), {
      'source': 'Tdx',
      'stops': [
        {
          'direction': 0,
          'seq': 2,
          'pattern': '主線',
          'stopUid': 'b',
          'name': '臺北車站',
          'etaSeconds': 120,
        },
        {
          'direction': 0,
          'seq': 1,
          'pattern': '主線',
          'stopUid': 'a',
          'name': '西門',
        },
        {
          'direction': 1,
          'seq': 1,
          'pattern': '主線',
          'stopUid': 'c',
          'name': '反向',
        },
        {
          'direction': 0,
          'seq': 2,
          'pattern': '支線',
          'stopUid': 'd',
          'name': '另一支線',
        },
      ],
    });
    await prefs.reload();
    final rows = readStopSequence(prefs, jsonDecode(stop))!['rows'] as List;
    expect(rows.map((r) => r['name']), ['西門', '臺北車站']);
    expect(rows.last.containsKey('etaSeconds'), isFalse);
    await t.pumpWidget(
      GreenWay(
        prefs: prefs,
        query: (path, body) async => throw Exception('offline'),
      ),
    );
    await t.pumpAndSettle();
    await tap(t, find.text('我的'));
    await t.scrollUntilVisible(
      find.text('我的收藏'),
      160,
      scrollable: find.byType(Scrollable).first,
    );
    await tap(t, find.text('我的收藏'));
    await tap(t, find.byTooltip('離線站序'));
    expect(find.textContaining('西門 → 臺北車站'), findsOneWidget);
    await t.tap(find.byTooltip('返回'));
    await t.pumpAndSettle();
    await tap(t, find.byTooltip('移除站牌'));
    expect(readStopSequence(prefs, jsonDecode(stop)), isNull);
  });
  testWidgets('站牌搜尋、無結果及收藏回看', (t) async {
    await t.pumpWidget(const GreenWay(query: previewQuery));
    await t.pumpAndSettle();
    await tap(t, find.text('即時'));
    await tap(t, find.widgetWithText(ActionChip, '公車'));
    await tap(t, find.byTooltip('搜尋此方向站牌'));
    await t.enterText(find.byType(TextField), '找不到');
    await t.pumpAndSettle();
    expect(find.textContaining('查無站點'), findsOneWidget);
    await t.enterText(find.byType(TextField), '台北');
    await t.pumpAndSettle();
    await tap(t, find.byTooltip('收藏站牌'));
    await tap(t, find.text('我的'));
    await t.scrollUntilVisible(
      find.text('我的收藏'),
      160,
      scrollable: find.byType(Scrollable).first,
    );
    await tap(t, find.text('我的收藏'));
    await tap(t, find.text('307 · 臺北車站'));
    expect(find.byTooltip('移除站牌'), findsOneWidget);
    expect(find.text('西門'), findsNothing);
  });
  testWidgets('舊搜尋回應不能覆蓋新輸入，區外地址不套用', (t) async {
    final old = Completer<List<Json>>();
    await t.pumpWidget(
      GreenWay(
        query: previewQuery,
        search: (q) async => q == '舊查詢' ? old.future : [place(q, 23, 120)],
      ),
    );
    await t.pumpAndSettle();
    await tap(t, find.text('規劃'));
    await tap(t, find.byTooltip('選擇終點'));
    await t.enterText(find.byType(TextField), '舊查詢');
    await t.pump();
    await t.tap(find.byTooltip('搜尋地址'));
    await t.pump();
    await t.enterText(find.byType(TextField), '新查詢');
    await t.pump();
    await tap(t, find.byTooltip('搜尋地址'));
    old.complete([place('舊結果', 25.01, 121.42)]);
    await t.pumpAndSettle();
    expect(find.text('舊結果'), findsNothing);
    expect(find.textContaining('目前支援雙北周邊'), findsOneWidget);
    await t.tap(find.text('關閉'));
    await t.pumpAndSettle();
    expect(find.text('台北101／世貿'), findsWidgets);
  });
  test('服務範圍及舊版收藏', () {
    expect(inRegion(place('區外', 23, 120)), isFalse);
    expect(readPair('0-1').first['label'], '臺北車站');
  });
}
