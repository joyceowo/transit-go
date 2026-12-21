import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart';

import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('跨午夜誤點仍可搭乘時不改道，超過預估發車才切換', (t) async {
    var wall = DateTime.utc(2026, 12, 18, 0, 2);
    await t.pumpWidget(
      MaterialApp(
        home: StationTimetable(
          wallClock: () => wall,
          system: 'TRA',
          station: '1000',
          label: '臺北',
          query: (path, _) async => {
            'source': 'Tdx',
            'rows': <Json>[
              if (path.contains('2026-12-17'))
                {
                  'time': '23:58',
                  'destination': '基隆',
                  'direction': 0,
                  'trainNo': '2',
                  'service': '區間 2',
                },
            ],
          },
          snapshot: [
            {
              'stationId': '1000',
              'direction': 0,
              'trainNo': '2',
              'scheduled': '23:58:00',
              'updatedAt': DateTime.now().toIso8601String(),
              'delayMinutes': 6,
              'estimatedDeparture': '次日 00:04',
            },
          ],
          afterLast: (_) => const Text('替代路線'),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('預估 次日 00:04'), findsOneWidget);
    expect(find.text('替代路線'), findsNothing);
    wall = DateTime.utc(2026, 12, 18, 0, 5);
    await t.pump(const Duration(seconds: 16));
    await t.pumpAndSettle();
    expect(find.text('替代路線'), findsOneWidget);
  });

  testWidgets('212 夜斷網只用相同營運日班表，跨日末班後改道', (t) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await saveSchedule(
      prefs,
      'official-schedule-v1/BUS/Taipei%2F212%E5%A4%9C/2026-12-17/false',
      {
        'date': '2026-12-17',
        'rows': [
          for (final time in ['23:00', '23:40', '00:20'])
            {'time': time, 'service': '212夜', 'destination': '去程'},
        ],
      },
    );
    var wall = DateTime.utc(2026, 12, 18, 0, 19);
    await t.pumpWidget(
      MaterialApp(
        home: StationTimetable(
          prefs: prefs,
          wallClock: () => wall,
          system: 'BUS',
          station: 'Taipei/212夜',
          label: '212夜',
          query: (path, _) async => throw Exception('offline'),
          afterLast: (_) => const Text('替代路線'),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('離線班表 · 2026-12-17'), findsOneWidget);
    expect(find.textContaining('距表定結束 1 分'), findsOneWidget);
    expect(find.text('替代路線'), findsNothing);
    wall = DateTime.utc(2026, 12, 18, 0, 21);
    await t.pump(const Duration(seconds: 16));
    expect(find.text('替代路線'), findsOneWidget);
    wall = DateTime.utc(2026, 12, 18, 4);
    await t.pump(const Duration(seconds: 16));
    await t.pumpAndSettle();
    expect(find.textContaining('離線班表 ·'), findsNothing);
    expect(find.textContaining('暫時無法取得官方班表'), findsOneWidget);
  });

  test('營運日跨年與04時換日，24時格式不重複加一天', () {
    expect(
      operatingDay(DateTime.utc(2027, 1, 1, 3, 59)),
      DateTime.utc(2026, 12, 31),
    );
    expect(operatingDay(DateTime.utc(2027, 1, 1, 4)), DateTime.utc(2027, 1, 1));
    expect(timetableMinute('00:20'), 1460);
    expect(timetableMinute('24:20:00', train: true, offset: 1), 1460);
    expect(timetableMinute('00:20', train: true), 20);
    expect(timetableMinute('00:68'), isNull);
    expect(railDirection('0970', {'direction': 0}), '北上');
    expect(railDirection('1030', {'direction': 1}), '南下');
    expect(railDirection('unknown', {'direction': 1}), isNull);
  });
  testWidgets('北捷全日班次、月臺方向、跨午夜及假日切換', (t) async {
    final paths = <String>[];
    await t.pumpWidget(
      MaterialApp(
        home: StationTimetable(
          query: (path, _) async {
            paths.add(path);
            return {
              'source': 'Tdx',
              'rows': <Json>[
                {
                  'time': '00:10',
                  'destination': '頂埔',
                  'service': 'BL-1',
                  'platform': '2',
                },
                {'time': '06:10', 'destination': '南港展覽館', 'service': 'BL-1'},
              ],
            };
          },
          system: 'TRTC',
          station: 'BL12',
          label: '臺北車站',
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('表定首班 06:10 · 末班 次日 00:10'), findsOneWidget);
    await t.tap(find.text('全日班表'));
    await t.pumpAndSettle();
    expect(find.textContaining('2 月臺'), findsOneWidget);
    await t.tap(find.text('全部方向'));
    await t.pumpAndSettle();
    await t.tap(find.text('往 頂埔').last);
    await t.pumpAndSettle();
    expect(find.textContaining('06:10'), findsNothing);
    await t.tap(find.text('採用國定假日班表'));
    await t.pumpAndSettle();
    expect(paths.last, endsWith('holiday=true'));
  });
  testWidgets('臺鐵按車次與時間對應預估，合併次日清晨，不重複前一日凌晨', (t) async {
    int calls = 0;
    await t.pumpWidget(
      MaterialApp(
        home: StationTimetable(
          query: (path, _) async {
            return {
              'source': 'Tdx',
              'rows': ++calls == 1
                  ? <Json>[
                      {
                        'time': '00:05',
                        'trainNo': '1',
                        'destination': '新竹',
                        'direction': 1,
                        'service': '前日',
                      },
                      {
                        'time': '23:58',
                        'trainNo': '2',
                        'destination': '基隆',
                        'direction': 0,
                        'service': '區間 2',
                      },
                      {
                        'time': '00:08',
                        'dayOffset': 1,
                        'trainNo': '3',
                        'destination': '新竹',
                        'direction': 1,
                        'service': '區間 3',
                      },
                    ]
                  : <Json>[
                      {
                        'time': '00:25',
                        'trainNo': '4',
                        'destination': '基隆',
                        'direction': 0,
                        'service': '區間 4',
                      },
                      {
                        'time': '04:00',
                        'trainNo': '5',
                        'destination': '新竹',
                        'direction': 1,
                        'service': '翌日',
                      },
                    ],
            };
          },
          system: 'TRA',
          station: '1000',
          label: '臺北',
          snapshot: [
            {
              'stationId': '1000',
              'direction': 0,
              'trainNo': '2',
              'scheduled': '23:58:00',
              'updatedAt': DateTime.now().toIso8601String(),
              'delayMinutes': 6,
              'estimatedDeparture': '次日 00:04',
            },
          ],
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('全日班表'));
    await t.pumpAndSettle();
    expect(find.textContaining('預估 次日 00:04'), findsOneWidget);
    expect(
      find.descendant(
        of: find.widgetWithText(ListTile, '區間 3'),
        matching: find.text('次日 00:08'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.widgetWithText(ListTile, '區間 4'),
        matching: find.text('次日 00:25'),
      ),
      findsOneWidget,
    );
    expect(find.textContaining('前日'), findsNothing);
    expect(find.textContaining('翌日'), findsNothing);
    expect(
      find.descendant(
        of: find.widgetWithText(ListTile, '往 新竹'),
        matching: find.textContaining('南下'),
      ),
      findsOneWidget,
    );
  });
  testWidgets('夜間班距截止和末班發車分開，站牌可進入即時看板', (t) async {
    var opened = false;
    await t.pumpWidget(
      MaterialApp(
        home: StationTimetable(
          query: (path, _) async {
            expect(
              path,
              startsWith('official/bus/Taipei/212%E5%A4%9C/schedule?date='),
            );
            return {
              'source': 'Tdx',
              'rows': <Json>[
                {
                  'time': '23:00',
                  'end': '00:30',
                  'service': '212夜',
                  'destination': '去程',
                  'minMinutes': 15,
                  'maxMinutes': 20,
                },
              ],
            };
          },
          system: 'BUS',
          station: 'Taipei/212夜',
          label: '212夜',
          openBoard: () => opened = true,
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('班距截止 次日 00:30'), findsOneWidget);
    await t.tap(find.text('查看各站即時到站'));
    expect(opened, isTrue);
  });
}
