part of 'main.dart';

// Opt-in examples only. No request, device location or real-time data is used.
Future<Json> previewQuery(String path, Json? body) async {
  final now = body?['depart'] is String
      ? DateTime.parse(
          body!['depart'],
        ).toUtc().subtract(const Duration(minutes: 1))
      : DateTime.now().toUtc();
  String at(int minutes) =>
      now.add(Duration(minutes: minutes)).toIso8601String();
  if (body == null) {
    if (path.endsWith('/vehicles')) {
      final line = _busLines.firstWhere((l) => l.$1 == path.split('/')[2]);
      return {
        'source': 'Demo',
        'rows': [
          for (final d in [0, 1])
            for (final (i, hub) in line.$2.take(2).indexed)
              {
                ..._BoardState.hubs[hub],
                'plate': 'DEMO-$d$i',
                'direction': d,
                'updatedAt': at(0),
              },
        ],
      };
    }
    if (path.endsWith('/crowding')) {
      final id = path.split('/')[2];
      return {
        'source': 'Demo',
        'rows': [
          for (final d in [1, 2])
            {
              'stationId': id == 'ALL' ? 'BL12' : id,
              'destination': '示範方向 $d',
              'platform': '$d',
              'platformLevel': d == 1 ? 2 : null,
              'cars': d == 1 ? [1, 2, 3, 4, null, 2] : [3, 2, 1, 2, 3, 4],
              'updatedAt': at(0),
            },
        ],
      };
    }
    final bus = path.startsWith('bus/');
    final tra = path.contains('/TRA/');
    final code = path.split('/').last;
    final places = switch (code) {
      '235' => ['西盛', '金陵女中', '西門市場'],
      '939' => ['三峽老街', '臺北大學正門', '市政府'],
      _ => ['板橋車站', '西門', '臺北車站', '南京復興'],
    };
    return {
      'source': 'Demo',
      'stops': [
        for (int d = 0; d < 2; d++)
          if (bus)
            for (int i = 0; i < places.length; i++)
              {
                'direction': d,
                'seq': i + 1,
                'name': d == 0 ? places[i] : places[places.length - 1 - i],
                'directionHint': "往${d == 0 ? places.last : places.first}",
                'etaSeconds': (i + 1) * 180,
                'updatedAt': at(0),
              }
          else
            {
              'service': tra ? '區間 ${1142 + d}' : '捷運示範',
              'name': '臺北車站',
              'destination': tra
                  ? (d == 0 ? '基隆' : '樹林')
                  : (d == 0 ? '方向一' : '方向二'),
              'platform': '${d + 1}',
              'etaSeconds': 180 + d * 120,
              'scheduled': tra ? taipei(at(6 + d * 10)) : null,
              'delayMinutes': tra ? d * 3 : null,
              'updatedAt': at(0),
            },
      ],
    };
  }
  final a = body['origin']['label'], b = body['destination']['label'];
  final standard = a == '臺北車站' && b == '台北101／世貿';
  Json waypoint(Json p) => {
    'name': p['label'],
    'lat': p['lat'],
    'lng': p['lng'],
  };
  final start = waypoint(body['origin']), end = waypoint(body['destination']);
  final board = standard
      ? {'name': '台北車站', 'lat': 25.0463, 'lng': 121.5175}
      : {...start, 'name': '上車站'};
  final off = standard
      ? {'name': '台北101／世貿', 'lat': 25.0331, 'lng': 121.5638}
      : {...end, 'name': '下車站'};
  final modes = body['modes'] as List;
  final busName = [a, b].contains('西盛')
      ? '235'
      : [a, b].any((s) => s == '三峽老街' || s == '臺北大學正門')
      ? '939'
      : '307';
  Json leg(
    String mode,
    String name,
    String from,
    String to,
    int begin,
    int finish,
    int distance,
  ) => {
    'mode': mode,
    'name': name,
    'from': from,
    'to': to,
    'headsign': '',
    'depart': at(begin),
    'arrive': at(finish),
    'meters': distance,
    'stops': standard && mode == 'METRO' ? 7 : 0,
    'waypoints': begin == 1
        ? [start, board]
        : begin == 4
        ? [board]
        : begin == 6
        ? [
            board,
            if (standard && mode == 'METRO') ...[
              {'name': '台大醫院', 'lat': 25.0413, 'lng': 121.516},
              {'name': '中正紀念堂', 'lat': 25.0324, 'lng': 121.5185},
              {'name': '東門', 'lat': 25.0338, 'lng': 121.5287},
              {'name': '大安森林公園', 'lat': 25.0334, 'lng': 121.5359},
              {'name': '大安', 'lat': 25.0333, 'lng': 121.5435},
              {'name': '信義安和', 'lat': 25.0331, 'lng': 121.5528},
            ],
            off,
          ]
        : [off, end],
  };
  Json plan(bool rail) => {
    'demo': true,
    'badgeType': 'MAAS',
    'routeTitle': rail ? '捷運示範線' : '公車 $busName 示範',
    'departure': at(1),
    'arrival': at(rail ? 23 : 32),
    'totalDurationMinutes': rail ? 22 : 31,
    'walkMeters': rail ? 350 : 270,
    'transferCount': 0,
    'price': rail ? 25 : 15,
    'legs': [
      leg('WALK', '步行', a, board['name'] as String, 1, 4, 180),
      leg(
        'WAIT',
        '候車',
        board['name'] as String,
        board['name'] as String,
        4,
        6,
        0,
      ),
      leg(
        rail ? 'METRO' : 'BUS',
        rail ? '捷運示範線' : '公車 $busName',
        board['name'] as String,
        off['name'] as String,
        6,
        rail ? 20 : 29,
        0,
      ),
      leg(
        'WALK',
        '步行',
        off['name'] as String,
        b,
        rail ? 20 : 29,
        rail ? 23 : 32,
        rail ? 170 : 90,
      ),
    ],
  };
  final rows = [
    if (modes.contains('METRO')) plan(true),
    if (standard && modes.contains('BUS') && modes.contains('METRO'))
      <String, dynamic>{
        ...plan(true),
        'routeTitle': '轉乘示範 · 公車 → 捷運',
        'transferCount': 1,
        'price': null,
        'legs': [
          (plan(true)['legs'] as List).first,
          {
            ...leg('BUS', '接駁公車', '台北車站', '東門', 4, 11, 0),
            'stops': 2,
            'waypoints': [
              board,
              {'name': '中正紀念堂', 'lat': 25.0324, 'lng': 121.5185},
              {'name': '東門', 'lat': 25.0338, 'lng': 121.5287},
            ],
          },
          {
            ...leg('METRO', '淡水信義線', '東門', '台北101／世貿', 13, 20, 0),
            'stops': 4,
            'waypoints':
                ((plan(true)['legs'][2]['waypoints'] as List).cast<Json>())
                    .skip(3)
                    .toList(),
          },
          (plan(true)['legs'] as List).last,
        ],
      },
    if (modes.contains('BUS')) plan(false),
    if (standard &&
        modes.contains('BUS') &&
        body['depart'] == null &&
        body['arrival'] == null)
      <String, dynamic>{
        'liveBoard': true,
        'badgeType': 'BUS_DIRECT',
        'routeTitle': '直達公車 · 站序示範',
        'boardingStop': {...board, 'walkMeters': 100},
        'alightingStop': {...off, 'walkMeters': 120},
        'catchability': {'note': '模擬站序 · 不可用於搭乘'},
        'stopCount': 2,
        'waypoints': [
          board,
          {'name': '中途站示範', 'lat': 25.041, 'lng': 121.54},
          off,
        ],
      },
  ];
  if (body['arrival'] case final String deadline) {
    final target = DateTime.parse(deadline).toUtc();
    for (final row in rows.where((row) => row['arrival'] is String)) {
      final delta = target.difference(DateTime.parse(row['arrival']));
      String shifted(String t) =>
          DateTime.parse(t).add(delta).toUtc().toIso8601String();
      row['departure'] = shifted(row['departure']);
      row['arrival'] = shifted(row['arrival']);
      for (final leg in row['legs']) {
        leg['depart'] = shifted(leg['depart']);
        leg['arrive'] = shifted(leg['arrive']);
      }
    }
  }
  num score(Json row) => switch (body['sortBy']) {
    'CHEAPEST' => row['price'] ?? double.infinity,
    'EASIEST' => row['transferCount'] ?? double.infinity,
    _ => row['totalDurationMinutes'] ?? double.infinity,
  };
  rows.sort((a, b) => score(a).compareTo(score(b)));
  return {'source': 'Demo', 'candidates': rows};
}
