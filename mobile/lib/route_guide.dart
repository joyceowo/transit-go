part of 'main.dart';

String _guideColor(Json leg) {
  if (leg['mode'] == 'WALK') return '#00777F';
  if (leg['mode'] == 'TRA') return '#203C68';
  if (leg['mode'] == 'METRO') {
    final line = (leg['line'] ?? leg['name']).toString();
    for (final entry in const {
      '松山新店': '#008457',
      '中和新蘆': '#CC5909',
      '淡水信義': '#E4002B',
      '板南': '#0070BD',
      '文湖': '#976739',
      '環狀': '#B68A00',
    }.entries) {
      if (line.contains(entry.key)) return entry.value;
    }
  }
  return '#1763CF';
}

void _openRouteGuide(BuildContext context, List<Json> legs, bool demo) {
  final steps = <Json>[];
  for (final leg in legs.where((l) => l['mode'] != 'WAIT')) {
    final previous = steps.lastOrNull;
    // Some plans give only the two services, without a transfer leg.
    if (previous != null &&
        previous['mode'] != 'WALK' &&
        leg['mode'] != 'WALK') {
      steps.add({
        'mode': 'WALK',
        'transferOnly': true,
        'from': previous['to'],
        'to': leg['from'],
        'depart': previous['arrive'],
        'arrive': leg['depart'],
        'waypoints': [
          if (_points(previous).isNotEmpty) _points(previous).last,
          if (_points(leg).isNotEmpty) _points(leg).first,
        ],
      });
    }
    steps.add(leg);
  }
  if (steps.isEmpty) return;
  Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => _RouteGuide(steps, demo)),
  );
}

class _RouteGuide extends StatefulWidget {
  const _RouteGuide(this.steps, this.demo);
  final List<Json> steps;
  final bool demo;
  @override
  State<_RouteGuide> createState() => _RouteGuideState();
}

class _RouteGuideState extends State<_RouteGuide> {
  List<Json> get steps => widget.steps;
  int? selected;
  double fraction = .55;

  void show(int? index) => setState(() => selected = index);

  int? minutes(Json a, Json b, {bool gap = false}) {
    final start = _time(a[gap ? 'arrive' : 'depart']);
    final end = _time(b[gap ? 'depart' : 'arrive']);
    if (start == null || end == null || end.isBefore(start)) return null;
    return (end.difference(start).inSeconds / 60).ceil();
  }

  String place(Json leg, bool start) {
    final points = _points(leg);
    final fallback = start ? '起點' : '終點';
    final label = leg[start ? 'from' : 'to']?.toString().trim();
    if (label != null && label.isNotEmpty && label != '已選位置') return label;
    return points.isEmpty
        ? fallback
        : _name(start ? points.first : points.last, fallback);
  }

  bool transfer(int i) =>
      steps[i]['mode'] == 'WALK' &&
      steps.take(i).any((l) => l['mode'] != 'WALK') &&
      steps.skip(i + 1).any((l) => l['mode'] != 'WALK');

  String title(int i) {
    final leg = steps[i];
    if (leg['mode'] != 'WALK') {
      return leg['name'] == null ? leg['line'] ?? '乘車' : _service(leg);
    }
    if (transfer(i)) return '${place(leg, true)}轉乘';
    return '步行到${place(leg, false)}';
  }

  String description(int i) {
    final leg = steps[i];
    final walk = leg['mode'] == 'WALK';
    final wait = i + 1 < steps.length && steps[i + 1]['mode'] != 'WALK'
        ? minutes(leg, steps[i + 1], gap: true)
        : null;
    return [
      if (walk) ...[
        if (leg['transferOnly'] == true) '轉乘時間含候車',
        if (leg['straight'] == true) '直線估算',
        if ((leg['meters'] ?? 0) > 0) "${leg['meters']} m",
        if (transfer(i) && place(leg, true) != place(leg, false))
          '步行至${place(leg, false)}',
      ] else ...[
        if ((leg['headsign'] ?? '') != '') "往${leg['headsign']}",
        if ((leg['stops'] ?? 0) > 0) "${leg['stops']} 站",
        '至${place(leg, false)}',
      ],
      if (wait != null && wait > 0) '另候車 $wait 分',
    ].join(' · ');
  }

  Widget row(int i) {
    final leg = steps[i];
    final duration = leg['minutes'] ?? minutes(leg, leg);
    final detail = description(i);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        radius: 18,
        backgroundColor: Color(
          int.parse(_guideColor(leg).substring(1), radix: 16) | 0xff000000,
        ),
        child: Icon(
          switch (leg['mode']) {
            'WALK' => Icons.directions_walk,
            'BUS' => Icons.directions_bus,
            _ => Icons.train,
          },
          color: Colors.white,
          size: 20,
        ),
      ),
      title: Text(
        title(i),
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
      subtitle: detail.isEmpty ? null : Text(detail),
      trailing: duration == null
          ? const Icon(Icons.chevron_right)
          : Text('$duration 分'),
      onTap: () => show(i),
    );
  }

  List<Widget> overview(BuildContext context) {
    final duration = minutes(steps.first, steps.last);
    final rides = steps.where((l) => l['mode'] != 'WALK').length;
    final walks = steps.where((l) => l['mode'] == 'WALK');
    final meters = walks.fold<num>(0, (sum, l) => sum + (l['meters'] ?? 0));
    return [
      Text(
        [
          if (duration != null) '$duration 分鐘',
          if (rides > 1) '轉乘 ${rides - 1} 次',
          if (meters > 0 && walks.every((l) => (l['meters'] ?? 0) > 0))
            '步行 $meters m',
        ].join(' · '),
        style: Theme.of(context).textTheme.titleLarge,
      ),
      Text(
        "${_hm(_time(steps.first['depart']))} 出發 → ${_hm(_time(steps.last['arrive']))} 抵達",
      ),
      const Divider(),
      for (int i = 0; i < steps.length; i++) row(i),
    ];
  }

  List<Widget> detail(BuildContext context, int i) {
    final leg = steps[i], pts = _points(leg);
    final walk = leg['mode'] == 'WALK';
    final next = i + 1 < steps.length ? steps[i + 1] : null;
    final duration = leg['minutes'] ?? minutes(leg, leg);
    final same =
        pts.isNotEmpty &&
        pts.every(
          (p) => p['lat'] == pts.first['lat'] && p['lng'] == pts.first['lng'],
        );
    return [
      Text(title(i), style: Theme.of(context).textTheme.titleLarge),
      Text(
        [
          "${_hm(_time(leg['depart']))} → ${_hm(_time(leg['arrive']))}",
          if (duration != null) '$duration 分鐘',
          if (leg['platform'] != null) leg['platform'],
        ].join(' · '),
      ),
      if (description(i).isNotEmpty) Text(description(i)),
      const Divider(),
      if (walk) ...[
        if (!same || !transfer(i))
          Text('${place(leg, true)} → ${place(leg, false)}'),
        if (transfer(i)) const _InfoStrip('轉乘請依現場標示，地圖不代表站內動線。'),
        if (leg['transferOnly'] != true &&
            !same &&
            pts.length >= 2 &&
            _located(pts.first) &&
            _located(pts.last)) ...[
          for (final step in leg['footPath']?['steps'] ?? []) Text(step),
          OutlinedButton.icon(
            icon: const Icon(Icons.directions_walk),
            label: const Text('查看步行導引'),
            onPressed: () async {
              await _showSegment(context, leg, widget.demo);
              if (mounted) setState(() {});
            },
          ),
        ],
      ] else ...[
        if (pts.length > 2)
          ..._stopList(pts)
        else ...[
          Text('上車 · ${place(leg, true)}'),
          const Text('未提供中途站，僅列起訖。'),
          Text('下車 · ${place(leg, false)}'),
        ],
      ],
      if (next != null) ...[
        const Divider(),
        Text(
          "下一步 · ${_hm(_time(next['depart']))}",
          style: Theme.of(context).textTheme.titleSmall,
        ),
        row(i + 1),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final i = selected;
    final leg = i == null ? null : steps[i];
    final routes = steps.where((l) => _points(l).any(_located)).toList();
    final missing = leg != null && !routes.contains(leg);
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(i == null ? '路線總覽' : '分步導引'),
            Text(
              [
                if (widget.demo) '示範',
                if (i != null)
                  '第 ${i + 1} / ${steps.length} 步'
                else
                  '${place(steps.first, true)} → ${place(steps.last, false)}',
              ].join(' · '),
              style: const TextStyle(fontSize: 13),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) => Column(
                  children: [
                    Expanded(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (missing || routes.isEmpty)
                            const Center(child: Text('此路段缺少座標，請參考下方資訊'))
                          else
                            _RouteMap(
                              routes,
                              key: ValueKey((i, leg?['footPath'])),
                              focus: leg,
                              inline: i != null,
                            ),
                          if (i != null)
                            Positioned(
                              right: 10,
                              top: 8,
                              child: FilledButton.tonalIcon(
                                icon: const Icon(Icons.map_outlined),
                                label: const Text('顯示全程'),
                                onPressed: () => show(null),
                              ),
                            ),
                        ],
                      ),
                    ),
                    SizedBox(
                      height: box.maxHeight * fraction,
                      child: Material(
                        color: colors.surface,
                        elevation: 8,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(22),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onVerticalDragUpdate: (d) => setState(
                                () => fraction =
                                    (fraction - d.delta.dy / box.maxHeight)
                                        .clamp(.30, .80),
                              ),
                              child: Center(
                                child: Container(
                                  margin: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  width: 42,
                                  height: 4,
                                  decoration: BoxDecoration(
                                    color: colors.outlineVariant,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              child: GestureDetector(
                                onHorizontalDragEnd: (d) {
                                  final speed = d.primaryVelocity ?? 0;
                                  if (speed < -150 &&
                                      (i ?? -1) < steps.length - 1) {
                                    show((i ?? -1) + 1);
                                  }
                                  if (speed > 150 && i != null) {
                                    show(i == 0 ? null : i - 1);
                                  }
                                },
                                child: ListView(
                                  key: ValueKey(i),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                  ),
                                  children: [
                                    if (i == null)
                                      ...overview(context)
                                    else
                                      ...detail(context, i),
                                    const _InfoStrip('乘車依站序連線，步行虛線僅供示意。'),
                                    if (routes.any(
                                      (l) => l['footPath'] != null,
                                    ))
                                      const _Attribution(),
                                    TextButton(
                                      onPressed: () => _link(
                                        context,
                                        Uri.parse('https://maps.nlsc.gov.tw/'),
                                      ),
                                      child: const Text('圖資來源 · 內政部國土測繪中心'),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Row(
                children: [
                  if (i != null) ...[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => show(i == 0 ? null : i - 1),
                        child: Text(i == 0 ? '回到總覽' : '上一步'),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: FilledButton(
                      onPressed: () => show(
                        i == null
                            ? 0
                            : i == steps.length - 1
                            ? null
                            : i + 1,
                      ),
                      child: Text(
                        i == null
                            ? '開始分步導引'
                            : i == steps.length - 1
                            ? '回到總覽'
                            : '下一步',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
