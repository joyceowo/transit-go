import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart';

void checkSimulation(String name, List<String> rows, int count) {
  expect(rows, hasLength(count + 1));
  for (final row in rows.skip(1)) {
    expect(row.split(','), hasLength(rows.first.split(',').length));
  }
  final file = File('../docs/simulated-$name.csv');
  if (const bool.fromEnvironment('GENERATE_SIMULATION')) {
    file.writeAsStringSync('${rows.join('\n')}\n');
  }
  expect(file.readAsLinesSync(), rows);
}

void main() {
  test('50 組路測清單離線預檢，雙向接續、票價與地下無定位提醒', () {
    final rows = File('../docs/field-routes.csv').readAsLinesSync().skip(1);
    final pairs = <(String, String)>{};
    final output = [
      '來源,編號,方向,起站,終站,時段,模擬出發,模擬抵達,離線估計秒,離線全票,模擬後續發車,轉乘站,站序,各段無定位測試提醒秒',
    ];
    String clock(DateTime t) => t.toIso8601String().substring(0, 19);
    for (final row in rows) {
      final fields = row.split(',');
      final a = fields[1], b = fields[2];
      expect(pairs.add((a, b)), isTrue);
      for (final (from, to) in [(a, b), (b, a)]) {
        final plan = metroRoute(from, to, {})!;
        expect(plan.$1, greaterThan(0));
        expect(plan.$2.length, greaterThan(1), reason: row);
        expect(metroFare(from, to), greaterThan(0));
        expect(metroFare(from, to), metroFare(to, from));
        var current = from;
        final warnings = <int>[];
        for (final leg in plan.$2) {
          expect(leg.stops.first, current);
          current = leg.stops.last;
          // Simulate a segment without GPS or intermediate timestamps.
          final offsets = rideOffsets({
            'depart': '2026-12-17T23:57:00+08:00',
            'arrive': '2026-12-18T00:05:00+08:00',
            'waypoints': <Json>[
              for (final n in leg.stops) {'name': n},
            ],
          });
          expect(offsets.last, 480);
          warnings.add(rideWarning(offsets));
          expect(
            rideWarning(offsets),
            leg.stops.length == 2 ? 390 : offsets[offsets.length - 2],
          );
        }
        expect(current, to);
        final (hour, minute, interval) = switch (fields[3]) {
          '首班' => (6, 0, 360),
          '尖峰' => (8, 0, 180),
          '離峰' => (14, 0, 360),
          '末班' => (23, 45, 0),
          '跨午夜' => (23, 57, 600),
          _ => throw FormatException(row),
        };
        final start = DateTime.utc(2026, 12, 17, hour, minute);
        final arrival = start.add(Duration(seconds: plan.$1));
        if (fields[3] == '跨午夜') expect(arrival.day, 18);
        output.add(
          [
            '模擬',
            fields[0],
            from == a ? '去程' : '回程',
            from,
            to,
            fields[3],
            clock(start),
            clock(arrival),
            plan.$1,
            metroFare(from, to),
            interval == 0
                ? '無後續'
                : clock(start.add(Duration(seconds: interval))),
            plan.$2.skip(1).map((leg) => leg.stops.first).join('→'),
            plan.$2.map((leg) => leg.stops.join('→')).join('|'),
            warnings.join('|'),
          ].join(','),
        );
      }
    }
    expect(pairs, hasLength(50));
    checkSimulation('routes', output, 100);
  });
  test('30 個樞紐均可由路網進出，保留雙向走查欄位', () {
    final visits = <String, Set<String>>{};
    final output = ['來源,編號,樞紐,方向,模擬起點,模擬終點,假設公尺,一般秒,模擬電梯等候秒,無障礙秒,離線出口參考'];
    for (final row in File(
      '../docs/field-hubs.csv',
    ).readAsLinesSync().skip(1)) {
      final fields = row.split(',');
      (visits[fields[1]] ??= {}).add(fields[2]);
      final id = fields[0], hub = fields[1].replaceAll('臺', '台');
      final outward = fields[2] == '去程';
      final seed = int.parse(id.substring(1)) * 2 + (outward ? 0 : 1);
      final meters = 80 + seed * 37 % 320;
      final wait = 15 + seed * 13 % 61;
      final exits = metroStations.containsKey(hub)
          ? metroExits(hub)
          : <String>[];
      output.add(
        [
          '模擬',
          id,
          fields[1],
          fields[2],
          outward ? '入口' : '月臺',
          outward ? '月臺' : '入口',
          meters,
          (meters / 1.2).ceil(),
          wait,
          (meters / 0.8).ceil() + wait,
          exits.isEmpty ? '未確認' : exits.join('|'),
        ].join(','),
      );
    }
    expect(visits, hasLength(30));
    for (final entry in visits.entries) {
      expect(entry.value, {'去程', '回程'});
      final hub = entry.key.replaceAll('臺', '台');
      final other = hub == '西門' ? '中山' : '西門';
      expect(regionalRoute(hub, other), isNotEmpty, reason: hub);
      expect(regionalRoute(other, hub), isNotEmpty, reason: hub);
    }
    checkSimulation('hubs', output, 60);
  });
}
