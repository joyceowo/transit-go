import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f.first);
    await t.pumpAndSettle();
    await t.tap(f.first);
    await t.pumpAndSettle();
  }

  Future<void> open(
    WidgetTester t,
    SharedPreferences prefs,
    Query query,
    String title,
  ) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(GreenWay(prefs: prefs, query: query));
    await t.pumpAndSettle();
    for (final text in ['規劃', '搜尋路線', title]) {
      if (text == title && find.text(title).evaluate().isEmpty) {
        await t.scrollUntilVisible(
          find.text(title),
          200,
          scrollable: find.byType(Scrollable).first,
        );
      }
      await tap(t, find.text(text));
    }
  }

  setUp(() => SharedPreferences.setMockInitialValues({}));
  testWidgets('規劃時間可取消或以相對時間套用', (t) async {
    replayClock = ReplayClock(DateTime.utc(2026, 12, 17, 15, 45))..pause();
    addTearDown(() => replayClock = null);
    await t.pumpWidget(GreenWay(query: previewQuery));
    await t.pumpAndSettle();
    await tap(t, find.text('規劃'));
    await tap(t, find.text('23:45 出發'));
    await tap(t, find.text('15 分鐘後'));
    await tap(t, find.text('取消'));
    await tap(t, find.text('23:45 出發'));
    await tap(t, find.text('抵達'));
    await tap(t, find.text('30 分鐘後'));
    await tap(t, find.text('套用時間'));
    expect(find.text('次日 00:15 前抵達'), findsOneWidget);
  });

  testWidgets('偏好和離線資料原位展開', (t) async {
    final prefs = await SharedPreferences.getInstance();
    await t.pumpWidget(GreenWay(prefs: prefs, query: previewQuery));
    await t.pumpAndSettle();
    await tap(t, find.text('我的'));
    await t.scrollUntilVisible(
      find.text('離線資料管理'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tap(t, find.text('離線資料管理'));
    expect(find.text('已下載班表'), findsOneWidget);
    await tap(t, find.text('關閉'));
    await tap(t, find.text('偏好設定'));
    await tap(t, find.text('步行速度'));
    await tap(t, find.text('快速 90'));
    expect(prefs.getInt('speed'), 2);
    expect(find.text('偏好設定'), findsOneWidget);
  });
  testWidgets('整趟比較與分享預覽可取消，不改動原行程', (t) async {
    final prefs = await SharedPreferences.getInstance();
    await open(t, prefs, previewQuery, '捷運示範線');
    await tap(t, find.text('其他路線'));
    expect(find.text('選擇路線'), findsWidgets);
    await tap(t, find.byTooltip('分享抵達時間'));
    expect(find.byType(SelectableText), findsOneWidget);
    final text = t.widget<SelectableText>(find.byType(SelectableText)).data!;
    expect(text, contains('預計'));
    expect(text, isNot(contains('臺北車站')));
    await tap(t, find.text('取消'));
    Navigator.pop(t.element(find.text('選擇路線').first));
    await t.pumpAndSettle();
    expect(find.text('直達，不需接力'), findsOneWidget);
  });
  testWidgets('直達行程換班後套用 API 新時間，並保存釘選通勤日及提醒', (t) async {
    final prefs = await SharedPreferences.getInstance();
    final queries = <Json>[];
    await open(t, prefs, (path, body) async {
      if (body != null) queries.add(body);
      return previewQuery(path, body);
    }, '捷運示範線');
    expect(find.text('直達，不需接力'), findsOneWidget);
    await tap(t, find.text('調整此段'));
    expect(queries.any((q) => q['depart'] != null), isTrue);
    final choices = find.byType(ListTile);
    await tap(t, choices.last);
    await tap(t, find.text('套用這一班'));
    expect(find.textContaining('前一班'), findsOneWidget);
    await tap(t, find.byTooltip('釘選到首頁'));
    await t.enterText(find.byType(TextFormField), '上課');
    await tap(t, find.text('六'));
    await tap(t, find.text('前一站提醒'));
    await tap(t, find.text('釘選').last);
    final saved = jsonDecode(prefs.getStringList('journeyPins')!.single);
    expect(saved['name'], '上課');
    expect(saved['days'], [1, 2, 3, 4, 5, 6]);
    expect(saved['stop'], false);
    expect(prefs.getStringList('pairs'), contains('0-1'));
  });
  testWidgets('錯過第二段會顯示替代方案，採用後切換到直達頁', (t) async {
    final prefs = await SharedPreferences.getInstance();
    await open(t, prefs, (path, body) async {
      final result = await previewQuery(path, body);
      for (final row in result['candidates'] ?? []) {
        if (row['transferCount'] == 1) {
          row['legChecks'] = [
            {'legIndex': 2, 'status': 'SUSPENDED'},
          ];
        }
      }
      return result;
    }, '轉乘示範 · 公車 → 捷運');
    expect(find.text('第 2 段接不上'), findsOneWidget);
    expect(find.text('可改搭的行程'), findsOneWidget);
    await tap(t, find.text('改搭 捷運示範線 直達'));
    await tap(t, find.text('改搭 捷運示範線'));
    expect(find.text('直達，不需接力'), findsOneWidget);
  });

  testWidgets('前段即時延誤會重新計算轉乘，從原轉乘站接續下一班', (t) async {
    final prefs = await SharedPreferences.getInstance();
    final checks = <Json>[];
    await open(t, prefs, (path, body) async {
      if (path == 'journey/transfer') {
        checks.add(body!);
        final first = body['connection']['mode'] == 'BUS';
        final time = DateTime.parse(body['connection']['departure']);
        final at = time.add(Duration(minutes: first ? 5 : 0)).toIso8601String();
        final later = time.add(const Duration(minutes: 10));
        final leg = {
          'name': '替代列車',
          'mode': 'METRO',
          'depart': later.toIso8601String(),
          'arrive': later.add(const Duration(minutes: 6)).toIso8601String(),
          'from': '東門',
          'to': '台北101／世貿',
          'waypoints': [
            body['connection']['board'],
            body['connection']['alight'],
          ],
        };
        return {
          'source': 'Tdx',
          'assessment': {
            'status': first ? 'CATCHABLE' : 'MISSED',
            'effectiveDeparture': at,
            'basis': first ? 'TDX_BUS' : 'SCHEDULE',
            'live': first ? {'departure': at} : null,
          },
          'candidates': [
            if (!first)
              {
                'departure': leg['depart'],
                'arrival': leg['arrive'],
                'legs': [leg],
              },
          ],
        };
      }
      final result = await previewQuery(path, body);
      for (final row in result['candidates'] ?? []) {
        row['demo'] = false;
      }
      return {...result, 'source': 'Tdx'};
    }, '轉乘示範 · 公車 → 捷運');
    expect(checks.length, 2);
    expect(checks.last['secondsToAlight'], greaterThan(15 * 60));
    expect(find.text('第 2 段接不上'), findsOneWidget);
    expect(find.textContaining('差 3 分'), findsWidgets);
    await tap(t, find.textContaining('等 '));
    expect(find.text('替代列車'), findsOneWidget);
    expect(find.text('接駁公車'), findsOneWidget);
  });

  testWidgets('三段行程換第二段，禁用趕不上的前班並保留前段和末段', (t) async {
    final prefs = await SharedPreferences.getInstance();
    await open(t, prefs, previewQuery, '三段接力示範 · 公車 → 臺鐵 → 捷運');
    expect(find.text('3 段都接得上'), findsOneWidget);
    expect(find.text('調整此段'), findsNWidgets(3));
    await tap(t, find.text('調整此段').at(1));
    expect(find.textContaining('第 2 段　換一班'), findsOneWidget);
    expect(find.text('趕不上'), findsOneWidget);
    expect(t.widget<ListTile>(find.byType(ListTile).first).enabled, isFalse);
    await tap(t, find.byType(ListTile).last);
    await tap(t, find.text('套用這一班'));
    expect(find.text('接力公車'), findsOneWidget);
    expect(find.text('板南線'), findsOneWidget);
    expect(find.textContaining('前一班'), findsWidgets);
  });

  testWidgets('離線三段示範可立即預覽接不上，再等下一班', (t) async {
    await open(
      t,
      await SharedPreferences.getInstance(),
      previewQuery,
      '三段接力示範 · 公車 → 臺鐵 → 捷運',
    );
    await tap(t, find.text('示範首段誤點 5 分鐘'));
    expect(find.text('第 2 段接不上'), findsOneWidget);
    expect(find.textContaining('差 2 分'), findsWidgets);
    expect(find.text('等下一班 區間快 4012'), findsOneWidget);
    await tap(t, find.textContaining('等 '));
    expect(find.text('開始導引'), findsOneWidget);
    expect(find.text('板南線'), findsOneWidget);
  });
}
