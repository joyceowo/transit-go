part of 'main.dart';

bool samePoint(Json a, Json b) => a['lat'] == b['lat'] && a['lng'] == b['lng'];
int hubIndex(Json p) => _BoardState.hubs.indexWhere((h) => samePoint(h, p));
String pairKey(Json a, Json b) {
  final i = hubIndex(a), j = hubIndex(b);
  return i >= 0 && j >= 0 ? '$i-$j' : jsonEncode([a, b]);
}

List<Json> readPair(String key) => key.startsWith('[')
    ? (jsonDecode(key) as List).cast<Json>()
    : key.split('-').map((n) => _BoardState.hubs[int.parse(n)]).toList();
Json requestPoint(Json p, String fallback) =>
    hubIndex(p) < 0 ? {...p, 'label': fallback} : p;
Json place(String label, double lat, double lng) => {
  'label': label,
  'lat': lat,
  'lng': lng,
};
bool inRegion(Json p) =>
    p['lat'] >= 24.6 &&
    p['lat'] <= 25.4 &&
    p['lng'] >= 121.2 &&
    p['lng'] <= 122.1;
String coords(Json p) =>
    "${p['lat'].toStringAsFixed(5)}, ${p['lng'].toStringAsFixed(5)}";
LatLng toLatLng(Json p) => LatLng(p['lat'], p['lng']);

enum LocationIssue { disabled, denied, blocked }

Future<Json> locateOnce() async {
  if (!await Geolocator.isLocationServiceEnabled()) {
    throw LocationIssue.disabled;
  }
  var status = await Geolocator.checkPermission();
  if (status == LocationPermission.denied) {
    status = await Geolocator.requestPermission();
  }
  if (status == LocationPermission.deniedForever) throw LocationIssue.blocked;
  if (status != LocationPermission.whileInUse &&
      status != LocationPermission.always) {
    throw LocationIssue.denied;
  }
  final p = await Geolocator.getCurrentPosition(
    // Android GPS should also work without Google Location Accuracy.
    locationSettings: Platform.isAndroid
        ? AndroidSettings(
            forceLocationManager: true,
            accuracy: LocationAccuracy.high,
            timeLimit: const Duration(seconds: 20),
          )
        : const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 15),
          ),
  );
  return place('定位點 · ±${p.accuracy.round()} m', p.latitude, p.longitude);
}

Future<List<Json>> searchAddress(String q) async {
  final result = await geo.Geocoding(
    locale: const Locale('zh', 'TW'),
  ).locationFromAddress(q).timeout(const Duration(seconds: 10));
  return [for (final p in result) place(q, p.latitude, p.longitude)];
}

Future<Json?> _pickPlace(
  BuildContext context,
  _GreenWayState owner,
  String title,
  Json initial,
) => Navigator.push<Json>(
  context,
  MaterialPageRoute(
    builder: (_) => _PlacePicker(owner: owner, title: title, initial: initial),
  ),
);

class _PlacePicker extends StatefulWidget {
  const _PlacePicker({
    required this.owner,
    required this.title,
    required this.initial,
  });
  final _GreenWayState owner;
  final String title;
  final Json initial;
  @override
  State<_PlacePicker> createState() => _PlacePickerState();
}

class _PlacePickerState extends State<_PlacePicker> {
  final input = TextEditingController();
  List<Json> matches = [];
  String? message;
  LocationIssue? issue;
  int revision = 0;
  bool busy = false;
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void reset() {
    revision++;
    busy = false;
    matches = [];
    message = null;
    issue = null;
  }

  Future<void> lookup(bool gps) async {
    FocusScope.of(context).unfocus();
    final q = input.text.trim();
    if (!gps && q.isEmpty) return;
    if (gps &&
        (Platform.isAndroid || Platform.isIOS) &&
        !widget.owner.explainedLocation) {
      if (!await _permissionGuide(context, location: true) || !mounted) return;
      widget.owner.explainedLocation = true;
      widget.owner.widget.prefs?.setBool('explainedLocation', true);
    }
    setState(() {
      reset();
      busy = true;
    });
    final id = revision;
    try {
      final found = gps
          ? [await widget.owner.widget.locate()]
          : await widget.owner.widget.search(q);
      if (!mounted || revision != id) return;
      matches = found.where(inRegion).take(8).toList();
      if (matches.isEmpty) {
        message = found.isEmpty ? '找不到地址，請加上區名或改用地圖。' : '目前支援雙北周邊，請重新選點。';
      }
    } on LocationIssue catch (e) {
      if (!mounted || revision != id) return;
      issue = e;
      message = switch (e) {
        LocationIssue.disabled => '定位服務已關閉，可開啟設定或手選車站。',
        LocationIssue.denied => '未授權定位，仍可搜尋地址或手選車站。',
        LocationIssue.blocked => '請到設定允許定位，或改用地圖選點。',
      };
    } catch (_) {
      if (!mounted || revision != id) return;
      message = gps ? '定位失敗，請移至空曠處重試或手選車站。' : '查無結果或系統地址服務無法連線，請用地圖或車站。';
    } finally {
      if (mounted && revision == id) setState(() => busy = false);
    }
  }

  Future<void> showMap(Json p) async {
    setState(() {
      revision++;
      busy = false;
    });
    final selected = await Navigator.push<Json>(
      context,
      MaterialPageRoute(builder: (_) => _PickMap(initial: p)),
    );
    if (mounted && selected != null) Navigator.pop(context, selected);
  }

  String normalized(String s) => s.replaceAll('臺', '台').toLowerCase().trim();
  @override
  Widget build(BuildContext context) {
    final q = normalized(input.text);
    final hubs = _BoardState.hubs.where(
      (p) => normalized(p['label']).contains(q),
    );
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            TextField(
              controller: input,
              textInputAction: TextInputAction.search,
              maxLength: 80,
              onChanged: (_) => setState(reset),
              onSubmitted: (_) => lookup(false),
              decoration: InputDecoration(
                hintText: '搜尋地點、車站或輸入地址',
                counterText: '',
                filled: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
                suffixIcon: IconButton(
                  tooltip: '搜尋地址',
                  onPressed: busy || q.isEmpty ? null : () => lookup(false),
                  icon: const Icon(Icons.search),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: busy ? null : () => lookup(true),
                    icon: const Icon(Icons.my_location),
                    label: const Text('目前位置'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => showMap(widget.initial),
                    icon: const Icon(Icons.map_outlined),
                    label: const Text('地圖選點'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (busy) const LinearProgressIndicator(),
            if (message != null)
              _InfoStrip(
                message!,
                status: _TransitStatus.tight,
                icon: issue == null
                    ? Icons.info_outline
                    : Icons.location_off_outlined,
              ),
            if (issue == LocationIssue.blocked ||
                issue == LocationIssue.disabled)
              TextButton(
                onPressed: issue == LocationIssue.disabled
                    ? Geolocator.openLocationSettings
                    : Geolocator.openAppSettings,
                child: const Text('開啟設定'),
              ),
            for (final p in matches)
              Card(
                elevation: 0,
                child: ListTile(
                  leading: const _ModeIcon(Icons.place),
                  title: Text(p['label']),
                  subtitle: Text('${coords(p)}\n點選套用，或在地圖確認'),
                  onTap: () => Navigator.pop(context, p),
                  trailing: IconButton(
                    tooltip: '地圖確認',
                    icon: const Icon(Icons.map_outlined),
                    onPressed: () => showMap(p),
                  ),
                ),
              ),
            if (q.isEmpty)
              for (final e in widget.owner.shortcuts.entries)
                ListTile(
                  leading: Icon(
                    e.key == '住家' ? Icons.home_outlined : Icons.work_outline,
                    color: green,
                  ),
                  title: Text(e.key),
                  subtitle: Text(e.value['label']),
                  onTap: () => Navigator.pop(context, e.value),
                ),
            const SizedBox(height: 12),
            _SectionBand(q.isEmpty ? '常用地點與交通樞紐' : '符合的車站'),
            if (hubs.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('熱門車站無符合項目，按搜尋查詢地址。'),
              ),
            for (final p in hubs)
              ListTile(
                leading: const _ModeIcon(Icons.train_outlined, rail: true),
                title: Text(p['label']),
                trailing: const Icon(Icons.north_west, size: 18),
                onTap: () => Navigator.pop(context, p),
              ),
            const Text('地址搜尋使用裝置的地理編碼服務。定位只讀取一次，套用後會將座標用於路線規劃。'),
          ],
        ),
      ),
    );
  }
}

class _PickMap extends StatefulWidget {
  const _PickMap({required this.initial});
  final Json initial;
  @override
  State<_PickMap> createState() => _PickMapState();
}

class _PickMapState extends State<_PickMap> {
  static const style =
      '''{"version":8,"sources":{"tw":{"type":"raster","tiles":["https://wmts.nlsc.gov.tw/wmts/EMAP/default/GoogleMapsCompatible/{z}/{y}/{x}"],"tileSize":256,"maxzoom":19}},"layers":[{"id":"background","type":"background","paint":{"background-color":"#DFE9EB"}},{"id":"base","type":"raster","source":"tw"}]}''';
  late LatLng center = toLatLng(widget.initial);
  MapLibreMapController? controller;
  bool moving = false;
  @override
  Widget build(BuildContext context) {
    final p = place('地圖選點', center.latitude, center.longitude);
    p['label'] = '地圖 · ${coords(p)}';
    return Scaffold(
      appBar: AppBar(title: const Text('地圖選點')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Stack(
                alignment: Alignment.center,
                children: [
                  MapLibreMap(
                    styleString: style,
                    initialCameraPosition: CameraPosition(
                      target: toLatLng(widget.initial),
                      zoom: 15,
                    ),
                    onMapCreated: (c) => controller = c,
                    trackCameraPosition: true,
                    tiltGesturesEnabled: false,
                    onMapClick: (_, target) =>
                        controller?.moveCamera(CameraUpdate.newLatLng(target)),
                    onCameraMove: (camera) {
                      center = camera.target;
                      if (mounted && !moving) setState(() => moving = true);
                    },
                    onCameraIdle: () {
                      if (mounted) {
                        setState(() {
                          center = controller?.cameraPosition?.target ?? center;
                          moving = false;
                        });
                      }
                    },
                  ),
                  const IgnorePointer(
                    child: Padding(
                      padding: EdgeInsets.only(bottom: 42),
                      child: Icon(
                        Icons.location_pin,
                        color: teal,
                        size: 46,
                        shadows: [Shadow(color: Colors.white, blurRadius: 5)],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: () =>
                  launchUrl(Uri.parse('https://maps.nlsc.gov.tw/')),
              child: const Text('圖資來源 · 內政部國土測繪中心'),
            ),
            Text(inRegion(p) ? '拖曳或點選地圖 · ${coords(p)}' : '請移回雙北周邊'),
            Padding(
              padding: const EdgeInsets.all(12),
              child: FilledButton.icon(
                onPressed: !moving && inRegion(p)
                    ? () => Navigator.pop(context, p)
                    : null,
                icon: const Icon(Icons.check),
                label: const Text('確認此位置'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ShortcutSettings extends StatelessWidget {
  const _ShortcutSettings({required this.owner, this.compact = false});
  final _GreenWayState owner;
  final bool compact;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final name in ['住家', '公司'])
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            name == '住家' ? Icons.home_outlined : Icons.work_outline,
            color: teal,
          ),
          title: Text(name),
          subtitle: compact && owner.shortcuts[name] == null
              ? null
              : Text(
                  owner.shortcuts[name]?['label'] ?? '點選設定 · 儲存在此裝置',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
          onTap: () async {
            final p = await _pickPlace(
              context,
              owner,
              '設定$name',
              owner.shortcuts[name] ?? owner.origin,
            );
            if (context.mounted && p != null) owner.shortcut(name, p);
          },
          trailing: owner.shortcuts[name] == null
              ? Icon(compact ? Icons.add : Icons.chevron_right)
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: name == '住家' ? '回家' : '去公司',
                      icon: const Icon(Icons.directions, color: blue),
                      onPressed: () {
                        final p = owner.shortcuts[name]!;
                        if (samePoint(p, owner.origin)) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('已是目前起點，請先選其他起點。')),
                          );
                          return;
                        }
                        owner.route(owner.origin, p);
                      },
                    ),
                    IconButton(
                      tooltip: '移除$name',
                      onPressed: () => owner.shortcut(name, null),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
        ),
    ],
  );
}
