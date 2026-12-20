part of 'main.dart';

List<Json> _path(Json leg) =>
    leg['busShape'] as List<Json>? ??
    leg['footPath']?['points'] as List<Json>? ??
    _points(leg).where(_located).toList();
Json parseFootRoute(Json result, Json a, Json b) {
  if (result['code'] != 'Ok' || (result['routes'] as List).isEmpty) {
    throw const FormatException();
  }
  final r = result['routes'][0];
  final points = <Json>[
    for (final c in r['geometry']['coordinates'])
      {'lat': (c[1] as num).toDouble(), 'lng': (c[0] as num).toDouble()},
  ];
  if (points.length < 2 ||
      points.any((p) => !inRegion(p)) ||
      r['distance'] <= 0) {
    throw const FormatException();
  }
  for (final pair in [(a, points.first), (b, points.last)]) {
    if (Geolocator.distanceBetween(
          pair.$1['lat'],
          pair.$1['lng'],
          pair.$2['lat'],
          pair.$2['lng'],
        ) >
        80) {
      throw const FormatException();
    }
  }
  final steps = <String>[];
  for (final s in r['legs'][0]['steps']) {
    if (s['distance'] < 1) continue;
    final m = s['maneuver'];
    final action = m['type'] == 'depart'
        ? '出發'
        : switch (m['modifier']) {
            'left' => '左轉',
            'right' => '右轉',
            'slight left' => '向左前方',
            'slight right' => '向右前方',
            'sharp right' => '向右後方',
            'sharp left' => '向左後方',
            'uturn' => '迴轉',
            'straight' => '直行',
            _ => '沿路前進',
          };
    steps.add("$action · ${_name(s, '步道')} ${s['distance'].round()} m");
  }
  return {
    'points': points,
    'meters': r['distance'].round(),
    'minutes': (r['duration'] / 60).ceil(),
    'steps': steps,
  };
}

DateTime? _lastFootRequest;
Future<Json> _routeWalk(Json a, Json b) async {
  if (!liveEnabled) throw const FormatException('離線模式無步行路徑服務');
  final now = DateTime.now();
  if (_lastFootRequest != null &&
      now.difference(_lastFootRequest!).inMilliseconds < 1100) {
    throw const FormatException();
  }
  _lastFootRequest = now;
  final client = HttpClient()
    ..userAgent = 'GreenWayTaipei/0.5 (Flutter pedestrian routing)'
    ..connectionTimeout = const Duration(seconds: 6);
  String xy(Json p) =>
      "${p['lng'].toStringAsFixed(6)},${p['lat'].toStringAsFixed(6)}";
  final base = Uri.parse(_walkBase);
  if (base.scheme != 'https' || base.userInfo.isNotEmpty || base.host.isEmpty) {
    throw const FormatException();
  }
  final uri = base.replace(
    path: "${base.path.replaceFirst(RegExp(r'/+$'), '')}/${xy(a)};${xy(b)}",
    queryParameters: {
      'overview': 'full',
      'geometries': 'geojson',
      'steps': 'true',
    },
  );
  try {
    final req = await client.getUrl(uri);
    req.followRedirects = false;
    final res = await req.close().timeout(const Duration(seconds: 12));
    if (res.statusCode != 200) throw const FormatException();
    return parseFootRoute(
      jsonDecode(
        await utf8.decoder
            .bind(res)
            .join()
            .timeout(const Duration(seconds: 10)),
      ),
      a,
      b,
    );
  } finally {
    client.close(force: true);
  }
}

class _Attribution extends StatelessWidget {
  const _Attribution();
  @override
  Widget build(BuildContext context) => Wrap(
    children: [
      TextButton(
        onPressed: () => _link(
          context,
          Uri.parse('https://www.openstreetmap.org/copyright'),
        ),
        child: const Text('© OpenStreetMap 貢獻者'),
      ),
      TextButton(
        onPressed: () => _link(
          context,
          Uri.parse('https://www.openstreetmap.org/fixthemap'),
        ),
        child: const Text('回報圖資錯誤'),
      ),
    ],
  );
}

const _walkBase = String.fromEnvironment(
  'WALK_BASE',
  defaultValue: 'https://routing.openstreetmap.de/routed-foot/route/v1/driving',
);

class _WalkPath extends StatefulWidget {
  const _WalkPath({required this.leg, required this.demo});
  final Json leg;
  final bool demo;
  @override
  State<_WalkPath> createState() => _WalkPathState();
}

class _WalkPathState extends State<_WalkPath> {
  bool busy = false, failed = false;
  Future<void> fetch() async {
    final p = _points(widget.leg);
    setState(() {
      busy = true;
      failed = false;
    });
    try {
      final route = await _routeWalk(p.first, p.last);
      if (!mounted) return;
      widget.leg['footPath'] = route;
    } catch (_) {
      failed = true;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final path = widget.leg['footPath'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
            height: 250,
            child: Stack(
              fit: StackFit.expand,
              children: [
                _RouteMap([widget.leg], inline: true, key: ObjectKey(path)),
                Positioned(
                  right: 8,
                  top: 8,
                  child: FilledButton.tonalIcon(
                    onPressed: () =>
                        _map(context, [widget.leg], '步行地圖', widget.demo),
                    icon: const Icon(Icons.fullscreen),
                    label: const Text('步行地圖'),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (path == null)
          const Text('虛線為起終點示意，尚未查詢步道。', textAlign: TextAlign.center),
        TextButton(
          onPressed: () =>
              _link(context, Uri.parse('https://maps.nlsc.gov.tw/')),
          child: const Text('圖資來源 · 內政部國土測繪中心'),
        ),
        if (path != null) const _Attribution(),
        if (!widget.demo) ...[
          OutlinedButton.icon(
            icon: const Icon(Icons.directions_walk),
            label: const Text('開啟 Google 地圖步行導航'),
            onPressed: () => _link(
              context,
              Uri.https('www.google.com', '/maps/dir/', {
                'api': '1',
                'origin': coords(_points(widget.leg).first),
                'destination': coords(_points(widget.leg).last),
                'travelmode': 'walking',
              }),
            ),
          ),
          const Text('開啟後會將本段起訖座標交給 Google 地圖。'),
        ],
        if (path == null) ...[
          _InfoStrip(
            '查詢路徑會將這段座標送至 ${Uri.tryParse(_walkBase)?.host ?? "步行服務"}，服務可能記錄請求。',
            icon: Icons.directions_walk,
          ),
          if (failed) const _InfoStrip('目前無法取得鄰近步道，請稍後重試或參考端點示意。'),
          if (busy)
            const LinearProgressIndicator()
          else
            OutlinedButton.icon(
              onPressed: fetch,
              icon: const Icon(Icons.alt_route),
              label: const Text('查詢實際步行路徑'),
            ),
        ] else ...[
          Text(
            "步道路網 · ${path['meters']} m · 約 ${path['minutes']} 分",
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const Text('不含站內與等紅燈時間，請依現場標示通行。'),
          for (final s in path['steps'])
            ListTile(
              leading: const _ModeIcon(Icons.turn_slight_right),
              title: Text(s),
            ),
        ],
      ],
    );
  }
}
