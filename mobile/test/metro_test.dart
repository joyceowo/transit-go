import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('119 站設施、雙向全票與路網連通', () {
    expect(metroStations.length, 119);
    for (final a in metroStations.keys) {
      expect(metroExits(a), isNotEmpty, reason: a);
      for (final b in metroStations.keys) {
        expect(metroFare(a, b), metroFare(b, a), reason: '$a → $b');
      }
      if (a != '西門') expect(metroRoute('西門', a, {}), isNotNull, reason: a);
    }
    expect(metroFare('西門', '台北車站'), 20);
    expect(metroExits('小南門'), hasLength(1));
    expect(metroExits('紅樹林'), ['1']);
    expect(metroName('捷運臺北車站'), '台北車站');
  });
  test('避開轉乘仍可通過，排除起訖或唯一轉乘時不產生假路線', () {
    final original = metroRoute('西門', '台北101/世貿', {})!;
    final blocked = original.$2.last.stops.first;
    final other = metroRoute('西門', '台北101/世貿', {blocked})!;
    expect(other.$2.map((l) => l.stops.first), isNot(contains(blocked)));
    expect(
      metroRoute('西門', '善導寺', {'台北車站'})!.$2.single.stops,
      contains('台北車站'),
    );
    expect(metroRoute('西門', '善導寺', {'西門'}), isNull);
    expect(metroRoute('新北投', '西門', {'北投'}), isNull);
  });
  test('一般站停機與相似出口編號', () {
    LiftReport report(String n, String desc) => liftReport(
      n,
      [
        {'車站': '$n站', '說明': '$desc電梯故障'},
      ],
      [],
      DateTime(2026),
    );
    expect(report('民權西路', '出口10').blocked, {'10'});
    expect(report('南港展覽館', '出口2A').blocked, {'2A'});
    expect(report('西門', '出口4').blocked, {'4'});
    expect(report('西門', '月臺').uncertain, isTrue);
  });
  test('末班跨午夜、回本與表定趕車', () {
    expect(serviceMinutes(15, 1435), 20);
    expect(serviceMinutes(15, 20), -5);
    expect(serviceMinutes(15, 240), 1215);
    expect(passSummary(1200, 80, 20, 1300), contains('已省 100'));
    expect(passSummary(1200, 80, 10, 500), contains('差 700'));
    expect(
      railMargin([
        {
          'mode': 'WALK',
          'depart': '2026-12-11T08:00',
          'arrive': '2026-12-11T08:05',
        },
        {'mode': 'METRO', 'depart': '2026-12-11T08:06'},
      ], DateTime(2026, 12, 11, 8)),
      contains('餘 1 分'),
    );
  });
  testWidgets('選站、改道與查看出口', (t) async {
    await t.pumpWidget(const MaterialApp(home: MetroPlanner()));
    await t.tap(find.text('排除車站'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '台北車站');
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(ListTile, '台北車站'));
    await t.pumpAndSettle();
    expect(find.textContaining('替代路線'), findsOneWidget);
    await t.tap(find.text('起點 · 西門'));
    await t.pumpAndSettle();
    expect(find.text('排除 4 出口'), findsOneWidget);
    await t.tap(find.text('排除 4 出口'));
    await t.pumpAndSettle();
    expect(find.textContaining('替代出口候選 · 6'), findsOneWidget);
  });
  testWidgets('試算與離線時刻表寫入、刪除', (t) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await t.pumpWidget(MaterialApp(home: CommuteTools(prefs: prefs)));
    await t.enterText(find.byType(TextField).at(3), '1300');
    await t.pump();
    expect(find.textContaining('已回本'), findsOneWidget);
    expect(prefs.getInt('tpass3'), 1300);
    await t.scrollUntilVisible(
      find.byTooltip('新增時刻表'),
      160,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('新增時刻表'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField), '西門 平日');
    await t.pump();
    await t.tap(find.text('儲存'));
    await t.pumpAndSettle();
    expect(prefs.getStringList('myTimetable')!.single, contains('西門'));
    await t.ensureVisible(find.byTooltip('刪除時刻表'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('刪除時刻表'));
    await t.pumpAndSettle();
    expect(prefs.getStringList('myTimetable'), isEmpty);
  });
}
