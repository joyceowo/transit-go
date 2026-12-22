part of 'main.dart';

List<Json> freshDetails(
  Json data,
  DateTime now, {
  int? direction,
  String? pattern,
}) {
  return (data['rows'] as List? ?? []).whereType<Json>().where((r) {
    final stamp = DateTime.tryParse(r['updatedAt'].toString());
    if (stamp == null ||
        now.difference(stamp) > const Duration(seconds: 90) ||
        stamp.difference(now) > const Duration(seconds: 10)) {
      return false;
    }
    if (direction == null) return r['cars'] is List;
    return r['direction'] == direction &&
        (pattern == null || r['pattern'] == pattern) &&
        _located(r) &&
        inRegion(r) &&
        r['plate'] is String;
  }).toList();
}

class LiveDetailPage extends StatefulWidget {
  const LiveDetailPage({
    super.key,
    required this.query,
    required this.path,
    required this.direction,
    this.pattern,
  });
  final Query query;
  final String path;
  final int direction;
  final String? pattern;
  @override
  State<LiveDetailPage> createState() => _LiveDetailPageState();
}

class _LiveDetailPageState extends State<LiveDetailPage> {
  bool get bus => widget.path.startsWith('bus/');
  Json? data;
  bool loading = false, failed = false;
  String? plate;
  late String station = widget.path.split('/').last;
  String? stationName;
  int request = 0;
  Timer? poll, expiry;
  @override
  void initState() {
    super.initState();
    refresh();
    poll = Timer.periodic(const Duration(seconds: 30), (_) {
      if (ModalRoute.of(context)?.isCurrent == true &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        refresh();
      }
    });
  }

  @override
  void dispose() {
    poll?.cancel();
    expiry?.cancel();
    super.dispose();
  }

  Future<void> refresh() async {
    if (loading) return;
    final current = ++request;
    setState(() => loading = true);
    try {
      final result = await widget.query(
        bus ? '${widget.path}/vehicles' : 'rail/TRTC/$station/crowding',
        null,
      );
      if (!mounted || current != request) return;
      data = result;
      failed = false;
      expire();
    } catch (_) {
      if (!mounted || current != request) return;
      failed = true;
      data = null;
    } finally {
      if (mounted && current == request) setState(() => loading = false);
    }
  }

  Future<void> pickCrowdStation() async {
    final selected = await showModalBottomSheet<Json>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => FractionallySizedBox(
        heightFactor: .72,
        child: _CrowdStations(query: widget.query),
      ),
    );
    if (!mounted || selected == null || selected['id'] == station) return;
    setState(() {
      station = selected['id'] as String;
      stationName = selected['name'] as String;
      data = null;
      failed = false;
      loading = false;
    });
    await refresh();
  }

  List<Json> get rows => freshDetails(
    data ?? {},
    appNow(),
    direction: bus ? widget.direction : null,
    pattern: widget.pattern,
  );

  Json crowdSource(String key) =>
      data?[key] is Json ? data![key] as Json : data ?? {};

  List<Json> crowdRows(String key) => freshDetails(crowdSource(key), appNow())
      .where(
        (row) => key == 'carriage'
            ? (row['cars'] as List).any((level) => level != null)
            : row['platformLevel'] != null,
      )
      .toList();

  void expire() {
    expiry?.cancel();
    final visible = bus
        ? rows
        : [...crowdRows('carriage'), ...crowdRows('platform')];
    final times = visible.map((r) => DateTime.parse(r['updatedAt'])).toList()
      ..sort();
    if (times.isEmpty) return;
    expiry = Timer(
      times.first.add(const Duration(seconds: 91)).difference(appNow()),
      () {
        if (mounted) setState(expire);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = rows;
    final demo = data?['source'] == 'Demo';
    final id = station;
    final active = items.where((v) => v['plate'] == plate).firstOrNull;
    final title = bus
        ? '$id · ${widget.direction == 0 ? "去程" : "返程"}'
        : '月臺與車廂擁擠度';
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: _v11ToolbarHeight(context),
        titleSpacing: 0,
        title: Text(title),
        actions: [
          IconButton(
            tooltip: '重新查詢',
            onPressed: loading ? null : refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: bus && items.isNotEmpty
              ? EdgeInsets.zero
              : const EdgeInsets.all(16),
          children: [
            if (loading) const LinearProgressIndicator(),
            if (!bus && !demo)
              OutlinedButton.icon(
                onPressed: loading ? null : pickCrowdStation,
                icon: const Icon(Icons.place_outlined),
                label: Text(stationName ?? _BoardState.stations[1][id] ?? id),
              ),
            if (!(bus && items.isNotEmpty)) ...[
              if (demo)
                const _InfoStrip('示範資料 · 非即時資訊')
              else if (bus && data != null)
                const _InfoStrip('TDX 車輛定位 · 每 30 秒更新'),
            ],
            if (failed)
              const Text('查詢失敗，請重新整理')
            else if (!bus && data != null) ...[
              ...crowdSection('platform', '月臺擁擠度'),
              ...crowdSection('carriage', '車廂擁擠度'),
            ] else if (bus && items.isEmpty && data != null)
              const Text('此方向暫無有效車輛定位')
            else if (bus && items.isNotEmpty) ...[
              ColoredBox(
                color: Theme.of(context).colorScheme.surface,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      Text(
                        '${items.length} 輛 · ${active?["plate"] ?? "全部車輛"}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        demo ? '示範資料 · 非即時資訊' : 'TDX 車輛定位 · 每 30 秒更新',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(
                height: (MediaQuery.sizeOf(context).height - 350).clamp(
                  260.0,
                  600.0,
                ),
                child: _VehicleMap(active == null ? items : [active]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
                child: Text(
                  '圖資 © 內政部國土測繪中心 · 點車牌定位，再點一次顯示全部',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              Card(
                margin: const EdgeInsets.symmetric(horizontal: 14),
                child: Column(
                  children: [
                    for (final (i, v) in items.indexed) ...[
                      if (i > 0)
                        const Divider(height: 1, indent: 60, endIndent: 14),
                      ListTile(
                        selected: v == active,
                        leading: const _ModeIcon(Icons.directions_bus),
                        title: Text(v['plate']),
                        subtitle: Text(
                          [
                            [
                              if (v['lowFloor'] == true) '低地板',
                              if (v['lowFloor'] == false) '非低地板',
                              if (v['lowFloor'] == null) '低地板資訊未提供',
                              if (v['liftOrRamp'] == true) '升降或坡板設備',
                              if (v['electric'] == true) '電動車',
                            ].join(' · '),
                            '${coords(v)} · ${taipei(v["updatedAt"])}',
                          ].join('\n'),
                        ),
                        trailing: const Icon(Icons.my_location),
                        onTap: () => setState(
                          () => plate = v == active ? null : v['plate'],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> crowdSection(String key, String title) {
    final carriage = key == 'carriage';
    final items = crowdRows(key);
    return [
      _SectionBand(title),
      if (items.isEmpty)
        _InfoStrip(switch (crowdSource(key)['source']) {
          'Unavailable' => carriage ? '車廂資料待北捷授權' : '月臺資料待北捷確認可否提供',
          'Error' => '資料讀取失敗，請重新查詢',
          _ => '暫無有效資料',
        }),
      for (final row in items)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${row["stationId"]} ${_BoardState.stations[1][row["stationId"]] ?? ""}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text('往 ${row["destination"]} · ${taipei(row["updatedAt"])}'),
                const SizedBox(height: 8),
                if (carriage)
                  const Text('依車廂編號排列', style: TextStyle(fontSize: 12)),
                if (carriage)
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final (i, n) in (row['cars'] as List).indexed)
                        _level('${i + 1} 車', n),
                    ],
                  )
                else
                  _level('${row["platform"] ?? ""}月臺', row['platformLevel']),
              ],
            ),
          ),
        ),
    ];
  }

  Widget _level(String label, Object? n) {
    final (name, color) = switch (n) {
      1 => ('舒適', Colors.green),
      2 => ('普通', Colors.yellow),
      3 => ('略多', Colors.orange),
      4 => ('人多', Colors.red),
      _ => ('無資料', Colors.grey),
    };
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        color: color.shade100,
        border: Border.all(color: color.shade700),
      ),
      child: Text(
        '$label · $name',
        style: const TextStyle(color: Colors.black87),
      ),
    );
  }
}

class _CrowdStations extends StatefulWidget {
  const _CrowdStations({required this.query});
  final Query query;

  @override
  State<_CrowdStations> createState() => _CrowdStationsState();
}

class _CrowdStationsState extends State<_CrowdStations> {
  late final directory = widget.query('official/rail/TRTC/stations', null);
  String filter = '';

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Json>(
      future: directory,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(child: Text('無法取得 TDX 車站清單'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final stations = (snapshot.data?['rows'] as List? ?? [])
            .whereType<Json>();
        final visible = stations.where(
          (row) => '${row['id']} ${row['name']}'.toLowerCase().contains(filter),
        );
        return Column(
          children: [
            const _SectionBand('TDX 北捷車站'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                onChanged: (value) =>
                    setState(() => filter = value.trim().toLowerCase()),
                decoration: const InputDecoration(labelText: '搜尋站名或站碼'),
              ),
            ),
            Expanded(
              child: ListView(
                children: [
                  if (filter.isEmpty)
                    ListTile(
                      title: const Text('目前有資料的車站'),
                      onTap: () => Navigator.pop(context, {
                        'id': 'ALL',
                        'name': '目前有資料的車站',
                      }),
                    ),
                  if (visible.isEmpty) const ListTile(title: Text('查無車站')),
                  for (final row in visible)
                    ListTile(
                      title: Text('${row['id']} · ${row['name']}'),
                      onTap: () => Navigator.pop(context, row),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

String vehicleStyle(List<Json> points) {
  final style = jsonDecode(_PickMapState.style) as Json;
  style['sources']['vehicles'] = {
    'type': 'geojson',
    'data': {
      'type': 'MultiPoint',
      'coordinates': [
        for (final p in points) [p['lng'], p['lat']],
      ],
    },
  };
  style['layers'].add({
    'id': 'vehicles',
    'source': 'vehicles',
    'type': 'circle',
    'paint': {
      'circle-radius': 9,
      'circle-color': '#006d77',
      'circle-stroke-color': '#ffffff',
      'circle-stroke-width': 3,
    },
  });
  return jsonEncode(style);
}

class _VehicleMap extends StatelessWidget {
  const _VehicleMap(this.points);
  final List<Json> points;
  @override
  Widget build(BuildContext context) {
    if (!liveEnabled && (Platform.isAndroid || Platform.isIOS)) {
      return _OfflineDiagram(const [], vehicles: points);
    }
    final xs = points.map((p) => (p['lng'] as num).toDouble()).toList()..sort();
    final ys = points.map((p) => (p['lat'] as num).toDouble()).toList()..sort();
    final bounds = LatLngBounds(
      southwest: LatLng(ys.first - .001, xs.first - .001),
      northeast: LatLng(ys.last + .001, xs.last + .001),
    );
    final style = vehicleStyle(points);
    MapLibreMapController? controller;
    return MapLibreMap(
      key: ValueKey(style),
      styleString: style,
      initialCameraPosition: CameraPosition(
        target: LatLng(ys.first, xs.first),
        zoom: 15,
      ),
      onMapCreated: (c) => controller = c,
      onStyleLoadedCallback: () => controller?.moveCamera(
        CameraUpdate.newLatLngBounds(
          bounds,
          left: 25,
          right: 25,
          top: 25,
          bottom: 25,
        ),
      ),
    );
  }
}

class _DepartureList extends StatefulWidget {
  const _DepartureList({
    required this.title,
    required this.rows,
    required this.demo,
    required this.metro,
    required this.receivedAt,
  });
  final String title;
  final List<Json> rows;
  final bool demo, metro;
  final DateTime receivedAt;
  @override
  State<_DepartureList> createState() => _DepartureListState();
}

class _DepartureListState extends State<_DepartureList> {
  String? destination;
  late final Timer timer;
  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 5), (t) {
      setState(() {});
      if (appNow().difference(widget.receivedAt).inSeconds >= 90) {
        t.cancel();
      }
    });
  }

  @override
  void dispose() {
    timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final directions = widget.rows
        .map((r) => r['destination'])
        .whereType<String>()
        .toSet();
    final visible = widget.rows.where(
      (r) => destination == null || r['destination'] == destination,
    );
    return Scaffold(
      appBar: AppBar(title: Text(widget.metro ? '月臺時刻表' : '臺鐵班次時刻')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            _InfoStrip(
              '${widget.demo ? '示範資料' : '看板快照'} · 僅顯示本次查詢的班次，時間為臺灣時間。',
            ),
            Wrap(
              spacing: 6,
              children: [
                ChoiceChip(
                  label: const Text('全部'),
                  selected: destination == null,
                  onSelected: (_) => setState(() => destination = null),
                ),
                for (final d in directions)
                  ChoiceChip(
                    label: Text('往 $d'),
                    selected: destination == d,
                    onSelected: (_) => setState(() => destination = d),
                  ),
              ],
            ),
            _SectionBand(widget.title),
            if (visible.isEmpty) const _InfoStrip('本站暫無班次時刻，請返回看板更新。'),
            if (widget.metro && visible.any((row) => time(row) != '—'))
              _HourGrid([
                for (final row in visible)
                  (time(row), row['destination']?.toString() ?? ''),
              ], destination: destination == null)
            else if (visible.isNotEmpty)
              Card(
                child: Column(
                  children: [
                    for (final row in visible)
                      ListTile(
                        leading: Text(
                          time(row),
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.primary,
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        title: Text(row['service'] ?? '班次'),
                        subtitle: Text(
                          "往 ${row['destination'] ?? '未提供'} · ${row['platform'] ?? '—'} 月臺",
                        ),
                        trailing: Text(row['scheduled'] == null ? '推估' : '表定'),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  String time(Json row) {
    final scheduled = row['scheduled'] as String?;
    if (scheduled != null) return scheduled.split(':').take(2).join(':');
    final timestamp = DateTime.tryParse(row['updatedAt'] ?? ''),
        eta = row['etaSeconds'];
    return timestamp != null &&
            eta is int &&
            row['status'] != 'STALE' &&
            appNow().difference(timestamp).inSeconds < 90
        ? taipei(
            widget.receivedAt.add(Duration(seconds: eta)).toIso8601String(),
          )
        : '—';
  }
}
