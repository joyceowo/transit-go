part of 'main.dart';

DateTime? _time(dynamic value) =>
    value is String ? DateTime.tryParse(value)?.toUtc() : null;
String _hm(DateTime? value) =>
    value == null ? '—' : taipei(value.toIso8601String());
String _service(Json leg) => [
  leg['name'],
  if (leg['trainNo'] != null &&
      leg['serviceNumber'] == null &&
      !leg['name'].toString().contains(leg['trainNo'].toString()))
    leg['trainNo'],
  if (leg['serviceNumber'] != null &&
      !leg['name'].toString().contains(leg['serviceNumber']))
    leg['serviceNumber'],
].join(' ');
String _relative(DateTime? arrival, DateTime? target) {
  if (arrival == null || target == null) return '';
  final delta = (arrival.difference(target).inSeconds / 60).ceil();
  return delta == 0 ? '準時' : '${delta < 0 ? "早" : "晚"} ${delta.abs()} 分';
}

int transferWalkSeconds(Json leg) {
  final start = _time(leg['depart']), end = _time(leg['arrive']);
  final original = start != null && end != null
      ? end.difference(start).inSeconds
      : (leg['minutes'] as int? ?? 0) * 60;
  final routed = (leg['footPath']?['minutes'] as int? ?? 0) * 60;
  // Do not remove scheduled indoor transfer time for a shorter street route.
  return routed > original ? routed : original;
}

class _Plan {
  _Plan(this.row);
  final Json row;
  late final legs = (row['legs'] as List).cast<Json>();
  late final rides = legs.where(_rideLeg).toList();
  DateTime? get end => _time(row['arrival']);
  DateTime get start => _time(row['departure'])!;
  String get arrival => _hm(end);
  bool blocked(int i) =>
      rides[i]['suspended'] == true ||
      (row['legChecks'] as List? ?? []).any(
        (c) =>
            c['legIndex'] == legs.indexOf(rides[i]) &&
            c['status'] == 'SUSPENDED',
      );
  List<Json> before(int i) => legs.sublist(
    i == 0 ? 0 : legs.indexOf(rides[i - 1]) + 1,
    legs.indexOf(rides[i]),
  );
  int walkSeconds(int i) => before(i)
      .where((l) => l['mode'] == 'WALK')
      .fold(0, (s, l) => s + transferWalkSeconds(l));
  int? margin(int i) {
    final at = i == 0 ? start : _time(rides[i - 1]['arrive']);
    if (at == null) return null;
    final now = appNow().toUtc();
    final ready = i == 0 && rides.first['asOfNow'] == true || at.isBefore(now)
        ? now
        : at;
    final departure = _time(rides[i]['depart']);
    if (departure == null) return null;
    return ((departure.difference(ready).inSeconds - walkSeconds(i)) / 60)
        .floor();
  }

  bool missedAt(int i) =>
      blocked(i) ||
      rides[i]['missed'] == true ||
      (margin(i) ?? 1) < (i == 0 ? 0 : 1) ||
      (i == 0 && row['catchability']?['status'] == 'MISSED');
  int get issue => rides.asMap().keys.firstWhere(missedAt, orElse: () => -1);
  String buffer(int i) {
    if (rides[i]['serviceEnded'] == true) return '末班車已過';
    if (blocked(i)) return '停駛';
    final m = margin(i);
    if (m == null) return '時刻待確認';
    if (m >= 0 && missedAt(i)) return '接不上 · 上車緩衝不足';
    if (m < 0) return '接不上 · 差 ${-m} 分';
    return '${_relayMargin(m).label} · 緩衝 $m 分';
  }

  bool sameDeparture(_Plan other, int i) {
    final old = rides[i];
    return other.rides.any(
      (r) =>
          r['from'] == old['from'] &&
          r['mode'] == old['mode'] &&
          _service(r) == _service(old) &&
          _time(r['depart']) == _time(old['scheduledDepart'] ?? old['depart']),
    );
  }

  bool matches(_Plan other, int i) {
    if (other.rides.length <= i) return false;
    for (var j = 0; j <= i; j++) {
      final a = rides[j], b = other.rides[j];
      if (a['mode'] != b['mode'] ||
          a['from'] != b['from'] ||
          a['to'] != b['to']) {
        return false;
      }
      if (j < i &&
          (_service(a) != _service(b) ||
              _time(a['depart']) != _time(b['depart']) ||
              _time(a['arrive']) != _time(b['arrive']))) {
        return false;
      }
    }
    return true;
  }

  // Keep the already chosen services and use the API's complete onward itinerary.
  _Plan join(int i, _Plan tail) {
    if (i == 0) return tail;
    final prefix = legs.take(legs.indexOf(rides[i - 1]) + 1).toList();
    final combined = [...prefix, ...tail.legs];
    return _Plan({
      ...tail.row,
      'changeIndex': i,
      'catchability': null,
      'liveBoard': false,
      'departure': row['departure'],
      'price': null,
      'walkMeters': null,
      'routeTitle': combined.where(_rideLeg).map(_service).join(' → '),
      'totalDurationMinutes': tail.end?.difference(start).inMinutes,
      'legChecks': [
        for (final c in row['legChecks'] ?? [])
          if (c['legIndex'] < prefix.length) c,
        for (final c in tail.row['legChecks'] ?? [])
          {...c, 'legIndex': c['legIndex'] + prefix.length},
      ],
      'legs': combined,
    });
  }
}

_Plan _normalizePlan(
  Json row,
  Json origin,
  Json destination,
  int speed,
  DateTime received,
) {
  if (row['legs'] is List) return _Plan(row);
  final a = row['boardingStop'], b = row['alightingStop'];
  final points = _points(row);
  final info = row['catchability'];
  final eta =
      info['etaSeconds'] ??
      (info['recommendedEtaMinutes'] == null
          ? null
          : info['recommendedEtaMinutes'] * 60);
  final departure = eta == null
      ? null
      : (_time(info['calculatedAt']) ?? _time(info['updatedAt']) ?? received)
            .add(Duration(seconds: eta));
  final duration = row['totalDurationMinutes'] as int?;
  final arrival = duration == null
      ? null
      : received.add(Duration(minutes: duration));
  int minutes(Json p) =>
      p['walkMinutes'] ?? (p['walkMeters'] / [60, 75, 90][speed]).ceil();
  Json walk(Json from, Json to, Json stop, DateTime? start) => {
    'mode': 'WALK',
    'straight': true,
    'meters': stop['walkMeters'],
    'minutes': minutes(stop),
    'from': from['name'],
    'to': to['name'],
    'waypoints': [from, to],
    'depart': start?.toIso8601String(),
    'arrive': start?.add(Duration(minutes: minutes(stop))).toIso8601String(),
  };
  final off = arrival?.subtract(Duration(minutes: minutes(b)));
  return _Plan({
    ...row,
    'departure': received.toIso8601String(),
    'arrival': arrival?.toIso8601String(),
    'price': row['fare']?['amount'],
    'legs': [
      walk(
        {...origin, 'name': origin['label']},
        points.firstOrNull ?? a,
        a,
        received,
      ),
      {
        'name': row['routeTitle'],
        if (row['busRoute'] != null) ...{
          'busRoute': row['busRoute'],
          'pattern': row['pattern'],
          'direction': row['direction'],
        },
        'mode': row['badgeType'] == 'BUS_DIRECT' ? 'BUS' : 'METRO',
        'from': a['name'],
        'to': b['name'],
        'waypoints': points.isEmpty ? [a, b] : points,
        'stops': row['stopCount'],
        'depart': departure?.toIso8601String(),
        'arrive': off?.toIso8601String(),
      },
      walk(
        points.lastOrNull ?? b,
        {...destination, 'name': destination['label']},
        b,
        off,
      ),
    ],
  });
}

extension on _BoardState {
  void showJourney(Json row) {
    final owner = widget.owner;
    final demo = data?['source'] == 'Demo' || row['demo'] == true;
    final request = journeyRequest();
    final stamp = _time(data?['generatedAt']) ?? receivedAt.toUtc();
    final plan = _normalizePlan(row, origin, destination, owner.speed, stamp);
    final pool = [
      for (final r in (data?['candidates'] as List? ?? []).whereType<Json>())
        if (r != row && (r['legs'] != null || r['boardingStop'] != null))
          _normalizePlan(r, origin, destination, owner.speed, stamp),
    ];
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _JourneyDetail(
          owner: owner,
          query: widget.query,
          origin: origin,
          destination: destination,
          request: request,
          initial: plan,
          pool: pool,
          demo: demo,
          received: stamp,
        ),
      ),
    );
  }
}

class _ChoiceList extends StatefulWidget {
  const _ChoiceList({
    required this.plan,
    required this.index,
    required this.options,
    required this.deadline,
    this.recovery = false,
    this.unavailable = false,
    this.error,
  });
  final _Plan plan;
  final int index;
  final List<_Plan> options;
  final DateTime? deadline;
  final bool recovery, unavailable;
  final String? error;
  @override
  State<_ChoiceList> createState() => _ChoiceListState();
}

class _ChoiceListState extends State<_ChoiceList> {
  late _Plan? selected = !widget.recovery && widget.plan.issue < 0
      ? widget.plan
      : widget.options.where((p) => p.issue < 0).firstOrNull;
  Json changed(_Plan p) => p.rides[p.row['changeIndex'] ?? 0];
  @override
  Widget build(BuildContext context) {
    final i = widget.index;
    final old = widget.plan.rides[i];
    final colors = Theme.of(context).colorScheme;
    final next = widget.options
        .where(
          (p) =>
              p.issue < 0 &&
              (i == 0 || p.row['changeIndex'] == i) &&
              changed(p)['mode'] == old['mode'] &&
              changed(p)['from'] == old['from'] &&
              changed(p)['to'] == old['to'] &&
              (_time(
                    changed(p)['depart'],
                  )?.isAfter(_time(old['depart']) ?? appNow()) ??
                  false),
        )
        .firstOrNull;
    void apply(_Plan? p) {
      if (p == null) return;
      if (p.issue >= 0) {
        setState(() => selected = null);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('此班次已趕不上，請重新選擇。')));
        return;
      }
      Navigator.pop(context, p);
    }

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!widget.recovery) const _SheetGrip(),
          if (!widget.recovery)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(
                '第 ${i + 1} 段　換一班  ${old['from']} → ${old['to']}',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          Flexible(
            fit: widget.recovery ? FlexFit.tight : FlexFit.loose,
            child: ListView(
              shrinkWrap: !widget.recovery,
              children: [
                if (widget.recovery) ...[
                  _RelayVerdict(
                    status: _RelayStatus.missed,
                    title: widget.unavailable ? '查無原班次' : '第 ${i + 1} 段接不上',
                    detail: widget.unavailable
                        ? '請重新選擇行程。'
                        : [
                            if (i > 0 &&
                                (widget.plan.rides[i - 1]['delayMinutes'] ??
                                        0) >
                                    0)
                              '${_service(widget.plan.rides[i - 1])} 誤點 ${widget.plan.rides[i - 1]['delayMinutes']} 分',
                            '${_service(old)} · ${widget.plan.buffer(i)}',
                          ].join('，'),
                  ),
                  _MissedConnection(plan: widget.plan, index: i),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: _SectionBand(
                      widget.deadline == null
                          ? '可改搭的行程'
                          : '你設定 ${_hm(widget.deadline)} 前抵達，可以這樣改',
                    ),
                  ),
                ],
                for (final p in widget.options)
                  Builder(
                    builder: (context) {
                      final int n = widget.recovery
                          ? p.row['changeIndex'] ?? 0
                          : i;
                      final ride = p.rides[n],
                          after = p.rides.elementAtOrNull(n + 1);
                      final enabled = p.issue < 0;
                      final chosen = selected == p;
                      final delta = _relative(p.end, widget.deadline);
                      return Material(
                        color: chosen
                            ? colors.primary.withValues(alpha: .07)
                            : colors.surface,
                        child: ListTile(
                          shape: Border(
                            bottom: BorderSide(color: colors.outlineVariant),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                          ),
                          horizontalTitleGap: 10,
                          enabled: enabled,
                          onTap: enabled
                              ? () => setState(() => selected = p)
                              : null,
                          leading: Icon(
                            chosen
                                ? Icons.radio_button_checked
                                : Icons.radio_button_off,
                            color: chosen ? colors.primary : colors.outline,
                          ),
                          title: Text(
                            widget.recovery
                                ? '${n > 0 ? '等下一班' : '改搭'} ${_service(ride)}${p.rides.length == 1 ? ' 直達' : ''}'
                                : '${_hm(_time(ride['depart']))} ${_service(ride)}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            [
                              if (widget.recovery) ...[
                                if (n > 0) '保留前 $n 段',
                                '${_hm(_time(ride['depart']))} ${ride['from']} 上車',
                                if (journeyWalk(p.row) != null)
                                  '步行 ${journeyWalk(p.row)} m',
                              ] else if (!enabled && n > 0 && !p.blocked(n))
                                '前段 ${_hm(_time(p.rides[n - 1]['arrive']))} 才到站'
                              else ...[
                                p
                                    .buffer(enabled ? n : p.issue)
                                    .replaceFirst('接得上 · ', ''),
                                if (after != null)
                                  '接 ${_hm(_time(after['depart']))} ${_service(after)}',
                              ],
                            ].join(' · '),
                            style: TextStyle(
                              fontSize: 13,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          trailing: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              if (enabled)
                                Text(
                                  p.arrival,
                                  style: TextStyle(
                                    fontSize: widget.recovery ? 21 : 16,
                                    fontWeight: FontWeight.w900,
                                    color: chosen && !widget.recovery
                                        ? green
                                        : colors.onSurface,
                                  ),
                                ),
                              if (!enabled || delta.isNotEmpty)
                                _TimeLabel(
                                  text: enabled ? delta : '趕不上',
                                  danger: !enabled || delta.startsWith('晚'),
                                  chip: widget.recovery || !enabled,
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                if (widget.recovery && selected?.end != null)
                  TextButton.icon(
                    onPressed: () => _shareArrival(
                      context,
                      selected!.end!,
                      widget.deadline,
                      demo: widget.plan.row['demo'] == true,
                    ),
                    icon: const Icon(Icons.ios_share),
                    label: Text('分享抵達時間 · ${selected!.arrival}'),
                  ),
                if (widget.recovery && widget.plan.row['demo'] == true)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      '示範資料 · 票價、站點與時間僅供介面預覽',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                if (widget.error != null) _InfoStrip(widget.error!),
                if (widget.error == null &&
                    widget.options.length <= (widget.recovery ? 0 : 1))
                  const _InfoStrip('目前沒有其他可用班次，請稍後更新。'),
                if (!widget.recovery)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      '右側為目的地抵達時間${widget.deadline == null ? "" : "，與設定的 ${_hm(widget.deadline)} 相比"}。',
                    ),
                  ),
              ],
            ),
          ),
          Container(
            color: colors.surface,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton(
                    style: _journeyButton(context),
                    onPressed: selected == null ? null : () => apply(selected),
                    child: Text(
                      widget.recovery && selected != null
                          ? '改搭 ${_service(changed(selected!))}'
                          : widget.recovery
                          ? '暫無可改搭班次'
                          : '套用這一班',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton.tonal(
                  style: _journeyButton(context, secondary: true),
                  onPressed: () =>
                      applyOrCancel(widget.recovery ? next : null, apply),
                  child: Text(
                    widget.recovery && next != null
                        ? '等 ${_hm(_time(changed(next)['depart']))}'
                        : '取消',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void applyOrCancel(_Plan? next, void Function(_Plan?) apply) {
    if (next == null) {
      Navigator.pop(context);
    } else {
      apply(next);
    }
  }
}

class _TimeLabel extends StatelessWidget {
  const _TimeLabel({
    required this.text,
    required this.danger,
    this.chip = true,
    this.showIcon = false,
    this.tight = false,
  });
  final String text;
  final bool danger, chip, tight, showIcon;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final (fg, bg) =
        (danger
                ? _RelayStatus.missed
                : tight
                ? _RelayStatus.tight
                : _RelayStatus.ready)
            .palette(c);
    return Container(
      padding: chip
          ? const EdgeInsets.symmetric(horizontal: 8, vertical: 3)
          : null,
      decoration: chip
          ? BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12))
          : null,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showIcon) ...[
            Icon(
              danger
                  ? Icons.close
                  : tight
                  ? Icons.bolt
                  : Icons.check,
              size: 13,
              color: fg,
            ),
            const SizedBox(width: 3),
          ],
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                color: chip ? fg : c.onSurfaceVariant,
                fontSize: 12,
                fontWeight: chip ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MissedConnection extends StatelessWidget {
  const _MissedConnection({required this.plan, required this.index});
  final _Plan plan;
  final int index;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;

    final delay = index == 0 ? null : plan.rides[index - 1]['delayMinutes'];
    Widget row(int j) {
      final r = plan.rides[j], current = j == index;
      final tone = r['mode'] == 'BUS'
          ? const Color(0xff3f565c)
          : const Color(0xff1f3b63);
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 14,
            backgroundColor: tone,
            foregroundColor: Colors.white,
            child: Text(
              '${j + 1}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _JourneyService(ride: r, color: tone),
                const SizedBox(height: 5),
                Text(
                  r['from'],
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                _hm(_time(r[current ? 'depart' : 'arrive'])),
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: !current && delay != null ? c.error : c.onSurface,
                ),
              ),
              Text(
                current
                    ? '原訂這一班'
                    : delay != null
                    ? '● 誤點 +$delay'
                    : '到站',
                style: TextStyle(
                  fontSize: 12,
                  color: !current && delay != null
                      ? c.error
                      : c.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      );
    }

    return Card(
      margin: const EdgeInsets.all(13),
      elevation: 2,
      color: c.surface,
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          children: [
            if (index > 0) row(index - 1),
            Row(
              children: [
                SizedBox(
                  width: 28,
                  height: 55,
                  child: Center(
                    child: CustomPaint(
                      size: const Size(4, 50),
                      painter: _RelayDots(c.onSurfaceVariant),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _TimeLabel(
                        text: '×  ${plan.buffer(index)}',
                        danger: true,
                      ),
                      Text(
                        '步行 ${(plan.walkSeconds(index) / 60).ceil()} 分',
                        style: const TextStyle(fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            row(index),
          ],
        ),
      ),
    );
  }
}
