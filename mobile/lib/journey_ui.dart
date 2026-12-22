part of 'main.dart';

class _JourneyPanel extends StatelessWidget {
  const _JourneyPanel(this.children, {this.onTap});
  final List<Widget> children;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
    ),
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

class _StationMaster extends StatelessWidget {
  const _StationMaster({required this.width});

  final double width;

  // The chin ends at y=1010 in the 1478 × 1064 asset.
  double get overlap => width * 54 / 1478;

  @override
  Widget build(BuildContext context) => Transform.translate(
    offset: Offset(0, overlap),
    child: Image.asset(
      'assets/mascot/station_master.png',
      cacheWidth: (width * MediaQuery.devicePixelRatioOf(context)).ceil().clamp(
        1,
        1478,
      ),
      width: width,
      height: width * 1064 / 1478,
      excludeFromSemantics: true,
    ),
  );
}

class _CaptainPanel extends StatelessWidget {
  const _CaptainPanel(this.title, this.detail, this.actions);
  final String title, detail;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) => _JourneyPanel([
    Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Stack(
        alignment: Alignment.bottomCenter,
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Divider(
              height: 1,
              thickness: 1,
              color: Theme.of(context).colorScheme.outline,
            ),
          ),
          const _StationMaster(width: 133),
        ],
      ),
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

bool _expiredBoard(Json? info) {
  final updated = _time(info?['updatedAt']);
  return info?['status'] == 'STALE' ||
      (updated != null && appNow().difference(updated).inSeconds >= 90);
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

    final c = theme.colorScheme;
    final name = route.first.replaceFirst(RegExp(r'^公車 +'), '');
    final label = switch (status) {
      _TransitStatus.ready => '可趕上',
      _TransitStatus.tight => '時間緊迫',
      _TransitStatus.missed => '恐趕不上',
      _TransitStatus.unknown => note,
    };
    final chip = _JourneyTag(
      label,
      status: status,
      icon: status == _TransitStatus.ready ? Icons.check : Icons.schedule,
    );
    final detail = note.replaceFirst(RegExp(r' · (可趕上|時間緊迫)$'), '');
    final eta = info['etaSeconds'] as int?;
    final updated =
        _time(info['calculatedAt']) ??
        _time(info['updatedAt']) ??
        _time(row['departure']);
    final arrival = expired || eta == null || updated == null
        ? null
        : updated.add(Duration(seconds: eta));
    final small = theme.textTheme.bodySmall!.copyWith(
      color: c.onSurfaceVariant,
      fontSize: 13,
    );
    return _JourneyPanel([
      Row(
        children: [
          Icon(Icons.directions_bus_outlined, color: c.primary, size: 20),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              name,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
          ),
          if (summary)
            Flexible(
              child: Align(alignment: Alignment.centerRight, child: chip),
            )
          else if (onDetails != null)
            const Icon(Icons.chevron_right, size: 20),
        ],
      ),
      if (route.length > 1) Text(route.skip(1).join(' · '), style: small),
      if (summary) ...[
        const Divider(height: 18),
        IntrinsicHeight(
          child: Row(
            children: [
              for (final (i, (key, value, unit)) in [
                ('預估進站', arrival == null ? '—' : _hm(arrival), ''),
                ('步行約', distance?.toString() ?? '—', 'm'),
                ('搭乘', row['stopCount']?.toString() ?? '—', '站'),
              ].indexed) ...[
                if (i > 0) const VerticalDivider(width: 24),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(key, style: small),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text.rich(
                          TextSpan(
                            text: value,
                            children: [
                              if (unit.isNotEmpty)
                                TextSpan(
                                  text: ' $unit',
                                  style: const TextStyle(fontSize: 15),
                                ),
                            ],
                          ),
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ] else ...[
        const SizedBox(height: 3),
        IntrinsicHeight(
          child: Row(
            children: [
              SizedBox(
                width: 12,
                child: Column(
                  children: [
                    const SizedBox(height: 5),
                    Icon(Icons.circle_outlined, size: 12, color: c.primary),
                    Expanded(
                      child: CustomPaint(
                        size: const Size(2, double.infinity),
                        painter: _DottedRoute(c.primary),
                      ),
                    ),
                    Icon(Icons.circle, size: 12, color: c.primary),
                    const SizedBox(height: 5),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(start['name'], style: const TextStyle(fontSize: 15)),
                    const SizedBox(height: 6),
                    Text(end['name'], style: const TextStyle(fontSize: 15)),
                  ],
                ),
              ),
            ],
          ),
        ),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          runSpacing: 4,
          children: [
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 5,
              children: [
                const Icon(Icons.directions_walk, size: 18),
                Text(
                  distance == null ? '步行距離未知' : '$distance m',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 22,
                    color: c.primary,
                  ),
                ),
                if (start['walkMeters'] != null && end['walkMeters'] != null)
                  Text(
                    "約 ${start['walkMeters']} + ${end['walkMeters']} m",
                    style: small,
                  ),
              ],
            ),
            if (row['stopCount'] != null)
              _JourneyTag("直達 · ${row['stopCount']} 站"),
          ],
        ),
        const Divider(height: 11),
        Wrap(
          spacing: 6,
          runSpacing: 5,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            chip,
            if (status != _TransitStatus.unknown && detail != label)
              Text(
                detail,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              )
            else if (onDetails != null)
              Text(
                '查看沿途站點 ›',
                style: TextStyle(color: c.primary, fontWeight: FontWeight.bold),
              ),
          ],
        ),
      ],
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
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                ),
              ),
              const CloseButton(),
            ],
          ),
          const Divider(),
          const Text(
            '搭乘運具',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          _SelectionBar(
            _journeyModes,
            mode,
            (i) => setState(() => mode = i),
            inset: true,
          ),
          const SizedBox(height: 6),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              '優先使用電梯／手扶梯',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
            subtitle: const Text('優先推薦北捷電梯或雙向手扶梯出口。'),
            value: lifts,
            onChanged: (v) => setState(() => lifts = v),
          ),
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text('設備運轉狀態依現場為準。', style: TextStyle(fontSize: 13)),
          ),
          const Divider(),
          const _SectionBand('最少步行怎麼算？'),
          const Text('依全程步行總距離排序，含轉乘。即時直達公車採兩端直線估算。'),
          const SizedBox(height: 12),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
            onPressed: () => Navigator.pop(context, (mode, lifts)),
            child: const Text('套用偏好'),
          ),
        ],
      ),
    ),
  );
}

class _SelectionBar extends StatelessWidget {
  const _SelectionBar(
    this.labels,
    this.index,
    this.select, {
    this.inset = false,
  });
  final bool inset;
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
      child: Padding(
        padding: EdgeInsets.all(inset ? 3 : 0),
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
                          minimumSize: inset ? const Size(0, 36) : null,
                          tapTargetSize: inset
                              ? MaterialTapTargetSize.shrinkWrap
                              : null,
                          padding: EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: inset ? 6 : 10,
                          ),
                          foregroundColor: i == index
                              ? Colors.white
                              : c.onSurfaceVariant,
                          backgroundColor: i == index
                              ? (c.brightness == Brightness.dark
                                    ? const Color(0xff067c84)
                                    : c.primary)
                              : null,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(inset ? 9 : 12),
                          ),
                        ),
                        onPressed: () => select(i),
                        child: Text(
                          label,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontWeight: i == index
                                ? FontWeight.bold
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DottedRoute extends CustomPainter {
  const _DottedRoute(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()..color = color;
    for (double y = 2; y < size.height; y += 4) {
      canvas.drawCircle(Offset(size.width / 2, y), .85, pen);
    }
  }

  @override
  bool shouldRepaint(_DottedRoute oldDelegate) => oldDelegate.color != color;
}

class _JourneyTag extends StatelessWidget {
  const _JourneyTag(this.text, {this.status, this.icon});
  final String text;
  final _TransitStatus? status;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final neutral = status == null || status == _TransitStatus.unknown;
    final ink = neutral ? c.onSurfaceVariant : status!.foreground(c.brightness);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: neutral
            ? c.surfaceContainerLow
            : status!.background(c.brightness),
        borderRadius: BorderRadius.circular(18),
        border: neutral ? Border.all(color: c.outlineVariant) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Icon(icon, size: 14, color: ink),
            ),
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                color: ink,
                fontSize: 12.5,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StationStep extends StatelessWidget {
  const _StationStep(
    this.name, {
    this.description,
    this.first = false,
    this.last = false,
    this.past = false,
    this.active = false,
    this.icon,
    this.trailing,
    this.onTap,
  });
  final String name;
  final String? description;
  final bool first, last, past, active;
  final IconData? icon;
  final Widget? trailing;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final walk = icon == Icons.directions_walk;
    Widget line(bool show, bool filled) => Expanded(
      child: Container(
        width: 1.6,
        color: !show
            ? null
            : filled
            ? c.primary
            : c.outlineVariant,
      ),
    );
    return InkWell(
      onTap: onTap,
      child: IntrinsicHeight(
        child: Row(
          children: [
            SizedBox(
              width: 26,
              child: Column(
                children: [
                  line(!first, past || active),
                  Container(
                    width: 21,
                    height: 21,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: active
                          ? [
                              BoxShadow(
                                color: c.primary.withAlpha(36),
                                spreadRadius: 4,
                              ),
                            ]
                          : null,
                      border: icon == null && !past
                          ? Border.all(color: c.outlineVariant, width: 1.5)
                          : null,
                      color: past || active
                          ? c.primary
                          : walk
                          ? c.primary.withAlpha(36)
                          : icon == null
                          ? c.surface
                          : c.onSurface,
                    ),
                    child: past || icon != null
                        ? Icon(
                            past ? Icons.check : icon,
                            color: walk
                                ? c.primary
                                : past || active
                                ? c.onPrimary
                                : c.surface,
                            size: 14,
                          )
                        : null,
                  ),
                  line(!last, past),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      name,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: active ? 17 : 15,
                        color: active
                            ? c.primary
                            : past
                            ? c.onSurfaceVariant
                            : c.onSurface,
                      ),
                    ),
                    if (description != null)
                      Text(
                        description!,
                        style: TextStyle(
                          fontSize: 13,
                          color: c.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}
