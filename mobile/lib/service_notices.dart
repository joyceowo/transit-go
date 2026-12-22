part of 'main.dart';

class _NoticesTabs extends StatelessWidget {
  const _NoticesTabs(this.owner, {required this.favorites});
  final _GreenWayState owner;
  final bool favorites;
  @override
  Widget build(BuildContext context) =>
      _SelectionBar(const ['營運快訊', '我的收藏'], favorites ? 1 : 0, (i) {
        if ((i == 1) == favorites) return;
        final nav = Navigator.of(context);
        nav.pop();
        if (i == 1) {
          _CommutePage(
            owner: owner,
          )._openPersonal(nav.overlay!.context, '我的收藏', favorites: true);
        } else {
          nav.push(
            MaterialPageRoute(builder: (_) => _ServiceNotices(owner: owner)),
          );
        }
      }, inset: true);
}

class _ServiceNotices extends StatefulWidget {
  const _ServiceNotices({required this.owner});
  final _GreenWayState owner;
  @override
  State<_ServiceNotices> createState() => _ServiceNoticesState();
}

class _ServiceNoticesState extends State<_ServiceNotices> {
  _GreenWayState get owner => widget.owner;
  _Disruption? filter;
  @override
  Widget build(BuildContext context) => !owner.preview
      ? _OfficialNotices(query: owner.widget.query, owner: owner)
      : Scaffold(
          appBar: AppBar(
            toolbarHeight: _v11ToolbarHeight(context),
            titleSpacing: 0,
            title: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('營運快訊'),
                Text('示範情境 · 非實際營運公告', style: TextStyle(fontSize: 12)),
              ],
            ),
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
              children: [
                ...[
                  _NoticesTabs(owner, favorites: false),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final (key, name) in <(_Disruption?, String)>[
                        (null, '所有快訊'),
                        (_Disruption.missed, '轉乘'),
                        (_Disruption.offline, '資料'),
                        (_Disruption.storm, '停駛'),
                      ])
                        ChoiceChip(
                          shape: const StadiumBorder(),
                          selectedColor: Theme.of(context).colorScheme.primary,
                          labelStyle: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: filter == key
                                ? Theme.of(context).colorScheme.onPrimary
                                : null,
                          ),
                          backgroundColor: Theme.of(
                            context,
                          ).colorScheme.surface,
                          showCheckmark: false,
                          label: Text(name),
                          selected: filter == key,
                          onSelected: (_) => setState(() => filter = key),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  for (final issue in _Disruption.values.where(
                    (i) => filter == null || filter == i,
                  ))
                    Card(
                      clipBehavior: Clip.antiAlias,
                      margin: const EdgeInsets.only(bottom: 14),
                      child: Column(
                        children: [
                          ListTile(
                            dense: true,
                            minTileHeight: 68,
                            minLeadingWidth: 20,
                            horizontalTitleGap: 10,
                            tileColor:
                                (issue == _Disruption.offline
                                        ? _TransitStatus.tight
                                        : _TransitStatus.missed)
                                    .background(Theme.of(context).brightness),
                            shape: const RoundedRectangleBorder(),
                            leading: Icon(
                              issue.icon,
                              color:
                                  (issue == _Disruption.offline
                                          ? _TransitStatus.tight
                                          : _TransitStatus.missed)
                                      .foreground(Theme.of(context).brightness),
                            ),
                            title: Text(
                              issue.title,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color:
                                    (issue == _Disruption.offline
                                            ? _TransitStatus.tight
                                            : _TransitStatus.missed)
                                        .foreground(
                                          Theme.of(context).brightness,
                                        ),
                              ),
                            ),
                            subtitle: Text(
                              issue.note,
                              style: const TextStyle(
                                fontSize: 12,
                                height: 1.35,
                              ),
                            ),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => _DisruptionPage(issue: issue),
                              ),
                            ),
                          ),
                          ListTile(
                            dense: true,
                            minTileHeight: issue == _Disruption.missed
                                ? 86
                                : 72,
                            title: Text(switch (issue) {
                              _Disruption.missed => '可改搭接續班次',
                              _Disruption.offline => '依表定時刻確認轉乘',
                              _Disruption.storm => '確認受影響的路段',
                            }),
                            subtitle: issue == _Disruption.missed
                                ? const Text('查看替代車次與轉乘時間')
                                : null,
                            trailing: FilledButton.tonal(
                              style: issue == _Disruption.missed
                                  ? FilledButton.styleFrom(
                                      backgroundColor: Theme.of(
                                        context,
                                      ).colorScheme.primary,
                                      foregroundColor: Theme.of(
                                        context,
                                      ).colorScheme.onPrimary,
                                    )
                                  : null,
                              child: Text(
                                issue == _Disruption.offline ? '查看班次' : '查看方案',
                              ),
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => _DisruptionPage(issue: issue),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
                OutlinedButton.icon(
                  icon: const Icon(Icons.radar),
                  label: const Text('查看即時看板'),
                  onPressed: () {
                    Navigator.popUntil(context, (r) => r.isFirst);
                    owner.selectTab(1);
                  },
                ),
              ],
            ),
          ),
        );
}

class _OfficialNotices extends StatefulWidget {
  const _OfficialNotices({required this.query, this.owner});
  final _GreenWayState? owner;
  final Query query;

  @override
  State<_OfficialNotices> createState() => _OfficialNoticesState();
}

class _OfficialNoticesState extends State<_OfficialNotices> {
  static const sources = {
    'TRTC': '北捷',
    'TRA': '臺鐵',
    'Taipei': '臺北公車',
    'NewTaipei': '新北公車',
  };
  final cache = <String, Future<Json>>{};
  String system = 'TRTC';
  Future<Json> get current => cache.putIfAbsent(
    system,
    () => widget.query('official/alerts/$system', null),
  );

  String timestamp(Object? value) {
    final time = DateTime.tryParse(value?.toString() ?? '');
    if (time == null) return '';
    final local = time.toUtc().add(const Duration(hours: 8));
    return '${local.month}/${local.day} ${taipei(time.toIso8601String())}';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('營運快訊'),
      actions: [
        IconButton(
          tooltip: '更新公告',
          icon: const Icon(Icons.refresh),
          onPressed: () => setState(() => cache.remove(system)),
        ),
      ],
    ),
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            if (widget.owner != null)
              _NoticesTabs(widget.owner!, favorites: false),
            Wrap(
              spacing: 8,
              children: [
                for (final source in sources.entries)
                  ChoiceChip(
                    label: Text(source.value),
                    selected: system == source.key,
                    onSelected: (_) => setState(() {
                      system = source.key;
                      cache.remove(system);
                    }),
                  ),
              ],
            ),
            Expanded(
              child: _OfficialRows(
                future: current,
                retry: () => setState(() => cache.remove(system)),
                empty: 'TDX 目前沒有發布${sources[system]}的營運異常。',
                render: (rows) => ListView.builder(
                  itemCount: rows.length,
                  itemBuilder: (context, index) {
                    final row = rows[index];
                    final starts = DateTime.tryParse(
                      row['startsAt']?.toString() ?? '',
                    );
                    final pending = starts?.isAfter(appNow()) == true;
                    final times = [
                      if (starts != null) '起 ${timestamp(row['startsAt'])}',
                      if (row['endsAt'] != null)
                        '迄 ${timestamp(row['endsAt'])}',
                      if (row['updatedAt'] != null)
                        '更新 ${timestamp(row['updatedAt'])}',
                    ].join(' · ');
                    final url = Uri.tryParse(row['url']?.toString() ?? '');
                    final affected =
                        (row['affected'] as List?)?.whereType<String>().join(
                          '、',
                        ) ??
                        '';
                    return Card(
                      clipBehavior: Clip.antiAlias,
                      margin: const EdgeInsets.only(bottom: 14),
                      child: ExpansionTile(
                        collapsedBackgroundColor:
                            (pending
                                    ? _TransitStatus.tight
                                    : _TransitStatus.missed)
                                .background(Theme.of(context).brightness),
                        backgroundColor: Theme.of(context).colorScheme.surface,
                        collapsedShape: const Border(),
                        shape: const Border(),
                        leading: _ModeIcon(
                          pending ? Icons.event : Icons.warning_amber,
                        ),
                        title: Text(row['title']),
                        subtitle: Text(
                          '${sources[system]} · ${pending ? '即將生效' : '已發布'}',
                        ),
                        childrenPadding: const EdgeInsets.fromLTRB(
                          16,
                          0,
                          16,
                          12,
                        ),
                        expandedCrossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ConstrainedBox(
                            constraints: const BoxConstraints(
                              minWidth: double.infinity,
                            ),
                            child: Text(row['description']),
                          ),
                          if (times.isNotEmpty) Text(times),
                          if (affected.isNotEmpty) Text('影響範圍 · $affected'),
                          if (url?.scheme == 'https')
                            TextButton(
                              onPressed: () => _link(context, url!),
                              child: const Text('查看營運單位公告'),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

enum _Disruption {
  missed('接不上 · 改接方案', '公車晚 5 分，趕不上原訂區間車。查看可改搭的班次。', Icons.alt_route),
  offline('即時資料中斷', '最後更新 08:21，暫依表定時間估算轉乘。', Icons.cloud_off_outlined),
  storm('停駛 · 颱風日', '查看停駛路段與仍可搭乘的方案。', Icons.warning_amber);

  const _Disruption(this.title, this.note, this.icon);
  final String title, note;
  final IconData icon;
}

class _DisruptionPage extends StatefulWidget {
  const _DisruptionPage({required this.issue});
  final _Disruption issue;
  @override
  State<_DisruptionPage> createState() => _DisruptionPageState();
}

class _DisruptionPageState extends State<_DisruptionPage> {
  int? choice;
  @override
  Widget build(BuildContext context) {
    final issue = widget.issue;
    final choices = issue == _Disruption.storm
        ? [('668 直達市區', '09:18', '仍需確認營運公告')]
        : [
            ('改搭 668 直達市區', '09:01', '少一次轉乘'),
            ('等下一班區間快', '09:07', '08:43 從汐止發車'),
          ];
    return Scaffold(
      appBar: AppBar(title: Text(issue.title)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            const _InfoStrip('示範行程 · 汐止 → 市政府'),
            _PageHero(
              switch (issue) {
                _Disruption.missed => '第 2 段接不上',
                _Disruption.offline => '依時刻表推估',
                _Disruption.storm => '今天這條接力搭不了',
              },
              issue.note,
              status: issue == _Disruption.offline
                  ? _TransitStatus.unknown
                  : _TransitStatus.missed,
            ),
            const _SectionBand('原訂接力'),
            Card(
              child: Column(
                children: [
                  for (final leg in [
                    (
                      '公車 123',
                      '汐止區公所 → 汐止火車站',
                      issue == _Disruption.storm
                          ? '停駛'
                          : issue == _Disruption.offline
                          ? '表定'
                          : '晚 5 分',
                    ),
                    (
                      '區間車 1142',
                      '汐止 → 南港',
                      issue == _Disruption.storm ? '停駛' : '08:31',
                    ),
                    ('板南線', '南港 → 市政府', '08:45'),
                  ])
                    ListTile(
                      leading: _ModeIcon(
                        leg.$1.startsWith('公車')
                            ? Icons.directions_bus
                            : Icons.train,
                        rail: !leg.$1.startsWith('公車'),
                      ),
                      title: Text(leg.$1),
                      subtitle: Text(leg.$2),
                      trailing: Text(
                        leg.$3,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                ],
              ),
            ),
            if (Platform.isAndroid && issue != _Disruption.storm)
              OutlinedButton.icon(
                icon: const Icon(Icons.notifications_active_outlined),
                label: const Text('測試這則系統通知'),
                onPressed: () async {
                  const channel = MethodChannel('greenway/ride');
                  var sent = false;
                  try {
                    if (await channel.invokeMethod<bool>('enable') == true) {
                      sent =
                          await channel.invokeMethod<bool>('previewNotice', {
                            'title': issue.title,
                            'body': issue.note,
                          }) ??
                          false;
                    }
                  } on PlatformException {
                    sent = false;
                  }
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          sent ? '已送出示範通知，鎖定畫面依系統設定顯示。' : '此裝置目前無法顯示系統通知。',
                        ),
                      ),
                    );
                  }
                },
              ),
            if (issue == _Disruption.offline)
              const _InfoStrip('缺少即時到站，請留意站內廣播與月臺看板。')
            else ...[
              const _SectionBand('可改搭的方案'),
              for (final (i, alternative) in choices.indexed)
                Card(
                  child: ListTile(
                    leading: Icon(
                      choice == i ? Icons.check_circle : Icons.radio_button_off,
                    ),
                    title: Text(alternative.$1),
                    subtitle: Text(alternative.$3),
                    trailing: Text(alternative.$2),
                    onTap: () => setState(() => choice = i),
                  ),
                ),
              if (choice != null)
                _InfoStrip(
                  '示範改接 · ${choices[choice!].$1}，預計 ${choices[choice!].$2} 抵達。',
                  icon: Icons.check_circle_outline,
                ),
            ],
          ],
        ),
      ),
    );
  }
}
