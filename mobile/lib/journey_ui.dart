part of 'main.dart';

class _JourneyPanel extends StatelessWidget {
  const _JourneyPanel(this.children, {this.onTap});
  final List<Widget> children;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: children,
        ),
      ),
    ),
  );
}

class _CaptainPanel extends StatelessWidget {
  const _CaptainPanel(this.title, this.detail, this.actions);
  final String title, detail;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) => _JourneyPanel([
    Image.asset(
      'assets/mascot/station_master.png',
      height: 96,
      excludeFromSemantics: true,
    ),
    Text(
      title,
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.titleLarge,
    ),
    Text(detail, textAlign: TextAlign.center),
    const SizedBox(height: 6),
    ...actions,
  ]);
}

class _PathNode extends StatelessWidget {
  const _PathNode(
    this.name, {
    this.first = false,
    this.last = false,
    this.past = false,
    this.current = false,
    this.currentIcon = Icons.radio_button_checked,
    this.label,
  });
  final String name;
  final bool first, last, past, current;
  final IconData currentIcon;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final active = past || current;
    Widget line(bool visible, bool filled) => Expanded(
      child: Container(
        width: 2,
        color: !visible
            ? null
            : filled
            ? c.primary
            : c.outlineVariant,
      ),
    );
    return IntrinsicHeight(
      child: Row(
        children: [
          SizedBox(
            width: 24,
            child: Column(
              children: [
                line(!first, active),
                Icon(
                  past
                      ? Icons.check_circle
                      : current
                      ? currentIcon
                      : last
                      ? Icons.flag
                      : Icons.circle_outlined,
                  size: active ? 20 : 16,
                  color: active || last ? c.primary : c.outline,
                ),
                line(!last, past),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: label == null ? 5 : 11),
              child: Text(
                name,
                style: TextStyle(
                  fontSize: current ? 17 : 15,
                  color: current
                      ? c.primary
                      : past
                      ? c.onSurfaceVariant
                      : c.onSurface,
                  fontWeight: current || last
                      ? FontWeight.bold
                      : FontWeight.w500,
                ),
              ),
            ),
          ),
          if (label != null)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Text(
                label!,
                style: TextStyle(
                  color: c.primary,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

bool _expiredBoard(Json? info) {
  final updated = _time(info?['updatedAt']);
  return info?['status'] == 'STALE' ||
      (updated != null && DateTime.now().difference(updated).inSeconds >= 90);
}

class _LiveBusCard extends StatelessWidget {
  const _LiveBusCard(
    this.row,
    this.stale,
    this.onDetails, {
    this.summary = false,
  });
  final Json row;
  final bool stale, summary;
  final VoidCallback? onDetails;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final info = row['catchability'] as Json;
    final start = row['boardingStop'], end = row['alightingStop'];
    final distance = journeyWalk(row);
    final route = (row['routeTitle'] as String).split(' · ');
    final expired = stale || _expiredBoard(info);
    final status = expired
        ? _TransitStatus.unknown
        : switch (info['status']) {
            'MISSED' => _TransitStatus.missed,
            'TIGHT' => _TransitStatus.tight,
            'CATCHABLE' when info['etaSeconds'] != null => _TransitStatus.ready,
            _ => _TransitStatus.unknown,
          };
    final note = expired
        ? '資料延遲，請更新'
        : info['status'] == 'UNAVAILABLE' ||
              (info['status'] == 'CATCHABLE' && info['etaSeconds'] == null)
        ? '到站時間未知'
        : info['note'] as String? ?? '到站時間未知';
    return _JourneyPanel([
      Row(
        children: [
          Icon(Icons.directions_bus_rounded, color: theme.colorScheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(route.first, style: theme.textTheme.titleMedium),
          ),
          if (onDetails != null) const Icon(Icons.chevron_right),
        ],
      ),
      if (route.length > 1)
        Text(route.skip(1).join(' · '), style: theme.textTheme.bodySmall),
      if (!summary)
        Column(
          children: [
            _PathNode(start['name'], first: true),
            _PathNode(end['name'], last: true),
          ],
        ),
      Wrap(
        spacing: 12,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            distance == null ? '步行距離未知' : '步行合計約 $distance m',
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 19,
              color: theme.colorScheme.primary,
            ),
          ),
          Text("直達 · ${row['stopCount']} 站"),
        ],
      ),
      if (start['walkMeters'] != null && end['walkMeters'] != null)
        Text(
          "兩端直線估算 · 上車前 ${start['walkMeters']} m ＋ 下車後 ${end['walkMeters']} m",
          style: theme.textTheme.bodySmall,
        ),
      const Divider(height: 10),
      Wrap(
        spacing: 8,
        runSpacing: 5,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Text(
            note,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: status.foreground(theme.brightness),
            ),
          ),
          if (onDetails != null)
            Text(
              '逐站詳情與步行導引',
              style: TextStyle(color: theme.colorScheme.primary, fontSize: 13),
            ),
        ],
      ),
    ], onTap: onDetails);
  }
}

class _JourneyPreferencesSheet extends StatefulWidget {
  const _JourneyPreferencesSheet(this.mode, this.lifts);
  final int mode;
  final bool lifts;
  @override
  State<_JourneyPreferencesSheet> createState() =>
      _JourneyPreferencesSheetState();
}

const _journeyModes = ['全部運具', '僅公車', '僅軌道'];

class _JourneyPreferencesSheetState extends State<_JourneyPreferencesSheet> {
  late int mode = widget.mode;
  late bool lifts = widget.lifts;
  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '運具與偏好',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              const CloseButton(),
            ],
          ),
          const Divider(),
          _SelectionBar(_journeyModes, mode, (i) => setState(() => mode = i)),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('優先使用電梯／手扶梯'),
            subtitle: const Text('優先推薦北捷電梯或雙向手扶梯出口，設備運轉狀態依現場為準。'),
            value: lifts,
            onChanged: (v) => setState(() => lifts = v),
          ),
          const Divider(),
          const _SectionBand('最少步行怎麼算？'),
          const Text('依全程步行總距離排序，含轉乘。即時直達公車採兩端直線估算。'),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: () => Navigator.pop(context, (mode, lifts)),
            child: const Text('套用偏好'),
          ),
        ],
      ),
    ),
  );
}

class _SelectionBar extends StatelessWidget {
  const _SelectionBar(this.labels, this.index, this.select);
  final List<String> labels;
  final int index;
  final ValueChanged<int> select;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(13),
      ),
      child: LayoutBuilder(
        builder: (context, size) {
          final cols =
              size.maxWidth / labels.length <
                  MediaQuery.textScalerOf(context).scale(14) * 4 + 12
              ? 2
              : labels.length;
          return Wrap(
            children: [
              for (final (i, label) in labels.indexed)
                SizedBox(
                  width: size.maxWidth / cols,
                  child: Semantics(
                    selected: i == index,
                    child: TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 10,
                        ),
                        foregroundColor: i == index
                            ? c.onPrimary
                            : c.onSurfaceVariant,
                        backgroundColor: i == index ? c.primary : null,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () => select(i),
                      child: Text(label, textAlign: TextAlign.center),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
