part of 'main.dart';

String _clockText(int m) =>
    '${(m ~/ 60).toString().padLeft(2, "0")}:${(m % 60).toString().padLeft(2, "0")}';
int _minute(TimeOfDay t) => t.hour * 60 + t.minute;
Future<int?> _chooseTime(BuildContext context, int initial) async {
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: initial ~/ 60, minute: initial % 60),
    builder: (ctx, child) => MediaQuery(
      data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
      child: child!,
    ),
  );
  return time == null ? null : _minute(time);
}

// Post-midnight departures belong to the service day that began at 04:00.
int serviceMinutes(int departure, int now) =>
    (departure - 240) % 1440 - (now - 240) % 1440;
String passSummary(int price, int daily, int days, int paid) {
  final balance = paid - price;
  return '預估單買 ${daily * days} 元 · ${daily * days >= price ? "月票省" : "單買省"} ${(daily * days - price).abs()} 元\n${daily > 0 ? "搭滿 ${(price / daily).ceil()} 天回本" : "請填每日車資"}\n${balance >= 0 ? "已回本 · 已省 $balance 元" : "距回本還差 ${-balance} 元"}';
}

enum CommuteSection {
  time('設定上班時間', Icons.schedule),
  pass('TPASS 月票試算', Icons.confirmation_number_outlined),
  schedule('離線時刻表與末班車', Icons.nights_stay_outlined);

  const CommuteSection(this.label, this.icon);
  final String label;
  final IconData icon;
}

class CommuteTools extends StatefulWidget {
  const CommuteTools({super.key, this.prefs, this.section});
  final CommuteSection? section;
  final SharedPreferences? prefs;
  @override
  State<CommuteTools> createState() => _CommuteToolsState();
}

class _CommuteToolsState extends State<CommuteTools> {
  late int? work = widget.prefs?.getInt('workTime');
  late final fares = [
    for (final (i, value) in [1200, 80, 20, 0].indexed)
      TextEditingController(
        text: '${widget.prefs?.getInt("tpass$i") ?? value}',
      ),
  ];
  late final entries = [
    for (final row in widget.prefs?.getStringList('myTimetable') ?? <String>[])
      jsonDecode(row) as Json,
  ];
  late final Timer timer;
  static const channel = MethodChannel('greenway/ride');
  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 15), (_) => setState(() {}));
  }

  @override
  void dispose() {
    timer.cancel();
    for (final c in fares) {
      c.dispose();
    }
    super.dispose();
  }

  void save() {
    widget.prefs?.setStringList(
      'myTimetable',
      entries.map(jsonEncode).toList(),
    );
    setState(() {});
  }

  Future<void> edit([Json? row]) async {
    var first = row?['first'] as int? ?? 360, last = row?['last'] as int? ?? 0;
    String title = row?['title'] ?? '';
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('自訂離線時刻表'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  initialValue: title,
                  maxLength: 48,
                  decoration: const InputDecoration(labelText: '站名、方向與適用日'),
                  onChanged: (v) => update(() => title = v.trim()),
                ),
                for (final start in [true, false])
                  ListTile(
                    title: Text(start ? '首班' : '末班'),
                    trailing: Text(_clockText(start ? first : last)),
                    onTap: () async {
                      final n = await _chooseTime(
                        context,
                        start ? first : last,
                      );
                      if (context.mounted && n != null) {
                        update(() {
                          if (start) {
                            first = n;
                          } else {
                            last = n;
                          }
                        });
                      }
                    },
                  ),
                const Text('臺灣時間，每日 04:00 換日。請自行核對適用日期。'),
                if (serviceMinutes(last, first) <= 0) const Text('末班時間須晚於首班'),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: title.isEmpty || serviceMinutes(last, first) <= 0
                  ? null
                  : () => Navigator.pop(ctx, true),
              child: const Text('儲存'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || yes != true) return;
    final data = {
      'title': title,
      'first': first,
      'last': last,
      'date': DateTime.now().toIso8601String().substring(0, 10),
    };
    if (row == null) {
      entries.add(data);
    } else {
      row.addAll(data);
    }
    save();
  }

  Future<void> widgetAction(String method) async {
    try {
      if (Platform.isAndroid &&
          await channel.invokeMethod<bool>(method, work) == true) {
        return;
      }
    } catch (_) {}
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('請從 Android 桌面的小工具清單加入 GreenWay。')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now().toUtc().add(const Duration(hours: 8));
    final values = fares.map((c) => int.tryParse(c.text) ?? -1).toList();
    return Scaffold(
      appBar: AppBar(title: Text(widget.section?.label ?? '通勤工具')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (widget.section == null ||
                widget.section == CommuteSection.time) ...[
              Card(
                elevation: 0,
                child: ListTile(
                  leading: const Icon(Icons.alarm, color: teal),
                  title: const Text('上班時間'),
                  trailing: Text(work == null ? '尚未設定' : _clockText(work!)),
                  onTap: () async {
                    final n = await _chooseTime(context, work ?? 540);
                    if (n == null || !mounted) return;
                    setState(() => work = n);
                    widget.prefs?.setInt('workTime', n);
                    if (Platform.isAndroid) await widgetAction('workWidget');
                  },
                ),
              ),
              if (Platform.isAndroid)
                TextButton.icon(
                  onPressed: () => widgetAction('pinWidget'),
                  icon: const Icon(Icons.widgets),
                  label: const Text('加入桌面小工具 · 顯示上班時間'),
                ),
            ],
            if (widget.section == CommuteSection.pass &&
                values.every((v) => v >= 0) &&
                values[0] > 0 &&
                values[2] <= 31)
              _PageHero(
                'NT\$ ${(values[1] * values[2] - values[0]).abs()}',
                values[1] * values[2] >= values[0]
                    ? '照你的通勤，每月使用月票可省'
                    : '照你的通勤，每月單買車票可省',
              ),
            if (widget.section == null || widget.section == CommuteSection.pass)
              Card(
                elevation: 0,
                child: ExpansionTile(
                  initiallyExpanded: true,
                  title: const Text('TPASS 月票試算'),
                  subtitle: const Text('請填入同一票期可抵用的車資'),
                  childrenPadding: const EdgeInsets.all(16),
                  children: [
                    for (int i = 0; i < 4; i++)
                      TextField(
                        controller: fares[i],
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(6),
                        ],
                        decoration: InputDecoration(
                          labelText: ['月票價格', '每日來回車資', '預計通勤天數', '已搭乘等值車資'][i],
                        ),
                        onChanged: (v) {
                          setState(() {});
                          if (v.isNotEmpty) {
                            widget.prefs?.setInt('tpass$i', int.parse(v));
                          }
                        },
                      ),
                    const SizedBox(height: 12),
                    _InfoStrip(
                      values.any((v) => v < 0) ||
                              values[0] == 0 ||
                              values[2] > 31
                          ? '請確認價格、車資與天數（0–31）'
                          : passSummary(
                              values[0],
                              values[1],
                              values[2],
                              values[3],
                            ),
                      icon: Icons.confirmation_number_outlined,
                    ),
                  ],
                ),
              ),
            if (widget.section == null ||
                widget.section == CommuteSection.schedule) ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('離線時刻表'),
                subtitle: Text('已存 ${entries.length} 筆 · 自行輸入，非即時班次'),
                trailing: IconButton(
                  tooltip: '新增時刻表',
                  icon: const Icon(Icons.add_circle, color: teal),
                  onPressed: () => edit(),
                ),
              ),
              for (final row in entries) timetable(row, now),
              const Text('末班倒數以臺灣時間計算，每日 04:00 換日。假日或臨時異動請核對營運公告。'),
              const Divider(),
              const Text('夜間公車 · 點選前往大臺北公車確認班次'),
              for (final bus in [
                ('212夜', '舊莊 ↔ 青年公園', 'rid=16132'),
                ('265夜', '土城 ↔ 行政院', 'gb=1&routeid=0100026540'),
              ])
                ListTile(
                  leading: const Icon(Icons.nightlight, color: blue),
                  title: Text(bus.$1),
                  subtitle: Text(bus.$2),
                  trailing: const Icon(Icons.open_in_new),
                  onTap: () => _link(
                    context,
                    Uri.parse(
                      'https://ebus.gov.taipei/EBus/VsSimpleMap?${bus.$3}',
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget timetable(Json row, DateTime now) {
    final left = serviceMinutes(row['last'], now.hour * 60 + now.minute);
    return Card(
      elevation: 0,
      child: ListTile(
        title: Text(row['title']),
        subtitle: Text(
          '首班 ${_clockText(row["first"])} · 末班 ${_clockText(row["last"])}\n${left < 0
              ? "已錯過末班車，請查夜間公車"
              : left == 0
              ? "末班發車時間已到"
              : "距末班 $left 分"}\n${row["date"]} 更新 · 點選編輯',
        ),
        onTap: () => edit(row),
        trailing: IconButton(
          tooltip: '刪除時刻表',
          icon: const Icon(Icons.delete_outline),
          onPressed: () {
            final i = entries.indexOf(row);
            entries.remove(row);
            save();
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: const Text('已刪除時刻表'),
                action: SnackBarAction(
                  label: '復原',
                  onPressed: () {
                    if (mounted) {
                      entries.insert(i.clamp(0, entries.length), row);
                      save();
                    }
                  },
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
