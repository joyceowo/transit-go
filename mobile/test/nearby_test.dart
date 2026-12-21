import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart';

void main() {
  testWidgets('附近看板依距離排序，刷新沿用座標，點站開啟實際路線', (t) async {
    var fixes = 0;
    final calls = <String>[];
    final bodies = <Json>[];
    await t.pumpWidget(
      GreenWay(
        locate: () async {
          fixes++;
          return place('測試', 25.0, 121.5);
        },
        query: (path, body) async {
          calls.add(path);
          if (path != 'stops/board') return {'stops': [], 'candidates': []};
          bodies.add(body!);
          return {
            'source': 'Tdx',
            'groups': [
              for (final m in [250, 100])
                {
                  'system': 'BUS',
                  'id': 'Taipei/647',
                  'label': '647',
                  'meters': m,
                  'rows': [
                    {
                      'name': '站$m',
                      'direction': 1,
                      'directionHint': '往西',
                      'etaSeconds': 300 - m,
                      'updatedAt': DateTime.now().toIso8601String(),
                    },
                  ],
                },
            ],
          };
        },
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('即時'));
    await t.pumpAndSettle();
    expect(bodies.single, {'lat': 25.0, 'lng': 121.5, 'radius': 500});
    final near = find.text('647 · 站100');
    final far = find.text('647 · 站250');
    expect(t.getTopLeft(near).dy, lessThan(t.getTopLeft(far).dy));
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump(const Duration(seconds: 31));
    await t.pumpAndSettle();
    expect(bodies.length, 2);
    expect(fixes, 1);
    await t.tap(find.byTooltip('距離與排序'));
    await t.pumpAndSettle();
    await t.tap(find.text('改為最快到站'));
    await t.pumpAndSettle();
    expect(t.getTopLeft(far).dy, lessThan(t.getTopLeft(near).dy));
    expect(fixes, 1);
    await t.tap(near);
    await t.pumpAndSettle();
    expect(calls.last, 'bus/Taipei/647');
  });

  testWidgets('拒絕定位後可手動選站，未選擇前不查附近', (t) async {
    Json? request;
    await t.pumpWidget(
      GreenWay(
        locate: () async => throw LocationIssue.denied,
        query: (path, body) async {
          if (path == 'stops/board') request = body;
          return {'groups': [], 'candidates': []};
        },
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('即時'));
    await t.pumpAndSettle();
    expect(find.textContaining('未授權定位'), findsOneWidget);
    expect(request, isNull);
    await t.tap(find.text('選擇查詢地點'));
    await t.pumpAndSettle();
    await t.tap(find.text('臺北車站').first);
    await t.pumpAndSettle();
    expect(request?['lat'], 25.0458);
    expect(find.textContaining('附近暫無班次'), findsOneWidget);
  });
}
