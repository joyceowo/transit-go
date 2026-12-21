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

  Future<void> start(
    WidgetTester t, {
    Query query = previewQuery,
    String title = '捷運示範線',
  }) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(GreenWay(query: query));
    await t.pumpAndSettle();
    await open(t, find.text('規劃'));
    await open(t, find.text('搜尋路線'));
    if (find.text(title).evaluate().isEmpty) {
      await t.scrollUntilVisible(
        find.text(title),
        200,
        scrollable: find.byType(Scrollable).first,
      );
    }
    await open(t, find.text(title));
  }

  testWidgets('七張至華山示範顯示五段、完整站序與古亭轉乘圖', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(const GreenWay(query: previewQuery));
    await t.pumpAndSettle();
    await open(t, find.text('規劃'));
    await open(t, find.text('分步地圖示範 · 七張 → 華山'));
    expect(find.text('32 分鐘'), findsOneWidget);
    expect(find.textContaining('步行共 620 m'), findsOneWidget);
    expect(find.text('步行到華山文創園區').hitTestable(), findsOneWidget);
    await open(t, find.text('松山新店線'));
    expect(find.text('台電大樓'), findsOneWidget);
    expect(find.text('08:32 下車'), findsOneWidget);
    await open(t, find.text('下一步'));
    expect(find.byKey(const ValueKey('transferDiagram')), findsOneWidget);
    expect(find.text('古亭站內轉乘'), findsOneWidget);
    expect(find.text('等候中和新蘆線'), findsOneWidget);
    expect(find.text('下一段至忠孝新生'), findsOneWidget);
    await open(t, find.text('下一步'));
    expect(find.text('東門'), findsOneWidget);
    await open(t, find.text('下一步'));
    await open(t, find.text('回到總覽'));
    expect(find.text('開始分步導引'), findsOneWidget);
  });

  testWidgets('全程、步行與乘車站序可相互切換，地圖淡化其他路段', (t) async {
    await start(t);
    await open(t, find.byTooltip('路線總覽'));
    String style() =>
        t.widget<MapLibreMap>(find.byType(MapLibreMap)).styleString;
    expect(style(), contains('#E4002B'));
    expect(find.textContaining('另候車 3 分'), findsOneWidget);
    await open(t, find.text('開始分步導引'));
    expect(find.textContaining('第 1 / 3 步'), findsOneWidget);
    expect(find.text('查看步行導引'), findsOneWidget);
    await open(t, find.text('下一步'));
    expect(find.text('中正紀念堂'), findsOneWidget);
    expect(style(), contains('"line-opacity":0.18'));
    await open(t, find.text('下一步'));
    expect(find.textContaining('第 3 / 3 步'), findsOneWidget);
    await open(t, find.text('上一步'));
    await open(t, find.text('顯示全程'));
    expect(style(), isNot(contains('"line-opacity":0.18')));
    await open(t, find.text('捷運示範線'));
    expect(find.textContaining('第 2 / 3 步'), findsOneWidget);
  });

  testWidgets('相鄰乘車段以班次間隔顯示轉乘時間', (t) async {
    await start(t, title: '轉乘示範 · 公車 → 捷運');
    expect(find.byTooltip('路線總覽').hitTestable(), findsOneWidget);
    await open(t, find.byTooltip('路線總覽'));
    await open(t, find.text('東門轉乘'));
    expect(find.textContaining('第 3 / 5 步'), findsOneWidget);
    expect(find.text('轉乘時間含候車'), findsOneWidget);
    expect(find.text('淡水信義線'), findsOneWidget);
    expect(find.text('查看步行導引'), findsNothing);
  });

  testWidgets('站內轉乘保留下一班車和候車時間', (t) async {
    await start(t, title: '三段接力示範 · 公車 → 臺鐵 → 捷運');
    await open(t, find.byTooltip('路線總覽'));
    await open(t, find.text('松山車站轉乘'));
    expect(find.textContaining('210 m · 另候車 3 分'), findsOneWidget);
    expect(find.text('區間車 1142'), findsOneWidget);
    expect(find.text('查看步行導引'), findsNothing);
  });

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
    expect(find.byTooltip('路線總覽'), findsOneWidget);
    await open(t, find.textContaining('步行').first);
    expect(find.text('步行地圖'), findsOneWidget);
    expect(find.textContaining('Google'), findsNothing);
    final map = t.widget<MapLibreMap>(find.byType(MapLibreMap));
    expect(map.styleString, contains('line-dasharray'));
    await t.tap(find.byTooltip('返回'));
    await t.pumpAndSettle();
    await open(t, find.textContaining('7 站'));
    expect(find.text('中正紀念堂'), findsOneWidget);
    await t.tap(find.byTooltip('返回'));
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
      find.text('查看沿途站點 ›'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await open(t, find.text('查看沿途站點 ›'));
    expect(find.text('預估進站'), findsOneWidget);
    expect(find.text('中途站示範'), findsNothing);
    await open(t, find.text('展開站序'));
    expect(find.text('中途站示範'), findsOneWidget);
    await open(t, find.text('開始步行導引'));
    expect(find.textContaining('直線估算'), findsOneWidget);
  });
}
