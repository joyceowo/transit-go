import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:greenway/main.dart';

void main() {
  testWidgets('小螢幕離線預覽、行程明細、收藏與路網捷徑', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      GreenWay(query: (path, body) async => throw Exception('offline')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('規劃'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('離線預覽'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('收藏起訖點'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('搜尋路線'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('捷運示範線').first);
    await tester.pumpAndSettle();
    expect(find.text('行程詳情'), findsOneWidget);
    expect(find.textContaining('候車'), findsWidgets);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('我的收藏'));
    await tester.pumpAndSettle();
    expect(find.text('臺北車站 → 台北101／世貿'), findsOneWidget);
    await tester.pageBack();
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
          return previewQuery(path, body);
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('即時'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('公車'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('307 · 板橋').first);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('939 · 三峽').last);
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
    await tester.tap(find.text('捷運'));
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
    await tester.tap(find.text('即時'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('公車'));
    await tester.pumpAndSettle();
    expect(find.text('2 分'), findsOneWidget);
    await tester.pump(const Duration(seconds: 91));
    expect(find.text('資料延遲'), findsOneWidget);
    await tester.tap(find.text('返程'));
    await tester.pumpAndSettle();
    expect(find.text('沒有可用班次'), findsOneWidget);
  });
}
