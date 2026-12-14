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
    required this.query,
    required this.speed,
    this.modes,
    this.restored,
  });
  final Json? restored;
  final ValueChanged<Json?> save;
  final List<Json> legs;
  final bool demo;
  final Query query;
  final List<String>? modes;
  final String speed;
  @override
  State<_Ride> createState() => _RideState();
}

class _RideState extends State<_Ride> with WidgetsBindingObserver {
  static const channel = MethodChannel('greenway/ride');
  late List<Json> legs = List.of(widget.legs);
  List<Json> get rides => legs.where(_rideLeg).toList();
  late String? originalArrival =
      widget.restored?['originalArrival'] as String? ??
      widget.legs.last['arrive'] as String?;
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
        for (final l in legs) Map<String, dynamic>.of(l)..remove('footPath'),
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
      'modes': widget.modes,
      'speed': widget.speed,
      'originalArrival': originalArrival,
      'confirmedMiss': confirmedMiss,
      'transferWalkConfirmed': transferWalkConfirmed,
      'transferStartPoint': transferStartPoint,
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
      confirmedMiss = saved['confirmedMiss'] == true;
      transferWalkConfirmed = saved['transferWalkConfirmed'] == true;
      transferStartPoint = saved['transferStartPoint'] as Json?;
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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(checkTransfer());
    });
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
      resetTransfer();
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

  Json? get connection => walking || done
      ? null
      : onboard
      ? (transfer ? rides[part + 1] : null)
      : (part > 0 ? leg : null);
  int? get secondsToAlight {
    if (!onboard || index == stops.length - 1) return 0;
    final times = offsets;
    return times.isEmpty ? null : (times.last - elapsed).clamp(0, times.last);
  }

  int transferWalk(Json next) {
    if (transferWalkConfirmed) return 0;
    final previous = onboard || part == 0 ? leg : rides[part - 1];
    return legs
        .skip(legs.indexOf(previous) + 1)
        .takeWhile((segment) => !identical(segment, next))
        .where((segment) => segment['mode'] == 'WALK')
        .fold(0, (sum, segment) {
          final start = DateTime.tryParse(segment['depart'] ?? '');
          final end = DateTime.tryParse(segment['arrive'] ?? '');
          final time = start == null ? null : end?.difference(start).inSeconds;
          final estimate = (segment['minutes'] as num? ?? 0) * 60;
          return sum +
              (time != null && time >= 0 && time <= 3600
                  ? time
                  : estimate.round());
        });
  }

  int transferVersion = 0;
  bool checkingTransfer = false,
      confirmedMiss = false,
      transferWalkConfirmed = false;
  DateTime? lastTransferCheck;
  Json? transferResponse, transferStartPoint;
  String? transferError;

  void resetTransfer() {
    transferVersion++;
    checkingTransfer = confirmedMiss = transferWalkConfirmed = false;
    lastTransferCheck = null;
    transferStartPoint = null;
    transferResponse = null;
    transferError = null;
  }

  Json? transferPoint(Json segment, {required bool first}) {
    final points = _points(segment);
    if (points.isEmpty) return null;
    final point = first ? points.first : points.last;
    return _located(point)
        ? {
            'lat': point['lat'],
            'lng': point['lng'],
            'label': point['name'] ?? point['label'],
          }
        : null;
  }

  Json? transferOrigin() {
    final previous = onboard ? leg : rides[part - 1];
    return transferWalkConfirmed
        ? transferPoint(leg, first: true)
        : transferStartPoint ?? transferPoint(previous, first: false);
  }

  int? timeBuffer(Json next, DateTime now) {
    if (secondsToAlight == null) return null;
    final assessment = transferResponse?['assessment'] as Json?;
    final live = assessment?['live'] as Json?;
    final observed = DateTime.tryParse(live?['observedAt'] ?? '');
    final mayUseLive =
        assessment?['basis'] != 'SCHEDULE' &&
        observed != null &&
        now.difference(observed).inSeconds <= 90;
    final depart = DateTime.tryParse(
      (mayUseLive ? (assessment?['effectiveDeparture']) : next['depart'])
              as String? ??
          '',
    );
    return depart == null
        ? null
        : depart.difference(now).inSeconds -
              secondsToAlight! -
              transferWalk(next);
  }

  List<Json> get alternatives =>
      (transferResponse?['candidates'] as List? ?? [])
          .whereType<Json>()
          .toList();

  bool canUse(Json plan, DateTime now) {
    final route = (plan['legs'] as List? ?? []).whereType<Json>().toList();
    final first = route.indexWhere(_rideLeg);
    if (first < 0 || secondsToAlight == null) return false;
    final departure = DateTime.tryParse(route[first]['depart'] ?? '');
    if (departure == null) return false;
    final ready = now.add(Duration(seconds: secondsToAlight!));
    final walk = route
        .take(first)
        .where((row) => row['mode'] == 'WALK')
        .fold<num>(0, (meters, row) => meters + (row['meters'] as num? ?? 0));
    final speed = switch (widget.speed) {
      'SLOW' => 60,
      'FAST' => 90,
      _ => 75,
    };
    return departure.difference(ready).inSeconds >=
        (walk * 60 / speed).ceil() + 60;
  }

  Future<void> checkTransfer({bool force = false}) async {
    final next = connection;
    if (next == null || widget.demo || !foreground || checkingTransfer) return;
    final ready = secondsToAlight;
    final now = DateTime.now();
    if (ready == null || (!force && ready > 600)) return;
    final departure = DateTime.tryParse(next['depart'] ?? '');
    final origin = transferOrigin();
    final destination = transferPoint(legs.last, first: false);
    final nextBoard = transferPoint(next, first: true);
    final nextAlight = transferPoint(next, first: false);
    if (departure == null ||
        origin == null ||
        destination == null ||
        nextBoard == null ||
        nextAlight == null) {
      if (force && mounted) {
        setState(() => transferError = '行程缺少轉乘點或目的地座標，無法重新查詢。');
      }
      return;
    }
    final last = lastTransferCheck;
    final missed = confirmedMiss || (timeBuffer(next, now) ?? 120) < 60;
    final firstMiss =
        missed &&
        transferResponse?['assessment']?['status'] != 'MISSED' &&
        (last == null || now.difference(last).inSeconds >= 8);
    if (!force &&
        !firstMiss &&
        last != null &&
        now.difference(last).inSeconds < 45) {
      return;
    }
    final generation = transferVersion;
    final keepOptions = !force && alternatives.any((plan) => canUse(plan, now));
    setState(() {
      checkingTransfer = true;
      lastTransferCheck = now;
      transferError = null;
    });
    try {
      final response = await widget.query('journey/transfer', {
        'origin': origin,
        'destination': destination,
        'secondsToAlight': ready,
        'walkSeconds': transferWalk(next),
        'missed': confirmedMiss,
        'walkSpeedMode': widget.speed,
        'modes': widget.modes,
        'findAlternatives': !keepOptions,
        'connection': {
          'mode': next['mode'],
          'name': next['name'],
          'headsign': next['headsign'],
          'serviceNumber': next['serviceNumber'],
          'departure': departure.toUtc().toIso8601String(),
          'board': nextBoard,
          'alight': nextAlight,
        },
      });
      if (!mounted || generation != transferVersion) return;
      if (response['source'] != 'Tdx' || response['assessment'] is! Json) {
        throw const FormatException();
      }
      setState(() {
        if (response['alternativesStatus'] == 'NOT_REQUESTED' && keepOptions) {
          response['candidates'] = alternatives;
          response['alternativesStatus'] = 'OK';
        }
        transferResponse = response;
      });
    } catch (_) {
      if (mounted && generation == transferVersion) {
        setState(() => transferError = '暫時無法更新轉乘資料。');
      }
    } finally {
      if (mounted && generation == transferVersion) {
        setState(() => checkingTransfer = false);
      }
    }
  }

  void chooseAlternative(Json plan) {
    if (onboard || !canUse(plan, DateTime.now())) return;
    final next = (plan['legs'] as List).cast<Json>();
    final completed = legs.indexOf(rides[part - 1]);
    final origin = transferOrigin();
    setState(() {
      legs = [...legs.take(completed + 1), ...next];
      resetTransfer();
      transferStartPoint = origin;
      index = 0;
    });
    persist();
    unawaited(checkTransfer());
  }

  List<Widget> transferWidgets(Json next) {
    final now = DateTime.now();
    final buffer = timeBuffer(next, now);
    final missed = confirmedMiss || (buffer != null && buffer < 60);
    final status = missed
        ? _TransitStatus.missed
        : buffer == null
        ? _TransitStatus.unknown
        : buffer < 120
        ? _TransitStatus.tight
        : _TransitStatus.ready;
    final live = transferResponse?['assessment']?['live'] as Json?;
    final observed = DateTime.tryParse(live?['observedAt'] ?? '');
    final liveDeparture = DateTime.tryParse(live?['departure'] ?? '');
    final source = switch (live?['source']) {
      'TDX_TRA' => 'TDX 臺鐵同車次',
      'TDX_METRO' => 'TDX 北捷同方向',
      'TDX_BUS' => 'TDX 公車同方向',
      _ => 'TDX',
    };
    final visible = missed
        ? alternatives.where((plan) => canUse(plan, now)).toList()
        : <Json>[];
    final message = switch (transferResponse?['alternativesStatus']) {
      'RATE_LIMITED' => 'TDX 查詢暫時受限，稍後會重試。',
      'UNAVAILABLE' => 'TDX 路線規劃暫時無法使用。',
      'NO_OPTIONS' => '目前沒有符合轉乘時間的替代方案。',
      _ => '會以轉乘點查詢可接續的班次。',
    };
    return [
      _InfoStrip(
        missed
            ? '趕不上原班次 · ${next['name']}'
            : '下一段 ${next['name']} · ${buffer == null
                  ? '暫無足夠時刻'
                  : buffer < 120
                  ? '時間緊迫'
                  : '依目前估計可接上'}',
        status: status,
        icon: missed ? Icons.warning_amber : Icons.schedule,
      ),
      if (buffer != null)
        Text(
          '扣除剩餘車程與步行後，${buffer < 0 ? '差' : '剩'} ${(buffer.abs() / 60).ceil()} 分 · 預留 1 分鐘上車',
        ),
      if (observed != null &&
          liveDeparture != null &&
          now.difference(observed).inSeconds <= 90)
        Text(
          '$source · ${taipei(liveDeparture.toIso8601String())} · 更新 ${taipei(observed.toIso8601String())}',
        )
      else if (!widget.demo)
        const Text('依表定班次及目前行程進度估算'),
      if (widget.demo && missed) const _InfoStrip('示範模式 · 切換至線上模式可查正式改接方案。'),
      if (!widget.demo) ...[
        if (checkingTransfer) const LinearProgressIndicator(),
        if (transferError != null) Text(transferError!),
        if (missed) ...[
          const _SectionBand('替代方案'),
          if (visible.isEmpty)
            Text(checkingTransfer ? '查詢 TDX 接續路線中…' : message)
          else
            const _InfoStrip('TDX MaaS 表定方案 · 請確認實際進站與停靠。'),
          for (final plan in visible)
            Card(
              child: ListTile(
                leading: const _ModeIcon(Icons.alt_route),
                title: Text(plan['routeTitle']),
                subtitle: Text(
                  "${taipei(plan['departure'])} 出發 → ${taipei(plan['arrival'])} 抵達",
                ),
                trailing: FilledButton.tonal(
                  onPressed: onboard ? null : () => chooseAlternative(plan),
                  child: Text(onboard ? '下車後採用' : '採用'),
                ),
              ),
            ),
        ],
        Wrap(
          spacing: 8,
          children: [
            TextButton.icon(
              onPressed: checkingTransfer
                  ? null
                  : () => checkTransfer(force: true),
              icon: const Icon(Icons.refresh),
              label: const Text('更新轉乘'),
            ),
            if (!onboard && !confirmedMiss)
              TextButton(
                onPressed: () {
                  setState(() {
                    resetTransfer();
                    confirmedMiss = true;
                  });
                  persist();
                  unawaited(checkTransfer(force: true));
                },
                child: const Text('已錯過這班'),
              ),
            if (!onboard && transferWalk(next) > 0)
              TextButton(
                onPressed: () {
                  final missedByUser = confirmedMiss;
                  setState(() {
                    resetTransfer();
                    confirmedMiss = missedByUser;
                    transferWalkConfirmed = true;
                  });
                  persist();
                  unawaited(checkTransfer(force: true));
                },
                child: const Text('已到上車處'),
              ),
          ],
        ),
      ],
    ];
  }

  void tick() {
    if (!mounted) return;
    if (foreground) unawaited(checkTransfer());
    if (!onboard || index == stops.length - 1) {
      if (foreground && connection != null && !walking && !done) {
        setState(() {});
      }
      return;
    }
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
      resetTransfer();
      if (transfer) {
        part++;
      } else {
        walking = true;
      }
    });
    persist();
    unawaited(checkTransfer());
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
    final expected = DateTime.tryParse(originalArrival ?? '');
    final lateness = expected == null
        ? null
        : completedAt?.difference(expected).inMinutes;
    final theme = Theme.of(context);
    final times = offsets;
    final atEnd = index == stops.length - 1;
    final remains = times.isEmpty
        ? null
        : ((times.last - elapsed) / 60).ceil().clamp(0, 1440);
    final departure = DateTime.tryParse(leg['depart'] ?? '');
    final boardingMinutes = departure == null
        ? null
        : (departure.difference(DateTime.now()).inSeconds / 60).ceil().clamp(
            0,
            1440,
          );
    final beforeFirstRide = !onboard && part == 0 && transfer;
    final firstArrival = beforeFirstRide
        ? DateTime.tryParse(leg['arrive'] ?? '')
        : null;
    final followingDeparture = beforeFirstRide
        ? DateTime.tryParse(rides[1]['depart'] ?? '')
        : null;
    final firstBuffer = firstArrival == null || followingDeparture == null
        ? null
        : followingDeparture.difference(firstArrival).inSeconds -
              transferWalk(rides[1]);
    final next = connection;
    final missedWhileWaiting =
        next != null &&
        !onboard &&
        (confirmedMiss || (timeBuffer(next, DateTime.now()) ?? 120) < 60);
    final after = legs
        .skip(legs.indexOf(leg) + 1)
        .takeWhile((l) => !_rideLeg(l))
        .where((l) => l['mode'] == 'WALK' && _points(l).length >= 2);
    final before = legs
        .take(legs.indexOf(leg))
        .toList()
        .reversed
        .takeWhile((l) => !_rideLeg(l))
        .where((l) => l['mode'] == 'WALK' && _points(l).length >= 2)
        .toList()
        .reversed;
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
              if ((lateness ?? 0) > 0) ...[
                _StatePanel(
                  icon: Icons.schedule,
                  title: '已抵達目的地',
                  detail: after.isEmpty
                      ? target
                      : _name(_points(after.last).last, '終點'),
                  status: _TransitStatus.tight,
                ),
                _InfoStrip(
                  "${taipei(completedAt!.toIso8601String())} 抵達 · 比原訂晚 $lateness 分鐘",
                  icon: Icons.flag,
                ),
                const SizedBox(height: 16),
              ] else
                _StationHeader(
                  arrived: true,
                  time: completedAt == null
                      ? null
                      : taipei(completedAt!.toIso8601String()),
                  title: after.isEmpty
                      ? target
                      : _name(_points(after.last).last, '終點'),
                  detail: lateness == null
                      ? '行程完成'
                      : lateness == 0
                      ? '於原訂時間內抵達'
                      : '比原訂早 ${-lateness} 分鐘',
                ),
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
              if (connection case final next?) ...transferWidgets(next),
              if (firstBuffer != null)
                _InfoStrip(
                  firstBuffer < 60
                      ? '表定轉乘緩衝不足'
                      : firstBuffer < 120
                      ? '下一段需快步 · 表定緩衝 ${firstBuffer ~/ 60} 分'
                      : '下一段接得上 · 表定緩衝 ${firstBuffer ~/ 60} 分',
                  icon: firstBuffer < 120
                      ? Icons.warning_amber
                      : Icons.check_circle_outline,
                  status: firstBuffer < 60
                      ? _TransitStatus.missed
                      : firstBuffer < 120
                      ? _TransitStatus.tight
                      : _TransitStatus.ready,
                ),
              if (!onboard) ...[
                if (!missedWhileWaiting)
                  _RideClockCard(
                    part == 0 ? '表定發車倒數' : '下一段表定發車倒數',
                    boardingMinutes,
                    departure == null
                        ? '請以站牌或月臺資訊為準'
                        : "${taipei(departure.toIso8601String())} · ${_name(stops.first, '上車站')}",
                  ),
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
                _RideClockCard(
                  atEnd
                      ? '預估到站，請確認現場站名'
                      : "下一站 · ${_name(stops[index + 1], '未提供站名')}",
                  remains,
                  '預估至 $target · $source',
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
                _SectionBand('本段站序'),
                Card(
                  child: Column(
                    children: [
                      for (final (i, p) in stops.indexed)
                        ListTile(
                          dense: true,
                          leading: Icon(
                            i < index
                                ? Icons.check_circle
                                : i == index
                                ? Icons.radio_button_checked
                                : Icons.circle_outlined,
                            color: i <= index
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurfaceVariant,
                            size: 19,
                          ),
                          title: Text(_name(p, '第 ${i + 1} 站')),
                          trailing: i == index ? const Text('目前') : null,
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
