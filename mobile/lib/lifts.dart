part of 'main.dart';

const _noticesId = '649c44eb-60b5-4746-a353-cbdc6651fc09';
const _schedulePage =
    'https://data.taipei/dataset/detail?id=4f8b6fcd-5508-48fd-9b2f-98308ad1b0c4';
const _incidentPage =
    'https://data.taipei/dataset/detail?id=d884a9c6-f86c-4854-8da7-e6516ddbe612';
final _exits = {for (final n in metroStations.keys) n: metroExits(n)};
String _station(String s) => s
    .replaceAll('臺', '台')
    .replaceAll('／', '/')
    .replaceAll(' ', '')
    .replaceAll('褔', '福')
    .replaceAll('（', '(')
    .replaceAll('）', ')');
String? liftMonthId(String html, DateTime today) {
  for (final m in RegExp(
    r'rid=([a-f0-9-]{36})[^>]{0,300}?(\d{3})年(\d{1,2})月',
  ).allMatches(html)) {
    if (int.parse(m[2]!) + 1911 == today.year &&
        int.parse(m[3]!) == today.month) {
      return m[1];
    }
  }
  return null;
}

class LiftReport {
  final blocked = <String>{};
  final notices = <String>[];
  final maintenance = <String>[];
  bool uncertain = false;
}

LiftReport liftReport(
  String station,
  List<Json> incidents,
  List<Json> plans,
  DateTime day,
) {
  final report = LiftReport();
  final exits = _exits[station] ?? [];
  final seen = <String>{};
  final sorted =
      incidents.where((row) => metroName(row['車站'] ?? '') == station).toList()
        ..sort((a, b) => '${b['日期時間']}'.compareTo('${a['日期時間']}'));
  for (final row in sorted) {
    final msg = _station(row['說明'] ?? '').toUpperCase();
    if (!msg.contains('電梯')) continue;
    final matches = exits
        .where(
          (e) => RegExp('出口$e(?![0-9A-Z])|(?<![0-9A-Z])$e號?出口').hasMatch(msg),
        )
        .toList();
    final repaired =
        RegExp('已修復|修復完成|已恢復').hasMatch(msg) && !msg.contains('預計');
    final stopped = RegExp('暫停|停機|停用|故障|異常|檢修|維修|停止服務').hasMatch(msg);
    report.notices.add("${row['日期時間']} · ${row['說明']}");
    if (!repaired && matches.isEmpty) report.uncertain = true;
    for (final e in matches) {
      if (!seen.add(e) || repaired) continue;
      if (stopped) {
        report.blocked.add(e);
      } else {
        report.uncertain = true;
      }
    }
  }
  final today = (day.year - 1911) * 10000 + day.month * 100 + day.day;
  for (final row in plans) {
    final n = _station(row['車站'] ?? '');
    if (!n.contains('($station)') && !n.contains('($station站)')) continue;
    final date = int.tryParse('${row['民國年月日']}');
    if (date == null || date < today) continue;
    final position = row['電梯位置'] ?? '';
    report.maintenance.add(
      "${date ~/ 100 % 100}/${date % 100} · $position · ${row['保養時段']}",
    );
    if (date != today) continue;
    final number = RegExp(
      r'EX0*(M?\d+[A-Z]?)',
    ).firstMatch(position.toUpperCase())?[1];
    final e = station == '台北車站' && number != null && !number.startsWith('M')
        ? 'M$number'
        : number;
    if (e != null && exits.contains(e)) {
      report.blocked.add(e);
    } else {
      report.uncertain = true;
    }
  }
  report.maintenance.sort();
  return report;
}

Future<String> _liftGet(Uri uri) async {
  if (!liveEnabled) throw const FormatException('離線模式無即時電梯資料');
  final c = HttpClient()..connectionTimeout = const Duration(seconds: 6);
  try {
    final res = await (await c.getUrl(
      uri,
    )).close().timeout(const Duration(seconds: 9));
    if (res.statusCode != 200) throw const FormatException();
    return await utf8.decoder
        .bind(res)
        .join()
        .timeout(const Duration(seconds: 9));
  } finally {
    c.close(force: true);
  }
}

Future<List<Json>> _liftRows(String id) async {
  final result = jsonDecode(
    await _liftGet(
      Uri.https('data.taipei', '/api/v1/dataset/$id', {
        'scope': 'resourceAquire',
        'limit': '1000',
      }),
    ),
  )['result'];
  final rows = (result['results'] as List).cast<Json>();
  if (rows.length != result['count'] ||
      rows.any(
        (e) =>
            e['車站'] is! String ||
            e[id == _noticesId ? '說明' : '電梯位置'] is! String,
      )) {
    throw const FormatException();
  }
  return rows;
}

Future<String> _updateLiftReports(Map<String, LiftReport> reports) async {
  final day = DateTime.now().toUtc().add(const Duration(hours: 8));
  List<Json>? notices, plans;
  try {
    notices = await _liftRows(_noticesId);
  } catch (_) {}
  try {
    final id = liftMonthId(await _liftGet(Uri.parse(_schedulePage)), day);
    if (id != null) plans = await _liftRows(id);
  } catch (_) {}
  final incomplete = notices == null || plans == null;
  final previous = Map.of(reports);
  reports.clear();
  for (final n in _names) {
    final r = liftReport(n, notices ?? [], plans ?? [], day);
    if (incomplete && previous.containsKey(n)) {
      r.blocked.addAll(previous[n]!.blocked);
      r.uncertain = r.uncertain || previous[n]!.uncertain;
    }
    if (r.uncertain || r.blocked.isNotEmpty) reports[n] = r;
  }
  return '${day.toIso8601String().substring(5, 16).replaceAll("T", " ")} · ${notices == null ? "公告未知" : "已查公告"} · ${plans == null ? "保養未知" : "已查今日保養"}${incomplete && previous.isNotEmpty ? "，保留前次排除" : ""}\n異常或位置不明時避開該站轉乘。部分出口停用請查看車站。';
}

class _LiftPanel extends StatefulWidget {
  const _LiftPanel({required this.station, this.initial});
  final LiftReport? initial;
  final String station;
  @override
  State<_LiftPanel> createState() => _LiftPanelState();
}

class _LiftPanelState extends State<_LiftPanel> {
  final manual = <String>{};
  late LiftReport? report = widget.initial;
  bool busy = false;
  late String status = widget.initial == null
      ? '尚未查詢 · 可點選現場停用的出口'
      : '沿用改道查詢結果 · 請再確認現場狀態';
  Future<void> refresh() async {
    setState(() => busy = true);
    final day = DateTime.now().toUtc().add(const Duration(hours: 8));
    List<Json>? incidents, plans;
    try {
      incidents = await _liftRows(_noticesId);
    } catch (_) {}
    try {
      final id = liftMonthId(await _liftGet(Uri.parse(_schedulePage)), day);
      if (id != null) plans = await _liftRows(id);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      report = liftReport(widget.station, incidents ?? [], plans ?? [], day);
      final time = day.toIso8601String().substring(5, 16).replaceAll('T', ' ');
      status =
          '查詢 $time · ${[if (incidents == null) '異常公告無法取得' else if (report!.notices.isEmpty) '未見本站公告', if (plans == null) '本月維修表無法取得' else if (report!.maintenance.isEmpty) '本月無後續預排', '公告不代表即時運轉狀態'].join(' · ')}';
      busy = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final stops = {...manual, ...?report?.blocked};
    final choices = _exits[widget.station]!;
    final alternatives = choices.where((e) => !stops.contains(e)).toList();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          OutlinedButton.icon(
            onPressed: busy ? null : refresh,
            icon: const Icon(Icons.sync),
            label: const Text('查詢停機與維修'),
          ),
          if (busy) const LinearProgressIndicator(),
          _InfoStrip(status, icon: Icons.elevator_outlined),
          for (final s in report?.notices ?? <String>[]) Text(s),
          if (report?.maintenance.isNotEmpty == true)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('本月預排保養'),
              children: [for (final s in report!.maintenance) Text(s)],
            ),
          Wrap(
            spacing: 8,
            children: [
              for (final e in choices)
                FilterChip(
                  label: Text('排除 $e 出口'),
                  selected: stops.contains(e),
                  onSelected: report?.blocked.contains(e) == true
                      ? null
                      : (v) => setState(() {
                          if (v) {
                            manual.add(e);
                          } else {
                            manual.remove(e);
                          }
                        }),
                ),
            ],
          ),
          if (stops.isNotEmpty)
            Text('排除 ${stops.join('、')} · 含現場選擇、停機公告或今日預排保養'),
          if (report?.uncertain == true || alternatives.isEmpty)
            const _InfoStrip('無法確認完整電梯動線，請洽站務人員協助。', icon: Icons.warning_amber)
          else if (stops.isNotEmpty)
            Text(
              '替代出口候選 · ${alternatives.join('、')}，請先確認電梯與月臺連通。',
              style: TextStyle(
                color: Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
          if (report != null)
            Wrap(
              children: [
                TextButton(
                  onPressed: () => _link(context, Uri.parse(_incidentPage)),
                  child: const Text('北捷異常公告'),
                ),
                TextButton(
                  onPressed: () => _link(context, Uri.parse(_schedulePage)),
                  child: const Text('預排資料來源'),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
