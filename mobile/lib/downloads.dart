part of 'main.dart';

String _sequenceKey(Json stop) =>
    'stop-sequence-v1/${jsonEncode([stop['route'], stop['direction'], stop['pattern'] ?? ''])}';

Future<void> saveStopSequence(
  SharedPreferences prefs,
  Json stop,
  Json board,
) async {
  if (board['source'] != 'Tdx' ||
      board['fallback'] == true ||
      board['stops'] is! List) {
    return;
  }
  final rows = <Json>[];
  for (final row in (board['stops'] as List).whereType<Json>()) {
    if (row['direction'] != stop['direction'] ||
        (row['pattern'] ?? '') != (stop['pattern'] ?? '')) {
      continue;
    }
    if (row['name'] is! String || row['seq'] is! int) return;
    rows.add({'name': row['name'], 'seq': row['seq'], 'uid': row['stopUid']});
  }
  if (!rows.any((r) => _sameStop(r, stop))) return;
  rows.sort((a, b) => (a['seq'] as int).compareTo(b['seq']));
  final key = _sequenceKey(stop);
  final old = readStopSequence(prefs, stop);
  final day = _ymd(_wallNow());
  if (old?['day'] == day && jsonEncode(old?['rows']) == jsonEncode(rows)) {
    return;
  }
  await prefs.setString(key, jsonEncode({'day': day, 'rows': rows}));
}

bool _sameStop(Json row, Json stop) => stop['uid'] != null && stop['uid'] != ''
    ? row['uid'] == stop['uid']
    : row['name'] == stop['name'];

Json? readStopSequence(SharedPreferences prefs, Json stop) {
  try {
    final value = jsonDecode(prefs.getString(_sequenceKey(stop)) ?? 'null');
    if (value is Json &&
        value['day'] is String &&
        value['rows'] is List &&
        (value['rows'] as List).every(
          (r) => r is Json && r['name'] is String && r['seq'] is int,
        ) &&
        (value['rows'] as List).cast<Json>().any((r) => _sameStop(r, stop))) {
      return value;
    }
  } on FormatException {
    return null;
  }
  return null;
}

void _openSequence(BuildContext context, Json stop, Json data) {
  final rows = (data['rows'] as List).cast<Json>();
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(title: Text("${stop['route'].split('/').last} · 收藏站序")),
        body: SafeArea(
          child: ListView.builder(
            itemCount: rows.length + 1,
            itemBuilder: (_, i) {
              if (i == 0) {
                return _InfoStrip(
                  "離線站序 · ${data['day']} · ${rows.first['name']} → ${rows.last['name']} · 不含即時到站",
                );
              }
              final row = rows[i - 1];
              final saved = _sameStop(row, stop);
              return ListTile(
                selected: saved,
                leading: Text("${row['seq']}"),
                title: Text(row['name']),
                trailing: saved
                    ? const Icon(Icons.star, semanticLabel: '收藏站牌')
                    : null,
              );
            },
          ),
        ),
      ),
    ),
  );
}

const _schedulePrefix = 'official-schedule-v1/';
String _scheduleKey(String system, String id, String date, bool holiday) =>
    '$_schedulePrefix$system/${Uri.encodeComponent(id)}/$date/$holiday';

Future<bool> saveSchedule(
  SharedPreferences prefs,
  String key,
  Json data,
) async {
  if (!key.startsWith(_schedulePrefix) ||
      data['rows'] is! List ||
      (data['rows'] as List).isEmpty) {
    return false;
  }
  try {
    final packed = base64Encode(gzip.encode(utf8.encode(jsonEncode(data))));
    final bytes = prefs
        .getKeys()
        .where((k) => k.startsWith(_schedulePrefix) && k != key)
        .fold<int>(
          packed.length,
          (n, k) => n + (prefs.getString(k)?.length ?? 0),
        );
    if (bytes > 1024 * 1024) return false;
    return await prefs.setString(key, packed);
  } catch (_) {
    return false;
  }
}

Json? _unpackSchedule(SharedPreferences prefs, String key) {
  try {
    final decoded =
        jsonDecode(
              utf8.decode(gzip.decode(base64Decode(prefs.getString(key)!))),
            )
            as Json;
    if (decoded['date'] is! String ||
        decoded['rows'] is! List ||
        (decoded['rows'] as List).isEmpty ||
        !(decoded['rows'] as List).every(
          (row) => row is Json && row['time'] is String,
        )) {
      return null;
    }
    return decoded;
  } catch (_) {
    return null;
  }
}

const _planKey = 'offlinePlan';
const _autoKey = 'offlineAuto';
const _reportKey = 'offlineReport';

List<Json> _plan(SharedPreferences prefs) => [
  for (final item in prefs.getStringList(_planKey) ?? <String>[])
    jsonDecode(item) as Json,
];

Future<String> downloadPack(
  SharedPreferences prefs,
  Query query,
  DateTime wall, {
  bool automatic = false,
  void Function(int, int)? progress,
  DateTime? checkedAt,
}) async {
  final plan = _plan(prefs);
  final days = prefs.getInt('offlineDays') == 2 ? 2 : 1;
  final total = plan.length * days;
  var ok = 0, tried = 0;
  final failed = <String>[];
  var reason = '';
  final now = (checkedAt ?? DateTime.now()).toUtc();
  final cooldown = prefs.getInt('offlineRetry') ?? 0;
  if (now.millisecondsSinceEpoch < cooldown) return '額度暫停，請稍後再試';
  // Load today's departures for every target before fetching tomorrow.
  outer:
  for (var offset = 0; offset < days; offset++) {
    for (final target in plan) {
      final String system = target['system'],
          id = target['id'],
          label = target['label'];
      final start = system == 'TRA'
          ? DateTime.utc(wall.year, wall.month, wall.day)
          : operatingDay(wall);
      final date = _ymd(start.add(Duration(days: offset)));
      final key = _scheduleKey(system, id, date, false);
      progress?.call(++tried, total);
      final previous = _unpackSchedule(prefs, key);
      final stamp = DateTime.tryParse(previous?['savedAt'] ?? '');
      if (stamp != null &&
          !now.isBefore(stamp) &&
          now.difference(stamp) < Duration(minutes: automatic ? 720 : 1)) {
        ok++;
        continue;
      }
      try {
        final path = system == 'BUS'
            ? 'bus/${_busPath(id)}/schedule?date=$date'
            : 'rail/$system/$id/schedule?date=$date&holiday=false';
        final data = await query('official/$path', null);
        final rows = data['rows'];
        if (data['source'] != 'Tdx' ||
            data['fallback'] == true ||
            data['date'] != date ||
            rows is! List ||
            rows.isEmpty ||
            !rows.every(
              (r) =>
                  r is Json &&
                  r['time'] is String &&
                  timetableMinute(r['time']) != null,
            )) {
          failed.add('$label $date');
          continue;
        }
        final managed = previous == null || previous['batch'] == true;
        final saved = await saveSchedule(prefs, key, {
          'date': date,
          'holiday': false,
          'label': label,
          'rows': rows,
          'savedAt': now.toIso8601String(),
          'batch': managed,
        });
        if (!saved) {
          reason = '儲存失敗，請確認 1 MiB 空間';
          break outer;
        }
        ok++;
        // Only retire expired automatic copies after a successful replacement.
        final prefix = '$_schedulePrefix$system/${Uri.encodeComponent(id)}/';
        for (final old
            in prefs.getKeys().where((k) => k.startsWith(prefix)).toList()) {
          final copy = _unpackSchedule(prefs, old);
          if (copy?['batch'] == true &&
              (copy!['date'] as String).compareTo(_ymd(start)) < 0) {
            await prefs.remove(old);
          }
        }
      } on _QuotaDelay catch (e) {
        await prefs.setInt(
          'offlineRetry',
          DateTime.now().millisecondsSinceEpoch + e.seconds * 1000,
        );
        reason = '額度暫停，${e.seconds} 秒後可重試';
        break outer;
      } catch (_) {
        failed.add('$label $date');
      }
    }
  }
  final report = [
    automatic ? '自動更新' : '整批下載',
    '可用 $ok/$total',
    if (failed.isNotEmpty) '未更新 ${failed.join('、')}',
    if (reason.isNotEmpty) reason,
    '臺灣時間 ${wall.toIso8601String().substring(0, 16).replaceFirst('T', ' ')}',
  ].join(' · ');
  await prefs.setString(_reportKey, report);
  return report;
}

@pragma('vm:entry-point')
Future<void> refreshOffline() async {
  WidgetsFlutterBinding.ensureInitialized();
  var result = 'disabled';
  try {
    final prefs = await SharedPreferences.getInstance();
    if (liveEnabled && prefs.getBool(_autoKey) == true) {
      final report = await downloadPack(
        prefs,
        api,
        _wallNow(),
        automatic: true,
      );
      result = report.split(' · ').take(2).join(' ');
    }
  } catch (_) {
    result = 'failed';
  } finally {
    await const MethodChannel('greenway/offline').invokeMethod('done', result);
  }
}

void _openDownloads(
  BuildContext context,
  SharedPreferences prefs,
  _GreenWayState owner,
) {
  Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => _Downloads(prefs, owner)),
  );
}

// Android may start a periodic job as soon as it is registered. Publish the
// switch first so a new engine sees the correct state, even on its first run.
Future<bool> configureOfflineUpdates(
  SharedPreferences store,
  bool enabled,
  Future<bool> Function(bool) register,
) async {
  final previous = store.getBool(_autoKey) ?? false;
  try {
    if (await store.setBool(_autoKey, enabled) && await register(enabled)) {
      return true;
    }
  } catch (_) {
    // A failed scheduler call must not leave a misleading enabled switch.
  }
  await store.setBool(_autoKey, previous);
  return false;
}

class _Downloads extends StatefulWidget {
  const _Downloads(this.prefs, this.owner);
  final SharedPreferences prefs;
  final _GreenWayState owner;
  @override
  State<_Downloads> createState() => _DownloadsState();
}

class _DownloadsState extends State<_Downloads> with WidgetsBindingObserver {
  SharedPreferences get prefs => widget.prefs;
  late final targets = _plan(prefs);
  late int days = prefs.getInt('offlineDays') ?? 1;
  bool busy = false;
  String? status;
  bool get auto => prefs.getBool(_autoKey) ?? false;
  Map<String, Json?> get entries => {
    for (final key in prefs.getKeys().where(
      (k) => k.startsWith(_schedulePrefix),
    ))
      key: _unpackSchedule(prefs, key),
  };
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    reload();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !busy) reload();
  }

  Future<void> reload() async {
    await prefs.reload();
    if (mounted) setState(() => status = null);
  }

  Future<void> persist() async {
    setState(() {
      status = null;
    });
    await prefs.setStringList(_planKey, targets.map(jsonEncode).toList());
    await prefs.setInt('offlineDays', days);
    await prefs.remove(_reportKey);
  }

  Future<void> add(int mode) async {
    final system = _officialSystems[mode];
    final row = await _pickTransit(context, widget.owner.directories, system);
    if (!mounted || row == null) return;
    if (targets.any((r) => r['system'] == system && r['id'] == row['id'])) {
      return;
    }
    targets.add({
      'system': system,
      'id': row['id'],
      'label': '${_officialModes[mode]} · ${_directoryLabel(row)}',
    });
    await persist();
  }

  Future<void> run() async {
    setState(() {
      busy = true;
      status = '準備下載';
    });
    final store = prefs;
    final query = widget.owner.widget.query;
    final locked =
        !Platform.isAndroid || await _nativeJourney('offlineAcquire');
    try {
      if (!locked) {
        status = '背景更新中，請稍後重試';
        return;
      }
      await store.reload();
      status = await downloadPack(
        store,
        query,
        _wallNow(),
        progress: (i, n) {
          if (mounted) setState(() => status = '下載中 $i/$n');
        },
      );
    } catch (_) {
      status = '更新失敗，已保留原班表';
    } finally {
      if (locked && Platform.isAndroid) await _nativeJourney('offlineRelease');
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> toggle(bool enabled) async {
    setState(() => busy = true);
    final store = prefs;
    final ok = await configureOfflineUpdates(
      store,
      enabled,
      (value) => _nativeJourney('offlineAuto', {'enabled': value}),
    );
    if (mounted) {
      setState(() {
        busy = false;
        status = ok ? null : '無法變更背景排程';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final entries = this.entries;
    final today = DateTime.now()
        .toUtc()
        .add(const Duration(hours: 8))
        .toIso8601String()
        .split('T')
        .first;
    return Scaffold(
      appBar: AppBar(title: const Text('已下載班表')),
      body: SafeArea(
        child: ListView(
          children: [
            const _InfoStrip('離線班表僅列指定日期的表定時間，不含即時異動。重新下載相同班表即可更新。'),
            ExpansionTile(
              title: Text('整批下載 · ${targets.length} 站線'),
              subtitle: Text(auto ? '自動更新已開啟' : '選擇站點或公車路線'),
              children: [
                const Text('最多 6 站線，依星期查詢，國定假日請另下載假日版。臺鐵午夜換日，其餘 04:00 換日。'),
                for (final t in targets)
                  ListTile(
                    title: Text(t['label']),
                    trailing: IconButton(
                      tooltip: '移出整批清單',
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: busy || (auto && targets.length == 1)
                          ? null
                          : () {
                              targets.remove(t);
                              persist();
                            },
                    ),
                  ),
                PopupMenuButton<int>(
                  enabled: !busy && targets.length < 6,
                  onSelected: add,
                  itemBuilder: (_) => [
                    for (final (i, name) in _officialModes.indexed)
                      PopupMenuItem(value: i, child: Text(name)),
                  ],
                  child: const ListTile(
                    leading: Icon(Icons.add),
                    title: Text('新增站點或路線'),
                  ),
                ),
                ListTile(
                  title: const Text('下載範圍'),
                  trailing: DropdownButton<int>(
                    value: days,
                    items: const [
                      DropdownMenuItem(value: 1, child: Text('當日')),
                      DropdownMenuItem(value: 2, child: Text('當日與次日')),
                    ],
                    onChanged: busy
                        ? null
                        : (n) {
                            days = n!;
                            persist();
                          },
                  ),
                ),
                if (Platform.isAndroid)
                  SwitchListTile(
                    title: const Text('自動更新'),
                    subtitle: const Text(
                      '有網路時約每 12 小時更新，可能使用行動數據。移除下載後仍會補回，請先移出清單。',
                    ),
                    value: auto,
                    onChanged: busy || targets.isEmpty ? null : toggle,
                  ),
                FilledButton.icon(
                  onPressed: busy || targets.isEmpty ? null : run,
                  icon: const Icon(Icons.download),
                  label: const Text('立即整批下載'),
                ),
              ],
            ),
            if (status ?? prefs.getString(_reportKey) case final String message)
              ListTile(subtitle: Text(message)),
            if (entries.isEmpty) const ListTile(title: Text('尚未下載班表')),
            for (final e in entries.entries)
              ListTile(
                title: Text(e.value?['label'] ?? '資料損毀，請重新下載'),
                subtitle: e.value == null
                    ? null
                    : Text(
                        [
                          e.value!['date'],
                          if ((e.value!['date'] as String).compareTo(
                                e.key.startsWith('${_schedulePrefix}TRA/')
                                    ? today
                                    : _ymd(operatingDay(_wallNow())),
                              ) <
                              0)
                            '已過期',
                          if (e.value!['holiday'] == true) '假日',
                          "${e.value!['rows'].length} 筆",
                        ].join(' · '),
                      ),
                trailing: IconButton(
                  tooltip: '移除下載',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: busy
                      ? null
                      : () async {
                          if (await widget.prefs.remove(e.key) && mounted) {
                            setState(() {});
                          }
                        },
                ),
                onTap: e.value == null
                    ? null
                    : () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => _DownloadedSchedule(e.value!, e.key),
                        ),
                      ),
              ),
          ],
        ),
      ),
    );
  }
}

int? _scheduleStart(Json row, bool train) => timetableMinute(
  row['time'],
  train: train,
  offset: row['dayOffset'] == 1 ? 1 : 0,
);

String offlineRange(Iterable<Json> rows, {required bool train}) {
  int? first, last;
  var interval = false;
  for (final row in rows) {
    if (row['suspended'] == true) continue;
    final start = _scheduleStart(row, train);
    if (start == null) continue;
    final end = timetableMinute(row['end'], train: train);
    if (end != null || row['minMinutes'] != null) interval = true;
    final until = end == null
        ? start
        : end < start
        ? end + 1440
        : end;
    if (first == null || start < first) first = start;
    if (last == null || until > last) last = until;
  }
  if (first == null || last == null) return '沒有可用的表定班次';
  if (interval) {
    return '服務時段 ${serviceClock(first)}–${serviceClock(last)} · 非確切發車時間';
  }
  return '首班 ${serviceClock(first)} · 末班 ${serviceClock(last)}';
}

class _DownloadedSchedule extends StatefulWidget {
  const _DownloadedSchedule(this.data, this.cacheKey);
  final Json data;
  final String cacheKey;

  @override
  State<_DownloadedSchedule> createState() => _DownloadedScheduleState();
}

class _DownloadedScheduleState extends State<_DownloadedSchedule> {
  late final parts = widget.cacheKey.split('/');
  late final train = parts[1] == 'TRA';
  late final station = Uri.decodeComponent(parts[2]);
  late final data = widget.data;
  late final all = (data['rows'] as List).cast<Json>().toList()
    ..sort(
      (a, b) => (_scheduleStart(a, train) ?? 9999).compareTo(
        _scheduleStart(b, train) ?? 9999,
      ),
    );
  String? filter;
  String group(Json row) => [
    if (train) ?railDirection(station, row),
    if (row['destination'] is String && row['destination'] != '')
      row['destination'],
  ].join(' · ');

  @override
  Widget build(BuildContext context) {
    final directions = all.map(group).where((s) => s.isNotEmpty).toSet();
    final rows = filter == null
        ? all
        : all.where((r) => group(r) == filter).toList();
    final day = _wallNow();
    final expired =
        (data['date'] as String).compareTo(
          _ymd(train ? day : operatingDay(day)),
        ) <
        0;
    final stamp = DateTime.tryParse(
      data['savedAt'] ?? '',
    )?.toUtc().add(const Duration(hours: 8));
    return Scaffold(
      appBar: AppBar(title: Text(data['label'] ?? '已下載班表')),
      body: SafeArea(
        child: Column(
          children: [
            _InfoStrip(
              "離線 · ${data['date']}${data['holiday'] == true ? ' 假日' : ''}${expired ? ' · 已過期' : ''} · 表定班次，不含即時異動"
              "${stamp == null ? '' : '\n更新於 ${_ymd(stamp)} ${_clockText(stamp.hour * 60 + stamp.minute)}（臺灣）'}",
            ),
            if (directions.length > 1)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: DropdownButton<String>(
                  isExpanded: true,
                  value: filter ?? '',
                  items: [
                    const DropdownMenuItem(value: '', child: Text('全部方向')),
                    for (final name in directions)
                      DropdownMenuItem(
                        value: name,
                        child: Text(name, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => setState(() => filter = v == '' ? null : v),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                '${filter == null && directions.length > 1 ? "全站 · " : ""}${offlineRange(rows, train: train)}',
              ),
            ),
            Expanded(
              child: ListView.builder(
                key: ValueKey(filter),
                itemCount: rows.length,
                itemBuilder: (_, i) {
                  final row = rows[i];
                  return ListTile(
                    title: Text(
                      "${row['time']}${row['end'] == null ? '' : '–${row['end']}'}  ${row['service'] ?? ''}",
                    ),
                    subtitle: Text(
                      [
                        if ((_scheduleStart(row, train) ?? 0) >= 1440) '次日發車',
                        if (group(row).isNotEmpty) group(row),
                        if (row['minMinutes'] != null)
                          "每 ${row['minMinutes']}–${row['maxMinutes'] ?? row['minMinutes']} 分",
                        if (row['suspended'] == true) '停駛',
                        if (row['note'] != null) row['note'],
                      ].join(' · '),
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
