import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart';

void main() {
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
    final official = find.text('官方班表與票價');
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
