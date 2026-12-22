import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final reserve in [0, 2]) {
    testWidgets('首頁首段預留 $reserve 分，兩段轉乘各有 3 分鐘', (t) async {
      final fixture = replayCatalog['scenarios']['S07']['v11'] as Json;
      final home = fixture['home'];
      final start = DateTime.parse(fixture['clock']);
      String at(int minutes) =>
          start.add(Duration(minutes: minutes)).toIso8601String();
      final previous = replayClock;
      replayClock = ReplayClock(start)
        ..pause()
        ..reset();
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(() {
        t.view.resetPhysicalSize();
        t.view.resetDevicePixelRatio();
        replayClock = previous;
      });
      Json point(int i) {
        final p = fixture['relayStops'][i];
        return {...place(p[0], p[1], p[2]), 'name': p[0]};
      }

      SharedPreferences.setMockInitialValues({
        '住家': jsonEncode({...point(0), 'district': home['district']}),
        '公司': jsonEncode({
          ...point(8),
          'description': home['destinationDetail'],
        }),
        if (reserve == 0) 'relayReserve': reserve,
        'workTime': 540,
      });
      final prefs = await SharedPreferences.getInstance();
      await t.pumpWidget(
        GreenWay(
          prefs: prefs,
          query: (path, body) async {
            expect(path, 'journey/realtime-board');
            return {
              'source': 'Demo',
              'candidates': <Json>[
                {
                  'badgeType': 'MAAS',
                  'demo': true,
                  'departure': at(0),
                  'arrival': at(42),
                  'totalDurationMinutes': 42,
                  'transferCount': 2,
                  'routeTitle': '接力',
                  'catchability': <String, dynamic>{
                    'status': 'CATCHABLE',
                    'etaSeconds': home['busEtaSeconds'],
                    'updatedAt': at(0),
                  },
                  'legs': <Json>[
                    for (final s in fixture['relaySegments'])
                      {
                        'mode': s[0],
                        'name': s[1],
                        'depart': at(s[4]),
                        'arrive': at(s[5]),
                        'meters': s[6],
                        'from': point(s[2])['name'],
                        'to': point(s[3])['name'],
                        'headsign': s[7],
                        'waypoints': <Json>[point(s[2]), point(s[3])],
                        if (s[0] == 'METRO') ...{
                          'lineCode': home['lineCode'],
                          'platform': home['platform'],
                          'exitLabel': home['exitLabel'],
                          'headwayMinutes': home['headwayMinutes'],
                        },
                      },
                  ],
                },
              ],
            };
          },
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('汐止區'), findsOneWidget);
      expect(find.text('行程詳情'), findsOneWidget);
      expect(find.text('接得上 · 緩衝 3 分'), findsNWidgets(2));
      expect(find.text('BL'), findsOneWidget);
      expect(find.text('3 號出口 · 步行 4 分'), findsOneWidget);
      if (reserve == 0) {
        expect(find.text('3 段都接得上'), findsOneWidget);
        expect(find.text('每次轉乘都有 3 分緩衝'), findsOneWidget);
        expect(find.text('接近中'), findsOneWidget);
      } else {
        expect(find.text('部分班次時間緊迫'), findsOneWidget);
        expect(find.text('可能趕不上'), findsOneWidget);
        expect(find.text('接近中'), findsNothing);
      }
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  }
}
