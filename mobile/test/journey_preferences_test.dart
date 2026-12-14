import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Json route(String exit, int meters) => {
    'walkMeters': meters,
    'legs': <Json>[
      {
        'mode': 'WALK',
        'waypoints': <Json>[
          {'kind': 'entrance', 'name': exit},
        ],
      },
      {
        'mode': 'METRO',
        'from': '臺北車站',
        'to': '台北101／世貿',
        'waypoints': <Json>[
          {'name': '臺北車站'},
          {'name': '台北101／世貿'},
        ],
      },
    ],
  };

  test('同距離才優先採用有設備的表定出口，保留其他路線', () {
    final stairs = route('M6出口', 100);
    final lift = route('出口M2', 100);
    final escalator = route('M1', 90);
    final rows = [stairs, lift, escalator];
    expect(rankJourneys(rows, 'LEAST_WALK', false), [escalator, stairs, lift]);
    expect(rankJourneys(rows, 'LEAST_WALK', true), [escalator, lift, stairs]);
    expect(exitSuggestions(lift['legs']).first, contains('M2 出口有電梯'));
    expect(exitSuggestions(escalator['legs']).first, contains('雙向手扶梯'));
    expect(exitSuggestions(stairs['legs']).last, contains('電梯 3、5'));
    expect(exitSuggestions(stairs['legs']).last, isNot(contains('電梯 3、4')));
  });

  test('合併直達與轉乘步行距離，缺值排最後', () {
    final direct = <String, dynamic>{
      'boardingStop': {'walkMeters': 80},
      'alightingStop': {'walkMeters': 75},
    };
    final legs = <String, dynamic>{
      'legs': [
        {'mode': 'WALK', 'meters': 70},
        {'mode': 'BUS', 'meters': 500},
        {'mode': 'WALK', 'meters': 60},
        {'mode': 'WALK', 'meters': 40},
      ],
    };
    final missing = <String, dynamic>{};
    expect(rankJourneys([missing, legs, direct], 'LEAST_WALK', false), [
      direct,
      legs,
      missing,
    ]);
  });

  testWidgets('規劃和結果可獨立設定排序與設施，重新開啟保留偏好', (t) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    Json? last;
    Future<void> start() async {
      await t.pumpWidget(
        GreenWay(
          prefs: prefs,
          query: (path, body) {
            last = body;
            return previewQuery(path, body);
          },
        ),
      );
      await t.pumpAndSettle();
      await tapLabel(t, '規劃');
    }

    await start();
    await tapLabel(t, '最少步行');
    await tapLabel(t, '優先使用電梯／手扶梯');
    await tapLabel(t, '搜尋路線');
    expect(last!['sortBy'], 'LEAST_WALK');
    expect(last!['needElevator'], false);
    expect(find.text('步行合計約 220 m'), findsOneWidget);
    await tapLabel(t, '最快抵達');
    expect(last!['sortBy'], 'FASTEST');
    expect(find.textContaining('台北車站進站'), findsWidgets);
    expect(prefs.getBool('preferLifts'), true);
    await tapLabel(t, '最少步行');
    await t.pumpWidget(const SizedBox());
    await start();
    expect(last!['sortBy'], 'LEAST_WALK');
    expect(
      t.widget<SwitchListTile>(find.byType(SwitchListTile).first).value,
      true,
    );
    await tapLabel(t, '優先使用電梯／手扶梯');
    expect(prefs.getBool('preferLifts'), false);
    expect(prefs.getString('journeySort'), 'LEAST_WALK');
  });
}

Future<void> tapLabel(WidgetTester t, String label) async {
  final target = find.text(label).first;
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}
