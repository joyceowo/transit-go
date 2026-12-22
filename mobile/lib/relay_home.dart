part of 'main.dart';

const _relayDarkBar = Color(0xff0b2428);

class _RelayBrand extends StatelessWidget {
  const _RelayBrand({
    required this.configured,
    this.location,
    this.onLocate,
    this.located = false,
  });
  final VoidCallback? onLocate;
  final bool located;

  final bool configured;
  final String? location;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(7),
        child: Image.asset(
          'assets/mascot/app_icon.png',
          excludeFromSemantics: true,
          width: onLocate == null ? 28 : 29,
          height: onLocate == null ? 28 : 29,
          cacheWidth: (28 * MediaQuery.devicePixelRatioOf(context)).ceil(),
        ),
      ),
      const SizedBox(width: 8),
      Text(
        '搭搭虎',
        style: TextStyle(
          fontWeight: FontWeight.w900,
          fontSize: MediaQuery.sizeOf(context).width < 330
              ? 18
              : onLocate == null
              ? null
              : 23,
          letterSpacing: onLocate == null ? null : .5,
        ),
      ),
      if (configured && location != null) ...[
        SizedBox(width: onLocate == null ? 12 : 14),
        if (onLocate != null)
          Flexible(
            child: Tooltip(
              message: located ? '回到原起點' : '從目前位置出發',
              child: InkWell(
                onTap: onLocate,
                child: SizedBox(
                  height: 44,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        located ? Icons.undo : Icons.location_on_outlined,
                        size: 25,
                        color: Theme.of(context).brightness == Brightness.dark
                            ? Theme.of(context).colorScheme.onSurfaceVariant
                            : null,
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          location!,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color:
                                Theme.of(context).brightness == Brightness.dark
                                ? Theme.of(context).colorScheme.onSurfaceVariant
                                : const Color(0xffddf3f3),
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          )
        else ...[
          const Icon(Icons.location_on_outlined, size: 18),
          const SizedBox(width: 3),
          Flexible(
            child: Text(
              location!,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Color(0xffddf3f3), fontSize: 12),
            ),
          ),
        ],
      ],
    ],
  );
}

// Adjacent slices of the same departure gradient.
BoxDecoration _departureBand(int start, int end) =>
    BoxDecoration(gradient: LinearGradient(colors: [Color(start), Color(end)]));

class _StationHeader extends StatelessWidget {
  const _StationHeader({
    super.key,
    required this.title,
    required this.detail,
    this.time,
    this.departure = false,
    this.arrived = false,
    this.showMaster = true,
    this.tutorial = false,
    required this.below,
  });

  final String title;
  final String detail;
  final String? time;
  final bool arrived;
  final bool departure;
  final bool showMaster;
  final bool tutorial;
  final Widget below;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final background = arrived
        ? (dark ? const Color(0xff11341f) : const Color(0xffdff2e5))
        : (dark ? _relayDarkBar : teal);
    // Paint the lower panel first so its top edge runs behind the paws.
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      verticalDirection: VerticalDirection.up,
      children: [
        below,
        ColoredBox(
          color: background,
          child: DecoratedBox(
            decoration: departure && dark
                ? _departureBand(0xff0b292d, 0xff0f4a4f)
                : departure
                ? _departureBand(0xff005f66, 0xff007e83)
                : BoxDecoration(color: background),
            child: Padding(
              padding: departure
                  ? const EdgeInsets.fromLTRB(18, 0, 20, 0)
                  : const EdgeInsets.fromLTRB(18, 8, 14, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        bottom: departure
                            ? 16
                            : tutorial
                            ? 22
                            : 14,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (arrived)
                            Row(
                              children: [
                                Icon(
                                  Icons.check,
                                  size: 18,
                                  color: dark ? const Color(0xff66d08e) : green,
                                ),
                                const SizedBox(width: 4),
                                const Flexible(
                                  child: Text(
                                    '已抵達目的地',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          Text.rich(
                            TextSpan(
                              children: [
                                if (time != null)
                                  TextSpan(
                                    text: time,
                                    style: TextStyle(
                                      fontSize: 39,
                                      fontWeight: departure
                                          ? FontWeight.w700
                                          : null,
                                    ),
                                  ),
                                TextSpan(
                                  text: time == null ? title : ' $title',
                                  style: departure
                                      ? const TextStyle(
                                          wordSpacing: 4,
                                          fontSize: 20.5,
                                        )
                                      : null,
                                ),
                              ],
                            ),
                            style: TextStyle(
                              fontSize: time == null ? 22 : 19,
                              height: 1.2,
                              fontWeight: FontWeight.w900,
                              color: arrived
                                  ? Theme.of(context).colorScheme.onSurface
                                  : Colors.white,
                            ),
                          ),
                          SizedBox(
                            height: departure
                                ? 3
                                : tutorial
                                ? 12
                                : 5,
                          ),
                          Text(
                            detail,
                            style: TextStyle(
                              fontSize: 13,
                              wordSpacing: departure ? 1.8 : null,
                              color: arrived || dark
                                  ? Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant
                                  : const Color(0xffddf3f3),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (showMaster)
                    Transform.translate(
                      offset: departure ? const Offset(0, 3) : Offset.zero,
                      child: _StationMaster(
                        width: MediaQuery.sizeOf(context).width < 360
                            ? 76
                            : departure
                            ? 96
                            : 98,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// V11 uses 24-unit outlines. NavigationDestination supplies the label and state.
enum _NavSymbol { relay, plan, live, network, profile }

class _NavIcon extends StatelessWidget {
  const _NavIcon(this.symbol);
  final _NavSymbol symbol;
  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size.square(23),
    painter: _NavPainter(
      symbol,
      IconTheme.of(context).color ??
          Theme.of(context).colorScheme.onSurfaceVariant,
    ),
  );
}

class _NavPainter extends CustomPainter {
  const _NavPainter(this.symbol, this.color);
  final _NavSymbol symbol;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final pen = Paint()
      ..color = color
      ..strokeWidth = 1.9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    final fill = Paint()..color = color;
    switch (symbol) {
      case _NavSymbol.relay:
        const points = [Offset(6, 17.5), Offset(12, 7), Offset(18.5, 15.5)];
        canvas.drawPath(Path()..addPolygon(points, false), pen);
        for (final p in points) {
          canvas.drawCircle(p, 3.35, fill);
        }
      case _NavSymbol.plan:
        for (var i = 0; i < 2; i++) {
          canvas.drawPath(
            Path()
              ..moveTo(8, 19.5)
              ..lineTo(8, 4.5)
              ..moveTo(4.8, 7.7)
              ..lineTo(8, 4.5)
              ..lineTo(11.2, 7.7),
            pen,
          );
          canvas.translate(24, 24);
          canvas.scale(-1, -1);
        }
      case _NavSymbol.live:
        canvas.drawCircle(const Offset(12, 12), 2.95, fill);
        for (final radius in [6.0, 10.0]) {
          final oval = Rect.fromCircle(
            center: const Offset(12, 12),
            radius: radius,
          );
          for (final start in const [-pi / 4, 3 * pi / 4]) {
            canvas.drawArc(oval, start, pi / 2, false, pen);
          }
        }
      case _NavSymbol.network:
        canvas.drawPath(
          Path()
            ..moveTo(5.5, 6.5)
            ..lineTo(13.5, 6.5)
            ..arcToPoint(
              const Offset(13.5, 14.5),
              radius: const Radius.circular(4),
            )
            ..lineTo(10.5, 14.5)
            ..arcToPoint(
              const Offset(10.5, 20.5),
              radius: const Radius.circular(3),
              clockwise: false,
            )
            ..lineTo(18.5, 20.5),
          pen,
        );
        canvas.drawCircle(const Offset(5.5, 6.5), 2, pen);
        canvas.drawCircle(const Offset(18.5, 18), 2, pen);
      case _NavSymbol.profile:
        canvas.drawCircle(const Offset(12, 8), 3.7, pen);
        canvas.drawPath(
          Path()
            ..moveTo(4.5, 20.5)
            ..cubicTo(5.3, 16.5, 8.2, 14.5, 12, 14.5)
            ..cubicTo(15.8, 14.5, 18.7, 16.5, 19.5, 20.5),
          pen,
        );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_NavPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.symbol != symbol;
}

class _RelayNavigation extends StatelessWidget {
  const _RelayNavigation({
    required this.front,
    required this.relay,
    required this.child,
  });

  final bool front, relay;
  final NavigationBar child;

  @override
  Widget build(BuildContext context) {
    if (!relay) return child;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      child: Stack(
        children: [
          NavigationBarTheme(
            data: theme.navigationBarTheme.copyWith(
              height: child.selectedIndex == 2 || front ? 57 : 58,
              labelPadding: child.selectedIndex == 2 || front
                  ? const EdgeInsets.only(bottom: 5)
                  : null,
              indicatorColor: Colors.transparent,
              iconTheme: WidgetStateProperty.resolveWith(
                (states) => IconThemeData(
                  size: 21,
                  color: states.contains(WidgetState.selected)
                      ? colors.primary
                      : colors.onSurfaceVariant,
                ),
              ),
              labelTextStyle: WidgetStateProperty.resolveWith(
                (states) => TextStyle(
                  fontSize: 12,
                  color: states.contains(WidgetState.selected)
                      ? colors.primary
                      : colors.onSurfaceVariant,
                  height: child.selectedIndex == 2 || front ? 1.1 : null,
                  fontWeight:
                      (child.selectedIndex == 2 || front) &&
                          !states.contains(WidgetState.selected)
                      ? FontWeight.w400
                      : FontWeight.w700,
                ),
              ),
            ),
            child: child,
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (child.selectedIndex > 0)
                    Spacer(flex: child.selectedIndex),
                  Expanded(
                    child: Center(
                      heightFactor: 1,
                      child: Container(
                        height: 3,
                        width: 32,
                        decoration: BoxDecoration(
                          color: colors.primary,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                  ),
                  if (child.selectedIndex < 4)
                    Spacer(flex: 4 - child.selectedIndex),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

extension on _BoardState {
  Future<void> toggleRelayOrigin() async {
    if (locatingRelay) return;
    if (locatedRelay) {
      locatedRelay = false;
      origin = widget.owner.shortcuts[returningHome ? '公司' : '住家']!;
      load();
    } else {
      await useCurrentPosition();
    }
  }

  Widget relayDashboard(List<Json> rows) {
    final now = appNow();
    final buses = rows.isEmpty ? <_BusOption>[] : _busOptions(rows, receivedAt);
    if (!stale && !refreshingRelay) recommendBus(rows, buses, now);
    final row = rows.elementAtOrNull(relayCandidate);
    final selectedBus = buses
        .where((bus) => bus.index == relayCandidate)
        .firstOrNull;
    final updated = row?['catchability']?['updatedAt'];
    final updatedAt = updated is String ? DateTime.tryParse(updated) : null;
    final expired =
        stale ||
        (updatedAt != null && appNow().difference(updatedAt).inSeconds >= 90);
    final arrival = switch (row?['arrival']) {
      final String value => taipei(value),
      _ => row?['estimatedArrivalTime'] as String?,
    };
    final minutes = row?['totalDurationMinutes'];
    final owner = widget.owner;
    final colors = Theme.of(context).colorScheme;
    final bar = owner.dark ? _relayDarkBar : teal;
    final home = owner.relayFront;
    final planned =
        home &&
        row?['legs'] is List &&
        (row?['transferCount'] ?? 0) > 0 &&
        arrival != null &&
        data?['fallback'] != true &&
        !expired &&
        error == null;
    final demo = data?['source'] == 'Demo' || row?['demo'] == true;
    final destinationName = destination['label'] as String;

    return RefreshIndicator(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 16),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          _ReturnNotice(owner),
          DecoratedBox(
            decoration: home && owner.dark
                ? _departureBand(0xff0b2529, 0xff0f474c)
                : home
                ? _departureBand(0xff005b62, 0xff007b80)
                : BoxDecoration(color: bar),
            child: Padding(
              padding: EdgeInsets.fromLTRB(18, home ? 0 : 4, home ? 14 : 18, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 7,
                    runSpacing: 5,
                    children: [
                      for (final (home, name, icon) in [
                        (
                          false,
                          '常用行程',
                          owner.relayFront
                              ? Icons.business
                              : Icons.route_outlined,
                        ),
                        (
                          true,
                          '返程',
                          owner.relayFront
                              ? Icons.home_outlined
                              : Icons.swap_vert,
                        ),
                      ])
                        _RelayDirection(
                          icon: icon,
                          label: name,
                          selected: returningHome == home,
                          onPressed: () {
                            if (returningHome == home) return;
                            owner.selectRelayDirection(home);
                            locatedRelay = false;
                            origin = owner.shortcuts[home ? '公司' : '住家']!;
                            destination = owner.shortcuts[home ? '住家' : '公司']!;
                            load();
                          },
                        ),
                      _RelayDirection(
                        icon: Icons.add,
                        label: '新增',
                        onPressed: () => owner.selectTab(0),
                      ),
                      if (home && row != null)
                        TextButton(
                          onPressed: () => showJourney(row),
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.white,
                            padding: EdgeInsets.fromLTRB(
                              MediaQuery.sizeOf(context).width >= 380 &&
                                      MediaQuery.textScalerOf(
                                            context,
                                          ).scale(13) <=
                                          13
                                  ? 28
                                  : 0,
                              0,
                              0,
                              12,
                            ),
                            textStyle: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('行程詳情'),
                              ExcludeSemantics(child: Text(' ›')),
                            ],
                          ),
                        )
                      else if (!home)
                        IconButton(
                          tooltip: locatedRelay ? '回到原起點' : '從目前位置出發',
                          color: Colors.white,
                          icon: Icon(
                            locatedRelay ? Icons.undo : Icons.my_location,
                          ),
                          onPressed: locatingRelay ? null : toggleRelayOrigin,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (data?['affectedLegs'] case final List affected) ...[
            ColoredBox(
              key: ValueKey('relay-${data!['scenario']}'),
              color: bar,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 36),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '今天這條接力搭不了',
                      style: TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      '示範資料 · ${data?['scenarioTitle']}',
                      style: const TextStyle(color: Colors.white),
                    ),
                  ],
                ),
              ),
            ),
            Transform.translate(
              offset: const Offset(0, -24),
              child: Card(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.cancel, color: Colors.red),
                      title: Text(
                        '${affected.length} 段中有 ${affected.where((r) => r[2] == true).length} 段停駛',
                        style: const TextStyle(
                          color: Colors.red,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      subtitle: const Text('請確認營運公告，再選擇替代方案。'),
                    ),
                    const Divider(height: 1),
                    for (final (i, item) in affected.indexed)
                      ListTile(
                        leading: CircleAvatar(
                          radius: 13,
                          child: Text('${i + 1}'),
                        ),
                        title: Text(item[0]),
                        subtitle: Text(item[1]),
                        trailing: Text(
                          item[2] ? '停駛' : '正常',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: item[2] ? Colors.red : colors.primary,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 18),
              child: Text(
                '其他可行路線',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ] else if (data?['fallback'] == true &&
              data?['scenarioTitle'] is String)
            _InfoStrip(data!['scenarioTitle'], status: _TransitStatus.missed),
          _StationHeader(
            departure: home,
            key: data?['scenario'] == null || data?['affectedLegs'] != null
                ? null
                : ValueKey('relay-${data!['scenario']}'),
            time: arrival,
            title: arrival == null ? '我的接力' : '抵達',
            detail: [
              if (expired) '資料延遲 · 請下拉更新',
              if (data != null && (expired || data?['fallback'] == true))
                '上次取得 ${taipei(receivedAt.toUtc().toIso8601String())}',
              if (row != null && error != null) error!,
              if (data?['fallback'] == true) '部分交通資料未更新',
              if (demo && !planned) '示範資料',
              if (planned) ...[
                locatedRelay ? '目前位置出發' : '現在出發',
                if (minutes != null) '全程 $minutes 分',
              ],
              if (!expired)
                if (_time(row?['arrival']) case final at?)
                  _relative(
                    at,
                    owner.goalFor(
                      origin,
                      destination,
                      _time(row?['departure']) ?? now,
                    ),
                  ),
              if (!planned && minutes != null) '全程 $minutes 分',
              if (!planned)
                "${locatedRelay ? '目前位置' : origin['label']} → $destinationName",
            ].where((s) => s.isNotEmpty).join(' · '),
            showMaster:
                row != null &&
                !expired &&
                error == null &&
                !const {
                  'TIGHT',
                  'MISSED',
                }.contains(row['catchability']?['status']),
            below: Stack(
              children: [
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: 50,
                  child: DecoratedBox(
                    decoration: home && owner.dark
                        ? _departureBand(0xff0c2d31, 0xff104e53)
                        : home
                        ? _departureBand(0xff00636a, 0xff008388)
                        : BoxDecoration(color: bar),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Material(
                    elevation: 1,
                    shadowColor: colors.outlineVariant,
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(16),
                    clipBehavior: Clip.antiAlias,
                    child: switch (row) {
                      final Json candidate => _RelayJourney(
                        row: candidate,
                        firstBus: selectedBus,
                        reserve: reserve,
                        destinationName: destinationName,
                        destinationLabel:
                            (home ? destination['description'] : null) ??
                            destination['label'] as String,
                        stale: expired,
                        demo: demo,
                        onDetails: () => showJourney(candidate),
                        onStart: (legs) => owner.openRide(
                          tripKey: pairKey(origin, destination),
                          goal: owner.goalFor(
                            origin,
                            destination,
                            _time(row['departure']) ?? appNow(),
                          ),
                          legs: legs,
                          demo: demo,
                          reminders: owner.todayPin(
                            pairKey(origin, destination),
                          ),
                        ),
                        onChange: () => chooseRelay(rows),
                        onRefresh: load,
                      ),
                      _ when error != null => ListTile(
                        title: Text(error!),
                        trailing: IconButton(
                          tooltip: '重新載入',
                          onPressed: load,
                          icon: const Icon(Icons.refresh),
                        ),
                      ),
                      _ when data == null => const Padding(
                        padding: EdgeInsets.all(18),
                        child: LinearProgressIndicator(),
                      ),
                      _ => _StatePanel(
                        icon: Icons.alt_route,
                        title: data?['scenario'] == 'S11'
                            ? '末班車已過'
                            : '查無符合條件的路線',
                        detail: '可以調整起訖點、時間或運具再搜尋。',
                        action: FilledButton.tonal(
                          onPressed: () => owner.route(origin, destination),
                          child: const Text('調整搜尋條件'),
                        ),
                      ),
                    },
                  ),
                ),
              ],
            ),
          ),
          if (planned)
            Center(
              child: Text(
                [
                  if (demo) '示範資料',
                  "${locatedRelay ? '目前位置' : origin['label']} → $destinationName",
                ].join(' · '),
              ),
            ),
          if (buses.isNotEmpty) departurePanel(buses, demo, now, expired),
          if (owner.saved.isNotEmpty) ...[
            const _SectionBand('其他接力'),
            for (final key in owner.saved)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: _savedPair(owner, key),
              ),
          ],
        ],
      ),
    );
  }

  Widget? _choiceDetails(_BusOption? bus, Json row, {required bool nearest}) {
    if (bus == null) {
      final stop = row['boardingStop']?['name'];
      return row['badgeType'] == 'BUS_DIRECT'
          ? Text(
              [
                "${stop ?? '上車站'}",
                if (row['boardingStop']?['walkMeters'] case final int m)
                  '直線約 $m m',
                '暫無到站時間',
              ].join(' · '),
            )
          : null;
    }
    return Text(
      [
        "${bus.stop['name']} · ${bus.live ? '預估' : '表定'} ${taipei(bus.depart.toIso8601String())}",
        if (bus.direction.isNotEmpty) '往${bus.direction}',
        bus.blocked ? '停駛' : '步行 ${bus.walk} 分',
        if (bus.meters != null) '${bus.live ? "直線約 " : ""}${bus.meters} m',
        if (nearest) '最近站牌',
        if (manualRelay && bus.index == relayCandidate) '已選',
      ].join(' · '),
    );
  }

  Future<void> chooseRelay(List<Json> rows) async {
    final owner = widget.owner;
    final choices = {
      for (final bus in _busOptions(rows, receivedAt)) bus.index: bus,
    };
    if (rows.length < 2 && !fetchingLater && choices.isEmpty) {
      owner.route(origin, destination);
      return;
    }
    final requestVersion = version;
    final now = appNow();
    final groups = <Object, List<int>>{};
    for (final (index, row) in rows.indexed) {
      final bus = choices[index];
      // Direct live boards include the direction in the route title.
      final title = row['routeTitle'];
      final Object key;
      if (bus != null) {
        key = bus.service;
      } else if (_BusOption.read(row, index, receivedAt) != null) {
        continue; // Duplicate already resolved by _busOptions.
      } else if (row['badgeType'] == 'BUS_DIRECT' && title is String) {
        key = (title, '');
      } else {
        key = index;
      }
      (groups[key] ??= []).add(index);
    }
    final nearest = <int>{};
    for (final group in groups.values) {
      final buses = group
          .map((i) => choices[i])
          .whereType<_BusOption>()
          .toList();
      num meters(int i) =>
          choices[i]?.meters ??
          rows[i]['boardingStop']?['walkMeters'] ??
          double.infinity;
      group.sort((a, b) => meters(a).compareTo(meters(b)));
      if (group.length > 1 &&
          meters(group.last).isFinite &&
          meters(group.first) < meters(group[1])) {
        nearest.add(group.first);
      }
      if (buses.isEmpty) continue;
      final best = bestBus(buses, now, sameService: true);
      final index = manualRelay && group.contains(relayCandidate)
          ? relayCandidate
          : best.index;
      if (!best.blocked || buses.length == group.length) {
        group.remove(index);
        group.insert(0, index);
      }
    }
    final expanded = <int>{};
    final options = rows.map((row) {
      final time = row['arrival'];
      final name = row['routeTitle'] ?? '接力方案';
      return time is String ? '${taipei(time)} 抵達 · $name' : '$name';
    }).toList();
    final selected = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, refresh) => ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text('其他路線')),
            if (rows.length == 1)
              ListTile(
                title: Text(
                  fetchingLater
                      ? '正在查詢後續班次，請稍後查看附近班次'
                      : laterFailed
                      ? '後續班次查詢失敗'
                      : '目前僅查到這一班',
                ),
              ),
            for (final group in groups.values)
              for (final index
                  in expanded.contains(group.first) ? group : group.take(1))
                ListTile(
                  title: Text(options[index]),
                  subtitle: _choiceDetails(
                    choices[index],
                    rows[index],
                    nearest: nearest.contains(index),
                  ),
                  trailing: index == group.first && group.length > 1
                      ? IconButton(
                          tooltip: expanded.contains(index)
                              ? '收合其他站牌與班次'
                              : '展開其他站牌與班次',
                          icon: Icon(
                            expanded.contains(index)
                                ? Icons.expand_less
                                : Icons.expand_more,
                          ),
                          onPressed: () => refresh(() {
                            if (!expanded.remove(index)) expanded.add(index);
                          }),
                        )
                      : null,
                  selected: index == relayCandidate,
                  onTap: choices[index]?.blocked == true
                      ? null
                      : () => Navigator.pop(sheetContext, index),
                ),
            ListTile(
              title: const Text('查看其他班次'),
              onTap: () => Navigator.pop(sheetContext, rows.length),
            ),
          ],
        ),
      ),
    );
    if (!mounted || version != requestVersion || selected == null) return;
    if (selected == rows.length) {
      owner.route(origin, destination);
    } else {
      updateRelay(() => pickDeparture(selected));
    }
  }
}

class _RelayDirection extends StatelessWidget {
  const _RelayDirection({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.selected = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool selected;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: TextButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 15),
      label: Text(label),
      style: TextButton.styleFrom(
        foregroundColor: selected
            ? (Theme.of(context).brightness == Brightness.dark
                  ? const Color(0xff0b2428)
                  : const Color(0xff00585f))
            : const Color(0xffddf3f3),
        backgroundColor: selected
            ? (Theme.of(context).brightness == Brightness.dark
                  ? const Color(0xff45cccf)
                  : Colors.white)
            : Colors.transparent,
        side: selected
            ? BorderSide.none
            : const BorderSide(color: Colors.white38),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        minimumSize: Size(0, 36),
        textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}

enum _RelayStatus {
  ready('接得上', Icons.check),
  tight('需快步', Icons.schedule),
  missed('接不上', Icons.close),
  unknown('待確認', Icons.info_outline);

  const _RelayStatus(this.label, this.icon);
  final String label;
  final IconData icon;

  (Color, Color) palette(ColorScheme colors) {
    final dark = colors.brightness == Brightness.dark;
    return switch (this) {
      ready =>
        dark
            ? (const Color(0xff66d08e), const Color(0xff11341f))
            : (const Color(0xff177a42), const Color(0xffdff2e5)),
      tight =>
        dark
            ? (const Color(0xfff4b95e), const Color(0xff39290b))
            : (const Color(0xff935000), const Color(0xffffefd3)),
      missed => (colors.error, colors.errorContainer),
      unknown => (colors.onSurfaceVariant, colors.surfaceContainerLow),
    };
  }
}

_RelayStatus _relayMargin(int? buffer) => switch (buffer) {
  null => _RelayStatus.unknown,
  < 0 => _RelayStatus.missed,
  < 3 => _RelayStatus.tight,
  _ => _RelayStatus.ready,
};

class _RelayJourney extends StatelessWidget {
  final _BusOption? firstBus;
  final int reserve;
  const _RelayJourney({
    required this.firstBus,
    required this.reserve,
    required this.row,
    required this.destinationName,
    required this.destinationLabel,
    required this.stale,
    required this.demo,
    required this.onDetails,
    required this.onStart,
    required this.onChange,
    required this.onRefresh,
  });

  final Json row;
  final String destinationName, destinationLabel;
  final bool stale, demo;
  final VoidCallback onDetails, onChange, onRefresh;
  final ValueChanged<List<Json>> onStart;

  @override
  Widget build(BuildContext context) {
    final legs = (row['legs'] as List? ?? const []).whereType<Json>().toList();
    final rides = [
      for (final (i, leg) in legs.indexed)
        if (_rideLeg(leg)) i,
    ];
    final minutes = row['totalDurationMinutes'];
    if (rides.isEmpty) return directJourney();

    final checks = {
      for (final check
          in (row['legChecks'] as List? ?? const []).whereType<Json>())
        check['legIndex']: check,
    };
    final now = appNow();
    final margins = <int>[];
    final walkTimes = <int>[];
    final statuses = <_RelayStatus>[];
    for (final (i, index) in rides.indexed) {
      final previous = i == 0 ? null : rides[i - 1];
      final walk = _walkBetween(legs, (previous ?? -1) + 1, index);
      final scheduledStart = DateTime.parse(row['departure']);
      final start = previous == null
          ? (now.isAfter(scheduledStart) ? now : scheduledStart)
          : DateTime.parse(legs[previous]['arrive']);
      final buffer = DateTime.parse(
        legs[index]['depart'],
      ).difference(start.add(walk));
      final margin = i == 0 && firstBus != null
          ? firstBus!.margin(now, reserve)
          : buffer.isNegative
          ? -1
          : buffer.inMinutes;
      margins.add(margin);
      walkTimes.add(walk.inMinutes);
      statuses.add(
        checks[index]?['status'] == 'SUSPENDED'
            ? _RelayStatus.missed
            : stale
            ? _RelayStatus.unknown
            : i == 0 && firstBus != null
            ? firstBus!.status(margin, reserve)
            : _relayMargin(margin),
      );
    }
    final blocked = checks.values.any(
      (check) => check['status'] == 'SUSPENDED',
    );
    final status = blocked
        ? _RelayStatus.missed
        : statuses.reduce((a, b) => a.index > b.index ? a : b);
    final needsRefresh = stale || status == _RelayStatus.missed;
    final smallest = margins.reduce((a, b) => a < b ? a : b);
    final title = switch (status) {
      _RelayStatus.ready => '${rides.length} 段都接得上',
      _RelayStatus.tight => '部分班次時間緊迫',
      _RelayStatus.missed => blocked ? '行程包含停駛班次' : '有班次可能接不上',
      _RelayStatus.unknown => '班次狀態待更新',
    };
    final detail = switch (status) {
      _RelayStatus.ready || _RelayStatus.tight =>
        firstBus == null
            ? '依表定時間估算 · 最少緩衝 $smallest 分'
            : '已預留 $reserve 分 · ${smallest < 0 ? "還差 ${-smallest} 分" : "最少緩衝 $smallest 分"}',
      _RelayStatus.missed => '請查看其他路線或重新查詢',
      _RelayStatus.unknown => '資料延遲 · 請下拉更新',
    };

    final uniformTransfers =
        rides.length > 1 && margins.skip(1).every((m) => m == margins[1]);
    final eta = row['catchability']?['etaSeconds'];
    final observed = _time(row['catchability']?['updatedAt']);
    final countdown =
        !stale &&
            firstBus != null &&
            row['catchability']?['status'] == 'CATCHABLE' &&
            eta is int &&
            observed != null &&
            !now.isBefore(observed) &&
            now.difference(observed).inSeconds < 90
        ? (observed.add(Duration(seconds: eta)).difference(now).inSeconds / 60)
              .ceil()
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: onDetails,
          child: _RelayVerdict(
            status: status,
            title: title,
            detail: status == _RelayStatus.ready && uniformTransfers
                ? '每次轉乘都有 ${margins[1]} 分緩衝'
                : detail,
            action: status == _RelayStatus.missed ? '查看改接方案' : null,
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(16, 15, 16, 8),
          child: Column(
            children: [
              for (final (i, index) in rides.indexed) ...[
                if (i > 0)
                  _RelayLink(
                    inside: legs
                        .sublist(rides[i - 1] + 1, index)
                        .any((l) => l['inStation'] == true),
                    walk: walkTimes[i],
                    margin: stale || checks[index]?['status'] == 'SUSPENDED'
                        ? null
                        : margins[i],
                    status: statuses[i],
                  ),
                _RelayStop(
                  number: i + 1,
                  leg: legs[index],
                  walk: i == 0 ? walkTimes[i] : 0,
                  meters: null,
                  minutesAway: i == 0 && countdown != null && countdown >= 0
                      ? countdown
                      : null,
                  trainNo: checks[index]?['trainNo'] as String?,
                  note: switch (checks[index]?['status']) {
                    'SUSPENDED' => '停駛',
                    'UNVERIFIED' => '營運待確認',
                    _ when i == 0 && !stale && margins[i] < 0 => '可能趕不上',
                    _ when i == 0 && countdown != null && countdown >= 0 =>
                      countdown == 0
                          ? '進站中'
                          : countdown <= 3
                          ? '接近中'
                          : '預估進站',
                    _ when !stale && checks[index]?['delayMinutes'] == 0 =>
                      '準點',
                    _ when !stale && legs[index]['headwayMinutes'] != null =>
                      "約 ${legs[index]['headwayMinutes']} 分一班",
                    _ => '表定發車',
                  },
                ),
              ],
              _RelayLink(
                exit: legs[rides.last]['exitLabel'],
                walk: _walkBetween(legs, rides.last + 1, legs.length).inMinutes,
              ),
              _RelayArrival(
                name: destinationName,
                label: destinationLabel,
                time: taipei(row['arrival']),
                minutes: minutes as int?,
              ),
            ],
          ),
        ),
        _RelayActions(
          onPrimary: status == _RelayStatus.missed
              ? onDetails
              : needsRefresh
              ? onRefresh
              : () => onStart(legs),
          icon: needsRefresh ? Icons.refresh : Icons.navigation_outlined,
          label: status == _RelayStatus.missed
              ? '改接方案'
              : needsRefresh
              ? '更新資料'
              : '開始導引',
          onChange: onChange,
        ),
      ],
    );
  }

  Duration _walkBetween(List<Json> legs, int start, int end) {
    var total = Duration.zero;
    for (var i = start; i < end; i++) {
      final leg = legs[i];
      if (leg['mode'] == 'WALK') {
        total += DateTime.parse(
          leg['arrive'],
        ).difference(DateTime.parse(leg['depart']));
      }
    }
    return total;
  }

  Widget directJourney() {
    final info = row['catchability'] as Json? ?? const {};
    final stop = row['boardingStop'] as Json? ?? const {};
    final bus = row['badgeType'] == 'BUS_DIRECT';
    final margin = firstBus?.margin(appNow(), reserve);
    final status = !stale && margin != null
        ? firstBus!.status(margin, reserve)
        : switch (stale ? 'STALE' : info['status']) {
            'CATCHABLE' => _RelayStatus.ready,
            'TIGHT' => _RelayStatus.tight,
            'MISSED' => _RelayStatus.missed,
            _ => _RelayStatus.unknown,
          };
    final etaSeconds =
        firstBus?.depart.difference(appNow()).inSeconds.clamp(0, 86400) ??
        info['etaSeconds'] as int?;
    final eta = etaSeconds != null
        ? (etaSeconds / 60).ceil()
        : info['recommendedEtaMinutes'] as int?;
    final arrival = row['estimatedArrivalTime'] as String?;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _RelayVerdict(
          status: status,
          title: status.label,
          detail: stale
              ? '資料延遲 · 請下拉更新'
              : margin != null
              ? '步行 ${firstBus!.walk} 分 · 預留 $reserve 分 · 緩衝 $margin 分'
              : info['note'] as String? ?? '請以現場資訊為準',
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: Column(
            children: [
              _RelayStop(
                number: 1,
                leg: {
                  'mode': bus ? 'BUS' : 'METRO',
                  'name': row['routeTitle'],
                  'from': stop['name'],
                },
                walk: stop['walkMinutes'] as int? ?? 0,
                meters: stop['walkMeters'] as int?,
                straight: true,
                time: stale || eta == null ? '—' : '$eta 分',
                note: stale
                    ? '資料延遲'
                    : eta == null
                    ? '候車時間未提供'
                    : '預估到站',
              ),
              _RelayLink(
                walk:
                    (row['alightingStop'] as Json?)?['walkMinutes'] as int? ??
                    0,
              ),
              _RelayArrival(
                name: destinationName,
                label: destinationLabel,
                time: arrival,
                minutes: row['totalDurationMinutes'] as int?,
              ),
            ],
          ),
        ),
        _RelayActions(
          onPrimary: stale ? onRefresh : onDetails,
          icon: stale ? Icons.refresh : Icons.route_outlined,
          label: stale ? '更新資料' : '逐站詳情',
          onChange: onChange,
        ),
      ],
    );
  }
}

class _RelayVerdict extends StatelessWidget {
  final String? action;
  const _RelayVerdict({
    this.action,
    required this.status,
    required this.title,
    required this.detail,
  });

  final _RelayStatus status;
  final String title, detail;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final (foreground, background) = status.palette(colors);
    return ColoredBox(
      color: background,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            CircleAvatar(
              radius: 17,
              backgroundColor: foreground,
              foregroundColor: colors.surface,
              child: Icon(status.icon, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: foreground,
                      fontWeight: FontWeight.w900,
                      fontSize: 17,
                    ),
                  ),
                  Text(
                    detail,
                    style: TextStyle(color: colors.onSurface, fontSize: 13),
                  ),
                ],
              ),
            ),
            if (action != null)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Text(
                  action!,
                  style: TextStyle(
                    color: foreground,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _RelayStop extends StatelessWidget {
  const _RelayStop({
    required this.number,
    required this.leg,
    required this.walk,
    required this.note,
    this.meters,
    this.straight = false,
    this.minutesAway,
    this.time,
    this.trainNo,
    this.last = false,
  });

  final bool last;
  final int number, walk;
  final int? meters;
  final int? minutesAway;
  final bool straight;
  final Json leg;
  final String note;
  final String? time, trainNo;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final (tone, icon) = switch (leg['mode']) {
      'BUS' => (
        dark ? const Color(0xff56727a) : const Color(0xff3f565c),
        Icons.directions_bus_filled_outlined,
      ),
      'TRA' => (
        dark ? const Color(0xff44669f) : const Color(0xff1f3b63),
        Icons.train_outlined,
      ),
      _ => (
        dark ? const Color(0xff0070bd) : const Color(0xff0075bd),
        Icons.subway_outlined,
      ),
    };
    final line = leg['name'] as String? ?? '';
    final numberLabel = trainNo ?? leg['serviceNumber'] as String? ?? '';
    final service =
        leg['mode'] == 'TRA' &&
            numberLabel.isNotEmpty &&
            !line.contains(numberLabel)
        ? '$line $numberLabel'.trim()
        : line;
    final headsign = leg['headsign'] as String? ?? '';

    final code = leg['mode'] == 'METRO' ? leg['lineCode'] : null;
    final meta = leg['directionLabel'] ?? leg['platform'];
    final station = leg['from'] as String?;
    return _RelayTimelineRow(
      tone: tone,
      end: last,
      current: number == 1,
      rail: leg['mode'] == 'TRA',
      marker: Text(
        '$number',
        style: TextStyle(
          fontSize: 16,
          color: Colors.white,
          fontWeight: FontWeight.w800,
        ),
      ),
      time: time ?? taipei(leg['depart']),
      minutesAway: minutesAway,
      note: note,
      child: Padding(
        padding: EdgeInsets.only(top: 3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 7,
              runSpacing: 3,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (code != null) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: tone,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      code,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Text(
                    service,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ] else
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: tone,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (leg['mode'] == 'BUS')
                          const CustomPaint(
                            size: Size.square(13),
                            painter: _BoardVehiclePainter(0),
                          )
                        else
                          Icon(icon, size: 13, color: Colors.white),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            service.isEmpty
                                ? '搭乘'
                                : leg['mode'] == 'BUS'
                                ? service.replaceFirst(RegExp(r'^公車 +'), '')
                                : service,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              height: 1.38,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (headsign.isNotEmpty)
                  Text(
                    '往 $headsign',
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 13,
                    ),
                  ),
              ],
            ),
            SizedBox(height: 5),
            Text.rich(
              TextSpan(
                text: station == null || station.isEmpty ? '上車站' : station,
                children: [
                  if (meta != null)
                    TextSpan(
                      text: '  $meta',
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  if (walk > 0)
                    TextSpan(
                      text:
                          '  步行 $walk 分${meters == null ? "" : " · ${straight ? '直線約 ' : ''}$meters m"}',
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                ],
              ),
              style: TextStyle(
                color: colors.onSurface,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RailTrackPainter extends CustomPainter {
  const _RailTrackPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (double y = 0; y < size.height; y += 10) {
      canvas.drawRect(
        Rect.fromLTWH(
          0,
          y,
          size.width,
          (size.height - y).clamp(0.0, 8.0).toDouble(),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_RailTrackPainter old) => color != old.color;
}

class _RelayTimelineRow extends StatelessWidget {
  const _RelayTimelineRow({
    required this.tone,
    required this.marker,
    required this.child,
    this.time,
    this.note,
    this.minutesAway,
    this.end = false,
    this.current = false,
    this.rail = false,
  });

  final Color tone;
  final Widget marker, child;
  final int? minutesAway;
  final String? time, note;
  final bool end, current, rail;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Stack(
      children: [
        if (!end)
          Positioned(
            top: 30,
            bottom: 0,
            left: 12,
            width: 4,
            child: rail
                ? CustomPaint(painter: _RailTrackPainter(tone))
                : DecoratedBox(
                    decoration: BoxDecoration(
                      color: tone,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
          ),
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: (end ? 58 : 64)),
          child: Padding(
            padding: EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: tone,
                    shape: BoxShape.circle,
                    boxShadow: current
                        ? [
                            BoxShadow(
                              color: tone.withAlpha(32),
                              spreadRadius: 4,
                            ),
                          ]
                        : null,
                  ),
                  child: marker,
                ),
                const SizedBox(width: 12),
                Expanded(child: child),
                if (time != null || note != null) ...[
                  const SizedBox(width: 8),
                  Flexible(
                    flex: 0,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 91),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          if (minutesAway == null) const SizedBox(height: 2),
                          if (time != null)
                            Text.rich(
                              TextSpan(
                                text: minutesAway?.toString() ?? time,
                                children: [
                                  if (minutesAway != null)
                                    const TextSpan(
                                      text: ' 分',
                                      style: TextStyle(fontSize: 12),
                                    ),
                                ],
                              ),
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                color: colors.onSurface,
                                fontSize: (minutesAway != null ? 30 : 26),
                                fontWeight: FontWeight.w700,
                                height: (minutesAway != null ? 1.04 : 1.14),
                              ),
                            ),
                          if (note != null)
                            if (note == '接近中')
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.circle,
                                    color: colors.primary,
                                    size: 10,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    note!,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: colors.primary,
                                    ),
                                  ),
                                ],
                              )
                            else
                              Text(
                                note!,
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                  color: colors.onSurfaceVariant,
                                  fontSize: 12.5,
                                ),
                              ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _RelayLink extends StatelessWidget {
  const _RelayLink({
    required this.walk,
    this.margin,
    this.status,
    this.inside = false,
    this.exit,
  });
  final bool inside;
  final String? exit;

  final int walk;
  final int? margin;
  final _RelayStatus? status;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final verdict = status;
    final (foreground, background) =
        verdict?.palette(colors) ?? (colors.onSurfaceVariant, colors.surface);
    return Stack(
      children: [
        Positioned(
          left: 12,
          top: 0,
          bottom: 0,
          width: 3,
          child: CustomPaint(painter: _RelayDots(colors.onSurfaceVariant)),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(40, verdict == null ? 5 : 6, 0, 14),
          child: SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (verdict != null)
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    decoration: BoxDecoration(
                      color: background,
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ...[
                          Icon(verdict.icon, color: foreground, size: 14),
                          const SizedBox(width: 6),
                        ],
                        Flexible(
                          child: Text(
                            '${verdict.label}${margin != null && margin! >= 0 ? ' · 緩衝 $margin 分' : ''}',
                            style: TextStyle(
                              color: foreground,
                              fontSize: 13,
                              height: 1.46,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (walk > 0)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (verdict == null) ...[
                        const SizedBox(width: 3),
                        Icon(
                          Icons.directions_walk,
                          size: 15,
                          color: colors.onSurfaceVariant,
                        ),
                        const SizedBox(width: 12),
                      ],
                      Flexible(
                        child: Text(
                          "${exit == null ? '' : '$exit · '}${inside ? '站內' : '步行'} $walk 分",
                          style: TextStyle(
                            color: colors.onSurfaceVariant,
                            fontSize: 13,
                            height: 1.38,
                            wordSpacing: verdict == null ? 1 : null,
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _RelayDots extends CustomPainter {
  const _RelayDots(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (var y = 3.0; y < size.height; y += 7) {
      canvas.drawCircle(Offset(size.width / 2, y), 1.35, paint);
    }
  }

  @override
  bool shouldRepaint(_RelayDots oldDelegate) => oldDelegate.color != color;
}

class _RelayArrival extends StatelessWidget {
  const _RelayArrival({
    required this.name,
    required this.label,
    required this.time,
    required this.minutes,
  });

  final String name, label;
  final String? time;
  final int? minutes;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return _RelayTimelineRow(
      tone: colors.onSurface,
      marker: Icon(Icons.flag_outlined, size: 15, color: colors.surface),
      time: time,
      note: minutes == null
          ? (time == null ? '抵達時間未提供' : null)
          : '共 $minutes 分',
      end: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 3),
          Text(
            name,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          if (name != label)
            Text(
              label,
              style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
            ),
        ],
      ),
    );
  }
}

class _RelayActions extends StatelessWidget {
  const _RelayActions({
    required this.onPrimary,
    required this.icon,
    required this.label,
    required this.onChange,
  });

  final VoidCallback? onPrimary;
  final IconData icon;
  final String label;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
    child: Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).brightness == Brightness.dark
                  ? const Color(0xff067c84)
                  : null,
              foregroundColor: Theme.of(context).brightness == Brightness.dark
                  ? Colors.white
                  : null,
              minimumSize: const Size(0, 50),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            onPressed: onPrimary,
            icon: Icon(icon, size: 21),
            label: Text(label),
          ),
        ),
        const SizedBox(width: 10),
        FilledButton.tonal(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
            foregroundColor: Theme.of(context).colorScheme.onSecondaryContainer,
            minimumSize: const Size(100, 50),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          onPressed: onChange,
          child: const Text('其他路線'),
        ),
      ],
    ),
  );
}
