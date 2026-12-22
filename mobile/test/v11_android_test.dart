import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('安全區 22 與 24 dp 均保留規劃頁的頂欄位置', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(() {
      t.view.resetPadding();
      t.view.resetViewPadding();
      t.view.resetPhysicalSize();
      t.view.resetDevicePixelRatio();
    });
    await t.pumpWidget(GreenWay(query: previewQuery));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(NavigationDestination, '規劃'));
    await t.pumpAndSettle();
    for (final top in [22.0, 24.0]) {
      t.view.padding = FakeViewPadding(top: top);
      t.view.viewPadding = FakeViewPadding(top: top);
      await t.pumpAndSettle();
      expect(t.getBottomLeft(find.byType(AppBar).first).dy, closeTo(94, 1));
      expect(t.getTopLeft(find.byTooltip('選擇起點')).dy, closeTo(106, 2));
    }
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('V11 規劃表單對齊兩站、交換按鈕及搜尋列', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    t.view.padding = const FakeViewPadding(top: 22, bottom: 4);
    t.view.viewPadding = const FakeViewPadding(top: 22, bottom: 4);
    addTearDown(() {
      t.view.resetPadding();
      t.view.resetViewPadding();
      t.view.resetPhysicalSize();
      t.view.resetDevicePixelRatio();
      replayClock = null;
    });
    replayClock = ReplayClock(DateTime.utc(2026, 12, 17, 0, 15))
      ..pause()
      ..reset();
    await t.pumpWidget(GreenWay(query: previewQuery));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(NavigationDestination, '規劃'));
    await t.pumpAndSettle();
    final start = t.getRect(find.byTooltip('選擇起點'));
    final end = t.getRect(find.byTooltip('選擇終點'));
    final swap = t.getCenter(find.byTooltip('交換起訖點'));
    expect(start.top, closeTo(106, 3));
    expect(start.height, closeTo(54, 1));
    expect(end.top, closeTo(161, 3));
    expect(end.height, start.height);
    expect(swap.dx, closeTo(344, 3));
    expect(swap.dy, closeTo(160, 3));
    expect(t.getCenter(find.text('08:15 出發')).dx, closeTo(103, 3));
    expect(t.getCenter(find.text('全部運具').first).dx, closeTo(286, 3));
    expect(t.getCenter(find.text('搜尋路線')).dy, closeTo(299, 3));
    await t.tapAt(swap);
    await t.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byTooltip('選擇起點'),
        matching: find.text('台北101／世貿'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('搜尋卡依首段步行算緩衝，過期停止倒數並保留票價', (t) async {
    final start = appNow().toUtc().add(const Duration(minutes: 1));
    String at(int minutes) =>
        start.add(Duration(minutes: minutes)).toIso8601String();
    final row = <String, dynamic>{
      'routeTitle': '紅線',
      'departure': at(0),
      'arrival': at(24),
      'totalDurationMinutes': 24,
      'price': 25,
      'fare': {'tpassIncluded': true},
      'transferCount': 0,
      'walkMeters': 125,
      'legs': <Map<String, dynamic>>[
        {'mode': 'WALK', 'depart': at(0), 'arrive': at(3), 'meters': 125},
        {
          'mode': 'METRO',
          'name': '紅線',
          'waypoints': <Map<String, dynamic>>[
            {'name': '台北車站', 'lat': 25.046, 'lng': 121.517},
            {'name': '台北101', 'lat': 25.033, 'lng': 121.563},
          ],
          'depart': at(6),
          'arrive': at(24),
        },
      ],
    };
    Future<void> show(bool stale, {bool timetableOnly = false}) => t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: JourneyCard(
            row: row,
            stale: stale,
            timetableOnly: timetableOnly,
            onDetails: () {},
          ),
        ),
      ),
    );
    await show(false);
    expect(find.textContaining('緩衝 3 分'), findsOneWidget);
    expect(find.text('TPASS'), findsOneWidget);
    expect(find.text('紅線'), findsOneWidget);
    await show(true);
    expect(find.textContaining('分後發車'), findsNothing);
    expect(find.textContaining('資料延遲'), findsOneWidget);
    expect(find.text(r'$25'), findsOneWidget);
    await show(false, timetableOnly: true);
    for (final label in ['表定', '18 分', '台北車站', '台北101', '查看行程詳情']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.textContaining('分後發車'), findsNothing);
  });

  testWidgets('偏好設定保存緩衝、無障礙與新行程通知，快訊與收藏可互換', (t) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await t.pumpWidget(GreenWay(prefs: prefs, previewFirst: true));
    await t.pumpAndSettle();
    Future<void> tap(String name) async {
      final f = find.text(name).last;
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pumpAndSettle();
    }

    await tap('我的');
    await t.scrollUntilVisible(
      find.text('偏好設定'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tap('偏好設定');
    await tap('轉乘緩衝');
    await tap('4 分');
    expect(prefs.getInt('relayReserve'), 4);
    await tap('無障礙動線優先');
    await tap('出門提醒');
    expect(prefs.getBool('defaultLeaveReminder'), false);
    await tap('前一站提醒');
    await tap('接不上時立即通知');
    expect(prefs.getBool('preferLifts'), true);
    expect(prefs.getBool('defaultStopReminder'), false);
    expect(prefs.getBool('defaultMissedReminder'), true);
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    await tap('我的收藏');
    await tap('營運快訊');
    await tap('停駛');
    expect(find.text('停駛 · 颱風日'), findsOneWidget);
    expect(find.text('即時資料中斷'), findsNothing);
    await tap('我的收藏');
    expect(find.text('還沒有收藏行程'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('離線末班車不提供外部公車連結', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: CommuteTools(section: CommuteSection.schedule)),
    );
    await tester.pumpAndSettle();
    expect(find.text('離線時刻表'), findsOneWidget);
    expect(find.text('大臺北公車 · 官方站牌查詢'), findsNothing);
    expect(find.byIcon(Icons.open_in_new), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('捷運單一方向全日表依小時分組，跨日保留次日標記', (t) async {
    final requests = <String>[];
    await t.pumpWidget(
      MaterialApp(
        home: StationTimetable(
          wallClock: () => DateTime.utc(2026, 12, 17, 8),
          system: 'TRTC',
          station: 'R10',
          label: '台北車站',
          query: (path, _) async {
            requests.add(path);
            return {
              'source': 'Demo',
              'replaySchedule': true,
              'rows': <Json>[
                for (final time in ['08:32', '08:40', '00:04'])
                  {'time': time, 'service': '淡水信義線', 'destination': '淡水'},
                {'time': '08:35', 'service': '淡水信義線', 'destination': '象山'},
              ],
            };
          },
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('全部方向'));
    await t.pumpAndSettle();
    await t.tap(find.text('往 淡水').last);
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('全日班表'));
    await t.tap(find.text('全日班表'));
    await t.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp(r'08 時')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'次日 00 時')), findsOneWidget);
    expect(find.text('35'), findsNothing);
    await t.tap(find.text('週六'));
    await t.pumpAndSettle();
    expect(requests.last, contains('date=2026-12-19&holiday=false'));
    expect(find.bySemanticsLabel(RegExp(r'次日 00 時')), findsOneWidget);
    await t.tap(find.text('週日、假日'));
    await t.pumpAndSettle();
    expect(requests.last, contains('holiday=true'));
    await t.tap(find.text('平日'));
    await t.pumpAndSettle();
    expect(requests.last, contains('date=2026-12-17&holiday=false'));
    await t.pumpWidget(const SizedBox());
  });

  test('桌面行程快照不保留地點，錯過後不顯示舊抵達時間', () {
    final ride = <String, dynamic>{
      'onboard': true,
      'legs': [
        <String, dynamic>{
          'mode': 'BUS',
          'name': '212',
          'arrive': '2026-12-17T08:58:00+08:00',
          'waypoints': [
            {'name': '私人起點'},
            {'name': '私人終點'},
          ],
        },
      ],
    };
    final snapshot = rideWidgetSnapshot(ride)!;
    expect(snapshot['trip'], contains('08:58'));
    expect(snapshot['steps'], contains('乘車中'));
    expect(snapshot.toString(), isNot(contains('私人')));
    expect(
      rideWidgetSnapshot({...ride, 'confirmedMiss': true})!['trip'],
      '需重新規劃',
    );
    expect(rideWidgetSnapshot(null), isNull);
  });
  testWidgets('月票試算與本月累計共用價格，顯示回本狀態', (tester) async {
    SharedPreferences.setMockInitialValues({'tpass3': 1450});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      MaterialApp(
        home: CommuteTools(section: CommuteSection.pass, prefs: prefs),
      ),
    );
    expect(find.byType(Slider), findsNWidgets(2));
    tester.widget<Slider>(find.byType(Slider).last).onChanged!(22);
    await tester.pump();
    expect(prefs.getInt('tpass2'), 22);
    expect(find.text(r'NT$ 560'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, '32');
    await tester.pump();
    expect(find.textContaining('請確認價格'), findsOneWidget);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('本月累計'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('本月累計'));
    await tester.pumpAndSettle();
    expect(find.text(r'已回本 · 已省 NT$ 250'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '1500');
    await tester.pump();
    expect(find.textContaining('距回本還差 50 元'), findsWidgets);
    await tester.tap(find.text('月票試算'));
    await tester.pumpAndSettle();
    expect(prefs.getInt('tpass0'), 1500);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('目標時間選擇器取消時保留原值', (tester) async {
    SharedPreferences.setMockInitialValues({'workTime': 540});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      MaterialApp(
        home: CommuteTools(section: CommuteSection.time, prefs: prefs),
      ),
    );
    await tester.tap(find.text('目標抵達時間'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(prefs.getInt('workTime'), 540);
    expect(prefs.getStringList('pinDays'), isNull);
    await tester.tap(find.text('目標抵達時間'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('六'));
    await tester.tap(find.text('提前 3 分'));
    await tester.ensureVisible(find.text('儲存'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('儲存'));
    await tester.pumpAndSettle();
    expect(prefs.getInt('relayReserve'), 3);
    expect(prefs.getStringList('pinDays'), contains('6'));
    await tester.pumpWidget(const SizedBox());
  });
}
