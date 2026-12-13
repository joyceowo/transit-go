part of 'main.dart';

List<Json> _points(Json leg) => (leg['waypoints'] as List? ?? []).cast<Json>();
bool _located(Json p) => p['lat'] is num && p['lng'] is num;
String _name(Json p, String fallback) =>
    (p['name'] as String?)?.trim().isNotEmpty == true ? p['name'] : fallback;
void _open(BuildContext context, String title, List<Widget> children) {
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: children,
          ),
        ),
      ),
    ),
  );
}

void _showDirect(
  BuildContext context,
  Json row,
  Json origin,
  Json destination,
  int speed,
  bool demo,
) {
  final stops = _points(row);
  if (stops.length < 2) return;
  Json walk(Json a, Json b, int meters) => {
    'mode': 'WALK',
    'meters': meters,
    'waypoints': [a, b],
    'straight': true,
    'minutes': (meters / [60, 75, 90][speed]).ceil(),
  };
  final first = walk(
    {...origin, 'name': origin['label']},
    stops.first,
    row['boardingStop']['walkMeters'],
  );
  final last = walk(stops.last, {
    ...destination,
    'name': destination['label'],
  }, row['alightingStop']['walkMeters']);
  _open(context, '直達行程', [
    if (demo) const _InfoStrip('示範資料 · 不可用於搭乘'),
    Text(row['routeTitle'], style: Theme.of(context).textTheme.titleLarge),
    _TripTools(
      legs: [
        first,
        {'mode': 'BUS', 'name': row['routeTitle'], 'waypoints': stops},
        last,
      ],
      demo: demo,
    ),
    for (final pair in [('前往上車站', first), ('下車後步行', last)])
      Card(
        elevation: 0,
        child: ListTile(
          leading: const _ModeIcon(Icons.directions_walk),
          title: Text(pair.$1),
          subtitle: Text(
            "直線 ${pair.$2['meters']} m · 估計至少 ${pair.$2['minutes']} 分",
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _showSegment(context, pair.$2, demo),
        ),
      ),
    ..._stopList(stops),
  ]);
}

List<Widget> _stopList(List<Json> stops) => [
  for (int i = 0; i < stops.length; i++)
    ListTile(
      leading: CircleAvatar(
        backgroundColor: i == 0
            ? teal
            : i == stops.length - 1
            ? blue
            : Colors.blueGrey.shade100,
        foregroundColor: i == 0 || i == stops.length - 1
            ? Colors.white
            : Colors.black87,
        radius: 16,
        child: Text('${i + 1}'),
      ),
      title: Text(_name(stops[i], '未提供站名')),
      trailing: Text(
        i == 0
            ? '上車'
            : i == stops.length - 1
            ? '下車'
            : '',
      ),
    ),
];

Future<void> _link(BuildContext context, Uri uri) async {
  try {
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
  } catch (_) {}
  if (context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('無法開啟連結，請確認瀏覽器或地圖應用程式。')));
  }
}

void _showSegment(BuildContext context, Json leg, bool demo) {
  final pts = _points(leg), walk = leg['mode'] == 'WALK';
  final a = pts.first, b = pts.last;
  final valid = _located(a) && _located(b);
  final minutes =
      leg['minutes'] ??
      DateTime.parse(
        leg['arrive'],
      ).difference(DateTime.parse(leg['depart'])).inMinutes;
  _open(context, walk ? '步行導引' : '逐站詳情', [
    if (demo) const _InfoStrip('示範資料 · 不可用於搭乘'),
    Text(
      "${_name(a, '起點')} → ${_name(b, '終點')}",
      style: Theme.of(context).textTheme.titleLarge,
    ),
    const SizedBox(height: 12),
    if (walk) ...[
      _InfoStrip(
        "${leg['straight'] == true ? '直線估算' : '表定步行'} · ${leg['meters'] > 0 ? '${leg['meters']} m' : '距離未提供'} · $minutes 分",
      ),
      for (final p in [a, b])
        Card(
          elevation: 0,
          child: ListTile(
            leading: Icon(
              identical(p, a) ? Icons.trip_origin : Icons.flag,
              color: teal,
            ),
            title: Text(_name(p, identical(p, a) ? '起點' : '終點')),
            subtitle: Text(_located(p) ? coords(p) : '座標未提供'),
          ),
        ),
      if (valid) _WalkPath(leg: leg, demo: demo),
    ],
    if (valid)
      FilledButton.icon(
        onPressed: () => _map(context, [leg], walk ? '步行地圖' : '乘車路段', demo),
        icon: const Icon(Icons.map_outlined),
        label: Text(walk ? '步行地圖' : '乘車路段'),
      ),
    if (walk && valid && !demo) ...[
      OutlinedButton.icon(
        icon: const Icon(Icons.directions_walk),
        label: const Text('開啟 Google 地圖步行導航'),
        onPressed: () => _link(
          context,
          Uri.https('www.google.com', '/maps/dir/', {
            'api': '1',
            'origin': coords(a),
            'destination': coords(b),
            'travelmode': 'walking',
          }),
        ),
      ),
      const Text('開啟後會將本段起訖座標交給 Google 地圖。'),
    ],
    if (!walk) ...[
      if (pts.length == 2 && leg['stops'] == 0) const Text('未提供中途站，僅列起訖。'),
      ..._stopList(pts),
    ],
  ]);
}

class _TripTools extends StatelessWidget {
  const _TripTools({
    required this.legs,
    required this.demo,
    this.showStart = true,
  });
  final bool showStart;
  final List<Json> legs;
  final bool demo;
  @override
  Widget build(BuildContext context) {
    final rail = legs.where((l) => l['mode'] == 'METRO').toList();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Wrap(
        spacing: 8,
        children: [
          if (legs.any((l) => _points(l).where(_located).length >= 2))
            FilledButton.tonalIcon(
              onPressed: () => _map(context, legs, '路線總覽', demo),
              icon: const Icon(Icons.map_outlined),
              label: const Text('路線總覽'),
            ),
          if (rail.isNotEmpty)
            OutlinedButton.icon(
              onPressed: () => _access(context, legs),
              icon: const Icon(Icons.elevator_outlined),
              label: const Text('出口與電梯'),
            ),
          if (showStart && legs.any(_rideLeg))
            FilledButton.icon(
              onPressed: () => context
                  .findAncestorStateOfType<_GreenWayState>()!
                  .openRide(legs: legs, demo: demo),
              icon: const Icon(Icons.notifications_active_outlined),
              label: const Text('開始乘車'),
            ),
        ],
      ),
    );
  }
}

void _access(
  BuildContext context,
  List<Json> legs, [
  String? selected,
  LiftReport? report,
]) {
  final info = {
    for (final s in metroStations.entries)
      if (s.key != '台北車站' && s.key != '台北101/世貿')
        s.key: ('', s.value[1] as String, metroDetails(s.key)),
    '台北車站': (
      '051',
      'M2、M4',
      '淡水信義線可從 M1、M2 間搭 3 號電梯至 B3，再搭 2 號至 B4 月臺。板南線可由 M4 搭 5 號至 B1，依指標轉 4 號至 B2，再轉 6 號至 B3 月臺。',
    ),
    '台北101/世貿': ('100', '3、5', '信義路南側可使用 3 號出口，北側近市府路可使用 5 號出口。進入付費區後搭月臺電梯。'),
  };
  final names = <String>{?selected};
  for (final l in legs.where((l) => l['mode'] == 'METRO')) {
    final p = _points(l);
    if (p.isNotEmpty) {
      for (final s in [p.first, p.last]) {
        names.add(metroName(_name(s, '未提供站名')));
      }
    }
  }
  _open(context, '出口與電梯', [
    const _InfoStrip('北捷公開設施資料 · 請依現場公告確認電梯狀態。', icon: Icons.accessible),
    for (final p
        in legs
            .expand(_points)
            .where((p) => p['kind'] == 'entrance')
            .map((p) => p['name'])
            .toSet())
      ListTile(
        leading: const Icon(Icons.exit_to_app),
        title: Text('表定出入口 · $p'),
        subtitle: const Text('不代表設有電梯'),
      ),
    if (names.isEmpty) const Text('本行程未提供車站資訊。'),
    for (final n in names)
      Card(
        elevation: 0,
        child: Column(
          children: [
            ListTile(
              leading: const _ModeIcon(Icons.elevator),
              title: Text(n),
              subtitle: Text(
                info.containsKey(n)
                    ? '電梯或輪椅坡道 · ${info[n]!.$2}'
                    : '尚無核實的電梯資料，請洽站務人員。',
              ),
            ),
            if (info[n] case final details?) ...[
              _LiftPanel(station: n, initial: report),
              ListTile(
                title: const Text('無障礙動線'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _open(context, '無障礙動線', [
                  Text(n, style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(details.$3),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text('以上為進站方向，出站請循反向指標。僅提供站內參考，未驗證全程無障礙或即時運轉。'),
                ]),
              ),
              TextButton(
                onPressed: () => _link(
                  context,
                  Uri.parse(
                    details.$1.isEmpty
                        ? _facilitiesUrl
                        : 'https://web.metro.taipei/pages2026/WebStation/${details.$1}',
                  ),
                ),
                child: const Text('查看官方設施資料'),
              ),
            ],
          ],
        ),
      ),
  ]);
}

void _map(BuildContext context, List<Json> legs, String title, bool demo) {
  final routes = legs
      .where(
        (l) => l['mode'] != 'WAIT' && _points(l).where(_located).length >= 2,
      )
      .toList();
  if (routes.isEmpty) return;
  final points = routes.expand(_points).where(_located).toList();
  final routed = routes.any((l) => l['footPath'] != null);
  final extent = [...points, for (final l in routes) ..._path(l)];
  final style = jsonDecode(_PickMapState.style) as Json;
  final sources = style['sources'] as Json;
  final layers = style['layers'] as List;
  for (final (i, leg) in routes.indexed) {
    final walk = leg['mode'] == 'WALK';
    final coordinates = [
      for (final p in _path(leg)) [p['lng'], p['lat']],
    ];
    sources['part$i'] = {
      'type': 'geojson',
      'data': {'type': 'LineString', 'coordinates': coordinates},
    };
    layers.add({
      'id': 'path$i',
      'type': 'line',
      'source': 'part$i',
      'paint': {
        'line-color': walk ? '#00777F' : '#1763CF',
        'line-width': 5,
        if (walk && leg['footPath'] == null) 'line-dasharray': [1.5, 1.5],
      },
    });
  }
  sources['stops'] = {
    'type': 'geojson',
    'data': {
      'type': 'MultiPoint',
      'coordinates': [
        for (final p in points) [p['lng'], p['lat']],
      ],
    },
  };
  layers.add({
    'id': 'dots',
    'source': 'stops',
    'type': 'circle',
    'paint': {
      'circle-radius': 5,
      'circle-color': '#ffffff',
      'circle-stroke-width': 3,
      'circle-stroke-color': '#00777F',
    },
  });
  final ys = extent.map((p) => (p['lat'] as num).toDouble()).toList()..sort();
  final xs = extent.map((p) => (p['lng'] as num).toDouble()).toList()..sort();
  final bounds = LatLngBounds(
    southwest: LatLng(ys.first - .0004, xs.first - .0004),
    northeast: LatLng(ys.last + .0004, xs.last + .0004),
  );
  MapLibreMapController? controller;
  void fit() => controller?.moveCamera(
    CameraUpdate.newLatLngBounds(
      bounds,
      left: 40,
      right: 40,
      top: 40,
      bottom: 40,
    ),
  );
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (ctx) => Scaffold(
        appBar: AppBar(
          title: Text(title),
          actions: [
            IconButton(
              tooltip: '顯示全程',
              onPressed: fit,
              icon: const Icon(Icons.fit_screen),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: MapLibreMap(
                  styleString: jsonEncode(style),
                  initialCameraPosition: CameraPosition(
                    target: toLatLng(points.first),
                    zoom: 14,
                  ),
                  onMapCreated: (c) => controller = c,
                  onStyleLoadedCallback: fit,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Text(
                  "${demo ? '示範 · ' : ''}${_name(points.first, '起點')} → ${_name(points.last, '終點')}",
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              _InfoStrip(
                routed
                    ? '藍線為站序 · 綠線為步道路網 · 虛線為示意'
                    : '藍線乘車 · 虛線步行 · 依已知座標連線，非實際路徑',
              ),
              if (routed) const _Attribution(),
              TextButton(
                onPressed: () =>
                    _link(ctx, Uri.parse('https://maps.nlsc.gov.tw/')),
                child: const Text('圖資來源 · 內政部國土測繪中心'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
