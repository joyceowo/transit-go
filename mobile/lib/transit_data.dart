part of 'main.dart';

enum DataMode { replay, mock, cacheOnly, live }

const dataModeName = String.fromEnvironment(
  'DATA_MODE',
  defaultValue: 'replay',
);
const scenarioId = String.fromEnvironment('SCENARIO', defaultValue: 'S01');
const liveEnabled = dataModeName == 'live';

class ReplayClock {
  ReplayClock(this.start);
  final DateTime start;
  final _elapsed = Stopwatch()..start();
  Duration _offset = Duration.zero;
  DateTime now() => start.add(_offset + _elapsed.elapsed);
  bool get running => _elapsed.isRunning;
  void pause() => _elapsed.stop();
  void resume() => _elapsed.start();
  void advance(Duration by) => _offset += by;
  void reset() {
    _elapsed.reset();
    _offset = Duration.zero;
  }
}

ReplayClock? replayClock;
DateTime appNow() => replayClock?.now() ?? DateTime.now();

class TransitAudit {
  final Map<String, int> sources = {};
  int data = 0, tokens = 0, unexpected = 0;
  void record(String path) {
    final source = path.split('/').first.split('?').first;
    sources.update(source, (n) => n + 1, ifAbsent: () => 1);
  }

  void beforeNetwork(String path) {
    if (!liveEnabled || Platform.environment.containsKey('FLUTTER_TEST')) {
      unexpected++;
      throw StateError('正式連線已封鎖：${path.split('/').first}');
    }
    data++;
  }

  Json get report => {
    'data': data,
    'tokens': tokens,
    'unexpected': unexpected,
    'sources': sources,
  };
  void verifyOffline() {
    if (this == transitAudit) debugPrint('TransitAudit ${jsonEncode(report)}');
    if (unexpected + data + tokens != 0) throw StateError('測試期間發生非預期連線');
  }
}

final transitAudit = TransitAudit();
var transitData = TransitData(DataMode.values.byName(dataModeName), scenarioId);

Future<Json> api(String path, Json? body) => transitData.query(path, body);

class TransitData {
  TransitData(this.mode, this.id, {this.bundle});
  final DataMode mode;
  final String id;
  final AssetBundle? bundle;
  Future<Json>? _loading;
  Json? scenario;

  Future<Json> _load() async {
    try {
      if (liveEnabled) throw const FormatException('Live 不提供重播資料');
      final catalog = bundle == null
          ? replayCatalog
          : jsonDecode(await bundle!.loadString('assets/replay/v1.json'))
                as Json;
      if (catalog['version'] != 1 || catalog['scenarios'][id] == null) {
        throw FormatException('缺少重播情境 $id 或版本不符');
      }
      final value = catalog['scenarios'][id] as Json;
      if (value['start'] != null) DateTime.parse(value['start']);
      if (value['recordedEtas'] case final List values) {
        if (values.isEmpty ||
            values.length > 80 ||
            values.any((v) => v is! int || v < 0 || v > 1440)) {
          throw const FormatException('無效的錄製班次');
        }
      }
      if (value['title'] is! String) throw const FormatException('情境缺少標題');
      return scenario = value;
    } on FlutterError {
      throw const FormatException('找不到重播資料檔 v1.json');
    } on FormatException catch (e) {
      throw FormatException('重播資料 $id 解析失敗：${e.message}');
    } on TypeError {
      throw FormatException('重播資料 $id 格式錯誤');
    }
  }

  Future<Json> load() => _loading ??= _load();

  Future<Json> query(String path, Json? body) async {
    transitAudit.record(path);
    if (!liveEnabled && !Platform.environment.containsKey('FLUTTER_TEST')) {
      debugPrint(
        'TransitAudit ${mode.name} ${jsonEncode(transitAudit.report)}',
      );
    }
    if (kDebugMode && mode == DataMode.replay) {
      await replayNetwork.apply();
    }
    switch (mode) {
      case DataMode.live:
        final value = await _liveApi(path, body);
        if (body == null &&
            _publicBoard.hasMatch(path) &&
            value['stops'] is List) {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(
            'board.v1.$path',
            jsonEncode({
              'at': DateTime.now().toUtc().toIso8601String(),
              'value': value,
            }),
          );
        }
        return value;
      case DataMode.cacheOnly:
        if (body != null || !_publicBoard.hasMatch(path)) {
          throw const FormatException('僅快取模式：沒有這項查詢的快取');
        }
        final prefs = await SharedPreferences.getInstance();
        final raw = prefs.getString('board.v1.$path');
        if (raw == null) throw const FormatException('找不到站牌快取');
        return readBoardCache(raw, DateTime.now());
      case DataMode.mock:
        return _sample(path, body);
      case DataMode.replay:
        final spec = scenario ?? await load();
        if (spec['error'] case final String message) {
          throw FormatException(message);
        }
        try {
          final result = await _sample(path, body);
          if (path == 'journey/realtime-board') return _journey(result, spec);
          return result;
        } on TypeError {
          throw FormatException('重播情境 $id 欄位格式錯誤');
        }
    }
  }

  static final _publicBoard = RegExp(r'^(bus|rail)/[\w-]+/[\w-]+$');

  static Json readBoardCache(String raw, DateTime now) {
    try {
      final entry = jsonDecode(raw) as Json;
      final at = DateTime.parse(entry['at']);
      final board = entry['value'] as Json;
      bool expired(DateTime time) =>
          time.isAfter(now) || now.difference(time).inSeconds >= 90;
      if (expired(at) ||
          (board['stops'] as List).cast<Json>().any(
            (stop) =>
                stop['updatedAt'] == null ||
                expired(DateTime.parse(stop['updatedAt'])),
          )) {
        throw const FormatException('站牌快取已過期，無法提供即時到站建議');
      }
      final elapsed = now.difference(at).inSeconds;
      for (final stop in (board['stops'] as List).cast<Json>()) {
        if (stop['etaSeconds'] case final int seconds) {
          stop['etaSeconds'] = (seconds - elapsed).clamp(0, seconds);
        }
      }
      return {...board, 'cached': true};
    } on TypeError {
      throw const FormatException('站牌快取格式錯誤');
    }
  }

  Future<Json> _sample(String path, Json? body) {
    if ((body != null &&
            (path == 'journey/realtime-board' || path == 'stops/board')) ||
        (body == null &&
            RegExp(
              r'^(bus|rail)/[^/]+/[^/]+(/vehicles|/crowding)?$',
            ).hasMatch(path))) {
      return previewQuery(path, body);
    }
    throw FormatException('離線情境未收錄 ${path.split('?').first}');
  }

  Json _journey(Json result, Json spec) {
    final rows = (result['candidates'] as List).cast<Json>();
    final bus = rows
        .where(
          (r) =>
              r['transferCount'] == 0 &&
              (r['legs'] as List? ?? []).any((l) => l['mode'] == 'BUS'),
        )
        .firstOrNull;
    if (bus == null) return result;
    final now = appNow().toUtc();
    String at(int minutes) =>
        now.add(Duration(minutes: minutes)).toIso8601String();
    final recorded = (spec['recordedEtas'] as List?)?.cast<int>();
    final count = recorded?.length ?? spec['count'] as int? ?? 1;
    final options = <Json>[];
    for (var i = 0; i < count; i++) {
      final eta = recorded?[i] ?? (spec['eta'] as int? ?? 6) + i * 3;
      final legs = (jsonDecode(jsonEncode(bus['legs'])) as List)
          .cast<Json>()
          .toList();
      final ride = legs[2];
      final route =
          spec['route'] ?? (count > 1 ? '公車 ${307 + i}' : ride['name']);
      ride['name'] = route;
      ride['depart'] = at(eta);
      ride['arrive'] = at(eta + 23);
      if (spec['stop'] != null) {
        ride['from'] = spec['stop'];
        legs[0]['to'] = legs[1]['from'] = legs[1]['to'] = spec['stop'];
        ride['waypoints'].first['name'] = spec['stop'];
      }
      legs[0]['depart'] = at(eta - 5);
      legs[0]['arrive'] = legs[1]['depart'] = at(eta - 2);
      legs[1]['arrive'] = at(eta);
      legs.last['depart'] = at(eta + 23);
      legs.last['arrive'] = at(eta + 26);
      final transfer = spec['transfer'];
      if (transfer != null) {
        final metroFirst = transfer == 'METRO';
        final end = ride['to'];
        final point = {..._BoardState.hubs[2], 'name': '南京復興'};
        final via = <String, dynamic>{
          ...ride,
          'from': '南京復興',
          'to': end,
          'name': metroFirst ? route : '捷運示範線',
          'mode': metroFirst ? 'BUS' : 'METRO',
          'depart': at(eta + 12),
          'waypoints': [point, ride['waypoints'].last],
        };
        ride['to'] = '南京復興';
        ride['waypoints'] = [ride['waypoints'].first, point];
        ride['arrive'] = at(eta + 10);
        if (metroFirst) {
          ride['mode'] = 'METRO';
          ride['name'] = '捷運示範線';
        }
        legs.insert(3, via);
      }
      if (spec['accessible'] == true) ride['lowFloor'] = true;
      options.add({
        ...bus,
        'routeTitle': spec['title'],
        'legs': legs,
        'departure': legs.first['depart'],
        'arrival': legs.last['arrive'],
        'transferCount': transfer == null ? 0 : 1,
        'catchability': {
          'updatedAt': at(
            spec['ageMinutes'] == null ? 0 : -(spec['ageMinutes'] as int),
          ),
          'etaSeconds': eta * 60,
          'status': eta < 0 ? 'MISSED' : 'OK',
        },
      });
    }
    return {
      ...result,
      'candidates': options,
      'scenarioTitle': spec['title'],
      if (spec['affectedLegs'] is List) 'affectedLegs': spec['affectedLegs'],
      'scenario': id,
      if (spec['alert'] == true) 'fallback': true,
    };
  }
}
