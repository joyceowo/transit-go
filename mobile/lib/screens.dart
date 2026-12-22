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
    required this.onDetails,
    this.preferLifts = false,
    this.timetableOnly = false,
    this.compactSummary = false,
    this.awards = const [],
    this.highlighted = false,
    this.arriveBy = false,
  });
  final List<String> awards;
  final Json row;
  final bool stale,
      preferLifts,
      timetableOnly,
      compactSummary,
      highlighted,
      arriveBy;
  final VoidCallback onDetails;
  @override
  Widget build(BuildContext context) {
    final legs = (row['legs'] as List).cast<Json>();
    final hints = preferLifts ? exitSuggestions(legs) : <String>[];
    final changes = row['transferCount'] as int;
    final theme = Theme.of(context);
    final price = row['price'] ?? row['fare']?['amount'];
    final fare = price == null ? '票價未提供' : '\$$price';
    final plan = _Plan(row);
    final first = plan.rides.firstOrNull;
    final departure = _time(
      first?['depart'] ??
          legs
              .where((l) => l['mode'] != 'WALK' && l['mode'] != 'WAIT')
              .firstOrNull?['depart'],
    );
    final wait = departure == null
        ? null
        : (departure.difference(appNow()).inSeconds / 60).ceil();
    final scheduled = _time(row['departure']) != null;
    final buffer = first != null && scheduled ? plan.margin(0) : null;
    final showTimetable =
        timetableOnly &&
        first != null &&
        plan.rides.every(
          (ride) =>
              _time(ride['depart']) != null && _time(ride['arrive']) != null,
        );
    final services = legs
        .where(
          (leg) =>
              !['WALK', 'WAIT'].contains(leg['mode']) && leg['name'] != null,
        )
        .toList();
    final summary = "${taipei(row['departure'])} → ${taipei(row['arrival'])}";
    if (compactSummary && !showTimetable) {
      final c = theme.colorScheme;
      return Card(
        margin: const EdgeInsets.only(bottom: 12),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: highlighted ? c.primary : c.outlineVariant),
        ),
        child: InkWell(
          onTap: onDetails,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final ride in plan.rides)
                      Chip(
                        visualDensity: VisualDensity.compact,
                        avatar: Icon(
                          ride['mode'] == 'BUS'
                              ? Icons.directions_bus_outlined
                              : Icons.train_outlined,
                          size: 15,
                          color: _lineInk(ride),
                        ),
                        label: Text(
                          _service(ride),
                          style: TextStyle(
                            color: theme.brightness == Brightness.dark
                                ? c.onSurface
                                : _lineInk(ride),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        backgroundColor: _lineInk(ride).withAlpha(24),
                        side: BorderSide.none,
                      ),
                  ],
                ),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 18,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      summary,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      "${row['totalDurationMinutes']} 分",
                      style: theme.textTheme.titleMedium,
                    ),
                  ],
                ),
                Wrap(
                  spacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      "${changes == 0 ? '直達' : '轉乘 $changes 次'} · 步行 ${row['walkMeters']} m",
                    ),
                    Text(fare),
                    if (row['fare']?['tpassIncluded'] == true)
                      Text('TPASS', style: TextStyle(color: c.primary)),
                  ],
                ),
                if (stale)
                  const Text('資料延遲')
                else if (buffer != null)
                  _TimeLabel(
                    text: plan.buffer(0),
                    showIcon: true,
                    danger: plan.missedAt(0) || first?['serviceEnded'] == true,
                    tight: buffer < 3,
                    chip: true,
                  ),
                for (final hint in hints) Text(hint),
              ],
            ),
          ),
        ),
      );
    }
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onDetails,
        child: Padding(
          padding: EdgeInsets.fromLTRB(14, 13, 14, showTimetable ? 13 : 9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!showTimetable) ...[
                LayoutBuilder(
                  builder: (context, box) {
                    final compact =
                        box.maxWidth < 290 ||
                        MediaQuery.textScalerOf(context).scale(16) > 19;
                    final title = Text(
                      summary,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontSize: 24,
                        height: 1.2,
                        color: theme.colorScheme.onSurface,
                      ),
                    );
                    final duration = Text.rich(
                      TextSpan(
                        text: "${row['totalDurationMinutes']}",
                        children: const [
                          TextSpan(text: '分', style: TextStyle(fontSize: 12)),
                        ],
                      ),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 21,
                        height: 1.1,
                      ),
                    );
                    Widget walk(Json leg) {
                      final start = _time(leg['depart']),
                          end = _time(leg['arrive']);
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.directions_walk, size: 16),
                            if (start != null &&
                                end != null &&
                                end.isAfter(start))
                              Text(
                                '${(end.difference(start).inSeconds / 60).ceil()}',
                                style: theme.textTheme.labelSmall,
                              ),
                          ],
                        ),
                      );
                    }

                    final bars = [
                      for (final leg in services)
                        Container(
                          decoration: BoxDecoration(
                            color: leg['mode'] == 'BUS'
                                ? const Color(0xff3f565c)
                                : _lineInk(leg),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 5,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                leg['mode'] == 'BUS'
                                    ? Icons.directions_bus_outlined
                                    : Icons.train_outlined,
                                color: Colors.white,
                                size: 14,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  _service(leg),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ];
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (compact)
                          Wrap(spacing: 12, children: [title, duration])
                        else
                          Row(
                            children: [
                              for (final award in awards)
                                Padding(
                                  padding: const EdgeInsets.only(right: 5),
                                  child: CircleAvatar(
                                    radius: 11,
                                    backgroundColor:
                                        theme.colorScheme.onSurface,
                                    child: Text(
                                      award,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: theme.colorScheme.surface,
                                      ),
                                    ),
                                  ),
                                ),
                              Expanded(
                                child: FittedBox(
                                  alignment: Alignment.centerLeft,
                                  fit: BoxFit.scaleDown,
                                  child: title,
                                ),
                              ),
                              duration,
                            ],
                          ),
                        const SizedBox(height: 10),
                        if (compact || bars.length > 3)
                          Wrap(spacing: 6, runSpacing: 4, children: bars)
                        else
                          Row(
                            children: [
                              if (legs.isNotEmpty &&
                                  legs.first['mode'] == 'WALK' &&
                                  bars.length < 3)
                                walk(legs.first),
                              for (final (index, bar) in bars.indexed) ...[
                                if (index > 0) const SizedBox(width: 6),
                                Expanded(child: bar),
                              ],
                              if (legs.isNotEmpty &&
                                  legs.last['mode'] == 'WALK' &&
                                  bars.length < 3)
                                walk(legs.last),
                            ],
                          ),
                      ],
                    );
                  },
                ),
                SizedBox(height: arriveBy ? 11 : 13),
              ],
              if (showTimetable) ...[
                for (final ride in plan.rides) ...[
                  Row(
                    children: [
                      Icon(
                        ride['mode'] == 'BUS'
                            ? Icons.directions_bus_outlined
                            : Icons.train_outlined,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _service(ride),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const Text('表定'),
                    ],
                  ),
                  const Divider(height: 24),
                  if ((_time(ride['depart']), _time(ride['arrive'])) case (
                    final start?,
                    final end?,
                  ) when !end.isBefore(start))
                    Row(
                      children: [
                        for (final item in [
                          ('出發', _hm(start)),
                          ('抵達', _hm(end)),
                          ('車程', '${end.difference(start).inMinutes} 分'),
                        ])
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(item.$1),
                                Text(
                                  item.$2,
                                  style: const TextStyle(
                                    fontSize: 24,
                                    fontWeight: FontWeight.w800,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  const Divider(height: 24),
                  for (final start in [true, false])
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        start ? Icons.radio_button_off : Icons.trip_origin,
                      ),
                      title: Text(
                        (start ? ride['from'] : ride['to']) ??
                            (start
                                ? _points(ride).firstOrNull
                                : _points(ride).lastOrNull)?['name'] ??
                            (start ? '上車站' : '下車站'),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      subtitle: Text(start ? '上車' : '下車'),
                    ),
                ],
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonal(
                    onPressed: onDetails,
                    child: const Text('查看行程詳情'),
                  ),
                ),
                const SizedBox(height: 10),
              ] else if (arriveBy && !stale && wait != null && scheduled)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary.withAlpha(25),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.schedule,
                              size: 14,
                              color: theme.colorScheme.primary,
                            ),
                            Text(
                              ' 建議 ${taipei(row["departure"])} 出門',
                              style: TextStyle(
                                color: theme.colorScheme.primary,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (!plan.start.isBefore(appNow()))
                        Text(
                          '還有 ${(plan.start.difference(appNow()).inSeconds / 60).ceil()} 分鐘',
                          style: theme.textTheme.bodySmall,
                        )
                      else
                        Text(first == null ? '已來不及出發' : plan.buffer(0)),
                    ],
                  ),
                )
              else if (first == null &&
                  services.firstOrNull?['nextMinutes'] != null &&
                  wait != null &&
                  wait >= 0 &&
                  !stale)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Wrap(
                    spacing: 8,
                    children: [
                      if (transferWalkSeconds(legs.first) > wait * 60)
                        _TimeLabel(
                          text: '恐趕不上 · $wait 分後開',
                          danger: true,
                          chip: true,
                        ),
                      Text("下一班 ${services.first['nextMinutes']} 分後"),
                    ],
                  ),
                )
              else if (buffer != null && !stale)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Wrap(
                    spacing: 10,
                    children: [
                      _TimeLabel(
                        text: plan.buffer(0),
                        danger:
                            plan.missedAt(0) || first?['serviceEnded'] == true,
                        tight: buffer < 3,
                        chip: true,
                      ),
                      if (wait != null &&
                          wait >= 0 &&
                          !plan.missedAt(0) &&
                          first?['serviceEnded'] != true)
                        Text(
                          wait > 30
                              ? '表定 ${_hm(departure)} 發車'
                              : '表定 $wait 分後發車',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                    ],
                  ),
                ),
              if (!showTimetable) ...[
                const Divider(height: 1),
                const SizedBox(height: 7),
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    runSpacing: 4,
                    spacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        row['delayMinutes'] != null
                            ? "轉乘 $changes 次 · 誤點 +${row['delayMinutes']} 分"
                            : "${changes == 0 ? '直達' : '轉乘 $changes 次'} · 步行 ${row['walkMeters']} m",
                        style: theme.textTheme.bodySmall,
                      ),
                      Wrap(
                        spacing: 8,
                        children: [
                          Text(
                            fare,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (row['fare']?['tpassIncluded'] == true)
                            DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                child: Text(
                                  'TPASS',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: theme.colorScheme.primary,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
              if (hints.isNotEmpty)
                Text(hints.join('\n'), style: const TextStyle(color: teal)),
              if (row['routeTitle'] is String &&
                  row['routeTitle'] != services.map(_service).join(' → '))
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        row['routeTitle'],
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    const Icon(Icons.chevron_right, size: 18),
                  ],
                ),
              if (stale)
                Text(
                  '資料延遲 · 請更新後再出發',
                  style: TextStyle(
                    fontWeight: FontWeight.w500,
                    fontSize: 14,
                    color: _TransitStatus.tight.foreground(theme.brightness),
                  ),
                )
              else if (row['demo'] != true)
                Text('MaaS 表定規劃 · 查看行程', style: theme.textTheme.bodySmall),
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
    this.directories,
    this.openBusRoute,
    this.openRail,
    this.openOfficial,
    this.railPreview,
    this.openRegionalOfficial,
  });
  final void Function(int, int) plan;
  final TransitDirectories? directories;
  final ValueChanged<Json>? openBusRoute;
  final void Function(int, String, String)? openRail;
  final void Function(BuildContext)? openOfficial;
  final Query? railPreview;
  final void Function(BuildContext, int, String, String)? openRegionalOfficial;
  @override
  State<NetworkPage> createState() => _NetworkPageState();
}

class _NetworkPageState extends State<NetworkPage> {
  int section = 0;
  String busQuery = '';
  Future<void> showStops(Json route) async {
    final board = widget.directories!.query(
      'bus/${_busPath(route['id'])}',
      null,
    );
    final selected = await Navigator.push<Json>(
      context,
      MaterialPageRoute(
        builder: (ctx) => Scaffold(
          appBar: AppBar(title: Text("${route['name']} · 沿途站牌")),
          body: SafeArea(
            child: FutureBuilder<Json>(
              future: board,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const _InfoStrip('無法取得站序，請返回路線清單重試。');
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final stops = (snapshot.data!['stops'] as List).cast<Json>();
                if (stops.isEmpty) return const _InfoStrip('目前沒有沿途站牌資料。');
                final patterns = <(int, String), List<Json>>{};
                for (final stop in stops) {
                  patterns
                      .putIfAbsent((
                        stop['direction'] ?? 0,
                        stop['pattern'] ?? '',
                      ), () => [])
                      .add(stop);
                }
                return ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    Text(
                      _directoryLabel(route),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const _InfoStrip('展開方向查看站序，點選站牌查即時到站。'),
                    if (snapshot.data!['source'] == 'Demo')
                      const _InfoStrip('示範資料 · 僅供功能驗證'),
                    for (final entry in patterns.entries)
                      ExpansionTile(
                        initiallyExpanded: entry.key == patterns.keys.first,
                        title: Text(
                          "${entry.value.first['name']} → ${entry.value.last['name']}",
                        ),
                        subtitle: Text("${entry.value.length} 站"),
                        children: [
                          for (final stop in entry.value)
                            ListTile(
                              leading: Text("${stop['seq']}"),
                              title: Text(stop['name']),
                              trailing: const Icon(Icons.schedule),
                              onTap: () => Navigator.pop(ctx, <String, dynamic>{
                                ...route,
                                'direction': entry.key.$1,
                                'pattern': entry.key.$2,
                                'uid': stop['stopUid'],
                                'seq': stop['seq'],
                                'stopName': stop['name'],
                              }),
                            ),
                        ],
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
    if (mounted && selected != null) widget.openBusRoute!(selected);
  }

  void plan(int a, int b) => widget.plan(a, b);
  bool matchesBus((String, List<int>, Color) line) =>
      line.$1.contains(busQuery) ||
      line.$2.any(
        (i) => label(
          i,
        ).replaceAll('臺', '台').contains(busQuery.replaceAll('臺', '台')),
      );
  final mapKey = GlobalKey<_NetworkMapState>();
  Future<void> searchStation() async {
    if (section != 0 && section != 3) {
      setState(() => section = 0);
      await WidgetsBinding.instance.endOfFrame;
    }
    await mapKey.currentState?.search();
  }

  void tools() async {
    final action = await showModalBottomSheet<VoidCallback>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        Widget item(String label, VoidCallback open) => ListTile(
          title: Text(label),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.pop(ctx, open),
        );
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              item(
                '各線完整站序',
                () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => _RailAtlas(widget)),
                ),
              ),
              item(
                '整合路網 · 捷運、輕軌與公車',
                () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => RegionalNetwork(
                      query: widget.directories?.query,
                      plan: plan,
                      openOfficial: widget.openRegionalOfficial,
                    ),
                  ),
                ),
              ),
              item(
                '捷運選站與無障礙改道',
                () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const MetroPlanner()),
                ),
              ),
              if (widget.openOfficial != null)
                item('官方班表與票價', () => widget.openOfficial!(context)),
            ],
          ),
        );
      },
    );
    if (mounted) action?.call();
  }

  @override
  Widget build(BuildContext context) {
    final sections = _SelectionBar(
      const ['路網圖', '公車', '軌道', '票價'],
      section,
      (i) => setState(() => section = i),
      inset: true,
    );
    final directories = widget.directories;
    final openBusRoute = widget.openBusRoute;
    if (section == 1 && directories != null && openBusRoute != null) {
      return Column(
        children: [
          Padding(padding: const EdgeInsets.all(12), child: sections),
          OutlinedButton.icon(
            icon: const Icon(Icons.bus_alert_outlined),
            label: const Text('跨路線找站牌'),
            onPressed: () async {
              final selected = await _showStopSearch(
                context,
                directories.query,
              );
              if (mounted && selected != null) openBusRoute(selected);
            },
          ),
          Expanded(
            child: _TransitDirectoryList(
              directories: directories,
              system: 'BUS',
              onSelected: showStops,
            ),
          ),
        ],
      );
    }
    if (section != 1) {
      return SafeArea(
        child: Column(
          children: [
            ColoredBox(
              color: Theme.of(context).colorScheme.surface,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                child: sections,
              ),
            ),
            if (section == 2)
              Expanded(child: _RailAtlas(widget))
            else
              Expanded(child: _NetworkMap(widget, section == 3, key: mapKey)),
          ],
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        sections,
        if (section == 1) ...[
          TextField(
            onChanged: (v) => setState(() => busQuery = v.trim()),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              labelText: '搜尋示意路線或主要站點',
            ),
          ),
          if (!_busLines.any(matchesBus)) const _InfoStrip('示意清單內查無符合的公車路線。'),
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
}

Future<int?> _chooseSpeed(BuildContext context, int current) {
  var index = current;
  return showModalBottomSheet<int>(
    context: context,
    barrierColor: const Color(0x800d2a2f),
    useSafeArea: true,
    isScrollControlled: true,
    clipBehavior: Clip.antiAlias,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, refresh) {
        final speed = [60, 75, 90][index];
        final theme = Theme.of(ctx);
        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ColoredBox(
                  color: theme.appBarTheme.backgroundColor ?? teal,
                  child: ListTile(
                    textColor: Colors.white,
                    title: const Text(
                      '步行速度',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    subtitle: const Text('用於計算轉乘與步行時間'),
                    trailing: TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('關閉'),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  '每分鐘',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                Text.rich(
                  TextSpan(
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      color: theme.colorScheme.primary,
                    ),
                    children: [
                      TextSpan(
                        text: '$speed',
                        style: const TextStyle(fontSize: 76, height: 1.12),
                      ),
                      const TextSpan(
                        text: ' 公尺',
                        style: TextStyle(fontSize: 22),
                      ),
                    ],
                  ),
                ),
                Text('時速 ${(speed * .06).toStringAsFixed(1)} 公里'),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  const Expanded(
                                    child: Text(
                                      '自訂速度',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  Text('$speed 公尺 / 分'),
                                ],
                              ),
                              Slider(
                                value: index.toDouble(),
                                min: 0,
                                max: 2,
                                divisions: 2,
                                semanticFormatterCallback: (v) =>
                                    '${[60, 75, 90][v.round()]} 公尺／分',
                                onChanged: (v) =>
                                    refresh(() => index = v.round()),
                              ),
                              Wrap(
                                spacing: 6,
                                children: [
                                  for (final (i, name) in [
                                    '慢速 60',
                                    '一般 75',
                                    '快速 90',
                                  ].indexed)
                                    ChoiceChip(
                                      selectedColor: theme.colorScheme.primary,
                                      backgroundColor:
                                          theme.colorScheme.surfaceContainerLow,
                                      side: BorderSide.none,
                                      labelStyle: TextStyle(
                                        color: index == i
                                            ? theme.colorScheme.onPrimary
                                            : theme.colorScheme.onSurface,
                                        fontWeight: FontWeight.bold,
                                      ),
                                      showCheckmark: false,
                                      label: Text(name),
                                      selected: index == i,
                                      onSelected: (_) => Navigator.pop(ctx, i),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      const _SectionBand('對轉乘時間的影響'),
                      Card(
                        child: Column(
                          children: [
                            for (final meters in [210, 260, 600])
                              ListTile(
                                dense: true,
                                leading: const Icon(Icons.directions_walk),
                                title: Text('步行 $meters 公尺'),
                                subtitle: Text(
                                  meters == 210
                                      ? '第 1 → 2 段 · 站內轉乘範例'
                                      : meters == 260
                                      ? '第 2 → 3 段 · 月臺轉乘範例'
                                      : '較長步行路段範例',
                                ),
                                trailing: Text(
                                  '約 ${(meters / speed).ceil()} 分鐘',
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: () => Navigator.pop(ctx, index),
                        child: const Text('儲存'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _CommutePage extends StatelessWidget {
  Future<void> editGoal(BuildContext context) async {
    final prefs = owner.widget.prefs;
    if (prefs == null) return;
    final n = await _chooseTime(
      context,
      prefs.getInt('workTime') ?? 540,
      arrival: true,
      prefs: prefs,
    );
    if (n == null) return;
    await prefs.setInt('workTime', n);
    if (owner.mounted) owner.refreshCommute();
    if (Platform.isAndroid) {
      try {
        if (await _CommuteToolsState.channel.invokeMethod<bool>(
              'workWidget',
              n,
            ) ==
            true) {
          return;
        }
      } on PlatformException catch (_) {
      } on MissingPluginException catch (_) {}
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('時間已儲存，桌面小工具未更新。')));
      }
    }
  }

  const _CommutePage({required this.owner});
  final _GreenWayState owner;
  @override
  Widget build(BuildContext context) {
    final goal = owner.widget.prefs?.getInt('workTime');
    final pin = _hasRelayRoute(owner.shortcuts)
        ? owner.todayPin(
            pairKey(owner.shortcuts['住家']!, owner.shortcuts['公司']!),
          )
        : null;
    final leave = pin?['leave'] == true ? pin!['minute'] as int? : null;
    return ListView(
      padding: EdgeInsets.fromLTRB(
        leave == null || owner.dark ? 12 : 0,
        leave == null || owner.dark ? 8 : 0,
        leave == null || owner.dark ? 12 : 0,
        16,
      ),
      children: [
        if (leave == null || owner.dark)
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 8, 4, 12),
            child: Text(
              '行程看板',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
            ),
          ),
        Material(
          color: Theme.of(context).appBarTheme.backgroundColor,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              InkWell(
                onTap: owner.widget.prefs == null
                    ? null
                    : () => editGoal(context),
                child: _PageHero(
                  leave != null
                      ? _clockText(leave)
                      : goal != null
                      ? _clockText(goal)
                      : '設定抵達時間',
                  "${owner.shortcuts['住家']?['label'] ?? '常用起點'} → ${owner.shortcuts['公司']?['label'] ?? '常用終點'}${leave != null && goal != null ? ' · 目標 ${_clockText(goal)}' : ''}",
                  eyebrow: leave != null ? '建議出門時間' : '目標抵達時間',
                  emphasize: true,
                  padding: leave != null && !owner.dark
                      ? const EdgeInsets.fromLTRB(18, 0, 18, 8)
                      : const EdgeInsets.all(18),
                ),
              ),
              Card(
                margin: leave != null && !owner.dark
                    ? const EdgeInsets.symmetric(horizontal: 14)
                    : EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: _ShortcutSettings(owner: owner),
                ),
              ),
            ],
          ),
        ),
        const _SectionBand('常用'),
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
              for (final tool in [
                CommuteSection.pass,
                CommuteSection.schedule,
                CommuteSection.time,
              ])
                ListTile(
                  leading: _ModeIcon(tool.icon),
                  title: Text(tool.label),
                  dense: true,
                  subtitle: switch (tool) {
                    CommuteSection.pass => Text(
                      '每月往返 ${owner.widget.prefs?.getInt("tpass2") ?? 20} 天',
                    ),
                    CommuteSection.time => Text(
                      goal == null ? '尚未設定' : _clockText(goal),
                    ),
                    CommuteSection.schedule => Text(
                      '已存 ${_personalTimes(owner.widget.prefs).length} 筆時刻',
                    ),
                  },
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => CommuteTools(
                          prefs: owner.widget.prefs,
                          nightServices: owner.nightServices,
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
                subtitle: const Text('查看停駛、延誤與改道資訊'),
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
        const _SectionBand('偏好設定與資料'),
        Card(
          child: Column(
            children: [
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
                onTap: () => _offline(context),
              ),
              const Divider(height: 1),
              const _PrivacyTile(),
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
  }

  void _offline(BuildContext context) {
    final available = DecoratedBox(
      decoration: BoxDecoration(
        color: _TransitStatus.ready.background(Theme.of(context).brightness),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        child: Text(
          '✓ 內建',
          style: TextStyle(
            color: _TransitStatus.ready.foreground(
              Theme.of(context).brightness,
            ),
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
        ),
      ),
    );
    showModalBottomSheet<void>(
      context: context,
      barrierColor: const Color(0x800d2a2f),
      isScrollControlled: true,
      useSafeArea: true,
      clipBehavior: Clip.antiAlias,
      builder: (ctx) => FractionallySizedBox(
        heightFactor: .856,
        child: Scaffold(
          appBar: AppBar(
            automaticallyImplyLeading: false,
            title: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('離線資料管理'),
                Text('管理本機班表與內建資料', style: TextStyle(fontSize: 12)),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('關閉', style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(14),
              children: [
                if (owner.widget.prefs case final SharedPreferences prefs)
                  Builder(
                    builder: (ctx) {
                      final entries = prefs.getKeys().where(
                        (k) => k.startsWith(_schedulePrefix),
                      );
                      final bytes = entries.fold<int>(
                        0,
                        (n, k) =>
                            n + (utf8.encode(prefs.getString(k) ?? '').length),
                      );
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                '已使用 ${(bytes / 1024).toStringAsFixed(1)} KB',
                                style: Theme.of(ctx).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 8),
                              LinearProgressIndicator(
                                minHeight: 8,
                                borderRadius: BorderRadius.circular(8),
                                value: (bytes / 1048576).clamp(0.0, 1.0),
                              ),
                              const SizedBox(height: 6),
                              Text('班表快取 · ${entries.length} 份 ／ 1,024 KB'),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                const _SectionBand('已下載與內建資料'),
                if (owner.widget.prefs case final SharedPreferences prefs)
                  Card(
                    child: ListTile(
                      leading: const _ModeIcon(Icons.download_done),
                      title: const Text('已下載班表'),
                      subtitle: const Text('TDX 官方全日班表'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _openDownloads(ctx, prefs, owner),
                    ),
                  ),
                Card(
                  child: ListTile(
                    leading: const _ModeIcon(Icons.map_outlined),
                    trailing: available,
                    title: const Text('整合路網圖'),
                    subtitle: Text('內建軌道站序 · ${metroStations.length} 個捷運車站'),
                  ),
                ),
                Card(
                  child: ListTile(
                    leading: const _ModeIcon(Icons.star_outline),
                    trailing: const Icon(Icons.check_circle_outline),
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
                      ctx,
                      MaterialPageRoute(
                        builder: (_) => CommuteTools(
                          prefs: owner.widget.prefs,
                          nightServices: owner.nightServices,
                          section: CommuteSection.schedule,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openPersonal(
    BuildContext context,
    String title, {
    bool favorites = false,
  }) {
    var stops = owner.saved.isEmpty && owner.savedStops.isNotEmpty;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, update) {
            return Scaffold(
              appBar: AppBar(
                toolbarHeight: _v11ToolbarHeight(ctx),
                titleSpacing: 0,
                title: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              body: SafeArea(
                child: ListView(
                  padding: favorites
                      ? const EdgeInsets.all(16)
                      : const EdgeInsets.fromLTRB(10, 10, 10, 16),
                  children: favorites
                      ? [
                          if (owner.saved.isNotEmpty ||
                              owner.savedStops.isNotEmpty) ...[
                            _NoticesTabs(owner, favorites: true),
                            const SizedBox(height: 12),
                          ],
                          _SelectionBar(
                            [
                              '接力 ${owner.saved.length}',
                              '車站 ${owner.savedStops.length}',
                            ],
                            stops ? 1 : 0,
                            (i) => update(() => stops = i == 1),
                            inset: true,
                          ),
                          const SizedBox(height: 12),
                          if (stops && owner.savedStops.isEmpty)
                            _StatePanel(
                              icon: Icons.directions_bus_outlined,
                              title: '還沒有收藏站牌',
                              detail: '在公車看板點選星號，即可收藏站牌。',
                              action: FilledButton(
                                onPressed: () {
                                  Navigator.pop(ctx);
                                  owner.selectTab(1);
                                },
                                child: const Text('即時看板'),
                              ),
                            ),
                          if (!stops && owner.saved.isEmpty)
                            Padding(
                              padding: EdgeInsets.only(
                                top: MediaQuery.sizeOf(ctx).height * .19,
                              ),
                              child: _StatePanel(
                                icon: Icons.share,
                                title: '還沒有收藏行程',
                                detail: '收藏常用行程，快速查看接力。規劃路線後點選星號即可收藏。',
                                action: Column(
                                  children: [
                                    FilledButton.icon(
                                      icon: const Icon(Icons.add),
                                      onPressed: () {
                                        Navigator.pop(ctx);
                                        owner.selectTab(0);
                                      },
                                      label: const Text('規劃路線'),
                                    ),
                                    if (owner.recentPlaces.isEmpty)
                                      FilledButton.tonalIcon(
                                        icon: const Icon(Icons.history),
                                        label: const Text('從最近搜尋挑選'),
                                        onPressed: () =>
                                            ScaffoldMessenger.of(
                                              ctx,
                                            ).showSnackBar(
                                              const SnackBar(
                                                content: Text(
                                                  '尚無最近搜尋，請先規劃一條路線。',
                                                ),
                                              ),
                                            ),
                                      )
                                    else
                                      ExpansionTile(
                                        title: const Text('從最近搜尋挑選'),
                                        children: [
                                          for (final pair in owner.recentPlaces)
                                            ListTile(
                                              title: Text(
                                                "${pair.$1['label']} → ${pair.$2['label']}",
                                              ),
                                              onTap: () {
                                                Navigator.pop(ctx);
                                                owner.route(pair.$1, pair.$2);
                                              },
                                            ),
                                        ],
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          if (!stops)
                            for (final key in owner.saved)
                              _savedPair(
                                owner,
                                key,
                                afterChange: () => update(() {}),
                                beforeOpen: () => Navigator.pop(ctx),
                              ),
                          if (owner.savedStops.isNotEmpty)
                            const _SectionBand('收藏站牌'),
                          for (final key in owner.savedStops)
                            stopTile(
                              key,
                              beforeOpen: () => Navigator.pop(ctx),
                              afterChange: () => update(() {}),
                            ),
                          if (owner.saved.isEmpty && owner.savedStops.isEmpty)
                            Center(
                              child: TextButton(
                                onPressed: () {
                                  Navigator.pop(ctx);
                                  owner.navigator.currentState!.push(
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          _ServiceNotices(owner: owner),
                                    ),
                                  );
                                },
                                child: const Text('營運快訊'),
                              ),
                            ),
                        ]
                      : [
                          const _SectionBand('接力計算'),
                          Card(
                            child: Column(
                              children: [
                                ListTile(
                                  leading: const _ModeIcon(
                                    Icons.directions_walk,
                                  ),
                                  title: const Text('步行速度'),
                                  dense: true,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                  ),
                                  minTileHeight: 64,
                                  trailing: Text(
                                    '${[60, 75, 90][owner.speed]} 公尺／分',
                                  ),
                                  subtitle: const Text('影響每一段步行時間估算'),
                                  onTap: () async {
                                    final next = await _chooseSpeed(
                                      ctx,
                                      owner.speed,
                                    );
                                    if (next == null || !ctx.mounted) return;
                                    owner.chooseSpeed(next);
                                    update(() {});
                                  },
                                ),
                                if (owner.widget.prefs
                                    case final SharedPreferences prefs) ...[
                                  const Divider(height: 1),
                                  ListTile(
                                    leading: const _ModeIcon(
                                      Icons.timer_outlined,
                                    ),
                                    dense: true,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                    ),
                                    title: const Text('轉乘緩衝'),
                                    subtitle: const Text('首段公車到站前預留時間'),
                                    trailing: Text(
                                      '${prefs.getInt("relayReserve") ?? 2} 分  ›',
                                    ),
                                    onTap: () async {
                                      final n = await _chooseOption(
                                        ctx,
                                        '額外預留時間',
                                        [for (int i = 0; i <= 10; i++) '$i 分'],
                                        prefs.getInt('relayReserve') ?? 2,
                                      );
                                      if (n == null || !ctx.mounted) return;
                                      await prefs.setInt('relayReserve', n);
                                      if (ctx.mounted) update(() {});
                                    },
                                  ),
                                  const Divider(height: 1),
                                  SwitchListTile(
                                    secondary: const _ModeIcon(
                                      Icons.elevator_outlined,
                                    ),
                                    dense: true,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                    ),
                                    title: const Text('無障礙動線優先'),
                                    subtitle: const Text('優先使用電梯／手扶梯'),
                                    value: owner.preferLifts,
                                    onChanged: (v) {
                                      owner.preferLifts = v;
                                      prefs.setBool('preferLifts', v);
                                      update(() {});
                                    },
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (owner.widget.prefs
                              case final SharedPreferences prefs) ...[
                            const SizedBox(height: 16),
                            const _SectionBand('通知 · 新行程預設'),
                            _ReminderDefaults(prefs),
                          ],
                          const SizedBox(height: 16),
                          const _SectionBand('顯示'),
                          Card(
                            child: Column(
                              children: [
                                SwitchListTile(
                                  secondary: const _ModeIcon(
                                    Icons.dark_mode_outlined,
                                  ),
                                  title: const Text('深色模式'),
                                  value: owner.dark,
                                  onChanged: (value) {
                                    owner.changeDark(value);
                                    update(() {});
                                  },
                                ),
                                if (Platform.isAndroid)
                                  ListTile(
                                    leading: const _ModeIcon(Icons.format_size),
                                    title: const Text('系統字體大小'),
                                    subtitle: const Text(
                                      '跟隨 Android 設定，變更會套用到其他應用程式。',
                                    ),
                                    trailing: const Icon(Icons.open_in_new),
                                    onTap: () async {
                                      if (!await _nativeJourney(
                                            'fontSettings',
                                          ) &&
                                          ctx.mounted) {
                                        ScaffoldMessenger.of(ctx).showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              '請到 Android 設定搜尋「字體大小」。',
                                            ),
                                          ),
                                        );
                                      }
                                    },
                                  ),
                              ],
                            ),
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
    final prefs = owner.widget.prefs;
    final sequence = prefs == null ? null : readStopSequence(prefs, s);
    return ListTile(
      leading: sequence == null
          ? const Icon(Icons.directions_bus, color: blue)
          : Builder(
              builder: (ctx) => IconButton(
                tooltip: '離線站序',
                icon: const Icon(Icons.format_list_numbered, color: blue),
                onPressed: () => _openSequence(ctx, s, sequence),
              ),
            ),
      title: Text("${s['route'].split('/').last} · ${s['name']}"),
      subtitle: Text(
        "${s['direction'] == 0 ? '去程' : '返程'} ${s['pattern']} · ${sequence == null ? '連線開啟後保存站序' : '點左側看離線站序'}",
      ),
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
      leading: const _ModeIcon(Icons.route),
      title: Text('${ids.first['label']} → ${ids.last['label']}'),
      subtitle: owner.pins[key] == null
          ? beforeOpen == null
                ? null
                : const Text('依目前時間重新規劃')
          : Text(_pinSummary(owner.pins[key]!)),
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

bool _hasRelayRoute(Map<String, Json> shortcuts) {
  final home = shortcuts['住家'], work = shortcuts['公司'];
  return home != null && work != null && !samePoint(home, work);
}

class _RelayHome extends StatelessWidget {
  const _RelayHome({required this.owner});
  final _GreenWayState owner;

  Future<void> _setUpCommute(BuildContext context) async {
    for (final name in ['住家', '公司']) {
      final point = owner.shortcuts[name];
      final home = owner.shortcuts['住家'];
      if (point != null &&
          !(name == '公司' && home != null && samePoint(home, point))) {
        continue;
      }
      final selected = await _pickPlace(
        context,
        owner,
        '設定${_endpointLabel(name)}',
        point ?? owner.origin,
      );
      if (!context.mounted || selected == null) return;
      owner.shortcut(name, selected);
    }
  }

  @override
  Widget build(BuildContext context) {
    final shortcuts = owner.shortcuts;
    if (_hasRelayRoute(shortcuts)) {
      return _Board(
        key: ValueKey((shortcuts['住家'], shortcuts['公司'], owner.preview)),
        owner: owner,
        query: owner.preview ? previewQuery : owner.widget.query,
        bus: false,
        relay: true,
      );
    }
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.only(bottom: 16),
      children: [
        _ReturnNotice(owner),
        ColoredBox(
          color: owner.dark ? _relayDarkBar : teal,
          child: const SizedBox(height: 10),
        ),
        _StationHeader(
          title: '你常去哪裡？',
          detail: '設定起點與終點，快速出發。',
          below: Stack(
            children: [
              ColoredBox(
                color: owner.dark ? _relayDarkBar : teal,
                child: const SizedBox(height: 44, width: double.infinity),
              ),
              Card(
                margin: const EdgeInsets.symmetric(horizontal: 12),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _ShortcutSettings(owner: owner, compact: true),
                      if (shortcuts['住家'] != null && shortcuts['公司'] != null)
                        const Text('起點與終點相同，請選擇不同地點。'),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 50),
                        ),
                        icon: const Icon(Icons.alt_route),
                        label: const Text('找出我的接力'),
                        onPressed: () => _setUpCommute(context),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 9, 16, 0),
          child: _SectionBand('還不想設定？'),
        ),
        Card(
          margin: const EdgeInsets.symmetric(horizontal: 14),
          child: Column(
            children: [
              for (final (i, item) in [
                (
                  Icons.swap_vert,
                  '先規劃一條路線',
                  '輸入起點和終點查一查',
                  () => owner.selectTab(0),
                ),
                (Icons.sensors, '看附近的即時到站', '需要位置權限', () => owner.selectTab(1)),
                (
                  Icons.help_outline,
                  '什麼是接力？',
                  '了解轉乘緩衝與改接方案',
                  () => _relayHelp(context),
                ),
              ].indexed) ...[
                if (i > 0) const Divider(height: 1, indent: 62),
                ListTile(
                  leading: _ModeIcon(item.$1),
                  title: Text(
                    item.$2,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text(item.$3),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: item.$4,
                ),
              ],
            ],
          ),
        ),
        if (owner.saved.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 0, 6),
            child: Text('我的收藏', style: theme.textTheme.titleMedium),
          ),
          for (final key in owner.saved) _savedPair(owner, key),
        ],
      ],
    );
  }
}

void _relayHelp(BuildContext context) {
  Navigator.push<void>(
    context,
    MaterialPageRoute(
      builder: (ctx) => Scaffold(
        appBar: AppBar(
          toolbarHeight: _v11ToolbarHeight(ctx),
          leadingWidth: 40,
          titleSpacing: 0,
          title: const _RelayBrand(configured: false, location: null),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('略過', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
        bottomNavigationBar: Material(
          color: Theme.of(ctx).colorScheme.surface,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
                onPressed: () => Navigator.pop(ctx),
                icon: const Icon(Icons.arrow_forward),
                label: const Text('我知道了'),
              ),
            ),
          ),
        ),
        body: SafeArea(
          child: ListView(
            children: [
              ColoredBox(
                color: Theme.of(ctx).appBarTheme.backgroundColor ?? teal,
                child: const SizedBox(height: 4),
              ),
              _StationHeader(
                tutorial: true,
                title: '公車、臺鐵、捷運\n接成一條路',
                detail: '看每一段的即時到站時間，就知道下一班接不接得上。',
                below: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Theme.of(ctx).appBarTheme.backgroundColor ?? teal,
                        Colors.transparent,
                      ],
                      stops: const [.23, .23],
                    ),
                  ),
                  child: const Card(
                    margin: EdgeInsets.symmetric(horizontal: 12),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(16, 16, 16, 4),
                      child: Column(
                        children: [
                          // Static teaching example only. No route or prediction is submitted.
                          _RelayStop(
                            number: 1,
                            leg: {
                              'name': '公車 123',
                              'mode': 'BUS',
                              'from': '汐止區公所',
                              'headsign': '汐止火車站',
                            },
                            walk: 2,
                            minutesAway: 3,
                            time: '',
                            note: '接近中',
                          ),
                          _RelayLink(
                            walk: 3,
                            margin: 3,
                            status: _RelayStatus.ready,
                          ),
                          _RelayStop(
                            number: 2,
                            leg: {
                              'name': '區間車 1142',
                              'mode': 'TRA',
                              'from': '汐止',
                              'headsign': '樹林',
                              'directionLabel': '南下',
                            },
                            walk: 0,
                            time: '08:31',
                            note: '準點',
                            last: true,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 10, 14, 2),
                child: _SectionBand('轉乘之間會看到三種結論'),
              ),
              Card(
                margin: const EdgeInsets.symmetric(horizontal: 14),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (status, label, buffer, detail) in [
                        (
                          _TransitStatus.ready,
                          '接得上',
                          '緩衝 3 分',
                          '走到月台後，離開車還有 3 分鐘，照平常速度走就好。',
                        ),
                        (
                          _TransitStatus.tight,
                          '需快步',
                          '緩衝 1 分',
                          '緩衝不到 2 分鐘，要加快腳步，沒趕上會告訴你下一班。',
                        ),
                        (
                          _TransitStatus.missed,
                          '接不上',
                          '差 2 分',
                          '趕不上這一班，馬上列出改搭方式和各自的抵達時間。',
                        ),
                      ]) ...[
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(7),
                              color: status.background(
                                Theme.of(ctx).brightness,
                              ),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  switch (status) {
                                    _TransitStatus.ready => Icons.check,
                                    _TransitStatus.tight => Icons.bolt,
                                    _ => Icons.close,
                                  },
                                  size: 16,
                                  color: status.foreground(
                                    Theme.of(ctx).brightness,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    label,
                                    style: TextStyle(
                                      color: status.foreground(
                                        Theme.of(ctx).brightness,
                                      ),
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                Flexible(
                                  child: Text(
                                    ' · $buffer',
                                    style: TextStyle(
                                      color: status.foreground(
                                        Theme.of(ctx).brightness,
                                      ),
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          detail,
                          style: TextStyle(
                            fontSize: 13,
                            letterSpacing: 0,
                            height: 1.54,
                            color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 12),
                        if (status != _TransitStatus.missed)
                          const Divider(height: 1),
                        if (status != _TransitStatus.missed)
                          const SizedBox(height: 12),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
