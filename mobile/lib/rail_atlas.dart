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

  Color color(String service) => _lines[_lineId(service)]!.$2;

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
                    ? '${searching || stops.isEmpty ? '符合搜尋' : '$line · ${stops.first} → ${stops.last}'} · 共 ${stops.length} 站'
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
                                      dense: true,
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

// V11 uses a 390 × 412 viewBox. railLayout stores each unit as 1.75.
double _railScale(Size size) =>
    (size.width / 390).clamp(0.0, size.height / 412) * .944 / 1.75;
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
