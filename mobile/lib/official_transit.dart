part of 'main.dart';

const _officialModes = ['公車', '北捷', '臺鐵'];
const _officialSystems = ['BUS', 'TRTC', 'TRA'];

void _openOfficialTransit(
  BuildContext context,
  _GreenWayState owner, {
  int mode = 1,
  String? selection,
}) => Navigator.push(
  context,
  MaterialPageRoute(
    builder: (_) => _OfficialTransitPage(
      owner: owner,
      initialMode: mode,
      selection: selection,
    ),
  ),
);

class _OfficialTransitPage extends StatefulWidget {
  const _OfficialTransitPage({
    required this.owner,
    required this.initialMode,
    this.selection,
  });
  final _GreenWayState owner;
  final int initialMode;
  final String? selection;

  @override
  State<_OfficialTransitPage> createState() => _OfficialTransitPageState();
}

class _OfficialTransitPageState extends State<_OfficialTransitPage> {
  late int mode = widget.initialMode;
  late String from = widget.selection ?? ['Taipei/307', 'BL12', '1000'][mode];
  late String to = mode == 1
      ? (from == 'R03' ? 'BL12' : 'R03')
      : (from == '1020' ? '1000' : '1020');
  bool fares = false, holiday = false;
  late DateTime date = today;
  Future<Json>? result, directory;
  String? direction;
  final names = <String, String>{};

  Query get query => widget.owner.widget.query;
  String get system => _officialSystems[mode];
  DateTime get today {
    final taiwan = DateTime.now().toUtc().add(const Duration(hours: 8));
    return DateTime(taiwan.year, taiwan.month, taiwan.day);
  }

  String get dateText => date.toIso8601String().split('T').first;
  String name(String id) => names[id] ?? _BoardState.stations[mode][id] ?? id;

  void load() {
    final path = mode == 0
        ? (fares ? 'bus/$from/fares' : 'bus/$from/schedule?date=$dateText')
        : (fares
              ? 'rail/$system/fares?from=$from&to=$to'
              : 'rail/$system/$from/schedule?date=$dateText&holiday=$holiday');
    setState(() {
      direction = null;
      result = query('official/$path', null);
    });
  }

  Future<void> chooseDate() async {
    final base = today;
    final chosen = await showDatePicker(
      context: context,
      initialDate: date.isBefore(base) ? base : date,
      firstDate: base,
      lastDate: DateTime(base.year, base.month, base.day + 59),
    );
    if (mounted && chosen != null) {
      setState(() {
        date = chosen;
        result = null;
      });
    }
  }

  Future<void> chooseStation(bool destination) async {
    final choice = await showModalBottomSheet<Json>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (_) => _OfficialStationPicker(
        fetch: () =>
            directory ??= query('official/rail/$system/stations', null),
        reset: () => directory = null,
        excluded: fares ? (destination ? from : to) : null,
      ),
    );
    if (!mounted || choice == null) return;
    setState(() {
      final id = choice['id'] as String;
      names[id] = choice['name'] as String;
      if (destination) {
        to = id;
      } else {
        if (id == to) to = from;
        from = id;
      }
      result = null;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('官方班表與票價')),
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.owner.preview)
              const _InfoStrip('切換至線上模式後即可查詢 TDX 官方班表與票價。')
            else ...[
              Wrap(
                spacing: 8,
                children: [
                  for (final (index, label) in _officialModes.indexed)
                    ChoiceChip(
                      label: Text(label),
                      selected: index == mode,
                      onSelected: (_) => setState(() {
                        mode = index;
                        from = ['Taipei/307', 'BL12', '1000'][mode];
                        to = mode == 1 ? 'R03' : '1020';
                        result = directory = null;
                        holiday = false;
                      }),
                    ),
                ],
              ),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('全日班表')),
                  ButtonSegment(value: true, label: Text('票價')),
                ],
                selected: {fares},
                onSelectionChanged: (value) => setState(() {
                  fares = value.single;
                  result = null;
                }),
              ),
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (mode == 0)
                    DropdownButton<String>(
                      value: from,
                      items: [
                        for (final item in _BoardState.stations[0].entries)
                          DropdownMenuItem(
                            value: item.key,
                            child: Text(item.value),
                          ),
                      ],
                      onChanged: (value) => setState(() {
                        from = value!;
                        result = null;
                      }),
                    )
                  else ...[
                    OutlinedButton(
                      onPressed: () => chooseStation(false),
                      child: Text((fares ? '起站 · ' : '車站 · ') + name(from)),
                    ),
                    if (fares)
                      OutlinedButton(
                        onPressed: () => chooseStation(true),
                        child: Text('迄站 · ${name(to)}'),
                      ),
                  ],
                  if (!fares)
                    OutlinedButton(
                      onPressed: chooseDate,
                      child: Text(dateText),
                    ),
                  if (!fares && mode == 1)
                    FilterChip(
                      label: const Text('採用國定假日班表'),
                      selected: holiday,
                      onSelected: (value) => setState(() {
                        holiday = value;
                        result = null;
                      }),
                    ),
                ],
              ),
              FilledButton.icon(
                onPressed: load,
                icon: const Icon(Icons.search),
                label: Text(fares ? '查詢票價' : '查詢班表'),
              ),
              if (result != null)
                Expanded(
                  child: _OfficialRows(
                    future: result!,
                    retry: load,
                    empty: fares ? '官方目前未提供此組票價。' : '官方班表目前無符合資料。',
                    render: renderResults,
                  ),
                ),
            ],
          ],
        ),
      ),
    ),
  );

  Widget renderResults(List<Json> rows) {
    final directions = rows
        .map((r) => r['destination'])
        .whereType<String>()
        .where((name) => name.isNotEmpty)
        .toSet();
    final displayed = direction == null
        ? rows
        : rows.where((row) => row['destination'] == direction).toList();
    return Column(
      children: [
        _InfoStrip(
          fares
              ? (mode == 0 ? 'TDX · 段次票價，總車資依搭乘區間計算。' : 'TDX · 官方站間單程全票。')
              : (mode == 0
                    ? 'TDX · 路線起站的表定發車時間或班距。'
                    : 'TDX · $dateText 全日表定班次。'),
        ),
        if (directions.length > 1)
          DropdownButton<String>(
            isExpanded: true,
            value: direction ?? '',
            items: [
              const DropdownMenuItem(value: '', child: Text('全部方向')),
              for (final name in directions)
                DropdownMenuItem(value: name, child: Text(name)),
            ],
            onChanged: (value) =>
                setState(() => direction = value == '' ? null : value),
          ),
        if (!fares && mode == 1)
          Expanded(
            child: ListView(
              children: [
                _SectionBand(direction == null ? '時 · 分 · 目的站' : '時 · 分'),
                _HourGrid([
                  for (final row in displayed)
                    (row['time'] as String, row['destination'] as String),
                ], destination: direction == null),
              ],
            ),
          )
        else
          Expanded(
            child: ListView.builder(
              itemCount: displayed.length,
              itemBuilder: (context, index) {
                final row = displayed[index];
                final end = row['end'],
                    min = row['minMinutes'],
                    max = row['maxMinutes'];
                final service = row['service'], time = row['time'];
                final notes = [
                  if (!fares && row['destination'] != '') row['destination'],
                  if (min != null && max != null)
                    min == max ? '每 $min 分' : '每 $min–$max 分',
                  if (row['suspended'] == true) '停駛',
                  if ((row['note'] as String?)?.isNotEmpty == true) row['note'],
                ].join(' · ');
                return Card(
                  child: ListTile(
                    title: Text(
                      fares
                          ? '$service · NT\$ ${row['price']}'
                          : (end == null
                                ? '$time  $service'
                                : '$time–$end  $service'),
                    ),
                    subtitle: notes.isEmpty ? null : Text(notes),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

class _OfficialRows extends StatelessWidget {
  const _OfficialRows({
    required this.future,
    required this.retry,
    required this.empty,
    required this.render,
  });
  final Future<Json> future;
  final VoidCallback retry;
  final String empty;
  final Widget Function(List<Json>) render;

  @override
  Widget build(BuildContext context) => FutureBuilder<Json>(
    future: future,
    builder: (context, snap) {
      if (snap.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      final data = snap.data;
      if (snap.hasError || data?['source'] != 'Tdx' || data?['rows'] is! List) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('暫時無法取得 TDX 官方資料。'),
              TextButton(onPressed: retry, child: const Text('重新查詢')),
            ],
          ),
        );
      }
      final rows = (data!['rows'] as List).whereType<Json>().toList();
      return rows.isEmpty ? Center(child: _InfoStrip(empty)) : render(rows);
    },
  );
}

class _OfficialStationPicker extends StatefulWidget {
  const _OfficialStationPicker({
    required this.fetch,
    required this.reset,
    this.excluded,
  });
  final Future<Json> Function() fetch;
  final VoidCallback reset;
  final String? excluded;

  @override
  State<_OfficialStationPicker> createState() => _OfficialStationPickerState();
}

class _OfficialStationPickerState extends State<_OfficialStationPicker> {
  late Future<Json> stations = widget.fetch();
  String filter = '';

  @override
  Widget build(BuildContext context) => FractionallySizedBox(
    heightFactor: .85,
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        14,
        14,
        14,
        MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        children: [
          TextField(
            decoration: const InputDecoration(
              labelText: '搜尋站名或站碼',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (value) => setState(
              () => filter = value.trim().toUpperCase().replaceAll('台', '臺'),
            ),
          ),
          Expanded(
            child: _OfficialRows(
              future: stations,
              retry: () => setState(() {
                widget.reset();
                stations = widget.fetch();
              }),
              empty: '官方車站清單目前無資料。',
              render: (rows) {
                final matches = rows
                    .where(
                      (r) =>
                          r['id'] != widget.excluded &&
                          "${r['id']} ${r['name']}"
                              .replaceAll('台', '臺')
                              .contains(filter),
                    )
                    .toList();
                if (matches.isEmpty) {
                  return const Center(child: Text('找不到符合的車站'));
                }
                return ListView.builder(
                  itemCount: matches.length,
                  itemBuilder: (context, index) {
                    final row = matches[index];
                    return ListTile(
                      title: Text(row['name']),
                      trailing: Text(row['id']),
                      onTap: () => Navigator.pop(context, row),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}
