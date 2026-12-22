part of 'main.dart';

class _JourneyDetail extends StatefulWidget {
  const _JourneyDetail({
    required this.owner,
    required this.query,
    required this.origin,
    required this.destination,
    required this.request,
    required this.initial,
    required this.pool,
    required this.demo,
    required this.received,
  });
  final _GreenWayState owner;
  final Query query;
  final Json origin, destination, request;
  final _Plan initial;
  final List<_Plan> pool;
  final bool demo;
  final DateTime received;
  @override
  State<_JourneyDetail> createState() => _JourneyDetailState();
}

class _JourneyDetailState extends State<_JourneyDetail> {
  late _Plan plan = widget.initial;
  late final pool = [
    plan,
    ...widget.pool,
    if (widget.demo && plan.row['demoSchedule'] == true)
      ..._previewNeighbors(plan),
  ];
  late DateTime received = widget.received;
  late final Timer timer;
  void startUpdates() {
    timer = Timer.periodic(const Duration(seconds: 45), (_) {
      if (ModalRoute.of(context)?.isCurrent == true && !busy) {
        setState(() {});
        if (!widget.demo &&
            timer.tick % 3 == 0 &&
            plan.row['liveBoard'] == true &&
            WidgetsBinding.instance.lifecycleState ==
                AppLifecycleState.resumed) {
          unawaited(refresh(automatic: true));
        } else if (plan.issue >= 0 && !alerted) {
          unawaited(choose(plan.issue, recovery: true));
        } else if (plan.issue < 0) {
          unawaited(verifyConnections());
        }
      }
    });
  }

  bool checking = false, liveFailed = false;
  List<_Plan> alternatives = [];
  void reportLiveFailure() => setState(() => liveFailed = true);
  void applyObservation(_Plan updated) {
    setState(() {
      plan = updated;
      if (updated.rides.any((r) => r['live'] == true)) {
        received = appNow();
        liveFailed = false;
      }
    });
    if (plan.issue >= 0 && !alerted) {
      unawaited(choose(plan.issue, recovery: true));
    }
  }

  bool busy = false, alerted = false;
  final scroll = ScrollController();
  String get key => pairKey(widget.origin, widget.destination);
  String get title =>
      "${widget.origin['label']} → ${widget.destination['label']}";
  bool get direct => plan.rides.length == 1;
  bool get stale =>
      !widget.demo &&
      (appNow().difference(received).inSeconds >= 90 ||
          _expiredBoard(plan.row['catchability']));
  DateTime? get deadline {
    final at = _time(widget.request['arrival']);
    if (at != null) return at;
    return widget.owner.goalFor(
          widget.origin,
          widget.destination,
          plan.start,
        ) ??
        (widget.demo &&
                widget.owner.pins[pairKey(widget.origin, widget.destination)]
                        ?.containsKey('goal') !=
                    true
            ? _time(widget.initial.row['demoDeadline'])
            : null);
  }

  @override
  void initState() {
    super.initState();
    startUpdates();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (plan.issue >= 0) {
        choose(plan.issue, recovery: true);
      } else {
        unawaited(verifyConnections());
      }
    });
  }

  @override
  void dispose() {
    timer.cancel();
    scroll.dispose();
    super.dispose();
  }

  Future<List<_Plan>> fetch({
    DateTime? time,
    Json? from,
    void Function(Json)? onResponse,
  }) async {
    final body = {...widget.request}
      ..remove('arrival')
      ..remove('depart');
    if (time != null &&
        time.isAfter(appNow().add(const Duration(seconds: 10)))) {
      body['depart'] = time.toUtc().toIso8601String();
    }
    if (from != null) body['origin'] = requestPoint(from, '轉乘點');
    final result = await widget.query('journey/realtime-board', body);
    if ((result['source'] == 'Demo') != widget.demo) {
      throw const FormatException();
    }
    final stamp = _time(result['generatedAt']) ?? appNow().toUtc();
    onResponse?.call(result);
    final rows = [
      for (final row in (result['candidates'] as List).whereType<Json>())
        if (row['legs'] != null || row['boardingStop'] != null)
          _normalizePlan(
            row,
            from ?? widget.origin,
            widget.destination,
            widget.owner.speed,
            stamp,
          ),
    ];
    return rows
        .where(
          (p) =>
              p.rides.isNotEmpty && p.row['catchability']?['status'] != 'STALE',
        )
        .toList();
  }

  List<_Plan> matches(int i) {
    final choices = <String, _Plan>{};
    for (final p in [plan, ...pool]) {
      if (!plan.matches(p, i)) continue;
      final r = p.rides[i];
      final id = '${_service(r)}|${_time(r['depart'])?.millisecondsSinceEpoch}';
      choices.putIfAbsent(id, () => p);
    }
    return choices.values.toList()..sort(
      (a, b) => (_time(a.rides[i]['depart']) ?? a.start).compareTo(
        _time(b.rides[i]['depart']) ?? b.start,
      ),
    );
  }

  Future<void> choose(int i, {bool recovery = false}) async {
    if (busy) return;
    if (recovery) {
      final notify = !alerted;
      alerted = true;
      if (notify &&
          !widget.demo &&
          widget.owner.todayPin(key)?['missed'] == true) {
        unawaited(_journeyNotice('第 ${i + 1} 段接不上', '請查看改接方案'));
      }
    }
    setState(() => busy = true);
    String? error;
    final options = <_Plan>[];
    final ride = plan.rides[i];
    final start = _time(ride['depart']) ?? plan.start;
    final point = i == 0 ? null : _points(plan.rides[i - 1]).lastOrNull;
    final from = point != null && _located(point)
        ? place(
            point['name'] ?? '轉乘點',
            point['lat'].toDouble(),
            point['lng'].toDouble(),
          )
        : null;
    try {
      if (recovery &&
          widget.demo &&
          plan.row['demoSchedule'] == true &&
          i == 1) {
        final fresh = await fetch();
        options.addAll(
          fresh.where(
            (p) => p.rides.length == 1 && p.end != null && p.issue < 0,
          ),
        );
        final later = pool
            .where(
              (p) =>
                  p.rides.length > 1 &&
                  p.row['demoChangeIndex'] == 1 &&
                  p.rides[1]['from'] == ride['from'] &&
                  p.rides[1]['to'] == ride['to'] &&
                  _time(p.rides[1]['depart'])!.isAfter(start),
            )
            .firstOrNull;
        if (later != null) {
          final prefix = plan.legs.take(
            plan.legs.indexOf(plan.rides.first) + 1,
          );
          options.add(
            _Plan({
              ...later.row,
              'changeIndex': 1,
              'legs': [
                ...prefix,
                ...later.legs.skip(later.legs.indexOf(later.rides.first) + 1),
              ],
            }),
          );
        }
      } else if (recovery) {
        options.addAll(alternatives.where((p) => p.issue < 0));
        final fresh = await fetch();
        if (!mounted) return;
        options.addAll(
          fresh.where((p) => p.issue < 0 && !plan.sameDeparture(p, i)),
        );
        if (!options.any((p) => plan.matches(p, i))) {
          final later = await fetch(
            time: start.add(const Duration(minutes: 1)),
            from: from,
          );
          options.addAll(
            later
                .map((p) => from == null ? p : plan.join(i, p))
                .where((p) => p.issue < 0 && !plan.sameDeparture(p, i)),
          );
        }
      } else if (plan.row['catchability']?['upcomingEtasMinutes']
          case final List times) {
        final row = plan.row, info = row['catchability'];
        for (final t in times) {
          final delta = t - info['recommendedEtaMinutes'];
          pool.add(
            _normalizePlan(
              {
                ...row,
                'catchability': {...info, 'recommendedEtaMinutes': t},
                'totalDurationMinutes': row['totalDurationMinutes'] + delta,
              },
              widget.origin,
              widget.destination,
              widget.owner.speed,
              plan.start,
            ),
          );
        }
      } else if (!(widget.demo && plan.row['demoSchedule'] == true && i == 1)) {
        final windows = [
          start.subtract(Duration(minutes: 12, seconds: plan.walkSeconds(i))),
          start.add(const Duration(minutes: 1)),
        ];
        await Future.wait(
          windows.map((time) async {
            final rows = await fetch(time: time, from: from);
            if (!mounted) return;
            for (final row in rows) {
              final candidate = from == null ? row : plan.join(i, row);
              if (plan.matches(candidate, i)) pool.add(candidate);
            }
          }),
        );
      }
    } catch (_) {
      error = '無法取得部分班次，請稍後再試。';
    }
    if (!mounted) return;
    setState(() => busy = false);
    if (!recovery) {
      options.addAll(matches(i));
    } else {
      final seen = <String>{};
      options.removeWhere(
        (p) => !seen.add(
          p.rides.map((r) => '${_service(r)}${r['depart']}').join('|'),
        ),
      );
      options.sort(
        (a, b) => (a.end?.millisecondsSinceEpoch ?? 9000000000000000).compareTo(
          b.end?.millisecondsSinceEpoch ?? 9000000000000000,
        ),
      );
    }
    final list = _ChoiceList(
      plan: plan,
      index: i,
      options: options,
      deadline: deadline,
      recovery: recovery,
      error: error,
    );
    if (!mounted) return;
    await showOptions(list);
  }

  Future<void> showOptions(_ChoiceList list) async {
    final lightSheet =
        list.recovery && Theme.of(context).brightness == Brightness.light;
    final pending = list.recovery && !lightSheet
        ? Navigator.push<_Plan>(
            context,
            MaterialPageRoute(
              builder: (_) => Scaffold(
                appBar: header(),
                body: SizedBox.expand(child: list),
              ),
            ),
          )
        : showModalBottomSheet<_Plan>(
            context: context,
            backgroundColor: Theme.of(context).colorScheme.surface,
            barrierColor: const Color(0x590d2a2f),
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
            ),
            useSafeArea: true,
            isScrollControlled: true,
            builder: (ctx) => ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight:
                    MediaQuery.sizeOf(ctx).height * (lightSheet ? .83 : .8),
              ),
              child: lightSheet
                  ? Column(
                      children: [
                        Material(
                          color: Theme.of(ctx).appBarTheme.backgroundColor,
                          child: ListTile(
                            title: Text(
                              title,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                            subtitle: Text(
                              '接力 · 抵達 ${list.deadline == null ? plan.arrival : _hm(list.deadline!)}',
                              style: const TextStyle(color: Colors.white),
                            ),
                            trailing: TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: const Text(
                                '關閉',
                                style: TextStyle(color: Colors.white),
                              ),
                            ),
                          ),
                        ),
                        Expanded(child: list),
                      ],
                    )
                  : list,
            ),
          );
    final choice = await pending;
    if (mounted && choice != null && choice != plan) adopt(choice);
  }

  void previewDelay() {
    final first = plan.rides.first;
    final legs = List<Json>.of(plan.legs);
    legs[legs.indexOf(first)] = {
      ...first,
      'delayMinutes': 5,
      for (final field in ['depart', 'arrive'])
        field: _time(
          first[field],
        )!.add(const Duration(minutes: 5)).toIso8601String(),
    };
    adopt(_Plan({...plan.row, 'legs': legs}));
  }

  void adopt(_Plan choice) {
    setState(() {
      plan = choice;
      alerted = false;
      alternatives = [];
      liveFailed = false;
      received = appNow();
    });
    if (scroll.hasClients) scroll.jumpTo(0);
    if (plan.issue >= 0) {
      unawaited(choose(plan.issue, recovery: true));
    } else {
      unawaited(verifyConnections());
    }
  }

  Future<void> refresh({bool automatic = false}) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      Json? response;
      final original = plan;
      final rows = await fetch(
        onResponse: (value) => response = value,
        time: plan.row['liveBoard'] == true ? null : plan.start,
      );
      if (!mounted || !identical(plan, original)) return;
      final excluded = response?['excluded'];
      final caution = response?['precaution']?[plan.row['candidateId']];
      if (plan.row['liveBoard'] == true &&
          excluded is Map &&
          excluded.containsKey(plan.row['candidateId'])) {
        pool
          ..clear()
          ..addAll(rows);
        final next = rows
            .where(
              (p) =>
                  p.issue < 0 &&
                  (p.row['liveBoard'] != true ||
                      [
                        'CATCHABLE',
                        'TIGHT',
                      ].contains(p.row['catchability']?['status'])),
            )
            .firstOrNull;
        final reason = excluded[plan.row['candidateId']];
        final ended = reason is String && reason.contains('末班車已過');
        if (next != null &&
            (response?['uncheckedSystems'] as List?)?.isEmpty == true) {
          adopt(next);
          message('$reason，已改搭 ${next.row["routeTitle"]}');
          return;
        }
        message('$reason，請確認替代方案');
        if (caution != null) {
          setState(() => busy = false);
          return;
        }
        setState(() {
          busy = false;
          alerted = true;
          plan = _Plan({
            ...plan.row,
            if (ended)
              'catchability': <String, dynamic>{
                'status': 'SERVICE_ENDED',
                'note': '末班車已過',
              },
            'legs': [
              for (final l in plan.legs)
                if (_rideLeg(l))
                  <String, dynamic>{
                    ...l,
                    'suspended': !ended,
                    'missed': true,
                    'serviceEnded': ended,
                  }
                else
                  l,
            ],
          });
        });
        await showOptions(
          _ChoiceList(
            plan: plan,
            index: 0,
            options: rows.where((p) => p.issue < 0).toList(),
            deadline: deadline,
            recovery: true,
            unavailable: true,
          ),
        );
        return;
      }
      if (caution != null) message('$caution，請留意現場資訊');
      final same = rows
          .where(
            (p) =>
                p.rides.length == plan.rides.length &&
                plan.rides.asMap().keys.every((i) {
                  final a = plan.rides[i], b = p.rides[i];
                  return a['mode'] == b['mode'] &&
                      a['name'] == b['name'] &&
                      a['from'] == b['from'] &&
                      a['to'] == b['to'] &&
                      (plan.row['liveBoard'] == true ||
                          _time(a['scheduledDepart'] ?? a['depart']) ==
                              _time(b['depart']));
                }),
          )
          .firstOrNull;
      if (same == null) {
        if (automatic) {
          reportLiveFailure();
          return;
        }
        setState(() => busy = false);
        await showOptions(
          _ChoiceList(
            plan: plan,
            index: 0,
            options: rows.where((p) => p.issue < 0).toList(),
            deadline: deadline,
            recovery: true,
            unavailable: true,
          ),
        );
        return;
      }
      pool
        ..clear()
        ..addAll(rows);
      setState(() => busy = false);
      adopt(same);
    } catch (_) {
      if (mounted) message('更新失敗，請稍後再試。');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void message(String s) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
  Future<void> pin() async {
    final saved = await _pinSheet(
      context,
      widget.owner,
      key,
      plan,
      widget.demo,
    );
    if (mounted && saved) setState(() {});
  }

  void setBusy(bool v) => setState(() => busy = v);
  Future<void> share() async {
    final text = [
      if (widget.demo) '示範資料',
      title,
      for (final r in plan.rides)
        '${_hm(_time(r['depart']))} ${_service(r)} · ${r['from']} → ${r['to']}',
      if (plan.end != null) '${plan.arrival} 抵達',
    ].join('\n');
    if (await _nativeJourney('share', {'text': text})) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) message('已複製行程');
  }

  AppBar header() => AppBar(
    backgroundColor: widget.owner.dark ? _relayDarkBar : teal,
    foregroundColor: Colors.white,
    toolbarHeight: _v11ToolbarHeight(context),
    leadingWidth: 50,
    leading: const BackButton(
      style: ButtonStyle(iconSize: WidgetStatePropertyAll(19)),
    ),
    titleSpacing: 0,
    title: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.owner.saved.contains(key) ? '行程詳情' : title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        Text(
          '${direct ? "直達行程" : "接力"} · ${widget.demo
              ? "示範資料"
              : stale
              ? "資料延遲"
              : plan.row['liveBoard'] == true || plan.rides.any((r) => r['live'] == true)
              ? "即時更新"
              : "表定規劃"} ${_hm(received)}',
          style: const TextStyle(fontSize: 12, color: Colors.white),
        ),
      ],
    ),
    actions: [
      if (plan.legs.any((l) => _points(l).where(_located).length >= 2) &&
          !(direct && widget.owner.saved.contains(key)))
        IconButton(
          tooltip: '路線總覽',
          onPressed: () => _openRouteGuide(context, plan.legs, widget.demo),
          icon: const Icon(Icons.map_outlined, size: 20),
        ),
      IconButton(
        tooltip: '分享完整行程',
        onPressed: share,
        icon: const Icon(Icons.ios_share_outlined),
      ),
      if (widget.owner.saved.contains(key))
        TextButton.icon(
          onPressed: pin,
          icon: const Icon(Icons.star, color: Colors.white, size: 17),
          label: const Text('已收藏', style: TextStyle(color: Colors.white)),
        )
      else
        IconButton(
          tooltip: '釘選到首頁',
          onPressed: pin,
          icon: const Icon(Icons.star_border),
        ),
      IconButton(
        tooltip: '分享抵達時間',
        onPressed: plan.end == null || stale || plan.issue >= 0
            ? null
            : () => _shareArrival(
                context,
                plan.end!,
                deadline,
                demo: widget.demo,
              ),

        icon: const Icon(Icons.ios_share),
      ),
    ],
  );

  bool showIntermediate = false;

  Future<void> showSegment(Json leg) async {
    await _showSegment(context, leg, widget.demo, query: widget.query);
    if (mounted && leg['footPath'] != null) setState(() {});
  }

  bool fullSavedTimeline = false;
  Widget savedTimeline() {
    final legs = plan.legs.where((l) => l['mode'] != 'WAIT').toList();
    return Card(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (i, l) in legs.indexed)
              _StationStep(
                '${_hm(_time(l["depart"]))}  ${i == 0 ? widget.origin["label"] : l["from"] ?? _name(_points(l).firstOrNull ?? {}, "轉乘站")}',
                first: i == 0,
                active: i == 0,
                icon: l['mode'] == 'WALK' ? Icons.directions_walk : null,
                description: [
                  _service(l),
                  if (l['meters'] != null) '${l["meters"]} m',
                  if (l['minutes'] != null) '${l["minutes"]} 分',
                ].join(' · '),
                onTap: () => showSegment(l),
                trailing: const Icon(Icons.chevron_right, size: 16),
              ),
            _StationStep(
              '${plan.arrival}  ${widget.destination["label"]}',
              last: true,
              icon: Icons.flag,
            ),
            OutlinedButton.icon(
              onPressed: () => setState(() => fullSavedTimeline = true),
              label: const Text('展開完整站序'),
              icon: const Icon(Icons.expand_more),
            ),
          ],
        ),
      ),
    );
  }

  Widget directBusDetail() {
    final colors = Theme.of(context).colorScheme;
    final ride = plan.rides.single;
    final before = plan.legs.first, after = plan.legs.last;
    final stops = _points(ride);
    final atStop = _time(
      before['depart'],
    )?.add(Duration(seconds: transferWalkSeconds(before)));
    final departure = _time(ride['depart']);
    final wait = stale || departure == null || atStop == null
        ? null
        : departure.difference(atStop).inMinutes;
    final missed = plan.issue >= 0;
    final unavailable = const {
      'SKIPPED',
      'SERVICE_ENDED',
      'NO_SERVICE',
    }.contains(plan.row['catchability']?['status']);
    final route = ride['name']
        .toString()
        .split(' · ')
        .first
        .replaceFirst(RegExp(r'^公車 +'), '');
    void walk(Json leg) => showSegment(leg);
    void startRide() => widget.owner.openRide(
      tripKey: key,
      goal: deadline,
      legs: plan.legs,
      demo: widget.demo,
      modes: (widget.request['modes'] as List).cast<String>(),
      reminders: widget.owner.todayPin(key),
    );
    Widget path(Json leg) =>
        TextButton(onPressed: () => walk(leg), child: const Text('看路線'));
    void toggleStops() => setState(() => showIntermediate = !showIntermediate);
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: _v11ToolbarHeight(context),
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '行程詳情',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: '釘選到首頁',
            onPressed: pin,
            icon: Icon(
              widget.owner.saved.contains(key) ? Icons.star : Icons.star_border,
            ),
          ),
          PopupMenuButton<VoidCallback>(
            tooltip: '行程選項',
            onSelected: (action) => action(),
            itemBuilder: (_) => [
              PopupMenuItem(value: share, child: const Text('分享行程')),
              PopupMenuItem(value: compareTrips, child: const Text('其他路線')),
              PopupMenuItem(
                value: () => _shareArrival(
                  context,
                  plan.end!,
                  deadline,
                  demo: widget.demo,
                ),
                enabled: plan.end != null && !stale && !missed,
                child: const Text('分享抵達時間'),
              ),
              PopupMenuItem(
                value: () => _openRouteGuide(context, plan.legs, widget.demo),
                child: const Text('路線總覽'),
              ),
              if (plan.rides.length == 1)
                PopupMenuItem(value: () => choose(0), child: const Text('換一班')),
              PopupMenuItem(
                value: startRide,
                enabled: !stale && !missed && !unavailable,
                child: const Text('開始乘車'),
              ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: refresh,
          child: ListView(
            controller: scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(14),
            children: [
              if (busy) const LinearProgressIndicator(),
              if (widget.demo) const _InfoStrip('示範資料 · 不可用於搭乘'),
              _LiveBusCard(
                missed && !unavailable && before['footPath'] != null
                    ? {
                        ...plan.row,
                        'catchability': <String, dynamic>{
                          ...plan.row['catchability'],
                          'status': 'MISSED',
                          'note': '步行時間不足，請改搭其他班次',
                        },
                      }
                    : plan.row,
                stale,
                null,
                summary: true,
              ),
              _JourneyPanel([
                Column(
                  children: [
                    _StationStep(
                      widget.origin['label'],
                      first: true,
                      icon: Icons.directions_walk,
                      description:
                          "步行約 ${before['footPath']?['meters'] ?? before['meters']} m · ${(transferWalkSeconds(before) / 60).ceil()} 分",
                      trailing: path(before),
                    ),
                    _StationStep(
                      ride['from'],
                      active: true,
                      icon: Icons.directions_bus_outlined,
                      description:
                          "${_hm(atStop)} 抵達站牌${wait == null
                              ? ''
                              : wait < 0
                              ? '，本班恐趕不上'
                              : '，預計等候 $wait 分'}",
                    ),
                    _StationStep(
                      '沿途站點',
                      description:
                          '搭乘$route · ${stops.length > 1 ? '${stops.length - 1} 站' : '站數待確認'}',
                      onTap: stops.length > 2 ? toggleStops : null,
                      trailing: stops.length > 2
                          ? TextButton(
                              onPressed: toggleStops,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(showIntermediate ? '收合站序' : '展開站序'),
                                  Icon(
                                    showIntermediate
                                        ? Icons.expand_less
                                        : Icons.expand_more,
                                    size: 17,
                                  ),
                                ],
                              ),
                            )
                          : null,
                    ),
                    if (showIntermediate)
                      for (final point
                          in stops
                              .skip(1)
                              .take(stops.length > 2 ? stops.length - 2 : 0))
                        _StationStep(_name(point, '未提供站名')),
                    _StationStep(
                      ride['to'],
                      icon: Icons.flag,
                      description:
                          "下車後步行約 ${after['footPath']?['meters'] ?? after['meters']} m",
                      trailing: path(after),
                    ),
                    _StationStep(
                      widget.destination['label'],
                      last: true,
                      icon: Icons.flag,
                      description: '目的地',
                    ),
                  ],
                ),
              ]),
              const _InfoStrip('步行距離以直線估算。實際路程會受路口與出入口位置影響。', highlight: true),
            ],
          ),
        ),
      ),
      bottomNavigationBar: Material(
        color: colors.surface,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: SizedBox(
              height: 52,
              child: FilledButton.icon(
                onPressed: busy
                    ? null
                    : stale
                    ? refresh
                    : unavailable
                    ? () => Navigator.pop(context)
                    : missed
                    ? () => choose(0, recovery: true)
                    : () => walk(before),
                icon: Icon(
                  stale
                      ? Icons.refresh
                      : unavailable
                      ? Icons.arrow_back
                      : missed
                      ? Icons.swap_horiz
                      : Icons.directions_walk,
                ),
                label: Text(
                  stale
                      ? '更新資料'
                      : unavailable
                      ? '返回查看其他路線'
                      : missed
                      ? '改接方案'
                      : '開始步行導引',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final row = plan.row;
    if (row['liveBoard'] == true &&
        direct &&
        plan.legs.length == 3 &&
        plan.legs.first['mode'] == 'WALK' &&
        plan.legs.last['mode'] == 'WALK') {
      return directBusDetail();
    }
    final issue = plan.issue;
    final walk = journeyWalk(row);
    final status = issue >= 0
        ? _RelayStatus.missed
        : stale ||
              plan.rides.isEmpty ||
              plan.rides.asMap().keys.any((i) => plan.margin(i) == null)
        ? _RelayStatus.unknown
        : plan.rides.asMap().keys.any((i) => plan.margin(i)! < 3)
        ? _RelayStatus.tight
        : _RelayStatus.ready;
    final hints = widget.owner.preferLifts
        ? exitSuggestions(plan.legs)
        : <String>[];
    final canMap = plan.legs.any((l) => _points(l).where(_located).length >= 2);
    final price = row['price'];
    final savedDirect = direct && widget.owner.saved.contains(key);
    final detail = [
      if (direct && walk != null) '全程一班車，步行共 $walk m',
      if (deadline != null && plan.end != null)
        '${plan.arrival} 抵達，比設定的 ${_hm(deadline)} ${_relative(plan.end, deadline)}',
      if (issue >= 0) plan.buffer(issue),
      if (!direct && issue < 0 && plan.end != null && deadline == null)
        '${plan.arrival} 抵達 ${widget.destination['label']}',

      if (stale) '請下拉更新',
      if (liveFailed) '即時查核失敗，請以現場資訊為準',
    ].join(' · ');
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: header(),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            if (busy) const LinearProgressIndicator(),
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  RefreshIndicator(
                    onRefresh: refresh,
                    child: SingleChildScrollView(
                      controller: scroll,
                      physics: const AlwaysScrollableScrollPhysics(),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (savedDirect && row['liveBoard'] != true)
                            Card(
                              margin: const EdgeInsets.all(12),
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      plan.rides.map(_service).join(' → '),
                                      style: TextStyle(
                                        color: colors.primary,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 14,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          '${_hm(plan.start)} → ${plan.arrival}',
                                          style: const TextStyle(
                                            fontSize: 23,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                        Text(
                                          "${row['totalDurationMinutes'] ?? '—'} 分鐘",
                                        ),
                                      ],
                                    ),
                                    Text(
                                      [
                                        if (walk != null) '步行 $walk m',
                                        if (price != null) 'NT\$ $price',
                                        if (row['fare']?['tpassIncluded'] ==
                                            true)
                                          'TPASS',
                                      ].join(' · '),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          else if (row['liveBoard'] == true)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
                              child: _LiveBusCard(
                                row,
                                stale,
                                null,
                                summary: true,
                              ),
                            )
                          else
                            IntrinsicHeight(
                              child: Row(
                                children: [
                                  for (final (k, v) in [
                                    ('抵達', plan.arrival),
                                    (
                                      '全程',
                                      row['totalDurationMinutes'] == null
                                          ? '—'
                                          : "${row['totalDurationMinutes']} 分",
                                    ),
                                    (
                                      row['fare']?['tpassIncluded'] == true
                                          ? '票價 TPASS'
                                          : '票價',
                                      price == null ? '未提供' : '\$$price',
                                    ),
                                  ])
                                    Expanded(
                                      child: Container(
                                        decoration: BoxDecoration(
                                          border: Border(
                                            right: BorderSide(
                                              color: colors.outlineVariant,
                                            ),
                                          ),
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 11,
                                        ),
                                        child: Column(
                                          children: [
                                            Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                Text(
                                                  k.split(' ').first,
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    color:
                                                        colors.onSurfaceVariant,
                                                  ),
                                                ),
                                                if (k.endsWith('TPASS'))
                                                  Container(
                                                    margin:
                                                        const EdgeInsets.only(
                                                          left: 4,
                                                        ),
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          horizontal: 3,
                                                        ),
                                                    decoration: BoxDecoration(
                                                      border: Border.all(
                                                        color: colors.primary,
                                                      ),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            3,
                                                          ),
                                                    ),
                                                    child: Text(
                                                      'TPASS',
                                                      style: TextStyle(
                                                        color: colors.primary,
                                                        fontSize: 10,
                                                        fontWeight:
                                                            FontWeight.bold,
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                            Text(
                                              v,
                                              style: const TextStyle(
                                                fontSize: 22,
                                                fontWeight: FontWeight.w900,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          if (savedDirect &&
                              issue < 0 &&
                              !stale &&
                              !liveFailed &&
                              !fullSavedTimeline)
                            savedTimeline()
                          else ...[
                            InkWell(
                              onTap:
                                  direct &&
                                      plan.legs.first['mode'] == 'WALK' &&
                                      _points(plan.legs.first).length >= 2
                                  ? () => showSegment(plan.legs.first)
                                  : null,
                              child: _RelayVerdict(
                                status: status,
                                title: issue >= 0
                                    ? '第 ${issue + 1} 段無法銜接'
                                    : stale
                                    ? '資料延遲'
                                    : direct
                                    ? '直達，不需接力'
                                    : status == _RelayStatus.ready
                                    ? '${plan.rides.length} 段都接得上'
                                    : status.label,
                                detail: detail.isEmpty
                                    ? '依表定時間估算，請以現場資訊為準'
                                    : detail,
                              ),
                            ),
                            for (final w in timeline(colors)) w,
                            if (savedDirect && fullSavedTimeline)
                              TextButton(
                                onPressed: () =>
                                    setState(() => fullSavedTimeline = false),
                                child: const Text('收合完整站序'),
                              ),
                          ],
                          for (final hint in hints)
                            _InfoStrip(hint, icon: Icons.elevator_outlined),
                          if (hints.isNotEmpty)
                            const Text('出口建議未計入改道時間，請確認現場動線及設備狀態。'),
                          if (widget.demo &&
                              plan.rides.length == 3 &&
                              issue < 0 &&
                              plan.rides.first['delayMinutes'] == null)
                            OutlinedButton.icon(
                              onPressed: busy ? null : previewDelay,
                              icon: const Icon(Icons.schedule),
                              label: const Text('示範首段誤點 5 分鐘'),
                            ),
                          if (widget.demo) const _InfoStrip('示範資料 · 不可用於搭乘'),
                          for (final wait in plan.legs.where(
                            (l) => l['mode'] == 'WAIT',
                          ))
                            _InfoStrip(
                              '候車 · ${_hm(_time(wait['depart']))} – ${_hm(_time(wait['arrive']))}',
                            ),
                          if (savedDirect && canMap)
                            OutlinedButton.icon(
                              onPressed: () => _openRouteGuide(
                                context,
                                plan.legs,
                                widget.demo,
                              ),
                              icon: const Icon(Icons.map_outlined),
                              label: const Text('路線總覽'),
                            ),
                          if (savedDirect)
                            ExpansionTile(
                              title: const Text('行程操作'),
                              subtitle: const Text('查看乘車與提醒選項'),
                              children: [
                                _TripTools(
                                  legs: plan.legs,
                                  demo: widget.demo,
                                  showStart: false,
                                ),
                              ],
                            )
                          else ...[
                            _SectionBand(
                              widget.owner.saved.contains(key)
                                  ? '行程操作'
                                  : '行程詳情',
                            ),
                            _TripTools(
                              legs: plan.legs,
                              demo: widget.demo,
                              showStart: false,
                            ),
                          ],
                          if (row['liveBoard'] == true)
                            ..._stopList(_points(row)),
                          if (row['liveBoard'] != true)
                            if (row['catchability']?['note']
                                case final String note)
                              _InfoStrip(note),
                          const SizedBox(height: 42),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: ListenableBuilder(
                      listenable: scroll,
                      builder: (context, child) {
                        if (scroll.hasClients &&
                            scroll.position.hasContentDimensions &&
                            scroll.position.extentAfter < 10) {
                          return const SizedBox.shrink();
                        }
                        return Stack(
                          alignment: Alignment.bottomCenter,
                          children: [
                            IgnorePointer(
                              child: Container(
                                height: 76,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      colors.surface.withValues(alpha: 0),
                                      colors.surface,
                                    ],
                                    stops: const [0, .9],
                                  ),
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.only(bottom: 5),
                              child: Material(
                                elevation: 4,
                                shape: const CircleBorder(),
                                color: colors.surface,
                                child: IconButton(
                                  tooltip: '往下查看行程',
                                  constraints: const BoxConstraints.tightFor(
                                    width: 34,
                                    height: 34,
                                  ),
                                  padding: EdgeInsets.zero,
                                  onPressed: () => scroll.animateTo(
                                    scroll.position.maxScrollExtent,
                                    duration: const Duration(milliseconds: 340),
                                    curve: Curves.easeOut,
                                  ),
                                  icon: Icon(
                                    Icons.keyboard_arrow_down,
                                    size: 18,
                                    color: colors.primary,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: colors.outlineVariant)),
          ),
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  style: _journeyButton(context),
                  icon: Icon(
                    issue >= 0
                        ? Icons.alt_route
                        : stale
                        ? Icons.refresh
                        : Icons.navigation_outlined,
                  ),
                  onPressed: busy || plan.rides.isEmpty
                      ? null
                      : issue >= 0
                      ? () => choose(issue, recovery: true)
                      : stale
                      ? refresh
                      : () => widget.owner.openRide(
                          tripKey: key,
                          goal: deadline,
                          legs: plan.legs,
                          demo: widget.demo,
                          modes: (widget.request['modes'] as List)
                              .cast<String>(),
                          reminders: widget.owner.todayPin(key),
                        ),
                  label: Text(
                    issue >= 0
                        ? '改接方案'
                        : stale
                        ? '更新資料'
                        : '開始導引',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton.tonalIcon(
                style: _journeyButton(context, secondary: true),
                onPressed: busy ? null : compareTrips,
                icon: const Icon(Icons.alt_route),
                label: const Text('其他路線'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Iterable<Widget> timeline(ColorScheme colors) sync* {
    final legs = plan.legs;
    yield stop(colors, plan.start, widget.origin['label'], '起點', first: true);
    for (final (index, leg) in legs.indexed) {
      if (leg['mode'] == 'WAIT') continue;
      final i = plan.rides.indexOf(leg);
      final walk = i < 0;
      final tone = walk
          ? colors.onSurfaceVariant
          : switch (leg['mode']) {
              'BUS' => const Color(0xff40585e),
              'TRA' => const Color(0xff203c68),
              _ =>
                (leg['line'] ?? leg['name']).toString().contains('淡水')
                    ? const Color(0xffe4002b)
                    : blue,
            };
      final start = _time(leg['depart']), end = _time(leg['arrive']);
      final mins = walk && leg['footPath'] != null
          ? (transferWalkSeconds(leg) / 60).ceil()
          : leg['minutes'] ??
                (start == null || end == null
                    ? null
                    : (end.difference(start).inSeconds / 60).ceil());
      final next = legs.skip(index + 1).where(_rideLeg).firstOrNull;
      final n = next == null ? -1 : plan.rides.indexOf(next);
      final count = leg['stops'];
      final stops = _points(leg);
      final traversed = stops
          .skip(1)
          .take(stops.length > 2 ? stops.length - 2 : 0)
          .map((p) => p['name'])
          .take(4)
          .join('、');
      if (!walk) {
        yield stop(
          colors,
          start,
          leg['from'],
          leg['mode'] == 'BUS'
              ? '公車站牌'
              : leg['mode'] == 'TRA'
              ? '臺鐵'
              : [
                  '捷運',
                  if (leg['platform'] != null) leg['platform'],
                ].join(' · '),
        );
      }
      final options = walk ? <_Plan>[] : matches(i);
      final pos = options.indexOf(plan);
      final previous = pos > 0
          ? _time(options[pos - 1].rides[i]['depart'])
          : null;
      final later = pos >= 0
          ? _time(options.elementAtOrNull(pos + 1)?.rides[i]['depart'])
          : null;
      yield InkWell(
        onTap: stops.length < 2 ? null : () => showSegment(leg),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 74,
                child: Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(
                    mins == null ? '—' : '$mins 分',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: 5,
                child: walk
                    ? CustomPaint(painter: _RelayDots(tone))
                    : ColoredBox(color: tone),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(15, 12, 10, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 5,
                    children: [
                      if (walk) ...[
                        if ((n > 0 || direct) &&
                            n >= 0 &&
                            plan
                                    .before(n)
                                    .where((l) => l['mode'] == 'WALK')
                                    .lastOrNull ==
                                leg)
                          buffer(colors, n),
                        if (leg['straight'] == true)
                          Text(index == 0 ? '前往上車站' : '下車後步行'),
                        Text(
                          [
                            if (leg['footPath'] != null)
                              "步道路網 ${leg['footPath']['meters']} m"
                            else
                              (leg['meters'] ?? 0) > 0
                                  ? '步行 ${leg['meters']} m'
                                  : '站內步行',
                            if (leg['straight'] == true &&
                                leg['footPath'] == null)
                              '直線估算',
                            if ((leg['to'] ?? '').isNotEmpty &&
                                leg['to'] != leg['from'])
                              '至 ${leg['to']}',
                          ].join(' · '),
                        ),
                      ] else ...[
                        if (!plan.before(i).any((l) => l['mode'] == 'WALK'))
                          buffer(colors, i),
                        _JourneyService(ride: leg, number: i + 1, color: tone),
                        if (leg['live'] == true && leg['delayMinutes'] != 0)
                          Text('與表定相差 ${leg['delayMinutes']} 分'),
                        if (start != null &&
                            !stale &&
                            (i == 0 || leg['live'] == true))
                          Text(
                            '● ${(start.difference(appNow()).inSeconds / 60).ceil().clamp(0, 9999)} 分後進站${leg['lowFloor'] == true ? ' · 低地板' : ''}',
                            style: TextStyle(
                              color: colors.primary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        if ((count ?? 0) > 0 ||
                            previous != null ||
                            later != null)
                          Text(
                            [
                              if ((count ?? 0) > 0) '$count 站',
                              if (previous != null) '前一班 ${_hm(previous)}',
                              if (later != null) '後一班 ${_hm(later)}',
                              if (previous == null &&
                                  later == null &&
                                  traversed.isNotEmpty)
                                '經 $traversed',
                            ].join(' · '),
                            style: TextStyle(
                              fontSize: 13,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            shape: const StadiumBorder(),
                            minimumSize: const Size(0, 34),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            side: BorderSide(color: colors.outline),
                            tapTargetSize: MaterialTapTargetSize.padded,
                            textStyle: const TextStyle(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          onPressed: busy ? null : () => choose(i),
                          icon: const Icon(Icons.swap_vert, size: 17),
                          label: const Text('調整此段'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      if (!walk) {
        yield stop(
          colors,
          end,
          leg['to'],
          leg['exit'] ??
              (next == null
                  ? '下車'
                  : '下車 · 轉乘${next['mode'] == 'TRA'
                        ? '臺鐵'
                        : next['mode'] == 'METRO'
                        ? '捷運'
                        : '公車'}'),
          exit: leg['mode'] == 'METRO',
        );
      }
    }
    yield stop(
      colors,
      plan.end,
      widget.destination['label'],
      '目的地',
      last: true,
    );
  }

  Widget buffer(ColorScheme colors, int i) {
    final m = plan.margin(i);
    final status = plan.issue == i ? _RelayStatus.missed : _relayMargin(m);
    final (fg, bg) = status.palette(colors);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(status.icon, size: 16, color: fg),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              plan.buffer(i),
              style: TextStyle(fontWeight: FontWeight.bold, color: fg),
            ),
          ),
        ],
      ),
    );
  }

  Widget stop(
    ColorScheme colors,
    DateTime? at,
    String name,
    String note, {
    bool first = false,
    bool last = false,
    bool exit = false,
  }) => Container(
    color: colors.brightness == Brightness.dark
        ? colors.primary.withValues(alpha: first ? .14 : .065)
        : first
        ? const Color(0xffd9f0f0)
        : const Color(0xffeef8f8),
    padding: const EdgeInsets.symmetric(vertical: 9),
    child: Row(
      children: [
        SizedBox(
          width: 68,
          child: Text(
            _hm(at),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
          ),
        ),
        Icon(
          Icons.trip_origin,
          size: 17,
          color: first ? colors.primary : colors.onSurface,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 16,
                ),
              ),
              Text(
                note,
                style: TextStyle(color: colors.onSurfaceVariant, fontSize: 13),
              ),
            ],
          ),
        ),
        if (last) const Icon(Icons.outlined_flag),
        if (first && at != null && at.difference(appNow()).inMinutes.abs() < 2)
          Text('現在', style: TextStyle(color: colors.primary)),
        if (exit)
          OutlinedButton.icon(
            onPressed: () => _access(context, plan.legs, metroName(name)),
            icon: const Icon(Icons.exit_to_app, size: 16),
            label: const Text('出口'),
          ),
        const SizedBox(width: 12),
      ],
    ),
  );
}

ButtonStyle _journeyButton(BuildContext context, {bool secondary = false}) {
  final c = Theme.of(context).colorScheme;
  return FilledButton.styleFrom(
    minimumSize: const Size(0, 50),
    padding: const EdgeInsets.symmetric(horizontal: 16),
    foregroundColor: secondary
        ? (c.brightness == Brightness.dark
              ? c.primary
              : const Color(0xff00585f))
        : c.onPrimary,
    backgroundColor: secondary
        ? (c.brightness == Brightness.dark
              ? c.primary.withValues(alpha: .14)
              : const Color(0xffd9f0f0))
        : c.primary,
    textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
  );
}

class _SheetGrip extends StatelessWidget {
  const _SheetGrip();
  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      width: 38,
      height: 5,
      margin: const EdgeInsets.only(top: 9, bottom: 16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.outlineVariant,
        borderRadius: BorderRadius.circular(5),
      ),
    ),
  );
}

class _JourneyService extends StatelessWidget {
  const _JourneyService({required this.ride, required this.color, this.number});
  final Json ride;
  final Color color;
  final int? number;
  @override
  Widget build(BuildContext context) {
    final metro = ride['mode'] == 'METRO';
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (number != null)
          CircleAvatar(
            radius: 11,
            backgroundColor: color,
            foregroundColor: Colors.white,
            child: Text(
              '$number',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            ),
          ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(metro ? 18 : 5),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                metro
                    ? Icons.subway
                    : ride['mode'] == 'BUS'
                    ? Icons.directions_bus
                    : Icons.train,
                size: 15,
                color: Colors.white,
              ),
              const SizedBox(width: 3),
              Flexible(
                child: Text(
                  metro && ride['line'] != null ? 'R' : _service(ride),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (metro && ride['line'] != null)
          Text(
            ride['line'],
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        if ((ride['headsign'] ?? '') != '')
          Text(
            '往 ${ride['headsign']}',
            style: TextStyle(
              fontSize: 13,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}
