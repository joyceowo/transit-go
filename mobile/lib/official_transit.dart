part of 'main.dart';

const _officialModes = ['公車', '北捷', '臺鐵', '淡海輕軌', '安坑輕軌', '機場捷運'];
const _officialSystems = ['BUS', 'TRTC', 'TRA', 'NTDLRT', 'NTALRT', 'TYMC'];
const _officialOrigins = ['Taipei/307', 'BL12', '1000', 'V01', 'K09', 'A1'];
const _officialDestinations = ['', 'R03', '1020', 'V26', 'K01', 'A13'];

enum _OfficialView { schedule, live, firstLast, fares }

void _openOfficialTransit(
  BuildContext context,
  _GreenWayState owner, {
  int mode = 1,
  String? selection,
  String? destination,
  _OfficialView view = _OfficialView.schedule,
}) => Navigator.push(
  context,
  MaterialPageRoute(
    builder: (_) => _OfficialTransitPage(
      owner: owner,
      initialMode: mode,
      selection: selection,
      destination: destination,
      initialView: view,
    ),
  ),
);

class _OfficialTransitPage extends StatefulWidget {
  const _OfficialTransitPage({
    required this.owner,
    required this.initialMode,
    this.selection,
    this.destination,
    required this.initialView,
  });
  final _GreenWayState owner;
  final int initialMode;
  final String? selection;
  final String? destination;
  final _OfficialView initialView;

  @override
  State<_OfficialTransitPage> createState() => _OfficialTransitPageState();
}

class _OfficialTransitPageState extends State<_OfficialTransitPage> {
  late int mode = widget.initialMode;
  late String from = widget.selection ?? _officialOrigins[mode];
  late String to =
      widget.destination ??
      (from == _officialDestinations[mode]
          ? _officialOrigins[mode]
          : _officialDestinations[mode]);
  late _OfficialView view = widget.initialView;
  bool get fares => view == _OfficialView.fares;
  bool get live => view == _OfficialView.live;
  bool get firstLast => view == _OfficialView.firstLast;
  bool get regional => mode >= 3;
  String? get operatorLivePage => switch (system) {
    'NTDLRT' => 'https://trainstatus.ntmetro.com.tw/roadmap/danhai.php',
    'NTALRT' => 'https://trainstatus.ntmetro.com.tw/roadmap/ankeng.php',
    _ => null,
  };
  bool holiday = false;
  late DateTime date = mode == 2 ? today : operatingDay(_wallNow());
  Future<Json>? result;
  String? direction;
  final names = <String, String>{};
  Timer? livePoll;

  Query get query => widget.owner.widget.query;
  String get system => _officialSystems[mode];
  DateTime get today {
    final taiwan = DateTime.now().toUtc().add(const Duration(hours: 8));
    return DateTime(taiwan.year, taiwan.month, taiwan.day);
  }

  String get dateText => date.toIso8601String().split('T').first;
  String name(String id) =>
      names[id] ??
      (regional ? _regionalStationNames[id] : _BoardState.stations[mode][id]) ??
      id;

  static final _regionalStationNames = {
    for (final line in _regional.values)
      for (final stop in line) stop.split(' ').first: _stopName(stop),
    'A13': '機場第二航廈',
  };

  @override
  void dispose() {
    livePoll?.cancel();
    super.dispose();
  }

  void load() {
    final path = mode == 0
        ? (fares
              ? 'bus/${_busPath(from)}/fares'
              : 'bus/${_busPath(from)}/schedule?date=$dateText')
        : switch (view) {
            _OfficialView.fares => 'rail/$system/fares?from=$from&to=$to',
            _OfficialView.live => 'rail/$system/$from/live',
            _OfficialView.firstLast =>
              'rail/$system/$from/first-last?date=$dateText&holiday=$holiday',
            _OfficialView.schedule =>
              'rail/$system/$from/schedule?date=$dateText&holiday=$holiday',
          };
    setState(() {
      direction = null;
      // An offline failure can arrive before the next frame builds FutureBuilder.
      final requestedDate = dateText;
      final timetable = !fares && !live;
      result = Future<Json>.sync(() => query('official/$path', null))
          .then((data) {
            if (data['fallback'] == true ||
                (timetable &&
                    data['date'] != null &&
                    data['date'] != requestedDate)) {
              return <String, dynamic>{};
            }
            return data;
          })
          .onError<Exception>((_, _) => <String, dynamic>{});
    });
    if (live) {
      livePoll?.cancel();
      livePoll = Timer(const Duration(seconds: 30), () {
        if (mounted &&
            live &&
            result != null &&
            ModalRoute.of(context)?.isCurrent == true &&
            WidgetsBinding.instance.lifecycleState ==
                AppLifecycleState.resumed) {
          load();
        }
      });
    }
  }

  Future<void> chooseDate() async {
    final base = mode == 2 ? today : operatingDay(_wallNow());
    final chosen = await showDatePicker(
      context: context,
      initialDate: date.isBefore(base) ? base : date,
      firstDate: base,
      lastDate: DateTime(today.year, today.month, today.day + 59),
    );
    if (mounted && chosen != null) {
      setState(() {
        date = chosen;
        result = null;
      });
    }
  }

  Future<void> chooseStation(bool destination) async {
    final choice = await _pickTransit(
      context,
      widget.owner.directories,
      system,
      excluded: fares && mode != 0 ? (destination ? from : to) : null,
    );
    if (!mounted || choice == null) return;
    setState(() {
      final id = choice['id'] as String;
      names[id] = _directoryLabel(choice);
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
    appBar: AppBar(
      title: const Text('官方班表與票價'),
      actions: [
        if (widget.owner.widget.prefs case final SharedPreferences prefs)
          IconButton(
            tooltip: '已下載班表',
            icon: const Icon(Icons.download_done),
            onPressed: () => _openDownloads(context, prefs, widget.owner),
          ),
      ],
    ),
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
                        if (mode == 2 &&
                            _ymd(date).compareTo(_ymd(today)) < 0) {
                          date = today;
                        }
                        from = _officialOrigins[mode];
                        to = _officialDestinations[mode];
                        if (!regional && (live || firstLast)) {
                          view = _OfficialView.schedule;
                        }
                        result = null;
                        holiday = false;
                      }),
                    ),
                ],
              ),
              if (regional)
                Wrap(
                  spacing: 8,
                  children: [
                    for (final option in _OfficialView.values)
                      ChoiceChip(
                        label: Text(switch (option) {
                          _OfficialView.schedule => '全日班表',
                          _OfficialView.live => '即時班次',
                          _OfficialView.firstLast => '首末班',
                          _OfficialView.fares => '票價',
                        }),
                        selected: view == option,
                        onSelected: (_) => selectView(option),
                      ),
                  ],
                )
              else
                SegmentedButton<_OfficialView>(
                  segments: [
                    const ButtonSegment(
                      value: _OfficialView.schedule,
                      label: Text('全日班表'),
                    ),
                    if (mode == 1)
                      const ButtonSegment(
                        value: _OfficialView.firstLast,
                        label: Text('首末班'),
                      ),
                    const ButtonSegment(
                      value: _OfficialView.fares,
                      label: Text('票價'),
                    ),
                  ],
                  selected: {view},
                  onSelectionChanged: (value) => selectView(value.single),
                ),
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (mode == 0)
                    OutlinedButton(
                      onPressed: () => chooseStation(false),
                      child: Text('路線 · ${name(from)}'),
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
                  if (!fares && !live)
                    OutlinedButton(
                      onPressed: chooseDate,
                      child: Text(dateText),
                    ),
                  if (!fares && !live && (mode == 1 || regional))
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
                label: Text(
                  fares
                      ? '查詢票價'
                      : live
                      ? '查詢即時班次'
                      : firstLast
                      ? '查詢首末班'
                      : '查詢班表',
                ),
              ),
              if (live)
                if (operatorLivePage case final String url)
                  TextButton.icon(
                    onPressed: () => launchUrl(
                      Uri.parse(url),
                      mode: LaunchMode.externalApplication,
                    ),
                    icon: const Icon(Icons.open_in_new, size: 16),
                    label: const Text('新北捷運即時動態'),
                  ),
              if (result != null)
                Expanded(
                  child: _OfficialRows(
                    future: result!,
                    retry: load,
                    cached: fares || live ? null : cachedSchedule,
                    empty: fares
                        ? '官方目前未提供此組票價。'
                        : live
                        ? 'TDX 目前沒有有效的即時班次。可切換至首末班或全日班表。'
                        : '官方班表目前無符合資料。',
                    render: renderResults,
                  ),
                ),
            ],
          ],
        ),
      ),
    ),
  );

  void selectView(_OfficialView option) => setState(() {
    view = option;
    result = null;
  });

  Widget? cachedSchedule(BuildContext context) {
    final prefs = widget.owner.widget.prefs;
    if (prefs == null) return null;
    final key = _scheduleKey(system, from, dateText, holiday);
    final data = _unpackSchedule(prefs, key);
    if (data == null ||
        data['date'] != dateText ||
        (data['holiday'] == true) != holiday) {
      return null;
    }
    return OutlinedButton.icon(
      icon: const Icon(Icons.offline_pin_outlined),
      label: Text('查看 $dateText 離線班表'),
      onPressed: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => _DownloadedSchedule(data, key)),
      ),
    );
  }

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
        if (view == _OfficialView.schedule && widget.owner.widget.prefs != null)
          TextButton.icon(
            onPressed: () async {
              final prefs = widget.owner.widget.prefs!;
              final key = _scheduleKey(system, from, dateText, holiday);
              final saved = await saveSchedule(prefs, key, {
                'label': '${_officialModes[mode]} · ${name(from)}',
                'date': dateText,
                'holiday': holiday,
                'savedAt': DateTime.now().toUtc().toIso8601String(),
                'rows': rows,
              });
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(saved ? '已儲存全日班表' : '無法儲存，請先移除舊班表')),
                );
              }
            },
            icon: const Icon(Icons.download_outlined),
            label: const Text('下載全日班表'),
          ),
        _InfoStrip(
          fares
              ? (mode == 0 ? 'TDX · 段次票價，總車資依搭乘區間計算。' : 'TDX · 官方站間單程全票。')
              : live
              ? 'TDX · 即時到站預估'
              : firstLast
              ? 'TDX · $dateText 首末班'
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
        if (view == _OfficialView.schedule && mode == 1)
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
                  if (mode == 2 && !fares) ?railDirection(from, row),
                  if (row['dayOffset'] == 1) '次日發車',
                  if (firstLast &&
                      mode == 1 &&
                      (timetableMinute(end) ?? 0) >= 1440)
                    '末班為次日凌晨',
                  if (!fares && row['destination'] != '') row['destination'],
                  if (firstLast) service,
                  if (min != null && max != null)
                    min == max ? '每 $min 分' : '每 $min–$max 分',
                  if (row['suspended'] == true) '停駛',
                  if ((row['note'] as String?)?.isNotEmpty == true) row['note'],
                ].join(' · ');
                return Card(
                  child: ListTile(
                    title: Text(switch (view) {
                      _OfficialView.fares => '$service · NT\$ ${row['price']}',
                      _OfficialView.live =>
                        row['etaSeconds'] == 0
                            ? '$service · 即將到站'
                            : '$service · 約 ${((row['etaSeconds'] as int) / 60).ceil()} 分鐘',
                      _OfficialView.firstLast => '首班 $time · 末班 $end',
                      _OfficialView.schedule =>
                        end == null
                            ? '$time  $service'
                            : '$time–$end  $service',
                    }),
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
    this.cached,
    required this.empty,
    required this.render,
  });
  final Future<Json> future;
  final VoidCallback retry;
  final Widget? Function(BuildContext)? cached;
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
              ?cached?.call(context),
            ],
          ),
        );
      }
      final rows = (data!['rows'] as List).whereType<Json>().toList();
      return rows.isEmpty ? Center(child: _InfoStrip(empty)) : render(rows);
    },
  );
}
