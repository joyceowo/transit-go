part of 'main.dart';

// Store Taiwan wall-clock components in UTC so device timezone/DST never shift a service date.
DateTime _wallNow() => appNow().toUtc().add(const Duration(hours: 8));
DateTime operatingDay(DateTime wall) {
  final shifted = wall.subtract(const Duration(hours: 4));
  return DateTime.utc(shifted.year, shifted.month, shifted.day);
}

String _ymd(DateTime day) => day.toIso8601String().substring(0, 10);
int? timetableMinute(String? time, {bool train = false, int offset = 0}) {
  final m = RegExp(r'^(\d\d):([0-5]\d)(?::[0-5]\d)?$').firstMatch(time ?? '');
  if (m == null) return null;
  final h = int.parse(m[1]!);
  if (h > 29) return null;
  return (h % 24 + (h >= 24 || offset == 1 || !train && h < 4 ? 24 : 0)) * 60 +
      int.parse(m[2]!);
}

String serviceClock(int minutes) =>
    '${minutes >= 1440 ? "次日 " : ""}${_clockText(minutes % 1440)}';

String? railDirection(String station, Json row) {
  // Keep the destination on other lines where the same direction code has a different meaning.
  if (!_BoardState.stations[2].containsKey(station)) return null;
  return switch (row['direction']) {
    0 => '北上',
    1 => '南下',
    _ => null,
  };
}

class StationTimetable extends StatefulWidget {
  const StationTimetable({
    super.key,
    required this.query,
    required this.system,
    required this.station,
    required this.label,
    this.directories,
    this.snapshot = const [],
    this.prefs,
    this.wallClock,
    this.received,
    this.openBoard,
    this.afterLast,
  });
  final Query query;
  final SharedPreferences? prefs;
  final DateTime Function()? wallClock;
  final String station, system, label;
  final TransitDirectories? directories;
  final List<Json> snapshot;
  final DateTime? received;
  final VoidCallback? openBoard;
  final WidgetBuilder? afterLast;
  @override
  State<StationTimetable> createState() => _StationTimetableState();
}

class _StationTimetableState extends State<StationTimetable> {
  bool get train => widget.system == 'TRA';
  bool get bus => widget.system == 'BUS';
  late String station = widget.station, label = widget.label;
  String? direction;
  bool holiday = false, upcoming = true;
  late DateTime day;
  late Future<List<Json>> pending;
  late Timer timer;
  late List<Json> live = widget.snapshot;
  late DateTime received = widget.received ?? appNow();
  DateTime get wall => widget.wallClock?.call() ?? _wallNow();
  bool demoSchedule = false;
  bool partial = false;
  final offlineDates = <String>{};
  DateTime? alertsRead;
  bool alertsUnknown = false;
  bool get expiredAlerts =>
      alertsRead != null &&
      appNow().difference(alertsRead!) >= const Duration(minutes: 2);
  Timer? retry;
  int serial = 0;
  int? dayKind;
  DateTime calendarDay() {
    final today = operatingDay(wall);
    if (dayKind == null || dayKind == 2) return today;
    return today.add(
      Duration(
        days: switch (dayKind) {
          0 => today.weekday > 5 ? 8 - today.weekday : 0,
          1 => (6 - today.weekday) % 7,
          _ => 0,
        },
      ),
    );
  }

  void selectDay(int i) {
    final d = direction;
    setState(() {
      dayKind = i;
      holiday = i == 2;
      reload();
      direction = d;
    });
  }

  Widget boardTabs(BuildContext context) {
    return _SelectionBar(const ['捷運車站', '車廂擁擠度', '時刻表'], 2, (i) {
      if (i == 0) {
        Navigator.maybePop(context);
      }
      if (i == 1) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => LiveDetailPage(
              query: widget.query,
              path: 'rail/TRTC/$station',
              direction: 0,
            ),
          ),
        );
      }
    }, inset: true);
  }

  @override
  void initState() {
    super.initState();
    reload();
    timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (ModalRoute.of(context)?.isCurrent != true) return;
      setState(() {
        if (day != calendarDay()) reload();
      });
    });
  }

  @override
  void dispose() {
    timer.cancel();
    retry?.cancel();
    super.dispose();
  }

  void reload({bool refresh = false}) {
    retry?.cancel();
    retry = null;
    demoSchedule = false;
    offlineDates.clear();
    alertsRead = null;
    alertsUnknown = false;
    day = calendarDay();
    direction = null;
    partial = false;
    final token = ++serial;
    // FutureBuilder subscribes next frame. Handle immediate network errors
    // until it attaches, keeping the original error available to the builder.
    pending = read(day, station, token)..ignore();
    if (refresh && !bus) unawaited(refreshBoard(token));
  }

  Future<void> refreshBoard(int token) async {
    try {
      final data = await widget.query('rail/${widget.system}/$station', null);
      if (mounted && serial == token && data['source'] == 'Tdx') {
        setState(() {
          live = (data['stops'] as List).cast<Json>();
          received = appNow();
        });
      }
    } catch (_) {
      /* Timetable remains usable when the board is unavailable. */
    }
  }

  Future<List<Json>> read(DateTime date, String id, int token) async {
    final rows = <Json>[];
    final prefix = bus ? 'bus/${_busPath(id)}' : 'rail/${widget.system}/$id';
    final count = train ? 2 : 1;
    for (var i = 0; i < count; i++) {
      final when = _ymd(date.add(Duration(days: i)));
      try {
        Json data;
        try {
          final value = await widget.query(
            'official/$prefix/schedule?date=$when${bus ? "" : "&holiday=$holiday"}${train ? "&checkAlerts=true" : ""}',
            null,
          );
          final demo =
              !liveEnabled &&
              value['source'] == 'Demo' &&
              value['replaySchedule'] == true;
          if ((!demo && value['source'] != 'Tdx') ||
              value['rows'] is! List ||
              value['fallback'] == true ||
              value['date'] != null && value['date'] != when) {
            throw const FormatException();
          }
          if (demo && mounted && token == serial) demoSchedule = true;
          data = value;
        } on Exception {
          if (serial != token || !mounted) return [];
          final prefs = widget.prefs;
          final cached = prefs == null
              ? null
              : _unpackSchedule(
                  prefs,
                  _scheduleKey(widget.system, id, when, holiday),
                );
          if (cached == null ||
              cached['date'] != when ||
              (cached['holiday'] == true) != holiday) {
            rethrow;
          }
          offlineDates.add(when);
          data = cached;
        }
        if (serial != token || !mounted) return [];
        final verified =
            train &&
            data['alertsChecked'] == true &&
            !offlineDates.contains(when);
        if (train) {
          if (verified) {
            alertsRead ??= appNow();
          } else {
            alertsUnknown = true;
          }
        }
        for (final row in (data['rows'] as List).whereType<Json>()) {
          final m = timetableMinute(
            row['time'],
            train: train,
            offset: row['dayOffset'] ?? 0,
          );
          if (m == null) continue;
          final at = m + 1440 * i;
          if (train && (at < 240 || at >= 1680)) continue;
          final end = timetableMinute(row['end']);
          rows.add({
            ...row,
            'trainAlert': verified ? row['trainAlert'] : null,
            'minute': at,
            'until': end == null
                ? at
                : end < at
                ? end + 1440
                : end,
          });
        }
      } on _QuotaDelay catch (e) {
        if (mounted &&
            serial == token &&
            e.seconds > 0 &&
            e.seconds <= 90 &&
            retry == null) {
          retry = Timer(Duration(seconds: e.seconds + 1), () {
            if (mounted &&
                serial == token &&
                ModalRoute.of(context)?.isCurrent == true) {
              setState(() {
                partial = false;
                direction = null;
                offlineDates.clear();
                alertsRead = null;
                alertsUnknown = false;
                pending = read(date, id, token)..ignore();
              });
            }
          });
        }
        if (rows.isEmpty) rethrow;
        partial = true;
        break;
      } catch (_) {
        if (count == 1 || i == 1 && rows.isEmpty && partial) rethrow;
        if (serial == token) partial = true;
      }
    }
    rows.sort((a, b) => (a['minute'] as int).compareTo(b['minute']));
    if (mounted &&
        serial == token &&
        direction != null &&
        !rows.any((r) => group(r) == direction)) {
      direction = null;
    }
    return rows;
  }

  String group(Json row) => train
      ? railDirection(station, row) ?? '往 ${row["destination"]}'
      : bus
      ? '${row["destination"]}'
      : '往 ${row["destination"]}';
  bool fresh(Json r) {
    final time = DateTime.tryParse('${r["updatedAt"]}');
    return r['stationId'] == station &&
        time != null &&
        r['status'] != 'STALE' &&
        appNow().difference(time).inSeconds < 90 &&
        !time.isAfter(appNow().add(const Duration(seconds: 15)));
  }

  Json? observation(Json row) {
    if (!train || row['trainNo'] == null || row['suspended'] == true) {
      return null;
    }
    return live
        .where(
          (r) =>
              fresh(r) &&
              r['trainNo'] == row['trainNo'] &&
              (r['direction'] == null ||
                  row['direction'] == null ||
                  r['direction'] == row['direction']) &&
              timetableMinute(r['scheduled'], train: true)?.remainder(1440) ==
                  row['minute'] % 1440,
        )
        .firstOrNull;
  }

  int until(Json row) {
    final delay = observation(row)?['delayMinutes'];
    return row['until'] +
            (delay is int && delay >= 0 && delay < 1440 ? delay : 0)
        as int;
  }

  Future<void> pick() async {
    final choice = await _pickTransit(
      context,
      widget.directories!,
      widget.system,
    );
    if (!mounted || choice == null) return;
    setState(() {
      station = choice['id'];
      label = _directoryLabel(choice);
      live = [];
      reload(refresh: true);
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      toolbarHeight: _v11ToolbarHeight(context),
      titleSpacing: 0,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            bus
                ? '夜間公車班次'
                : train
                ? '臺鐵班次時刻'
                : '${label.split(" · ").first}　時刻表',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (widget.directories == null || train)
            Text(
              train
                  ? '$label · ${_ymd(day)}${demoSchedule ? " · 示範班表" : ""}'
                  : !bus
                  ? label.split(' · ').last
                  : label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12),
            ),
        ],
      ),
      actions: [
        if (!bus && !train && !upcoming)
          IconButton(
            tooltip: '後續班次',
            icon: const Icon(Icons.schedule),
            onPressed: () => setState(() {
              upcoming = true;
              if (dayKind != null) {
                dayKind = null;
                holiday = false;
                reload();
              }
            }),
          ),
        IconButton(
          tooltip: '更新班次',
          onPressed: () => setState(() => reload(refresh: true)),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      child: FutureBuilder<List<Json>>(
        future: pending,
        builder: (context, snapshot) {
          final rows = snapshot.connectionState == ConnectionState.done
              ? snapshot.data ?? <Json>[]
              : <Json>[];
          final groups = rows.map(group).toSet();
          final now = wall.difference(day).inMinutes;
          final selected = rows
              .where((r) => direction == null || direction == group(r))
              .toList();
          final stale = expiredAlerts;
          bool cancelled(Json r) =>
              r['suspended'] == true ||
              (!stale && r['trainAlert']?['status'] == 'SUSPENDED');
          final usable = selected.where((r) => !cancelled(r)).toList();
          final cancelledAhead = selected.where(
            (r) => cancelled(r) && r['minute'] >= now,
          );
          final next = usable
              .where(
                (r) =>
                    until(r) >= now &&
                    (stale || r['trainAlert']?['status'] != 'AVOID'),
              )
              .firstOrNull;
          final last = usable.fold<int>(
            -1,
            (m, r) => r['until'] > m ? r['until'] : m,
          );
          final visible = selected
              .where((r) => !upcoming || until(r) >= now)
              .toList();
          // Keep service details and disruption flags visible on mixed or exceptional boards.
          final hours = <int, List<int>>{};
          if (!bus &&
              !train &&
              !upcoming &&
              direction != null &&
              visible.map((r) => r['service']).toSet().length == 1 &&
              visible.every(
                (r) =>
                    r['end'] == null &&
                    r['minMinutes'] == null &&
                    r['trainAlert'] == null &&
                    !cancelled(r) &&
                    _platform(r).isEmpty &&
                    observation(r) == null,
              )) {
            for (final row in visible) {
              final minute = row['minute'] as int;
              (hours[minute ~/ 60] ??= []).add(minute);
            }
          }
          final grouped = hours.entries.toList();
          final matrix = grouped.isNotEmpty;
          final offlineGrid =
              train &&
              offlineDates.isNotEmpty &&
              direction != null &&
              !upcoming &&
              usable.isNotEmpty &&
              usable.every((r) => r['minute'] < 1440);
          final arrivals = live.where(
            (r) =>
                fresh(r) &&
                !(train &&
                    selected.any(
                      (s) => cancelled(s) && identical(observation(s), r),
                    )) &&
                r['etaSeconds'] is int &&
                (direction == null || group(r) == direction) &&
                received
                    .add(Duration(seconds: r['etaSeconds']))
                    .isAfter(appNow()),
          );
          return ListView.builder(
            padding: matrix || offlineGrid
                ? EdgeInsets.zero
                : const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            itemCount: (grouped.isEmpty ? visible.length : grouped.length) + 1,
            itemBuilder: (ctx, i) {
              if (i == 0) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (widget.directories != null)
                      OutlinedButton.icon(
                        onPressed: pick,
                        icon: const Icon(Icons.search),
                        label: Text('$label · $station'),
                      ),
                    if (!matrix && !train)
                      Text(
                        '${_ymd(day)} 營運日 · 臺灣時間 04:00 換日',
                        style: Theme.of(ctx).textTheme.bodySmall,
                      ),
                    if (bus) const Text('起站表定發車，班距結束時間不代表末班發車。'),
                    if (widget.openBoard != null)
                      OutlinedButton.icon(
                        onPressed: widget.openBoard,
                        icon: const Icon(Icons.radar),
                        label: const Text('查看各站即時到站'),
                      ),
                    if (matrix) ...[
                      if (Theme.of(ctx).brightness == Brightness.light)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                          child: boardTabs(ctx),
                        ),
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          14,
                          10,
                          14,
                          Theme.of(ctx).brightness == Brightness.light ? 3 : 8,
                        ),
                        child: _SelectionBar(
                          const ['平日', '週六', '週日、假日'],
                          dayKind ??
                              (holiday || day.weekday == 7
                                  ? 2
                                  : day.weekday == 6
                                  ? 1
                                  : 0),
                          selectDay,
                          inset: true,
                        ),
                      ),
                    ] else if (!bus && !train)
                      CheckboxListTile(
                        dense: true,
                        visualDensity: VisualDensity.compact,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('採用國定假日班表'),
                        value: holiday,
                        onChanged: (v) => setState(() {
                          holiday = v!;
                          reload();
                        }),
                      ),
                    if (train &&
                        groups.length == 2 &&
                        groups.containsAll(['南下', '北上']))
                      _SelectionBar(
                        const ['全部方向', '南下', '北上'],
                        const [null, '南下', '北上'].indexOf(direction),
                        (i) => setState(
                          () => direction = const [null, '南下', '北上'][i],
                        ),
                        inset: true,
                      )
                    else if (groups.length > 1)
                      DropdownButton<String>(
                        isExpanded: true,
                        value: groups.contains(direction) ? direction : '',
                        items: [
                          const DropdownMenuItem(
                            value: '',
                            child: Text('全部方向'),
                          ),
                          for (final g in groups)
                            DropdownMenuItem(value: g, child: Text(g)),
                        ],
                        onChanged: (v) =>
                            setState(() => direction = v == '' ? null : v),
                      ),
                    if (!train && !bus)
                      for (final r in arrivals)
                        Text(
                          '即時預估 · 往 ${r["destination"]} · ${taipei(received.add(Duration(seconds: r["etaSeconds"])).toIso8601String())}${_platform(r)}',
                        ),
                    if (snapshot.connectionState != ConnectionState.done)
                      const LinearProgressIndicator()
                    else if (snapshot.hasError && retry?.isActive == true)
                      const _InfoStrip('查詢額度暫時用完，稍後自動補查。')
                    else if (snapshot.hasError)
                      const _InfoStrip('暫時無法取得官方班表，請稍後更新。')
                    else if (rows.isEmpty)
                      const _InfoStrip('官方未提供本站當日發車時間，請查即時看板。')
                    else ...[
                      if (demoSchedule && !matrix && !train)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 6),
                          child: Text(
                            '示範班表 · 僅供操作預覽',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                      if (offlineGrid)
                        ColoredBox(
                          color: _TransitStatus.tight.background(
                            Theme.of(ctx).brightness,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.wifi_off,
                                  size: 18,
                                  color: _TransitStatus.tight.foreground(
                                    Theme.of(ctx).brightness,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    [
                                      '離線班表 · ${offlineDates.join("、")} · 請核對臨時異動。',
                                      if (alertsUnknown) '部分公告待確認。',
                                      if (partial) '跨日班表不完整，請更新。',
                                    ].join(' '),
                                    style: TextStyle(
                                      fontSize: 13,
                                      height: 1.5,
                                      color: _TransitStatus.tight.foreground(
                                        Theme.of(ctx).brightness,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else if (offlineDates.isNotEmpty)
                        _InfoStrip(
                          '離線班表 · ${offlineDates.join("、")} · 請核對臨時異動',
                        ),
                      if (train && stale)
                        const _InfoStrip('車次公告已過期，請更新班次再確認。')
                      else if (train && alertsUnknown && !offlineGrid)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text(
                            '部分車次公告無法核對，請確認車站資訊。',
                            style: Theme.of(ctx).textTheme.bodySmall,
                          ),
                        ),
                      if (train && cancelledAhead.isNotEmpty && !partial)
                        _InfoStrip(
                          next == null
                              ? '有班次停駛或取消停靠，請確認其他路線。'
                              : '有班次停駛或取消停靠。${direction == null && groups.length > 1 ? "請先選擇方向。" : "其他表定班次 · ${serviceClock(next['minute'])} ${next['service']} 往 ${next['destination']}，請確認沿途停靠。"}',
                        ),
                      if (partial && !offlineGrid)
                        const _InfoStrip('跨日班表未完整取得，請再更新。'),
                      if (!matrix && last >= 0 && !partial)
                        Text(
                          '表定首班 ${serviceClock(usable.first["minute"])} · ${usable.any((r) => r["end"] != null) ? "班距截止" : "末班"} ${serviceClock(last)}\n${last > now
                              ? "距表定結束 ${last - now} 分"
                              : last == now
                              ? "已到表定結束時間"
                              : "表定時間已過，請核對即時班次"}',
                        ),
                      if (offlineGrid)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
                          child: _SelectionBar(
                            const ['後續班次', '全日班表'],
                            1,
                            (v) => setState(() => upcoming = v == 0),
                            inset: true,
                          ),
                        )
                      else if (!matrix)
                        Wrap(
                          spacing: 8,
                          children: [
                            ChoiceChip(
                              showCheckmark: false,
                              shape: const StadiumBorder(),
                              label: const Text('後續班次'),
                              selected: upcoming,
                              onSelected: (_) =>
                                  setState(() => upcoming = true),
                            ),
                            ChoiceChip(
                              showCheckmark: false,
                              shape: const StadiumBorder(),
                              label: const Text('全日班表'),
                              selected: !upcoming,
                              onSelected: (_) =>
                                  setState(() => upcoming = false),
                            ),
                          ],
                        ),
                      if (offlineGrid) ...[
                        _HourGrid(
                          [
                            for (final row in usable)
                              (
                                serviceClock(row['minute']),
                                "${row['service']} 往 ${row['destination']}",
                              ),
                          ],
                          offline: true,
                          nextTime: next == null
                              ? null
                              : serviceClock(next['minute']),
                        ),
                        const _SectionBand('車次明細'),
                      ],
                      if (matrix)
                        Padding(
                          padding: EdgeInsets.fromLTRB(
                            16,
                            Theme.of(ctx).brightness == Brightness.light
                                ? 9
                                : 1,
                            16,
                            9,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${demoSchedule ? "模擬班次" : _ymd(day)}${usable.length > 1 && List.generate(usable.length - 1, (j) => usable[j + 1]['minute'] - usable[j]['minute']).toSet().length == 1 ? " · 每 ${usable[1]['minute'] - usable[0]['minute']} 分" : ""}',
                                  style: Theme.of(ctx).textTheme.bodySmall,
                                ),
                              ),
                              OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 32),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                  shape: const StadiumBorder(),
                                ),
                                onPressed: () =>
                                    setState(() => upcoming = true),
                                child: Text(direction!),
                              ),
                            ],
                          ),
                        ),
                      if (visible.isEmpty) const Text('目前查無後續班次'),
                      if (upcoming &&
                          !partial &&
                          (last >= 0 || cancelledAhead.isNotEmpty) &&
                          last < now &&
                          arrivals.isEmpty &&
                          !usable.any((r) => until(r) >= now) &&
                          widget.afterLast != null)
                        widget.afterLast!(context),
                    ],
                  ],
                );
              }
              if (grouped.isNotEmpty) {
                final hour = grouped[i - 1];
                final c = Theme.of(ctx).colorScheme;
                final active = hour.value.contains(next?['minute']);
                final dark = c.brightness == Brightness.dark;
                final ink = dark ? const Color(0xff51d7d7) : c.primary;
                return Container(
                  decoration: BoxDecoration(
                    color: c.surface,
                    border: Border(bottom: BorderSide(color: c.outlineVariant)),
                  ),
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          width: hour.key >= 24
                              ? 74
                              : dark
                              ? 56
                              : 44,
                          alignment: Alignment.center,
                          color: active
                              ? teal
                              : dark
                              ? const Color(0xff123338)
                              : const Color(0xfff0fbfa),
                          child: Text(
                            hour.key >= 24
                                ? serviceClock(hour.key * 60).split(':').first
                                : '${hour.key}',
                            semanticsLabel:
                                '${serviceClock(hour.key * 60).split(":").first} 時',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: active ? Colors.white : ink,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              dark ? 2 : 12,
                              7.25,
                              6,
                              7.25,
                            ),
                            child: Wrap(
                              spacing: 12,
                              runSpacing: 2,
                              children: [
                                for (final m in hour.value)
                                  Semantics(
                                    label: serviceClock(m),
                                    excludeSemantics: true,
                                    child: Container(
                                      alignment: Alignment.center,
                                      width: MediaQuery.textScalerOf(
                                        ctx,
                                      ).scale(19),
                                      decoration: m == next?['minute']
                                          ? BoxDecoration(
                                              color: c.primaryContainer,
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            )
                                          : null,
                                      child: Text(
                                        (m % 60).toString().padLeft(2, '0'),
                                        style: TextStyle(
                                          fontSize: 15,
                                          height: 1.4,
                                          letterSpacing: 0,
                                          color: m == next?['minute']
                                              ? ink
                                              : m < now
                                              ? c.onSurfaceVariant
                                              : c.onSurface,
                                          fontWeight: m == next?['minute']
                                              ? FontWeight.w700
                                              : FontWeight.w400,
                                        ),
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
                );
              }
              final row = visible[i - 1];
              final obs = cancelled(row) ? null : observation(row);
              final platform = _platform(obs ?? row);
              return Container(
                decoration: train
                    ? BoxDecoration(
                        color: Theme.of(ctx).colorScheme.surface,
                        border: Border(
                          bottom: BorderSide(
                            color: Theme.of(ctx).colorScheme.outlineVariant,
                          ),
                        ),
                      )
                    : null,
                child: ListTile(
                  dense: train,
                  minTileHeight: train ? 68 : null,
                  leading: train && row['end'] == null
                      ? Text(
                          serviceClock(row['minute']),
                          style: TextStyle(
                            fontSize: 19,
                            fontFeatures: const [FontFeature.tabularFigures()],
                            fontWeight: FontWeight.w800,
                            color: Theme.of(ctx).colorScheme.onSurface,
                          ),
                        )
                      : null,
                  contentPadding: train
                      ? const EdgeInsets.symmetric(horizontal: 12)
                      : EdgeInsets.zero,
                  trailing: train
                      ? Text(
                          cancelled(row)
                              ? '停駛'
                              : !stale &&
                                    demoSchedule &&
                                    row['delayMinutes'] is int
                              ? row['delayMinutes'] > 0
                                    ? "誤點 +${row['delayMinutes']}"
                                    : '準點'
                              : obs?['estimatedDeparture'] != null
                              ? '預估'
                              : '表定',
                          style: TextStyle(
                            color: cancelled(row)
                                ? Theme.of(ctx).colorScheme.error
                                : Theme.of(ctx).colorScheme.primary,
                            fontWeight: FontWeight.bold,
                          ),
                        )
                      : null,
                  title: train && row['end'] == null
                      ? Wrap(
                          spacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            DecoratedBox(
                              decoration: BoxDecoration(
                                color:
                                    Theme.of(ctx).brightness == Brightness.dark
                                    ? const Color(0xff263c58)
                                    : const Color(0xffe8edf5),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 2,
                                  horizontal: 6,
                                ),
                                child: Text(
                                  row['service'],
                                  style: TextStyle(
                                    color:
                                        Theme.of(ctx).brightness ==
                                            Brightness.dark
                                        ? Colors.white
                                        : const Color(0xff203c68),
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                            if (railDirection(station, row) != null)
                              Text(
                                '往 ${row['destination']}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                          ],
                        )
                      : Text(
                          '${serviceClock(row["minute"])}${row["end"] == null ? "" : "–${serviceClock(row["until"])}"}  ${row["service"]}',
                        ),
                  subtitle: Text(
                    [
                      row['ticketNote'] ?? group(row),
                      if (bus && (row['note'] ?? '').isNotEmpty)
                        '起站 ${row["note"]}',
                      if (train &&
                          row['end'] != null &&
                          railDirection(station, row) != null)
                        '往 ${row["destination"]}',
                      if (!bus && (!train || platform.isNotEmpty))
                        platform.isEmpty ? '月臺未提供' : platform.substring(3),
                      if (row['minMinutes'] != null)
                        '每 ${row["minMinutes"]}–${row["maxMinutes"] ?? row["minMinutes"]} 分',
                      if (cancelled(row))
                        '停駛或取消停靠'
                      else if (obs?['estimatedDeparture'] != null)
                        '預估 ${serviceClock(until(row))} 發車'
                      else if (!train)
                        '表定',
                      if (!stale && row['trainAlert']?['detail'] is String)
                        row['trainAlert']['detail'],
                    ].join(' · '),
                  ),
                ),
              );
            },
          );
        },
      ),
    ),
  );
  String _platform(Json r) =>
      '${r["platform"] ?? ""}'.trim().isEmpty ? '' : ' · ${r["platform"]} 月臺';
}

extension on _GreenWayState {
  Widget nightServices(bool missed) => preview
      ? const Text('線上模式可查夜間公車與替代路線')
      : _NightServices(owner: this, missed: missed);
  Widget afterLast(BuildContext context) =>
      _NightServices(owner: this, missed: true, alternativesOnly: true);
}

class _NightServices extends StatefulWidget {
  const _NightServices({
    required this.owner,
    required this.missed,
    this.alternativesOnly = false,
  });
  final _GreenWayState owner;
  final bool missed;
  final bool alternativesOnly;
  @override
  State<_NightServices> createState() => _NightServicesState();
}

class _NightServicesState extends State<_NightServices> {
  _GreenWayState get owner => widget.owner;
  late final Json from = owner.origin, to = owner.destination;
  late final Json request = {
    'origin': requestPoint(from, '起點'),
    'destination': requestPoint(to, '終點'),
    'maxWalkMeters': 500,
    'modes': ['BUS', 'TRA', 'METRO', 'LIGHT_RAIL'],
    'walkSpeedMode': ['SLOW', 'STANDARD', 'FAST'][owner.speed],
    'sortBy': 'FASTEST',
  };
  Future<Json>? search;
  Future<Json> routes() =>
      owner.widget.query('journey/realtime-board', request);
  @override
  void initState() {
    super.initState();
    if (widget.missed) search = routes();
  }

  @override
  void didUpdateWidget(_NightServices oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.missed && widget.missed) search = routes();
  }

  void refresh() => setState(() => search = routes());

  void open(String route) {
    final id = 'Taipei/$route';
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => StationTimetable(
          prefs: owner.widget.prefs,
          system: 'BUS',
          station: id,
          label: route,
          query: owner.widget.query,
          afterLast: owner.afterLast,
          openBoard: () {
            owner.navigator.currentState!.popUntil((r) => r.isFirst);
            owner.openBusRoute({'id': id, 'name': route});
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (!widget.alternativesOnly) ...[
        const _SectionBand('夜間公車 · 起站班次與即時站牌'),
        Wrap(
          spacing: 8,
          children: [
            for (final route in ['212夜', '265夜', '39夜'])
              ActionChip(
                label: Text(route),
                avatar: const Icon(Icons.nightlight_outlined),
                onPressed: () => open(route),
              ),
          ],
        ),
        const Divider(),
      ],
      Text('目前規劃 · ${from["label"]} → ${to["label"]}'),
      if (widget.missed)
        Text(
          widget.alternativesOnly
              ? '已依目前規劃的起迄點另查替代路線。'
              : '自訂末班時間已過，依目前規劃的起迄點查詢。',
        ),
      OutlinedButton.icon(
        onPressed: refresh,
        icon: const Icon(Icons.alt_route),
        label: const Text('重新查詢現在可搭的路線'),
      ),
      if (search != null)
        FutureBuilder<Json>(
          future: search,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const LinearProgressIndicator();
            }
            final data = snapshot.data;
            if (!liveEnabled && data?['source'] == 'Demo') {
              return const _InfoStrip('示範資料 · 夜間班次請從夜間公車選擇路線。');
            }
            if (data == null || data['source'] != 'Tdx') {
              return const Text('暫時無法查詢，請稍後重試。');
            }
            final generated = _time(data['generatedAt']);
            if (generated == null ||
                appNow().difference(generated).inSeconds >= 90) {
              return const Text('方案已逾時，請重新查詢。');
            }
            final plans =
                [
                      for (final row
                          in (data['candidates'] as List).whereType<Json>())
                        if (row['legs'] != null ||
                            row['liveBoard'] == true &&
                                !_expiredBoard(row['catchability']) &&
                                [
                                  'CATCHABLE',
                                  'TIGHT',
                                ].contains(row['catchability']?['status']))
                          _normalizePlan(row, from, to, owner.speed, generated),
                    ]
                    .where(
                      (p) =>
                          p.rides.isNotEmpty &&
                          p.issue < 0 &&
                          (p.margin(0) ?? 0) >= 1,
                    )
                    .toList();
            return Column(
              children: [
                if ((data['uncheckedSystems'] as List? ?? []).isNotEmpty)
                  const Text('部分營運公告待確認'),
                if (plans.isEmpty)
                  Text(
                    data['fallback'] == true
                        ? '目前資料不完整，請稍後重查。'
                        : '查無可接續班次，請選擇其他交通方式。',
                  ),
                for (final p in plans.take(3))
                  ListTile(
                    title: Text(p.row['routeTitle']),
                    subtitle: Text(
                      '上車 ${_hm(_time(p.rides.first["depart"]))} · ${p.rides.first["from"]}',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      if (appNow().difference(generated).inSeconds >= 90) {
                        refresh();
                        return;
                      }
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => _JourneyDetail(
                            owner: owner,
                            query: owner.widget.query,
                            origin: from,
                            destination: to,
                            request: request,
                            initial: p,
                            pool: plans.where((o) => o != p).toList(),
                            demo: false,
                            received: generated,
                          ),
                        ),
                      );
                    },
                  ),
              ],
            );
          },
        ),
    ],
  );
}
