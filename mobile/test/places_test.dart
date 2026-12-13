import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f.first);
    await t.tap(f.first);
    await t.pumpAndSettle();
  }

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
    await tap(t, find.text('台北101／世貿'));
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
        locate: () async => place('定位測試', 25.02, 121.45),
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
    expect(last!['origin']['lat'], 25.0458);
    await tap(t, find.text('定位測試'));
    await tap(t, find.byTooltip('選擇終點'));
    await t.enterText(find.byType(TextField), '測試地址');
    await t.pump();
    await tap(t, find.byTooltip('搜尋地址'));
    await tap(t, find.text('測試地址').last);
    expect(last!['origin']['lng'], 121.45);
    expect(last!['destination']['lat'], 25.05);
    expect(last.toString(), isNot(contains('測試地址')));
    expect(prefs.getStringList('pairs'), isNull);
    await tap(t, find.byTooltip('收藏起訖點'));
    expect(
      readPair(prefs.getStringList('pairs')!.single).last['label'],
      '測試地址',
    );
    await tap(t, find.byTooltip('交換起訖點'));
    expect(last!['origin']['lat'], 25.05);
  });
  testWidgets('住家、公司設定與回家捷徑', (t) async {
    await t.pumpWidget(const GreenWay(query: previewQuery));
    await t.pumpAndSettle();
    await tap(t, find.text('我的'));
    for (final name in ['住家', '公司']) {
      await tap(t, find.text(name));
      await tap(t, find.text(name == '住家' ? '西門' : '南京復興'));
    }
    await tap(t, find.text('接力'));
    expect(find.text('西門 → 南京復興'), findsOneWidget);
    await tap(t, find.text('查看其他班次'));
    expect(find.text('南京復興'), findsWidgets);
    await tap(t, find.text('我的'));
    await tap(t, find.byTooltip('去公司'));
    expect(find.text('南京復興'), findsWidgets);
    await tap(t, find.text('我的'));
    await tap(t, find.byTooltip('回家'));
    expect(find.text('西門'), findsWidgets);
  });
  testWidgets('站牌搜尋、無結果及收藏回看', (t) async {
    await t.pumpWidget(const GreenWay(query: previewQuery));
    await t.pumpAndSettle();
    await tap(t, find.text('即時'));
    await tap(t, find.text('公車'));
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
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('台北101／世貿'), findsWidgets);
  });
  test('服務範圍及舊版收藏', () {
    expect(inRegion(place('區外', 23, 120)), isFalse);
    expect(readPair('0-1').first['label'], '臺北車站');
  });
}
