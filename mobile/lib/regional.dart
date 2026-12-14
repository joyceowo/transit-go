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
  '機場捷運 · 普通車 A1–A9': [
    'A1 台北車站',
    'A2 三重',
    'A3 新北產業園區',
    'A4 新莊副都心',
    'A5 泰山',
    'A6 泰山貴和',
    'A7 體育大學',
    'A8 長庚醫院',
    'A9 林口',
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
};
final _codes = <String, String>{
  for (final s in metroStations.entries) s.key: s.value[0] as String,
  for (final line in _regional.values)
    for (final stop in line)
      _stopName(stop): [
        stop.split(' ').first,
        if (metroStations.containsKey(_stopName(stop)))
          metroStations[_stopName(stop)]![0],
      ].join(' / '),
};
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

List<MetroLeg> regionalRoute(String a, String b) =>
    _route(a, b, {}, _regionalTrack, 4)?.$2 ?? [];

class RegionalNetwork extends StatefulWidget {
  const RegionalNetwork({super.key, required this.plan, this.openOfficial});
  final void Function(int, int) plan;
  final void Function(BuildContext, int, String, String)? openOfficial;
  @override
  State<RegionalNetwork> createState() => _RegionalNetworkState();
}

class _RegionalNetworkState extends State<RegionalNetwork> {
  String from = '紅樹林', to = '崁頂';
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
    final legs = regionalRoute(from, to);
    final busStops = {'板橋車站': '板橋', '臺北車站': '台北車站'};
    final count = legs.fold<int>(0, (n, l) => n + l.stops.length - 1);
    return Scaffold(
      appBar: AppBar(title: const Text('整合路網')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const _SectionBand('軌道站序'),
          const _InfoStrip('離線示意 · 機捷僅含 A1 至 A9 普通車。未計候車、步行與票價，請另查即時班次。'),
          Wrap(
            spacing: 6,
            children: [
              for (final line in _regional.entries)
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
          if (legs.isEmpty)
            const Text('此區間無可用站序')
          else ...[
            _InfoStrip('$count 站 · 轉乘 ${legs.length - 1} 次', icon: Icons.route),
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
