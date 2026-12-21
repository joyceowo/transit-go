part of 'main.dart';

String arrivalMessage(DateTime at, DateTime? goal, {bool done = false}) {
  final day = at.toUtc().add(const Duration(hours: 8));
  final today = appNow().toUtc().add(const Duration(hours: 8));
  final date =
      day.year == today.year && day.month == today.month && day.day == today.day
      ? ''
      : '${day.month}/${day.day} ';
  final diff = _relative(at, goal);
  return "${done ? '' : '預計 '}$date${_hm(at)} 抵達${diff.isEmpty ? '' : ' · $diff'}";
}

Future<void> _shareArrival(
  BuildContext context,
  DateTime at,
  DateTime? goal, {
  bool done = false,
  bool demo = false,
}) async {
  final text = (demo ? '示範資料 · ' : '') + arrivalMessage(at, goal, done: done);
  final confirm = await showModalBottomSheet<bool>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('分享抵達時間', style: Theme.of(ctx).textTheme.titleLarge),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: SelectableText(text),
            ),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('取消'),
                  ),
                ),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('分享'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  if (confirm != true) return;
  if (await _nativeJourney('share', {'text': text})) return;
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('已複製抵達時間')));
  }
}

// Times are stored as local minutes, scoped to the selected direction.
extension _TripGoal on _GreenWayState {
  int? goalMinute(Json a, Json b) {
    final pin = pins[pairKey(a, b)];
    if (pin != null && pin.containsKey('goal')) return pin['goal'] as int?;
    final first = shortcuts['住家'], last = shortcuts['公司'];
    if (first == null ||
        last == null ||
        !samePoint(first, a) ||
        !samePoint(last, b)) {
      return null;
    }
    return widget.prefs?.getInt('workTime');
  }

  DateTime? goalFor(Json a, Json b, DateTime departure) {
    final minutes = goalMinute(a, b);
    if (minutes == null) return null;
    final day = departure.toUtc().add(const Duration(hours: 8));
    final target = DateTime.utc(
      day.year,
      day.month,
      day.day,
      0,
      minutes,
    ).subtract(const Duration(hours: 8));
    return target.isBefore(departure.subtract(const Duration(hours: 12)))
        ? target.add(const Duration(days: 1))
        : target;
  }
}

extension _CompareTrips on _JourneyDetailState {
  Future<void> compareTrips() async {
    if (busy || plan.rides.isEmpty) return;
    final opened = appNow();
    final options = <String, _Plan>{};
    String signature(_Plan p) => jsonEncode([
      for (final l in p.rides) [_service(l), l['from'], l['to'], l['depart']],
    ]);
    void add(Iterable<_Plan> list) {
      for (final p in list) {
        if (p.rides.isEmpty ||
            p.end == null ||
            p.issue >= 0 ||
            signature(p) == signature(plan)) {
          continue;
        }
        if (!widget.demo &&
            (_time(p.rides.first['depart'])?.isBefore(appNow()) ?? true)) {
          continue;
        }
        options[signature(p)] = p;
      }
    }

    if (!stale) add(pool);
    if (!widget.demo || options.isEmpty) {
      setBusy(true);
      try {
        add(await fetch(time: plan.start));
      } catch (_) {
        if (mounted) message('更新失敗，僅列出仍有效的方案');
      } finally {
        if (mounted) setBusy(false);
      }
    }
    if (!mounted) return;
    final ordered = options.values.toList()
      ..sort((a, b) => a.end!.compareTo(b.end!));
    final chosen = await Navigator.push<_Plan>(
      context,
      MaterialPageRoute(
        builder: (ctx) => Scaffold(
          appBar: AppBar(
            toolbarHeight: 84,
            titleSpacing: 0,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('其他路線'),
                Text(
                  title,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: FilledButton.tonal(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('返回'),
              ),
            ),
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                if (ordered.isEmpty) const _InfoStrip('目前沒有其他可用路線，請調整出發時間或運具。'),
                for (final p in ordered)
                  Card(
                    margin: const EdgeInsets.fromLTRB(2, 4, 2, 10),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${p.arrival} 抵達',
                                  style: TextStyle(
                                    fontSize: 24,
                                    height: 1.2,
                                    fontWeight: FontWeight.w900,
                                    color: Theme.of(ctx).colorScheme.primary,
                                  ),
                                ),
                              ),
                              if (deadline != null)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Theme.of(
                                      ctx,
                                    ).colorScheme.secondaryContainer,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    _relative(p.end, deadline),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              TextButton(
                                onPressed: () => _shareArrival(
                                  ctx,
                                  p.end!,
                                  deadline,
                                  demo: widget.demo,
                                ),
                                child: const Tooltip(
                                  message: '分享抵達時間',
                                  child: Icon(Icons.ios_share, size: 19),
                                ),
                              ),
                            ],
                          ),
                          Text(
                            p.rides.map(_service).join(' → '),
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          Text(
                            '${_hm(_time(p.rides.first["depart"]))} · ${p.rides.first["from"]} 上車',
                          ),
                          Text(
                            [
                              '${p.rides.length - 1} 次轉乘',
                              if (journeyWalk(p.row) != null)
                                '步行 ${journeyWalk(p.row)} m',
                              if (p.row['fare']?['amount'] != null)
                                '\$${p.row['fare']['amount']}',
                            ].join(' · '),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed: () => Navigator.pop(ctx, p),
                              child: const Text('選擇路線'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!mounted || chosen == null) return;
    if (!widget.demo &&
        (appNow().difference(opened).inSeconds >= 90 ||
            _expiredBoard(chosen.row['catchability']))) {
      message('資料已過期，請重新比較');
      return;
    }
    if (!widget.demo &&
        (_time(chosen.rides.first['depart'])?.isBefore(appNow()) ?? true)) {
      message('班次已過，請重新查詢');
      return;
    }
    adopt(chosen);
  }
}
