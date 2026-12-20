part of 'main.dart';

enum ReplayNetwork {
  normal('正常'),
  slow('延遲 2 秒'),
  disconnected('斷線'),
  limited('429 限流');

  const ReplayNetwork(this.label);
  final String label;
  Future<void> apply() async {
    switch (this) {
      case normal:
        return;
      case slow:
        await Future<void>.delayed(const Duration(seconds: 2));
      case disconnected:
        throw const FormatException('模擬斷線，無法更新');
      case limited:
        throw const _QuotaDelay(60);
    }
  }
}

ReplayNetwork replayNetwork = ReplayNetwork.normal;

class _ReplayPanel extends StatefulWidget {
  const _ReplayPanel();
  @override
  State<_ReplayPanel> createState() => _ReplayPanelState();
}

class _ReplayPanelState extends State<_ReplayPanel> {
  late String id = transitData.id;
  late ReplayNetwork network = replayNetwork;
  final scenes = replayCatalog['scenarios'] as Json;
  late ReplayClock clock = replayClock ?? _clock(id);

  ReplayClock _clock(String key) => ReplayClock(
    DateTime.parse(scenes[key]['start'] ?? '2026-12-17T08:00:00+08:00'),
  );

  @override
  Widget build(BuildContext context) {
    final wall = clock.now().toUtc().add(const Duration(hours: 8));
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('離線測試面板', style: Theme.of(context).textTheme.titleLarge),
            DropdownButton<String>(
              isExpanded: true,
              value: id,
              items: [
                for (final e in scenes.entries)
                  DropdownMenuItem(
                    value: e.key,
                    child: Text(
                      '${e.key} · ${e.value['title']}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (key) => setState(() {
                id = key!;
                clock = _clock(id);
              }),
            ),
            Wrap(
              spacing: 6,
              children: [
                for (final n in ReplayNetwork.values)
                  ChoiceChip(
                    label: Text(n.label),
                    selected: network == n,
                    onSelected: (_) => setState(() => network = n),
                  ),
              ],
            ),
            const Divider(),
            Text(
              '臺灣時間 ${wall.toIso8601String().substring(0, 19).replaceFirst("T", " ")}',
            ),
            Wrap(
              children: [
                TextButton(
                  onPressed: () =>
                      setState(clock.running ? clock.pause : clock.resume),
                  child: Text(clock.running ? '暫停' : '繼續'),
                ),
                for (final seconds in [30, 300])
                  TextButton(
                    onPressed: () => setState(
                      () => clock.advance(Duration(seconds: seconds)),
                    ),
                    child: Text(seconds == 30 ? '+30 秒' : '+5 分'),
                  ),
                TextButton(
                  onPressed: () => setState(clock.reset),
                  child: const Text('重置'),
                ),
              ],
            ),
            Text(
              '後端 ${transitAudit.data} · Token ${transitAudit.tokens} · 意外連線 ${transitAudit.unexpected}',
            ),
            Text(
              '本機查詢 ${transitAudit.sources.entries.map((e) => "${e.key} ${e.value}").join(" · ")}',
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => Navigator.pop(context, (id, network, clock)),
              child: const Text('套用至接力首頁'),
            ),
          ],
        ),
      ),
    );
  }
}
