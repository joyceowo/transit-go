part of 'main.dart';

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
  const _TransportBadge(this.mode);
  final int mode;
  @override
  Widget build(BuildContext context) => Container(
    width: 36,
    height: 36,
    decoration: BoxDecoration(
      color: const [
        Color(0xff40575b),
        Color(0xff1264d7),
        Color(0xff19345c),
      ][mode],
      borderRadius: BorderRadius.circular(10),
    ),
    child: Icon(
      const [Icons.directions_bus, Icons.subway, Icons.train][mode],
      color: Colors.white,
      size: 20,
    ),
  );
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
        color: Color.alphaBlend(tone.withAlpha(26), c.surface),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, color: tone, size: 21),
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
    this.status,
    this.action,
  });

  final IconData icon;
  final String title, detail;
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
            radius: 32,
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
  const _RideClockCard(this.label, this.minutes, this.detail);
  final String label, detail;
  final int? minutes;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
            Text(
              minutes == null ? '—' : '$minutes 分',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: colors.primary,
                fontWeight: FontWeight.w800,
                fontSize: 40,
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
  const _HourGrid(this.departures, {this.destination = false});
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
  const _PageHero(this.title, this.subtitle, {this.status, this.eyebrow});
  final _TransitStatus? status;
  final String title, subtitle;
  final String? eyebrow;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color:
          status?.background(Theme.of(context).brightness) ??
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
                : 42,
            height: 1.2,
            fontWeight: FontWeight.w800,
          ),
        ),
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

Future<bool> _permissionGuide(
  BuildContext context, {
  required bool location,
}) async {
  return await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (ctx) => Scaffold(
            appBar: AppBar(
              title: Text(location ? '定位授權' : '通知授權'),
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
                padding: const EdgeInsets.all(16),
                children: [
                  if (location)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: CustomPaint(
                          painter: _LocationExample(Theme.of(ctx).colorScheme),
                          child: const SizedBox(
                            height: 156,
                            child: Align(
                              alignment: Alignment.bottomRight,
                              child: Chip(label: Text('定位示意')),
                            ),
                          ),
                        ),
                      ),
                    ),
                  _PageHero(
                    location ? '允許搭搭虎使用你的位置' : '該出門、該下車時提醒你',
                    location
                        ? '開啟即時看板時取得一次位置，將座標傳給交通服務查詢附近班次。看板不在背景追蹤位置。'
                        : '在乘車途中接收到站或轉乘提醒。',
                  ),
                  const SizedBox(height: 12),
                  if (!location)
                    Card(
                      child: ListTile(
                        leading: const _ModeIcon(Icons.notifications_active),
                        title: const Text('下一站下車'),
                        subtitle: const Text('即將抵達下車站，請準備下車。'),
                        trailing: Text(
                          '範例',
                          style: Theme.of(ctx).textTheme.labelMedium,
                        ),
                      ),
                    ),
                  if (!location) const _SectionBand('接力提醒項目'),
                  Card(
                    child: Column(
                      children: [
                        if (!location) ...[
                          const ListTile(
                            leading: _ModeIcon(Icons.alarm),
                            title: Text('出門提醒'),
                            subtitle: Text('在釘選行程設定出門時間與重複日。'),
                          ),
                          const Divider(height: 1),
                        ],
                        ListTile(
                          leading: _ModeIcon(
                            location
                                ? Icons.my_location
                                : Icons.notifications_active_outlined,
                          ),
                          title: Text(location ? '找出目前的上車位置' : '前一站提醒'),
                          subtitle: Text(
                            location
                                ? '定位後可在地圖確認，再設為起點或終點。'
                                : '依本次行程可用的時刻或站序提醒下車。',
                          ),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: _ModeIcon(
                            location ? Icons.search : Icons.directions_transit,
                          ),
                          title: Text(location ? '手動搜尋地點' : '接不上時通知'),
                          subtitle: Text(
                            location
                                ? '也可以輸入地址、選擇車站或在地圖上選點。'
                                : '依轉乘評估與行程設定通知，略過授權仍可查看進度。',
                          ),
                        ),
                      ],
                    ),
                  ),
                  const _PrivacyTile(),
                ],
              ),
            ),
            bottomNavigationBar: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: Text(location ? '允許使用位置' : '開啟通知'),
                      ),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('之後再說'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ) ??
      false;
}
