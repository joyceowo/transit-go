import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart';

void main() {
  testWidgets('桌面冷啟動只查目標路線，依方向與 UID 區分同名站', (tester) async {
    final paths = <String>[];
    await tester.pumpWidget(
      GreenWay(
        initialStop:
            '{"route":"Taipei/647","direction":1,"pattern":"647A","uid":"s1","name":"大崎腳"}',
        query: (path, body) async {
          paths.add(path);
          return {
            'source': 'Tdx',
            'stops': [
              for (var i = 0; i < 3; i++)
                {
                  'name': '大崎腳',
                  'direction': i == 0 ? 0 : 1,
                  'seq': i + 1,
                  'stopUid': i == 2 ? 's2' : 's1',
                  'pattern': '647A',
                  'directionHint': '測試方向$i',
                  'etaSeconds': 120,
                  'updatedAt': DateTime.now().toIso8601String(),
                },
            ],
          };
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(paths, ['bus/Taipei/647']);
    expect(find.textContaining('測試方向1'), findsWidgets);
    expect(find.textContaining('測試方向2'), findsNothing);
    expect(find.widgetWithText(ListTile, '大崎腳'), findsOneWidget);
  });
  testWidgets('路線清單打開 647，手動更新失敗時保留清單', (tester) async {
    final paths = <String>[];
    await tester.pumpWidget(
      GreenWay(
        query: (path, body) async {
          paths.add(path);
          if (path == 'official/directory/BUS?refresh=true') {
            throw StateError('directory offline');
          }
          if (path == 'bus/Taipei/647') {
            return {
              'source': 'Tdx',
              'stops': [
                for (final (index, name) in ['大崎腳', '捷運市政府站'].indexed)
                  {
                    'name': name,
                    'direction': 0,
                    'seq': index + 1,
                    'stopUid': 's$index',
                    'pattern': '647A',
                    'directionHint': '往捷運市政府站',
                    'etaSeconds': 120,
                    'updatedAt': DateTime.now().toIso8601String(),
                  },
              ],
            };
          }
          if (path == 'official/directory/BUS') {
            return {
              'updatedAt': DateTime.now().toUtc().toIso8601String(),
              'rows': [
                {
                  'id': 'Taipei/647',
                  'name': '647',
                  'detail': '臺北市 · 大崎腳 ↔ 捷運市政府站',
                },
              ],
            };
          }
          return {'source': 'Tdx', 'stops': [], 'candidates': []};
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NavigationDestination, '路線'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('公車'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '647');
    await tester.pumpAndSettle();
    expect(find.text('647'), findsWidgets);

    await tester.tap(find.text('更新清單'));
    await tester.pumpAndSettle();
    expect(paths.last, 'official/directory/BUS?refresh=true');
    expect(find.textContaining('更新失敗，沿用上次清單'), findsOneWidget);
    await tester.tap(find.widgetWithText(ListTile, '647'));
    await tester.pumpAndSettle();
    expect(paths.last, 'bus/Taipei/647');
    expect(find.text('647 · 沿途站牌'), findsOneWidget);
    await tester.tap(find.widgetWithText(ListTile, '大崎腳'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.textContaining('647'),
      ),
      findsOneWidget,
    );
    expect(find.byTooltip('選擇路線'), findsOneWidget);
    expect(find.text('2 分'), findsOneWidget);
  });

  testWidgets('從臺北的臺鐵看板切到本機路網對應的捷運月臺', (tester) async {
    final paths = <String>[];
    await tester.pumpWidget(
      GreenWay(
        query: (path, body) async {
          paths.add(path);
          return {'source': 'Demo', 'stops': [], 'candidates': []};
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NavigationDestination, '即時'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ActionChip, '臺鐵'));
    await tester.pumpAndSettle();
    expect(paths.last, 'rail/TRA/1000');
    expect(find.text('用這座車站建立接力'), findsOneWidget);
    await tester.tap(find.text('出口與月台'));
    await tester.pumpAndSettle();
    expect(find.textContaining('捷運設施'), findsOneWidget);
    expect(find.text('未提供月台資訊，請依現場公告。'), findsOneWidget);
    await tester.tap(find.byTooltip('關閉'));
    await tester.pumpAndSettle();
    final platform = find.text('BL12 · 查看本站班次');
    await tester.ensureVisible(platform);
    await tester.pumpAndSettle();
    await tester.tap(platform);
    await tester.pumpAndSettle();
    expect(paths.last, 'rail/TRTC/BL12');
    await tester.tap(find.widgetWithText(ChoiceChip, '淡水信義線'));
    await tester.pumpAndSettle();
    expect(paths.last, 'rail/TRTC/R10');
  });
  testWidgets('即時看板能選擇清單內的臺鐵車站', (tester) async {
    final paths = <String>[];
    await tester.pumpWidget(
      GreenWay(
        query: (path, body) async {
          paths.add(path);
          if (path == 'official/directory/TRA') {
            return {
              'updatedAt': DateTime.now().toUtc().toIso8601String(),
              'rows': [
                {'id': '0900', 'name': '基隆'},
              ],
            };
          }
          return {'source': 'Tdx', 'stops': [], 'candidates': []};
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NavigationDestination, '即時'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ActionChip, '臺鐵'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, '臺北'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '0900');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, '基隆'));
    await tester.pumpAndSettle();
    expect(paths.last, 'rail/TRA/0900');
  });
}
