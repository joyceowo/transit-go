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
    setState(() => loading = true);
    try {
      final result = await widget.query(
        '${widget.path}/${bus ? "vehicles" : "crowding"}',
        null,
      );
      if (!mounted) return;
      data = result;
      failed = false;
      expire();
    } catch (_) {
      if (!mounted) return;
      failed = true;
      data = null;
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  List<Json> get rows => freshDetails(
    data ?? {},
    DateTime.now(),
    direction: bus ? widget.direction : null,
    pattern: widget.pattern,
  );
  void expire() {
    expiry?.cancel();
    final times = rows.map((r) => DateTime.parse(r['updatedAt'])).toList()
      ..sort();
    if (times.isEmpty) return;
    expiry = Timer(
      times.first.add(const Duration(seconds: 91)).difference(DateTime.now()),
      () {
        if (mounted) setState(expire);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = rows;
    final demo = data?['source'] == 'Demo';
    final id = widget.path.split('/').last;
    final active = items.where((v) => v['plate'] == plate).firstOrNull;
    final title = bus
        ? '$id · ${widget.direction == 0 ? "去程" : "返程"}'
        : '月臺與車廂擁擠度';
    return Scaffold(
      appBar: AppBar(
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
          padding: const EdgeInsets.all(16),
          children: [
            if (loading) const LinearProgressIndicator(),
            if (demo)
              const _InfoStrip('示範資料 · 非即時資訊')
            else if (data != null && data!['source'] != 'Unavailable')
              _InfoStrip(bus ? 'TDX 車輛定位 · 每 30 秒更新' : '擁擠度快照 · 每 30 秒更新'),
            if (failed)
              const Text('查詢失敗，請重新整理')
            else if (data?['source'] == 'Unavailable')
              const Text('尚未接入授權人潮資料，無法顯示月臺或車廂擁擠度。')
            else if (items.isEmpty && data != null)
              Text(bus ? '此方向暫無有效車輛定位' : '本站暫無有效人潮資料')
            else if (bus && items.isNotEmpty) ...[
              Text(
                '${items.length} 輛 · ${active?["plate"] ?? "全部車輛"}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              SizedBox(
                height: 260,
                child: _VehicleMap(active == null ? items : [active]),
              ),
              const Text('圖資 © 內政部國土測繪中心 · 點車牌定位，再點一次顯示全部'),
              for (final v in items)
                ListTile(
                  selected: v == active,
                  leading: const _ModeIcon(Icons.directions_bus),
                  title: Text(v['plate']),
                  subtitle: Text('${coords(v)} · ${taipei(v["updatedAt"])}'),
                  trailing: const Icon(Icons.my_location),
                  onTap: () =>
                      setState(() => plate = v == active ? null : v['plate']),
                ),
            ] else if (!bus && items.isNotEmpty) ...[
              const _SectionBand('月臺與車廂'),
              const Text('依資料順序顯示各車廂。月臺與車廂分別標示，缺值顯示無資料。'),
              for (final r in items)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${r["stationId"]} ${_BoardState.stations[1][r["stationId"]] ?? ""}',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          '往${r["destination"]} · ${taipei(r["updatedAt"])}',
                        ),
                        const SizedBox(height: 8),
                        _level('${r["platform"] ?? ""}月臺', r["platformLevel"]),
                        const Divider(),
                        if ((r['cars'] as List).isEmpty) const Text('車廂無資料'),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final (i, n) in (r['cars'] as List).indexed)
                              _level('${i + 1} 車', n),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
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
      if (DateTime.now().difference(widget.receivedAt).inSeconds >= 90) {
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
            DateTime.now().difference(timestamp).inSeconds < 90
        ? taipei(
            widget.receivedAt.add(Duration(seconds: eta)).toIso8601String(),
          )
        : '—';
  }
}
