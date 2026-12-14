import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import 'map_stub.dart';

void main() {
  setUp(stubMapView);

  Future<void> open(WidgetTester t, Finder f) async {
    await t.ensureVisible(f.first);
    await t.pumpAndSettle();
    await t.tap(f.first);
    await t.pumpAndSettle();
  }

  Future<void> start(WidgetTester t, {Query query = previewQuery}) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(GreenWay(query: query));
    await t.pumpAndSettle();
    await open(t, find.text('規劃'));
    await open(t, find.text('搜尋路線'));
    await open(t, find.text('捷運示範線'));
  }

  testWidgets('正式行程在步行地圖下方保留 Google 導航', (t) async {
    await start(
      t,
      query: (path, body) async {
        final result = await previewQuery(path, body);
        for (final row in result['candidates'] ?? []) {
          row['demo'] = false;
        }
        return {...result, 'source': 'Tdx'};
      },
    );
    await open(t, find.textContaining('步行').first);
    expect(find.byType(MapLibreMap), findsOneWidget);
    expect(find.text('開啟 Google 地圖步行導航'), findsOneWidget);
  });

  testWidgets('分段步行、乘車站序與下車後步行', (t) async {
    await start(t);
    expect(find.text('路線總覽'), findsOneWidget);
    await open(t, find.textContaining('步行').first);
    expect(find.text('步行地圖'), findsOneWidget);
    expect(find.textContaining('Google'), findsNothing);
    final map = t.widget<MapLibreMap>(find.byType(MapLibreMap));
    expect(map.styleString, contains('line-dasharray'));
    await t.pageBack();
    await t.pumpAndSettle();
    await open(t, find.textContaining('7 站'));
    expect(find.text('中正紀念堂'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    await open(t, find.textContaining('250 m'));
    expect(find.text('步行地圖'), findsOneWidget);
  });
  testWidgets('電梯出口與動線不保證即時狀態', (t) async {
    await start(t);
    await open(t, find.text('出口與電梯'));
    expect(find.textContaining('M2、M4'), findsOneWidget);
    await open(t, find.text('無障礙動線'));
    expect(find.textContaining('未驗證全程'), findsOneWidget);
  });
  testWidgets('直達站序與步行估算', (t) async {
    await t.pumpWidget(const GreenWay(query: previewQuery));
    await t.pumpAndSettle();
    await open(t, find.text('規劃'));
    await open(t, find.text('搜尋路線'));
    await t.scrollUntilVisible(
      find.text('逐站詳情與步行導引'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await open(t, find.text('逐站詳情與步行導引'));
    expect(find.text('中途站示範'), findsOneWidget);
    await open(t, find.text('前往上車站'));
    expect(find.textContaining('直線估算'), findsOneWidget);
  });
}
