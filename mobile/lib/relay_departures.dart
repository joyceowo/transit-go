part of 'main.dart';

class _BusOption {
  _BusOption(
    this.index,
    this.stop,
    this.route,
    this.direction,
    this.depart,
    this.arrive,
    this.walk,
    this.meters,
    this.live,
    this.blocked,
  );

  final int index, walk;
  final int? meters;
  final Json stop;
  final String route, direction;
  final DateTime depart;
  final DateTime? arrive;
  final bool live, blocked;

  String get station => _located(stop)
      ? "${stop['name']}|${coords(stop)}"
      : "${stop['name']}|${stop['stopUid'] ?? '$route|$direction'}";
  String get key =>
      '$station|$route|$direction|${depart.millisecondsSinceEpoch ~/ 60000}';
  int margin(DateTime now, int reserve) =>
      (depart.difference(now).inSeconds / 60).floor() - walk - reserve;

  _RelayStatus status(int margin, int reserve) {
    if (blocked || margin + reserve < 0) return _RelayStatus.missed;
    return margin <= 0 ? _RelayStatus.tight : _RelayStatus.ready;
  }

  static _BusOption? read(Json row, int index, DateTime received) {
    final legs = (row['legs'] as List? ?? []).whereType<Json>();
    final ride = legs.where(_rideLeg).firstOrNull;
    if (ride != null && ride['mode'] != 'BUS') return null;
    if (ride == null && row['badgeType'] != 'BUS_DIRECT') return null;
    final info = row['catchability'] as Json? ?? const {};
    final seconds = info['etaSeconds'] as int?;
    final eta = info['recommendedEtaMinutes'] as int?;
    final scheduled = DateTime.tryParse(ride?['depart'] ?? '');
    final timestamp = DateTime.tryParse(info['updatedAt'] ?? '') ?? received;
    if (scheduled == null &&
        (seconds == null && eta == null ||
            info['status'] == 'STALE' ||
            received.difference(timestamp).inSeconds > 90)) {
      return null;
    }
    final depart =
        scheduled ?? timestamp.add(Duration(seconds: seconds ?? eta! * 60));
    final point = _points(ride ?? row).firstOrNull;
    final stop = <String, dynamic>{
      ...?row['boardingStop'] as Json?,
      ...?point,
      if (ride != null) 'name': ride['from'],
    };
    final walks = legs
        .takeWhile((l) => !_rideLeg(l))
        .where((l) => l['mode'] == 'WALK');
    final walkSeconds = walks.fold<int>(
      0,
      (sum, l) =>
          sum +
          DateTime.parse(
            l['arrive'],
          ).difference(DateTime.parse(l['depart'])).inSeconds,
    );
    final walk = stop['walkMinutes'] as int? ?? (walkSeconds / 60).ceil();
    final meters =
        stop['walkMeters'] as int? ??
        (walks.isEmpty
            ? null
            : walks.fold<int>(0, (sum, l) => sum + (l['meters'] as int? ?? 0)));
    final blocked = (row['legChecks'] as List? ?? []).any(
      (c) => c['status'] == 'SUSPENDED',
    );
    return _BusOption(
      index,
      stop,
      ride?['name'] ?? row['routeTitle'] ?? '公車',
      ride?['headsign'] ?? '',
      depart,
      DateTime.tryParse(row['arrival'] ?? ''),
      walk,
      meters,
      scheduled == null && seconds != null,
      blocked,
    );
  }
}

List<_BusOption> _busOptions(List<Json> rows, DateTime received) {
  final unique = <String, _BusOption>{};
  for (final (i, row) in rows.indexed) {
    final option = _BusOption.read(row, i, received);
    if (option == null) continue;
    final old = unique[option.key];
    if (old == null ||
        old.blocked && !option.blocked ||
        old.blocked == option.blocked &&
            option.arrive != null &&
            (old.arrive == null || option.arrive!.isBefore(old.arrive!))) {
      unique[option.key] = option;
    }
  }
  return unique.values.toList()..sort((a, b) => a.depart.compareTo(b.depart));
}

extension _RelayTimes on _BoardState {
  int get reserve =>
      relayReserve ?? widget.owner.widget.prefs?.getInt('relayReserve') ?? 2;

  void updateDepartures(Json result, DateTime now, bool background) {
    final rows = (result['candidates'] as List? ?? []).cast<Json>().toList();
    final previous = (data?['candidates'] as List? ?? []).cast<Json>();
    String? choice;
    if (background && previous.isNotEmpty && rows.isNotEmpty) {
      if (manualRelay && relayCandidate < previous.length) {
        choice = _BusOption.read(
          previous[relayCandidate],
          relayCandidate,
          receivedAt,
        )?.key;
      }
      final known = _busOptions(rows, now).map((b) => b.key).toSet();
      if (known.isNotEmpty && result['maasStatus'] == 'OK') {
        // Only retain recently queried scheduled trips for this origin and direction.
        for (final bus in _busOptions(previous, receivedAt)) {
          final row = previous[bus.index];
          final queried = row['_laterAt'] as DateTime?;
          if (queried != null &&
              now.difference(queried).inSeconds < 90 &&
              bus.depart.isAfter(now) &&
              known.add(bus.key)) {
            rows.add(row);
          }
        }
      }
    }
    result['candidates'] = rows;
    final buses = _busOptions(rows, now);
    final selected = buses
        .where((b) => b.key == choice && !b.blocked)
        .firstOrNull;
    manualRelay = selected != null;
    relayCandidate = selected?.index ?? 0;
    recommendBus(buses, now);
  }

  void pickDeparture(int index) {
    relayCandidate = index;
    manualRelay = true;
  }

  void recommendBus(List<_BusOption> buses, DateTime now) {
    if (manualRelay ||
        buses.isEmpty ||
        !buses.any((b) => b.index == relayCandidate)) {
      return;
    }
    final safe = buses
        .where((b) => !b.blocked && b.margin(now, reserve) > 0)
        .toList();
    if (safe.isEmpty) return;
    safe.sort((a, b) {
      if (a.arrive != null && b.arrive != null) {
        return a.arrive!.compareTo(b.arrive!);
      }
      if (a.arrive != null) return -1;
      if (b.arrive != null) return 1;
      return a.depart.compareTo(b.depart);
    });
    relayCandidate = safe.first.index;
  }

  Future<void> fetchLater(int id, Json request) async {
    if (refreshingRelay ||
        fetchingLater ||
        data?['candidates'] == null ||
        data?['source'] == 'Demo') {
      return;
    }
    final rows = (data!['candidates'] as List).cast<Json>().toList();
    var buses = _busOptions(rows, receivedAt);
    final limit = expandedDepartures ? 5 : 3;
    if (buses.isEmpty ||
        buses.length >= limit ||
        buses.every((b) => rows[b.index]['demo'] == true)) {
      return;
    }
    updateRelay(() {
      fetchingLater = true;
      laterFailed = false;
    });
    try {
      for (
        var attempt = 0;
        attempt < limit - 1 && buses.length < limit;
        attempt++
      ) {
        final last = buses.last;
        // The routing API takes origin departure time, not boarding time.
        final cursor = last.depart
            .subtract(Duration(minutes: last.walk))
            .add(const Duration(minutes: 1));
        final earliest = DateTime.now().toUtc().add(const Duration(minutes: 1));
        final next = await widget.query('journey/realtime-board', {
          ...request,
          if (buses.every((b) => (rows[b.index]['transferCount'] ?? 0) == 0))
            'modes': const ['BUS'],
          'depart': (cursor.isAfter(earliest) ? cursor : earliest)
              .toUtc()
              .toIso8601String(),
        });
        if (!mounted || version != id) return;
        if (next['maasStatus'] != null && next['maasStatus'] != 'OK') {
          laterFailed = true;
          break;
        }
        final known = buses.map((b) => b.key).toSet();
        final extra = (next['candidates'] as List? ?? [])
            .whereType<Json>()
            .toList();
        final added = _busOptions(extra, receivedAt)
            .where((b) => b.depart.isAfter(last.depart) && known.add(b.key))
            .take(limit - buses.length)
            .toList();
        if (added.isEmpty) break;
        for (final bus in added) {
          rows.add({...extra[bus.index], '_laterAt': DateTime.now()});
        }
        buses = _busOptions(rows, receivedAt);
        updateRelay(() {
          data = {...data!, 'candidates': List<Json>.of(rows)};
          recommendBus(buses, DateTime.now());
        });
      }
    } catch (_) {
      if (mounted && version == id) laterFailed = true;
    } finally {
      if (mounted && version == id) updateRelay(() => fetchingLater = false);
    }
  }

  Future<void> changeReserve() async {
    final value = await showModalBottomSheet<int>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => ListView(
        shrinkWrap: true,
        children: [
          const ListTile(
            title: Text('額外預留時間'),
            subtitle: Text('從到站倒數扣除步行時間，再預留等紅燈的時間。'),
          ),
          for (int i = 0; i <= 10; i++)
            ListTile(
              selected: reserve == i,
              trailing: reserve == i ? const Icon(Icons.check) : null,
              title: Text(switch (i) {
                0 => '趕時間 · 0 分',
                2 => '一般 · 2 分',
                4 => '從容 · 4 分',
                _ => '自訂 · $i 分',
              }),
              onTap: () => Navigator.pop(context, i),
            ),
        ],
      ),
    );
    if (!mounted || value == null) return;
    updateRelay(() {
      relayReserve = value;
      manualRelay = false;
    });
    await widget.owner.widget.prefs?.setInt('relayReserve', value);
  }

  Future<void> useCurrentPosition() async {
    final id = version;
    updateRelay(() => locatingRelay = true);
    try {
      final point = await widget.owner.widget.locate();
      if (!mounted || id != version) return;
      if (!inRegion(point)) throw const FormatException();
      origin = point;
      locatedRelay = true;
      await load();
    } catch (_) {
      if (mounted && id == version) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('無法取得雙北附近的位置，請確認定位權限與收訊。')),
        );
      }
    } finally {
      if (mounted) updateRelay(() => locatingRelay = false);
    }
  }

  Widget departurePanel(List<_BusOption> buses, bool demo, DateTime now) {
    final colors = Theme.of(context).colorScheme;
    final groups = <String, List<_BusOption>>{};
    final current = buses.where((b) => b.index == relayCandidate).firstOrNull;
    for (final bus in buses.take(expandedDepartures ? 5 : 3)) {
      (groups[bus.station] ??= []).add(bus);
    }
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 6, 0),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    '附近班次',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
                  ),
                ),
                TextButton.icon(
                  onPressed: changeReserve,
                  icon: const Icon(Icons.tune, size: 18),
                  label: Text('預留 $reserve 分'),
                ),
              ],
            ),
          ),
          for (final group in groups.values) ...[
            stationTile(group.first, demo, current),
            for (final bus in group)
              Builder(
                builder: (context) {
                  final margin = bus.margin(now, reserve);
                  final selected = relayCandidate == bus.index;
                  final status = stale
                      ? _RelayStatus.unknown
                      : bus.status(margin, reserve);
                  final label = bus.blocked
                      ? '停駛'
                      : stale
                      ? '待更新'
                      : margin < 0
                      ? '差 ${-margin} 分'
                      : '緩衝 $margin 分';
                  return ListTile(
                    key: ValueKey(bus.key),
                    selected: selected,
                    selectedTileColor: colors.primaryContainer.withValues(
                      alpha: 0.4,
                    ),
                    onTap: bus.blocked || stale
                        ? null
                        : () => updateRelay(() => pickDeparture(bus.index)),
                    title: Text(
                      "${bus.route}${bus.direction.isEmpty ? '' : ' 往${bus.direction}'}",
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                      [
                        if (selected)
                          manualRelay
                              ? '已選'
                              : margin > 0 && !stale && !bus.blocked
                              ? '推薦'
                              : '目前方案',
                        if (demo) '示範',
                        bus.live ? '即時預估' : '表定',
                        if (bus.arrive != null)
                          '${taipei(bus.arrive!.toIso8601String())} 抵達',
                      ].join(' · '),
                    ),
                    trailing: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            taipei(bus.depart.toIso8601String()),
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            label,
                            style: TextStyle(
                              fontSize: 12,
                              color: status.palette(colors).$1,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
          ],
          if (fetchingLater)
            const LinearProgressIndicator()
          else if (laterFailed)
            TextButton(
              onPressed: () => fetchLater(version, journeyRequest()),
              child: const Text('後續班次查詢失敗，重試'),
            )
          else if (buses.length < (expandedDepartures ? 5 : 3))
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text('目前僅查到以上班次', textAlign: TextAlign.center),
            ),
          if (expandedDepartures || buses.length >= 3)
            TextButton(
              onPressed: fetchingLater
                  ? null
                  : () {
                      updateRelay(
                        () => expandedDepartures = !expandedDepartures,
                      );
                      if (expandedDepartures) {
                        fetchLater(version, journeyRequest());
                      }
                    },
              child: Text(expandedDepartures ? '收合班次' : '更多班次'),
            ),
        ],
      ),
    );
  }

  Widget stationTile(_BusOption bus, bool demo, _BusOption? current) {
    final extra =
        current?.meters == null ||
            bus.meters == null ||
            bus.station == current!.station
        ? 0
        : bus.meters! - current.meters!;
    final stop = bus.stop;
    final located = _located(stop);
    return ListTile(
      tileColor: Theme.of(context).colorScheme.surfaceContainerLow,
      title: Text(stop['name'] ?? '上車站'),
      subtitle: Text(
        [
          if (bus.meters != null) '${bus.meters} m',
          '步行 ${bus.walk} 分',
          if (extra > 0) '多走 $extra m',
          if (!located) '未提供座標',
        ].join(' · '),
      ),
      trailing: located
          ? IconButton(
              tooltip: '步行地圖與導航',
              icon: const Icon(Icons.directions_walk),
              onPressed: () => _showSegment(context, {
                'mode': 'WALK',
                'minutes': bus.walk,
                'meters':
                    bus.meters ??
                    Geolocator.distanceBetween(
                      origin['lat'],
                      origin['lng'],
                      stop['lat'],
                      stop['lng'],
                    ).round(),
                'waypoints': [
                  {...origin, 'name': origin['label']},
                  stop,
                ],
                'straight': bus.live,
              }, demo),
            )
          : null,
    );
  }
}
