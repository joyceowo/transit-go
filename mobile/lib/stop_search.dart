part of 'main.dart';

Future<Json?> _showStopSearch(
  BuildContext context,
  Query query, {
  VoidCallback? openNetwork,
  _GreenWayState? owner,
  List<Json> nearby = const [],
}) => showModalBottomSheet<Json>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  clipBehavior: Clip.antiAlias,
  builder: (_) => FractionallySizedBox(
    heightFactor: .855,
    child: _StopSearch(query, openNetwork, owner, nearby),
  ),
);

class _StopSearch extends StatefulWidget {
  const _StopSearch(this.query, this.openNetwork, this.owner, this.nearby);
  final _GreenWayState? owner;
  final List<Json> nearby;
  final VoidCallback? openNetwork;
  final Query query;
  @override
  State<_StopSearch> createState() => _StopSearchState();
}

class _StopSearchState extends State<_StopSearch> {
  String? region;
  int kind = 0;
  final input = TextEditingController();
  int revision = 0;
  bool loading = false;
  Json? data;
  String? error;

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void reset() {
    kind = 0;
    region = null;
    revision++;
    setState(() {
      loading = false;
      data = null;
      error = null;
    });
  }

  Future<void> search() async {
    final text = input.text.trim();
    if (loading) return;
    reset();
    if (text.length < 2 || text.length > 40) {
      setState(() => error = '請輸入 2 至 40 個字的站名。');
      return;
    }
    final ticket = revision;
    setState(() => loading = true);
    FocusScope.of(context).unfocus();
    try {
      final result = await widget.query(
        'stops/search?q=${Uri.encodeQueryComponent(text)}',
        null,
      );
      if (!mounted || ticket != revision) return;
      if (result['rows'] is! List || result['total'] is! int) {
        throw const FormatException();
      }
      setState(() => data = result);
    } catch (e) {
      if (mounted && ticket == revision) {
        setState(
          () => error = e is _QuotaDelay
              ? '查詢次數已達上限，請稍後再試。'
              : '無法取得站牌清單，請確認連線後重試。',
        );
      }
    } finally {
      if (mounted && ticket == revision) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final matches = (data?['rows'] as List? ?? []).cast<Json>();
    final queryText = input.text.trim().replaceAll('臺', '台');
    final groups = <String, List<Json>>{};
    void add(Json row) {
      final boardMode = row['boardMode'] ?? 0;
      final city = switch ((row['id'] as String?)?.split('/').first) {
        'Taipei' => '臺北市',
        'NewTaipei' => '新北市',
        _ => null,
      };
      if (region != null && (boardMode != 0 || city != region)) return;
      if (boardMode == 0 && row['detail'] == null) {
        row = {...row, 'detail': city};
      }
      final key = '$boardMode/${row['stopName']}';
      final group = groups.putIfAbsent(key, () => []);
      if (!group.any(
        (r) =>
            r['id'] == row['id'] &&
            r['pattern'] == row['pattern'] &&
            r['uid'] == row['uid'] &&
            r['direction'] == row['direction'] &&
            r['seq'] == row['seq'],
      )) {
        group.add(row);
      }
    }

    if (data != null) {
      for (final r in widget.nearby) {
        final name = r['name'] as String?;
        if (name == null || !name.replaceAll('臺', '台').contains(queryText)) {
          continue;
        }
        add({
          ...r,
          'stopName': name,
          'name': r['routeLabel'],
          'id': r['boardId'],
        });
      }
    }
    for (final row in matches) {
      add(row);
    }
    final all = groups.values.toList();
    final rows = all
        .where(
          (group) => kind == 0 || kind == (group.first['boardMode'] ?? 0) + 1,
        )
        .toList();
    rows.sort(
      (a, b) => ((a.first['meters'] ?? 99999) as int).compareTo(
        b.first['meters'] ?? 99999,
      ),
    );
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 62,
        automaticallyImplyLeading: false,
        title: const Text('搜尋站點'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('關閉', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Container(
              color: Theme.of(context).appBarTheme.backgroundColor,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: TextField(
                controller: input,
                autofocus: true,
                onChanged: (_) => reset(),
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => search(),
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 9),
                  prefixIconConstraints: const BoxConstraints.tightFor(
                    width: 44,
                    height: 42,
                  ),
                  suffixIconConstraints: const BoxConstraints.tightFor(
                    width: 44,
                    height: 42,
                  ),
                  hintText: '站牌名稱，例如台北車站',
                  suffixIcon: PopupMenuButton<String>(
                    tooltip: '篩選縣市',
                    onSelected: (city) => setState(() {
                      region = city == '全部' ? null : city;
                      kind = region == null ? 0 : 1;
                    }),
                    itemBuilder: (_) => [
                      for (final name in ['全部', '臺北市', '新北市'])
                        CheckedPopupMenuItem(
                          value: name,
                          checked: name == (region ?? '全部'),
                          child: Text(name),
                        ),
                    ],
                    icon: const Icon(Icons.filter_list),
                  ),
                  prefixIcon: IconButton(
                    tooltip: '查詢站牌',
                    icon: const Icon(Icons.search),
                    onPressed: loading ? null : search,
                  ),
                ),
              ),
            ),
            Container(
              alignment: Alignment.centerLeft,
              color: Theme.of(context).colorScheme.surface,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
              child: Wrap(
                spacing: 8,
                children: [
                  for (final (i, label) in const [
                    '全部',
                    '公車',
                    '捷運／輕軌',
                    '臺鐵',
                  ].indexed)
                    ChoiceChip(
                      label: Text(label),
                      shape: const StadiumBorder(),
                      showCheckmark: false,
                      selected: kind == i,
                      selectedColor: Theme.of(context).colorScheme.primary,
                      labelStyle: TextStyle(
                        color: kind == i
                            ? Theme.of(context).colorScheme.onPrimary
                            : null,
                        fontSize: 13,
                      ),
                      onSelected: (_) => setState(() {
                        kind = i;
                        region = null;
                      }),
                    ),
                ],
              ),
            ),
            if (loading) const LinearProgressIndicator(),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(14, 5, 14, 5),
                itemCount: rows.length + (rows.isEmpty ? 1 : 2),
                itemBuilder: (ctx, index) {
                  if (index == 0) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (data != null && rows.isEmpty)
                          SizedBox(
                            height: MediaQuery.sizeOf(ctx).height * .085,
                          ),

                        if (data != null && rows.isEmpty)
                          _StatePanel(
                            icon: Icons.search,
                            largeIcon: true,
                            title: all.isEmpty
                                ? '找不到「${input.text.trim()}」'
                                : '${region ?? '這個分類'} 沒有符合站牌',
                            detail: '沒有符合的站牌。請調整關鍵字，或試試下方站名。',
                          ),
                        if (!loading &&
                            (input.text.isEmpty ||
                                data != null && rows.isEmpty))
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 8,
                            children: [
                              for (final name in ['捷運市政府站', '台北車站', '板橋車站'])
                                ActionChip(
                                  shape: const StadiumBorder(),
                                  backgroundColor: Theme.of(
                                    context,
                                  ).colorScheme.surface,
                                  label: Text(name),
                                  onPressed: () {
                                    input.text = name;
                                    search();
                                  },
                                ),
                            ],
                          ),
                        if (data != null && rows.isEmpty)
                          Center(
                            child: OutlinedButton.icon(
                              onPressed: () {
                                Navigator.pop(ctx);
                                widget.openNetwork?.call();
                              },
                              icon: const Icon(Icons.map_outlined, size: 17),
                              label: Text(
                                widget.openNetwork == null ? '返回看板' : '改用路網圖選站',
                              ),
                            ),
                          ),
                        if (data?['partial'] == true)
                          const _InfoStrip('部分縣市清單暫時無法取得，僅列出可查到的站牌。'),
                        if (error != null)
                          _InfoStrip(error!)
                        else if (!loading &&
                            (data == null ||
                                data!['total'] > matches.length &&
                                    rows.isNotEmpty))
                          _InfoStrip(
                            data == null
                                ? '搜尋雙北各路線的沿途站名。選擇路線與方向後查看即時到站。'
                                : data!['total'] > matches.length
                                ? "共 ${data!['total']} 筆，載入前 ${matches.length} 筆。請輸入更完整的站名。"
                                : '找到 ${rows.length} 筆站牌，請核對方向與站序。',
                          ),
                      ],
                    );
                  }
                  if (index > rows.length) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(
                        '找到 ${rows.length} 個站點 · 「臺」「台」視為同一個字',
                        textAlign: TextAlign.center,
                        style: Theme.of(ctx).textTheme.bodySmall,
                      ),
                    );
                  }
                  final group = rows[index - 1];
                  final row = group.first;
                  final mode = row['boardMode'] ?? 0;
                  final lines = group.map((r) => r['name']).toSet();
                  return Material(
                    color: Theme.of(ctx).colorScheme.surface,
                    borderRadius: BorderRadius.vertical(
                      top: index == 1 ? const Radius.circular(20) : Radius.zero,
                      bottom: index == rows.length
                          ? const Radius.circular(20)
                          : Radius.zero,
                    ),
                    child: Column(
                      children: [
                        if (index != 1)
                          const Divider(height: 1, indent: 64, endIndent: 16),
                        ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                          ),
                          horizontalTitleGap: 12,
                          minTileHeight: 68,
                          minVerticalPadding: 4,
                          leading: _TransportBadge(mode, outlined: true),
                          title: Text(
                            row['stopName'],
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                              color: mode == 0
                                  ? null
                                  : Theme.of(ctx).colorScheme.primary,
                            ),
                          ),
                          subtitle: Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              for (final code in row['lines'] ?? const [])
                                CircleAvatar(
                                  radius: 10,
                                  backgroundColor: _lines[code]?.$2 ?? teal,
                                  child: FittedBox(
                                    child: Text(
                                      code,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              Text(
                                row['routeSummary'] ??
                                    (mode == 0
                                        ? '${lines.take(3).join(" · ")}${lines.length > 1 ? " 等 ${lines.length} 條" : ""}'
                                        : mode == 1
                                        ? ' · 捷運站'
                                        : '各級列車停靠'),
                                style: const TextStyle(fontSize: 13),
                              ),
                            ],
                          ),
                          trailing: row['etaSeconds'] == null
                              ? const Icon(Icons.chevron_right)
                              : _StopEstimate({...row, 'nextMinutes': null}),
                          onTap: () async {
                            final choice =
                                mode == 0 &&
                                    group.length > 1 &&
                                    widget.owner != null
                                ? await Navigator.push<Json>(
                                    ctx,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          _StationRoutes(group, widget.owner!),
                                    ),
                                  )
                                : row;
                            if (choice != null && ctx.mounted) {
                              Navigator.pop(ctx, choice);
                            }
                          },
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

class _StationRoutes extends StatefulWidget {
  const _StationRoutes(this.rows, this.owner);
  final List<Json> rows;
  final _GreenWayState owner;
  @override
  State<_StationRoutes> createState() => _StationRoutesState();
}

class _StationRoutesState extends State<_StationRoutes> {
  int filter = 0;
  String key(Json r) => jsonEncode({
    'route': r['id'],
    'direction': r['direction'],
    'pattern': r['pattern'] ?? '',
    'uid': r['stopUid'] ?? r['uid'],
    'name': r['stopName'],
  });
  @override
  Widget build(BuildContext context) {
    final first = widget.rows.first;
    final colors = Theme.of(context).colorScheme;
    final entries = widget.rows
        .where(
          (r) => switch (filter) {
            1 || 2 => r['direction'] == filter - 1,
            3 => widget.owner.savedStops.contains(key(r)),
            _ => true,
          },
        )
        .toList();
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: _v11ToolbarHeight(context),
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(first['stopName'], overflow: TextOverflow.ellipsis),
            Text(
              [
                '公車站牌',
                if (first['street'] != null) first['street'] as String,
                if (first['meters'] != null) "${first['meters']} m",
              ].join(' · '),
              style: const TextStyle(fontSize: 12),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: "收藏站牌 · ${first['name']}",
            icon: Icon(
              widget.owner.savedStops.contains(key(first))
                  ? Icons.star
                  : Icons.star_outline,
            ),
            onPressed: () {
              widget.owner.toggleStop(key(first));
              setState(() {});
            },
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              color: colors.surface,
              child: Wrap(
                spacing: 8,
                children: [
                  for (final (i, label) in [
                    '全部 ${widget.rows.length} 條',
                    first['compass']?[0] as String? ?? '去程',
                    first['compass']?[1] as String? ?? '返程',
                    '收藏',
                  ].indexed)
                    ChoiceChip(
                      label: Text(label),
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      showCheckmark: false,
                      shape: const StadiumBorder(),
                      selectedColor: colors.primary,
                      labelStyle: TextStyle(
                        color: filter == i
                            ? colors.onPrimary
                            : colors.onSurface,
                      ),
                      selected: filter == i,
                      onSelected: (_) => setState(() => filter = i),
                    ),
                ],
              ),
            ),
            if (entries.isEmpty)
              const _InfoStrip('沒有符合的路線')
            else
              Card(
                margin: const EdgeInsets.symmetric(horizontal: 14),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (final (i, r) in entries.indexed) ...[
                      if (i > 0)
                        const Divider(height: 1, indent: 16, endIndent: 16),
                      InkWell(
                        onTap: () => Navigator.pop(context, r),
                        child: Container(
                          constraints: BoxConstraints(
                            minHeight: r["nextMinutes"] == null ? 68 : 72.2,
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 9,
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 88,
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: const Color(0xff3f565c),
                                      borderRadius: BorderRadius.circular(7),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.directions_bus_outlined,
                                          color: Colors.white,
                                          size: 14,
                                        ),
                                        const SizedBox(width: 4),
                                        Flexible(
                                          child: Text(
                                            r['name'],
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 13,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      r['directionHint'] ?? r['name'],
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                      ),
                                    ),
                                    Text(
                                      r['vehicleType'] ??
                                          r['operator'] ??
                                          r['pattern'] ??
                                          r['stopName'],
                                      style: Theme.of(
                                        context,
                                      ).textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              _StopEstimate(r),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StopEstimate extends StatelessWidget {
  const _StopEstimate(this.row);
  final Json row;
  @override
  Widget build(BuildContext context) {
    final updated = DateTime.tryParse(row['updatedAt'] ?? '');
    final fresh =
        updated != null &&
        appNow().difference(updated).inSeconds < 90 &&
        row['status'] != 'STALE';
    final eta = fresh ? row['etaSeconds'] as int? : null;
    final min = eta == null ? null : (eta / 60).ceil();
    final c = Theme.of(context).colorScheme;
    if (min == null) {
      final scheduled = row['scheduled'] as String?;
      final status = _busServiceLabel(row['status']);
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (scheduled != null)
            Text(
              scheduled,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
            ),
          if (status != null || scheduled == null)
            Text(status ?? '—', style: Theme.of(context).textTheme.bodySmall),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text.rich(
          TextSpan(
            text: eta! < 60 ? '● 進站中' : '$min',
            children: [
              if (eta >= 60)
                const TextSpan(text: ' 分', style: TextStyle(fontSize: 12)),
            ],
          ),
          style: TextStyle(
            fontSize: eta < 60 ? 14 : 24,
            fontWeight: FontWeight.bold,
            color: min <= 2 ? c.primary : c.onSurface,
          ),
        ),
        if (row['nextMinutes'] != null)
          Text(
            "下一班 ${row['nextMinutes']} 分",
            style: Theme.of(context).textTheme.bodySmall,
          ),
      ],
    );
  }
}
