import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart';

void main() {
  test('手機慢四秒時收到即時公告立即改道，兩分鐘到期', () {
    final start = DateTime.utc(2026, 12, 16);
    final received = start.subtract(const Duration(seconds: 4));
    final offset = RailClosures.clockOffset({
      'checkedAt': start.toIso8601String(),
    }, received);
    final row = <String, dynamic>{
      'startsAt': start.toIso8601String(),
      'endsAt': start.add(const Duration(minutes: 2)).toIso8601String(),
      'avoidIfPossible': true,
    };
    final now = received.add(offset);
    expect((RailClosures()..add('NTMC', row, now)).avoidCircular, isTrue);
    expect(
      (RailClosures()..add('NTMC', row, now.add(const Duration(minutes: 2))))
          .avoidCircular,
      isFalse,
    );
    expect(RailClosures.clockOffset({}, received), Duration.zero);
  });
  test('局部停駛未公告端點時先繞行，唯一動線及逾期公告不封站', () {
    final time = DateTime.utc(2026, 12, 16);
    final alert = <String, dynamic>{
      'startsAt': time.toIso8601String(),
      'endsAt': time.add(const Duration(minutes: 2)).toIso8601String(),
      'description': '部分區間停駛',
      'avoidIfPossible': true,
    };
    final rules = RailClosures()..add('NTMC', alert, time);
    final route = regionalRoute('新北產業園區', '大坪林', restrictions: rules);
    expect(route, isNotEmpty);
    expect(route.any((l) => l.service == '新北產業園區-大坪林'), isFalse);
    expect(regionalRoute('十四張', '大坪林', restrictions: rules).single.stops, [
      '十四張',
      '大坪林',
    ]);
    expect(
      (RailClosures()..add('NTMC', alert, time.add(const Duration(minutes: 2))))
          .avoidCircular,
      isFalse,
    );
  });
  test('環狀線全線停駛改走其他系統，解除後恢復', () {
    final now = DateTime.utc(2026, 12, 16);
    final rules = RailClosures()
      ..add('NTMC', {
        'title': '環狀線全線停駛',
        'startsAt': now.toIso8601String(),
        'restriction': {
          'kind': 'closed',
          'lines': ['環狀線'],
          'stations': <String>[],
        },
      }, now);
    const yellow = '新北產業園區-大坪林';
    expect(regionalRoute('新北產業園區', '大坪林').single.service, yellow);
    final detour = regionalRoute('新北產業園區', '大坪林', restrictions: rules);
    expect(detour, isNotEmpty);
    expect(detour.any((l) => l.service == yellow), isFalse);
    expect(regionalRoute('十四張', '大坪林', restrictions: rules), isEmpty);
  });
  final now = DateTime.utc(2026, 12, 16);
  Map<String, dynamic> notice(
    String kind,
    List<String> lines,
    List<String> stations,
  ) => {
    'title': '測試停駛',
    'startsAt': '2026-12-01T00:00:00Z',
    'restriction': {'kind': kind, 'lines': lines, 'stations': stations},
  };
  test('單向停駛只封鎖指定方向，不接受跨站跳接的資料', () {
    final segment = notice('oneWay', ['環狀線'], ['板橋', '板新', '中原', '橋和', '中和']);
    final rules = RailClosures()..add('NTMC', segment, now);
    final replacement = regionalRoute('板橋', '中和', restrictions: rules);
    expect(replacement, isNotEmpty);
    expect(replacement.expand((l) => l.stops), isNot(contains('板新')));
    expect(
      regionalRoute('中和', '板橋', restrictions: rules).single.stops,
      contains('板新'),
    );
    final broken = RailClosures()
      ..add('NTMC', notice('oneWay', ['環狀線'], ['板橋', '板新', '中和']), now);
    expect(broken.reasons, isEmpty);
    expect(
      regionalRoute('板橋', '中和', restrictions: broken).single.stops,
      contains('板新'),
    );
  });
  test('環狀線區間雙向改道，折返站外側仍可搭乘', () {
    final rules = RailClosures()
      ..add(
        'NTMC',
        notice('section', ['環狀線'], ['中和', '橋和', '中原', '板新', '板橋']),
        now,
      );
    const yellow = '新北產業園區-大坪林';
    for (final (a, b) in [('板橋', '中和'), ('中和', '板橋')]) {
      final legs = regionalRoute(a, b, restrictions: rules);
      expect(legs, isNotEmpty);
      expect(legs.expand((l) => l.stops), isNot(contains('中原')));
    }
    expect(
      regionalRoute('板橋', '幸福', restrictions: rules).single.service,
      yellow,
    );
    expect(
      regionalRoute('景安', '中和', restrictions: rules).single.service,
      yellow,
    );
    expect(regionalRoute('橋和', '中原', restrictions: rules), isEmpty);
  });
  test('臺鐵沿線至機捷航廈與老街溪雙向轉乘', () {
    final legs = regionalRoute('汐止', '老街溪');
    expect(legs.length, 2);
    expect(legs.first.stops, ['汐止', '汐科', '南港', '松山', '台北車站']);
    expect(legs.last.stops.length, 22);
    expect(legs.last.stops[12], '機場第二航廈');
    expect(regionalRoute('老街溪', '汐止').first.stops, legs.last.stops.reversed);
    expect(regionalRoute('樹林', '板橋').single.stops, ['樹林', '浮洲', '板橋']);
  });
  test('同名站限制僅影響公告系統，不停靠仍能通過', () {
    final rules = RailClosures()..add('TRA', notice('skip', [], ['松山']), now);
    expect(
      regionalRoute('汐止', '板橋', restrictions: rules).single.stops,
      contains('松山'),
    );
    expect(
      regionalRoute('汐止', '松山', restrictions: rules).last.service,
      startsWith('松山-'),
    );
    expect(
      regionalRoute(
        '汐止',
        '板橋',
        restrictions: RailClosures()
          ..add('TRA', notice('closed', [], ['松山']), now),
      ).first.stops.last,
      '南港',
    );
  });
  test('停駛影響各種終點列車，未生效和已結束的限制不適用', () {
    final alert = notice('closed', ['板南線'], []);
    final rules = RailClosures()..add('TRTC', alert, now);
    expect(
      regionalRoute(
        '西門',
        '板橋',
        restrictions: rules,
      ).any((l) => l.service.startsWith('南港展覽館-')),
      isFalse,
    );
    for (final time in [
      {'startsAt': '2027-01-01T00:00:00Z'},
      {'endsAt': now.toIso8601String()},
    ]) {
      expect(
        (RailClosures()..add('TRTC', {...alert, ...time}, now)).reasons,
        isEmpty,
      );
    }
  });
  test('台北車站不把 B3 兩區相接，按方向列出電梯，避開故障轉乘', () {
    const blue = '南港展覽館-頂埔', red = '北投-大安';
    expect(
      accessSteps('台北車站', blue, red, null),
      contains('6 號電梯 → B2 大廳 → 1 號電梯'),
    );
    expect(
      accessSteps('台北車站', red, blue, null),
      contains('1 號電梯 → B2 大廳 → 6 號電梯'),
    );
    final report = LiftReport()..blocked.add('M4');
    expect(accessSteps('台北車站', null, blue, report), isNot(contains('候選出口 M4')));
    expect(
      regionalRoute('西門', '中山', reports: {'台北車站': report}).first.stops.last,
      isNot('台北車站'),
    );
    expect(
      regionalRoute('西門', '善導寺', reports: {'台北車站': report}).single.stops,
      contains('台北車站'),
    );
  });
  testWidgets('臺鐵台北站停駛，自動重算並檢查替代路線的營運系統', (t) async {
    final paths = <String>[];
    await t.pumpWidget(
      MaterialApp(
        home: RegionalNetwork(
          plan: (_, _) {},
          query: (path, _) async {
            paths.add(path);
            return {
              'source': 'Tdx',
              'rows': [
                if (path.endsWith('/TRA')) notice('closed', [], ['臺北']),
              ],
            };
          },
        ),
      ),
    );
    await t.tap(find.text('臺鐵 · 汐止–樹林'));
    await t.pumpAndSettle();
    await t.tap(find.text('更新公告並自動改道'));
    await t.pumpAndSettle();
    expect(paths, ['official/alerts/TRA', 'official/alerts/TRTC']);
    expect(find.textContaining('已依營運公告自動改道'), findsOneWidget);
    expect(find.textContaining('轉乘 2 次'), findsOneWidget);
  });
  testWidgets('公告造成中斷，查詢失敗保留限制，解除後恢復', (t) async {
    var calls = 0;
    await t.pumpWidget(
      MaterialApp(
        home: RegionalNetwork(
          plan: (_, _) {},
          query: (path, _) async {
            expect(path, 'official/alerts/NTDLRT');
            calls++;
            if (calls == 2) throw Exception();
            return {
              'source': 'Tdx',
              'rows': [
                if (calls == 1) notice('closed', ['綠山線'], []),
              ],
            };
          },
        ),
      ),
    );
    for (var i = 1; i <= 3; i++) {
      await t.tap(find.text('更新公告並自動改道'));
      await t.pumpAndSettle();
      expect(
        find.textContaining('目前限制下'),
        i < 3 ? findsOneWidget : findsNothing,
      );
      if (i == 2) expect(find.textContaining('狀態未知'), findsOneWidget);
    }
    expect(calls, 3);
    final watch = find.byType(SwitchListTile);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.ensureVisible(watch);
    await t.tap(watch);
    await t.pumpAndSettle();
    expect(calls, 4);
    await t.pump(const Duration(minutes: 2));
    await t.pumpAndSettle();
    expect(calls, 5);
    await t.tap(watch);
    await t.pumpAndSettle();
    await t.pump(const Duration(minutes: 2));
    expect(calls, 5);
  });
}
