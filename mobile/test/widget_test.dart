import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:greenway/main.dart';

void main() {
  test('線上查詢拒絕整批或混入的測試資料', () {
    expect(
      () => checkOnlineResponse({'source': 'Demo'}),
      throwsFormatException,
    );
    expect(
      () => checkOnlineResponse({
        'source': 'Tdx',
        'candidates': [
          {'demo': true},
        ],
      }),
      throwsFormatException,
    );
    final empty = <String, dynamic>{'source': 'Tdx', 'candidates': []};
    expect(checkOnlineResponse(empty), same(empty));
    expect(
      () => checkOnlineResponse({
        ...empty,
        'fallback': true,
        'maasStatus': 'AUTH_FAILED',
      }),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('TDX 驗證失敗'),
        ),
      ),
    );
    expect(
      () => checkOnlineResponse({
        ...empty,
        'fallback': true,
        'maasStatus': 'RATE_LIMITED',
      }),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('上限'),
        ),
      ),
    );
  });

  testWidgets('正式查詢失敗時保留錯誤且不提供模擬行程', (tester) async {
    await tester.pumpWidget(
      GreenWay(query: (path, body) async => throw Exception('offline')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('規劃'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('搜尋路線'));
    await tester.pumpAndSettle();
    expect(find.textContaining('無法取得交通資料'), findsWidgets);
    expect(find.textContaining('離線預覽'), findsNothing);
    expect(find.textContaining('示範線'), findsNothing);
  });

  testWidgets('小螢幕離線預覽、行程明細、收藏與路網捷徑', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const GreenWay(previewFirst: true));
    await tester.pumpAndSettle();
    await tester.tap(find.text('規劃'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('收藏起訖點'));
    await tester.tap(find.byTooltip('收藏起訖點'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('搜尋路線'));
    await tester.tap(find.text('搜尋路線'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('捷運示範線').first);
    await tester.pumpAndSettle();
    expect(find.text('行程詳情'), findsOneWidget);
    expect(find.textContaining('候車'), findsWidgets);
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('修改搜尋條件'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('我的收藏'));
    await tester.pumpAndSettle();
    expect(find.text('臺北車站 → 台北101／世貿'), findsOneWidget);
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('路線'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('公車'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('往西門'));
    await tester.pumpAndSettle();
    expect(find.text('西盛'), findsWidgets);
  });
  testWidgets('切換跨市公車時切換 API 路徑', (tester) async {
    String last = '';
    await tester.pumpWidget(
      GreenWay(
        query: (path, body) async {
          last = path;
          if (path == 'official/directory/BUS') {
            return {
              'updatedAt': DateTime.now().toUtc().toIso8601String(),
              'rows': [
                {'id': 'NewTaipei/939', 'name': '939', 'detail': '新北市 · 三峽－臺北'},
              ],
            };
          }
          return previewQuery(path, body);
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('即時'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ActionChip, '公車'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('307 · 板橋').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, '939'));
    await tester.pumpAndSettle();
    expect(last, 'bus/NewTaipei/939');
    await tester.scrollUntilVisible(
      find.text('臺北大學正門'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('臺北大學正門'), findsOneWidget);
  });
  testWidgets('捷運與臺鐵使用不同站碼並隱藏過期誤點', (tester) async {
    String last = '';
    await tester.pumpWidget(
      GreenWay(
        query: (path, body) async {
          last = path;
          return {
            'source': 'Tdx',
            'stops': [
              {
                'updatedAt': DateTime.now().toUtc().toIso8601String(),
                'service': '測試班次',
                'destination': '板橋',
                'scheduled': '12:00:00',
                'delayMinutes': 4,
                'etaSeconds': 120,
              },
            ],
          };
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('即時'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ActionChip, '捷運'));
    await tester.pumpAndSettle();
    expect(last, 'rail/TRTC/ALL');
    expect(find.text('2 分'), findsOneWidget);
    await tester.tap(find.text('臺鐵'));
    await tester.pumpAndSettle();
    expect(last, 'rail/TRA/1000');
    expect(find.text('晚 4 分'), findsOneWidget);
    await tester.pump(const Duration(seconds: 95));
    expect(find.text('晚 4 分'), findsNothing);
    expect(find.text('資料延遲'), findsOneWidget);
  });
  testWidgets('比較排序、切換看板及過期保護', (tester) async {
    String? sort;
    await tester.pumpWidget(
      GreenWay(
        query: (path, body) async {
          sort = body?['sortBy'];
          if (body != null) return {'source': 'Demo', 'candidates': []};
          return {
            'source': 'Tdx',
            'stops': [
              {
                'name': '測試站',
                'direction': 0,
                'seq': 1,
                'directionHint': '往東',
                'etaSeconds': 120,
                'status': 'OK',
              },
            ],
          };
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('規劃'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('搜尋路線'));
    await tester.pumpAndSettle();
    expect(find.textContaining('示範資料'), findsOneWidget);
    await tester.tap(find.text('最省錢'));
    await tester.pumpAndSettle();
    expect(sort, 'CHEAPEST');
    await tester.tap(find.byTooltip('修改搜尋條件'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('即時'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ActionChip, '公車'));
    await tester.pumpAndSettle();
    expect(find.text('2 分'), findsOneWidget);
    await tester.pump(const Duration(seconds: 91));
    expect(find.text('資料延遲'), findsOneWidget);
    await tester.tap(find.text('返程'));
    await tester.pumpAndSettle();
    expect(find.text('沒有可用班次'), findsOneWidget);
  });

  testWidgets('結果保留運具條件，空結果能返回規劃', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    List<dynamic>? modes;
    var searches = 0;
    await tester.pumpWidget(
      GreenWay(
        query: (path, body) async {
          if (path == 'journey/realtime-board') searches++;
          modes = body?['modes'] as List?;
          return {'source': 'Tdx', 'candidates': []};
        },
      ),
    );
    Future<void> tap(String text) async {
      final target = find.text(text);
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tester.pumpAndSettle();
    final initial = searches;
    await tap('規劃');
    await tester.tap(find.byTooltip('交換起訖點'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('運具篩選：全部運具'));
    await tester.pumpAndSettle();
    await tap('僅公車');
    expect(searches, initial);
    await tap('搜尋路線');
    expect(searches, initial + 1);
    expect(modes, ['BUS']);
    expect(find.text('僅公車'), findsOneWidget);
    expect(find.text('查無符合條件的路線'), findsOneWidget);
    await tap('調整搜尋條件');
    expect(find.text('搜尋路線'), findsOneWidget);
  });
}
