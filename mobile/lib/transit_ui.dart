part of 'main.dart';

// V11 includes the status area in its 94 dp header. Keep space for a
// two-line title even on devices with a taller cutout or larger type.
double _v11ToolbarHeight(BuildContext context) {
  final top = MediaQuery.paddingOf(context).top;
  if (MediaQuery.textScalerOf(context).scale(16) > 19) return 72;
  return (94.0 - top).clamp(64.0, 72.0);
}

class _SectionBand extends StatelessWidget {
  const _SectionBand(this.title, {this.action});
  final String title;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 8, 2, 6),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        ?action,
      ],
    ),
  );
}

enum _TransitStatus {
  ready(
    Color(0xff177a42),
    Color(0xffdff2e5),
    Color(0xff66d08e),
    Color(0xff11341f),
  ),
  tight(
    Color(0xff935000),
    Color(0xffffefd3),
    Color(0xfff4b95e),
    Color(0xff39290b),
  ),
  missed(
    Color(0xffbe302a),
    Color(0xfffce7e5),
    Color(0xffff948b),
    Color(0xff401e1b),
  ),
  unknown(
    Color(0xff3f565c),
    Color(0xffe3ebec),
    Color(0xffb5c8cb),
    Color(0xff1a3136),
  );

  const _TransitStatus(this.ink, this.fill, this.darkInk, this.darkFill);
  final Color ink, fill, darkInk, darkFill;
  Color foreground(Brightness brightness) =>
      brightness == Brightness.dark ? darkInk : ink;
  Color background(Brightness brightness) =>
      brightness == Brightness.dark ? darkFill : fill;
}

class _InfoStrip extends StatelessWidget {
  const _InfoStrip(
    this.text, {
    this.icon = Icons.info_outline,
    this.status,
    this.highlight = false,
  });
  final bool highlight;
  final _TransitStatus? status;
  final String text;
  final IconData icon;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 5),
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color:
            status?.background(c.brightness) ??
            Color.alphaBlend(
              c.primary.withAlpha(highlight ? 38 : 22),
              c.surface,
            ),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(
            icon,
            size: 18,
            color: status?.foreground(c.brightness) ?? c.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                color: highlight ? c.primary : c.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TransportBadge extends StatelessWidget {
  const _TransportBadge(this.mode, {this.outlined = false});
  final bool outlined;
  final int mode;
  @override
  Widget build(BuildContext context) => Container(
    width: 36,
    height: 36,
    decoration: BoxDecoration(
      color: outlined
          ? const [
              Color(0xff3f565c),
              Color(0xff1763cf),
              Color(0xff1f3b63),
            ][mode]
          : const [
              Color(0xff40575b),
              Color(0xff1264d7),
              Color(0xff19345c),
            ][mode],
      borderRadius: BorderRadius.circular(10),
    ),
    child: outlined
        ? CustomPaint(painter: _BoardVehiclePainter(mode))
        : Icon(
            const [Icons.directions_bus, Icons.subway, Icons.train][mode],
            color: Colors.white,
            size: 20,
          ),
  );
}

class _BoardVehiclePainter extends CustomPainter {
  const _BoardVehiclePainter(this.mode);
  final int mode;
  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    final fill = Paint()..color = Colors.white;
    void line(double x, double y, double u, double v) =>
        canvas.drawLine(Offset(x, y), Offset(u, v), pen);
    if (mode == 0) {
      canvas.save();
      final scale = (size.width / 18).clamp(0.0, 1.0);
      canvas.translate(size.width / 2, size.height / 2);
      canvas.scale(scale);
      canvas.translate(-18, -18);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTRB(10, 12.5, 26, 22),
          const Radius.circular(2),
        ),
        pen,
      );
      line(10, 17.5, 26, 17.5);
      for (final x in [15.5, 20.5]) {
        line(x, 12.5, x, 17.5);
      }
      for (final x in [14.0, 22.0]) {
        canvas.drawCircle(Offset(x, 23), 1.5, fill);
      }
      canvas.restore();
      return;
    }
    final metro = mode == 1;
    final x = metro ? 12.5 : 13.0;
    final top = metro ? 10.5 : 14.0;
    final radius = Radius.circular(metro ? 4.5 : 1.5);
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTRB(x, top, 36 - x, 22),
        topLeft: radius,
        topRight: radius,
        bottomLeft: const Radius.circular(2),
        bottomRight: const Radius.circular(2),
      ),
      pen,
    );
    line(x, metro ? 17.5 : 18.5, 36 - x, metro ? 17.5 : 18.5);
    if (!metro) {
      canvas.drawPath(
        Path()
          ..moveTo(15, 14)
          ..lineTo(18, 10)
          ..lineTo(21, 14)
          ..close(),
        fill,
      );
    }
    for (final sign in [-1.0, 1.0]) {
      canvas.drawCircle(Offset(18 + sign * 2.5, metro ? 20 : 20.25), 1.1, fill);
      line(18 + sign * 2.5, 22, 18 + sign * 4.25, 25.5);
    }
    line(14.5, 24, 21.5, 24);
  }

  @override
  bool shouldRepaint(_BoardVehiclePainter oldDelegate) =>
      oldDelegate.mode != mode;
}

class _ModeIcon extends StatelessWidget {
  const _ModeIcon(this.icon, {this.rail = false});
  final IconData icon;
  final bool rail;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final tone = rail ? c.secondary : c.primary;
    return Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: rail
            ? Color.alphaBlend(tone.withAlpha(26), c.surface)
            : c.secondaryContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, color: rail ? tone : c.onSecondaryContainer, size: 20),
    );
  }
}

class _Metrics extends StatelessWidget {
  const _Metrics(this.items);
  final List<(String, String)> items;
  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 8),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final item in items)
            Expanded(
              child: Column(
                children: [
                  Text(item.$1, style: Theme.of(context).textTheme.labelMedium),
                  Text(
                    item.$2,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}

class _StatePanel extends StatelessWidget {
  const _StatePanel({
    required this.icon,
    required this.title,
    required this.detail,
    this.largeIcon = false,
    this.status,
    this.action,
  });

  final IconData icon;
  final String title, detail;
  final bool largeIcon;
  final _TransitStatus? status;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final ink = status?.foreground(colors.brightness) ?? colors.primary;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          CircleAvatar(
            radius: largeIcon ? 46 : 32,
            backgroundColor:
                status?.background(colors.brightness) ??
                Color.alphaBlend(colors.primary.withAlpha(24), colors.surface),
            child: Icon(icon, size: 30, color: ink),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            detail,
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.onSurfaceVariant),
          ),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    );
  }
}

class _RideClockCard extends StatelessWidget {
  const _RideClockCard(
    this.label,
    this.minutes,
    this.detail, {
    this.urgent = false,
    this.boarding = false,
  });
  final bool urgent, boarding;
  final String label, detail;
  final int? minutes;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      color: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(),
      elevation: 0,
      margin: boarding
          ? EdgeInsets.zero
          : const EdgeInsets.symmetric(vertical: 8),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: 16,
          vertical: boarding ? 9 : 14,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
            Text.rich(
              TextSpan(
                text: minutes == null
                    ? '—'
                    : boarding
                    ? '$minutes'
                    : '$minutes 分',
                children: [
                  if (boarding && minutes != null)
                    const TextSpan(text: ' 分', style: TextStyle(fontSize: 24)),
                ],
              ),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: urgent
                    ? _TransitStatus.tight.foreground(colors.brightness)
                    : colors.primary,
                fontWeight: FontWeight.w900,
                fontSize: 76,
                height: 1.18,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            Text(detail, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

class _HourGrid extends StatelessWidget {
  const _HourGrid(
    this.departures, {
    this.destination = false,
    this.offline = false,
    this.nextTime,
  });
  final bool offline;
  final String? nextTime;
  final List<(String, String)> departures;
  final bool destination;

  @override
  Widget build(BuildContext context) {
    final hours = <String, List<(String, String)>>{};
    for (final (time, label) in departures) {
      if (!RegExp(r'^\d\d:\d\d').hasMatch(time)) continue;
      hours.putIfAbsent(time.substring(0, 2), () => []).add((time, label));
    }
    final colors = Theme.of(context).colorScheme;
    if (offline) {
      return ColoredBox(
        color: colors.surface,
        child: Column(
          children: [
            for (final entry in hours.entries)
              DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: colors.outlineVariant),
                  ),
                ),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        width: 44,
                        alignment: Alignment.center,
                        color: entry.value.any((e) => e.$1 == nextTime)
                            ? teal
                            : colors.secondaryContainer,
                        child: Text(
                          int.parse(entry.key).toString(),
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: entry.value.any((e) => e.$1 == nextTime)
                                ? Colors.white
                                : colors.onSecondaryContainer,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(7, 6, 6, 6),
                          child: Wrap(
                            runSpacing: 4,
                            children: [
                              for (final (time, label) in entry.value)
                                Tooltip(
                                  message: '$time $label',
                                  child: Container(
                                    alignment: Alignment.center,
                                    width: MediaQuery.textScalerOf(
                                      context,
                                    ).scale(31),
                                    decoration: time == nextTime
                                        ? BoxDecoration(
                                            color: teal,
                                            borderRadius: BorderRadius.circular(
                                              7,
                                            ),
                                          )
                                        : null,
                                    child: Text(
                                      time.substring(3, 5),
                                      semanticsLabel: time,
                                      style: TextStyle(
                                        fontSize: 15,
                                        height: 22 / 15,
                                        color: time == nextTime
                                            ? Colors.white
                                            : colors.onSurface,
                                        fontWeight: time == nextTime
                                            ? FontWeight.bold
                                            : FontWeight.normal,
                                      ),
                                    ),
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
          ],
        ),
      );
    }
    return Card(
      child: Column(
        children: [
          for (final entry in hours.entries) ...[
            if (entry.key != hours.keys.first) const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 42,
                    child: Text(
                      entry.key,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: colors.primary,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 7,
                      children: [
                        for (final (time, label) in entry.value)
                          Tooltip(
                            message: '$time $label',
                            child: Text(
                              destination
                                  ? '$time $label'
                                  : time.substring(3, 5),
                              style: const TextStyle(
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PageHero extends StatelessWidget {
  const _PageHero(
    this.title,
    this.subtitle, {
    this.status,
    this.eyebrow,
    this.emphasize = false,
    this.progress,
    this.padding = const EdgeInsets.all(18),
  });
  final EdgeInsetsGeometry padding;
  final double? progress;
  final bool emphasize;
  final _TransitStatus? status;
  final String title, subtitle;
  final String? eyebrow;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: padding,
    decoration: BoxDecoration(
      color:
          status?.background(Theme.of(context).brightness) ??
          (emphasize
              ? Theme.of(context).brightness == Brightness.dark
                    ? const Color(0xff067c84)
                    : teal
              : null) ??
          Theme.of(context).appBarTheme.backgroundColor ??
          teal,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (eyebrow != null)
          Text(
            eyebrow!,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
        if (progress != null) const SizedBox(height: 19),
        Text(
          title,
          style: TextStyle(
            color:
                status?.foreground(Theme.of(context).brightness) ??
                Colors.white,
            fontSize: eyebrow == null
                ? 24
                : title.length > 9
                ? 30
                : emphasize
                ? 48
                : 42,
            height: 1.2,
            fontWeight: FontWeight.w800,
          ),
        ),
        if (progress != null) ...[
          const SizedBox(height: 19),
          LinearProgressIndicator(
            value: progress,
            minHeight: 6,
            borderRadius: BorderRadius.circular(4),
            color: const Color(0xff93e2bf),
            backgroundColor: Colors.white24,
          ),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 5),
        Text(
          subtitle,
          style: TextStyle(
            color:
                status?.foreground(Theme.of(context).brightness) ??
                const Color(0xffddf3f3),
          ),
        ),
      ],
    ),
  );
}

Future<int?> _chooseOption(
  BuildContext context,
  String title,
  List<String> options,
  int selected,
) => showModalBottomSheet<int>(
  context: context,
  useSafeArea: true,
  showDragHandle: true,
  builder: (ctx) => ListView(
    shrinkWrap: true,
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
        child: Text(title, style: Theme.of(ctx).textTheme.titleLarge),
      ),
      for (final (index, option) in options.indexed)
        ListTile(
          title: Text(option),
          trailing: Icon(
            index == selected
                ? Icons.radio_button_checked
                : Icons.radio_button_off,
          ),
          onTap: () => Navigator.pop(ctx, index),
        ),
      const SizedBox(height: 12),
    ],
  ),
);

class _ReminderDefaults extends StatelessWidget {
  const _ReminderDefaults(this.prefs);
  final SharedPreferences prefs;
  @override
  Widget build(BuildContext context) => StatefulBuilder(
    builder: (ctx, update) => Card(
      child: Column(
        children: [
          for (final (id, title, icon, description) in [
            ('leave', '出門提醒', Icons.alarm, '新釘選行程出門前 5 分鐘'),
            ('stop', '前一站提醒', Icons.notifications_none, '每一段下車前提醒'),
            ('missed', '接不上時立即通知', Icons.alt_route, '偵測到轉乘失敗時'),
          ]) ...[
            if (id != 'leave') const Divider(height: 1, indent: 60),
            SwitchListTile.adaptive(
              dense: true,
              secondary: _ModeIcon(icon),
              title: Text(title),
              subtitle: Text(description),
              value: prefs.getBool(_reminderKeys[id]!) ?? (id != 'missed'),
              onChanged: (v) {
                prefs.setBool(_reminderKeys[id]!, v);
                update(() {});
              },
            ),
          ],
          const Divider(height: 1),
          const ListTile(
            dense: true,
            leading: _ModeIcon(Icons.nights_stay_outlined),
            title: Text('末班車提醒'),
            subtitle: Text('依離線時刻表另行設定'),
          ),
        ],
      ),
    ),
  );
}

Future<bool> _permissionGuide(
  BuildContext context, {
  required bool location,
}) async {
  final prefs = context.findAncestorStateOfType<_GreenWayState>()?.widget.prefs;
  return await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (ctx) => Scaffold(
            appBar: AppBar(
              toolbarHeight: _v11ToolbarHeight(ctx),
              leading: Padding(
                padding: const EdgeInsets.only(top: 22),
                child: BackButton(onPressed: () => Navigator.pop(ctx, false)),
              ),
              actionsPadding: const EdgeInsets.only(top: 22, right: 6),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text(
                    '略過',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ],
            ),
            body: SafeArea(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  if (location) ...[
                    CustomPaint(
                      painter: _LocationExample(Theme.of(ctx).colorScheme),
                      child: SizedBox(
                        height: MediaQuery.sizeOf(ctx).height * .397,
                        width: double.infinity,
                        child: const Align(
                          alignment: Alignment.bottomRight,
                          child: Chip(label: Text('定位示意')),
                        ),
                      ),
                    ),
                    const _SheetGrip(),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Text(
                        '允許搭搭虎使用你的位置',
                        style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ] else
                    Container(
                      padding: const EdgeInsets.fromLTRB(20, 10, 18, 14),
                      color: Theme.of(ctx).appBarTheme.backgroundColor,
                      child: const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '該出門、該下車時\n提醒你',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              height: 1.32,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            '只在接力時提醒你，之後可在偏好設定調整。',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              height: 1.6,
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (!location)
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Theme.of(ctx).appBarTheme.backgroundColor ?? teal,
                            Colors.transparent,
                          ],
                          stops: const [.48, .48],
                        ),
                      ),
                      child: Card(
                        margin: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                        child: const ListTile(
                          leading: _ModeIcon(Icons.notifications_none),
                          title: Text(
                            '現在下車：汐止火車站',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                          subtitle: Text(
                            '走天橋進站，區間車 08:31 開，緩衝 3 分。',
                            style: TextStyle(fontSize: 12),
                          ),
                          trailing: Text(
                            '範例',
                            style: TextStyle(
                              color: teal,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (!location) ...[
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16),
                      child: _SectionBand('要收到哪些提醒'),
                    ),
                    if (prefs != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: _ReminderDefaults(prefs),
                      )
                    else
                      const _InfoStrip('釘選行程時可設定出門、下車與轉乘提醒。'),
                  ] else
                    const Padding(
                      padding: EdgeInsets.fromLTRB(10, 8, 10, 0),
                      child: Card(
                        child: Column(
                          children: [
                            ListTile(
                              dense: true,
                              leading: _ModeIcon(Icons.my_location),
                              title: Text('找出最近的站牌與車站'),
                              subtitle: Text('可用目前位置查詢附近班次'),
                            ),
                            Divider(height: 1, indent: 60),
                            ListTile(
                              dense: true,
                              leading: _ModeIcon(Icons.search),
                              title: Text('手動搜尋地點'),
                              subtitle: Text('也可輸入地址、選擇車站或地圖選點'),
                            ),
                            Divider(height: 1, indent: 60),
                            ListTile(
                              dense: true,
                              leading: _ModeIcon(Icons.location_on_outlined),
                              title: Text('只在查詢時取得位置'),
                              subtitle: Text('座標會傳給交通服務，看板不在背景追蹤位置。'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const _PrivacyTile(),
                ],
              ),
            ),
            bottomNavigationBar: Material(
              color: Theme.of(ctx).colorScheme.surface,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 50),
                          ),
                          icon: Icon(
                            location
                                ? Icons.my_location
                                : Icons.notifications_none,
                          ),
                          onPressed: () => Navigator.pop(ctx, true),
                          label: Text(location ? '允許使用位置' : '開啟通知'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      FilledButton.tonal(
                        style: FilledButton.styleFrom(
                          minimumSize: Size(location ? 84 : 100, 50),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                        onPressed: () => Navigator.pop(ctx, false),
                        child: Text(location ? '先不要' : '之後再說'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ) ??
      false;
}
