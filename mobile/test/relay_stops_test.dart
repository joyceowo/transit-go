import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'map_stub.dart';

void main() {
  setUp(stubMapView);

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  for (final (scenario, eta, arrival, preference, closer) in [
    ('步行同為四分鐘時選較近站牌', 15, null, 'FASTEST', true),
    ('較近站牌趕不上時選較遠站牌', 2, null, 'FASTEST', false),
    ('抵達時間相差三分鐘內優先少走', 15, 33, 'FASTEST', true),
    ('抵達時間差距超過三分鐘時保留最快方案', 15, 34, 'FASTEST', false),
    ('最少步行偏好同步到接力', 15, 34, 'LEAST_WALK', true),
  ]) {
    testWidgets(scenario, (tester) async {
      SharedPreferences.setMockInitialValues({
        '住家': jsonEncode(place('住家', 25.04, 121.50)),
        '公司': jsonEncode(place('公司', 25.03, 121.56)),
        'journeySort': preference,
      });
      final prefs = await SharedPreferences.getInstance();
      var calls = 0;
      await tester.pumpWidget(
        GreenWay(
          prefs: prefs,
          query: (_, body) async {
            expect(body!['sortBy'], preference);
            final now = DateTime.now().toUtc();
            calls++;
            Json bus(String name, int meters, int minutes, int? end) => {
              'badgeType': 'BUS_DIRECT',
              'routeTitle': '公車 648 · 往臺北車站',
              'walkMeters': meters + 100,
              'boardingStop': {
                'name': name,
                'walkMinutes': 4,
                'walkMeters': meters,
              },
              'catchability': {
                'etaSeconds': (minutes + calls) * 60,
                'updatedAt': now.toIso8601String(),
              },
              if (end != null)
                'arrival': now.add(Duration(minutes: end)).toIso8601String(),
            };
            return {
              'source': 'Demo',
              'candidates': [
                bus('碧潭橋頭', 295, 14, arrival == null ? null : 30),
                bus('檳榔路', 230, eta, arrival),
              ],
            };
          },
        ),
      );
      await tester.pumpAndSettle();
      final station = closer ? '檳榔路' : '碧潭橋頭';
      expect(
        find.textContaining('$station  步行', findRichText: true),
        findsOneWidget,
      );
      await tap(tester, find.text('其他路線'));
      expect(find.textContaining('$station · 預估'), findsOneWidget);
      if (closer && arrival == null) {
        expect(find.textContaining('直線約 230 m · 最近站牌'), findsOneWidget);
        await tap(tester, find.byTooltip('展開其他站牌與班次'));
        await tap(tester, find.textContaining('碧潭橋頭 · 預估'));
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump(const Duration(seconds: 31));
        await tester.pumpAndSettle();
        expect(calls, greaterThan(1));
        expect(
          find.textContaining('碧潭橋頭  步行', findRichText: true),
          findsOneWidget,
        );
        await tap(tester, find.text('其他路線'));
        expect(find.textContaining('碧潭橋頭 · 預估'), findsOneWidget);
      }
    });
  }
}
