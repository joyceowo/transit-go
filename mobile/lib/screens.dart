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
  const JourneyCard({
    super.key,
    required this.row,
    required this.stale,
    this.pin,
    this.changeService,
    this.modes,
  });
  final Json row;
  final bool stale;
  final VoidCallback? pin;
  final ValueChanged<bool>? changeService;
  final List<String>? modes;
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
            builder: (detailContext) => Scaffold(
              appBar: AppBar(
                title: const Text('行程詳情'),
                actions: [
                  if (pin != null)
                    IconButton(
                      tooltip: '釘選到首頁',
                      icon: const Icon(Icons.push_pin_outlined),
                      onPressed: () async {
                        final yes = await showModalBottomSheet<bool>(
                          context: detailContext,
                          showDragHandle: true,
                          useSafeArea: true,
                          builder: (ctx) => Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  '釘選到首頁',
                                  style: Theme.of(ctx).textTheme.titleLarge,
                                ),
                                Text(row['routeTitle']),
                                const _InfoStrip('儲存這組起訖點，下次開啟時重新查詢班次。'),
                                FilledButton(
                                  onPressed: () => Navigator.pop(ctx, true),
                                  child: const Text('釘選'),
                                ),
                              ],
                            ),
                          ),
                        );
                        if (yes == true && detailContext.mounted) {
                          pin!();
                          ScaffoldMessenger.of(detailContext).showSnackBar(
                            const SnackBar(content: Text('已釘選到接力首頁')),
                          );
                        }
                      },
                    ),
                  if (changeService != null)
                    IconButton(
                      tooltip: '換一班',
                      icon: const Icon(Icons.swap_horiz),
                      onPressed: () async {
                        final n = await _chooseOption(detailContext, '換一班', [
                          '查詢較早出發',
                          '查詢較晚出發',
                        ], -1);
                        if (n != null && detailContext.mounted) {
                          Navigator.pop(detailContext);
                          changeService!(n == 1);
                        }
                      },
                    ),
                ],
              ),
              bottomNavigationBar: legs.any(_rideLeg)
                  ? SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                        child: FilledButton.icon(
                          onPressed: () => context
                              .findAncestorStateOfType<_GreenWayState>()!
                              .openRide(
                                legs: legs,
                                demo: row['demo'] == true,
                                modes: modes,
                              ),
                          icon: const Icon(Icons.navigation_outlined),
                          label: const Text('開始乘車'),
                        ),
                      ),
                    )
                  : null,
              body: SafeArea(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(row['routeTitle'], style: theme.textTheme.titleLarge),
                    _Metrics([
                      ('抵達', taipei(row['arrival'])),
                      ('全程', "${row['totalDurationMinutes']} 分"),
                      ('票價', fare),
                    ]),
                    const SizedBox(height: 12),
                    _InfoStrip(
                      row['demo'] == true
                          ? '模擬行程 · 不可用於搭乘'
                          : 'MaaS 表定規劃 · 請以現場資訊為準',
                    ),
                    if (railMargin(legs, DateTime.now()) case final margin?)
                      _InfoStrip(
                        stale ? '趕車評估 · 資料已過期' : '表定趕車評估 · $margin',
                        icon: Icons.schedule,
                      ),
                    _TripTools(
                      legs: legs,
                      demo: row['demo'] == true,
                      showStart: false,
                    ),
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
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final leg in legs.where(_rideLeg))
                    Container(
                      decoration: BoxDecoration(
                        color: leg['mode'] == 'BUS'
                            ? const Color(0xff3f565c)
                            : const Color(0xff1763cf),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      child: Text(
                        '${leg['mode'] == 'BUS' ? '公車' : '軌道'} · ${leg['name']}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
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
    final wait = leg['mode'] == 'WAIT';
    final color = Theme.of(context).colorScheme;
    final tone = walk || wait
        ? color.primary
        : leg['mode'] == 'BUS'
        ? color.onSurfaceVariant
        : color.secondary;
    return Material(
      color: color.surface,
      child: InkWell(
        onTap: enabled ? () => _showSegment(context, leg, demo) : null,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 54,
                child: Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(
                    taipei(leg['depart']),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: tone, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
              SizedBox(
                width: 20,
                child: Stack(
                  alignment: Alignment.topCenter,
                  children: [
                    Container(width: 3, color: tone.withAlpha(150)),
                    Padding(
                      padding: const EdgeInsets.only(top: 18),
                      child: Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: color.surface,
                          border: Border.all(color: tone, width: 3),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 12, 4, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        leg['name'],
                        style: TextStyle(
                          color: tone,
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                      Text(wait ? from : '$from → $to'),
                      Text(
                        [
                          '${taipei(leg['depart'])} – ${taipei(leg['arrive'])}',
                          if (leg['headsign'] != '') "往 ${leg['headsign']}",
                          if (walk && leg['meters'] > 0) "${leg['meters']} m",
                          if (!walk && leg['stops'] > 0) "${leg['stops']} 站",
                        ].join(' · '),
                        style: TextStyle(
                          color: color.onSurfaceVariant,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (enabled)
                const Center(child: Icon(Icons.chevron_right, size: 18)),
            ],
          ),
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

class NetworkPage extends StatefulWidget {
  const NetworkPage({
    super.key,
    required this.plan,
    this.openOfficial,
    this.openRegionalOfficial,
  });
  final void Function(int, int) plan;
  final void Function(BuildContext)? openOfficial;
  final void Function(BuildContext, int, String, String)? openRegionalOfficial;
  @override
  State<NetworkPage> createState() => _NetworkPageState();
}

class _NetworkPageState extends State<NetworkPage> {
  int section = 0;
  String busQuery = '';
  void plan(int a, int b) => widget.plan(a, b);
  bool matchesBus((String, List<int>, Color) line) =>
      line.$1.contains(busQuery) ||
      line.$2.any(
        (i) => label(
          i,
        ).replaceAll('臺', '台').contains(busQuery.replaceAll('臺', '台')),
      );
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(12),
    children: [
      SegmentedButton<int>(
        showSelectedIcon: false,
        selected: {section},
        segments: const [
          ButtonSegment(value: 0, label: Text('路網圖')),
          ButtonSegment(value: 1, label: Text('公車')),
          ButtonSegment(value: 2, label: Text('軌道')),
          ButtonSegment(value: 3, label: Text('票價')),
        ],
        onSelectionChanged: (v) => setState(() => section = v.first),
      ),
      const SizedBox(height: 8),
      if (section == 0) ...[
        const _NetworkDiagram(),
        const _InfoStrip('雙指可放大，點車站查詢起訖與票價。路網圖標示主要車站與轉乘點。'),
      ],
      if (section == 0 || section == 2)
        FilledButton.icon(
          icon: const Icon(Icons.alt_route),
          label: const Text('整合路網 · 捷運、輕軌與公車'),
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => RegionalNetwork(
                plan: plan,
                openOfficial: widget.openRegionalOfficial,
              ),
            ),
          ),
        ),
      if (section == 0 || section == 2 || section == 3)
        FilledButton.tonalIcon(
          icon: const Icon(Icons.accessible),
          label: const Text('捷運選站與無障礙改道'),
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const MetroPlanner()),
          ),
        ),
      if ((section == 2 || section == 3) && widget.openOfficial != null)
        OutlinedButton.icon(
          icon: const Icon(Icons.event_note),
          label: const Text('官方班表與票價'),
          onPressed: () => widget.openOfficial!(context),
        ),
      if (section == 1) ...[
        TextField(
          onChanged: (v) => setState(() => busQuery = v.trim()),
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            labelText: '搜尋公車路線或主要站點',
          ),
        ),
        if (!_busLines.any(matchesBus)) const _InfoStrip('查無符合的公車路線。'),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 10),
          child: Text('主要站點示意 · 選擇方向查詢實際班次'),
        ),
        for (final line in _busLines.where(matchesBus))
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
      _PageHero(
        switch (owner.widget.prefs?.getInt('workTime')) {
          final int t => _clockText(t),
          _ => '設定上班時間',
        },
        "${owner.shortcuts['住家']?['label'] ?? '住家'} → ${owner.shortcuts['公司']?['label'] ?? '公司'} · 上班通勤",
      ),
      const _SectionBand('通勤'),
      const SizedBox(height: 16),
      Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: _ShortcutSettings(owner: owner),
        ),
      ),
      Card(
        child: Column(
          children: [
            for (final tool in CommuteSection.values)
              ListTile(
                leading: _ModeIcon(tool.icon),
                title: Text(tool.label),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => CommuteTools(
                        prefs: owner.widget.prefs,
                        section: tool,
                      ),
                    ),
                  );
                  if (owner.mounted) owner.refreshCommute();
                },
              ),
            ListTile(
              leading: const _ModeIcon(Icons.campaign_outlined),
              title: const Text('營運快訊'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => _ServiceNotices(owner: owner),
                ),
              ),
            ),
          ],
        ),
      ),
      const _SectionBand('收藏與偏好'),
      Card(
        child: Column(
          children: [
            ListTile(
              leading: const _ModeIcon(Icons.star_outline),
              title: const Text('我的收藏'),
              subtitle: Text(
                '${owner.saved.length} 條接力 · ${owner.savedStops.length} 個站牌',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _openPersonal(context, '我的收藏', favorites: true),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const _ModeIcon(Icons.tune),
              title: const Text('偏好設定'),
              subtitle: const Text('步行速度、深色模式'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _openPersonal(context, '偏好設定'),
            ),
            ListTile(
              leading: const _ModeIcon(Icons.download_outlined),
              title: const Text('離線資料管理'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _open(context, '離線資料', [
                const _SectionBand('此裝置上的資料'),
                Card(
                  child: ListTile(
                    leading: const _ModeIcon(Icons.map_outlined),
                    title: const Text('整合路網圖'),
                    subtitle: Text('內建軌道站序 · ${metroStations.length} 個捷運車站'),
                  ),
                ),
                Card(
                  child: ListTile(
                    leading: const _ModeIcon(Icons.star_outline),
                    title: const Text('我的接力與收藏'),
                    subtitle: Text(
                      '${owner.saved.length} 條接力 · ${owner.savedStops.length} 個站牌',
                    ),
                  ),
                ),
                Card(
                  child: ListTile(
                    leading: const _ModeIcon(Icons.schedule),
                    title: const Text('離線時刻表'),
                    subtitle: Text(
                      "已存 ${owner.widget.prefs?.getStringList('myTimetable')?.length ?? 0} 筆",
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => CommuteTools(
                          prefs: owner.widget.prefs,
                          section: CommuteSection.schedule,
                        ),
                      ),
                    ),
                  ),
                ),
              ]),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const _ModeIcon(Icons.info_outline),
              title: const Text('什麼是接力？'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _relayHelp(context),
            ),
          ],
        ),
      ),
      const Divider(),
      const Text('收藏與偏好只保存在此裝置。'),
    ],
  );
  void _openPersonal(
    BuildContext context,
    String title, {
    bool favorites = false,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, update) {
            return Scaffold(
              appBar: AppBar(title: Text(title)),
              body: SafeArea(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: favorites
                      ? [
                          const _SectionBand('常用接力'),
                          if (owner.saved.isEmpty)
                            const Card(
                              elevation: 0,
                              child: Padding(
                                padding: EdgeInsets.all(16),
                                child: Text('在路線規劃點選星號，即可儲存常用起訖點。'),
                              ),
                            ),
                          for (final key in owner.saved)
                            _savedPair(
                              owner,
                              key,
                              afterChange: () => update(() {}),
                              beforeOpen: () => Navigator.pop(ctx),
                            ),
                          if (owner.savedStops.isNotEmpty)
                            Text(
                              '收藏站牌',
                              style: Theme.of(ctx).textTheme.titleMedium,
                            ),
                          for (final key in owner.savedStops)
                            stopTile(
                              key,
                              beforeOpen: () => Navigator.pop(ctx),
                              afterChange: () => update(() {}),
                            ),
                        ]
                      : [
                          const SizedBox(height: 16),
                          const _SectionBand('接力設定'),
                          Card(
                            child: ListTile(
                              leading: const _ModeIcon(Icons.directions_walk),
                              title: const Text('步行速度'),
                              subtitle: Text(
                                '${[60, 75, 90][owner.speed]} 公尺／分',
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () async {
                                final speed = await Navigator.push<int>(
                                  ctx,
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        _WalkSpeed(initial: owner.speed),
                                  ),
                                );
                                if (ctx.mounted && speed != null) {
                                  owner.chooseSpeed(speed);
                                  update(() {});
                                }
                              },
                            ),
                          ),
                          const _SectionBand('顯示'),
                          SwitchListTile(
                            title: const Text('深色模式'),
                            value: owner.dark,
                            onChanged: (value) {
                              owner.changeDark(value);
                              update(() {});
                            },
                          ),
                        ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget stopTile(
    String key, {
    VoidCallback? beforeOpen,
    VoidCallback? onOpen,
    VoidCallback? afterChange,
  }) {
    final s = jsonDecode(key) as Json;
    return ListTile(
      leading: const Icon(Icons.directions_bus, color: blue),
      title: Text("${s['route'].split('/').last} · ${s['name']}"),
      subtitle: Text("${s['direction'] == 0 ? '去程' : '返程'} ${s['pattern']}"),
      onTap:
          onOpen ??
          () {
            beforeOpen?.call();
            owner.openStop(key);
          },
      trailing: IconButton(
        tooltip: '移除站牌',
        onPressed: () {
          owner.toggleStop(key);
          afterChange?.call();
        },
        icon: const Icon(Icons.star, color: teal),
      ),
    );
  }
}

Widget _savedPair(
  _GreenWayState owner,
  String key, {
  VoidCallback? beforeOpen,
  VoidCallback? afterChange,
}) {
  final ids = readPair(key);
  return Card(
    elevation: 0,
    child: ListTile(
      leading: const Icon(Icons.route),
      title: Text('${ids.first['label']} → ${ids.last['label']}'),
      onTap: () {
        beforeOpen?.call();
        owner.route(ids.first, ids.last);
      },
      trailing: IconButton(
        tooltip: '取消收藏',
        icon: const Icon(Icons.star, color: teal),
        onPressed: () {
          owner.togglePair(key);
          afterChange?.call();
        },
      ),
    ),
  );
}

class _RelayMark extends StatelessWidget {
  const _RelayMark();
  @override
  Widget build(BuildContext context) => Container(
    width: 34,
    height: 34,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(9),
    ),
    child: CustomPaint(painter: _MarkPainter()),
  );
}

class _MarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final points = [
      const Offset(9, 24),
      const Offset(17, 10),
      const Offset(25, 21),
    ];
    final paint = Paint()
      ..color = teal
      ..strokeWidth = 3;
    canvas.drawLine(points[0], points[1], paint);
    canvas.drawLine(points[1], points[2], paint);
    for (var i = 0; i < points.length; i++) {
      canvas.drawCircle(points[i], 4, paint..color = [green, teal, blue][i]);
    }
  }

  @override
  bool shouldRepaint(_MarkPainter oldDelegate) => false;
}

class _RelayHome extends StatelessWidget {
  const _RelayHome({required this.owner});
  final _GreenWayState owner;

  @override
  Widget build(BuildContext context) {
    final home = owner.shortcuts['住家'], work = owner.shortcuts['公司'];
    final ready = home != null && work != null && !samePoint(home, work);
    if (ready) {
      return _Board(
        key: ValueKey((home, work, owner.preview)),
        owner: owner,
        query: owner.preview ? previewQuery : owner.widget.query,
        bus: false,
        relay: true,
      );
    }
    return ListView(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 48),
          color: Theme.of(context).appBarTheme.backgroundColor,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '你每天怎麼通勤？',
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '設定住家與公司，查詢每天的通勤路線。',
                style: const TextStyle(color: Colors.white),
              ),
            ],
          ),
        ),
        Transform.translate(
          offset: const Offset(0, -30),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _ShortcutSettings(owner: owner),
                        FilledButton.icon(
                          icon: const Icon(Icons.timeline),
                          label: const Text('找出我的接力'),
                          onPressed: () async {
                            for (final name in ['住家', '公司']) {
                              if (!context.mounted) return;
                              if (owner.shortcuts[name] != null &&
                                  !(name == '公司' &&
                                      home != null &&
                                      work != null &&
                                      samePoint(home, work))) {
                                continue;
                              }
                              final point = await _pickPlace(
                                context,
                                owner,
                                '設定$name',
                                owner.shortcuts[name] ?? owner.origin,
                              );
                              if (!context.mounted || point == null) return;
                              owner.shortcut(name, point);
                            }
                          },
                        ),

                        if (home != null && work != null)
                          const Text('住家與公司相同，請選擇不同地點。'),
                      ],
                    ),
                  ),
                ),
                if (owner.activeRide != null)
                  ListTile(
                    leading: const Icon(Icons.navigation),
                    title: const Text('繼續行程'),
                    onTap: () => owner.openRide(),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 18, 0, 6),
                  child: Text(
                    owner.saved.isEmpty ? '還不想設定？' : '我的收藏',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                for (final key in owner.saved) _savedPair(owner, key),
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.swap_vert),
                        title: const Text('先規劃一條路線'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () =>
                            owner.route(owner.origin, owner.destination),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.radar),
                        title: const Text('查看即時到站'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => owner.selectTab(1),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.info_outline),
                        title: const Text('什麼是接力？'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _relayHelp(context),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

void _relayHelp(BuildContext context) {
  _open(context, '什麼是接力？', [
    const _PageHero('把公車、臺鐵、捷運接成一條路', '依搭乘順序查看每一段，確認何時下車、在哪裡轉乘。'),
    const _SectionBand('轉乘之間會看到三種結論'),
    for (final entry in [
      (Icons.check_circle_outline, '接得上', '步行至上車點後，發車前仍有緩衝時間。'),
      (Icons.directions_walk, '需快步', '緩衝時間短，請留意月臺與現場班次。'),
      (Icons.alt_route, '接不上', '前段延誤或走不到時，回規劃頁查詢其他班次。'),
    ])
      Card(
        child: ListTile(
          leading: _ModeIcon(entry.$1),
          title: Text(entry.$2),
          subtitle: Text(entry.$3),
        ),
      ),
  ]);
}

class _WalkSpeed extends StatefulWidget {
  const _WalkSpeed({required this.initial});
  final int initial;
  @override
  State<_WalkSpeed> createState() => _WalkSpeedState();
}

class _WalkSpeedState extends State<_WalkSpeed> {
  late int speed = widget.initial;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('步行速度')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _PageHero('${[60, 75, 90][speed]} 公尺／分', '步行時間會影響轉乘緩衝與趕車估算'),
          const _SectionBand('選擇步行速度'),
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 0, label: Text('慢速 60')),
              ButtonSegment(value: 1, label: Text('一般 75')),
              ButtonSegment(value: 2, label: Text('快速 90')),
            ],
            selected: {speed},
            onSelectionChanged: (v) => setState(() => speed = v.first),
          ),
          const SizedBox(height: 12),
          _InfoStrip(
            '步行 300 公尺約需 ${(300 / [60, 75, 90][speed]).ceil()} 分鐘。',
            icon: Icons.directions_walk,
          ),
        ],
      ),
    ),
    bottomNavigationBar: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: FilledButton(
          onPressed: () => Navigator.pop(context, speed),
          child: const Text('儲存'),
        ),
      ),
    ),
  );
}
