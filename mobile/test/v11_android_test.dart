import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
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
    await t.pumpWidget(
      MaterialApp(
        home: StationTimetable(
          wallClock: () => DateTime.utc(2026, 12, 17, 8),
          system: 'TRTC',
          station: 'R10',
          label: '台北車站',
          query: (_, _) async => {
            'source': 'Demo',
            'replaySchedule': true,
            'rows': <Json>[
              for (final time in ['08:32', '08:40', '00:04'])
                {'time': time, 'service': '淡水信義線', 'destination': '淡水'},
              {'time': '08:35', 'service': '淡水信義線', 'destination': '象山'},
            ],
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
    expect(find.text('08 時'), findsOneWidget);
    expect(find.text('次日 00 時'), findsOneWidget);
    expect(find.text('35'), findsNothing);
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
    expect(find.text('本月已搭乘 · 已回本'), findsOneWidget);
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
    await tester.pumpWidget(const SizedBox());
  });
}
