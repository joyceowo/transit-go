import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('公告依日期去重，修復不再排除，未知位置保守處理', () {
    final date = DateTime(2026, 12, 10);
    Json notice(String time, String msg) => {
      '日期時間': time,
      '車站': '臺北車站',
      '說明': msg,
    };
    final closed = notice('20261209T100000', 'M2出口電梯故障停用');
    expect(liftReport('台北車站', [closed], [], date).blocked, {'M2'});
    final report = liftReport(
      '台北車站',
      [
        closed,
        notice('20261210T090000', 'M2出口電梯已修復完成'),
        notice('20261210T091000', '月臺電梯暫停服務'),
      ],
      [],
      date,
    );
    expect(report.blocked, isEmpty);
    expect(report.uncertain, isTrue);
    expect(liftReport('台北101/世貿', [closed], [], date).blocked, isEmpty);
  });
  test('月維修表使用當月及出口位置，不把設備編號當作出口', () {
    final day = DateTime(2026, 12, 28);
    const id = 'd93aadfb-9f78-4000-a73e-48870481bafc';
    const html = 'rid=$id" title="下載檔案115年12月捷運車站電梯維修預排時程表"';
    expect(liftMonthId(html, day), id);
    expect(liftMonthId(html, DateTime(2027, 1)), isNull);
    final report = liftReport('台北101/世貿', [], [
      {
        '民國年月日': '1151228',
        '車站': 'R03(台北101/世貿站)',
        '電梯位置': 'EX5(出口5)',
        '編號': '1',
        '保養時段': 'D(日保)',
      },
    ], day);
    expect(report.blocked, {'5'});
  });
  testWidgets('暫離、程序重建、繼續轉乘及結束清除紀錄', (t) async {
    t.view.physicalSize = const Size(390, 860);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    Future<void> launch() async {
      await t.pumpWidget(GreenWay(query: previewQuery, prefs: prefs));
      await t.pumpAndSettle();
    }

    Future<void> tap(String name) async {
      final f = find.text(name).first;
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pumpAndSettle();
    }

    await launch();
    await tap('規劃');
    await tap('搜尋路線');
    await tap('轉乘示範 · 公車 → 捷運');
    await tap('開始導引');
    await tap('已上車，開始提醒');
    await tap('下一站');
    final raw = prefs.getString('activeRide')!;
    expect(
      decodeRide(raw, DateTime.now().add(const Duration(hours: 7))),
      isNull,
    );
    expect(decodeRide('bad', DateTime.now()), isNull);
    await t.tap(find.byTooltip('返回'));
    await t.pumpAndSettle();
    expect(prefs.getString('activeRide'), isNotNull);
    await t.pumpWidget(const SizedBox());
    await launch();
    expect(find.textContaining('已復原上次行程'), findsOneWidget);
    expect(find.text('轉乘通知'), findsOneWidget);
    await tap('已下車，前往轉乘');
    await t.pumpWidget(const SizedBox());
    await launch();
    expect(find.bySemanticsLabel(RegExp(r'第 2 / 2 段')), findsOneWidget);
    await tap('結束行程');
    expect(prefs.getString('activeRide'), isNull);
    await t.pumpWidget(const SizedBox());
    await prefs.setString('activeRide', raw);
    await t.pumpWidget(GreenWay(prefs: prefs));
    await t.pumpAndSettle();
    expect(prefs.getString('activeRide'), isNull);
    expect(find.textContaining('已復原上次行程'), findsNothing);
  });
  testWidgets('手動排除單一及所有電梯出口', (t) async {
    await t.pumpWidget(const GreenWay(query: previewQuery));
    await t.pumpAndSettle();
    await t.tap(find.text('規劃'));
    await t.pumpAndSettle();
    await t.tap(find.text('搜尋路線'));
    await t.pumpAndSettle();
    for (final text in ['捷運示範線', '出口與電梯', '排除 M2 出口', '排除 M4 出口']) {
      final f = find.text(text).first;
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pumpAndSettle();
      if (text == '排除 M2 出口') {
        expect(find.textContaining('替代出口候選 · M4'), findsOneWidget);
      }
    }
    expect(find.textContaining('請洽站務人員協助'), findsWidgets);
    expect(find.textContaining('替代出口候選'), findsNothing);
  });
}
