part of 'main.dart';

String _clockText(int m) =>
    '${(m ~/ 60).toString().padLeft(2, "0")}:${(m % 60).toString().padLeft(2, "0")}';
Future<int?> _chooseTime(
  BuildContext context,
  int initial, {
  bool arrival = false,
  SharedPreferences? prefs,
}) {
  var choice = initial;
  final days = _defaultDays(prefs);
  var leave = prefs?.getBool('defaultLeaveReminder') ?? true;
  var reserve = prefs?.getInt('relayReserve') ?? 2;
  var editing = !arrival;
  return showModalBottomSheet<int>(
    context: context,
    barrierColor: const Color(0x800d2a2f),
    useSafeArea: true,
    isScrollControlled: true,
    clipBehavior: Clip.antiAlias,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, update) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ColoredBox(
                color: Theme.of(ctx).appBarTheme.backgroundColor ?? teal,
                child: ListTile(
                  textColor: Colors.white,
                  title: Text(
                    arrival ? '行程設定' : '選擇時間',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 19,
                      color: Colors.white,
                    ),
                  ),

                  trailing: TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text(
                      '取消',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ),
              ),
              if (arrival)
                const Padding(
                  padding: EdgeInsets.all(14),
                  child: _SectionBand('目標抵達時間'),
                ),
              if (arrival)
                Card(
                  margin: const EdgeInsets.symmetric(horizontal: 14),
                  child: ListTile(
                    title: Text(
                      _clockText(choice),
                      style: const TextStyle(
                        fontSize: 22,
                        fontFeatures: [FontFeature.tabularFigures()],
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    trailing: const Icon(Icons.schedule),
                    onTap: () => update(() => editing = !editing),
                  ),
                ),
              if (editing)
                CupertinoTimerPicker(
                  mode: CupertinoTimerPickerMode.hm,
                  initialTimerDuration: Duration(minutes: initial),
                  onTimerDurationChanged: (d) =>
                      update(() => choice = d.inMinutes),
                ),
              if (arrival && prefs != null)
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _SectionBand('重複日期 · 新釘選行程'),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: _weekPicker(
                            Theme.of(ctx).colorScheme,
                            days,
                            update,
                          ),
                        ),
                      ),
                      if (days.isEmpty) const Text('請選擇至少一天'),
                      const _SectionBand('首段公車提前多久到站'),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Wrap(
                            spacing: 6,
                            children: [
                              for (final n in {0, 3, 10, reserve})
                                ChoiceChip(
                                  showCheckmark: false,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                  labelPadding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                  ),
                                  selectedColor: Theme.of(
                                    ctx,
                                  ).colorScheme.primary,
                                  labelStyle: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: reserve == n
                                        ? Theme.of(ctx).colorScheme.onPrimary
                                        : Theme.of(ctx).colorScheme.onSurface,
                                  ),
                                  shape: const StadiumBorder(),
                                  label: Text(n == 0 ? '剛好' : '提前 $n 分'),
                                  selected: reserve == n,
                                  onSelected: (_) => update(() => reserve = n),
                                ),
                              ActionChip(
                                shape: const StadiumBorder(),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                labelPadding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                ),
                                label: const Text('自訂'),
                                onPressed: () async {
                                  final n = await _chooseOption(ctx, '額外預留時間', [
                                    for (int i = 0; i <= 10; i++) '$i 分',
                                  ], reserve);
                                  if (n != null && ctx.mounted) {
                                    update(() => reserve = n);
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      const _InfoStrip(
                        '依班次與步行時間推算出門時間。釘選行程後才會排程，已釘選的設定不變。',
                        icon: Icons.alt_route,
                      ),
                      Card(
                        child: SwitchListTile(
                          title: const Text('出門提醒'),
                          subtitle: const Text('新釘選行程出門前 5 分鐘通知'),
                          value: leave,
                          onChanged: (v) => update(() => leave = v),
                        ),
                      ),
                    ],
                  ),
                ),
              Padding(
                padding: arrival
                    ? const EdgeInsets.fromLTRB(16, 10, 16, 6)
                    : const EdgeInsets.all(14),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: arrival
                        ? FilledButton.styleFrom(minimumSize: const Size(0, 50))
                        : null,
                    onPressed: days.isEmpty
                        ? null
                        : () {
                            if (arrival && prefs != null) {
                              prefs.setStringList(
                                'pinDays',
                                days.map((d) => '$d').toList(),
                              );
                              prefs.setBool('defaultLeaveReminder', leave);
                              prefs.setInt('relayReserve', reserve);
                            }
                            Navigator.pop(ctx, choice);
                          },
                    child: const Text('儲存'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

// Post-midnight departures belong to the service day that began at 04:00.
int serviceMinutes(int departure, int now) =>
    (departure - 240) % 1440 - (now - 240) % 1440;
String passSummary(int price, int daily, int days, int paid) {
  final balance = paid - price;
  return '預估單買 ${daily * days} 元 · ${daily * days >= price ? "月票省" : "單買省"} ${(daily * days - price).abs()} 元\n${daily > 0 ? "搭滿 ${(price / daily).ceil()} 天回本" : "請填每日車資"}\n${balance >= 0 ? "已回本 · 已省 $balance 元" : "距回本還差 ${-balance} 元"}';
}

List<Json> _personalTimes(SharedPreferences? prefs) {
  final times = <Json>[];
  for (final raw in prefs?.getStringList('myTimetable') ?? <String>[]) {
    try {
      final row = jsonDecode(raw);
      if (row is Json &&
          row['title'] is String &&
          row['first'] is int &&
          row['last'] is int &&
          (row['last'] as int) >= 0 &&
          (row['last'] as int) < 1440 &&
          (row['first'] as int) >= 0 &&
          (row['first'] as int) < 1440) {
        times.add(row);
      }
    } on FormatException {
      // A broken entry must not hide the remaining departures.
    }
  }
  return times;
}

String? returnCountdown(SharedPreferences? prefs, DateTime wall) {
  final now = wall.hour * 60 + wall.minute;
  if (now >= 240 && now < 1350) return null;
  final rows = _personalTimes(prefs);
  if (rows.isEmpty) return null;
  int left(Json row) => serviceMinutes(row['last'], now);
  rows.sort((a, b) => left(a).compareTo(left(b)));
  final row = rows.where((r) => left(r) >= 0).firstOrNull ?? rows.last;
  final minutes = left(row);
  final status = minutes < 0
      ? '已過末班 · 查替代路線'
      : minutes == 0
      ? '本分鐘發車'
      : '還有 $minutes 分鐘';
  return "${row['title']} · ${_clockText(row['last'])} · $status";
}

class _ReturnNotice extends StatefulWidget {
  const _ReturnNotice(this.owner);
  final _GreenWayState owner;
  @override
  State<_ReturnNotice> createState() => _ReturnNoticeState();
}

class _ReturnNoticeState extends State<_ReturnNotice>
    with WidgetsBindingObserver {
  Timer? timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      setState(() {});
    } else {
      timer?.cancel();
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    timer?.cancel();
    final owner = widget.owner;
    final prefs = owner.widget.prefs;
    if (prefs == null || (prefs.getStringList('myTimetable') ?? []).isEmpty) {
      return const SizedBox.shrink();
    }
    final wall = _wallNow();
    final notice = returnCountdown(prefs, wall);
    final next =
        notice == null && wall.hour >= 4 && wall.hour * 60 + wall.minute < 1350
        ? DateTime.utc(wall.year, wall.month, wall.day, 22, 30)
        : DateTime.utc(
            wall.year,
            wall.month,
            wall.day,
            wall.hour,
            wall.minute + 1,
          );
    timer = Timer(next.difference(wall), () => setState(() {}));
    if (notice == null) return const SizedBox.shrink();
    return Card(
      child: ListTile(
        leading: const Icon(Icons.nights_stay_outlined),
        title: const Text('末班倒數 · 自訂末班'),
        subtitle: Text(notice),
        trailing: const Icon(Icons.chevron_right),
        onTap: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => CommuteTools(
                prefs: prefs,
                section: CommuteSection.schedule,
                nightServices: owner.nightServices,
              ),
            ),
          );
          if (mounted) setState(() {});
        },
      ),
    );
  }
}

enum CommuteSection {
  time('設定目標抵達時間', Icons.schedule),
  pass('TPASS 月票試算', Icons.confirmation_number_outlined),
  schedule('離線時刻表與末班車', Icons.nights_stay_outlined);

  const CommuteSection(this.label, this.icon);
  final String label;
  final IconData icon;
}

const _initialMargin = 10;
const _lastMargins = [0, 1, 3, 5, 10];

int lastServiceMargin(SharedPreferences prefs) {
  if (prefs.getBool('lastCushion') == false) return 0;
  final minutes = prefs.getInt('lastMarginMinutes');
  if (minutes != null) return _lastMargins.contains(minutes) ? minutes : 1;
  // The original switch had no minute value. Preserve the user's old window.
  if (prefs.containsKey('lastCushion') ||
      _personalTimes(prefs).any((entry) => entry['lead'] != null)) {
    return 1;
  }
  return _initialMargin;
}

Future<void> rememberLastMargin(SharedPreferences prefs) async {
  if (prefs.containsKey('lastMarginMinutes')) return;
  final margin = lastServiceMargin(prefs);
  if (margin > 0) await prefs.setInt('lastMarginMinutes', margin);
}

class LastAlertAccess extends StatelessWidget {
  const LastAlertAccess({
    super.key,
    required this.exact,
    required this.notifications,
    required this.open,
  });
  final bool exact;
  final bool notifications;
  final VoidCallback open;

  @override
  Widget build(BuildContext context) {
    final ready = notifications && exact;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              ready
                  ? '末班提醒已使用精準鬧鐘'
                  : notifications
                  ? '末班提醒使用一般鬧鐘'
                  : '末班提醒無法顯示',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              '通知${notifications ? "已允許" : "已關閉"}  ·  精準鬧鐘${exact ? "已允許" : "未允許"}',
            ),
            if (!ready) ...[
              const SizedBox(height: 8),
              Text(
                notifications
                    ? '深度休眠可能晚數分鐘，甚至錯過末班車。請在系統的「鬧鐘與提醒」允許搭搭虎設定精準鬧鐘。返回後會自動檢查並重排。'
                    : '請開啟搭搭虎通知，並允許「轉乘與下車提醒」通知類別。返回後會重新檢查。',
              ),
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                onPressed: open,
                icon: const Icon(Icons.open_in_new),
                label: Text(notifications ? '設定精準鬧鐘' : '開啟通知設定'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class CommuteTools extends StatefulWidget {
  const CommuteTools({super.key, this.prefs, this.section, this.nightServices});
  final Widget Function(bool missed)? nightServices;
  final CommuteSection? section;
  final SharedPreferences? prefs;
  @override
  State<CommuteTools> createState() => _CommuteToolsState();
}

String _fareText(int value) => value.toString().replaceAllMapped(
  RegExp(r'([0-9])(?=([0-9]{3})+$)'),
  (match) => '${match[1]},',
);

class _CommuteToolsState extends State<CommuteTools>
    with WidgetsBindingObserver {
  bool monthly = false;
  bool? exact;
  bool notifications = true;
  bool awaitingSettings = false;
  bool get onSchedule =>
      widget.section == null || widget.section == CommuteSection.schedule;

  Future<void> openSettings(bool forExact) async {
    awaitingSettings = true;
    final ok = await _nativeJourney(
      forExact ? 'exactSettings' : 'lastNotificationSettings',
    );
    if (!mounted || ok) return;
    awaitingSettings = false;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          forExact
              ? '請到 Android 設定 → 應用程式 → 特殊應用程式存取權 → 鬧鐘與提醒 → 搭搭虎'
              : '請到 Android 設定 → 應用程式 → 搭搭虎 → 通知',
        ),
      ),
    );
  }

  Future<void> offerExact() async {
    final prefs = widget.prefs;
    if (prefs == null ||
        prefs.getBool('lastExactExplained') == true ||
        await _nativeJourney('exact') ||
        !mounted ||
        !hasAlerts) {
      return;
    }
    await prefs.setBool('lastExactExplained', true);
    if (!mounted || !hasAlerts) return;
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('讓末班提醒更準時'),
        content: SingleChildScrollView(
          child: Text(
            '目前已排定一般鬧鐘。'
            '${lastServiceMargin(prefs) > 0 ? "為了預留系統延遲，最多可能再提早 ${lastServiceMargin(prefs)} 分鐘通知，可在提醒設定調整或關閉預留。" : ""}'
            '深度休眠時，提醒可能晚數分鐘。若擔心錯過末班車，建議在「鬧鐘與提醒」允許搭搭虎設定精準鬧鐘。返回後會自動重排。',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('保留一般鬧鐘'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('前往設定'),
          ),
        ],
      ),
    );
    if (mounted && go == true) await openSettings(true);
  }

  bool get hasAlerts => entries.any((row) => row['lead'] != null);

  Future<void> refreshAccuracy() async {
    if (!Platform.isAndroid || !onSchedule || !hasAlerts) return;
    final allowed = await _nativeJourney('refreshLastAlerts');
    final enabled = await _nativeJourney('lastNotifications');
    if (!mounted) return;
    setState(() {
      exact = allowed;
      notifications = enabled;
    });
    if (awaitingSettings) {
      awaitingSettings = false;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            !enabled
                ? '通知仍關閉，末班提醒無法顯示'
                : allowed
                ? '已按精準鬧鐘重新排程'
                : '仍使用一般鬧鐘，省電時可能延遲',
          ),
        ),
      );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(refreshAccuracy());
  }

  late int? work = widget.prefs?.getInt('workTime');
  late final fares = [
    for (final (i, value) in [1200, 80, 20, 0].indexed)
      TextEditingController(
        text: '${widget.prefs?.getInt("tpass$i") ?? value}',
      ),
  ];
  late final entries = _personalTimes(widget.prefs);
  late final Timer timer;
  static const channel = MethodChannel('greenway/ride');
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(refreshAccuracy());
    timer = Timer.periodic(const Duration(seconds: 15), (_) => setState(() {}));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer.cancel();
    for (final c in fares) {
      c.dispose();
    }
    super.dispose();
  }

  void save({bool explain = false}) {
    widget.prefs?.setStringList(
      'myTimetable',
      entries.map(jsonEncode).toList(),
    );
    if (Platform.isAndroid) unawaited(syncAlerts(explain: explain));
    setState(() {});
  }

  Future<void> syncAlerts({bool explain = false}) async {
    final margin = widget.prefs == null
        ? _initialMargin
        : lastServiceMargin(widget.prefs!);
    final ok = await _nativeJourney('lastAlerts', {
      'minutes': margin,
      'cushion': margin > 0,
      'rows': entries.where((row) => row['lead'] != null).toList(),
    });
    if (ok && hasAlerts) {
      final allowed = await _nativeJourney('exact');
      final enabled = await _nativeJourney('lastNotifications');
      if (mounted) {
        setState(() {
          exact = allowed;
          notifications = enabled;
        });
        if (explain && !allowed && enabled) await offerExact();
      }
    }
    if (!ok && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('末班提醒排程失敗，請重新設定')));
    }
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
      'date': appNow().toIso8601String().substring(0, 10),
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
        const SnackBar(content: Text('請從 Android 桌面的小工具清單加入搭搭虎。')),
      );
    }
  }

  void updateFare(int i, String value) {
    setState(() {});
    if (value.isNotEmpty) widget.prefs?.setInt('tpass$i', int.parse(value));
  }

  Widget fareSlider(int i, int current) {
    final max = i == 2 ? 31 : 500;
    return Slider(
      min: 0,
      max: max.toDouble(),
      divisions: max,
      value: current.clamp(0, max).toDouble(),
      label: i == 2 ? '$current 天' : '$current 元',
      onChanged: (v) {
        final value = v.round().toString();
        fares[i].text = value;
        updateFare(i, value);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = appNow().toUtc().add(const Duration(hours: 8));
    final bulletin = returnCountdown(widget.prefs, now);
    final left =
        entries
            .map((e) => serviceMinutes(e['last'], now.hour * 60 + now.minute))
            .where((m) => m >= 0)
            .toList()
          ..sort();
    final values = fares.map((c) => int.tryParse(c.text) ?? -1).toList();
    final price = values[0],
        daily = values[1],
        days = values[2],
        paid = values[3];
    final savings = daily * days - price;
    final estimateValid = price > 0 && daily >= 0 && days >= 0 && days <= 31;
    final paidValid = price > 0 && paid >= 0;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: widget.section == CommuteSection.pass
            ? _v11ToolbarHeight(context)
            : null,
        title: Text(widget.section?.label ?? '行程工具'),
      ),
      bottomNavigationBar: widget.section == CommuteSection.pass && !monthly
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                child: FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
                  onPressed: estimateValid
                      ? () => Navigator.maybePop(context)
                      : null,
                  child: const Text(
                    '儲存試算條件',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ),
              ),
            )
          : null,
      body: SafeArea(
        child: ListView(
          padding: widget.section == CommuteSection.pass
              ? const EdgeInsets.fromLTRB(14, 10, 14, 16)
              : const EdgeInsets.all(16),
          children: [
            if (widget.section == null ||
                widget.section == CommuteSection.time) ...[
              Card(
                elevation: 0,
                child: ListTile(
                  leading: const Icon(Icons.alarm, color: teal),
                  title: const Text('目標抵達時間'),
                  trailing: Text(work == null ? '尚未設定' : _clockText(work!)),
                  onTap: () async {
                    final n = await _chooseTime(
                      context,
                      work ?? 540,
                      arrival: true,
                      prefs: widget.prefs,
                    );
                    if (n == null || !mounted) return;
                    setState(() => work = n);
                    widget.prefs?.setInt('workTime', n);
                    if (Platform.isAndroid) await widgetAction('workWidget');
                  },
                ),
              ),
              if (work != null)
                TextButton(
                  onPressed: () async {
                    setState(() => work = null);
                    await widget.prefs?.remove('workTime');
                    if (Platform.isAndroid && mounted) {
                      await widgetAction('workWidget');
                    }
                  },
                  child: const Text('不設定抵達時間'),
                ),
              if (Platform.isAndroid)
                TextButton.icon(
                  onPressed: () => widgetAction('pinWidget'),
                  icon: const Icon(Icons.widgets),
                  label: const Text('加入桌面小工具 · 顯示目標抵達時間'),
                ),
            ],
            if (widget.section == CommuteSection.pass)
              Padding(
                padding: EdgeInsets.only(bottom: monthly ? 28 : 12),
                child: _SelectionBar(
                  const ['月票試算', '本月累計'],
                  monthly ? 1 : 0,
                  (i) => setState(() => monthly = i == 1),
                  inset: true,
                ),
              ),
            if (widget.section == CommuteSection.pass)
              if (monthly && paidValid) ...[
                _PageHero(
                  'NT\$ ${_fareText(paid)} / ${_fareText(price)}',
                  paid >= price
                      ? '已回本 · 已省 NT\$ ${paid - price}'
                      : '已達 ${(100 * paid / price).floor()}% · 距回本還差 ${price - paid} 元',
                  eyebrow: '本月累計搭乘票價',
                  emphasize: true,
                  progress: (paid / price).clamp(0.0, 1.0),
                ),
                const SizedBox(height: 10),
              ] else if (!monthly && estimateValid) ...[
                _PageHero(
                  'NT\$ ${_fareText(savings.abs())}',
                  daily == 0
                      ? '請填每日車資'
                      : '往返 ${(price / daily).ceil()} 天回本 · 每月往返 $days 天',
                  emphasize: true,
                  eyebrow: savings >= 0 ? '預估每月省' : '每月預估單買車票可省',
                ),
                const _InfoStrip('試算結果僅供參考，實際扣款以票證紀錄為準。'),
                const SizedBox(height: 10),
              ],
            if (widget.section == null || widget.section == CommuteSection.pass)
              Card(
                elevation: 0,
                child: monthly
                    ? Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final i in [0, 3]) ...[
                              Text(
                                i == 0 ? '月票價格' : '本月累計原票價',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 6),
                              TextField(
                                controller: fares[i],
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                  LengthLimitingTextInputFormatter(6),
                                ],
                                decoration: InputDecoration(
                                  filled: true,
                                  fillColor: Theme.of(
                                    context,
                                  ).colorScheme.surfaceContainerLow,
                                  isDense: true,
                                  contentPadding: const EdgeInsets.all(12),
                                ),
                                onChanged: (v) => updateFare(i, v),
                              ),
                              const SizedBox(height: 14),
                            ],
                            if (!paidValid)
                              const _InfoStrip('請確認價格與累計票價')
                            else
                              const Text('請填入同一票期可抵用的車資'),
                            const SizedBox(height: 16),
                            FilledButton(
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 50),
                              ),
                              onPressed: paidValid
                                  ? () => Navigator.maybePop(context)
                                  : null,
                              child: const Text(
                                '儲存累計金額',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    : ExpansionTile(
                        initiallyExpanded: true,
                        title: Text(
                          widget.section == null ? 'TPASS 月票試算' : '試算條件',
                        ),
                        subtitle: widget.section == null
                            ? const Text('請填入同一票期可抵用的車資')
                            : null,
                        childrenPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        children: [
                          for (int i = 0; i < 4; i++)
                            if (widget.section == null || i == 0 || i != 3) ...[
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      [
                                        '月票價格',
                                        '每日來回車資',
                                        '每月往返天數',
                                        '已搭乘等值車資',
                                      ][i],
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  SizedBox(
                                    width: 112,
                                    child: TextField(
                                      textAlign: TextAlign.right,
                                      controller: fares[i],
                                      keyboardType: TextInputType.number,
                                      inputFormatters: [
                                        FilteringTextInputFormatter.digitsOnly,
                                        LengthLimitingTextInputFormatter(6),
                                      ],
                                      decoration: InputDecoration(
                                        isDense: true,
                                        filled: false,
                                        prefixText: i == 2 ? null : 'NT\$ ',
                                        suffixText: i == 2 ? '天' : null,
                                        border: InputBorder.none,
                                        contentPadding: const EdgeInsets.all(8),
                                      ),
                                      onChanged: (v) => updateFare(i, v),
                                    ),
                                  ),
                                ],
                              ),
                              if (widget.section != null &&
                                  !monthly &&
                                  (i == 1 || i == 2) &&
                                  values[i] >= 0 &&
                                  values[i] <= (i == 1 ? 500 : 31))
                                fareSlider(i, values[i])
                              else
                                const SizedBox(height: 14),
                            ],
                          if (widget.section == null)
                            _InfoStrip(
                              estimateValid && paidValid
                                  ? passSummary(price, daily, days, paid)
                                  : '請確認價格、車資與天數（0–31）',
                            )
                          else if (!estimateValid)
                            _InfoStrip('請確認價格、車資與天數（0–31）'),
                        ],
                      ),
              ),
            if (widget.section == CommuteSection.pass &&
                !monthly &&
                estimateValid)
              _Metrics([
                ('每月單買', '\$${_fareText(daily * days)}'),
                ('月票', '\$${_fareText(price)}'),
                (savings >= 0 ? '月票省' : '單買省', '\$${_fareText(savings.abs())}'),
              ]),
            if (widget.section == null ||
                widget.section == CommuteSection.schedule) ...[
              if (widget.section == CommuteSection.schedule && bulletin != null)
                if (left.isEmpty)
                  _InfoStrip(
                    bulletin,
                    icon: Icons.nights_stay_outlined,
                    status: _TransitStatus.missed,
                  )
                else
                  Column(
                    children: [
                      const Text('自訂末班發車時間'),
                      Text(
                        _clockText(
                          (now.hour * 60 + now.minute + left.first) % 1440,
                        ),
                        style: Theme.of(context).textTheme.displayMedium
                            ?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                      ),
                      Text(
                        '距發車 ${left.first} 分 · $bulletin',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                    ],
                  ),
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
              if (Platform.isAndroid && hasAlerts && exact != null)
                LastAlertAccess(
                  exact: exact!,
                  notifications: notifications,
                  open: () => openSettings(notifications),
                ),
              if (Platform.isAndroid &&
                  hasAlerts &&
                  exact == false &&
                  widget.prefs != null)
                ListTile(
                  title: const Text('預留系統延遲時間'),
                  subtitle: const Text(
                    '例如提前 10 分鐘、預留 10 分鐘，最早在發車前 20 分鐘通知。相近班次會合併，仍可能延遲。關閉預留後不額外提前。',
                  ),
                  trailing: DropdownButton<int>(
                    value: lastServiceMargin(widget.prefs!),
                    items: [
                      for (final minutes in _lastMargins)
                        DropdownMenuItem(
                          value: minutes,
                          child: Text(minutes == 0 ? '關閉' : '$minutes 分鐘'),
                        ),
                    ],
                    onChanged: (minutes) async {
                      if (minutes == null) return;
                      final prefs = widget.prefs!;
                      if (minutes > 0) {
                        await prefs.setInt('lastMarginMinutes', minutes);
                      }
                      await prefs.setBool('lastCushion', minutes > 0);
                      if (!mounted) return;
                      setState(() {});
                      await syncAlerts();
                    },
                  ),
                ),
              for (final row in entries) ...[
                timetable(row, now),
                if (Platform.isAndroid && widget.prefs != null)
                  ListTile(
                    title: const Text('每日末班提醒'),
                    subtitle: Text(
                      !hasAlerts && lastServiceMargin(widget.prefs!) > 0
                          ? '一般鬧鐘最多再提早 ${lastServiceMargin(widget.prefs!)} 分鐘，可在啟用後調整'
                          : '依自訂時間，跨日班次可在前一晚提醒',
                    ),
                    trailing: DropdownButton<int>(
                      value: row['lead'] ?? 0,
                      items: [
                        for (final n in [0, 10, 20, 30, 60])
                          DropdownMenuItem(
                            value: n,
                            child: Text(n == 0 ? '關閉' : '提前 $n 分'),
                          ),
                      ],
                      onChanged: (n) async {
                        if (n == null) return;
                        if (n > 0 && !await _nativeJourney('enable')) {
                          if (mounted) {
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              SnackBar(
                                content: const Text('請允許通知後再開啟提醒'),
                                action: SnackBarAction(
                                  label: '通知設定',
                                  onPressed: () => openSettings(false),
                                ),
                              ),
                            );
                          }
                          return;
                        }
                        if (!mounted || !entries.contains(row)) return;
                        if (n > 0) {
                          await rememberLastMargin(widget.prefs!);
                          if (!mounted || !entries.contains(row)) return;
                        }
                        if (n == 0) {
                          row.remove('lead');
                        } else {
                          row['lead'] = n;
                        }
                        save(explain: n > 0);
                      },
                    ),
                  ),
              ],
              const Text('末班倒數以臺灣時間計算，每日 04:00 換日。假日或臨時異動請核對營運公告。'),
              const Divider(),
              if (widget.nightServices != null)
                widget.nightServices!(
                  entries.any(
                    (r) =>
                        serviceMinutes(r['last'], now.hour * 60 + now.minute) <
                        0,
                  ),
                ),
              if (liveEnabled) ...[
                const Text('大臺北公車 · 官方站牌查詢'),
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
