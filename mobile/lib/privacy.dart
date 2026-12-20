part of 'main.dart';

class _PrivacyTile extends StatelessWidget {
  const _PrivacyTile();

  @override
  Widget build(BuildContext context) => ListTile(
    leading: const _ModeIcon(Icons.privacy_tip_outlined),
    title: const Text('隱私與應用程式資訊'),
    subtitle: const Text('資料用途、權限與版本'),
    trailing: const Icon(Icons.chevron_right),
    onTap: () => Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const _PrivacyPage())),
  );
}

class _PrivacyPage extends StatefulWidget {
  const _PrivacyPage();

  @override
  State<_PrivacyPage> createState() => _PrivacyPageState();
}

class _PrivacyPageState extends State<_PrivacyPage> {
  String? version;

  @override
  void initState() {
    super.initState();
    if (defaultTargetPlatform == TargetPlatform.android) {
      unawaited(readVersion());
    }
  }

  Future<void> readVersion() async {
    try {
      final value = await _RideState.channel.invokeMethod<String>('appVersion');
      if (mounted) setState(() => version = value);
    } on MissingPluginException {
      // The disclosure remains available without the Android host.
    } on PlatformException {
      if (mounted) setState(() => version = '無法讀取版本');
    }
  }

  Future<void> settings() async {
    if (await _nativeJourney('appSettings') || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('請到 Android 設定 → 應用程式 → 搭搭虎。')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final api = Uri.parse(_apiBase);
    Widget section(String heading, String text) => Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              heading,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(text, style: theme.textTheme.bodyLarge?.copyWith(height: 1.5)),
        ],
      ),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('隱私與應用程式資訊')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          children: [
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.asset(
                    'assets/mascot/app_icon.png',
                    width: 64,
                    height: 64,
                    excludeFromSemantics: true,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('搭搭虎', style: theme.textTheme.headlineSmall),
                      if (version != null) Text(version!),
                    ],
                  ),
                ),
              ],
            ),
            section(
              '位置與查車',
              '查附近站牌或使用目前位置時，搭搭虎會請求定位權限。你也可以拒絕定位，改用站名或手動選點。規劃路線時，起訖座標會傳給交通服務與交通部 TDX。',
            ),
            if (api.scheme == 'http')
              section(
                '本機測試連線',
                '本版透過未加密的 HTTP 連到 ${api.host}。請用測試地點，避免輸入真實住家與公司位置。',
              ),
            section(
              '地址、地圖與步行',
              '搜尋地址會使用裝置的地理編碼服務。開啟地圖時，國土測繪中心會收到顯示區域的圖磚請求。查步行路線時，起訖座標會傳給 ${Uri.parse(_walkBase).host}。',
            ),
            section(
              '背景提醒與更新',
              '乘車時開啟公車 GPS 輔助，會在裝置上比對站點，不儲存移動軌跡。轉乘追蹤會傳送轉乘站與班次。通知可在系統設定關閉，仍能在乘車頁查看進度。桌面站牌與自動下載會在背景查詢班次。',
            ),
            section(
              '裝置上的資料',
              '住家、公司、收藏、偏好、通勤提醒與下載班表保存在裝置上。未結束的行程會暫存，方便回到乘車頁。可在「我的」修改地點、取消收藏或管理離線資料。',
            ),
            section(
              '管理權限與清除資料',
              '在 Android 應用程式資訊中可調整定位和通知權限。選擇「儲存空間」中的清除資料功能會移除本機紀錄與設定，無法復原。',
            ),
            if (defaultTargetPlatform == TargetPlatform.android)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: OutlinedButton.icon(
                  onPressed: settings,
                  icon: const Icon(Icons.settings_outlined),
                  label: const Text('開啟 Android 應用程式資訊'),
                ),
              ),
            section(
              '資料來源',
              '交通部 TDX、臺北捷運、臺鐵及各運輸業者。地圖使用國土測繪中心臺灣通用電子地圖，步行路網來自 OpenStreetMap 貢獻者。班次與設施狀態以現場公告為準。',
            ),
            const _Attribution(),
            const Divider(),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('開放原始碼授權'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => showLicensePage(
                context: context,
                applicationName: '搭搭虎',
                applicationVersion: version,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
