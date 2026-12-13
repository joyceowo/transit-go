part of 'main.dart';

bool _rideLeg(Json l) =>
    !['WAIT', 'WALK'].contains(l['mode']) && _points(l).length >= 2;

// Offsets from confirmed boarding. Prefer the operator's intermediate times.
List<int> rideOffsets(Json leg) {
  final pts = _points(leg);
  final start = DateTime.tryParse(leg['depart'] ?? ''),
      end = DateTime.tryParse(leg['arrive'] ?? '');
  if (start == null || end == null || !end.isAfter(start)) return [];
  final seconds = end.difference(start).inSeconds;
  final times = <int>[0];
  for (int i = 1; i < pts.length - 1; i++) {
    final scheduled = DateTime.tryParse(
      pts[i]['scheduled'] ?? '',
    )?.difference(start).inSeconds;
    final estimate = (seconds * i / (pts.length - 1)).round();
    times.add((scheduled ?? estimate).clamp(times.last, seconds));
  }
  return [...times, seconds];
}

int rideWarning(List<int> times) => times.length > 2
    ? times[times.length - 2]
    : times.length == 2
    ? (times.last - 90).clamp(0, times.last)
    : -1;

int nearestRideStop(
  List<Json> stops,
  int current,
  double lat,
  double lng,
  double accuracy,
) {
  if (accuracy > 60 || accuracy <= 0) return current;
  var nearest = current;
  double best = 85;
  for (int i = current; i < stops.length && i <= current + 3; i++) {
    final p = stops[i];
    if (!_located(p)) continue;
    final d = Geolocator.distanceBetween(lat, lng, p['lat'], p['lng']);
    if (d < best) {
      best = d;
      nearest = i;
    }
  }
  return nearest;
}

Json? decodeRide(String raw, DateTime now) {
  try {
    final data = jsonDecode(raw) as Json;
    final age = now.difference(DateTime.parse(data['savedAt']));
    if (data['version'] != 1 ||
        age.isNegative ||
        age >= const Duration(hours: 6)) {
      return null;
    }
    final rides = (data['legs'] as List).cast<Json>().where(_rideLeg).toList();
    final stops = _points(rides[data['part'] as int]);
    if (data['index'] is! int ||
        data['index'] < 0 ||
        data['index'] >= stops.length ||
        data['token'] is! String ||
        data['source'] is! String) {
      return null;
    }
    for (final k in [
      'onboard',
      'walking',
      'notifications',
      'warned',
      'demo',
      'gps',
    ]) {
      if (data[k] is! bool) return null;
    }
    if (data['onboard']) DateTime.parse(data['boarded']);
    return data;
  } catch (_) {
    return null;
  }
}

class _Ride extends StatefulWidget {
  const _Ride({
    required this.legs,
    required this.demo,
    required this.save,
    this.restored,
  });
  final Json? restored;
  final ValueChanged<Json?> save;
  final List<Json> legs;
  final bool demo;
  @override
  State<_Ride> createState() => _RideState();
}

class _RideState extends State<_Ride> with WidgetsBindingObserver {
  static const channel = MethodChannel('greenway/ride');
  late final rides = widget.legs.where(_rideLeg).toList();
  int part = 0, index = 0;
  bool onboard = false,
      warned = false,
      walking = false,
      done = false,
      notifications = false,
      starting = false,
      gps = false;
  bool foreground = true;
  bool get backgroundGps => Platform.isAndroid && gps && notifications;
  bool exact = false;
  void persist() {
    if (done || token.isEmpty) return;
    widget.save({
      'version': 1,
      'savedAt': DateTime.now().toUtc().toIso8601String(),
      'legs': [
        for (final l in widget.legs)
          Map<String, dynamic>.of(l)..remove('footPath'),
      ],
      'demo': widget.demo,
      'part': part,
      'index': index,
      'onboard': onboard,
      'walking': walking,
      'warned': warned,
      'source': source,
      'notifications': notifications,
      'token': token,
      'boarded': boarded?.toUtc().toIso8601String(),
      'gps': gps,
    });
  }

  DateTime? completedAt;
  void finish() {
    completedAt = DateTime.now().toUtc();
    stopGps();
    timer?.cancel();
    call('cancel');
    widget.save(null);
    setState(() => done = true);
  }

  Future<void> checkExact() async {
    final allowed = await call('exact');
    if (mounted && allowed != exact) setState(() => exact = allowed);
  }

  String token = '', source = '手動', gpsNote = '';
  DateTime? boarded;
  Timer? timer;
  StreamSubscription<Position>? tracking;
  Json get leg => rides[part];
  List<Json> get stops => _points(leg);
  bool get transfer => part + 1 < rides.length;
  String get target => _name(stops.last, '下車站');
  String get title => transfer ? '轉乘通知' : '下車提醒';
  String get message => transfer
      ? "請準備在 $target 下車，轉乘 ${rides[part + 1]['name']}。"
      : '即將抵達 $target，請準備下車。';
  List<int> get offsets => rideOffsets(leg);
  int get elapsed =>
      boarded == null ? 0 : DateTime.now().difference(boarded!).inSeconds;
  @override
  void initState() {
    super.initState();
    final saved = widget.restored;
    if (saved != null) {
      part = saved['part'];
      index = saved['index'];
      onboard = saved['onboard'];
      walking = saved['walking'];
      token = saved['token'];
      warned = saved['warned'];
      source = saved['source'];
      notifications = saved['notifications'];
      gps = saved['gps'];
      boarded = DateTime.tryParse(saved['boarded'] ?? '');
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !onboard) return;
        tick();
        if (!warned && index < stops.length - 1 && notifications) {
          schedule(boarded!);
        }
        if (gps) startGps();
      });
    }
    checkExact();
    WidgetsBinding.instance.addObserver(this);
    timer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (!foreground) {
      if (!backgroundGps) stopGps();
    } else {
      checkExact();
      tick();
      if (gps && onboard) startGps();
    }
  }

  Future<bool> call(String method, [Json? body]) async {
    if (!Platform.isAndroid) return false;
    try {
      return await channel.invokeMethod<bool>(method, body) ?? false;
    } catch (_) {
      return false;
    }
  }

  void stopGps() {
    tracking?.cancel();
    tracking = null;
  }

  Future<void> startGps() async {
    final key = token;
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw LocationIssue.disabled;
      }
      var status = await Geolocator.checkPermission();
      if (status == LocationPermission.denied) {
        status = await Geolocator.requestPermission();
      }
      if (status != LocationPermission.whileInUse &&
          status != LocationPermission.always) {
        throw LocationIssue.denied;
      }
      if (!mounted ||
          !foreground ||
          !onboard ||
          !gps ||
          key != token ||
          tracking != null) {
        return;
      }
      tracking =
          Geolocator.getPositionStream(
            locationSettings: Platform.isAndroid
                ? AndroidSettings(
                    forceLocationManager: true,
                    foregroundNotificationConfig: backgroundGps
                        ? const ForegroundNotificationConfig(
                            notificationTitle: '雙北綠行 · 公車到站提醒',
                            notificationText: '正在比對附近站點，下車或結束行程後停止定位。',
                            notificationChannelName: '乘車定位',
                            setOngoing: true,
                          )
                        : null,
                    distanceFilter: 15,
                    accuracy: LocationAccuracy.high,
                  )
                : const LocationSettings(distanceFilter: 15),
          ).listen(
            (p) {
              if (!mounted ||
                  (!foreground && !backgroundGps) ||
                  !onboard ||
                  key != token ||
                  !gps ||
                  DateTime.now().difference(p.timestamp).inSeconds > 30) {
                return;
              }
              final i = nearestRideStop(
                stops,
                index,
                p.latitude,
                p.longitude,
                p.accuracy,
              );
              if (i > index) advance(i, 'GPS 鄰近站');
            },
            onError: (_) => gpsError(key),
            cancelOnError: true,
          );
    } catch (_) {
      gpsError(key);
    }
  }

  void gpsError(String key) {
    if (mounted && token == key && onboard) {
      stopGps();
      setState(() {
        gps = false;
        gpsNote = '無法定位，可手動校正進度。';
      });
    }
  }

  Future<void> board() async {
    setState(() => starting = true);
    final owner = context.findAncestorStateOfType<_GreenWayState>();
    var request = true;
    if (Platform.isAndroid && owner != null && !owner.explainedNotifications) {
      request = await _permissionGuide(context, location: false);
      if (!mounted) return;
      if (request) {
        owner.explainedNotifications = true;
        owner.widget.prefs?.setBool('explainedNotifications', true);
      }
    }
    final enabled = request && await call('enable');
    if (!mounted) return;
    final now = DateTime.now();
    token = now.microsecondsSinceEpoch.toString();
    final times = offsets;
    final scheduled = enabled && await schedule(now);
    if (!mounted) return;
    setState(() {
      starting = false;
      notifications = scheduled;
      onboard = true;
      boarded = now;
      warned = false;
      index = 0;
      source = times.isEmpty ? '手動' : '時間推算';
      gpsNote = '';
    });
    if (gps) startGps();
    if (times.isEmpty && stops.length == 2) notify();
    tick();
    persist();
  }

  Future<bool> schedule(DateTime origin) {
    final times = offsets;
    final warning = rideWarning(times);
    return call('schedule', {
      'token': token,
      'events': [
        if (warning >= 0)
          {
            'time': origin.millisecondsSinceEpoch + warning * 1000,
            'until': origin.millisecondsSinceEpoch + times.last * 1000,
            'title': notificationTitle,
            'body': message,
          },
      ],
    });
  }

  String get notificationTitle => "${widget.demo ? '示範 · ' : ''}$title";
  void notify() {
    if (warned) return;
    warned = true;
    persist();
    if (foreground) HapticFeedback.heavyImpact();
    if (notifications) {
      call('fire', {
        'token': token,
        'id': 0,
        'title': notificationTitle,
        'body': message,
      });
    }
  }

  void advance(int next, String by) {
    setState(() {
      index = next;
      source = by;
      if (by != '時間推算' && offsets.isNotEmpty) {
        boarded = DateTime.now().subtract(Duration(seconds: offsets[index]));
        if (notifications && !warned && index < stops.length - 2) {
          unawaited(schedule(boarded!));
        }
      }
      if (index == stops.length - 1) {
        stopGps();
        gps = false;
        if (notifications) call('skip', {'token': token, 'id': 0});
      } else if (index == stops.length - 2) {
        notify();
      }
    });
    persist();
  }

  void tick() {
    if (!mounted || !onboard || index == stops.length - 1) return;
    final times = offsets;
    if (times.isEmpty) return;
    final i = times.lastIndexWhere((s) => s <= elapsed);
    if (i > index) advance(i, '時間推算');
    if (index < stops.length - 1 && elapsed >= rideWarning(times)) notify();
    if (foreground) setState(() {});
  }

  void leave() {
    stopGps();
    call('cancel');
    setState(() {
      onboard = false;
      gps = false;
      warned = false;
      index = 0;
      boarded = null;
      gpsNote = '';
      if (transfer) {
        part++;
      } else {
        walking = true;
      }
    });
    persist();
  }

  @override
  void dispose() {
    timer?.cancel();
    stopGps();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final expected = DateTime.tryParse(widget.legs.last['arrive'] ?? '');
    final lateness = expected == null
        ? null
        : completedAt?.difference(expected).inMinutes;
    final theme = Theme.of(context);
    final times = offsets;
    final atEnd = index == stops.length - 1;
    final remains = times.isEmpty
        ? null
        : ((times.last - elapsed) / 60).ceil().clamp(0, 1440);
    final after = widget.legs
        .skip(widget.legs.indexOf(leg) + 1)
        .takeWhile((l) => !_rideLeg(l))
        .where((l) => l['mode'] == 'WALK' && _points(l).length >= 2);
    final before = widget.legs
        .take(widget.legs.indexOf(leg))
        .toList()
        .reversed
        .takeWhile((l) => !_rideLeg(l))
        .where((l) => l['mode'] == 'WALK' && _points(l).length >= 2)
        .toList()
        .reversed;
    final connection = part > 0 && !onboard
        ? leg
        : transfer && onboard
        ? rides[part + 1]
        : null;
    final departure = DateTime.tryParse(connection?['depart'] ?? '');
    final remainingWalk = connection == null
        ? 0
        : (onboard ? after : before).fold<int>(0, (sum, l) {
            final start = DateTime.tryParse(l['depart'] ?? ''),
                end = DateTime.tryParse(l['arrive'] ?? '');
            return sum +
                (start != null && end != null
                    ? end.difference(start).inSeconds
                    : (l['minutes'] as int? ?? 0) * 60);
          });
    final buffer = departure == null || (onboard && remains == null)
        ? null
        : departure.difference(DateTime.now()).inSeconds -
              remainingWalk -
              (onboard ? (times.last - elapsed).clamp(0, times.last) : 0);
    Widget walkTile(Json l) => ListTile(
      leading: const Icon(Icons.directions_walk),
      title: Text("步行導引 · ${l['meters']} m"),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _showSegment(context, l, widget.demo),
    );
    return Scaffold(
      appBar: AppBar(
        actions: [
          if (token.isNotEmpty && !done)
            TextButton(
              onPressed: () {
                finish();
                Navigator.pop(context);
              },
              child: const Text('結束行程', style: TextStyle(color: Colors.white)),
            ),
        ],
        title: Text(
          done
              ? '抵達目的地'
              : walking
              ? '最後一段路'
              : onboard
              ? '乘車進度'
              : part > 0
              ? '轉乘通知'
              : '乘車提醒',
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            if (!done)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    for (final (i, _) in rides.indexed) ...[
                      if (i > 0)
                        Expanded(
                          child: Divider(
                            thickness: 3,
                            color: i <= part
                                ? theme.colorScheme.primary
                                : theme.colorScheme.outlineVariant,
                          ),
                        ),
                      CircleAvatar(
                        radius: 13,
                        backgroundColor: i <= part
                            ? theme.colorScheme.primary
                            : theme.colorScheme.surfaceContainerHighest,
                        child: Text(
                          '${i + 1}',
                          style: TextStyle(
                            fontSize: 13,
                            color: i <= part
                                ? theme.colorScheme.onPrimary
                                : theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                    Expanded(
                      child: Divider(
                        thickness: 3,
                        color: theme.colorScheme.outlineVariant,
                      ),
                    ),
                    const Icon(Icons.flag_outlined, size: 18),
                  ],
                ),
              ),
            if (widget.restored != null && !done)
              const _InfoStrip('已復原上次行程 · 請核對目前站點'),
            if (widget.demo) const _InfoStrip('示範行程 · 可按下一站體驗提醒'),
            if (done) ...[
              const SizedBox(height: 56),
              const Icon(Icons.check_circle, color: green, size: 78),
              const Center(
                child: Text(
                  '已抵達目的地',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                ),
              ),
              Center(
                child: Text(
                  after.isEmpty
                      ? target
                      : _name(_points(after.last).last, '終點'),
                ),
              ),
              if (completedAt != null)
                _InfoStrip(
                  "${taipei(completedAt!.toIso8601String())} 抵達${lateness == null
                      ? ''
                      : lateness > 0
                      ? ' · 比原訂晚 $lateness 分鐘'
                      : ' · 於原訂時間內抵達'}",
                  icon: Icons.flag,
                ),
              const SizedBox(height: 16),
              _Metrics([
                ('乘車段數', '${rides.length} 段'),
                ('轉乘', '${rides.length - 1} 次'),
              ]),
              for (final l in rides)
                Card(
                  child: ListTile(
                    leading: _ModeIcon(
                      l['mode'] == 'BUS' ? Icons.directions_bus : Icons.train,
                      rail: l['mode'] != 'BUS',
                    ),
                    title: Text(l['name']),
                    subtitle: Text(
                      "${_name(_points(l).first, '上車站')} → ${_name(_points(l).last, '下車站')}",
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () {
                  context.findAncestorStateOfType<_GreenWayState>()!.selectTab(
                    4,
                  );
                  Navigator.popUntil(context, (r) => r.isFirst);
                },
                child: const Text('返回首頁'),
              ),
            ] else if (walking) ...[
              Text('已在 $target 下車', style: theme.textTheme.headlineSmall),
              for (final l in after) walkTile(l),
              FilledButton.icon(
                onPressed: finish,
                icon: const Icon(Icons.flag),
                label: const Text('確認抵達目的地'),
              ),
            ] else ...[
              const SizedBox(height: 12),
              Card(
                child: ListTile(
                  leading: _ModeIcon(
                    leg['mode'] == 'BUS' ? Icons.directions_bus : Icons.train,
                    rail: leg['mode'] != 'BUS',
                  ),
                  title: Text(
                    "第 ${part + 1} / ${rides.length} 段 · ${leg['name']}",
                    style: theme.textTheme.titleLarge,
                  ),
                  subtitle: Text(
                    "${_name(stops.first, '上車站')} → $target",
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ),
              if (connection != null && !walking && !done)
                _InfoStrip(
                  buffer == null
                      ? '下一段 ${connection['name']} · 暫無足夠時刻評估轉乘'
                      : "依表定推估 · ${buffer < 0
                            ? '可能接不上，請查詢其他班次'
                            : buffer < 120
                            ? '需快步'
                            : '接得上'} · ${buffer < 0 ? '差' : '緩衝'} ${(buffer.abs() / 60).ceil()} 分",
                  status: buffer == null
                      ? _TransitStatus.unknown
                      : buffer < 0
                      ? _TransitStatus.missed
                      : buffer < 120
                      ? _TransitStatus.tight
                      : _TransitStatus.ready,
                  icon: buffer != null && buffer < 120
                      ? Icons.warning_amber
                      : Icons.schedule,
                ),
              if (!onboard) ...[
                for (final l in before) walkTile(l),
                if (part > 0)
                  Text("請前往 ${_name(stops.first, '轉乘站')}，確認上車後開始下一段。"),
                if (leg['mode'] == 'BUS' && !widget.demo)
                  SwitchListTile(
                    value: gps,
                    onChanged: (v) => setState(() => gps = v),
                    title: const Text('公車 GPS 輔助'),
                    subtitle: Text(
                      Platform.isAndroid
                          ? '允許通知後，切到其他 APP 仍會以常駐通知比對站點。退出乘車頁即停止，不儲存軌跡。'
                          : '僅前景比對附近站點，不儲存軌跡。',
                    ),
                  ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: starting ? null : board,
                  icon: const Icon(Icons.notifications_active_outlined),
                  label: const Text('已上車，開始提醒'),
                ),
                const Text('上車後會要求通知權限並暫存行程。返回可暫離，從首頁乘車圖示繼續。請留意車內廣播。'),
                if (Platform.isAndroid && times.isNotEmpty && !exact)
                  TextButton(
                    onPressed: () => call('exactSettings'),
                    child: const Text('設定精確提醒（選用）'),
                  ),
              ] else ...[
                const SizedBox(height: 18),
                LinearProgressIndicator(
                  value: index / (stops.length - 1),
                  minHeight: 8,
                  borderRadius: BorderRadius.circular(8),
                ),
                const SizedBox(height: 12),
                Text(
                  atEnd
                      ? '預估到站，請確認現場站名'
                      : "下一站 · ${_name(stops[index + 1], '未提供站名')}",
                  style: theme.textTheme.headlineSmall,
                ),
                Text(
                  "$source · ${stops.length > 2 ? '剩 ${stops.length - index - 1} 站' : '僅有起訖'}${remains == null ? '' : ' · 預估剩 $remains 分'}",
                ),
                if (warned && !atEnd)
                  Card(
                    color: theme.colorScheme.primaryContainer,
                    child: ListTile(
                      leading: const Icon(Icons.notifications_active),
                      title: Text(title),
                      subtitle: Text(message),
                    ),
                  ),
                if (atEnd)
                  Text(
                    transfer
                        ? "下車後轉乘 ${rides[part + 1]['name']}。"
                        : '下車後請確認，再前往目的地。',
                  ),
                if (!atEnd)
                  OutlinedButton.icon(
                    onPressed: () => advance(index + 1, '手動校正'),
                    icon: const Icon(Icons.skip_next),
                    label: const Text('下一站'),
                  ),
                FilledButton(
                  onPressed: leave,
                  child: Text(transfer ? '已下車，前往轉乘' : '我已下車'),
                ),
                if (gpsNote.isNotEmpty) Text(gpsNote),
                Text(
                  notifications
                      ? (times.isEmpty
                            ? 'GPS 或手動進站時提醒，無背景時刻。'
                            : exact
                            ? '已排程精確提醒 · 請留意廣播'
                            : '已開啟通知 · 背景可能延遲')
                      : '未啟用系統通知 · 請保留此頁查看提醒',
                ),
                Text(
                  times.isEmpty
                      ? '沒有可靠到站時間，請按下一站校正。'
                      : '依上車時間和站間時刻推算，缺少時刻時平均分配。',
                ),
                const Divider(),
                for (final (i, p) in stops.indexed)
                  ListTile(
                    dense: true,
                    leading: Icon(
                      i < index
                          ? Icons.check_circle
                          : i == index
                          ? Icons.radio_button_checked
                          : Icons.circle_outlined,
                      color: i == index ? teal : null,
                    ),
                    title: Text(_name(p, '第 ${i + 1} 站')),
                    trailing: i == index ? const Text('目前') : null,
                  ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
