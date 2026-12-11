part of 'main.dart';

String taipei(String text, {bool date = false}) {
  final local = DateTime.parse(
    text,
  ).toUtc().add(const Duration(hours: 8)).toIso8601String();
  return date
      ? local.substring(5, 16).replaceFirst('T', ' ')
      : local.substring(11, 16);
}

String label(int index) => _BoardState.hubs[index]['label'] as String;

String? railMargin(List<Json> legs, DateTime now) {
  final i = legs.indexWhere(
    (e) => const {'METRO', 'TRA', 'RAIL', 'THSR'}.contains(e['mode']),
  );
  if (i < 0) return null;
  final train = DateTime.parse(legs[i]['depart']);
  var ready = now;
  for (final l in legs.take(i)) {
    if (l['mode'] == 'WAIT') continue;
    final start = DateTime.parse(l['depart']),
        end = DateTime.parse(l['arrive']);
    if (l['mode'] == 'WALK') {
      ready = ready.add(end.difference(start));
    } else if (ready.isAfter(start)) {
      return '前段班次可能趕不上，請重新規劃';
    } else {
      ready = end;
    }
  }
  final margin = train.difference(ready);
  return margin.isNegative
      ? '可能趕不上，請重新規劃'
      : '扣除前段路程後餘 ${margin.inMinutes} 分 · ${margin.inMinutes < 3 ? "時間緊迫" : "請預留進站時間"}';
}

class JourneyCard extends StatelessWidget {
  const JourneyCard({super.key, required this.row, required this.stale});
  final Json row;
  final bool stale;
  @override
  Widget build(BuildContext context) {
    final legs = (row['legs'] as List).cast<Json>();
    final changes = row['transferCount'] as int;
    final theme = Theme.of(context);
    final fare = row['price'] == null ? '票價未提供' : "NT\$ ${row['price']}";
    final summary = "${taipei(row['departure'])} → ${taipei(row['arrival'])}";
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => Scaffold(
              appBar: AppBar(title: const Text('行程詳情')),
              body: SafeArea(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(row['routeTitle'], style: theme.textTheme.titleLarge),
                    Text('$summary · $fare'),
                    const SizedBox(height: 12),
                    Text(
                      row['demo'] == true
                          ? '模擬行程 · 不可用於搭乘'
                          : 'MaaS 表定規劃 · 請以現場資訊為準',
                    ),
                    if (railMargin(legs, DateTime.now()) case final margin?)
                      Text(stale ? '趕車評估 · 資料已過期' : '表定趕車評估 · $margin'),
                    _TripTools(legs: legs, demo: row['demo'] == true),
                    for (int i = 0; i < legs.length; i++) ...[
                      if (i > 0 &&
                          DateTime.parse(legs[i]['depart'])
                                  .difference(
                                    DateTime.parse(legs[i - 1]['arrive']),
                                  )
                                  .inMinutes >
                              0)
                        Padding(
                          padding: const EdgeInsets.all(10),
                          child: Text(
                            "候車 ${DateTime.parse(legs[i]['depart']).difference(DateTime.parse(legs[i - 1]['arrive'])).inMinutes} 分",
                          ),
                        ),
                      _LegTile(leg: legs[i], demo: row['demo'] == true),
                    ],
                    ListTile(
                      leading: const Icon(Icons.flag, color: teal),
                      title: Text("${taipei(row['arrival'], date: true)} 抵達"),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.route, color: theme.colorScheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      row['routeTitle'],
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 16,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(summary, style: theme.textTheme.titleLarge),
                  Text("${row['totalDurationMinutes']} 分鐘"),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                "${changes == 0 ? '直達' : '轉乘 $changes 次'} · 步行 ${row['walkMeters']} m · $fare",
              ),
              const Divider(),
              Text(
                row['demo'] == true
                    ? '示範資料 · 查看行程'
                    : stale
                    ? '規劃已超過 90 秒，請更新'
                    : 'MaaS 表定規劃 · 查看行程',
                style: TextStyle(color: theme.colorScheme.primary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LegTile extends StatelessWidget {
  const _LegTile({required this.leg, required this.demo});
  final bool demo;
  final Json leg;
  @override
  Widget build(BuildContext context) {
    final walk = leg['mode'] == 'WALK';
    final from = leg['from'] == '' ? '起點' : leg['from'];
    final to = leg['to'] == '' ? '終點' : leg['to'];
    final enabled = leg['mode'] != 'WAIT' && _points(leg).length >= 2;
    return Card(
      elevation: 0,
      child: ListTile(
        onTap: enabled ? () => _showSegment(context, leg, demo) : null,
        trailing: enabled ? const Icon(Icons.chevron_right) : null,
        leading: Icon(
          leg['mode'] == 'WAIT'
              ? Icons.schedule
              : walk
              ? Icons.directions_walk
              : leg['mode'] == 'BUS'
              ? Icons.directions_bus
              : Icons.train,
          color: walk ? teal : blue,
        ),
        title: Text(
          "${taipei(leg['depart'])} – ${taipei(leg['arrive'])}　${leg['name']}",
        ),
        subtitle: Text(
          [
            if (leg['mode'] == 'WAIT') from else "$from → $to",
            if (leg['headsign'] != '') "往 ${leg['headsign']}",
            if (walk && leg['meters'] > 0) "${leg['meters']} m",
            if (!walk && leg['stops'] > 0) "${leg['stops']} 站",
          ].join(' · '),
        ),
      ),
    );
  }
}

const _busLines = [
  ('307', [8, 3, 0, 2], teal),
  ('235', [4, 3], blue),
  ('939', [7, 5, 6], green),
];

class NetworkPage extends StatelessWidget {
  const NetworkPage({super.key, required this.plan});
  final void Function(int, int) plan;
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      Text('跨市路線圖', style: Theme.of(context).textTheme.headlineSmall),
      FilledButton.icon(
        icon: const Icon(Icons.alt_route),
        label: const Text('整合路網 · 捷運、輕軌與公車'),
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => RegionalNetwork(plan: plan)),
        ),
      ),
      FilledButton.tonalIcon(
        icon: const Icon(Icons.accessible),
        label: const Text('捷運選站與無障礙改道'),
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const MetroPlanner()),
        ),
      ),
      const Padding(
        padding: EdgeInsets.symmetric(vertical: 10),
        child: Text('主要站點示意 · 選擇方向查詢實際班次'),
      ),
      for (final line in _busLines)
        Card(
          elevation: 0,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '公車 ${line.$1}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    for (final i in line.$2)
                      Expanded(
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Divider(
                                    color: i == line.$2.first
                                        ? Colors.transparent
                                        : line.$3,
                                    thickness: 3,
                                  ),
                                ),
                                Icon(
                                  Icons.circle_outlined,
                                  color: line.$3,
                                  size: 16,
                                ),
                                Expanded(
                                  child: Divider(
                                    color: i == line.$2.last
                                        ? Colors.transparent
                                        : line.$3,
                                    thickness: 3,
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              label(i),
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  children: [
                    FilledButton.tonal(
                      onPressed: () => plan(line.$2.first, line.$2.last),
                      child: Text('往${label(line.$2.last)}'),
                    ),
                    TextButton(
                      onPressed: () => plan(line.$2.last, line.$2.first),
                      child: Text('往${label(line.$2.first)}'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      const SizedBox(height: 8),
      ListTile(
        leading: const Icon(Icons.subway),
        title: const Text('臺北車站 → 台北101／世貿'),
        subtitle: const Text('查詢捷運與公車方案'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => plan(0, 1),
      ),
      ListTile(
        leading: const Icon(Icons.train),
        title: const Text('板橋車站 → 南港車站'),
        subtitle: const Text('查詢跨區交通方案'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => plan(8, 9),
      ),
    ],
  );
}

class _CommutePage extends StatelessWidget {
  const _CommutePage({required this.owner});
  final _GreenWayState owner;
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      Text('我的通勤', style: Theme.of(context).textTheme.headlineSmall),
      FilledButton.tonalIcon(
        icon: const Icon(Icons.schedule),
        label: const Text('上班時間、TPASS 與離線時刻表'),
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => CommuteTools(prefs: owner.widget.prefs),
          ),
        ),
      ),
      const SizedBox(height: 16),
      _ShortcutSettings(owner: owner),
      Text('收藏路線', style: Theme.of(context).textTheme.titleMedium),
      if (owner.saved.isEmpty)
        const Card(
          elevation: 0,
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Text('在路線規劃點選星號，即可儲存常用起訖點。'),
          ),
        ),
      for (final key in owner.saved) pair(key),
      if (owner.savedStops.isNotEmpty)
        Text('收藏站牌', style: Theme.of(context).textTheme.titleMedium),
      for (final key in owner.savedStops) stopTile(key),
      const SizedBox(height: 16),
      Text('步行速度', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 10),
      SegmentedButton<int>(
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(value: 0, label: Text('慢速 60')),
          ButtonSegment(value: 1, label: Text('標準 75')),
          ButtonSegment(value: 2, label: Text('快速 90')),
        ],
        selected: {owner.speed},
        onSelectionChanged: (v) => owner.chooseSpeed(v.first),
      ),
      const SizedBox(height: 8),
      const Text('每分鐘公尺數 · 影響趕車判定與步行範圍'),
      SwitchListTile(
        title: const Text('深色模式'),
        value: owner.dark,
        onChanged: owner.changeDark,
      ),
      const Divider(),
      const Text('收藏與偏好只保存在此裝置。'),
    ],
  );
  Widget pair(String key) {
    final ids = readPair(key);
    return Card(
      elevation: 0,
      child: ListTile(
        leading: const Icon(Icons.route),
        title: Text('${ids.first['label']} → ${ids.last['label']}'),
        onTap: () => owner.route(ids.first, ids.last),
        trailing: IconButton(
          tooltip: '取消收藏',
          icon: const Icon(Icons.star, color: teal),
          onPressed: () => owner.togglePair(key),
        ),
      ),
    );
  }

  Widget stopTile(String key) {
    final s = jsonDecode(key) as Json;
    return ListTile(
      leading: const Icon(Icons.directions_bus, color: blue),
      title: Text("${s['route'].split('/').last} · ${s['name']}"),
      subtitle: Text("${s['direction'] == 0 ? '去程' : '返程'} ${s['pattern']}"),
      onTap: () => owner.openStop(key),
      trailing: IconButton(
        tooltip: '移除站牌',
        onPressed: () => owner.toggleStop(key),
        icon: const Icon(Icons.star, color: teal),
      ),
    );
  }
}
