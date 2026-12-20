import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart';

void main() {
  test('分線核對出口，故障時保留另一線，出站反向排列', () {
    const blue = '南港展覽館-頂埔', red = '北投-大安';
    final report = LiftReport()..blocked.add('M4');
    expect(accessSteps('台北車站', null, blue, report), contains('無法確認可用出口'));
    final exit = accessSteps('台北車站', red, null, report);
    expect(exit, contains('候選出口 M2'));
    expect(exit.indexOf('月臺'), lessThan(exit.indexOf('站外人行道')));
    expect(
      metroRoute('台北車站', '西門', {}, reports: {'台北車站': report})?.$2.first.service,
      isNot(blue),
    );
    expect(metroRoute('台北車站', '西門', {})!.$2.first.stops.last, '西門');
    expect(
      accessSteps('台北車站', null, red, LiftReport()..uncertain = true),
      contains('無法確認可用出口'),
    );
  });
  testWidgets('公告查詢失敗時不套用舊停駛資訊', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: StationTimetable(
          wallClock: () => DateTime.utc(2026, 12, 18, 0, 1),
          system: 'TRA',
          station: '1000',
          label: '臺北',
          query: (path, _) async => {
            'source': 'Tdx',
            'alertsChecked': false,
            'rows': <Json>[
              if (path.contains('2026-12-17'))
                {
                  'time': '00:03',
                  'dayOffset': 1,
                  'service': '區間 129',
                  'direction': 1,
                  'trainNo': '129',
                  'destination': '新竹',
                  'trainAlert': {'status': 'SUSPENDED', 'detail': '舊公告'},
                },
            ],
          },
          afterLast: (_) => const Text('替代路線'),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('部分車次公告無法核對'), findsOneWidget);
    expect(find.textContaining('舊公告'), findsNothing);
    expect(find.textContaining('表定首班'), findsOneWidget);
    expect(find.text('替代路線'), findsNothing);
  });
  for (final later in [false, true]) {
    testWidgets(later ? '取消後改列同向其他車次' : '跨日末班取消後顯示替代路線，解除後恢復', (t) async {
      var cancelled = true;
      await t.pumpWidget(
        MaterialApp(
          home: StationTimetable(
            wallClock: () => DateTime.utc(2026, 12, 18, 0, 1),
            system: 'TRA',
            station: '1000',
            label: '臺北',
            query: (path, _) async {
              expect(path, contains('checkAlerts=true'));
              return {
                'source': 'Tdx',
                'alertsChecked': true,
                'rows': <Json>[
                  if (path.contains('2026-12-17'))
                    for (final number in ['129', if (later) '131'])
                      {
                        'time': number == '129' ? '00:03' : '00:07',
                        'dayOffset': 1,
                        'service': '區間 $number',
                        'direction': 1,
                        'trainNo': number,
                        'destination': '新竹',
                        if (number == '129' && cancelled)
                          'trainAlert': {
                            'status': 'SUSPENDED',
                            'detail': '臺鐵 129 次 · 取消停靠',
                          },
                      },
                ],
              };
            },
            afterLast: (_) => const Text('替代路線'),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.textContaining('有班次停駛'), findsOneWidget);
      expect(find.text('替代路線'), later ? findsNothing : findsOneWidget);
      if (later) expect(find.textContaining('區間 131 往 新竹'), findsWidgets);
      cancelled = false;
      await t.tap(find.byTooltip('更新班次'));
      await t.pumpAndSettle();
      expect(find.textContaining('有班次停駛'), findsNothing);
      expect(find.text('替代路線'), findsNothing);
    });
  }
}
