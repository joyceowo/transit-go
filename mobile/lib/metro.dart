part of 'main.dart';

const _facilitiesUrl =
    'https://data.taipei/dataset/detail?id=3c799405-4e44-40dd-b747-daed09e88cdb';
final _tables = jsonDecode(_metroData) as List;
final metroStations = (_tables[0] as Map).cast<String, List>();
final _services = (_tables[1] as Map).cast<String, List>();
final _names = metroStations.keys.toList();

String metroName(String input) {
  final n = _station(input).replaceFirst(RegExp('^捷運'), '');
  return metroStations.containsKey(n) ? n : n.replaceFirst(RegExp(r'站$'), '');
}

String metroDetails(String n) {
  final s = metroStations[n]!;
  return '${s[0]} · $n\n電梯或輪椅坡道　${s[1]}\n詢問處　${s[4]}\n無障礙閘門　${s[2]}\n輪椅停放區　${s[3]}';
}

List<String> metroExits(String n) {
  final raw = metroStations[n]![1] as String;
  return switch (n) {
    '台北101/世貿' => ['3', '5'],
    '小南門' || '南勢角' => ['3與4中間'],
    '國父紀念館' => ['3與4中間', '5'],
    '南港展覽館' => ['1', '2', '5與6中間', '2A'],
    '紅樹林' => ['1'],
    _ =>
      raw == '單一出口'
          ? ['單一']
          : RegExp(
              r'出口(M?\d+[A-Z]?)|(\d+[A-Z]?)出口',
            ).allMatches(raw).map((m) => m[1] ?? m[2]!).toSet().toList(),
  };
}

int metroFare(String a, String b) {
  final j = _names.indexOf(b) * 2;
  return int.parse(_tables[2][_names.indexOf(a)].substring(j, j + 2));
}

typedef _Node = (String, String);
typedef MetroLeg = ({String service, List<String> stops});
final _track = _makeTrack();
Map<String, List<(String, String, int)>> _makeTrack() {
  final edges = <String, List<(String, String, int)>>{};
  for (final service in _services.entries) {
    for (final e in service.value) {
      final int time = e[2] + e[3];
      (edges[e[0]] ??= []).add((e[1], service.key, time));
      (edges[e[1]] ??= []).add((e[0], service.key, time));
    }
  }
  return edges;
}

// Keep the arriving service in the search state so a closed interchange
// can still be passed without changing trains.
(int, List<MetroLeg>)? metroRoute(
  String a,
  String b,
  Set<String> avoid, {
  Map<String, LiftReport> reports = const {},
}) => _route(
  a,
  b,
  avoid,
  _track,
  300,
  noStop: (service, n) {
    final report = reports[n];
    return report != null &&
        (n != a && n != b || _usableExits(n, service, report).isEmpty);
  },
);

(int, List<MetroLeg>)? _route(
  String a,
  String b,
  Set<String> avoid,
  Map<String, List<(String, String, int)>> track,
  int transferCost, {
  bool Function(String service, String station)? closed,
  bool Function(String service, String from, String to)? blocked,
  bool Function(String service, String station)? noStop,
}) {
  if (a == b || avoid.contains(a) || avoid.contains(b)) return null;
  final start = (a, '');
  final cost = {start: 0}, parent = <_Node, _Node>{};
  final queue = {start};
  while (queue.isNotEmpty) {
    final u = queue.reduce((p, q) => cost[p]! <= cost[q]! ? p : q);
    queue.remove(u);
    if (u.$1 == b) {
      final path = [u];
      while (path.last != start) {
        path.add(parent[path.last]!);
      }
      final legs = <MetroLeg>[];
      for (var i = path.length - 2; i >= 0; i--) {
        final v = path[i];
        if (legs.isEmpty || legs.last.service != v.$2) {
          legs.add((service: v.$2, stops: [path[i + 1].$1]));
        }
        legs.last.stops.add(v.$1);
      }
      return (cost[u]!, legs);
    }
    for (final e in track[u.$1] ?? const <(String, String, int)>[]) {
      final change = u != start && e.$2 != u.$2;
      if (change && avoid.contains(u.$1)) continue;
      if (blocked?.call(e.$2, u.$1, e.$1) == true) continue;
      if (closed != null && (closed(e.$2, u.$1) || closed(e.$2, e.$1))) {
        continue;
      }
      if (noStop != null &&
          ((change && noStop(u.$2, u.$1)) ||
              ((change || u == start) && noStop(e.$2, u.$1)) ||
              (e.$1 == b && noStop(e.$2, b)))) {
        continue;
      }
      final v = (e.$1, e.$2);
      final next = cost[u]! + e.$3 + (change ? transferCost : 0);
      if (next < (cost[v] ?? 1 << 30)) {
        cost[v] = next;
        parent[v] = u;
        queue.add(v);
      }
    }
  }
  return null;
}

class MetroPlanner extends StatefulWidget {
  const MetroPlanner({
    super.key,
    this.initialStation = '西門',
    this.destinationStation,
  });
  final String initialStation;
  final String? destinationStation;
  @override
  State<MetroPlanner> createState() => _MetroPlannerState();
}

class _MetroPlannerState extends State<MetroPlanner> {
  late String a = widget.initialStation,
      b = widget.destinationStation ?? (a == '台北101/世貿' ? '西門' : '台北101/世貿');
  final manual = <String>{};
  final reports = <String, LiftReport>{};
  bool busy = false;
  String status = '離線規劃 · 尚未查詢停機，請確認現場動線';
  Future<void> refresh() async {
    setState(() => busy = true);
    final message = await _updateLiftReports(reports);
    if (!mounted) return;
    setState(() {
      busy = false;
      status = message;
    });
  }

  Future<void> pick(String label, ValueChanged<String> choose) async {
    String q = '', line = '';
    final n = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) {
          final stops = line.isEmpty
              ? _names
              : <String>{
                  for (final e in _services[line]!) ...<String>[e[0], e[1]],
                };
          final filtered = stops
              .where(
                (n) => _station(
                  '$n${metroStations[n]![0]}',
                ).toUpperCase().contains(q),
              )
              .toList();
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(ctx).bottom,
            ),
            child: Column(
              children: [
                ListTile(
                  title: Text(label),
                  trailing: CloseButton(onPressed: () => Navigator.pop(ctx)),
                ),
                TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: '站名或車站編號',
                  ),
                  onChanged: (s) => update(() => q = _station(s).toUpperCase()),
                ),
                DropdownButton<String>(
                  value: line,
                  items: [
                    for (final v in ['', ..._services.keys])
                      DropdownMenuItem(
                        value: v,
                        child: Text(v.isEmpty ? '全部車站' : v),
                      ),
                  ],
                  onChanged: (v) => update(() => line = v!),
                ),
                Expanded(
                  child: filtered.isEmpty
                      ? const Center(child: Text('查無車站'))
                      : ListView.builder(
                          itemCount: filtered.length,
                          itemBuilder: (_, i) => ListTile(
                            title: Text(filtered[i]),
                            subtitle: Text(metroStations[filtered[i]]![0]),
                            onTap: () => Navigator.pop(ctx, filtered[i]),
                          ),
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (mounted && n != null) setState(() => choose(n));
  }

  Widget station(String n, String role, {String? before, String? after}) {
    final r = reports[n];
    return Card(
      elevation: 0,
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.accessible, color: teal),
            title: Text('$role · $n'),
            subtitle: Text(
              '電梯或坡道 · ${metroStations[n]![1]}${r == null ? "" : "\n需確認 · ${r.uncertain ? "位置不明" : r.blocked.join("、")}"}',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _access(context, [], n, reports[n]),
          ),
          if (before != null || after != null)
            ExpansionTile(
              title: const Text('分段核對無障礙動線'),
              children: [
                ListTile(title: Text(accessSteps(n, before, after, r))),
              ],
            ),
          if (role == '轉乘')
            TextButton(
              onPressed: () => setState(() => manual.add(n)),
              child: Text('避開 $n 轉乘'),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final avoid = {
      ...manual,
      for (final e in reports.entries)
        if (e.key != a && e.key != b ||
            e.value.uncertain ||
            e.value.blocked.containsAll(_exits[e.key]!))
          e.key,
    };
    final route = metroRoute(a, b, avoid, reports: reports);
    return Scaffold(
      appBar: AppBar(title: const Text('捷運選站與無障礙改道')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                for (final first in [true, false]) ...[
                  if (!first)
                    IconButton(
                      tooltip: '交換起訖',
                      onPressed: () => setState(() {
                        final previous = a;
                        a = b;
                        b = previous;
                      }),
                      icon: const Icon(Icons.swap_horiz),
                    ),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => first
                          ? pick('選擇起點', (v) => a = v)
                          : pick('選擇終點', (v) => b = v),
                      child: Text(first ? '起點\n$a' : '終點\n$b'),
                    ),
                  ),
                ],
              ],
            ),
            Wrap(
              spacing: 8,
              children: [
                TextButton.icon(
                  onPressed: busy ? null : refresh,
                  icon: const Icon(Icons.sync),
                  label: const Text('查詢停機並改道'),
                ),
                TextButton.icon(
                  onPressed: () => pick('避開進出或轉乘', manual.add),
                  icon: const Icon(Icons.block),
                  label: const Text('排除車站'),
                ),
                for (final n in manual)
                  InputChip(
                    label: Text(n),
                    onDeleted: () => setState(() => manual.remove(n)),
                  ),
              ],
            ),
            if (busy) const LinearProgressIndicator(),
            Text(status),
            if (reports.isNotEmpty)
              ExpansionTile(
                title: Text('需確認的車站 · ${reports.length}'),
                children: [for (final n in reports.keys) station(n, '異常或保養')],
              ),
            const Divider(height: 28),
            if (route == null)
              Text(a == b ? '請選擇不同車站' : '無可確認的替代路線，請更換起訖或洽站務人員。')
            else ...[
              _InfoStrip(
                '${avoid.isEmpty ? "建議" : "替代"}路線 · 約 ${(route.$1 / 60).ceil()} 分 · 全票 ${metroFare(a, b)} 元',
                icon: Icons.route,
              ),
              const Text('轉乘每次估 5 分，不含候車。排除站可搭車通過。未核實全程無階梯，請先確認月臺連通。'),
            ],
            station(a, '起點', after: route?.$2.first.service),
            if (route != null)
              for (final (index, leg) in route.$2.indexed) ...[
                if (index > 0)
                  station(
                    leg.stops.first,
                    '轉乘',
                    before: route.$2[index - 1].service,
                    after: leg.service,
                  ),
                ExpansionTile(
                  leading: const Icon(Icons.train, color: blue),
                  title: Text(leg.service),
                  subtitle: Text(
                    '${leg.stops.first} → ${leg.stops.last} · ${leg.stops.length - 1} 站',
                  ),
                  children: [
                    for (final n in leg.stops)
                      ListTile(
                        title: Text(n),
                        onTap: () => _access(context, [], n, reports[n]),
                      ),
                  ],
                ),
              ],
            station(b, '終點', before: route?.$2.last.service),
            const Text('資料來源　臺北市資料大平臺 · 北捷設施、票價及相鄰站行駛時間'),
          ],
        ),
      ),
    );
  }
}
