part of 'main.dart';

final _levels = (jsonDecode(_liftLevels) as Json).cast<String, List>();
String _operator(String service) {
  if (service.startsWith('臺鐵')) return 'TRA';
  if (service.startsWith('淡海')) return 'NTDLRT';
  if (service.startsWith('安坑')) return 'NTALRT';
  if (service.startsWith('機場')) return 'TYMC';
  if (service == '新北產業園區-大坪林') return 'NTMC';
  return 'TRTC';
}

String _railLine(String service) => switch (service) {
  '淡水-廣慈/奉天宮' || '北投-大安' => '淡水信義線',
  '松山-新店' || '松山-台電大樓' => '松山新店線',
  '七張-小碧潭' => '小碧潭支線',
  '北投-新北投' => '新北投支線',
  '南港展覽館-頂埔' || '南港展覽館-亞東醫院' => '板南線',
  '動物園-南港展覽館' => '文湖線',
  '南勢角-蘆洲' || '南勢角-迴龍' => '中和新蘆線',
  '新北產業園區-大坪林' => '環狀線',
  _ =>
    service.startsWith('淡海')
        ? service.split(' · ').last
        : service.split(' · ').first,
};

class RailClosures {
  // NTMC snapshots become effective at the instant the API reads them.
  static Duration clockOffset(Json response, DateTime received) =>
      DateTime.tryParse('${response['checkedAt']}')?.difference(received) ??
      Duration.zero;

  bool avoidCircular = false;
  final _sections = <(String, String, String)>{};
  bool blocked(String s, String a, String b) => _sections.contains((s, a, b));
  final _closed = <(String, String)>{}, _skip = <(String, String)>{};
  final reasons = <String>{};
  bool closed(String s, String n) => _closed.contains((s, n));
  bool skip(String s, String n) => _skip.contains((s, n));
  void add(String system, Json row, DateTime now) {
    final start = DateTime.tryParse('${row['startsAt']}');
    final end = DateTime.tryParse('${row['endsAt']}');
    if (start == null ||
        start.isAfter(now) ||
        (row['endsAt'] != null && (end == null || !end.isAfter(now)))) {
      return;
    }
    if (system == 'NTMC' &&
        row['avoidIfPossible'] == true &&
        row['restriction'] == null) {
      avoidCircular = true;
      reasons.add('環狀線停駛範圍待確認 · ${row['description']}');
      return;
    }
    final rule = row['restriction'];
    if (rule is! Json ||
        !['skip', 'closed', 'section', 'oneWay'].contains(rule['kind']) ||
        rule['lines'] is! List ||
        rule['stations'] is! List) {
      return;
    }
    final lines = (rule['lines'] as List).map((v) => _station('$v')).toSet();
    if (rule['kind'] == 'section' || rule['kind'] == 'oneWay') {
      if (system != 'NTMC' || !lines.contains('環狀線')) return;
      final path = (rule['stations'] as List)
          .map((v) => _station('$v'))
          .toList();
      if (path.length < 2) return;
      const service = '新北產業園區-大坪林';
      final edges = <(String, String, String)>{};
      for (var i = 1; i < path.length; i++) {
        final a = path[i - 1], b = path[i];
        if (_regionalTrack[a]?.any((e) => e.$1 == b && e.$2 == service) !=
            true) {
          return;
        }
        edges.add((service, a, b));
        if (rule['kind'] == 'section') edges.add((service, b, a));
      }
      _sections.addAll(edges);
      reasons.add('${row['title']}');
      return;
    }
    final stops = (rule['stations'] as List).map((v) => _station('$v')).toSet();
    if (stops.isEmpty && (lines.isEmpty || rule['kind'] == 'skip')) return;
    for (final node in _regionalTrack.entries) {
      final n = node.key;
      if (stops.isNotEmpty &&
          !stops.contains(n) &&
          !stops.contains('$n站') &&
          !(system == 'TRA' && n == '台北車站' && stops.contains('台北'))) {
        continue;
      }
      for (final edge in node.value) {
        final service = edge.$2;
        if (_operator(service) != system ||
            lines.isNotEmpty && !lines.contains(_station(_railLine(service)))) {
          continue;
        }
        (rule['kind'] == 'skip' ? _skip : _closed).add((service, n));
        reasons.add('${row['title']} · ${[...lines, ...stops].join("、")}');
      }
    }
  }
}

List<String> _usableExits(String n, String service, LiftReport? report) {
  if (_operator(service) != 'TRTC' || report?.uncertain == true) return [];
  final line = _railLine(service);
  final equipment = _preferredExits(n);
  final raw = metroStations[n]![1] as String;
  final section = raw
      .split('【')
      .where((part) => part.startsWith('$line】'))
      .firstOrNull;
  return [
    for (final e in _exits[n] ?? const <String>[])
      if (equipment[e == '單一' ? '單一出口' : e] == '電梯' &&
          report?.blocked.contains(e) != true &&
          (!raw.contains('【') ||
              section != null &&
                  RegExp(
                    '出口$e(?![0-9A-Z])|(?<![0-9A-Z])$e出口',
                  ).hasMatch(section)))
        e,
  ];
}

List<MetroLeg> regionalRoute(
  String a,
  String b, {
  Set<String> avoid = const {},
  Map<String, LiftReport> reports = const {},
  RailClosures? restrictions,
}) {
  bool noStop(String s, String n) {
    if (restrictions?.skip(s, n) == true) return true;
    final r = reports[n];
    return r != null &&
        _operator(s) == 'TRTC' &&
        (n != a && n != b || _usableExits(n, s, r).isEmpty);
  }

  if (restrictions?.avoidCircular == true) {
    final alternative = _route(
      a,
      b,
      avoid,
      _regionalTrack,
      4,
      closed: (s, n) => _operator(s) == 'NTMC' || restrictions.closed(s, n),
      blocked: restrictions!.blocked,
      noStop: noStop,
    );
    if (alternative != null) return alternative.$2;
  }
  return _route(
        a,
        b,
        avoid,
        _regionalTrack,
        4,
        closed: restrictions?.closed,
        blocked: restrictions?.blocked,
        noStop: noStop,
      )?.$2 ??
      [];
}

String accessSteps(
  String n,
  String? before,
  String? after,
  LiftReport? report,
) {
  final services = [?before, ?after];
  final lines = services.map(_railLine).toList();
  final cross = services.any((s) => _operator(s) != 'TRTC');
  final result = <String>[];
  if (cross) result.add('跨系統通道或站外路徑未核實，請向站務確認。');
  if (!services.any((s) => _operator(s) == 'TRTC')) return result.join('\n');
  if (report != null) {
    result.add(
      report.uncertain ? '設備位置不明，請洽站務' : '排除出口 ${report.blocked.join("、")}',
    );
  }
  final street = services.length == 1;
  final exits = street ? _usableExits(n, services.first, report) : <String>[];
  if (street) {
    final steps = [
      '站外人行道與坡道（待現場確認）',
      exits.isEmpty ? '無法確認可用出口' : '候選出口 ${exits.join("、")}（電梯）',
      '大廳無障礙閘門',
      '${lines.first}月臺',
    ];
    result.add(
      '核對順序 · ${(after == null ? steps.reversed : steps).join(" → ")}',
    );
  } else if (!cross) {
    result.add('核對順序 · ${lines.first}月臺 → 轉乘通道 → ${lines.last}月臺');
  }
  final detailed =
      n == '台北車站' &&
      !cross &&
      report == null &&
      (street ? exits.isNotEmpty : lines.first != lines.last);
  if (detailed) {
    final blue = lines.first == '板南線';
    final path = services.length == 2
        ? ['板南線 B3 月臺', '6 號電梯', 'B2 大廳', '1 號電梯', '淡水信義線 B4 月臺']
        : blue
        ? ['M4', '5 號電梯', 'B1', '4 號電梯', 'B2 大廳', '6 號電梯', '板南線 B3 月臺']
        : ['M1 與 M2 間', '3 號電梯', 'B3 大廳', '2 號電梯', '淡水信義線 B4 月臺'];
    result.add(
      ((services.length == 2 ? !blue : after == null) ? path.reversed : path)
          .join(' → '),
    );
  }
  result.add(detailed ? '依樓層資料列出，實際通行狀態待確認。' : '樓層及月臺連通待確認，請洽站務。');
  final data = metroStations[n]!;
  result.add('無障礙閘門 · ${data[2]}\n輪椅區 · ${data[3]}');
  if (report == null) result.addAll((_levels[n] ?? []).cast<String>());
  return result.join('\n');
}
