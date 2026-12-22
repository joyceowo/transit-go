part of 'main.dart';

Future<String?> _findRail(BuildContext context) {
  // Keep the filter when the keyboard changes the sheet's MediaQuery.
  String query = '';
  return showModalBottomSheet<String>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, update) {
          final hits = _codes.keys
              .where(
                (n) => _station('$n${_codes[n]}').toUpperCase().contains(query),
              )
              .toList();
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(ctx).bottom,
            ),
            child: FractionallySizedBox(
              heightFactor: .84,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: TextField(
                      autofocus: true,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        hintText: '搜尋站名或站號',
                      ),
                      onChanged: (s) => update(
                        () => query = _station(s.trim()).toUpperCase(),
                      ),
                    ),
                  ),
                  Expanded(
                    child: hits.isEmpty
                        ? const Center(child: Text('查無車站，請更換關鍵字'))
                        : ListView.builder(
                            itemCount: hits.length,
                            itemBuilder: (ctx, i) => ListTile(
                              title: Text(hits[i]),
                              subtitle: Text(_codes[hits[i]]!),
                              onTap: () => Navigator.pop(ctx, hits[i]),
                            ),
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

class _NetworkMap extends StatefulWidget {
  const _NetworkMap(this.network, this.fareMode, {super.key});
  final NetworkPage network;
  final bool fareMode;
  @override
  State<_NetworkMap> createState() => _NetworkMapState();
}

class _NetworkMapState extends State<_NetworkMap> {
  final controller = TransformationController();
  final hits = <String, Rect>{};
  String? filter, selected, from, to;
  Size bounds = Size.zero;
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void focus(Offset target, double z) {
    final mid = bounds.center(Offset.zero);
    controller.value = Matrix4.identity()
      ..translateByDouble(mid.dx - z * target.dx, mid.dy - z * target.dy, 0, 1)
      ..scaleByDouble(z, z, 1, 1);
  }

  void zoom(bool plus) {
    final mid = bounds.center(Offset.zero),
        z = controller.value.getMaxScaleOnAxis();
    if (!plus && z <= 1.61) {
      controller.value = Matrix4.identity();
      return;
    }
    focus(
      plus && z == 1 && filter == null
          ? _railPoint(bounds, '台北車站')
          : controller.toScene(mid),
      (z * (plus ? 1.6 : 1 / 1.6)).clamp(1.0, 12.0),
    );
  }

  void line(String k) {
    setState(() {
      selected = null;
      filter = filter == k ? null : k;
    });
    if (filter == null) {
      controller.value = Matrix4.identity();
      return;
    }
    final stops = _lineStops[k]!.map((s) => _railPoint(bounds, s));
    final box = stops.fold(
      Rect.fromPoints(stops.first, stops.first),
      (r, p) => r.expandToInclude(Rect.fromPoints(p, p)),
    );
    focus(
      box.center,
      ((bounds.width - 56) / box.width).clamp(
        1.0,
        ((bounds.height - 50) / box.height).clamp(1.0, 8.0),
      ),
    );
  }

  void select(String s) {
    setState(() {
      selected = s;
      if (_lineStops[filter]?.contains(s) != true) filter = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && selected == s) focus(_railPoint(bounds, s), 6);
    });
  }

  void assign(String s, bool start) {
    setState(() {
      if (start) {
        if (to == s) to = null;
        from = s;
      } else {
        if (from == s) from = null;
        to = s;
      }
      selected = null;
      filter = null;
    });
    controller.value = Matrix4.identity();
  }

  Future<void> search([bool? start]) async {
    final s = await _findRail(context);
    if (s == null || !mounted) return;
    if (start == null) {
      select(s);
    } else {
      assign(s, start);
    }
  }

  void details() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RegionalNetwork(
          plan: widget.network.plan,
          initialFrom: from!,
          initialTo: to!,
          query: widget.network.directories?.query,
          openOfficial: widget.network.openRegionalOfficial,
        ),
      ),
    );
  }

  Widget endpoints() {
    final a = from, b = to;
    final both = a != null && b != null;
    final legs = both ? regionalRoute(a, b) : <MetroLeg>[];
    final fare =
        both && metroStations.containsKey(a) && metroStations.containsKey(b)
        ? metroFare(a, b)
        : null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            for (final start in [true, false]) ...[
              if (!start)
                IconButton(
                  tooltip: '交換起迄站',
                  onPressed: () => setState(() {
                    from = b;
                    to = a;
                  }),
                  icon: const Icon(Icons.swap_horiz),
                ),
              Expanded(
                child: FilledButton.tonal(
                  style: FilledButton.styleFrom(
                    backgroundColor: !start && both
                        ? Theme.of(context).colorScheme.primary
                        : null,
                    foregroundColor: !start && both
                        ? Theme.of(context).colorScheme.onPrimary
                        : null,
                  ),
                  onPressed: () => search(start),
                  child: Text(
                    (start ? a : b) ?? (start ? '選擇起點' : '選擇終點'),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ],
        ),
        if (both)
          ListTile(
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
            tileColor: Theme.of(context).colorScheme.surface,
            title: Text(
              legs.isEmpty
                  ? '查無站序'
                  : '${legs.fold<int>(0, (sum, l) => sum + l.stops.length - 1)} 站 · ${legs.length - 1} 次轉乘 · ${fare == null ? '票價待查' : '全票 \$$fare'}',
            ),
            subtitle: const Text('查看沿途站點、班次與轉乘'),
            trailing: TextButton(
              onPressed: () => setState(() {
                from = null;
                to = null;
              }),
              child: const Text('清除起訖'),
            ),

            onTap: details,
          )
        else if (a != null || b != null)
          TextButton(
            onPressed: () => setState(() {
              from = null;
              to = null;
            }),
            child: const Text('清除起訖'),
          ),
      ],
    );
  }

  Widget _facilityCard(String title, List entries) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _SectionBand(title),
      Card(
        margin: const EdgeInsets.symmetric(horizontal: 14),
        child: Column(
          children: [
            for (final (i, item) in entries.indexed) ...[
              if (i > 0) const Divider(height: 1, indent: 64),
              ListTile(
                leading: _ModeIcon(
                  i == 0
                      ? Icons.confirmation_number_outlined
                      : Icons.directions_walk,
                ),
                title: Text(item[0]),
                subtitle: Text(item[1]),
              ),
            ],
          ],
        ),
      ),
    ],
  );
  Future<void> previewRail(
    Query query,
    int mode,
    String code,
    String name,
  ) async {
    late final data = query('rail/${_officialSystems[mode]}/$code', null);
    final lines = _regional.entries.where(
      (e) => e.value.any((stop) => stop.startsWith('$code ')),
    );
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (ctx) => Scaffold(
          appBar: AppBar(
            toolbarHeight: _v11ToolbarHeight(ctx),
            titleSpacing: 0,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$name　$code',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
                Text(
                  '${_lines[code[0]]?.$1} · 示範班次',
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
          body: SafeArea(
            child: FutureBuilder<Json>(
              future: data,
              builder: (ctx, snap) {
                final rows = (snap.data?['stops'] as List? ?? const [])
                    .whereType<Json>()
                    .where((r) => r['stationId'] == code);
                final info = snap.data;
                final airport = info?['arrivalOptions'] as List?;
                final offsets = info?['offsets'] as Map?;
                final facilities = info?['facilities'] as List?;
                final alternate = (_codes[name] ?? '')
                    .split('/')
                    .map((part) => part.replaceAll(RegExp('[0-9]'), '').trim())
                    .where((key) => key != code[0] && _lines.containsKey(key))
                    .toSet();

                return ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(bottom: 20),
                  children: [
                    Container(
                      color: Theme.of(ctx).colorScheme.surface,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 4,
                      ),
                      child: Wrap(
                        spacing: 8,
                        children: [
                          for (final key in [code[0], ...alternate])
                            Chip(
                              shape: const StadiumBorder(),
                              backgroundColor: key == code[0]
                                  ? Theme.of(ctx).colorScheme.primary
                                  : null,
                              avatar: CircleAvatar(
                                backgroundColor: _lines[key]!.$2,
                                child: FittedBox(
                                  child: Text(
                                    key,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ),
                              label: Text(
                                _lines[key]!.$1,
                                style: TextStyle(
                                  color: key == code[0]
                                      ? Theme.of(ctx).colorScheme.onPrimary
                                      : null,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (snap.hasError)
                      _InfoStrip('無法讀取班次 · ${snap.error}')
                    else if (!snap.hasData)
                      const LinearProgressIndicator()
                    else if (rows.isEmpty)
                      const _InfoStrip('離線資料沒有此站班次')
                    else ...[
                      LayoutBuilder(
                        builder: (context, box) {
                          final count =
                              MediaQuery.textScalerOf(context).scale(144) * 2 <
                                      box.maxWidth &&
                                  rows.length > 1
                              ? 2
                              : 1;
                          return Wrap(
                            children: [
                              for (final row in rows)
                                SizedBox(
                                  width: box.maxWidth / count,
                                  child: Card(
                                    margin: EdgeInsets.zero,
                                    shape: RoundedRectangleBorder(
                                      side: BorderSide(
                                        color: Theme.of(
                                          ctx,
                                        ).colorScheme.outlineVariant,
                                      ),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        16,
                                        14,
                                        10,
                                        15,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          if (row['platformLabel'] != null)
                                            Text(
                                              row['platformLabel'],
                                              style: Theme.of(
                                                ctx,
                                              ).textTheme.bodySmall,
                                            ),
                                          Text(
                                            "往 ${row['destination']}",
                                            style: Theme.of(ctx)
                                                .textTheme
                                                .titleMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w800,
                                                ),
                                          ),
                                          Text(
                                            row['etaSeconds'] is! num
                                                ? '未提供'
                                                : row['etaSeconds'] < 60
                                                ? '將進站'
                                                : "${(row['etaSeconds'] / 60).ceil()} 分",
                                            style: Theme.of(ctx)
                                                .textTheme
                                                .headlineMedium
                                                ?.copyWith(
                                                  color: Theme.of(
                                                    ctx,
                                                  ).colorScheme.primary,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                          ),
                                          if (row['note'] != null)
                                            Text(
                                              row['note'],
                                              style: Theme.of(
                                                ctx,
                                              ).textTheme.bodySmall,
                                            ),
                                          if (row['platform'] != null)
                                            Text("${row['platform']} 月臺"),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    ],
                    if (airport != null) ...[
                      const _SectionBand('到機場'),
                      Card(
                        margin: const EdgeInsets.symmetric(horizontal: 14),
                        child: Column(
                          children: [
                            for (final (i, service) in airport.indexed) ...[
                              if (i > 0) const Divider(indent: 64, height: 1),
                              ListTile(
                                minTileHeight: 68,
                                leading: _ModeIcon(
                                  i == 0 ? Icons.bolt : Icons.train_outlined,
                                  rail: i != 0,
                                ),
                                title: Text("${service[0]}　${service[1]} 開"),
                                subtitle: Text(service[2]),
                                trailing: Text(
                                  "\$${service[3]}",
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                    if (airport != null && facilities != null)
                      _facilityCard('車站服務', facilities),
                    for (final line in lines) ...[
                      _SectionBand(offsets == null ? line.key : '路線'),
                      Card(
                        margin: const EdgeInsets.symmetric(horizontal: 14),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            for (final stop
                                in (line.value.last.startsWith('$code ')
                                    ? line.value.reversed
                                    : line.value))
                              ListTile(
                                dense: true,
                                minTileHeight: 44,
                                horizontalTitleGap: 8,
                                visualDensity: VisualDensity.compact,
                                leading: SizedBox(
                                  width: 68,
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          offsets?[stop.split(' ').first] ==
                                                  null
                                              ? ''
                                              : "${offsets![stop.split(' ').first]} 分",
                                          style: Theme.of(
                                            ctx,
                                          ).textTheme.bodySmall,
                                        ),
                                      ),
                                      SizedBox(
                                        width: 22,
                                        height: 48,
                                        child: Stack(
                                          alignment: Alignment.center,
                                          children: [
                                            Positioned(
                                              top:
                                                  (line.value.last.startsWith(
                                                            '$code ',
                                                          )
                                                          ? line.value.last
                                                          : line.value.first) ==
                                                      stop
                                                  ? 24
                                                  : 0,
                                              bottom:
                                                  (line.value.last.startsWith(
                                                            '$code ',
                                                          )
                                                          ? line.value.first
                                                          : line.value.last) ==
                                                      stop
                                                  ? 24
                                                  : 0,
                                              width: 3,
                                              child: ColoredBox(
                                                color: _lines[code[0]]!.$2,
                                              ),
                                            ),
                                            Container(
                                              width: 15,
                                              height: 15,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                border: Border.all(
                                                  width: 3,
                                                  color: _lines[code[0]]!.$2,
                                                ),
                                                color: _stopName(stop) == name
                                                    ? _lines[code[0]]!.$2
                                                    : Theme.of(
                                                        ctx,
                                                      ).colorScheme.surface,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                title: Text(_stopName(stop)),
                                trailing: offsets == null
                                    ? Text(stop.split(' ').first)
                                    : null,
                                onTap: () {
                                  Navigator.pop(ctx);
                                  select(_stopName(stop));
                                },
                              ),
                          ],
                        ),
                      ),
                    ],
                    if (airport == null && facilities != null)
                      _facilityCard('首末班車', facilities),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget stationCard(String s) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                s,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            IconButton(
              tooltip: '關閉車站',
              onPressed: () => setState(() => selected = null),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
        Wrap(
          spacing: 6,
          children: [
            for (final code in _codes[s]!.split(RegExp(r'\s*/\s*')))
              ActionChip(
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.schedule, size: 16),
                label: Text('$code 班次'),
                onPressed: () {
                  final mode = switch (code[0]) {
                    '0' || '1' => 2,
                    'K' => 4,
                    'A' => 5,
                    'V' => 3,
                    _ => 1,
                  };
                  if (mode >= 3 && widget.network.railPreview != null) {
                    previewRail(widget.network.railPreview!, mode, code, s);
                  } else if (mode >= 3 &&
                      widget.network.openRegionalOfficial != null) {
                    final line = _regional.values.firstWhere(
                      (l) => l.any((e) => e.startsWith('$code ')),
                    );
                    final other =
                        (line.first.startsWith('$code ')
                                ? line.last
                                : line.first)
                            .split(' ')
                            .first;
                    widget.network.openRegionalOfficial!(
                      context,
                      mode,
                      code,
                      other,
                    );
                  } else if (mode <= 2 && widget.network.openRail != null) {
                    widget.network.openRail!(mode, code, s);
                  } else {
                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(const SnackBar(content: Text('目前沒有可用班次資料')));
                  }
                },
              ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: FilledButton.tonal(
                onPressed: () => assign(s, true),
                child: const Text('設為起點'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton(
                onPressed: () => assign(s, false),
                child: const Text('設為終點'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  void resetView() {
    setState(() {
      selected = null;
      filter = null;
    });
    controller.value = Matrix4.identity();
  }

  Widget legend() {
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, box) {
        final columns =
            box.maxWidth >=
                MediaQuery.textScalerOf(context).scale(13) * 16 + 101
            ? 3
            : 2;
        final width = box.maxWidth / columns;
        return Wrap(
          children: [
            for (final e in _lines.entries)
              SizedBox(
                width: width,
                child: Semantics(
                  selected: filter == e.key,
                  button: true,
                  child: Material(
                    color: filter == e.key
                        ? colors.primaryContainer
                        : colors.surface,
                    borderRadius: BorderRadius.circular(9),
                    child: InkWell(
                      onTap: () => line(e.key),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 34),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 3,
                            vertical: 4,
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 11.5,
                                backgroundColor: e.value.$2,
                                child: FittedBox(
                                  child: Text(
                                    e.key,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12,
                                      color:
                                          const [
                                            'O',
                                            'Y',
                                            'K',
                                            'V',
                                          ].contains(e.key)
                                          ? const Color(0xff142d35)
                                          : Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  e.value.$1,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            SizedBox(
              width: columns == 3 ? width * 2 : box.maxWidth,
              child: Tooltip(
                message: '路網工具',
                child: InkWell(
                  onTap: () => context
                      .findAncestorStateOfType<_NetworkPageState>()
                      ?.tools(),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 34),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Flexible(
                          child: AnimatedBuilder(
                            animation: controller,
                            builder: (context, _) {
                              final z = controller.value.getMaxScaleOnAxis();
                              return Text(
                                filter != null
                                    ? '${_lines[filter]!.$1} · ${_lineStops[filter]!.length} 站'
                                    : z < 1.55
                                    ? '雙指縮放 · 點選路線篩選'
                                    : z < 4
                                    ? '放大查看站名'
                                    : '點選車站查看到站時間',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: colors.onSurfaceVariant,
                                ),
                              );
                            },
                          ),
                        ),
                        const Icon(Icons.more_vert, size: 16),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fieldStyle = TextButton.styleFrom(
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      minimumSize: const Size(52, 40),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      backgroundColor: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    );
    return ColoredBox(
      color: scheme.brightness == Brightness.light
          ? const Color(0xfff5f8f8)
          : scheme.surfaceContainerLow,
      child: Column(
        children: [
          ColoredBox(
            color: scheme.surface,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
              child: Row(
                children: [
                  Expanded(
                    child: TextButton.icon(
                      style: fieldStyle.copyWith(
                        alignment: Alignment.centerLeft,
                        foregroundColor: WidgetStatePropertyAll(
                          scheme.onSurfaceVariant,
                        ),
                      ),
                      onPressed: search,
                      icon: const Icon(Icons.search),
                      label: const Text(
                        '搜尋站名或站號',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    style: fieldStyle,
                    onPressed: resetView,
                    child: Text(filter == null ? '全圖' : '清除篩選'),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (ctx, box) {
                bounds = box.biggest;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    Semantics(
                      label: '可縮放全站路網圖',
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapUp: (tap) {
                          final target = controller.toScene(tap.localPosition);
                          final label = hits.entries
                              .where((e) => e.value.contains(target))
                              .firstOrNull;
                          if (label != null) {
                            select(label.key);
                            return;
                          }
                          double best =
                              22 / controller.value.getMaxScaleOnAxis();
                          String? nearest;
                          for (final n
                              in _lineStops[filter] ?? railLayout.keys) {
                            final d = (_railPoint(bounds, n) - target).distance;
                            if (d < best) {
                              best = d;
                              nearest = n;
                            }
                          }
                          if (nearest != null) select(nearest);
                        },
                        child: InteractiveViewer(
                          transformationController: controller,
                          maxScale: 12,
                          boundaryMargin: const EdgeInsets.all(double.infinity),
                          child: AnimatedBuilder(
                            animation: controller,
                            builder: (context, _) => CustomPaint(
                              size: bounds,
                              painter: _RailPainter(
                                scheme,
                                from,
                                selected ?? to,
                                controller.value.getMaxScaleOnAxis(),
                                filter: filter,
                                hitLabels: hits,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Material(
                        color: scheme.surface,
                        elevation: 2,
                        borderRadius: BorderRadius.circular(15),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final plus in [true, false, null]) ...[
                              if (plus != true)
                                Container(
                                  height: 1,
                                  width: 40,
                                  color: scheme.outlineVariant,
                                ),
                              SizedBox.square(
                                dimension: 39,
                                child: IconButton(
                                  padding: EdgeInsets.zero,
                                  color: scheme.primary,
                                  tooltip: plus == null
                                      ? '顯示全圖'
                                      : plus
                                      ? '放大'
                                      : '縮小',
                                  icon: Icon(
                                    plus == null
                                        ? Icons.crop_free
                                        : plus
                                        ? Icons.add
                                        : Icons.remove,
                                    size: plus == null ? 20 : 25,
                                  ),
                                  onPressed: plus == null
                                      ? resetView
                                      : () => zoom(plus),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          Material(
            color: scheme.surface,
            shape: Border(top: BorderSide(color: scheme.outlineVariant)),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight:
                    MediaQuery.sizeOf(context).height *
                    (widget.fareMode ? 0.43 : 0.28),
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                child: selected != null
                    ? stationCard(selected!)
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (widget.fareMode || from == null && to == null)
                            legend(),
                          if (widget.fareMode || from != null || to != null)
                            endpoints(),
                        ],
                      ),
              ),
            ),
          ),
          if (!widget.fareMode && selected == null) const SizedBox(height: 10),
        ],
      ),
    );
  }
}
