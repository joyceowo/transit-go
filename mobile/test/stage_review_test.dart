import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart';

import 'package:maplibre_gl/maplibre_gl.dart';
import 'map_stub.dart';

void main() {
  setUp(stubMapView);
  test('公車分段投影保留彎折，排除反向、區外與重複繞行', () {
    Json pt(double x, double y) => {'lng': 121 + x, 'lat': 25 + y};
    final shape = [pt(0, 0), pt(.01, 0), pt(.01, .01)];
    final from = pt(.005, .0001), to = pt(.0101, .006);
    final part = busSegment(shape, [from, to]);
    expect(part.length, 3);
    expect(part.first['lng'], closeTo(121.005, .00001));
    expect(part[1], shape[1]);
    expect(part.last['lat'], closeTo(25.006, .00001));
    expect(busSegment(shape, [to, from]), isEmpty);
    expect(busSegment(shape, [pt(.3, 0), to]), isEmpty);
    expect(busSegment([...shape, ...shape], [from, to]), isEmpty);
  });
  testWidgets('Android 重建規劃頁保留自選終點，離開頁面後清除草稿', (t) async {
    await t.pumpWidget(
      RootRestorationScope(
        restorationId: 'greenway',
        child: GreenWay(
          query: previewQuery,
          search: (_) async => [place('復原測試公園', 25.05, 121.55)],
        ),
      ),
    );
    await t.pumpAndSettle();
    Future<void> tap(Finder f) async {
      await t.ensureVisible(f.first);
      await t.tap(f.first);
      await t.pumpAndSettle();
    }

    await tap(find.text('規劃'));
    await tap(find.byTooltip('選擇終點'));
    await tap(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('地圖選點'),
      ),
    );
    await t.enterText(find.byType(TextField), '公園');
    await t.pump();
    await tap(find.byTooltip('搜尋地址'));
    await tap(find.text('復原測試公園'));
    await tap(find.text('確認此位置'));
    await t.restartAndRestore();
    await t.pumpAndSettle();
    expect(find.text('復原測試公園'), findsOneWidget);
    await tap(find.text('路線'));
    await t.restartAndRestore();
    await t.pumpAndSettle();
    expect(find.text('復原測試公園'), findsNothing);
    expect(
      t.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      0,
    );
  });
  test('各線圖涵蓋全部捷運、輕軌與臺鐵站序，相鄰站雙向可達', () {
    final stations = railLines.values.expand((s) => s).toSet();
    expect(stations.containsAll(metroStations.keys), isTrue);
    expect(railLayout.keys.toSet(), stations);
    expect(stations.containsAll(['老街溪', '崁頂', '淡水漁人碼頭', '雙城', '浮洲']), isTrue);
    for (final line in railLines.values) {
      for (var i = 1; i < line.length; i++) {
        for (final (a, b) in [(line[i - 1], line[i]), (line[i], line[i - 1])]) {
          expect(regionalRoute(a, b).single.stops, [a, b]);
        }
      }
    }
  });
  testWidgets('站序圖跨線選站，保留起點，支援站碼及臺台異體', (t) async {
    await t.pumpWidget(const GreenWay(query: previewQuery));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(NavigationDestination, '路線'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('路網工具'));
    await t.pumpAndSettle();
    await t.tap(find.text('各線完整站序'));
    await t.pumpAndSettle();
    await t.tap(find.text('全站圖'));
    await t.pumpAndSettle();
    final canvas = find.bySemanticsLabel('可縮放全站路網圖');
    final rect = t.getRect(canvas);
    final scale = (rect.width / 865).clamp(0.0, rect.height / 755);
    await t.tapAt(
      rect.center + (railLayout['老街溪']! - const Offset(432.5, 377.5)) * scale,
    );
    await t.pumpAndSettle();
    expect(find.textContaining('老街溪'), findsOneWidget);
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '臺北車站');
    await t.pumpAndSettle();
    await t.tap(find.text('台北車站'));
    await t.pumpAndSettle();
    expect(find.text('起站 · 台北車站'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'a22');
    await t.pumpAndSettle();
    await t.tap(find.text('老街溪'));
    await t.pumpAndSettle();
    expect(find.text('起站\n台北車站'), findsOneWidget);
    expect(find.text('迄站\n老街溪'), findsOneWidget);
  });
  testWidgets('跨路線站名搜尋拒絕舊回應，選擇同路線第二次經過的站位', (t) async {
    final old = Completer<Json>();
    final paths = <String>[];
    await t.pumpWidget(
      GreenWay(
        query: (path, body) async {
          paths.add(path);
          if (path.contains('/shape?')) {
            return {
              'source': 'Tdx',
              'coordinates': [
                [121.5, 25.0],
                [121.523456, 25.05],
                [121.6, 25.1],
              ],
            };
          }
          if (path == 'official/directory/BUS') {
            return {
              'updatedAt': DateTime.now().toIso8601String(),
              'rows': [
                {'id': 'Taipei/307', 'name': '307'},
              ],
            };
          }
          if (path == 'stops/search?q=${Uri.encodeQueryComponent("西門")}') {
            return old.future;
          }
          if (path.startsWith('stops/search?')) {
            return {
              'total': 1,
              'partial': true,
              'rows': [
                {
                  'id': 'NewTaipei/環線',
                  'name': '環線',
                  'stopName': '臺北車站',
                  'uid': 'X',
                  'direction': 1,
                  'pattern': 'P',
                  'seq': 8,
                  'directionHint': '往板橋',
                },
              ],
            };
          }
          return {
            'source': 'Tdx',
            'stops': [
              for (final seq in [1, 8])
                <String, dynamic>{
                  'name': '臺北車站',
                  'stopUid': 'X',
                  'lat': seq == 1 ? 25.0 : 25.1,
                  'lng': seq == 1 ? 121.5 : 121.6,
                  'direction': 1,
                  'seq': seq,
                  'pattern': 'P',
                  'directionHint': '往板橋',
                  'status': 'OK',
                  'etaSeconds': 120,
                },
            ],
          };
        },
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(NavigationDestination, '路線'));
    await t.pumpAndSettle();
    await t.tap(find.text('公車'));
    await t.pumpAndSettle();
    await t.tap(find.text('跨路線找站牌'));
    await t.pumpAndSettle();
    final searchField = find.ancestor(
      of: find.byTooltip('查詢站牌'),
      matching: find.byType(TextField),
    );
    await t.enterText(searchField, '西門');
    await t.tap(find.byTooltip('查詢站牌'));
    await t.pump();
    await t.enterText(searchField, '台北車站');
    await t.pump();
    await t.tap(find.byTooltip('查詢站牌'));
    await t.pumpAndSettle();
    old.complete({'total': 0, 'rows': []});
    await t.pumpAndSettle();
    expect(find.textContaining('部分縣市'), findsOneWidget);
    expect(find.textContaining('環線'), findsOneWidget);
    await t.tap(find.text('臺北車站').first);
    await t.pumpAndSettle();
    expect(paths.last, 'bus/NewTaipei/${Uri.encodeComponent("環線")}');
    expect(find.text('8 · 往板橋'), findsOneWidget);
    expect(find.text('1 · 往板橋'), findsNothing);
    await t.ensureVisible(find.text('公車路線圖'));
    await t.tap(find.text('公車路線圖'));
    await t.pumpAndSettle();
    expect(
      paths.last,
      'bus/NewTaipei/${Uri.encodeComponent("環線")}/shape?direction=1&pattern=P',
    );
    expect(
      t.widget<MapLibreMap>(find.byType(MapLibreMap)).styleString,
      contains('121.523456'),
    );
  });
}
