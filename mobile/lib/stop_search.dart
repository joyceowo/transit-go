part of 'main.dart';

Future<Json?> _showStopSearch(
  BuildContext context,
  Query query, {
  VoidCallback? openNetwork,
}) => showModalBottomSheet<Json>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  clipBehavior: Clip.antiAlias,
  builder: (_) => FractionallySizedBox(
    heightFactor: .85,
    child: _StopSearch(query, openNetwork),
  ),
);

class _StopSearch extends StatefulWidget {
  const _StopSearch(this.query, this.openNetwork);
  final VoidCallback? openNetwork;
  final Query query;
  @override
  State<_StopSearch> createState() => _StopSearchState();
}

class _StopSearchState extends State<_StopSearch> {
  String? region;
  final input = TextEditingController();
  int revision = 0;
  bool loading = false;
  Json? data;
  String? error;

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void reset() {
    region = null;
    revision++;
    setState(() {
      loading = false;
      data = null;
      error = null;
    });
  }

  Future<void> search() async {
    final text = input.text.trim();
    if (loading) return;
    reset();
    if (text.length < 2 || text.length > 40) {
      setState(() => error = '請輸入 2 至 40 個字的站名。');
      return;
    }
    final ticket = revision;
    setState(() => loading = true);
    FocusScope.of(context).unfocus();
    try {
      final result = await widget.query(
        'stops/search?q=${Uri.encodeQueryComponent(text)}',
        null,
      );
      if (!mounted || ticket != revision) return;
      if (result['rows'] is! List || result['total'] is! int) {
        throw const FormatException();
      }
      setState(() => data = result);
    } catch (e) {
      if (mounted && ticket == revision) {
        setState(
          () => error = e is _QuotaDelay
              ? '查詢次數已達上限，請稍後再試。'
              : '無法取得站牌清單，請確認連線後重試。',
        );
      }
    } finally {
      if (mounted && ticket == revision) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = (data?['rows'] as List? ?? []).cast<Json>();
    final rows = all
        .where(
          (r) =>
              region == null ||
              ((r['id'] as String).startsWith('Taipei/') ? '臺北市' : '新北市') ==
                  region,
        )
        .toList();
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('搜尋站點'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('關閉', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Container(
              color: Theme.of(context).appBarTheme.backgroundColor,
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
              child: TextField(
                controller: input,
                autofocus: true,
                onChanged: (_) => reset(),
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => search(),
                decoration: InputDecoration(
                  hintText: '站牌名稱，例如台北車站',
                  suffixIcon: IconButton(
                    tooltip: '查詢站牌',
                    icon: const Icon(Icons.search),
                    onPressed: loading ? null : search,
                  ),
                ),
              ),
            ),
            Wrap(
              spacing: 8,
              children: [
                for (final city in [null, '臺北市', '新北市'])
                  ChoiceChip(
                    showCheckmark: false,
                    selectedColor: Theme.of(context).colorScheme.primary,
                    backgroundColor: Theme.of(context).colorScheme.surface,
                    labelStyle: TextStyle(
                      color: region == city
                          ? Theme.of(context).colorScheme.onPrimary
                          : null,
                      fontWeight: FontWeight.bold,
                    ),
                    shape: const StadiumBorder(),
                    label: Text(city ?? '全部'),
                    selected: region == city,
                    onSelected: (_) => setState(() => region = city),
                  ),
              ],
            ),
            if (loading) const LinearProgressIndicator(),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: rows.length + 1,
                itemBuilder: (ctx, index) {
                  if (index == 0) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (data != null && rows.isEmpty)
                          SizedBox(
                            height: MediaQuery.sizeOf(ctx).height * .085,
                          ),

                        if (data != null && rows.isEmpty)
                          _StatePanel(
                            icon: Icons.search,
                            largeIcon: true,
                            title: all.isEmpty
                                ? '找不到「${input.text.trim()}」'
                                : '$region 沒有符合站牌',
                            detail: '沒有符合的站牌。請調整關鍵字，或試試下方站名。',
                          ),
                        if (!loading &&
                            (input.text.isEmpty ||
                                data != null && rows.isEmpty))
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 8,
                            children: [
                              for (final name in ['捷運市政府站', '台北車站', '板橋車站'])
                                ActionChip(
                                  shape: const StadiumBorder(),
                                  backgroundColor: Theme.of(
                                    context,
                                  ).colorScheme.surface,
                                  label: Text(name),
                                  onPressed: () {
                                    input.text = name;
                                    search();
                                  },
                                ),
                            ],
                          ),
                        if (data != null && rows.isEmpty)
                          Center(
                            child: OutlinedButton.icon(
                              onPressed: () {
                                Navigator.pop(ctx);
                                widget.openNetwork?.call();
                              },
                              icon: const Icon(Icons.map_outlined, size: 17),
                              label: Text(
                                widget.openNetwork == null ? '返回看板' : '改用路網圖選站',
                              ),
                            ),
                          ),
                        if (data?['partial'] == true)
                          const _InfoStrip('部分縣市清單暫時無法取得，僅列出可查到的站牌。'),
                        if (error != null)
                          _InfoStrip(error!)
                        else if (!loading &&
                            (data == null ||
                                data!['total'] > all.length && rows.isNotEmpty))
                          _InfoStrip(
                            data == null
                                ? '搜尋雙北各路線的沿途站名。選擇路線與方向後查看即時到站。'
                                : data!['total'] > all.length
                                ? "共 ${data!['total']} 筆，載入前 ${all.length} 筆。請輸入更完整的站名。"
                                : '找到 ${rows.length} 筆站牌，請核對方向與站序。',
                          ),
                      ],
                    );
                  }
                  final row = rows[index - 1];
                  final city = (row['id'] as String).startsWith('Taipei/')
                      ? '臺北市'
                      : '新北市';
                  return Card(
                    margin: EdgeInsets.zero,
                    shape: Border(
                      bottom: BorderSide(
                        color: Theme.of(ctx).colorScheme.outlineVariant,
                      ),
                    ),
                    child: ListTile(
                      leading: const _TransportBadge(0),
                      title: Text("${row['name']} · ${row['stopName']}"),
                      subtitle: Text(
                        "$city · ${row['directionHint']} · 第 ${row['seq']} 站\n${row['pattern']}",
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.pop(ctx, <String, dynamic>{
                        ...row,
                        'detail': city,
                      }),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
