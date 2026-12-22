part of 'main.dart';

// Opt-in examples only. No request, device location or real-time data is used.
Future<Json> previewQuery(String path, Json? body) async {
  if (liveEnabled) throw const FormatException('Live 不提供示範行程');
  final now = body?['depart'] is String
      ? DateTime.parse(
          body!['depart'],
        ).toUtc().subtract(const Duration(minutes: 1))
      : appNow().toUtc();
  String at(int minutes) =>
      now.add(Duration(minutes: minutes)).toIso8601String();
  if (path == 'stops/board' && body != null) {
    final groups = <Json>[];
    for (final (system, id, label) in const [
      ('BUS', 'Taipei/307', '307'),
      ('BUS', 'Taipei/235', '235'),
      ('BUS', 'NewTaipei/939', '939'),
      ('TRTC', 'BL12', '捷運'),
      ('TRA', '1000', '臺鐵'),
    ]) {
      final board = await previewQuery(
        system == 'BUS' ? 'bus/$id' : 'rail/$system/$id',
        null,
      );
      for (final row in (board['stops'] as List).cast<Json>()) {
        for (final hub in _BoardState.hubs.where(
          (h) => h['label'] == row['name'],
        )) {
          final meters = Geolocator.distanceBetween(
            body['lat'],
            body['lng'],
            hub['lat'],
            hub['lng'],
          ).ceil();
          if (meters <= body['radius']) {
            groups.add({
              'system': system,
              'id': id,
              'label': label,
              'meters': meters,
              'rows': [row],
            });
          }
        }
      }
    }
    return {'source': 'Demo', 'groups': groups};
  }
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
    final stationName = bus
        ? null
        : _codes.keys
              .where((s) => _codes[s]!.split(RegExp(r'\s*/\s*')).contains(code))
              .firstOrNull;
    final lineId = tra ? 'T' : code.replaceAll(RegExp(r'[0-9].*'), '');
    final terminals = <String>{};
    if (stationName == null && !bus && code != 'ALL') {
      throw FormatException('離線資料未收錄車站 $code');
    }
    if (stationName != null && !tra) {
      for (final line in railLines.entries) {
        if (_lineId(line.key) != lineId || !line.value.contains(stationName)) {
          continue;
        }
        terminals.addAll([line.value.first, line.value.last]);
      }
      terminals.remove(stationName);
    }
    final mock = transitData.scenario?['railMock'];
    final times = stationName == '台北車站'
        ? mock?['taipeiDepartures']?[lineId]
        : null;
    final count = terminals.isEmpty ? 2 : terminals.length;
    final rows = times is List && times.length < count ? times.length : count;
    int eta(int d) => times == null
        ? 180 + d * 120
        : ((times[d] as int) - (mock['minute'] as int)) * 60;
    final places = switch (code) {
      '235' => ['西盛', '金陵女中', '西門市場'],
      '939' => ['三峽老街', '臺北大學正門', '市政府'],
      _ => ['板橋車站', '西門', '臺北車站', '南京復興'],
    };
    return {
      'source': 'Demo',
      'stops': [
        for (int d = 0; d < rows; d++)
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
              'service': tra ? '區間 ${1142 + d}' : _lines[lineId]?.$1 ?? '捷運示範',
              'name': stationName == null || stationName == '台北車站'
                  ? '臺北車站'
                  : stationName,
              if (stationName != null) 'stationId': code,
              if (tra) 'direction': d,
              'destination': tra
                  ? (d == 0 ? '基隆' : '樹林')
                  : terminals.isEmpty
                  ? '方向待確認'
                  : terminals.elementAt(d),
              if (d < 2) 'platform': '${d + 1}',
              'etaSeconds': eta(d),
              'scheduled': tra
                  ? taipei(
                      at(times == null ? 6 + d * 10 : eta(d) ~/ 60 - d * 3),
                    )
                  : null,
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
    if (standard) 'demoSchedule': true,
    if (standard) 'fare': {'tpassIncluded': true},
    'demo': true,
    'badgeType': 'MAAS',
    'routeTitle': rail ? '捷運示範線' : '公車 $busName 示範',
    'departure': at(1),
    'arrival': at(rail ? 25 : 32),
    'totalDurationMinutes': rail ? 24 : 31,
    'walkMeters': rail ? 375 : 270,
    'transferCount': 0,
    'price': rail ? 25 : 15,
    'legs': [
      leg('WALK', '步行', a, board['name'] as String, 1, 4, rail ? 125 : 180),
      leg(
        'WAIT',
        '候車',
        board['name'] as String,
        board['name'] as String,
        4,
        rail ? 7 : 6,
        0,
      ),
      {
        ...leg(
          rail ? 'METRO' : 'BUS',
          rail ? '捷運示範線' : '公車 $busName',
          board['name'] as String,
          off['name'] as String,
          6,
          rail ? 20 : 29,
          0,
        ),
        if (rail) 'depart': at(7),
        if (rail && standard) ...{
          'headsign': '象山',
          'line': '淡水信義線',
          'platform': '月台 2',
          'exit': '4 號出口',
        },
      },
      leg(
        'WALK',
        '步行',
        off['name'] as String,
        b,
        rail ? 20 : 29,
        rail ? 25 : 32,
        rail ? 250 : 90,
      ),
    ],
  };
  // Keep sample trips inside previewQuery. A new departure request at either
  // transfer point returns just the remaining segments, like the planner.
  const interchange = {'name': '松山車站', 'lat': 25.0494, 'lng': 121.5784};
  const station = {'name': '南港', 'lat': 25.052, 'lng': 121.607};
  const hall = {'name': '市政府', 'lat': 25.0412, 'lng': 121.5658};
  final sampleFrom = samePoint(start, interchange)
      ? 1
      : samePoint(start, station)
      ? 2
      : 0;
  Json relay() {
    final offset = [0, 12, 26][sampleFrom];
    Json section(
      String mode,
      String name,
      Json from,
      Json to,
      int begin,
      int finish,
      int meters,
      String direction,
    ) => {
      ...leg(
        mode,
        name,
        from['name'],
        to['name'],
        begin - offset,
        finish - offset,
        meters,
      ),
      'headsign': direction,
      'waypoints': [from, to],
      'stops': switch (mode) {
        'WALK' => 0,
        'TRA' => 2,
        _ => 4,
      },
      if (mode == 'BUS') 'lowFloor': true,
    };
    final steps = [
      if (sampleFrom == 0) ...[
        section('WALK', '步行', start, board, 1, 3, 160, ''),
        section('BUS', '接力公車', board, interchange, 6, 13, 0, '松山車站'),
      ],
      if (sampleFrom <= 1) ...[
        section('WALK', '站內轉乘', interchange, interchange, 13, 16, 210, ''),
        section('TRA', '區間車 1142', interchange, station, 19, 27, 0, '基隆'),
      ],
      section('WALK', '站內轉乘', station, station, 27, 30, 260, ''),
      section('METRO', '板南線', station, hall, 33, 39, 0, '頂埔'),
      section('WALK', '步行', hall, end, 39, 43, 280, ''),
    ];
    return {
      'demo': true,
      'badgeType': 'MAAS',
      'routeTitle': '三段接力示範 · 公車 → 臺鐵 → 捷運',
      'legs': steps,
      'departure': steps.first['depart'],
      'arrival': steps.last['arrive'],
      'totalDurationMinutes': 42 - offset,
      'walkMeters': steps
          .where((l) => l['mode'] == 'WALK')
          .fold<int>(0, (s, l) => s + (l['meters'] as int)),
      'transferCount': 2 - sampleFrom,
      'price': sampleFrom == 0 ? 50 : null,
      if (sampleFrom == 0) ...{
        'demoSchedule': true,
        'demoDeadline': at(46),
        'fare': {'tpassIncluded': true},
      },
    };
  }

  final rows = [
    if (modes.contains('METRO')) plan(true),
    if ((standard || sampleFrom > 0) &&
        b == '台北101／世貿' &&
        ['BUS', 'TRA', 'METRO'].every(modes.contains))
      relay(),
    if (standard && modes.contains('BUS') && modes.contains('METRO'))
      <String, dynamic>{
        ...plan(true),
        'routeTitle': '轉乘示範 · 公車 → 捷運',
        'transferCount': 1,
        'walkMeters': 430,
        'demoSchedule': false,
        'price': null,
        'legs': [
          {...(plan(true)['legs'] as List).first as Json, 'meters': 180},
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
    'LEAST_WALK' => journeyWalk(row) ?? double.infinity,
    'CHEAPEST' => row['price'] ?? double.infinity,
    'EASIEST' => row['transferCount'] ?? double.infinity,
    _ => row['totalDurationMinutes'] ?? double.infinity,
  };
  rows.sort((a, b) => score(a).compareTo(score(b)));
  return {'source': 'Demo', 'candidates': rows};
}

// Additional departures are only supplied by the offline example timetable.
Iterable<_Plan> _previewNeighbors(_Plan base) sync* {
  for (final (index, minutes, service) in [
    (0, base.rides.length == 1 ? -6 : -11, null),
    (0, base.rides.length == 1 ? 5 : 11, null),
    if (base.rides.length == 3) ...[
      (1, -12, '區間車 1128'),
      if (base.rides[1]['demoAlternative'] case [
        final int offset,
        final String name,
      ])
        (1, offset, name)
      else ...[
        (1, 12, '區間快 4012'),
        (1, 21, '區間車 1146'),
      ],
    ],
  ]) {
    final delta = Duration(minutes: minutes);
    final first = base.legs.indexOf(base.rides[index]);
    String shift(String t) => DateTime.parse(t).add(delta).toIso8601String();
    yield _Plan({
      ...base.row,
      'demoChangeIndex': index,
      'arrival': shift(base.row['arrival']),
      'totalDurationMinutes': base.row['totalDurationMinutes'] + minutes,
      'legs': [
        for (final (j, l) in base.legs.indexed)
          if (j < first)
            l
          else
            {
              ...l,
              'depart': shift(l['depart']),
              'arrive': shift(l['arrive']),
              if (j == first && service != null) 'name': service,
            },
      ],
    });
  }
}
