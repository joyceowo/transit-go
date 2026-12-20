part of 'main.dart';

List<Json> _points(Json leg) => (leg['waypoints'] as List? ?? []).cast<Json>();
bool _located(Json p) => p['lat'] is num && p['lng'] is num;
String _name(Json p, String fallback) =>
    (p['name'] as String?)?.trim().isNotEmpty == true ? p['name'] : fallback;
Future<void> _open(BuildContext context, String title, List<Widget> children) {
  return Navigator.push<void>(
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
  if (!liveEnabled || Platform.environment.containsKey('FLUTTER_TEST')) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('離線測試不開啟外部連結。')));
    return;
  }
  try {
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
  } catch (_) {}
  if (context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('無法開啟連結，請確認瀏覽器或地圖應用程式。')));
  }
}

Future<void> _showSegment(
  BuildContext context,
  Json leg,
  bool demo, {
  Query query = api,
}) {
  final pts = _points(leg), walk = leg['mode'] == 'WALK';
  final a = pts.first, b = pts.last;
  final valid = _located(a) && _located(b);
  final minutes = !walk
      ? null
      : leg['minutes'] ??
            DateTime.parse(
              leg['arrive'],
            ).difference(DateTime.parse(leg['depart'])).inMinutes;
  return _open(context, walk ? '步行導引' : '逐站詳情', [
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
      if (valid) _WalkPath(leg: leg, demo: demo),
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
    ],
    if (valid &&
        !demo &&
        leg['mode'] == 'BUS' &&
        leg['busRoute'] is String &&
        leg['pattern'] is String &&
        leg['direction'] is int)
      _BusMapButton(
        query: query,
        path: 'bus/${_busPath(leg['busRoute'])}',
        pattern: leg['pattern'],
        direction: leg['direction'],
        name: leg['name'],
        stops: pts,
        segment: true,
      )
    else if (valid && !walk)
      FilledButton.icon(
        onPressed: () => _map(context, [leg], '乘車路段', demo),
        icon: const Icon(Icons.map_outlined),
        label: Text('乘車路段'),
      ),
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

class _RouteMap extends StatefulWidget {
  const _RouteMap(this.routes, {this.inline = false, this.focus, super.key});
  final Json? focus;
  final List<Json> routes;
  final bool inline;

  @override
  State<_RouteMap> createState() => _RouteMapState();
}

class _RouteMapState extends State<_RouteMap> {
  MapLibreMapController? controller;

  @override
  Widget build(BuildContext context) {
    final routes = widget.routes;
    final visible = widget.focus == null ? routes : [widget.focus!];
    if (!liveEnabled && (Platform.isAndroid || Platform.isIOS)) {
      return _OfflineDiagram(visible);
    }
    final extent = [
      ...visible.expand(_points).where(_located),
      ...visible.expand(_path),
    ];
    final style = jsonDecode(_PickMapState.style) as Json;
    final sources = style['sources'] as Json;
    final layers = style['layers'] as List;
    for (final (i, leg) in [
      ...routes.where((l) => l != widget.focus),
      if (widget.focus != null) widget.focus!,
    ].indexed) {
      final walk = leg['mode'] == 'WALK';
      final coordinates = [
        for (final p in _path(leg)) [p['lng'], p['lat']],
      ];
      if (coordinates.length < 2) continue;
      sources['part$i'] = {
        'type': 'geojson',
        'data': {'type': 'LineString', 'coordinates': coordinates},
      };
      layers.add({
        'id': 'path$i',
        'type': 'line',
        'source': 'part$i',
        'paint': {
          'line-color': _guideColor(leg),
          'line-opacity': widget.focus == null || leg == widget.focus
              ? 1.0
              : 0.18,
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
          for (final p in visible.expand(_points).where(_located))
            [p['lng'], p['lat']],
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
        'circle-stroke-color': widget.focus == null
            ? '#00777F'
            : _guideColor(widget.focus!),
      },
    });
    final ys = extent.map((p) => (p['lat'] as num).toDouble()).toList()..sort();
    final xs = extent.map((p) => (p['lng'] as num).toDouble()).toList()..sort();
    final bounds = LatLngBounds(
      southwest: LatLng(ys.first - .0004, xs.first - .0004),
      northeast: LatLng(ys.last + .0004, xs.last + .0004),
    );
    void fit() => controller?.moveCamera(
      CameraUpdate.newLatLngBounds(
        bounds,
        left: 40,
        right: 40,
        top: 40,
        bottom: 40,
      ),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        MapLibreMap(
          styleString: jsonEncode(style),
          initialCameraPosition: CameraPosition(
            target: toLatLng(extent.first),
            zoom: 14,
          ),
          onMapCreated: (c) => controller = c,
          onStyleLoadedCallback: fit,
        ),
        if (!widget.inline)
          Positioned(
            right: 12,
            top: 12,
            child: IconButton.filledTonal(
              tooltip: '顯示全程',
              onPressed: fit,
              icon: const Icon(Icons.fit_screen),
            ),
          ),
      ],
    );
  }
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
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (ctx) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(child: _RouteMap(routes)),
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
                routes.any((leg) => leg['busShape'] != null)
                    ? 'TDX 公車路線線型 · 圓點為站牌，臨時改道請看公告。'
                    : routed
                    ? '藍線為站序 · 綠線為步道路網 · 虛線為示意'
                    : '實線依站序連線 · 虛線步行 · 非實際路徑',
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

class _BusMapButton extends StatefulWidget {
  const _BusMapButton({
    super.key,
    required this.query,
    required this.path,
    required this.pattern,
    required this.direction,
    required this.name,
    required this.stops,
    this.segment = false,
  });
  final bool segment;
  final Query query;
  final String path, pattern, name;
  final int direction;
  final List<Json> stops;
  @override
  State<_BusMapButton> createState() => _BusMapButtonState();
}

class _BusMapButtonState extends State<_BusMapButton> {
  bool busy = false;

  Future<void> show() async {
    setState(() => busy = true);
    final stops = widget.stops.where(_located).toList();
    if (!widget.segment) {
      stops.sort((a, b) => (a['seq'] as int).compareTo(b['seq']));
    }
    final leg = <String, dynamic>{'mode': 'BUS', 'waypoints': stops};
    try {
      final result = await widget.query(
        '${widget.path}/shape?direction=${widget.direction}&pattern=${Uri.encodeQueryComponent(widget.pattern)}',
        null,
      );
      if (result['source'] == 'Tdx' && result['coordinates'] is List) {
        final points = <Json>[
          for (final pair in result['coordinates'])
            {'lng': pair[0] as num, 'lat': pair[1] as num},
        ];
        final path = widget.segment ? busSegment(points, stops) : points;
        if (path.length >= 2) leg['busShape'] = path;
      }
    } catch (_) {
      // Keep the labelled stop-to-stop diagram available during an outage.
    }
    if (!mounted) return;
    setState(() => busy = false);
    _map(context, [leg], '${widget.name} · 公車路線圖', false);
  }

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: busy ? null : show,
    icon: const Icon(Icons.route),
    label: Text(
      busy
          ? '讀取路線中…'
          : widget.segment
          ? '乘車路段'
          : '公車路線圖',
    ),
  );
}

// Clip only if each stop has an unambiguous, ordered projection. At this
// latitude 0.001 degrees of longitude is about 101 metres.
List<Json> busSegment(List<Json> line, List<Json> stops) {
  if (line.length < 2 || stops.length < 2) return [];
  Offset xy(Json p) => Offset(p['lng'] * 101000.0, p['lat'] * 111000.0);
  final vertices = line.map(xy).toList();
  final positions = <double>[];
  for (final stop in stops) {
    final target = xy(stop);
    final candidates = <(double, double)>[];
    var best = double.infinity;
    for (var i = 0; i < vertices.length - 1; i++) {
      final delta = vertices[i + 1] - vertices[i];
      if (delta.distanceSquared == 0) continue;
      final diff = target - vertices[i];
      final t =
          ((diff.dx * delta.dx + diff.dy * delta.dy) / delta.distanceSquared)
              .clamp(0.0, 1.0);
      final distance = (diff - delta * t).distance;
      if (distance <= 100) {
        candidates.add((i + t, distance));
        if (distance < best) best = distance;
      }
    }
    if (candidates.isEmpty) return [];
    final near = candidates.where((c) => c.$2 <= best + 5);
    if (near.last.$1 - near.first.$1 > 1) return [];
    final position = near.firstWhere((c) => c.$2 == best).$1;
    if (positions.isNotEmpty && position <= positions.last) return [];
    positions.add(position);
  }
  Json at(double position) {
    if (position == position.floor()) return line[position.floor()];
    final point = Offset.lerp(
      vertices[position.floor()],
      vertices[position.ceil()],
      position % 1,
    )!;
    return {'lng': point.dx / 101000, 'lat': point.dy / 111000};
  }

  return [
    at(positions.first),
    for (var i = positions.first.floor() + 1; i < positions.last; i++) line[i],
    at(positions.last),
  ];
}
