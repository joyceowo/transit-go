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
  double? fraction;
  bool liftRoute = false;

  void show(int? index) => setState(() {
    selected = index;
    fraction = null;
  });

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

  bool get example => steps.first['example'] == true;
  bool diagram(int i) =>
      transfer(i) &&
      steps[i - 1]['mode'] != 'WALK' &&
      steps[i + 1]['mode'] != 'WALK' &&
      (steps[i]['name'] == '站內轉乘' ||
          place(steps[i], true) == place(steps[i], false));
  String time(Json leg, [bool arrival = false]) =>
      _hm(_time(leg[arrival ? 'arrive' : 'depart']));
  int? wait(int i) => i + 1 < steps.length && steps[i + 1]['mode'] != 'WALK'
      ? minutes(steps[i], steps[i + 1], gap: true)
      : null;
  String changeName(int i) {
    final name = place(steps[i], true);
    return steps[i]['name'] == '站內轉乘' &&
            steps[i - 1]['mode'] == 'METRO' &&
            steps[i + 1]['mode'] == 'METRO'
        ? '${name.endsWith("站") ? name : "$name站"}內轉乘'
        : '$name轉乘';
  }

  Widget heading(String label, [String? badge, Color? tone]) {
    final c = Theme.of(context).colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          flex: 2,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 21,
              height: 1.3,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        if (badge != null && badge.isNotEmpty)
          Flexible(
            flex: 1,
            fit: FlexFit.loose,
            child: Container(
              decoration: BoxDecoration(
                color: (tone ?? c.primary).withAlpha(26),
                borderRadius: BorderRadius.circular(16),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (tone != null) ...[
                    Icon(
                      Icons.train_outlined,
                      size: 14,
                      color: c.brightness == Brightness.dark
                          ? c.onSurface
                          : tone,
                    ),
                    const SizedBox(width: 4),
                  ],
                  Flexible(
                    child: Text(
                      badge,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: c.brightness == Brightness.dark
                            ? c.onSurface
                            : tone ?? c.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget minor(String s) => Text(
    s,
    style: TextStyle(
      fontSize: 13,
      height: 1.4,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
  );
  Widget item(
    IconData icon,
    Color color,
    String name,
    String sub,
    int? duration, {
    VoidCallback? tap,
    bool last = false,
  }) {
    return InkWell(
      onTap: tap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 55),
        child: Row(
          children: [
            SizedBox(
              width: 36,
              height: 55,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  if (!last)
                    for (int k = 0; k < 4; k++)
                      Positioned(
                        top: 47.0 + k * 5,
                        child: const CircleAvatar(
                          radius: 1.5,
                          backgroundColor: Color(0xffacc1c2),
                        ),
                      ),
                  CircleAvatar(
                    radius: 17.5,
                    backgroundColor: color,
                    child: Icon(icon, color: Colors.white, size: 19),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    name,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      height: 1.35,
                    ),
                  ),
                  if (sub.isNotEmpty) minor(sub),
                ],
              ),
            ),
            if (duration != null)
              Padding(
                padding: const EdgeInsets.only(left: 5),
                child: Text(
                  '$duration 分',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget row(int i) {
    final leg = steps[i], walk = leg['mode'] == 'WALK', change = transfer(i);
    final duration = leg['minutes'] ?? minutes(leg, leg);
    final gap = wait(i) ?? 0;
    final meters = leg['meters'] ?? 0;
    final sub = change && gap > 0 && meters > 0
        ? '步行 $meters m · 含候車'
        : example && walk
        ? '${i == 0 ? "沿途步行" : "最後"} $meters m'
        : description(i).replaceAll('站 · 至', '站至');
    return item(
      walk
          ? Icons.directions_walk
          : leg['mode'] == 'BUS'
          ? Icons.directions_bus
          : Icons.train_outlined,
      walk ? _GuideDiagram.foot : _lineInk(leg),
      change ? changeName(i) : title(i),
      sub,
      change && duration != null ? duration + gap : duration,
      tap: () => show(i),
      last: i == steps.length - 1,
    );
  }

  List<Widget> overview() {
    final duration = minutes(steps.first, steps.last);
    final rides = steps.where((l) => l['mode'] != 'WALK').length;
    final walks = steps.where((l) => l['mode'] == 'WALK');
    final meters = walks.fold<num>(0, (sum, l) => sum + (l['meters'] ?? 0));
    return [
      if (!example &&
          duration != null &&
          rides > 0 &&
          (fraction ?? 1) <= .35) ...[
        Row(
          children: [
            Expanded(
              child: Text(
                '${time(steps.first)} → ${time(steps.last, true)}',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
            Text('$duration 分', style: Theme.of(context).textTheme.titleMedium),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final step in steps)
              if (step['mode'] == 'WALK')
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.directions_walk, size: 16),
                    Text('${minutes(step, step) ?? "—"}'),
                  ],
                )
              else
                Container(
                  decoration: BoxDecoration(
                    color: _lineInk(step),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                  child: Text(
                    _service(step),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
          ],
        ),
        const SizedBox(height: 10),
        minor(
          '${rides == 1 ? "直達" : "轉乘 ${rides - 1} 次"}${meters > 0 ? " · 步行 $meters m" : ""}',
        ),
      ] else ...[
        heading(
          duration == null ? '行程步驟' : '$duration 分鐘',
          rides > 1 ? '轉乘 ${rides - 1} 次' : null,
        ),
        minor(
          [
            '${time(steps.first)} 出發 → ${time(steps.last, true)} 抵達',
            if (meters > 0 && walks.every((l) => (l['meters'] ?? 0) > 0))
              '步行共 $meters m',
          ].join(' · '),
        ),
      ],
      if (example || (fraction ?? 1) > .35) ...[
        const Divider(height: 19),
        for (int i = 0; i < steps.length; i++) row(i),
      ],
    ];
  }

  List<Widget> ride(int i) {
    final leg = steps[i], pts = _points(leg), color = _lineInk(leg);
    final head = leg['headsign'] ?? '';
    final duration = minutes(leg, leg);
    final names = pts.length < 2
        ? [place(leg, true), place(leg, false)]
        : [for (final p in pts) _name(p, '未提供站名')];
    final next = steps
        .skip(i + 1)
        .where((l) => l['mode'] != 'WALK')
        .firstOrNull;
    return [
      heading(title(i), head == '' ? null : '往$head', color),
      minor(
        [
          '${time(leg)} 上車',
          if ((leg['stops'] ?? 0) > 0) "搭乘 ${leg['stops']} 站",
          if (duration != null) '約 $duration 分鐘',
          if (leg['platform'] != null) leg['platform'],
        ].join(' · '),
      ),
      const SizedBox(height: 10),
      for (final (j, s) in names.indexed)
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 36),
          child: IntrinsicHeight(
            child: Row(
              children: [
                SizedBox(
                  width: 17,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Positioned.fill(
                        child: Column(
                          children: [
                            Expanded(
                              child: Container(
                                width: 4,
                                color: j == 0 ? null : color,
                              ),
                            ),
                            Expanded(
                              child: Container(
                                width: 4,
                                color: j == names.length - 1 ? null : color,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Center(
                        child: Container(
                          width: 16,
                          height: 16,
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surface,
                            shape: BoxShape.circle,
                            border: Border.all(color: color, width: 3),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    s,
                    style: j == 0 || j == names.length - 1
                        ? const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          )
                        : const TextStyle(fontSize: 15),
                  ),
                ),
                if (j == 0) minor('${time(leg)} 上車'),
                if (j == names.length - 1) minor('${time(leg, true)} 下車'),
              ],
            ),
          ),
        ),
      if (pts.length <= 2 && leg['stops'] != 1) minor('未提供中途站，僅列起訖。'),
      if (i + 1 < steps.length)
        _InfoStrip(
          next != null && transfer(i + 1)
              ? '下一步在${place(leg, false)}${place(leg, false).endsWith("站") ? "" : "站"}轉乘${_service(next)}。'
              : '下一步 · ${title(i + 1)}',
          icon: Icons.notifications_none,
        ),
    ];
  }

  List<Widget> interchange(int i) {
    final leg = steps[i], next = steps[i + 1], gap = wait(i) ?? 0;
    final duration = minutes(leg, leg);
    final headingText = next['headsign'] ?? '';
    final service = _service(next);
    final total = duration == null ? null : duration + gap;
    final rideTime = minutes(next, next);
    return [
      heading(changeName(i), total == null ? null : '約 $total 分鐘'),
      minor('${time(leg)} 下車 · 預計 ${time(next)} 再上車'),
      const Divider(height: 24),
      if (leg['transferOnly'] == true)
        item(
          Icons.compare_arrows,
          _GuideDiagram.foot,
          '轉乘至${place(leg, false)}',
          '轉乘時間含候車',
          duration,
        )
      else
        item(
          Icons.directions_walk,
          _GuideDiagram.foot,
          example ? '跟著橘線指標走' : '依現場指標轉乘',
          example ? '站內步行 90 m' : description(i),
          duration,
        ),
      item(
        Icons.schedule,
        _lineInk(next),
        example ? '等候$service' : service,
        headingText == ''
            ? '請確認班次與月台'
            : '往$headingText${example ? "皆可搭乘" : ""}',
        gap > 0 ? gap : null,
        last: true,
      ),
      const Divider(height: 22),
      InkWell(
        onTap: () => show(i + 1),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '下一段至${place(next, false)}',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Text(
              [
                if ((next['stops'] ?? 0) > 0) "${next['stops']} 站",
                if (rideTime != null) '$rideTime 分鐘',
              ].join(' · '),
              style: TextStyle(
                color: Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 9),
      const _InfoStrip('轉乘動線為示意，請以現場標示為準。'),
    ];
  }

  List<Widget> detail(int i) {
    final leg = steps[i], pts = _points(leg);
    if (leg['mode'] != 'WALK') return ride(i);
    if (diagram(i)) return interchange(i);
    final duration = minutes(leg, leg);
    final instructions = leg['footPath']?['steps'] as List? ?? const [];
    final guided = instructions.isNotEmpty && !transfer(i);
    final station = metroName(place(leg, true));
    final exits = _exits[station] ?? [];
    return [
      if (guided) ...[
        Row(
          children: [
            const Icon(Icons.directions_walk, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                [
                  '步行',
                  if (duration != null) '$duration 分',
                  if (leg['meters'] != null) "· ${leg['meters']} m",
                ].join(' '),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            TextButton(
              onPressed: () => setState(() => fraction = .80),
              child: const Text('詳細步驟'),
            ),
          ],
        ),
        if (i + 1 < steps.length &&
            _rideLeg(steps[i + 1]) &&
            place(steps[i + 1], true) == place(leg, false))
          ListTile(
            tileColor: Theme.of(context).colorScheme.surfaceContainerLow,
            leading: const Icon(Icons.directions_transit),
            title: Text(_service(steps[i + 1])),
            subtitle: Text(description(i + 1)),
          )
        else if (i > 0 &&
            _rideLeg(steps[i - 1]) &&
            place(steps[i - 1], false) == place(leg, true))
          ListTile(
            tileColor: Theme.of(context).colorScheme.surfaceContainerLow,
            leading: const Icon(Icons.directions_transit),
            title: Text('${_service(steps[i - 1])} · ${place(leg, true)}'),
            subtitle: Text(liftRoute ? '無障礙動線' : '一般動線'),
          ),
      ] else ...[
        heading(
          transfer(i) ? changeName(i) : title(i),
          duration == null ? null : '約 $duration 分鐘',
        ),
        minor('${time(leg)} → ${time(leg, true)} · ${description(i)}'),
      ],
      if (exits.isNotEmpty) ...[
        SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: false, label: Text('一般動線')),
            ButtonSegment(value: true, label: Text('無障礙動線')),
          ],
          selected: {liftRoute},
          onSelectionChanged: (v) => setState(() => liftRoute = v.first),
        ),
        if (liftRoute)
          _InfoStrip(
            '$station · 電梯或坡道出口 ${exits.join("、")}。運轉狀態請依現場標示確認。',
            icon: Icons.accessible,
          ),
      ],
      const Divider(),
      Text('${place(leg, true)} → ${place(leg, false)}'),
      if (leg['transferOnly'] != true &&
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
      if (i + 1 < steps.length) ...[
        const Divider(),
        minor('下一步 · ${time(steps[i + 1])}'),
        row(i + 1),
      ],
    ];
  }

  Widget atlas(int? i) {
    final leg = i == null ? null : steps[i];
    final routes = steps.where((l) => _points(l).any(_located)).toList();
    final change = i != null && diagram(i);
    return Stack(
      fit: StackFit.expand,
      children: [
        if (example || change)
          CustomPaint(
            key: ValueKey(change ? 'transferDiagram' : 'exampleMap'),
            painter: _GuideDiagram(steps, i, change),
          )
        else if (routes.isEmpty || leg != null && !routes.contains(leg))
          const Center(child: Text('此路段缺少座標，請參考下方資訊'))
        else
          _RouteMap(
            routes,
            key: ValueKey((i, leg?['footPath'])),
            focus: leg,
            inline: i != null,
          ),
        if (leg?['footPath']?['steps'] case final List hints
            when hints.isNotEmpty)
          Positioned(
            top: 14,
            left: 14,
            right: 14,
            child: _WalkPrompt(
              hints,
              liftRoute: liftRoute,
              onTap: () => setState(() => fraction = .8),
            ),
          ),
        if (i != null)
          Positioned(
            right: 12,
            top: leg?['footPath'] == null ? 6 : null,
            bottom: leg?['footPath'] == null ? null : 30,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.surface,
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                elevation: 3,
              ),
              icon: const Icon(Icons.map_outlined, size: 16),
              label: const Text(
                '顯示全程',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
              ),
              onPressed: () => show(null),
            ),
          ),
      ],
    );
  }

  Widget panel(int? i, double height, double available) {
    final c = Theme.of(context).colorScheme;
    return Material(
      color: c.surface,
      elevation: 8,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() {
              final ratio = height / available;
              fraction = ratio < .42
                  ? 0.55
                  : ratio < .7
                  ? 0.80
                  : .30;
            }),
            onVerticalDragEnd: (_) => setState(() {
              final ratio = fraction ?? height / available;
              fraction = ratio < .425
                  ? 0.30
                  : ratio < .675
                  ? 0.55
                  : .80;
            }),
            onVerticalDragUpdate: (d) => setState(
              () => fraction = ((height - d.delta.dy) / available).clamp(
                .30,
                .80,
              ),
            ),
            child: Center(
              child: Container(
                margin: const EdgeInsets.symmetric(vertical: 12),
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: c.outlineVariant,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onHorizontalDragEnd: (d) {
                final speed = d.primaryVelocity ?? 0;
                if (speed < -150 && (i ?? -1) < steps.length - 1) {
                  show((i ?? -1) + 1);
                }
                if (speed > 150 && i != null) show(i == 0 ? null : i - 1);
              },
              child: ListView(
                key: ValueKey(i),
                padding: const EdgeInsets.symmetric(horizontal: 18),
                children: [
                  if (i == null) ...overview() else ...detail(i),
                  if (!example && !(i != null && diagram(i))) ...[
                    const _InfoStrip('乘車依站序連線，步行虛線僅供示意。'),
                    if (steps.any((l) => l['footPath'] != null))
                      const _Attribution(),
                    TextButton(
                      onPressed: () => _link(
                        context,
                        Uri.parse('https://maps.nlsc.gov.tw/'),
                      ),
                      child: const Text('圖資來源 · 內政部國土測繪中心'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final i = selected;
    final c = Theme.of(context).colorScheme;
    final target = i == null
        ? (example ? 380.0 : 250.0)
        : diagram(i)
        ? 336.0
        : steps[i]['mode'] == 'WALK'
        ? 200.0
        : 410.0;
    return Scaffold(
      backgroundColor: c.surface,
      appBar: AppBar(
        toolbarHeight: _v11ToolbarHeight(context),
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              i == null
                  ? example
                        ? '路線總覽'
                        : '${place(steps.first, true)} → ${place(steps.last, false)}'
                  : steps[i]['mode'] == 'WALK' && !diagram(i)
                  ? '步行至 ${place(steps[i], false)}'
                  : '分步導引',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            Text(
              [
                if (widget.demo) '示範',
                if (i != null)
                  '第 ${i + 1} / ${steps.length} 步'
                else if (example)
                  '${place(steps.first, true)} → ${place(steps.last, false)}'
                else
                  steps.where(_rideLeg).map(_service).join(' → '),
              ].join(' · '),
              style: const TextStyle(fontSize: 12),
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
                builder: (context, box) {
                  final height = fraction == null
                      ? target.clamp(0.0, box.maxHeight * .66)
                      : box.maxHeight * fraction!;
                  return Stack(
                    children: [
                      Positioned.fill(bottom: height - 16, child: atlas(i)),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        height: height,
                        child: panel(i, height, box.maxHeight),
                      ),
                    ],
                  );
                },
              ),
            ),
            Container(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: c.outlineVariant)),
              ),
              padding: EdgeInsets.fromLTRB(
                16,
                10,
                16,
                example
                    ? 10
                    : i == null
                    ? 16
                    : 24,
              ),
              child: SizedBox(
                height: 50,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (i != null) ...[
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.chevron_left),
                          onPressed: () => show(i == 0 ? null : i - 1),
                          label: Text(i == 0 ? '回到總覽' : '上一步'),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: FilledButton.icon(
                        icon: const Icon(Icons.arrow_forward),
                        onPressed: () => show(
                          i == null
                              ? 0
                              : i == steps.length - 1
                              ? null
                              : i + 1,
                        ),
                        label: Text(
                          i == null
                              ? '開始分步導引'
                              : i == steps.length - 1
                              ? '回到總覽'
                              : '下一步',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    if (i == null && !example) ...[
                      const SizedBox(width: 10),
                      FilledButton.tonalIcon(
                        icon: const Icon(Icons.list),
                        label: const Text('明細'),
                        onPressed: () => setState(() => fraction = .80),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WalkPrompt extends StatelessWidget {
  const _WalkPrompt(this.hints, {this.liftRoute = false, this.onTap});
  final List hints;
  final bool liftRoute;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Material(
    elevation: 4,
    color: Theme.of(context).colorScheme.primary,
    borderRadius: BorderRadius.circular(20),
    child: ListTile(
      minTileHeight: 82,
      leading: Icon(
        liftRoute ? Icons.elevator_outlined : Icons.navigation_outlined,
        color: Theme.of(context).colorScheme.onPrimary,
      ),
      title: Text(
        hints.first.toString(),
        style: TextStyle(
          color: Theme.of(context).colorScheme.onPrimary,
          fontSize: 18,
          fontWeight: FontWeight.bold,
        ),
      ),
      subtitle: hints.length > 1
          ? Text(
              hints[1].toString(),
              style: TextStyle(color: Theme.of(context).colorScheme.onPrimary),
            )
          : null,
      onTap: onTap,
    ),
  );
}
