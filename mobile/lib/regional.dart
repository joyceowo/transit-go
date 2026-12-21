part of 'main.dart';

// Operator sources and coverage are documented in docs/metro-sources.md.
const _common = [
  'V01 紅樹林',
  'V02 竿蓁林',
  'V03 淡金鄧公',
  'V04 淡江大學',
  'V05 淡金北新',
  'V06 新市一路',
  'V07 淡水行政中心',
  'V08 濱海義山',
  'V09 濱海沙崙',
];
const _regional = {
  '淡海輕軌 · 綠山線': [..._common, 'V10 淡海新市鎮', 'V11 崁頂'],
  '淡海輕軌 · 藍海線': [..._common, 'V28 台北海洋大學', 'V27 沙崙', 'V26 淡水漁人碼頭'],
  '機場捷運 · 普通車 A1–A22': [
    'A1 台北車站',
    'A2 三重',
    'A3 新北產業園區',
    'A4 新莊副都心',
    'A5 泰山',
    'A6 泰山貴和',
    'A7 體育大學',
    'A8 長庚醫院',
    'A9 林口',
    'A10 山鼻',
    'A11 坑口',
    'A12 機場第一航廈',
    'A13 機場第二航廈',
    'A14a 機場旅館',
    'A15 大園',
    'A16 橫山',
    'A17 領航',
    'A18 高鐵桃園',
    'A19 桃園體育園區',
    'A20 興南',
    'A21 環北',
    'A22 老街溪',
  ],
  '安坑輕軌': [
    'K01 雙城',
    'K02 玫瑰中國城',
    'K03 台北小城',
    'K04 耕莘安康院區',
    'K05 景文科大',
    'K06 安康',
    'K07 陽光運動公園',
    'K08 新和國小',
    'K09 十四張',
  ],
  '臺鐵 · 汐止–樹林': [
    '0960 汐止',
    '0970 汐科',
    '0980 南港',
    '0990 松山',
    '1000 台北車站',
    '1010 萬華',
    '1020 板橋',
    '1030 浮洲',
    '1040 樹林',
  ],
};
final _codes = _stationCodes();
Map<String, String> _stationCodes() {
  final codes = <String, String>{
    for (final s in metroStations.entries) s.key: s.value[0] as String,
  };
  for (final line in _regional.values) {
    for (final stop in line) {
      final n = _stopName(stop);
      codes[n] = {
        ...?codes[n]?.split(' / '),
        stop.split(' ').first,
      }.join(' / ');
    }
  }
  return codes;
}

String _stopName(String stop) => stop.split(' ').last;

// Each edge costs one stop. Keep this separate from timed metro edges.
final _regionalTrack = _buildRegional();
Map<String, List<(String, String, int)>> _buildRegional() {
  final track = {
    for (final e in _track.entries)
      e.key: [for (final edge in e.value) (edge.$1, edge.$2, 1)],
  };
  for (final line in _regional.entries) {
    final names = line.value.map(_stopName).toList();
    for (var i = 1; i < names.length; i++) {
      final a = names[i - 1], b = names[i];
      (track[a] ??= []).add((b, line.key, 1));
      (track[b] ??= []).add((a, line.key, 1));
    }
  }
  return track;
}

class RegionalNetwork extends StatefulWidget {
  const RegionalNetwork({
    super.key,
    required this.plan,
    this.initialFrom = '紅樹林',
    this.initialTo = '崁頂',
    this.openOfficial,
    this.query,
  });
  final String initialFrom, initialTo;
  final Query? query;
  final void Function(int, int) plan;
  final void Function(BuildContext, int, String, String)? openOfficial;
  @override
  State<RegionalNetwork> createState() => _RegionalNetworkState();
}

class _RegionalNetworkState extends State<RegionalNetwork> {
  late String from = widget.initialFrom, to = widget.initialTo;
  bool access = false, busy = false;
  final reports = <String, LiftReport>{};
  final avoid = <String>{};
  final alerts = <String, List<Json>>{};
  final alertClocks = <String, Duration>{};
  String liftStatus = '尚未查詢停機', alertStatus = '';
  Timer? monitor;
  void watch(bool enabled) {
    monitor?.cancel();
    setState(() {
      monitor = enabled
          ? Timer.periodic(const Duration(minutes: 2), (_) {
              if (!busy &&
                  ModalRoute.of(context)?.isCurrent == true &&
                  WidgetsBinding.instance.lifecycleState ==
                      AppLifecycleState.resumed) {
                refresh();
              }
            })
          : null;
    });
    if (enabled) refresh();
  }

  @override
  void dispose() {
    monitor?.cancel();
    super.dispose();
  }

  (String, String, bool, String)? checkedRoute;
  (String, String, bool, String) get selection =>
      (from, to, access, avoid.join('/'));
  RailClosures restrictions() {
    final result = RailClosures();
    for (final entry in alerts.entries) {
      final now = appNow().add(alertClocks[entry.key] ?? Duration.zero);
      for (final row in entry.value) {
        result.add(entry.key, row, now);
      }
    }
    return result;
  }

  List<MetroLeg> route(RailClosures rules) => regionalRoute(
    from,
    to,
    avoid: avoid,
    reports: access ? reports : const {},
    restrictions: rules,
  );
  Future<void> refresh() async {
    if (busy) return;
    setState(() => busy = true);
    final checked = <String>{}, unknown = <String>{};
    final pair = (from, to);
    try {
      final lifts = access ? _updateLiftReports(reports) : null;
      if (lifts != null) liftStatus = await lifts;
      if (!mounted || pair != (from, to)) return;
      if (widget.query == null) {
        checkedRoute = selection;
        alertStatus = '離線模式，無法核對營運公告';
        return;
      }
      // Check the original path as well as each replacement, once per operator.
      while (mounted && pair == (from, to)) {
        final systems = {
          for (final leg in [
            ...route(RailClosures()),
            ...route(restrictions()),
          ])
            _operator(leg.service),
        }.difference(checked);
        if (systems.isEmpty) break;
        checked.addAll(systems);
        await Future.wait(
          systems.map((system) async {
            try {
              final data = await widget.query!('official/alerts/$system', null);
              if (data['source'] != (system == 'NTMC' ? 'NTMC' : 'Tdx') ||
                  data['rows'] is! List) {
                throw const FormatException();
              }
              alerts[system] = (data['rows'] as List).cast<Json>().toList();
              alertClocks[system] = RailClosures.clockOffset(data, appNow());
              if (system == 'NTMC' &&
                  alerts[system]!.any(
                    (row) =>
                        row['restriction'] == null &&
                        row['avoidIfPossible'] != true,
                  )) {
                unknown.add('環狀線（${alerts[system]!.first['description']}）');
              }
            } catch (_) {
              unknown.add(system == 'NTMC' ? '環狀線' : system);
            }
          }),
        );
      }
      if (pair == (from, to)) {
        checkedRoute = selection;
        final count = checked.fold<int>(
          0,
          (n, s) => n + (alerts[s]?.length ?? 0),
        );
        alertStatus =
            '${taipei(appNow().toUtc().toIso8601String())} · 公告 $count 則 · 依有效公告檢查路線'
            '${unknown.isEmpty ? "" : "\n${unknown.join("、")} 狀態未知，保留上次限制"}';
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> pick(bool start) async {
    var query = '';
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) {
          final stops = _codes.keys
              .where(
                (n) => _station('$n${_codes[n]}').toUpperCase().contains(query),
              )
              .toList();
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(ctx).bottom,
            ),
            child: Column(
              children: [
                TextField(
                  autofocus: true,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    labelText: start ? '搜尋起站或站碼' : '搜尋迄站或站碼',
                  ),
                  onChanged: (v) =>
                      update(() => query = _station(v.trim()).toUpperCase()),
                ),
                if (stops.isEmpty) const ListTile(title: Text('查無符合的車站')),
                Expanded(
                  child: ListView.builder(
                    itemCount: stops.length,
                    itemBuilder: (_, i) {
                      final name = stops[i];
                      return ListTile(
                        title: Text(name),
                        subtitle: Text(_codes[name]!),
                        enabled: name != (start ? to : from),
                        onTap: () => Navigator.pop(ctx, name),
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      if (start) {
        from = result;
      } else {
        to = result;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final rules = restrictions();
    final legs = route(rules);
    final changed =
        legs.map((l) => '${l.service}${l.stops}').join('|') !=
        route(RailClosures()).map((l) => '${l.service}${l.stops}').join('|');
    final busStops = {'板橋車站': '板橋', '臺北車站': '台北車站'};
    final count = legs.fold<int>(0, (n, l) => n + l.stops.length - 1);
    return Scaffold(
      appBar: AppBar(
        title: const Text('整合路網'),
        actions: [
          IconButton(
            tooltip: '無障礙動線',
            isSelected: access,
            icon: const Icon(Icons.accessible),
            onPressed: busy ? null : () => setState(() => access = !access),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (legs.isNotEmpty &&
              legs.every((l) => _services.containsKey(l.service)) &&
              from != to) ...[
            _PageHero('$from → $to', '站間查詢 · 不含候車與步行'),
            _Metrics([
              ('站數', '$count 站'),
              ('轉乘', '${legs.length - 1} 次'),
              ('全票（單程）', '${metroFare(from, to)} 元'),
            ]),
          ] else
            const Text('依站數與轉乘次數規劃，未計步行、候車及票價。請核對班次。'),
          Wrap(
            spacing: 6,
            children: [
              for (final line in [
                ..._regional.entries.where((e) => !e.key.startsWith('機場')),
                const MapEntry('機場捷運 · 普通車 A1–A9', ['A1 台北車站', 'A9 林口']),
                ..._regional.entries.where((e) => e.key.startsWith('機場')),
              ])
                ActionChip(
                  label: Text(line.key),
                  onPressed: () => setState(() {
                    from = _stopName(line.value.first);
                    to = _stopName(line.value.last);
                  }),
                ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => pick(true),
                  child: Text('起站\n$from'),
                ),
              ),
              IconButton(
                tooltip: '交換起迄站',
                icon: const Icon(Icons.swap_horiz),
                onPressed: () => setState(() {
                  final previous = from;
                  from = to;
                  to = previous;
                }),
              ),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => pick(false),
                  child: Text('迄站\n$to'),
                ),
              ),
            ],
          ),
          if (busy) const LinearProgressIndicator(),
          if (access) ...[
            Text('北捷無障礙動線 · $liftStatus'),
            const Text('樓層資料供參考，轉乘與站外連通性須現場確認。'),
          ],
          if (!busy)
            TextButton.icon(
              onPressed: refresh,
              icon: const Icon(Icons.sync),
              label: Text(access ? '更新電梯與公告並改道' : '更新公告並自動改道'),
            ),
          if (checkedRoute == selection)
            Text(alertStatus)
          else if (checkedRoute != null)
            const Text('路徑已變更，請重新更新公告。'),
          if (widget.query != null && checkedRoute != null)
            SwitchListTile(
              value: monitor != null,
              onChanged: watch,
              title: const Text('停留本頁時每兩分鐘自動檢查改道'),
            ),
          if (access && reports.isNotEmpty)
            for (final n in {
              from,
              to,
              ...regionalRoute(from, to).skip(1).map((l) => l.stops.first),
            })
              if (reports.containsKey(n)) Text('$n 電梯或出口受限，請向站務確認。'),
          for (final reason in rules.reasons) Text(reason),
          if (rules.avoidCircular &&
              legs.any((l) => _operator(l.service) == 'NTMC'))
            const _InfoStrip('查無繞開環狀線的方案。以下站序可能受影響，請先向站務確認。')
          else if (changed && legs.isNotEmpty)
            const _InfoStrip('已依營運公告自動改道'),
          for (final n in avoid)
            ActionChip(
              label: Text('恢復 $n 轉乘'),
              onPressed: () => setState(() => avoid.remove(n)),
            ),
          if (legs.isEmpty)
            const Text('目前限制下無可用站序，請改選鄰站或其他交通方式')
          else ...[
            _InfoStrip('$count 站 · 轉乘 ${legs.length - 1} 次', icon: Icons.route),
            if (access)
              for (var i = 0; i <= legs.length; i++)
                _accessTile(
                  i == 0 ? null : legs[i - 1],
                  i == legs.length ? null : legs[i],
                ),
            for (final (index, leg) in legs.indexed)
              Card(
                child: ExpansionTile(
                  key: ValueKey((from, to, index)),
                  initiallyExpanded: legs.length == 1,
                  title: Text('${index == 0 ? "搭乘" : "轉乘"} ${leg.service}'),
                  subtitle: Text(
                    '${leg.stops.first} → ${leg.stops.last} · ${leg.stops.length - 1} 站',
                  ),
                  children: [
                    if (_regional.containsKey(leg.service) &&
                        widget.openOfficial != null)
                      ListTile(
                        leading: const Icon(Icons.schedule),
                        title: const Text('即時班次、首末班與票價'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () {
                          final line = _regional[leg.service]!;
                          final fromCode = line
                              .firstWhere(
                                (stop) => _stopName(stop) == leg.stops.first,
                              )
                              .split(' ')
                              .first;
                          final toCode = line
                              .firstWhere(
                                (stop) => _stopName(stop) == leg.stops.last,
                              )
                              .split(' ')
                              .first;
                          final mode = switch (fromCode[0]) {
                            '0' || '1' => 2,
                            'K' => 4,
                            'A' => 5,
                            _ => 3,
                          };
                          widget.openOfficial!(context, mode, fromCode, toCode);
                        },
                      ),
                    for (final (i, n) in leg.stops.indexed)
                      ListTile(
                        leading: Icon(
                          i == 0 || i == leg.stops.length - 1
                              ? Icons.radio_button_checked
                              : Icons.circle_outlined,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        title: Text(n),
                        subtitle: Text(_codes[n]!),
                        trailing: i == 0 || i == leg.stops.length - 1
                            ? null
                            : IconButton(
                                tooltip: '以$n為迄站',
                                icon: const Icon(Icons.flag_outlined),
                                onPressed: () => setState(() => to = n),
                              ),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            Text('沿線公車接駁', style: Theme.of(context).textTheme.titleMedium),
            const Text('依同名樞紐列出示意路線，點選方向查詢。站牌位置與步行距離請另確認。'),
            ..._connections(legs.expand((l) => l.stops).toSet(), busStops),
          ],
        ],
      ),
    );
  }

  Widget _accessTile(MetroLeg? before, MetroLeg? after) {
    final n = before?.stops.last ?? after!.stops.first;
    return ExpansionTile(
      leading: const Icon(Icons.elevator_outlined),
      title: Text(
        '${before == null
            ? "進站"
            : after == null
            ? "出站"
            : "轉乘"} · $n',
      ),
      subtitle: Text(
        [
          if (before != null) _railLine(before.service),
          if (after != null) _railLine(after.service),
        ].join(' → '),
      ),
      children: [
        ListTile(
          title: Text(
            accessSteps(n, before?.service, after?.service, reports[n]),
          ),
        ),
        if (before != null && after != null)
          TextButton(
            onPressed: () => setState(() => avoid.add(n)),
            child: Text('避開 $n 轉乘'),
          ),
      ],
    );
  }

  List<Widget> _connections(Set<String> stops, Map<String, String> aliases) {
    final links = <Widget>[];
    for (final line in _busLines) {
      for (final i in line.$2) {
        if (!stops.contains(aliases[label(i)] ?? label(i))) continue;
        for (final end in [line.$2.first, line.$2.last]) {
          if (i == end) continue;
          links.add(
            ListTile(
              leading: const Icon(Icons.directions_bus_outlined),
              title: Text('${line.$1} · ${label(i)} → ${label(end)}'),
              onTap: () {
                Navigator.pop(context);
                widget.plan(i, end);
              },
            ),
          );
        }
      }
    }
    return links.isEmpty ? [const Text('沿線未收錄 307、235、939 接駁點')] : links;
  }
}
