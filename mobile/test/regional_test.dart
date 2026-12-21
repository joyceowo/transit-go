import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('步道路網增加趕車時間，保留較長的站內表定時間', () {
    expect(
      transferWalkSeconds({
        'minutes': 2,
        'footPath': {'minutes': 6},
      }),
      360,
    );
    expect(
      transferWalkSeconds({
        'minutes': 8,
        'footPath': {'minutes': 4},
      }),
      480,
    );
  });

  testWidgets('下載、更新、離線讀取與移除官方班表', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    var calls = 0;
    await t.pumpWidget(
      GreenWay(
        prefs: prefs,
        query: (path, body) async {
          if (!path.startsWith('official/')) return previewQuery(path, body);
          calls++;
          if (calls > 2) throw Exception('offline');
          return {
            'source': 'Tdx',
            'rows': [
              {
                'time': calls == 1 ? '09:12' : '09:18',
                'service': '區間 100',
                'destination': '板橋',
              },
            ],
          };
        },
      ),
    );
    await t.pumpAndSettle();
    Future<void> tap(Finder f) async {
      await t.ensureVisible(f.first);
      await t.tap(f.first);
      await t.pumpAndSettle();
    }

    await tap(find.text('規劃'));
    await tap(find.text('官方班表與票價'));
    await tap(find.text('臺鐵'));
    for (var i = 0; i < 2; i++) {
      await tap(find.text('查詢班表'));
      await tap(find.text('下載全日班表'));
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
    }
    await tap(find.text('查詢班表'));
    await tap(find.textContaining('查看 ').hitTestable());
    expect(find.text('首班 09:18 · 末班 09:18'), findsOneWidget);
    await t.tap(find.byTooltip('返回'));
    await t.pumpAndSettle();
    await tap(find.byTooltip('已下載班表'));
    expect(find.textContaining('臺鐵 · 臺北'), findsOneWidget);
    await tap(find.textContaining('臺鐵 · 臺北'));
    expect(find.textContaining('09:18'), findsNWidgets(2));
    expect(calls, 3);
    await t.tap(find.byTooltip('返回'));
    await t.pumpAndSettle();
    await tap(find.byTooltip('移除下載'));
    expect(find.text('尚未下載班表'), findsOneWidget);
  });
  test('淡海共線與分岔站不會直穿兩支線', () {
    final route = regionalRoute('崁頂', '淡水漁人碼頭');
    expect(route.length, 2);
    expect(route.first.stops, ['崁頂', '淡海新市鎮', '濱海沙崙']);
    expect(route.last.stops, ['濱海沙崙', '台北海洋大學', '沙崙', '淡水漁人碼頭']);
    expect(regionalRoute('紅樹林', '淡水漁人碼頭').single.stops.length, 12);
  });
  test('機捷與安坑經環狀線雙向轉乘，北捷計價圖維持獨立', () {
    for (final pair in [('林口', '雙城'), ('雙城', '林口')]) {
      final legs = regionalRoute(pair.$1, pair.$2);
      expect(legs.first.stops.first, pair.$1);
      expect(legs.last.stops.last, pair.$2);
      expect(
        legs.take(2).map((l) => l.stops.last),
        unorderedEquals(['十四張', '新北產業園區']),
      );
    }
    expect(metroRoute('林口', '雙城', {}), isNull);
    expect(regionalRoute('台北車站', '林口').single.stops.length, 9);
    expect(regionalRoute('雙城', '十四張').single.stops.length, 9);
    expect(regionalRoute('紅樹林', '紅樹林'), isEmpty);
  });
  testWidgets('路網入口、換向、站碼搜尋與公車接駁', (t) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    (int, int)? selected;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: NetworkPage(plan: (a, b) => selected = (a, b))),
      ),
    );
    Future<void> tap(Finder finder) async {
      await t.ensureVisible(finder);
      await t.tap(finder);
      await t.pumpAndSettle();
    }

    await t.tap(find.byTooltip('路網工具'));
    await t.pumpAndSettle();
    await tap(find.text('整合路網 · 捷運、輕軌與公車'));
    await tap(find.text('安坑輕軌'));
    await tap(find.byTooltip('交換起迄站'));
    expect(find.text('十四張 → 雙城 · 8 站'), findsOneWidget);
    await tap(find.text('起站\n十四張'));
    await t.enterText(find.byType(TextField), 'a9');
    await t.pumpAndSettle();
    await tap(find.text('林口'));
    expect(find.textContaining('轉乘 2 次'), findsOneWidget);
    await tap(find.text('機場捷運 · 普通車 A1–A9'));
    final bus = find.text('307 · 臺北車站 → 南京復興');
    await t.scrollUntilVisible(
      bus,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tap(bus);
    expect(selected, (0, 2));
  });

  testWidgets('大字模式可從跨系統站序開啟該段官方查詢', (t) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    (int, String, String)? selected;
    await t.pumpWidget(
      MaterialApp(
        home: RegionalNetwork(
          plan: (_, _) {},
          openOfficial: (_, mode, from, to) => selected = (mode, from, to),
        ),
      ),
    );
    await t.tap(find.text('安坑輕軌'));
    await t.pumpAndSettle();
    final official = find.text('即時班次、首末班與票價').hitTestable();
    await t.scrollUntilVisible(official, 200);
    await t.tap(official);
    expect(selected, (4, 'K01', 'K09'));
    expect(t.takeException(), isNull);
  });

  testWidgets('大字及深色模式可切換五個主分頁', (t) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final semantics = t.ensureSemantics();
    try {
      await t.pumpWidget(GreenWay(query: previewQuery));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('切換深淺色'));
      await t.pumpAndSettle();
      for (final (index, tab) in ['接力', '規劃', '即時', '路線', '我的'].indexed) {
        final button = find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text(tab),
        );
        expect(
          find.bySemanticsLabel(
            RegExp('$tab.*第 ${index + 1} 個分頁 .*共 5 個', dotAll: true),
          ),
          findsOneWidget,
        );
        await t.tap(button);
        await t.pumpAndSettle();
        expect(
          t.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
          index,
        );
        expect(t.takeException(), isNull, reason: tab);
      }
      await t.tap(find.text('路線'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('路網工具'));
      await t.pumpAndSettle();
      final entry = find.text('整合路網 · 捷運、輕軌與公車');
      await t.ensureVisible(entry);
      await t.tap(entry);
      await t.pumpAndSettle();
      await t.tap(find.text('機場捷運 · 普通車 A1–A9'));
      await t.pumpAndSettle();
      final live = find.text('即時班次、首末班與票價').hitTestable();
      await t.scrollUntilVisible(live, 250);
      await t.tap(live);
      await t.pumpAndSettle();
      expect(find.text('迄站 · 林口'), findsNothing);
      await t.tap(find.text('票價'));
      await t.pumpAndSettle();
      expect(find.text('迄站 · 林口'), findsOneWidget);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('三個新增系統查詢官方首末班、即時班次與票價', (t) async {
    final paths = <String>[];
    await t.pumpWidget(
      GreenWay(
        query: (path, body) async {
          if (!path.startsWith('official/')) return previewQuery(path, body);
          paths.add(path.split('?').first);
          if (path.contains('/first-last')) {
            return {
              'source': 'Tdx',
              'rows': [
                {
                  'time': '06:00',
                  'end': '00:14',
                  'service': '輕軌',
                  'destination': '終點',
                },
              ],
            };
          }
          if (path.contains('/fares')) {
            return {
              'source': 'Tdx',
              'rows': [
                {'price': 25, 'service': '單程全票'},
              ],
            };
          }
          return {'source': 'Tdx', 'rows': []};
        },
      ),
    );
    await t.pumpAndSettle();

    Future<void> tap(String label) async {
      final target = find.text(label).hitTestable().last;
      await t.tap(target);
      await t.pumpAndSettle();
    }

    await tap('規劃');
    final official = find.text('官方班表與票價').hitTestable();
    await t.scrollUntilVisible(
      official,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tap('官方班表與票價');
    for (final (mode, system, station) in [
      ('淡海輕軌', 'NTDLRT', 'V01'),
      ('安坑輕軌', 'NTALRT', 'K09'),
      ('機場捷運', 'TYMC', 'A1'),
    ]) {
      await tap(mode);
      await tap('首末班');
      await tap('查詢首末班');
      expect(paths.last, 'official/rail/$system/$station/first-last');
      expect(find.text('首班 06:00 · 末班 00:14'), findsOneWidget);
      await tap('即時班次');
      await tap('查詢即時班次');
      expect(paths.last, 'official/rail/$system/$station/live');
      expect(find.textContaining('沒有有效的即時班次'), findsOneWidget);
      await tap('票價');
      await tap('查詢票價');
      expect(paths.last, 'official/rail/$system/fares');
      expect(find.textContaining('25'), findsOneWidget);
    }
  });
}
