part of 'main.dart';

// Build every line from the same ordered edges as the offline planner.
final railLines = <String, List<String>>{
  for (final e in _services.entries)
    e.key: [
      e.value.first[0] as String,
      for (final edge in e.value) edge[1] as String,
    ],
  for (final e in _regional.entries) e.key: e.value.map(_stopName).toList(),
};

class _RailAtlas extends StatefulWidget {
  const _RailAtlas(this.network);
  final NetworkPage network;
  @override
  State<_RailAtlas> createState() => _RailAtlasState();
}

class _RailAtlasState extends State<_RailAtlas> {
  String line = railLines.keys.first;
  String? origin;
  String filter = '';
  final search = TextEditingController();

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Color color(String service) {
    if (service.startsWith('淡海')) return const Color(0xffb42c74);
    if (service.startsWith('機場')) return const Color(0xff8549aa);
    if (service.startsWith('安坑')) return const Color(0xff967533);
    if (service.startsWith('臺鐵')) return const Color(0xff376089);
    final first = service.split('-').first;
    return switch (first) {
      '淡水' || '北投' => const Color(0xffda2146),
      '松山' || '七張' => const Color(0xff008659),
      '動物園' => const Color(0xffad7332),
      '南港展覽館' => const Color(0xff0070bd),
      '南勢角' => const Color(0xffdb8213),
      _ => const Color(0xffc1a200),
    };
  }

  void pick(String station) {
    final start = origin;
    if (start == null || start == station) {
      setState(() {
        origin = start == station ? null : station;
        search.clear();
        filter = '';
      });
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RegionalNetwork(
          initialFrom: start,
          initialTo: station,
          plan: widget.network.plan,
          query: widget.network.directories?.query,
          openOfficial: widget.network.openRegionalOfficial,
        ),
      ),
    );
  }

  void select(String value) {
    setState(() {
      line = value;
      search.clear();
      filter = '';
    });
    FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final searching = filter.isNotEmpty;
    final stops = searching
        ? _codes.keys
              .where(
                (name) => _station(
                  '$name${_codes[name]}',
                ).toUpperCase().contains(filter),
              )
              .toList()
        : railLines[line]!;
    return Scaffold(
      appBar: AppBar(
        title: const Text('各線完整站序'),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.map_outlined),
            label: const Text('全站圖'),
            onPressed: () async {
              final station = await Navigator.push<String>(
                context,
                MaterialPageRoute(builder: (_) => _AllStations(origin, color)),
              );
              if (mounted && station != null) pick(station);
            },
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: TextField(
                controller: search,
                onChanged: (value) => setState(
                  () => filter = _station(value.trim()).toUpperCase(),
                ),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  labelText: '跨線搜尋站名或站碼',
                  suffixIcon: searching
                      ? IconButton(
                          tooltip: '清除站名搜尋',
                          icon: const Icon(Icons.clear),
                          onPressed: () => select(line),
                        )
                      : null,
                ),
              ),
            ),
            if (!searching)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: DropdownButton<String>(
                  value: line,
                  isExpanded: true,
                  itemHeight: null,
                  hint: const Text('選擇路線'),
                  items: [
                    for (final name in railLines.keys)
                      DropdownMenuItem(
                        value: name,
                        child: Row(
                          children: [
                            Icon(Icons.route, color: color(name)),
                            const SizedBox(width: 8),
                            Expanded(child: Text(name)),
                          ],
                        ),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) select(v);
                  },
                ),
              ),
            ListTile(
              title: Text(origin == null ? '選擇起站' : '起站 · $origin'),
              subtitle: Text(
                origin == null
                    ? '共 ${stops.length} 站，可切換路線選擇迄站。'
                    : '選擇迄站，查看轉乘與沿途站序。',
              ),
              trailing: origin == null
                  ? null
                  : IconButton(
                      tooltip: '重選起站',
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() => origin = null),
                    ),
            ),
            Expanded(
              child: stops.isEmpty
                  ? const Center(child: Text('查無符合的車站'))
                  : ListView.builder(
                      key: ValueKey((line, filter)),
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      itemCount: stops.length,
                      itemBuilder: (ctx, i) {
                        final name = stops[i];
                        final other = railLines.entries
                            .where(
                              (e) =>
                                  (searching || e.key != line) &&
                                  e.value.contains(name),
                            )
                            .toList();
                        return IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              SizedBox(
                                width: 52,
                                child: Column(
                                  children: [
                                    Expanded(
                                      child: Container(
                                        width: 5,
                                        color: !searching && i > 0
                                            ? color(line)
                                            : null,
                                      ),
                                    ),
                                    Icon(
                                      origin == name
                                          ? Icons.trip_origin
                                          : other.isEmpty
                                          ? Icons.circle_outlined
                                          : Icons.change_circle_outlined,
                                      color: searching
                                          ? Theme.of(ctx).colorScheme.primary
                                          : color(line),
                                    ),
                                    Expanded(
                                      child: Container(
                                        width: 5,
                                        color:
                                            !searching && i + 1 < stops.length
                                            ? color(line)
                                            : null,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    ListTile(
                                      contentPadding: const EdgeInsets.only(
                                        right: 12,
                                      ),
                                      selected: origin == name,
                                      title: Text(name),
                                      subtitle: Text(_codes[name]!),
                                      trailing: Icon(
                                        origin == name
                                            ? Icons.check
                                            : Icons.chevron_right,
                                      ),
                                      onTap: () => pick(name),
                                    ),
                                    if (other.isNotEmpty)
                                      Wrap(
                                        children: [
                                          for (final route in other)
                                            TextButton.icon(
                                              icon: Icon(
                                                Icons.route,
                                                size: 18,
                                                color: color(route.key),
                                              ),
                                              label: Text(route.key),
                                              onPressed: () =>
                                                  select(route.key),
                                            ),
                                        ],
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AllStations extends StatefulWidget {
  const _AllStations(this.origin, this.color);
  final String? origin;
  final Color Function(String) color;
  @override
  State<_AllStations> createState() => _AllStationsState();
}

double _railScale(Size size) =>
    (size.width / 865).clamp(0.0, size.height / 755);
Offset _railPoint(Size size, String name) =>
    size.center(Offset.zero) +
    (railLayout[name]! - const Offset(432.5, 377.5)) * _railScale(size);

class _AllStationsState extends State<_AllStations> {
  final transform = TransformationController();
  String? selected;
  @override
  void dispose() {
    transform.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('全站路網示意圖'),
      actions: [
        IconButton(
          tooltip: '顯示全圖',
          icon: const Icon(Icons.fit_screen),
          onPressed: () => transform.value = Matrix4.identity(),
        ),
      ],
    ),
    body: SafeArea(
      child: Column(
        children: [
          _InfoStrip(
            widget.origin == null
                ? '雙指放大看站名，點選圓點設定起站。站距為示意。'
                : '起站 · ${widget.origin}，請選擇迄站。',
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                final size = box.biggest;
                return Semantics(
                  label: '可縮放全站路網圖',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (tap) {
                      final target = transform.toScene(tap.localPosition);
                      String? nearest;
                      var best = 24 / transform.value.getMaxScaleOnAxis();
                      for (final name in railLayout.keys) {
                        final distance =
                            (_railPoint(size, name) - target).distance;
                        if (distance < best) {
                          best = distance;
                          nearest = name;
                        }
                      }
                      setState(() => selected = nearest);
                    },
                    child: InteractiveViewer(
                      transformationController: transform,
                      maxScale: 14,
                      child: AnimatedBuilder(
                        animation: transform,
                        builder: (context, _) => CustomPaint(
                          size: size,
                          painter: _RailPainter(
                            widget.color,
                            Theme.of(context).colorScheme,
                            widget.origin,
                            selected,
                            transform.value.getMaxScaleOnAxis(),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          SizedBox(
            height: 86,
            child: selected == null
                ? Center(
                    child: Text('TDX 站點資料 · ${railLayout.length} 站 · 放大可查看各站'),
                  )
                : ListTile(
                    title: Text(selected!),
                    subtitle: Text(_codes[selected!]!),
                    trailing: FilledButton(
                      onPressed: selected == widget.origin
                          ? null
                          : () => Navigator.pop(context, selected),
                      child: Text(widget.origin == null ? '設為起站' : '設為迄站'),
                    ),
                  ),
          ),
        ],
      ),
    ),
  );
}

class _RailPainter extends CustomPainter {
  _RailPainter(this.color, this.scheme, this.origin, this.selected, this.zoom);
  final Color Function(String) color;
  final ColorScheme scheme;
  final String? origin, selected;
  final double zoom;

  @override
  void paint(Canvas canvas, Size size) {
    final points = {for (final n in railLayout.keys) n: _railPoint(size, n)};
    final pen = Paint()..strokeCap = StrokeCap.round;
    final labels = <String>{
      ?selected,
      ?origin,
      '台北車站',
      '板橋',
      '淡水',
      '南港展覽館',
      '老街溪',
      '新店',
      '雙城',
      '蘆洲',
      '樹林',
    };
    final width = 2.6 / zoom.clamp(1, 3);
    for (final line in railLines.entries) {
      pen.color = color(line.key);
      pen.strokeWidth = width;
      for (var i = 1; i < line.value.length; i++) {
        canvas.drawLine(
          points[line.value[i - 1]]!,
          points[line.value[i]]!,
          pen,
        );
      }
      labels.addAll([line.value.first, line.value.last]);
    }
    final occupied = <Rect>[];
    for (final e in points.entries) {
      final active = e.key == origin || e.key == selected;
      final interchange = _codes[e.key]!.contains('/');
      final radius =
          (active
              ? 7.0
              : interchange
              ? 4.0
              : 3.0) /
          zoom.clamp(1, 3);
      canvas.drawCircle(
        e.value,
        radius,
        pen..color = active ? scheme.primary : scheme.onSurface,
      );
      canvas.drawCircle(
        e.value,
        radius * .62,
        pen..color = active ? scheme.tertiaryContainer : scheme.surface,
      );
      occupied.add(Rect.fromCircle(center: e.value, radius: radius));
      if (interchange) labels.add(e.key);
    }
    if (zoom >= 1.5) labels.addAll(points.keys);
    for (final name in labels) {
      final point = points[name]!;
      final label = TextPainter(
        textDirection: TextDirection.ltr,
        text: TextSpan(
          text: name,
          style: TextStyle(
            color: scheme.onSurface,
            fontSize: 12 / zoom,
            fontWeight: FontWeight.w600,
          ),
        ),
      )..layout();
      final gap = 5 / zoom.clamp(1, 3);
      for (final delta in [
        Offset(gap, -label.height / 2),
        Offset(-label.width - gap, -label.height / 2),
        Offset(-label.width / 2, gap),
        Offset(-label.width / 2, -label.height - gap),
      ]) {
        final rect = (point + delta & label.size).inflate(1 / zoom);
        if (!(Offset.zero & size).contains(rect.topLeft) ||
            !(Offset.zero & size).contains(rect.bottomRight) ||
            occupied.any(rect.overlaps)) {
          continue;
        }
        occupied.add(rect);
        canvas.drawRect(
          rect,
          pen..color = scheme.surface.withValues(alpha: .92),
        );
        label.paint(canvas, point + delta);
        break;
      }
      label.dispose();
    }
  }

  @override
  bool shouldRepaint(_RailPainter old) =>
      old.zoom != zoom ||
      old.selected != selected ||
      old.scheme != scheme ||
      old.origin != origin;
}
