part of 'main.dart';

const _week = '一二三四五六日';
String _pinSummary(Json pin) =>
    "${pin['name']} · 週${(pin['days'] as List).map((d) => _week[d - 1]).join('、')}${pin['leave'] == true ? ' · ${_clockText(pin['minute'])} 出門' : ''}";

Future<bool> _nativeJourney(String action, [Json? arguments]) async {
  if (!Platform.isAndroid) return false;
  try {
    return await _RideState.channel.invokeMethod<bool>(action, arguments) ??
        false;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}

Future<bool> _journeyNotice(
  String title,
  String body, {
  bool resumeRide = false,
  int? segment,
  int? segments,
  List<Json>? rides,
  List<String>? labels,
}) => _nativeJourney('journeyNotice', {
  'title': title,
  'body': body,
  if (resumeRide) 'resumeRide': true,
  if (segment != null && segments != null) ...{
    'segment': segment,
    'segments': segments,
    if (labels != null)
      'segmentLabels': labels
    else if (rides != null)
      'segmentLabels': [
        for (final r in rides)
          [_service(r), if (_time(r['depart']) case final t?) _hm(t)].join(' '),
      ],
  },
});

extension on _GreenWayState {
  Json? todayPin(String key) {
    final pin = pins[key];
    if (pin == null) return null;
    final day = appNow().toUtc().add(const Duration(hours: 8)).weekday;
    return (pin['days'] as List).contains(day)
        ? pin
        : {'missed': false, 'stop': false};
  }

  void removePin(String key) {
    if (pins.remove(key) != null) unawaited(syncPins());
  }

  Future<bool> syncPins() async {
    final ok = await widget.prefs?.setStringList(
      'journeyPins',
      pins.values.map(jsonEncode).toList(),
    );
    if (ok == false) return false;
    return _nativeJourney('commutes', {
      'pins': [
        for (final p in pins.values)
          if (p['leave'] == true)
            {
              'id': p['id'],
              'name': p['name'],
              'days': p['days'],
              'minute': p['minute'],
            },
      ],
    });
  }
}

const _reminderKeys = {
  'leave': 'defaultLeaveReminder',
  'stop': 'defaultStopReminder',
  'missed': 'defaultMissedReminder',
};

Set<int> _defaultDays(SharedPreferences? prefs) {
  final days = prefs
      ?.getStringList('pinDays')
      ?.map(int.tryParse)
      .whereType<int>()
      .where((d) => d >= 1 && d <= 7)
      .toSet();
  return days == null || days.isEmpty ? {1, 2, 3, 4, 5} : days;
}

Widget _weekPicker(ColorScheme colors, Set<int> days, StateSetter update) =>
    Row(
      children: [
        for (int i = 1; i <= 7; i++)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: Semantics(
                selected: days.contains(i),
                label: '星期${_week[i - 1]}',
                child: Center(
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: Material(
                      shape: CircleBorder(
                        side: BorderSide(
                          width: 1.4,
                          color: days.contains(i)
                              ? colors.primary
                              : colors.outline,
                        ),
                      ),
                      color: days.contains(i) ? colors.primary : colors.surface,
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => update(() {
                          if (!days.add(i)) days.remove(i);
                        }),
                        child: Center(
                          child: Text(
                            _week[i - 1],
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: days.contains(i)
                                  ? colors.onPrimary
                                  : colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );

Future<bool> _pinSheet(
  BuildContext context,
  _GreenWayState owner,
  String key,
  _Plan plan,
  bool demo,
) async {
  final old = owner.pins[key];
  final label = old?['name'] ?? '常用行程';
  final pair = readPair(key);
  int? goal = owner.goalMinute(pair.first, pair.last);

  final days = <int>{
    ...(old?['days'] as List?)?.cast<int>() ?? _defaultDays(owner.widget.prefs),
  };
  final time = plan.start.add(const Duration(hours: 8));
  int minute = old?['minute'] ?? time.hour * 60 + time.minute;
  final flags = <String, bool>{
    for (final k in ['leave', 'missed', 'stop'])
      k:
          old?[k] ??
          owner.widget.prefs?.getBool(_reminderKeys[k]!) ??
          (k != 'missed'),
  };
  String name = label;
  final pin = await showModalBottomSheet<Json>(
    context: context,
    backgroundColor: Theme.of(context).colorScheme.surface,
    barrierColor: const Color(0x800d2a2f),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, update) {
        final colors = Theme.of(ctx).colorScheme;
        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              16,
              0,
              16,
              16 + MediaQuery.viewInsetsOf(ctx).bottom,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _SheetGrip(),
                const Text(
                  '釘選到首頁',
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 12),
                const Text('名稱', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                TextFormField(
                  initialValue: label,
                  maxLength: 30,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    counterText: '',
                    fillColor: Theme.of(ctx).scaffoldBackgroundColor,
                    enabledBorder: OutlineInputBorder(
                      borderSide: BorderSide.none,
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onChanged: (v) => update(() => name = v.trim()),
                ),
                const SizedBox(height: 4),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('目標抵達時間'),
                  subtitle: Text(
                    goal == null ? '不設定' : _clockText(goal!),
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                      color: colors.primary,
                    ),
                  ),
                  onTap: () async {
                    final value = await _chooseTime(ctx, goal ?? 540);
                    if (ctx.mounted && value != null) {
                      update(() => goal = value);
                    }
                  },
                  trailing: goal == null
                      ? const Icon(Icons.schedule)
                      : IconButton(
                          tooltip: '清除目標',
                          onPressed: () => update(() => goal = null),
                          icon: const Icon(Icons.close),
                        ),
                ),
                const Text(
                  '重複日期',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                _weekPicker(colors, days, update),
                const SizedBox(height: 10),
                for (final (id, title, note) in [
                  ('leave', '出門提醒', '每個選定日出門前 5 分鐘通知'),
                  ('missed', '接不上時立即通知', '詳情或導引中偵測到轉乘失敗時'),
                  ('stop', '前一站提醒', '每一段下車前震動'),
                ]) ...[
                  SwitchListTile(
                    dense: true,
                    visualDensity: VisualDensity.compact,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      title,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: id == 'leave' && flags[id]!
                        ? InkWell(
                            onTap: () async {
                              final v = await _chooseTime(ctx, minute);
                              if (v != null && ctx.mounted) {
                                update(() => minute = v);
                              }
                            },
                            child: Text(
                              '${_clockText(minute)} 出門前 5 分鐘通知 ✎',
                              style: TextStyle(
                                color: colors.primary,
                                fontSize: 13,
                              ),
                            ),
                          )
                        : Text(note, style: const TextStyle(fontSize: 13)),
                    value: flags[id]!,
                    onChanged: (v) => update(() => flags[id] = v),
                  ),
                  const Divider(height: 1),
                ],
                if (demo)
                  const Text('示範行程，請確認出門時間。', style: TextStyle(fontSize: 12)),
                if (days.isEmpty)
                  Text('請選擇至少一天', style: TextStyle(color: colors.error)),
                const SizedBox(height: 10),
                FilledButton.icon(
                  style: _journeyButton(ctx),
                  onPressed: days.isEmpty || name.isEmpty
                      ? null
                      : () => Navigator.pop(ctx, <String, dynamic>{
                          'name': name,
                          'goal': goal,
                          'key': key,
                          'id':
                              old?['id'] ??
                              appNow().microsecondsSinceEpoch.toString(),
                          'minute': minute,
                          'days': days.toList()..sort(),
                          ...flags,
                        }),
                  icon: const Icon(Icons.push_pin_outlined),
                  label: const Text('釘選'),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
  if (pin == null || !context.mounted || !owner.mounted) return false;
  if (!owner.saved.contains(key)) owner.togglePair(key);
  owner.pins[key] = pin;
  owner.refreshCommute();
  final enabled = flags.containsValue(true)
      ? await _nativeJourney('enable')
      : true;
  final synced = await owner.syncPins();
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          !enabled || !synced ? '已釘選到接力首頁 · 系統通知未啟用或排程失敗' : '已釘選到接力首頁',
        ),
      ),
    );
  }
  return true;
}
