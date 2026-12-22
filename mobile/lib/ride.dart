part of 'main.dart';

bool freshIncoming(Json? response, DateTime now) {
  final observed = _time(response?['incomingObservedAt']);
  return observed != null &&
      !observed.isBefore(now.subtract(const Duration(seconds: 90))) &&
      !observed.isAfter(now.add(const Duration(seconds: 15)));
}

int remainingToTransfer(
  int seconds,
  Json? response,
  DateTime now, {
  required bool onboard,
}) {
  if (!onboard) return 0;
  final arrival = _time(response?['incomingArrival']);
  if (arrival == null || !freshIncoming(response, now)) {
    return seconds;
  }
  final estimate = (arrival.difference(now).inMilliseconds / 1000).ceil();
  return estimate > seconds ? estimate : seconds;
}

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
    this.tripKey,
    this.goal,
    required this.legs,
    required this.demo,
    required this.save,
    required this.query,
    required this.speed,
    this.modes,
    this.restored,
    this.reminders,
  });
  final String? tripKey;
  final DateTime? goal;
  final Json? restored, reminders;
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
  bool get stopReminder => widget.reminders?['stop'] != false;
  int? dismissedAt;
  bool missedSent = false;
  late bool watch = widget.reminders?['missed'] ?? true;
  bool monitoring = false;
  bool get canWatch =>
      !widget.demo && Platform.isAndroid && transfer && offsets.isNotEmpty;
  bool foreground = true;
  bool get backgroundGps => Platform.isAndroid && gps && notifications;
  bool exact = false;
  void persist() {
    if (done || token.isEmpty) return;
    widget.save({
      'version': 1,
      if (widget.tripKey != null) 'tripKey': widget.tripKey,
      if (widget.goal != null) 'goal': widget.goal!.toUtc().toIso8601String(),
      'savedAt': appNow().toUtc().toIso8601String(),
      'legs': [
        for (final l in legs) Map<String, dynamic>.of(l)..remove('footPath'),
      ],
      'demo': widget.demo,
      'reminders': widget.reminders,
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
      if (transferError != null) 'transferInterrupted': true,
      'watch': watch,
      'transferWalkConfirmed': transferWalkConfirmed,
      'transferStartPoint': transferStartPoint,
    });
  }

  DateTime? completedAt;
  void finish() {
    completedAt = appNow().toUtc();
    stopGps();
    timer?.cancel();
    call('cancel');
    widget.save(null);
    setState(() => done = true);
  }

  Future<void> checkExact() async {
    final allowed = await call('exact');
    if (!mounted || allowed == exact) return;
    setState(() => exact = allowed);
    if (onboard && notifications && !warned && boarded != null) {
      await schedule(boarded!);
    }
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
      boarded == null ? 0 : appNow().difference(boarded!).inSeconds;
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
      if (saved['transferInterrupted'] == true) {
        transferError = '即時資料中斷，暫依表定班次估算';
      }
      watch = saved['watch'] ?? watch;
      transferWalkConfirmed = saved['transferWalkConfirmed'] == true;
      transferStartPoint = saved['transferStartPoint'] as Json?;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !onboard) return;
        tick();
        if (!warned && index < stops.length - 1 && notifications) {
          unawaited(schedule(boarded!));
        }
        unawaited(startWatch());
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
    if (!Platform.isAndroid && !_iosRide) return false;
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
      await _prepareLocation();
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
                            notificationTitle: '搭搭虎 · 公車到站提醒',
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
                  appNow().difference(p.timestamp).inSeconds > 30) {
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
    var request =
        (stopReminder && (!_iosRide || offsets.isNotEmpty)) ||
        (canWatch && watch);
    if (request &&
        (Platform.isAndroid || _iosRide) &&
        owner != null &&
        !owner.explainedNotifications) {
      request = await _permissionGuide(context, location: false);
      if (!mounted) return;
      if (request) {
        owner.explainedNotifications = true;
        owner.widget.prefs?.setBool('explainedNotifications', true);
      }
    }
    final enabled = request && await call('enable');
    if (!mounted) return;
    final now = appNow();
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
    unawaited(startWatch());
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
        if (stopReminder && warning >= 0)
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
    if (warned || !stopReminder) return;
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
        boarded = appNow().subtract(Duration(seconds: offsets[index]));
        unawaited(startWatch());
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
    if (times.isEmpty) return null;
    final scheduled = (times.last - elapsed).clamp(0, times.last);
    return remainingToTransfer(
      scheduled,
      transferResponse,
      appNow(),
      onboard: onboard,
    );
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
  DateTime? alternativesChecked;
  Json? transferResponse, transferStartPoint;
  String? transferError;

  void resetTransfer() {
    transferVersion++;
    missedSent = false;
    checkingTransfer = confirmedMiss = transferWalkConfirmed = false;
    lastTransferCheck = null;
    alternativesChecked = null;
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

  Json? serviceDetails(Json ride) {
    final board = transferPoint(ride, first: true);
    final alight = transferPoint(ride, first: false);
    final departure = _time(ride['scheduledDepart'] ?? ride['depart']);
    if (board == null || alight == null || departure == null) return null;
    return {
      'mode': ride['mode'],
      'name': ride['name'],
      'city': ride['city'],
      'headsign': ride['headsign'],
      'serviceNumber': ride['serviceNumber'],
      'departure': departure.toUtc().toIso8601String(),
      'arrival': ride['scheduledArrive'] ?? ride['arrive'],
      'board': board,
      'alight': alight,
    };
  }

  Json? get incoming => onboard && leg['mode'] == 'TRA' && secondsToAlight != 0
      ? serviceDetails(leg)
      : null;

  Future<void> startWatch() async {
    if (!liveEnabled) return;
    if (!onboard || !canWatch || !watch || !notifications || boarded == null) {
      return;
    }
    final next = rides[part + 1];
    final service = serviceDetails(next);
    final origin = transferOrigin();
    if (service == null || origin == null) return;
    final end = boarded!.add(Duration(seconds: offsets.last));
    final deadline = end.add(const Duration(minutes: 15));
    if (deadline.isBefore(appNow()) || offsets.last > 10800) return;
    final key = token;
    final ok = await call('watchTransfer', {
      'payload': jsonEncode({
        'token': key,
        'alight': end.millisecondsSinceEpoch,
        'until': deadline.millisecondsSinceEpoch,
        'url': '$_apiBase/api/v1/journey/transfer',
        'body': {
          'origin': origin,
          'destination': service['alight'],
          'connection': service,
          'incoming': incoming,
          'walkSeconds': transferWalk(next),
          'findAlternatives': false,
        },
      }),
    });
    if (mounted && onboard && token == key) setState(() => monitoring = ok);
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
    final checked = alternativesChecked;
    if (checked != null &&
        now.difference(checked) >= const Duration(minutes: 2)) {
      return false;
    }
    if ((plan['legChecks'] as List? ?? []).whereType<Json>().any(
      (check) => check['status'] == 'SUSPENDED',
    )) {
      return false;
    }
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
    final now = appNow();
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
        now.difference(last).inSeconds < (ready <= 180 ? 25 : 45)) {
      return;
    }
    final generation = transferVersion;
    final wasInterrupted = transferError != null;
    final keepOptions = !force && alternatives.any((plan) => canUse(plan, now));
    setState(() {
      checkingTransfer = true;
      lastTransferCheck = now;
    });
    try {
      final response = await widget.query('journey/transfer', {
        'incoming': ?incoming,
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
          'city': next['city'],
          'departure':
              next['scheduledDepart'] ?? departure.toUtc().toIso8601String(),
          'arrival': next['scheduledArrive'] ?? next['arrive'],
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
          response['excludedSuspended'] =
              transferResponse?['excludedSuspended'];
        } else {
          alternativesChecked =
              DateTime.tryParse(response['checkedAt'] ?? '') ?? appNow();
        }
        transferError = null;
        transferResponse = response;
        if (!monitoring &&
            !missedSent &&
            widget.reminders?['missed'] == true &&
            response['assessment']['status'] == 'MISSED') {
          missedSent = true;
          unawaited(
            _journeyNotice(
              '轉乘接不上',
              "趕不上 ${next['name']}，請查看替代方案。",
              resumeRide: true,
              segment: part + 1,
              segments: rides.length,
              rides: rides,
            ),
          );
        }
      });
    } catch (_) {
      if (mounted && generation == transferVersion) {
        setState(() => transferError = '暫時無法更新轉乘資料。');
      }
    } finally {
      if (mounted && generation == transferVersion) {
        setState(() => checkingTransfer = false);
        if (wasInterrupted != (transferError != null)) {
          persist();
        }
      }
    }
  }

  void chooseAlternative(Json plan) {
    if (onboard || !canUse(plan, appNow())) return;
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

  // Only the offline three-leg example has a recorded follow-up train.
  List<Json> demoConnections(Json next) {
    if (liveEnabled ||
        !widget.demo ||
        next['name'] != '區間車 1142' ||
        rides.length != 3 ||
        !identical(next, rides[1]) ||
        legs.any(
          (l) => _time(l['depart']) == null || _time(l['arrive']) == null,
        )) {
      return [];
    }
    final base = _Plan({
      'legs': legs,
      'totalDurationMinutes':
          _time(
            legs.last['arrive'],
          )?.difference(_time(legs.first['depart']) ?? appNow()).inMinutes ??
          0,
      'arrival': legs.last['arrive'],
    });
    final cut = legs.indexOf(rides.first) + 1;
    return [
      for (final plan in _previewNeighbors(base))
        if (plan.row['demoChangeIndex'] == 1 &&
            plan.rides[1]['name'] != '區間車 1128')
          {
            'routeTitle': plan.rides[1]['name'],
            'legs': plan.legs.skip(cut).toList(),
            'departure': plan.rides[1]['depart'],
            'arrival': plan.row['arrival'],
          },
    ];
  }

  List<Widget> transferWidgets(Json next) {
    final now = appNow();
    final buffer = timeBuffer(next, now);
    final suspended =
        transferResponse?['assessment']?['basis'] == 'TDX_SUSPENDED' &&
        lastTransferCheck != null &&
        now.difference(lastTransferCheck!) < const Duration(minutes: 2);
    final ended =
        transferResponse?['assessment']?['basis'] == 'TDX_SERVICE_ENDED' &&
        lastTransferCheck != null &&
        now.difference(lastTransferCheck!) < const Duration(minutes: 2);
    final missed =
        ended || suspended || confirmedMiss || (buffer != null && buffer < 60);
    final status = missed
        ? _TransitStatus.missed
        : transferError != null || buffer == null
        ? _TransitStatus.unknown
        : buffer < 120
        ? _TransitStatus.tight
        : _TransitStatus.ready;
    final live = transferResponse?['assessment']?['live'] as Json?;
    final observed = DateTime.tryParse(live?['observedAt'] ?? '');
    final liveDeparture = DateTime.tryParse(live?['departure'] ?? '');
    final source = switch (live?['source']) {
      'TDX_TRA' => 'TDX 臺鐵同車次 ${live?['serviceNumber'] ?? ''}'.trim(),
      'TDX_METRO' => 'TDX 北捷同方向',
      'TDX_BUS' => 'TDX 公車同方向',
      _ => 'TDX',
    };
    final precaution = transferResponse?['precaution'] as String?;
    final choices = widget.demo && missed
        ? demoConnections(next)
        : alternatives;
    final visible = missed || precaution != null
        ? choices.where((plan) => canUse(plan, now)).toList()
        : <Json>[];
    final message = switch (transferResponse?['alternativesStatus']) {
      'RATE_LIMITED' => 'TDX 查詢暫時受限，稍後會重試。',
      'UNAVAILABLE' => 'TDX 路線規劃暫時無法使用。',
      'NO_OPTIONS' => '目前沒有符合轉乘時間的替代方案。',
      'SUSPENDED_OPTIONS' => '已排除停駛或取消停靠的路線，目前無可顯示的替代方案。',
      _ => '會以轉乘點查詢可接續的班次。',
    };
    return [
      _InfoStrip(
        ended
            ? '末班車已過 · ${next['name']}，已重新查詢接續路線'
            : suspended
            ? '官方標示原班次停駛或取消停靠 · ${next['name']}'
            : missed
            ? '趕不上原班次 · ${_hm(_time(next['depart']))} ${next['name']}'
            : transferError != null
            ? '依時刻表推估 · ${next['name']}，請以現場為準'
            : '下一段 ${next['name']} · ${buffer == null
                  ? '暫無足夠時刻'
                  : buffer < 120
                  ? '需快步 · 緩衝 ${buffer ~/ 60} 分'
                  : '接得上 · 緩衝 ${buffer ~/ 60} 分'}',
        status: status,
        icon: missed ? Icons.warning_amber : Icons.schedule,
      ),
      if (suspended && transferResponse?['suspensionDetail'] is String)
        _InfoStrip(transferResponse!['suspensionDetail']),
      if (!suspended && !missed)
        Wrap(
          spacing: 16,
          children: [
            if (_time(next['depart']) case final scheduled?)
              Text(
                '表定 ${_hm(scheduled)}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            if (transferWalk(next) > 0)
              Text('轉乘步行約 ${(transferWalk(next) / 60).ceil()} 分'),
          ],
        ),
      if (buffer != null && !suspended)
        Text(
          '扣除剩餘車程與步行後，${buffer < 0 ? '差' : '剩'} ${(buffer.abs() / 60).ceil()} 分 · 預留 1 分鐘上車',
        ),
      if (transferResponse?['incomingDelayMinutes'] case final int delay)
        if (delay > 0 && freshIncoming(transferResponse, now))
          Text('TDX 臺鐵 · 搭乘班次晚 $delay 分鐘，已重算轉乘時間'),
      if (observed != null &&
          liveDeparture != null &&
          now.difference(observed).inSeconds <= 90)
        Text(
          '$source · ${taipei(liveDeparture.toIso8601String())} · 更新 ${taipei(observed.toIso8601String())}',
        )
      else if (!widget.demo && !suspended)
        const Text('依表定班次及目前行程進度估算'),
      if (widget.demo && missed && visible.isEmpty)
        const _InfoStrip('目前沒有可用的示範改接班次。'),
      if (!widget.demo || visible.isNotEmpty) ...[
        if (checkingTransfer) const LinearProgressIndicator(),
        if (transferError != null) Text(transferError!),
        if (precaution != null) _InfoStrip(precaution),
        if (missed || precaution != null) ...[
          const _SectionBand('替代方案'),
          if (visible.isEmpty)
            Text(checkingTransfer ? '查詢 TDX 接續路線中…' : message)
          else
            _InfoStrip(
              widget.demo ? '示範改接方案 · 確認後才更換' : 'TDX MaaS 表定方案 · 各乘車段列出停駛核對結果。',
            ),
          if ((transferResponse?['excludedSuspended'] as int? ?? 0) > 0)
            Text('已排除 ${transferResponse!['excludedSuspended']} 個含停駛或取消停靠的方案'),
          for (final plan in visible)
            Card(
              child: ListTile(
                leading: const _ModeIcon(Icons.alt_route),
                title: Text(plan['routeTitle']),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "${taipei(plan['departure'])} 出發 → ${taipei(plan['arrival'])} 抵達",
                    ),
                    if (_time(plan['arrival']) case final at?)
                      TextButton.icon(
                        onPressed: () => _shareArrival(
                          context,
                          at,
                          widget.goal,
                          demo: widget.demo,
                        ),
                        icon: const Icon(Icons.ios_share, size: 18),
                        label: const Text('分享抵達時間'),
                      ),
                    for (final check
                        in (plan['legChecks'] as List? ?? []).whereType<Json>())
                      Text(alternativeCheckLabel(plan, check)),
                  ],
                ),
                trailing: FilledButton.tonal(
                  onPressed: onboard ? null : () => chooseAlternative(plan),
                  child: Text(onboard ? '下車後採用' : '採用'),
                ),
              ),
            ),
        ],
        if (!widget.demo)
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

  String alternativeCheckLabel(Json plan, Json check) {
    final legs = plan['legs'] as List;
    final index = check['legIndex'];
    final label = index is int && index >= 0 && index < legs.length
        ? legs[index]['name']
        : '乘車段';
    final train = check['trainNo'];
    final status = check['status'] == 'CHECKED' ? '已核對' : '待確認';
    return '$label${train == null ? '' : ' · $train 次'} · $status · ${check['detail']}';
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
    final progress = times.last - secondsToAlight!;
    final i = times.lastIndexWhere((s) => s <= progress);
    if (i > index) advance(i, '時間推算');
    if (index < stops.length - 1 && elapsed >= rideWarning(times)) notify();
    if (foreground) setState(() {});
  }

  void leave() {
    final previous = transferResponse;
    final checked = alternativesChecked;
    final wasMonitoring = monitoring;
    monitoring = false;
    expandedStops = false;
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
        // The transfer stop is unchanged. Retain verified options while rechecking.
        if (previous != null && checked != null) {
          alternativesChecked = checked;
          transferResponse = {...previous}
            ..remove('incomingArrival')
            ..remove('incomingObservedAt')
            ..remove('incomingDelayMinutes');
          missedSent =
              wasMonitoring && previous['assessment']?['status'] == 'MISSED';
        }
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

  bool expandedStops = false;
  bool showEstimate = false;

  Widget rideOverview(int? minutes, bool atEnd) {
    final left = stops.length - index - 1;
    final estimated = source == '時間推算';
    final imminent = left == 1 && stops.length > 2;
    final route = leg['mode'] == 'BUS'
        ? leg['name']
              .toString()
              .split(' · ')
              .first
              .replaceFirst(RegExp(r'^公車 +'), '')
        : leg['name'];
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 23),
      clipBehavior: Clip.antiAlias,
      foregroundDecoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment.bottomRight,
          radius: .86,
          colors: [
            Colors.transparent,
            Colors.white12,
            Colors.transparent,
            Colors.transparent,
            Colors.white12,
            Colors.transparent,
          ],
          stops: [.82, .828, .836, .988, .994, 1],
        ),
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          colors: [Color(0xff00585f), Color(0xff00777f)],
          end: Alignment.bottomRight,
        ),
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: Colors.white, height: 1.32, fontSize: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  leg['mode'] == 'BUS' ? Icons.directions_bus : Icons.train,
                  color: Colors.white,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    route.toString(),
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white12,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    child: Text(
                      estimated
                          ? '時間推估'
                          : source == '手動'
                          ? '手動校正'
                          : source,
                    ),
                  ),
                ),
              ],
            ),
            if (!imminent)
              const Divider(color: Colors.white30, height: 30)
            else
              const SizedBox(height: 12),
            Text(
              atEnd
                  ? (estimated ? '預估已到站 · 請確認站名' : '已到下車站 · 請確認站名')
                  : imminent
                  ? '下一站下車'
                  : '下車站',
            ),
            Text(
              target,
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w900,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 10),
            if (atEnd)
              Text(
                transfer
                    ? '下車後轉乘 ${rides[part + 1]["name"]}。'
                    : '安全下車後，請按「我已下車」。',
              )
            else if (imminent && minutes != null)
              Text(
                [
                  if (_time(leg['arrive']) case final arrival?)
                    '預計 ${_hm(arrival)} 抵達',
                  minutes > 0 ? '約 $minutes 分鐘' : '即將到站，請核對站名',
                ].join(' · '),
              )
            else if (minutes == null) ...[
              const Text('目前無法預估到站時間，請依廣播手動校正'),
              const Divider(color: Colors.white30, height: 32),
              Row(
                children: [
                  const Text(
                    '目前位置',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _name(stops[index], '未提供站名'),
                      textAlign: TextAlign.end,
                    ),
                  ),
                ],
              ),
            ] else ...[
              Text(
                [
                  if (_time(leg['arrive']) case final arrival?)
                    '預計 ${_hm(arrival)} 抵達',
                  if (!imminent && stops.length > 2)
                    '下一站 · ${_name(stops[index + 1], "未提供站名")}',
                ].join(' · '),
              ),
              const Divider(color: Colors.white30, height: 32),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (stops.length > 2) ...[
                    Expanded(child: progressValue('剩餘站數', left, '站')),
                    const SizedBox(
                      height: 49,
                      child: VerticalDivider(color: Colors.white30, width: 24),
                    ),
                  ],
                  Expanded(
                    child: minutes > 0
                        ? progressValue('預估剩餘', minutes, '分')
                        : const Text('即將到站，請核對站名'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget progressValue(String label, int value, String unit) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: const TextStyle(fontSize: 13)),
      Text.rich(
        TextSpan(
          text: '$value',
          children: [
            TextSpan(text: ' $unit', style: const TextStyle(fontSize: 14)),
          ],
        ),
        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 26),
      ),
    ],
  );

  Widget approachingPanel(List<int> times) {
    final colors = Theme.of(context).colorScheme;
    final start = boarded;
    final last = stops.length - 1;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          ListTile(
            dense: true,
            leading: _TransportBadge(
              leg['mode'] == 'BUS'
                  ? 0
                  : leg['mode'] == 'TRA'
                  ? 2
                  : 1,
            ),
            title: Text('第 ${part + 1} 段 · 乘車中'),
            subtitle: Text(
              "${_service(leg)}　往 $target",
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            trailing: const Text('推估時間'),
          ),
          const Divider(height: 1),
          for (final (i, p) in stops.indexed)
            if (expandedStops || i == 0 || i >= index - 1)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    SizedBox(
                      width: 52,
                      child: Text(
                        start != null && i < times.length
                            ? _hm(start.add(Duration(seconds: times[i])))
                            : '—',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    SizedBox(
                      width: 26,
                      height: 40,
                      child: CustomPaint(
                        painter: _RideLink(
                          first: i == 0,
                          last: i == last,
                          color: colors.primary,
                        ),
                        child: Center(
                          child: Icon(
                            i == index
                                ? (leg['mode'] == 'BUS'
                                      ? Icons.directions_bus_outlined
                                      : Icons.train_outlined)
                                : i == last
                                ? Icons.flag
                                : Icons.circle,
                            size: i == index ? 18 : 10,
                            color: i < index ? colors.outline : colors.primary,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Text(
                          _name(p, '第 ${i + 1} 站'),
                          style: TextStyle(
                            fontWeight: i >= index
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                        ),
                      ),
                    ),
                    if (i == 0 || i == last || i == index)
                      Text(
                        i == 0
                            ? '上車'
                            : i == last
                            ? '下車'
                            : source == '時間推算'
                            ? '預估位置'
                            : '目前位置',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                  ],
                ),
              )
            else if (i == 1)
              TextButton(
                onPressed: () => setState(() => expandedStops = true),
                child: Text('展開 ${index - 2} 個已過站點'),
              ),
          if (expandedStops && index > 2)
            TextButton(
              onPressed: () => setState(() => expandedStops = false),
              child: const Text('收合站序'),
            ),
        ],
      ),
    );
  }

  Widget transferSummary(Json ride) {
    final theme = Theme.of(context);
    final points = _points(ride);
    final buffer = timeBuffer(ride, appNow());
    final minutes = buffer == null ? null : buffer ~/ 60;
    return _JourneyPanel([
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        children: [
          Text(
            _service(ride),
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          if (minutes != null)
            _TimeLabel(
              text: minutes < 1
                  ? '接不上'
                  : minutes < 2
                  ? '需快步'
                  : '接得上',
              danger: minutes < 1,
              tight: minutes < 2,
              chip: true,
            ),
        ],
      ),
      const Divider(),
      IntrinsicHeight(
        child: Row(
          children: [
            for (final (heading, value) in [
              ('${_name(points.first, "上車站")}開車', _hm(_time(ride['depart']))),
              ('步行後剩餘', minutes == null ? '—' : '$minutes 分'),
            ])
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(heading),
                    Text(
                      value,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      const Divider(),
      _StationStep(
        _name(points.first, '上車站'),
        first: true,
        description: '往${_name(points.last, "目的地")} · 請依站內看板候車',
      ),
      _StationStep(_name(points.last, '下車站'), last: true, description: '下車'),
    ]);
  }

  Widget stationPanel() {
    final last = stops.length - 1;
    final visible = <int>{0, index - 1, index, index + 1, last};
    final collapsible = stops.length > 5 || (index == last && last > 3);
    void toggle() => setState(() => expandedStops = !expandedStops);
    return _JourneyPanel([
      Row(
        children: [
          const Expanded(
            child: Text(
              '本段站序',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
          ),
          if (collapsible)
            TextButton(
              onPressed: toggle,
              child: Text(expandedStops ? '收合站序' : '全部站序'),
            ),
        ],
      ),
      Column(
        children: [
          for (final (i, p) in stops.indexed)
            if (expandedStops || !collapsible || visible.contains(i))
              _StationStep(
                _name(p, '第 ${i + 1} 站'),
                first: i == 0,
                last: i == last,
                past: i < index,
                active: i == index,
                icon: i == index
                    ? (leg['mode'] == 'BUS'
                          ? Icons.directions_bus_outlined
                          : Icons.train)
                    : i == last
                    ? Icons.flag
                    : null,
                description: i == index
                    ? (source == '時間推算' ? '預估位置' : '目前位置')
                    : i == 0
                    ? '上車站'
                    : null,
                trailing: i == last
                    ? Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Theme.of(
                            context,
                          ).colorScheme.primary.withAlpha(36),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Text(
                          '下車站',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.primary,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      )
                    : null,
              )
            else if (visible.contains(i - 1))
              _StationStep(
                i < index ? '其他已過站點' : '其他沿途站點',
                past: i < index,
                description: '展開查看沿途站名',
                onTap: toggle,
                trailing: const Icon(Icons.keyboard_arrow_down),
              ),
        ],
      ),
    ]);
  }

  Widget rideActions(bool atEnd, Json? finalWalk) {
    final connecting = part > 0 && !walking && !onboard;
    final actionStyle =
        connecting && Theme.of(context).brightness == Brightness.light
        ? FilledButton.styleFrom(
            minimumSize: const Size(0, 50),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          )
        : Theme.of(context).brightness == Brightness.dark
        ? FilledButton.styleFrom(
            backgroundColor: const Color(0xff067c84),
            foregroundColor: Colors.white,
            minimumSize: const Size(0, 52),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          )
        : null;
    final manual =
        onboard && !atEnd && !walking && _time(leg['arrive']) == null;
    final primary = manual
        ? FilledButton.icon(
            onPressed: () => advance(index + 1, '手動校正'),
            icon: const Icon(Icons.chevron_right),
            label: const Text(
              '已到下一站',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          )
        : walking
        ? FilledButton.icon(
            style: actionStyle,
            onPressed: finish,
            icon: const Icon(Icons.flag),
            label: const Text('確認抵達目的地'),
          )
        : onboard
        ? FilledButton.icon(
            style: actionStyle,
            onPressed: leave,
            icon: const Icon(Icons.check),
            label: Text(
              transfer ? '已下車，前往轉乘' : '我已下車',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          )
        : FilledButton.icon(
            style: actionStyle,
            onPressed: starting ? null : board,
            icon: const Icon(Icons.notifications_active_outlined),
            label: const Text('已上車，開始提醒'),
          );
    final secondary = manual
        ? FilledButton.tonal(
            style: FilledButton.styleFrom(
              minimumSize: const Size(100, 50),
              padding: const EdgeInsets.symmetric(horizontal: 14),
            ),
            onPressed: leave,
            child: Text(transfer ? '已下車，前往轉乘' : '我已下車'),
          )
        : walking && finalWalk != null
        ? OutlinedButton.icon(
            onPressed: () => _showSegment(context, finalWalk, widget.demo),
            icon: const Icon(Icons.directions_walk),
            label: const Text('步行導引'),
          )
        : onboard && !atEnd
        ? OutlinedButton.icon(
            onPressed: () => advance(index + 1, '手動校正'),
            icon: const Icon(Icons.skip_next),
            label: const Text('下一站'),
          )
        : null;
    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: LayoutBuilder(
            builder: (context, box) {
              if (secondary == null) {
                return ConstrainedBox(
                  constraints: BoxConstraints(minHeight: 50),
                  child: SizedBox(width: double.infinity, child: primary),
                );
              }
              if (box.maxWidth < MediaQuery.textScalerOf(context).scale(316)) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [secondary, primary],
                );
              }
              return Row(
                children: [
                  secondary,
                  const SizedBox(width: 10),
                  Expanded(child: SizedBox(height: 50, child: primary)),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final expected = widget.goal;
    final lateness = expected == null
        ? null
        : completedAt?.difference(expected).inMinutes;
    final theme = Theme.of(context);
    final times = offsets;
    final atEnd = index == stops.length - 1;
    final remains = times.isEmpty
        ? null
        : ((secondsToAlight ?? 0) / 60).ceil().clamp(0, 1440);
    final departure = DateTime.tryParse(leg['depart'] ?? '');
    final boardingMinutes = departure == null
        ? null
        : (departure.difference(appNow()).inSeconds / 60).ceil().clamp(0, 1440);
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
    final option = next != null && !onboard && confirmedMiss
        ? (widget.demo ? demoConnections(next) : alternatives)
              .where((p) => canUse(p, appNow()))
              .firstOrNull
        : null;
    final missedConnection =
        next != null &&
        (confirmedMiss || (timeBuffer(next, appNow()) ?? 120) < 60);
    final missedWhileWaiting =
        next != null &&
        !onboard &&
        (confirmedMiss || (timeBuffer(next, appNow()) ?? 120) < 60);
    final after = legs
        .skip(legs.indexOf(leg) + 1)
        .takeWhile((l) => !_rideLeg(l))
        .where((l) => l['mode'] == 'WALK' && _points(l).length >= 2);
    final lastWalk = after.length == 1 ? after.single : null;
    final walkHints = lastWalk?['footPath']?['steps'] as List? ?? const [];
    final walkingTo = lastWalk == null
        ? null
        : _name(_points(lastWalk).last, '目的地');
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
      title: Text(l['meters'] == null ? '步行導引' : "步行導引 · ${l['meters']} m"),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _showSegment(context, l, widget.demo),
    );
    final scheduledStart = _time(legs.first['depart']);
    final elapsed = scheduledStart == null
        ? null
        : completedAt?.difference(scheduledStart).inMinutes;
    final alert = onboard && !done && warned && !atEnd && dismissedAt != part;
    final imminent = alert && stops.length - index == 2;
    final compact = imminent && transfer && remains != null && remains > 1;
    final banner = imminent && !compact && theme.brightness == Brightness.light;
    final transferInfo =
        next != null &&
            !done &&
            !walking &&
            (!banner || missedConnection || transferError != null)
        ? transferWidgets(next)
        : const <Widget>[];
    final showMissedStops =
        onboard &&
        (missedConnection || transferError != null) &&
        !alert &&
        !atEnd &&
        stops.length > 2;
    final handoff =
        onboard &&
        atEnd &&
        next != null &&
        transfer &&
        !done &&
        !walking &&
        !missedConnection &&
        transferError == null &&
        _points(next).length >= 2 &&
        timeBuffer(next, appNow()) != null;
    final showStationPanel = onboard && !compact && !banner && !showMissedStops;
    Widget boardingStops() {
      final first = stops.first, last = stops.last;
      return _JourneyPanel([
        _StationStep(
          _name(first, '上車站'),
          first: true,
          icon: Icons.directions_bus_outlined,
          description: '上車站',
          trailing: Text(_hm(departure)),
        ),
        if (stops.length > 2)
          if (expandedStops)
            for (final p in stops.skip(1).take(stops.length - 2))
              _StationStep(_name(p, '沿途站'))
          else
            TextButton.icon(
              onPressed: () => setState(() => expandedStops = true),
              icon: const Icon(Icons.expand_more),
              label: Text('沿途 ${stops.length - 2} 站'),
            ),
        _StationStep(
          _name(last, '下車站'),
          last: true,
          icon: Icons.flag,
          description: '下車站',
          trailing: Text(_hm(_time(leg['arrive']))),
        ),
        if (expandedStops && stops.length > 2)
          TextButton(
            onPressed: () => setState(() => expandedStops = false),
            child: const Text('收合站序'),
          ),
      ]);
    }

    final skipInfo =
        compact || missedWhileWaiting || (!alert && onboard && missedConnection)
        ? 1
        : 0;
    final waitingTransfer =
        !onboard && !missedWhileWaiting && part > 0 && !walking && !done;
    final urgentTransfer =
        !onboard &&
        !missedWhileWaiting &&
        part > 0 &&
        next != null &&
        (timeBuffer(next, appNow()) ?? 120) < 120;
    late final countdown = _RideClockCard(
      boarding: part == 0 && rides.length > 1,
      urgent:
          (firstBuffer != null && firstBuffer < 120) ||
          (next != null && (timeBuffer(next, appNow()) ?? 120) < 120),
      part == 0
          ? rides.length > 1
                ? '第 1 / ${rides.length} 段 · ${leg["name"]}'
                : '表定發車倒數'
          : transferError != null
          ? '依時刻表推估 · 距發車'
          : urgentTransfer
          ? '需快步 · 下一段表定發車倒數'
          : '下一段表定發車倒數',
      boardingMinutes,
      departure == null
          ? '請以站牌或月臺資訊為準'
          : "${taipei(departure.toIso8601String())} · ${_name(stops.first, '上車站')}",
    );
    final metrics = _Metrics([
      if (elapsed != null && elapsed >= 0) ('全程（依表定出發）', '$elapsed 分'),
      ('乘車段數', '${rides.length} 段'),
      ('轉乘', '${rides.length - 1} 次'),
    ]);
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: alert ? 56 : _v11ToolbarHeight(context),
        titleSpacing: 0,
        titleTextStyle: theme.textTheme.titleLarge?.copyWith(
          color: Colors.white,
          fontSize: 18,
          fontWeight: FontWeight.bold,
        ),
        actions: [
          if (waitingTransfer && before.isNotEmpty)
            IconButton(
              tooltip: '行程地圖',
              icon: const Icon(Icons.map_outlined),
              onPressed: () => _openRouteGuide(context, legs, widget.demo),
            ),
          if ((done ? completedAt : _time(legs.last['arrive'])) case final at?)
            IconButton(
              tooltip: '分享抵達時間',
              onPressed: !done && (missedConnection || transferError != null)
                  ? null
                  : () => _shareArrival(
                      context,
                      at,
                      widget.goal,
                      done: done,
                      demo: widget.demo,
                    ),
              icon: const Icon(Icons.ios_share),
            ),
          if (token.isNotEmpty && !done)
            TextButton(
              onPressed: () {
                finish();
                Navigator.pop(context);
              },
              child: const Text('結束行程', style: TextStyle(color: Colors.white)),
            ),
        ],
        title: handoff
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('轉乘導引'),
                  Text(
                    '第 ${part + 1} / ${rides.length} 段 · ${_name(_points(next).first, "上車站")} → ${_name(_points(next).last, "下車站")}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              )
            : waitingTransfer && before.isNotEmpty
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('接力導引'),
                  Text(
                    [
                      "${_name(_points(legs.first).firstOrNull ?? {}, '起點')} → ${_name(_points(legs.last).lastOrNull ?? {}, '終點')}",
                      if (_time(legs.last['arrive']) case final arrival?)
                        '預計 ${_hm(arrival)} 抵達',
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              )
            : Text(
                done
                    ? '接力完成'
                    : walking
                    ? (walkingTo == null ? '最後一段路' : '步行至 $walkingTo')
                    : onboard
                    ? '乘車進度'
                    : part > 0
                    ? '轉乘通知'
                    : rides.length > 1
                    ? '接力導引'
                    : '乘車提醒',
              ),
      ),
      bottomNavigationBar: done
          ? Material(
              color: theme.colorScheme.surface,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                  child: OverflowBar(
                    spacing: 10,
                    overflowSpacing: 6,
                    alignment: MainAxisAlignment.spaceBetween,
                    children: [
                      FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: Size(
                            MediaQuery.sizeOf(context).width *
                                (widget.tripKey == null ? .88 : .50),
                            50,
                          ),
                        ),
                        onPressed: () {
                          context
                              .findAncestorStateOfType<_GreenWayState>()!
                              .selectTab(4);
                          Navigator.popUntil(context, (r) => r.isFirst);
                        },
                        child: const Text('返回首頁'),
                      ),
                      if (widget.tripKey case final key?)
                        OutlinedButton.icon(
                          onPressed: () {
                            final owner = context
                                .findAncestorStateOfType<_GreenWayState>()!;
                            final pair = readPair(key);
                            owner.stopRevision++;
                            owner.route(pair.last, pair.first);
                            owner.selectTab(0);
                            Navigator.popUntil(context, (r) => r.isFirst);
                          },
                          icon: const Icon(Icons.swap_vert),
                          label: const Text('規劃返程'),
                        ),
                    ],
                  ),
                ),
              ),
            )
          : option != null
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: FilledButton(
                  onPressed: () => chooseAlternative(option),
                  child: Text(
                    '改搭 ${_hm(_time(option['departure']))} ${option['routeTitle']}',
                  ),
                ),
              ),
            )
          : missedWhileWaiting && confirmedMiss
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
                  onPressed: widget.demo
                      ? () => Navigator.of(context).maybePop()
                      : () => checkTransfer(force: true),
                  icon: const Icon(Icons.refresh),
                  label: Text(widget.demo ? '返回行程' : '更新轉乘'),
                ),
              ),
            )
          : rideActions(atEnd, after.firstOrNull),
      body: SafeArea(
        bottom: done,
        child: Column(
          children: [
            if (compact)
              Card(
                elevation: 4,
                margin: const EdgeInsets.symmetric(horizontal: 12),
                child: ListTile(
                  dense: true,
                  title: Text(
                    '下一站 · $target 下車',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                  leading: const _ModeIcon(Icons.notifications_active_outlined),
                  subtitle: Wrap(
                    children: [
                      Text(title),
                      if (transfer)
                        Text(' · 第 ${part + 1} / ${rides.length} 段'),
                    ],
                  ),
                  trailing: Text(
                    '預估剩 $remains 分',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  onTap: () => setState(() => dismissedAt = part),
                ),
              )
            else if (alert)
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * .28,
                ),
                child: SingleChildScrollView(
                  child: Card(
                    margin: const EdgeInsets.fromLTRB(14, 8, 14, 0),
                    elevation: banner ? 3 : 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                    color: theme.brightness == Brightness.dark
                        ? _TransitStatus.tight.background(theme.brightness)
                        : theme.colorScheme.surface,
                    child: ListTile(
                      dense: !banner,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: banner ? 6 : 0,
                      ),
                      visualDensity: banner ? null : VisualDensity.standard,
                      leading: banner
                          ? const _ModeIcon(Icons.notifications_active_outlined)
                          : const Icon(Icons.notifications_active_outlined),
                      title: Text(
                        title,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      isThreeLine: banner,
                      subtitle: Text(
                        imminent
                            ? '下一站 $target 下車${transfer ? " · 轉乘 ${rides[part + 1]['name']}" : ""}${banner ? "\n${widget.demo ? '示範行程 · ' : ''}${notifications ? '已啟用提醒' : '未啟用系統通知 · 請留在此頁'}" : ""}'
                            : message,
                      ),

                      trailing: IconButton(
                        tooltip: '收起提醒',
                        onPressed: () => setState(() => dismissedAt = part),
                        icon: const Icon(Icons.close),
                      ),
                    ),
                  ),
                ),
              ),
            Expanded(
              child: ListView(
                key: ValueKey((part, onboard, walking, done)),
                padding: const EdgeInsets.all(14),
                children: [
                  if (!done &&
                      !walking &&
                      rides.length > 1 &&
                      !alert &&
                      (!onboard || missedConnection || transferError != null))
                    _LegProgress(
                      rides.length,
                      missedConnection && onboard ? part + 1 : part,
                      missedConnection,
                    ),
                  if (waitingTransfer) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(0, 12, 0, 12),
                      child: Column(
                        children: [
                          Text(
                            transferError != null
                                ? '依時刻表推估 · 距發車'
                                : urgentTransfer
                                ? '需快步 · 緩衝約 ${((timeBuffer(next, appNow()) ?? 0) / 60).ceil()} 分'
                                : '下一段表定發車倒數',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 20,
                              color: urgentTransfer && transferError == null
                                  ? _TransitStatus.tight.foreground(
                                      theme.brightness,
                                    )
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          Text.rich(
                            TextSpan(
                              children: [
                                if (transferError != null)
                                  const TextSpan(
                                    text: '約 ',
                                    style: TextStyle(fontSize: 22),
                                  ),
                                TextSpan(
                                  text: boardingMinutes?.toString() ?? '—',
                                ),
                                const TextSpan(
                                  text: ' 分',
                                  style: TextStyle(fontSize: 22),
                                ),
                              ],
                            ),
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 76,
                              height: 1.17,
                              color: transferError != null
                                  ? theme.colorScheme.onSurface
                                  : urgentTransfer
                                  ? _TransitStatus.tight.foreground(
                                      theme.brightness,
                                    )
                                  : theme.colorScheme.primary,
                            ),
                          ),
                          Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 10,
                            runSpacing: 4,
                            children: [
                              Semantics(
                                label:
                                    "第 ${part + 1} / ${rides.length} 段 · ${leg['name']}",
                                excludeSemantics: true,
                                child: const Text('接續車'),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: _lineInk(leg),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  _service(leg),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              if (departure != null) Text(_hm(departure)),
                              if (before.isNotEmpty)
                                Text(
                                  '步行約 ${(before.fold<int>(0, (s, l) => s + transferWalkSeconds(l)) / 60).ceil()} 分',
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (missedWhileWaiting &&
                      !walking &&
                      !done &&
                      transferInfo.isNotEmpty)
                    transferInfo.first,
                  if (missedWhileWaiting &&
                      option != null &&
                      !walking &&
                      !done &&
                      _time(option['departure']) != null)
                    _RideClockCard(
                      '下一班 · ${option['routeTitle']}',
                      (_time(
                                option['departure'],
                              )!.difference(appNow()).inSeconds /
                              60)
                          .ceil()
                          .clamp(0, 1440),
                      '表定 ${_hm(_time(option['departure']))} 發車 · ${_hm(_time(option['arrival']))} 抵達',
                    ),
                  if (transferError != null &&
                      (widget.demo || waitingTransfer) &&
                      !done &&
                      alternatives.isEmpty)
                    _InfoStrip(
                      transferError!,
                      status: waitingTransfer ? _TransitStatus.tight : null,
                      icon: waitingTransfer
                          ? Icons.cloud_off_outlined
                          : Icons.info_outline,
                    ),
                  if (widget.restored != null && !done)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _InfoStrip(
                        onboard ? '已復原上次行程，請核對車上廣播與站名。' : '已復原上次行程 · 請核對目前站點',
                        icon: Icons.refresh,
                        highlight: true,
                      ),
                    ),
                  if (!alert &&
                      onboard &&
                      missedConnection &&
                      transferInfo.isNotEmpty)
                    transferInfo.first,

                  if (done) ...[
                    if ((lateness ?? 0) > 0) ...[
                      _StatePanel(
                        icon: Icons.schedule,
                        title: '${_hm(completedAt)} 抵達',
                        detail: after.isEmpty
                            ? target
                            : _name(_points(after.last).last, '終點'),
                        status: _TransitStatus.tight,
                      ),
                      _InfoStrip(
                        "比目標晚 $lateness 分 · 轉乘 ${rides.length - 1} 次",
                        icon: Icons.flag,
                      ),
                      const SizedBox(height: 16),
                      metrics,
                    ] else
                      _StationHeader(
                        arrived: true,
                        below: metrics,
                        time: completedAt == null
                            ? null
                            : taipei(completedAt!.toIso8601String()),
                        title: after.isEmpty
                            ? target
                            : _name(_points(after.last).last, '終點'),
                        detail: lateness == null
                            ? '行程完成'
                            : lateness == 0
                            ? '準時抵達'
                            : '比目標早 ${-lateness} 分鐘',
                      ),
                    const _SectionBand('這一趟'),
                    _JourneyPanel([
                      for (final (i, l) in rides.indexed) ...[
                        if (i > 0) const Divider(height: 1, indent: 38),
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          horizontalTitleGap: 10,
                          leading: CircleAvatar(
                            radius: 13,
                            backgroundColor: _lineInk(l),
                            child: Text(
                              '${i + 1}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          title: Text(
                            '${_service(l)} · ${_name(_points(l).first, "上車站")} → ${_name(_points(l).last, "下車站")}',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                          subtitle: Text(
                            "表定 ${_hm(_time(l['depart']))} – ${_hm(_time(l['arrive']))}",
                          ),
                          trailing:
                              l['delayMinutes'] is int && l['delayMinutes'] > 0
                              ? Text("晚 ${l['delayMinutes']} 分")
                              : null,
                        ),
                      ],
                    ]),
                  ] else if (walking) ...[
                    if (after.isNotEmpty &&
                        after.expand(_points).where(_located).length >= 2)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: SizedBox(
                            height:
                                MediaQuery.sizeOf(context).height *
                                (lastWalk == null ? .44 : .52),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                _OfflineDiagram(after.toList()),
                                if (walkHints.isNotEmpty)
                                  Positioned(
                                    top: 42,
                                    left: 12,
                                    right: 12,
                                    child: _WalkPrompt(walkHints),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    if (lastWalk != null)
                      _JourneyPanel([
                        Row(
                          children: [
                            const Icon(Icons.directions_walk),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                [
                                  '步行',
                                  if (lastWalk['minutes'] != null)
                                    "${lastWalk['minutes']} 分",
                                  if (lastWalk['meters'] != null)
                                    "· ${lastWalk['meters']} m",
                                ].join(' '),
                                style: theme.textTheme.titleLarge,
                              ),
                            ),
                            TextButton(
                              onPressed: () =>
                                  _showSegment(context, lastWalk, widget.demo),
                              child: const Text('詳細步驟'),
                            ),
                          ],
                        ),
                        ListTile(
                          leading: const Icon(Icons.flag_outlined),
                          tileColor: theme.colorScheme.secondaryContainer,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          title: Text('抵達目的地 · $walkingTo'),
                          subtitle: Text('已在 $target 下車'),
                        ),
                        if (lastWalk['straight'] == true)
                          const Text('距離以直線估算，請依現場行人穿越道通行。'),
                      ])
                    else
                      _CaptainPanel(
                        after.isEmpty ? '已在 $target 下車' : '已下車，最後走一小段',
                        "${leg['name']} · $target",
                        [
                          if (after.isNotEmpty) ...[
                            _StationStep(
                              target,
                              first: true,
                              icon: Icons.directions_walk,
                            ),
                            _StationStep(
                              _name(_points(after.last).last, '目的地'),
                              icon: Icons.flag,
                              last: true,
                            ),
                            if (after.length == 1)
                              Wrap(
                                alignment: WrapAlignment.spaceEvenly,
                                children: [
                                  if (after.first['meters']
                                      case final num meters)
                                    Text(
                                      '步行約 $meters m',
                                      style: theme.textTheme.titleMedium,
                                    ),
                                  if (after.first['minutes']
                                      case final num minutes)
                                    Text(
                                      '預估 $minutes 分',
                                      style: theme.textTheme.titleMedium,
                                    ),
                                ],
                              )
                            else
                              for (final l in after) walkTile(l),
                            if (after.any((l) => l['straight'] == true))
                              const Text('距離以直線估算，請依現場行人穿越道通行。'),
                          ],
                        ],
                      ),
                  ] else ...[
                    if (banner) ...[
                      Material(
                        color: teal,
                        borderRadius: BorderRadius.circular(18),
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                '${leg["name"]} · 下一站 $target',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 18,
                                ),
                              ),
                              const SizedBox(height: 12),
                              LinearProgressIndicator(
                                value: index / (stops.length - 1),
                                color: Colors.white,
                                backgroundColor: Colors.white30,
                              ),
                              const SizedBox(height: 12),
                              FilledButton.tonal(
                                style: FilledButton.styleFrom(
                                  backgroundColor: Colors.white.withAlpha(38),
                                  foregroundColor: Colors.white,
                                ),
                                onPressed: () =>
                                    setState(() => dismissedAt = part),
                                child: const Text('繼續接力'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ] else if (compact) ...[
                      if (transferInfo.isNotEmpty) transferInfo.first,
                      approachingPanel(times),
                      Card(
                        child: ListTile(
                          dense: true,
                          leading: const _ModeIcon(Icons.notifications_none),
                          title: const Text(
                            '前一站提醒',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          subtitle: Text(
                            '${widget.demo ? "示範行程 · " : ""}${notifications ? "已啟用系統通知" : "未啟用系統通知 · 請保留此頁查看提醒"}',
                          ),
                          trailing: IconButton(
                            tooltip: '收起提醒',
                            icon: const Icon(Icons.close),
                            onPressed: () => setState(() => dismissedAt = part),
                          ),
                        ),
                      ),
                      if (transfer) ...[
                        const _SectionBand('接下來'),
                        Card(
                          child: Column(
                            children: [
                              for (final (i, r) in rides.indexed)
                                if (i > part)
                                  ListTile(
                                    dense: true,
                                    leading: CircleAvatar(
                                      radius: 12,
                                      child: Text('${i + 1}'),
                                    ),
                                    title: Text(_service(r)),
                                    subtitle: Text(
                                      '${r['from'] ?? ''} → ${_name(_points(r).last, "下車站")}',
                                    ),
                                    trailing: Text(_hm(_time(r['depart']))),
                                  ),
                            ],
                          ),
                        ),
                      ],
                    ] else if (showMissedStops)
                      approachingPanel(times)
                    else if (onboard)
                      rideOverview(remains, atEnd)
                    else if (!missedWhileWaiting &&
                        !waitingTransfer &&
                        rides.length == 1)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          "第 ${part + 1} / ${rides.length} 段 · ${leg['name']}",
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    if (handoff) ...[
                      transferSummary(next),
                      const _InfoStrip(
                        '步行時間為估算值，請預留 1 分鐘上車。',
                        icon: Icons.directions_walk,
                      ),
                      for (final walk in after) _JourneyPanel([walkTile(walk)]),
                    ],
                    if (showStationPanel) stationPanel(),
                    if (widget.demo && !alert && onboard && !showMissedStops)
                      _InfoStrip(atEnd ? '示範行程 · 不可用於搭乘' : '示範行程 · 可按下一站體驗提醒'),
                    if (alert && !banner && !compact)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          [
                            if (widget.demo) '示範行程',
                            if (stopReminder && !notifications)
                              '未啟用系統通知 · 請保留此頁查看提醒',
                            if (!widget.demo && notifications) '請留意車上廣播',
                          ].join(' · '),
                          style: theme.textTheme.bodySmall,
                        ),
                      )
                    else if (!alert &&
                        onboard &&
                        stopReminder &&
                        !notifications)
                      const _InfoStrip(
                        '未啟用系統通知 · 請保留此頁查看提醒',
                        icon: Icons.notifications_off_outlined,
                        status: _TransitStatus.tight,
                      ),

                    if (showMissedStops && widget.demo)
                      const _InfoStrip("示範行程 · 不可用於搭乘"),
                    if (!waitingTransfer && transferInfo.length > skipInfo)
                      _JourneyPanel(transferInfo.skip(skipInfo).toList()),
                    if (firstBuffer != null)
                      _InfoStrip(
                        firstBuffer < 60
                            ? '表定轉乘緩衝不足'
                            : firstBuffer < 120
                            ? '下一段需快步 · 表定緩衝 ${firstBuffer ~/ 60} 分'
                            : '下一段接得上 · 表定緩衝 ${firstBuffer ~/ 60} 分\n${_hm(firstArrival)} 抵達 $target · ${_hm(followingDeparture)} 轉乘',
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
                      if (!missedWhileWaiting && !waitingTransfer) countdown,
                      if (waitingTransfer && before.isNotEmpty) ...[
                        _SectionBand(
                          urgentTransfer
                              ? '最快的走法'
                              : '${_name(_points(before.first).first, '轉乘站')}　站外 → 月台',
                        ),
                        _JourneyPanel([
                          for (final (i, l) in before.indexed)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                              leading: CircleAvatar(
                                radius: 13,
                                child: Text('${i + 1}'),
                              ),
                              title: Text(
                                '前往 ${_name(_points(l).last, "轉乘站")}',
                              ),
                              subtitle: Text(
                                '步行約 ${(transferWalkSeconds(l) / 60).ceil()} 分${l["meters"] == null ? "" : " · ${l['meters']} m"}',
                              ),
                              trailing: const Icon(Icons.map_outlined),
                              onTap: () =>
                                  _showSegment(context, l, widget.demo),
                            ),
                          ListTile(
                            leading: CircleAvatar(
                              radius: 13,
                              child: Text('${before.length + 1}'),
                            ),
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: const Text('確認進站方式'),
                            subtitle: Text(_name(stops.first, '上車站')),
                            trailing: const Icon(
                              Icons.confirmation_number_outlined,
                            ),
                          ),
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            leading: CircleAvatar(
                              radius: 13,
                              child: Text('${before.length + 2}'),
                            ),
                            title: const Text('看站內看板找月台'),
                            subtitle: Text('${_service(leg)} · 往 $target'),
                            trailing: Text(_hm(departure)),
                          ),
                        ]),
                      ] else if (!missedWhileWaiting && stops.length >= 2)
                        boardingStops(),
                      if (waitingTransfer &&
                          transferInfo.length > skipInfo) ...[
                        const SizedBox(height: 8),
                        if (transferError == null) transferInfo[skipInfo],
                        const _SectionBand('接下來'),
                      ],
                      if (!missedWhileWaiting &&
                          (part + 1 < rides.length || stops.length < 2))
                        _JourneyPanel([
                          for (final (j, ride) in rides.indexed)
                            if (j > part || stops.length < 2 && j == part)
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: CircleAvatar(
                                  radius: 14,
                                  child: Text('${j + 1}'),
                                ),
                                title: Text(ride['name']),
                                subtitle: Text(
                                  "${ride['from'] ?? ''} → ${ride['to'] ?? ''}",
                                ),
                                trailing: Text(_hm(_time(ride['depart']))),
                              ),
                        ]),
                      if (!waitingTransfer && widget.demo)
                        const _InfoStrip('示範行程 · 不可用於搭乘'),
                      if (!waitingTransfer)
                        for (final l in before) walkTile(l),
                      if (waitingTransfer) ...[
                        if (transferInfo.length > skipInfo + 1)
                          _JourneyPanel(
                            transferInfo.skip(skipInfo + 1).toList(),
                          ),
                        if (widget.demo) const _InfoStrip('示範行程 · 不可用於搭乘'),
                      ],
                      if (part > 0)
                        Text("請前往 ${_name(stops.first, '轉乘站')}，確認上車後開始下一段。"),
                      if (canWatch)
                        SwitchListTile(
                          value: watch,
                          onChanged: starting
                              ? null
                              : (value) => setState(() => watch = value),
                          title: const Text('背景轉乘提醒'),
                          subtitle: const Text(
                            '上車後以常駐通知追蹤。預計下車前 10 分鐘起，傳送轉乘站與班次至伺服器核對。下車後停止。',
                          ),
                        ),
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
                      const Text('上車後會要求通知權限並暫存行程。返回可暫離，從首頁乘車圖示繼續。請留意車內廣播。'),
                      if (Platform.isAndroid && times.isNotEmpty && !exact)
                        TextButton(
                          onPressed: () => call('exactSettings'),
                          child: const Text('設定精確提醒（選用）'),
                        ),
                    ] else ...[
                      if (Platform.isAndroid &&
                          notifications &&
                          stopReminder &&
                          !warned &&
                          !exact &&
                          times.isNotEmpty)
                        TextButton(
                          onPressed: () => call('exactSettings'),
                          child: const Text('省電時可能延遲，設定精確提醒（選用）'),
                        ),
                      if (canWatch && watch && !monitoring)
                        const _InfoStrip('背景轉乘追蹤未啟動，請在乘車頁確認轉乘。'),
                      if (gpsNote.isNotEmpty) _InfoStrip(gpsNote),
                      _JourneyPanel([
                        InkWell(
                          onTap: () =>
                              setState(() => showEstimate = !showEstimate),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    stopReminder && notifications
                                        ? Icons.notifications_none
                                        : Icons.notifications_off_outlined,
                                    color: theme.colorScheme.primary,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      !stopReminder
                                          ? '此行程已關閉前一站提醒'
                                          : !notifications
                                          ? '僅在此頁顯示提醒'
                                          : '下車提醒已開啟',
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '推估方式',
                                    style: TextStyle(
                                      color: theme.colorScheme.primary,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  Icon(
                                    showEstimate
                                        ? Icons.expand_less
                                        : Icons.expand_more,
                                    size: 17,
                                    color: theme.colorScheme.primary,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                !stopReminder || !notifications
                                    ? '請留意車上廣播。'
                                    : times.isEmpty
                                    ? 'GPS 或手動進站時提醒，無背景時刻。'
                                    : exact
                                    ? '已排程精確提醒，請留意車上廣播。'
                                    : '背景通知可能延遲，請留意車上廣播。',
                                style: theme.textTheme.bodySmall,
                              ),
                              if (showEstimate)
                                Padding(
                                  padding: const EdgeInsets.only(top: 10),
                                  child: Text(
                                    times.isEmpty
                                        ? '沒有可靠到站時間，請按下一站校正。'
                                        : '依上車時間和站間時刻推算，缺少時刻時平均分配。請以車上廣播為準。',
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ]),
                    ],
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

class _RideLink extends CustomPainter {
  const _RideLink({
    required this.first,
    required this.last,
    required this.color,
  });
  final bool first, last;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final mid = size.width / 2;
    canvas.drawLine(
      Offset(mid, first ? size.height / 2 : 0),
      Offset(mid, last ? size.height / 2 : size.height),
      Paint()
        ..color = color
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_RideLink old) =>
      old.first != first || old.last != last || old.color != color;
}

class _LegProgress extends StatelessWidget {
  const _LegProgress(this.total, this.current, this.failed);
  final int total, current;
  final bool failed;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Semantics(
      label: '第 ${current + 1} 段，共 $total 段',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
        child: Row(
          children: [
            for (int i = 0; i <= total; i++) ...[
              if (i > 0)
                Expanded(
                  child: Container(
                    height: 4,
                    color: i <= current ? c.primary : c.outlineVariant,
                  ),
                ),
              CircleAvatar(
                radius: 13,
                backgroundColor: i == current && failed
                    ? c.error
                    : i <= current
                    ? c.primary
                    : c.surfaceContainerHighest,
                foregroundColor: i == current && failed
                    ? c.onError
                    : i <= current
                    ? c.onPrimary
                    : c.onSurfaceVariant,
                child: i == total
                    ? const Icon(Icons.outlined_flag, size: 16)
                    : i < current
                    ? const Icon(Icons.check, size: 16)
                    : i == current && failed
                    ? const Icon(Icons.close, size: 16)
                    : Text('${i + 1}', style: const TextStyle(fontSize: 12)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

Json? rideWidgetSnapshot(Json? value) {
  if (value == null || value['legs'] is! List) return null;
  final legs = (value['legs'] as List).whereType<Json>().toList();
  final services = legs.where(_rideLeg).toList();
  if (services.isEmpty) return null;
  final part = (value['part'] as int? ?? 0).clamp(0, services.length - 1);
  final at = _time(legs.last['arrive']);
  final arrival = value['confirmedMiss'] == true
      ? '需重新規劃'
      : at == null
      ? '抵達時間待確認'
      : '預計 ${_hm(at)} 抵達';
  return {
    'trip': arrival,
    'caption':
        "${value['demo'] == true ? '示範' : '搭搭虎'} · ${_hm(_time(value['savedAt']))} 行程快照",
    'steps': value['walking'] == true
        ? '最後一段步行'
        : [
            for (final (i, leg) in services.indexed.skip(part).take(3))
              "${i + 1}   ${_service(leg)}   ${i == part && value['onboard'] == true ? '乘車中' : _hm(_time(leg['depart']))}",
          ].join('\n'),
  };
}
