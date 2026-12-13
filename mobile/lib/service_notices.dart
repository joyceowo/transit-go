part of 'main.dart';

class _ServiceNotices extends StatelessWidget {
  const _ServiceNotices({required this.owner});
  final _GreenWayState owner;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('營運快訊')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          if (!owner.preview)
            const _InfoStrip('目前未接入營運公告。請使用即時看板查詢班次，並依營運單位公告確認。')
          else ...[
            const _InfoStrip('以下為設計稿的情境示範，非實際營運公告。'),
            for (final issue in _Disruption.values)
              Card(
                child: ListTile(
                  leading: _ModeIcon(issue.icon),
                  title: Text(issue.title),
                  subtitle: Text(issue.note),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => _DisruptionPage(issue: issue),
                    ),
                  ),
                ),
              ),
          ],
          FilledButton.tonalIcon(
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

enum _Disruption {
  missed('接不上 · 改接方案', '公車晚 5 分，趕不上原訂區間車。', Icons.alt_route),
  offline('即時資料中斷', '最後更新 08:21，查看表定轉乘時間。', Icons.cloud_off_outlined),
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
