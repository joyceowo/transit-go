// Isolated Android emulator test target. Never build as the main application.
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:greenway/main.dart' hide refreshOffline;
import 'package:greenway/main.dart' as app show refreshOffline;

@pragma('vm:entry-point')
Future<void> refreshOffline() => app.refreshOffline();

// Use the actual next departure. Only the preceding ride clock is simulated.
Future<List<Json>> delayedConnection() async {
  final directory = await api('official/rail/TRA/stations', null);
  final board = await api('rail/TRA/ALL', null);
  if (board['source'] != 'Tdx' ||
      board['fallback'] != false ||
      directory['source'] != 'Tdx') {
    throw StateError('TDX 即時看板無法使用');
  }
  final stations = (directory['rows'] as List).cast<Json>();
  final now = DateTime.now().toUtc();
  final day = now
      .add(const Duration(hours: 8))
      .toIso8601String()
      .substring(0, 10);
  final rows =
      (board['stops'] as List)
          .cast<Json>()
          .where(
            (r) =>
                r['status'] == 'OK' &&
                (r['delayMinutes'] ?? 0) > 0 &&
                r['scheduled'] != null &&
                r['trainNo'] != null,
          )
          .toList()
        ..sort((a, b) => b['updatedAt'].compareTo(a['updatedAt']) as int);
  for (final row in rows) {
    final boardStation = stations
        .where((s) => s['id'] == row['stationId'])
        .firstOrNull;
    final end = stations
        .where((s) => s['name'] == row['destination'])
        .firstOrNull;
    if (boardStation == null ||
        end == null ||
        boardStation['id'] == end['id']) {
      continue;
    }
    final departure = DateTime.tryParse(
      '${day}T${row['scheduled']}+08:00',
    )?.toUtc();
    if (departure == null) continue;
    final remaining = departure
        .add(Duration(minutes: row['delayMinutes']))
        .difference(now);
    if (remaining.inSeconds < 150 || remaining.inSeconds > 580) continue;
    final service = <String, dynamic>{
      'mode': 'TRA',
      'name': row['service'],
      'serviceNumber': row['trainNo'],
      'departure': departure.toIso8601String(),
      'board': {...boardStation, 'label': boardStation['name']},
      'alight': {...end, 'label': end['name']},
    };
    final response = await api('journey/transfer', {
      'origin': service['board'],
      'destination': service['alight'],
      'connection': service,
      'findAlternatives': false,
    });
    if (response['source'] != 'Tdx' ||
        response['assessment']['basis'] != 'TDX_TRA' ||
        response['connectingDelayMinutes'] != row['delayMinutes']) {
      continue;
    }
    debugPrint(
      'TDX_PROBE ${row['trainNo']} ${row['name']} ${row['destination']} ${row['scheduled']} +${row['delayMinutes']} observed=${row['updatedAt']}',
    );
    return [
      {
        'mode': 'BUS',
        'name': '驗收用乘車進度',
        'depart': now.toIso8601String(),
        'arrive': now.add(const Duration(seconds: 615)).toIso8601String(),
        'waypoints': [
          {'name': '模擬起點'},
          boardStation,
        ],
      },
      {
        'mode': 'TRA',
        'name': row['service'],
        'serviceNumber': row['trainNo'],
        'depart': service['departure'],
        'waypoints': [boardStation, end],
      },
    ];
  }
  throw StateError('目前沒有可核對的晚點班次');
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!const bool.fromEnvironment('TRANSFER_PROBE')) {
    throw StateError('Use the dedicated transfer probe build.');
  }
  if (const bool.fromEnvironment('OFFLINE_REOPEN')) {
    final prefs = await SharedPreferences.getInstance();
    if (!prefs.containsKey('stops')) {
      final stop = <String, dynamic>{
        'route': 'Taipei/307',
        'direction': 0,
        'pattern': '主線',
        'uid': 'b',
        'name': '臺北車站',
      };
      await saveStopSequence(prefs, stop, {
        'source': 'Tdx',
        'stops': [
          {
            'direction': 0,
            'pattern': '主線',
            'stopUid': 'a',
            'name': '西門',
            'seq': 1,
          },
          {
            'direction': 0,
            'pattern': '主線',
            'stopUid': 'b',
            'name': '臺北車站',
            'seq': 2,
          },
        ],
      });
      final date = operatingDay(
        DateTime.now().toUtc().add(const Duration(hours: 8)),
      ).toIso8601String().substring(0, 10);
      await saveSchedule(prefs, 'official-schedule-v1/TRTC/BL12/$date/false', {
        'date': date,
        'label': '北捷 · 臺北車站（離線測試）',
        'savedAt': DateTime.now().toUtc().toIso8601String(),
        'rows': [
          for (final time in ['06:12', '00:16'])
            {'time': time, 'destination': '頂埔'},
          {'time': '06:10', 'destination': '南港展覽館'},
          {'time': '00:45', 'destination': '頂埔', 'suspended': true},
        ],
      });
      await prefs.setStringList('stops', [jsonEncode(stop)]);
    }
    runApp(
      GreenWay(
        prefs: prefs,
        query: (path, body) async => throw Exception('Offline test'),
      ),
    );
    return;
  }
  if (const bool.fromEnvironment('GUIDE_PROBE')) {
    final prefs = await SharedPreferences.getInstance();
    if (!prefs.containsKey('myTimetable')) {
      await prefs.setStringList('myTimetable', [
        jsonEncode({'title': '末班提醒測試', 'first': 360, 'last': 10, 'date': '測試'}),
      ]);
    }
    runApp(
      MaterialApp(
        home: CommuteTools(prefs: prefs, section: CommuteSection.schedule),
      ),
    );
    return;
  }
  if (const bool.fromEnvironment('MARGIN_MATRIX')) {
    const channel = MethodChannel('greenway/ride');
    final prefs = await SharedPreferences.getInstance();
    if (await channel.invokeMethod<bool>('exact') != false ||
        await channel.invokeMethod<bool>('lastNotifications') != true) {
      throw StateError('Check alarm and notification permissions');
    }
    const order = [1, 5, 10, 3, 3, 10, 5, 1];
    final trial = prefs.getInt('marginTrial') ?? 0;
    if (trial >= order.length) throw StateError('Matrix complete');
    await prefs.setBool('sleepProbe', true);
    await prefs.setInt('marginTrial', trial + 1);
    final midnight = DateTime.utc(
      2026,
      12,
      18,
    ).subtract(const Duration(hours: 8));
    await prefs.setInt(
      'lastProbeShift',
      midnight.difference(DateTime.now().toUtc()).inMilliseconds - 720000,
    );
    await channel.invokeMethod('lastAlerts', {
      'cushion': true,
      'minutes': order[trial],
      'rows': [
        {'title': 'MarginTrial${trial + 1}', 'last': 10, 'lead': 10},
      ],
    });
    runApp(MaterialApp(home: Text('Margin test ${trial + 1}')));
    return;
  }
  if (const bool.fromEnvironment('STANDBY_PROBE')) {
    const channel = MethodChannel('greenway/ride');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('sleepProbe', true);
    await prefs.remove('lastProbeShift');
    if (await channel.invokeMethod<bool>('exact') != false) {
      throw StateError('Disable exact alarms for this test');
    }
    final wall = DateTime.now().toUtc().add(const Duration(hours: 8));
    final minute = wall.hour * 60 + wall.minute;
    await channel.invokeMethod('lastAlerts', {
      'cushion': true,
      'minutes': 1,
      'rows': [
        for (final delay in [16, 31])
          {
            'title': 'Standby$delay',
            'last': (minute + delay + 10) % 1440,
            'lead': 10,
          },
      ],
    });
    runApp(const MaterialApp(home: Text('Standby test')));
    return;
  }
  if (const bool.fromEnvironment('SLEEP_PROBE')) {
    const channel = MethodChannel('greenway/ride');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('sleepProbe', true);
    const backup = bool.fromEnvironment('BACKUP_PROBE');
    const waitSeconds = int.fromEnvironment(
      'STANDBY_SECONDS',
      defaultValue: 180,
    );
    final now = DateTime.now().toUtc();
    final midnight = DateTime.utc(
      2026,
      12,
      18,
    ).subtract(const Duration(hours: 8));
    await prefs.setInt(
      'lastProbeShift',
      midnight.difference(now).inMilliseconds -
          (backup ? 55000 : waitSeconds * 1000),
    );
    for (final title in ['CancelledSleep', 'TransitSleep']) {
      await channel.invokeMethod('lastAlerts', {
        'cushion': !backup,
        'minutes': const int.fromEnvironment('PROBE_MARGIN', defaultValue: 1),
        'rows': [
          {'title': title, 'last': 10, 'lead': 10},
          if (const bool.fromEnvironment('PROBE_NEARBY'))
            {'title': '${title}Next', 'last': 11, 'lead': 10},
        ],
      });
    }
    runApp(const MaterialApp(home: Text('Sleep test')));
    return;
  }
  if (const bool.fromEnvironment('LAST_PROBE')) {
    const channel = MethodChannel('greenway/ride');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('offlinePlan', [
      jsonEncode({'system': 'TRTC', 'id': 'BL07', 'label': '北捷 · 板橋'}),
    ]);
    await prefs.setBool('offlineAuto', true);
    await channel.invokeMethod('offlineAuto', {'enabled': true});
    final now = DateTime.now().toUtc();
    // Freeze the shift, not the clock. Only the debug probe reads this key.
    final midnight = DateTime.utc(
      2026,
      12,
      18,
    ).subtract(const Duration(hours: 8));
    await prefs.setInt(
      'lastProbeShift',
      midnight.difference(now).inMilliseconds - 85000,
    );
    for (final title in ['TransitLastCancelled', 'TransitLastProbe']) {
      await channel.invokeMethod('lastAlerts', {
        'rows': [
          {'title': title, 'last': 9, 'lead': 10},
          {'title': '${title}Midnight', 'last': 10, 'lead': 10},
        ],
      });
    }
    runApp(const MaterialApp(home: Text('Last service test')));
    return;
  }
  if (const bool.fromEnvironment('ALARM_PROBE')) {
    const channel = MethodChannel('greenway/ride');
    final token = DateTime.now().millisecondsSinceEpoch.toString();
    if (await channel.invokeMethod<bool>('enable') != true) {
      throw StateError('Notification permission required');
    }
    Future<void> schedule(int? seconds, String title) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      await channel.invokeMethod<bool>('schedule', {
        'token': token,
        'events': [
          if (seconds != null)
            {
              'time': now + seconds * 1000,
              'until': now + 180000,
              'title': title,
              'body': '隔離測試 · 下車提醒',
            },
        ],
      });
    }

    await schedule(6, 'TransitProbeCancelled');
    await schedule(null, '');
    await schedule(18, 'TransitProbeCurrent');
    runApp(
      const MaterialApp(
        home: Scaffold(body: Center(child: Text('已排定測試提醒'))),
      ),
    );
    return;
  }
  final now = DateTime.now().toUtc();
  String at(int seconds) =>
      now.add(Duration(seconds: seconds)).toIso8601String();
  Json stop(String name, double lat, double lng) => {
    'name': name,
    'lat': lat,
    'lng': lng,
  };
  final station = stop('台北車站', 25.0478, 121.517);
  final goal = stop('台北101／世貿', 25.033, 121.5637);
  // Only the ride clock and progress are synthetic. All requests use the actual API.
  List<Json>? live;
  if (const bool.fromEnvironment('LIVE_TRAIN')) {
    try {
      live = await delayedConnection();
    } catch (error) {
      runApp(
        MaterialApp(
          home: Scaffold(body: Center(child: Text('晚點驗收未啟動 $error'))),
        ),
      );
      return;
    }
  }
  SharedPreferences.setMockInitialValues({
    if (live != null) 'explainedNotifications': true,
    'activeRide': jsonEncode({
      'version': 1,
      'savedAt': at(0),
      'legs':
          live ??
          [
            {
              'mode': 'BUS',
              'name': '驗收用乘車進度',
              'depart': at(0),
              'arrive': at(90),
              'waypoints': [
                stop('西門', 25.042, 121.508),
                stop('北門', 25.049, 121.51),
                station,
              ],
            },
            {
              'mode': 'METRO',
              'name': '淡水信義線',
              'headsign': '象山',
              'depart': at(100),
              'arrive': at(1000),
              'waypoints': [station, goal],
            },
          ],
      'demo': false,
      'part': 0,
      'index': 0,
      'token': 'probe',
      'source': '驗收用時間',
      'onboard': false,
      'walking': false,
      'notifications': false,
      'warned': false,
      'gps': false,
    }),
  });
  runApp(GreenWay(prefs: await SharedPreferences.getInstance()));
}
