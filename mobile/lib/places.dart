part of 'main.dart';

bool samePoint(Json a, Json b) => a['lat'] == b['lat'] && a['lng'] == b['lng'];
int hubIndex(Json p) => _BoardState.hubs.indexWhere((h) => samePoint(h, p));
String pairKey(Json a, Json b) {
  final i = hubIndex(a), j = hubIndex(b);
  if (i >= 0 &&
      j >= 0 &&
      a['label'] == _BoardState.hubs[i]['label'] &&
      b['label'] == _BoardState.hubs[j]['label']) {
    return '$i-$j';
  }
  return jsonEncode([a, b]);
}

List<Json> readPair(String key) => key.startsWith('[')
    ? (jsonDecode(key) as List).cast<Json>()
    : key.split('-').map((n) => _BoardState.hubs[int.parse(n)]).toList();
Json requestPoint(Json p, String fallback) =>
    hubIndex(p) < 0 ? {...p, 'label': fallback} : _BoardState.hubs[hubIndex(p)];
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

String? placemarkName(geo.Placemark mark) {
  final name = mark.name?.trim() ?? '';
  final street = mark.street?.trim() ?? '';
  final road = mark.thoroughfare?.trim() ?? '';
  final district = mark.locality?.trim() ?? '';
  bool useful(String value) =>
      RegExp(r'[a-zA-Z\u3400-\u9fff]').hasMatch(value) &&
      !RegExp(r'^[\d\s號之-]+$').hasMatch(value);
  if (useful(name) &&
      name != road &&
      name != district &&
      name != mark.administrativeArea &&
      !street.contains(name)) {
    return name;
  }
  final number = mark.subThoroughfare?.trim() ?? '';
  final address = useful(street)
      ? street
      : road.isEmpty
      ? ''
      : '$road$number${RegExp(r"^\d+$").hasMatch(number) ? "號" : ""}';
  if (address.isNotEmpty) {
    return district.isNotEmpty && !address.contains(district)
        ? '$district$address'
        : address;
  }
  for (final value in [
    name,
    mark.subLocality,
    district,
    mark.administrativeArea,
  ]) {
    if (value != null && useful(value)) return value;
  }
  return null;
}

Future<String?> reverseAddress(double lat, double lng) async {
  final marks = await geo.Geocoding(
    locale: const Locale('zh', 'TW'),
  ).placemarkFromCoordinates(lat, lng);
  return marks.map(placemarkName).whereType<String>().firstOrNull;
}

extension on GreenWay {
  Future<String?> nameAt(Json point) async {
    try {
      final result = await reverse(
        point['lat'],
        point['lng'],
      ).timeout(const Duration(seconds: 3));
      return result == null || result.trim().isEmpty ? null : result.trim();
    } catch (_) {
      // Platform geocoding may be offline or rate limited.
      return null;
    }
  }

  Future<Json> namedLocation() async {
    final point = await locate();
    if (!inRegion(point)) return point;
    return {...point, 'label': await nameAt(point) ?? point['label']};
  }
}

bool _legacyName(Json p) =>
    p['label'] == '地圖 · ${coords(p)}' ||
    (p['label'] as String).startsWith('定位點 · ±');

extension on _GreenWayState {
  void restorePlaceNames() {
    final pending = <Json>[];
    for (final point in [...shortcuts.values, ...saved.expand(readPair)]) {
      if (!_legacyName(point) && point['label'] != '已選位置') continue;
      if (!pending.any((p) => samePoint(p, point))) pending.add({...point});
      if (_legacyName(point)) {
        renameSavedPlace(point, {...point, 'label': '已選位置'});
        point['label'] = '已選位置';
      }
    }
    if (pending.isNotEmpty) unawaited(resolveStoredPlaces(pending));
  }

  Future<void> resolveStoredPlaces(List<Json> pending) async {
    for (final point in pending) {
      final name = await widget.nameAt(point);
      if (!mounted) return;
      if (name == null) continue;
      final old = {...point, 'label': '已選位置'};
      final updated = {...point, 'label': name};
      renameSavedPlace(old, updated);
      for (final entry in shortcuts.entries) {
        if (samePoint(entry.value, point) && entry.value['label'] == '已選位置') {
          entry.value['label'] = name;
          widget.prefs?.setString(entry.key, jsonEncode(entry.value));
        }
      }
      refreshCommute();
    }
  }

  // Saved routes and reminders share a key containing both endpoint labels.
  void renameSavedPlace(Json old, Json updated) {
    if (old['label'] == updated['label']) return;
    var changed = false, changedPins = false;
    for (final key in saved.toList()) {
      final pair = readPair(key).map((p) => {...p}).toList();
      var match = false;
      for (final point in pair) {
        if (samePoint(point, old) && point['label'] == old['label']) {
          point['label'] = updated['label'];
          match = true;
        }
      }
      if (!match) continue;
      final next = pairKey(pair.first, pair.last);
      if (saved.contains(next)) continue;
      saved.remove(key);
      saved.add(next);
      changed = true;
      final pin = pins.remove(key);
      if (pin != null) {
        pins[next] = {...pin, 'key': next};
        changedPins = true;
      }
    }
    if (changed) widget.prefs?.setStringList('pairs', saved.toList());
    if (changedPins) unawaited(syncPins());
  }
}

enum LocationIssue { disabled, denied, blocked }

// The Android plugin binds a service as soon as it is registered. Only do
// this for actual location use, including restored rides with GPS enabled.
Future<void> _prepareLocation() async {
  if (Platform.isAndroid) {
    await _RideState.channel.invokeMethod<void>('locationPlugin');
  }
}

Future<Json> locateOnce() async {
  if (transitData.scenario?['denied'] == true) throw LocationIssue.denied;
  if (transitData.scenario != null || transitData.mode == DataMode.mock) {
    return {..._BoardState.hubs.first, 'label': '模擬位置'};
  }
  await _prepareLocation();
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
  return place('目前位置', p.latitude, p.longitude);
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
) => showModalBottomSheet<Json>(
  context: context,
  barrierColor: const Color(0x800d2a2f),
  isScrollControlled: true,
  useSafeArea: true,
  clipBehavior: Clip.antiAlias,
  builder: (_) => _PlacePicker(owner: owner, title: title, initial: initial),
);

class _PlacePicker extends StatefulWidget {
  const _PlacePicker({
    required this.owner,
    required this.title,
    required this.initial,
  }) : mapMode = false;
  const _PlacePicker.map({required this.owner, required this.initial})
    : title = '地圖選點',
      mapMode = true;
  final bool mapMode;
  final _GreenWayState owner;
  final String title;
  final Json initial;
  @override
  State<_PlacePicker> createState() => _PlacePickerState();
}

class _PlacePickerState extends State<_PlacePicker> {
  late Json target = widget.initial;
  final input = TextEditingController();
  List<Json> matches = [];
  String? message;
  LocationIssue? issue;
  int revision = 0;
  int resultFilter = 0;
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
          ? [await widget.owner.widget.namedLocation()]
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
      MaterialPageRoute(
        builder: (_) => _PlacePicker.map(owner: widget.owner, initial: p),
      ),
    );
    if (mounted && selected != null) Navigator.pop(context, selected);
  }

  String normalized(String s) => s.replaceAll('臺', '台').toLowerCase().trim();
  @override
  Widget build(BuildContext context) {
    final q = normalized(input.text);
    final shortcut = widget.title.startsWith('設定常用');
    final hubs = _BoardState.hubs.where(
      (p) => normalized(p['label']).contains(q),
    );
    final field = TextField(
      controller: input,
      textInputAction: TextInputAction.search,
      maxLength: 80,
      onChanged: (_) => setState(() {
        reset();
        resultFilter = 0;
      }),
      onSubmitted: (_) => lookup(false),
      decoration: InputDecoration(
        isDense: true,
        hintText: shortcut
            ? (widget.initial['description'] as String? ?? '搜尋地點、車站或輸入地址')
            : '搜尋站名、車站或地址',
        hintStyle: TextStyle(
          fontSize: 15,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        counterText: '',
        filled: true,
        fillColor: shortcut
            ? Theme.of(context).colorScheme.surfaceContainerLow
            : Theme.of(context).colorScheme.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        prefixIcon: input.text.isNotEmpty
            ? IconButton(
                tooltip: '清除搜尋',
                onPressed: () {
                  input.clear();
                  setState(() {
                    reset();
                    resultFilter = 0;
                  });
                },
                icon: const Icon(Icons.close),
              )
            : null,
        suffixIcon: IconButton(
          tooltip: '搜尋地址',
          onPressed: busy || q.isEmpty ? null : () => lookup(false),
          icon: const Icon(Icons.search),
        ),
      ),
    );
    if (widget.mapMode) {
      final results = [...matches, if (q.isNotEmpty) ...hubs];
      return Scaffold(
        resizeToAvoidBottomInset: false,
        appBar: AppBar(
          title: field,
          titleSpacing: 0,
          actions: [const SizedBox(width: 12)],
        ),
        body: SafeArea(
          child: Stack(
            children: [
              IgnorePointer(
                ignoring: q.isNotEmpty,
                child: _PickMap(
                  key: ObjectKey(target),
                  initial: target,
                  app: widget.owner.widget,
                ),
              ),
              if (q.isNotEmpty)
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      FocusScope.of(context).unfocus();
                      input.clear();
                      setState(reset);
                    },
                  ),
                ),
              if (q.isNotEmpty)
                Positioned.fill(
                  bottom: MediaQuery.viewInsetsOf(context).bottom,
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: Material(
                      elevation: 4,
                      child: ListView(
                        shrinkWrap: true,
                        padding: EdgeInsets.zero,
                        children: [
                          if (busy) const LinearProgressIndicator(),
                          if (message != null) _InfoStrip(message!),
                          for (final p in results)
                            ListTile(
                              leading: const Icon(
                                Icons.place_outlined,
                                color: teal,
                              ),
                              title: Text(p['label']),
                              subtitle: const Text("在地圖上查看"),
                              onTap: () {
                                FocusScope.of(context).unfocus();
                                input.clear();
                                setState(() {
                                  reset();
                                  target = {...p};
                                });
                              },
                            ),
                          if (!busy && message == null && matches.isEmpty)
                            ListTile(
                              leading: const Icon(Icons.search),
                              title: Text('搜尋「${input.text.trim()}」'),
                              subtitle: const Text('使用裝置的地址服務'),
                              onTap: () => lookup(false),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }
    return FractionallySizedBox(
      heightFactor: issue != null
          ? 1
          : shortcut
          ? .925
          : .856,
      child: Scaffold(
        backgroundColor: shortcut
            ? Theme.of(context).colorScheme.surface
            : null,
        appBar: AppBar(
          titleSpacing: shortcut ? 18 : null,
          actionsPadding: shortcut
              ? const EdgeInsets.only(top: 20, right: 4)
              : null,
          toolbarHeight: issue != null
              ? _v11ToolbarHeight(context)
              : shortcut
              ? 68
              : null,
          flexibleSpace: shortcut
              ? Align(
                  alignment: Alignment.topCenter,
                  child: Container(
                    margin: const EdgeInsets.only(top: 10),
                    height: 4,
                    width: 38,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                )
              : null,
          automaticallyImplyLeading: false,
          title: Padding(
            padding: EdgeInsets.only(top: shortcut ? 20 : 0),
            child: Text(
              shortcut ? widget.title.replaceFirst('設定常用', '選擇') : widget.title,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 19,
                color: shortcut
                    ? Theme.of(context).colorScheme.onSurface
                    : Colors.white,
              ),
            ),
          ),
          backgroundColor: shortcut
              ? Theme.of(context).colorScheme.surface
              : null,
          foregroundColor: shortcut
              ? Theme.of(context).colorScheme.onSurface
              : null,
          bottom: shortcut
              ? null
              : PreferredSize(
                  preferredSize: const Size.fromHeight(62),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: field,
                  ),
                ),
          actions: [
            if (shortcut)
              IconButton(
                tooltip: '關閉',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close, size: 20),
              )
            else
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(
                  '關閉',
                  style: TextStyle(
                    color: shortcut
                        ? Theme.of(context).colorScheme.primary
                        : Colors.white,
                  ),
                ),
              ),
          ],
        ),
        body: SafeArea(
          child: ListView(
            padding: shortcut
                ? const EdgeInsets.fromLTRB(18, 14, 18, 16)
                : const EdgeInsets.fromLTRB(14, 10, 14, 16),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              if (message != null)
                if (issue == LocationIssue.disabled ||
                    issue == LocationIssue.blocked)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _TransitStatus.tight.background(
                        Theme.of(context).brightness,
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.location_off_outlined,
                          size: 18,
                          color: _TransitStatus.tight.foreground(
                            Theme.of(context).brightness,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            message!,
                            style: TextStyle(
                              fontSize: 13,
                              color: _TransitStatus.tight.foreground(
                                Theme.of(context).brightness,
                              ),
                            ),
                          ),
                        ),
                        OutlinedButton(
                          onPressed: issue == LocationIssue.disabled
                              ? Geolocator.openLocationSettings
                              : Geolocator.openAppSettings,
                          child: const Text('開啟設定'),
                        ),
                      ],
                    ),
                  )
                else
                  _InfoStrip(
                    message!,
                    status: _TransitStatus.tight,
                    icon: issue == null
                        ? Icons.info_outline
                        : Icons.location_off_outlined,
                  ),
              if (shortcut) ...[
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                  minTileHeight: 46,
                  trailing: const Tooltip(
                    message: '地圖選點',
                    child: Icon(Icons.map_outlined, size: 18),
                  ),
                  dense: true,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
                  tileColor: Theme.of(context).colorScheme.surfaceContainerLow,
                  title: Text(
                    widget.initial['label'],
                    style: const TextStyle(
                      fontWeight: FontWeight.normal,
                      fontSize: 15,
                    ),
                  ),
                  onTap: () => showMap(widget.initial),
                ),
                const SizedBox(height: 10),
                field,
                const SizedBox(height: 27),
              ],
              if (shortcut) ...[
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 50),
                    ),
                    onPressed: busy
                        ? null
                        : () {
                            if (q.isEmpty) {
                              Navigator.pop(context, widget.initial);
                            } else {
                              lookup(false);
                            }
                          },
                    child: Text(
                      q.isEmpty ? '使用目前的地點' : '搜尋輸入的地址',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: const _ModeIcon(Icons.my_location),
                  minTileHeight: 85,
                  minVerticalPadding: 18,
                  horizontalTitleGap: 10,
                  title: const Text(
                    '目前位置',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                  subtitle: const Text('定位後選擇地址'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: busy ? null : () => lookup(true),
                ),
              ] else if (q.isEmpty)
                Card(
                  margin: EdgeInsets.only(top: message == null ? 0 : 5),
                  child: Column(
                    children: [
                      ListTile(
                        dense: true,
                        minTileHeight: 66,
                        leading: const _ModeIcon(Icons.my_location),
                        title: const Text(
                          '目前位置',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        subtitle: const Text('定位後選擇地址'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: busy ? null : () => lookup(true),
                      ),
                      for (final e in widget.owner.shortcuts.entries) ...[
                        const Divider(height: 1, indent: 60),
                        ListTile(
                          dense: true,
                          minTileHeight: 67,
                          leading: _ModeIcon(
                            e.key == '住家'
                                ? Icons.home_outlined
                                : Icons.business_outlined,
                          ),
                          title: Text(e.value['label']),
                          subtitle: Text(
                            e.value['description'] ?? _endpointLabel(e.key),
                          ),
                          onTap: () => Navigator.pop(context, e.value),
                        ),
                      ],
                      const Divider(height: 1, indent: 60),
                      ListTile(
                        dense: true,
                        minTileHeight: 56,
                        leading: const _ModeIcon(Icons.map_outlined),
                        title: const Text('地圖選點'),
                        subtitle: const Text('在地圖上指定位置'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => showMap(widget.initial),
                      ),
                    ],
                  ),
                )
              else
                Wrap(
                  spacing: 8,
                  children: [
                    for (final (i, name) in const ['全部', '車站', '地址'].indexed)
                      ChoiceChip(
                        shape: const StadiumBorder(),
                        label: Text(name),
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        selected: resultFilter == i,
                        showCheckmark: false,
                        selectedColor: Theme.of(context).colorScheme.primary,
                        labelStyle: TextStyle(
                          color: resultFilter == i
                              ? Theme.of(context).colorScheme.onPrimary
                              : null,
                        ),
                        onSelected: (_) {
                          setState(() => resultFilter = i);
                          if (i == 2 && !busy && matches.isEmpty) lookup(false);
                        },
                      ),
                  ],
                ),
              const SizedBox(height: 10),
              if (busy) const LinearProgressIndicator(),
              if (shortcut || resultFilter != 1)
                for (final p in matches)
                  Card(
                    elevation: 0,
                    child: ListTile(
                      leading: const _ModeIcon(Icons.place),
                      title: Text(p['label']),
                      subtitle: const Text('點選套用，或在地圖確認'),
                      onTap: () => Navigator.pop(context, p),
                      trailing: IconButton(
                        tooltip: '地圖確認',
                        icon: const Icon(Icons.map_outlined),
                        onPressed: () => showMap(p),
                      ),
                    ),
                  ),
              if (shortcut || resultFilter != 2) ...[
                if (q.isEmpty || shortcut || matches.isNotEmpty) ...[
                  SizedBox(height: shortcut ? 0 : 8),
                  _SectionBand(q.isEmpty ? '常用地點與交通樞紐' : '符合的車站'),
                ],
                if (hubs.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text('熱門車站無符合項目，按搜尋查詢地址。'),
                  ),
                if (shortcut) const SizedBox(height: 20),
                Card(
                  margin: shortcut ? EdgeInsets.zero : null,
                  shape: shortcut ? const RoundedRectangleBorder() : null,
                  child: Column(
                    children: [
                      for (final (index, p) in hubs.indexed) ...[
                        if (index > 0)
                          Divider(height: 1, indent: shortcut ? 0 : 60),
                        ListTile(
                          dense: true,
                          minTileHeight: shortcut
                              ? 55
                              : q.isNotEmpty
                              ? 66
                              : null,
                          contentPadding: shortcut ? EdgeInsets.zero : null,
                          horizontalTitleGap: shortcut ? 10 : null,
                          leading: _ModeIcon(
                            shortcut
                                ? Icons.place_outlined
                                : Icons.train_outlined,
                            rail: !shortcut,
                          ),
                          title: Text(
                            p['label'],
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                          trailing: Icon(
                            shortcut ? Icons.chevron_right : Icons.north_west,
                            size: 18,
                          ),
                          onTap: () => Navigator.pop(context, p),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              const Text('地址搜尋使用裝置的地理編碼服務。定位只讀取一次，套用後會將座標用於路線規劃。'),
            ],
          ),
        ),
      ),
    );
  }
}

class _PickMap extends StatefulWidget {
  const _PickMap({super.key, required this.initial, required this.app});
  final GreenWay app;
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
  Timer? debounce;
  late Json selected = widget.initial;
  Future<String?>? pending;
  bool resolving = false;
  bool confirming = false;

  @override
  void dispose() {
    debounce?.cancel();
    super.dispose();
  }

  void settled() {
    if (!mounted || confirming) return;
    center = controller?.cameraPosition?.target ?? center;
    setState(() => moving = false);
    bool near(Json point) =>
        (center.latitude - point['lat']).abs() < .00001 &&
        (center.longitude - point['lng']).abs() < .00001;
    if (near(selected) && !resolving) return;
    debounce?.cancel();
    pending = null;
    selected = near(widget.initial)
        ? widget.initial
        : place('已選位置', center.latitude, center.longitude);
    resolving = selected['label'] == '已選位置' && inRegion(selected);
    if (resolving) debounce = Timer(const Duration(milliseconds: 800), resolve);
  }

  Future<void> resolve() async {
    debounce?.cancel();
    final lookup = pending ??= widget.app.nameAt(selected);
    final name = await lookup;
    if (!mounted || pending != lookup) return;
    setState(() {
      resolving = false;
      if (name != null) selected = {...selected, 'label': name};
    });
  }

  Future<void> confirm() async {
    if (resolving) {
      setState(() => confirming = true);
      await resolve();
    }
    if (mounted) Navigator.pop(context, selected);
  }

  @override
  Widget build(BuildContext context) {
    final valid = inRegion(selected);
    return Column(
      children: [
        Expanded(
          child: Stack(
            alignment: Alignment.center,
            children: [
              IgnorePointer(
                ignoring: confirming,
                child: MapLibreMap(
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
                    if (confirming) return;
                    debounce?.cancel();
                    if (resolving) pending = null;
                    center = camera.target;
                    if (mounted && !moving) setState(() => moving = true);
                  },
                  onCameraIdle: settled,
                ),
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
              _link(context, Uri.parse('https://maps.nlsc.gov.tw/')),
          child: const Text('圖資來源 · 內政部國土測繪中心'),
        ),
        ListTile(
          leading: const Icon(Icons.place_outlined, color: teal),
          title: Text(
            moving
                ? '拖曳或點選地圖'
                : !valid
                ? '請移回雙北周邊'
                : resolving
                ? '正在查詢地點…'
                : selected['label'],
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: IconButton(
            tooltip: '編輯地點名稱',
            icon: const Icon(Icons.edit_outlined),
            onPressed: moving || !valid || confirming
                ? null
                : () async {
                    final name = await _editPlaceName(context, selected);
                    if (!mounted || name == null) return;
                    debounce?.cancel();
                    pending = null;
                    setState(() {
                      resolving = false;
                      selected = {...selected, 'label': name};
                    });
                  },
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton.icon(
            onPressed: !moving && valid && !confirming ? confirm : null,
            icon: const Icon(Icons.check),
            label: const Text('確認此位置'),
          ),
        ),
      ],
    );
  }
}

Future<String?> _editPlaceName(BuildContext context, Json point) {
  String value = point['label'] == '已選位置' ? '' : point['label'];
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) {
      void save() {
        if (value.trim().isNotEmpty) Navigator.pop(ctx, value.trim());
      }

      return SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            16,
            0,
            16,
            MediaQuery.viewInsetsOf(ctx).bottom + 16,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _SectionBand('編輯地點名稱'),
              TextFormField(
                initialValue: value,
                autofocus: true,
                maxLength: 40,
                decoration: const InputDecoration(hintText: '例如圖書館'),
                onChanged: (v) => value = v,
                onFieldSubmitted: (_) => save(),
              ),
              FilledButton(onPressed: save, child: const Text('儲存')),
            ],
          ),
        ),
      );
    },
  );
}

Future<void> _commutePlaces(BuildContext context, _GreenWayState owner) async {
  final draft = Map<String, Json>.of(owner.shortcuts);
  final plan = await showModalBottomSheet<bool>(
    context: context,
    barrierColor: const Color(0x800d2a2f),
    clipBehavior: Clip.antiAlias,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, update) {
        final start = draft['住家'], end = draft['公司'];
        final ready = _hasRelayRoute(draft);
        final located =
            ready &&
            start != null &&
            end != null &&
            _located(start) &&
            _located(end);
        Future<void> change(String key, {bool rename = false}) async {
          final current =
              draft[key] ?? (key == '住家' ? owner.origin : owner.destination);
          if (rename) {
            final label = await _editPlaceName(ctx, current);
            if (ctx.mounted && label != null) {
              update(() => draft[key] = {...current, 'label': label});
            }
          } else {
            final place = await _pickPlace(
              ctx,
              owner,
              '設定${_endpointLabel(key)}',
              current,
            );
            if (ctx.mounted && place != null) update(() => draft[key] = place);
          }
        }

        return FractionallySizedBox(
          heightFactor: .856,
          child: Scaffold(
            appBar: AppBar(
              automaticallyImplyLeading: false,
              title: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('常用地點'),
                  Text('設定起點與終點', style: TextStyle(fontSize: 12)),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text(
                    '關閉',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ],
            ),
            body: ListView(
              padding: EdgeInsets.zero,
              children: [
                if (located)
                  SizedBox(
                    height: MediaQuery.sizeOf(ctx).height * .27,
                    child: _OfflineDiagram([
                      {
                        'mode': 'WALK',
                        'waypoints': <Json>[
                          {...start, 'name': start['label']},
                          {...end, 'name': end['label']},
                        ],
                      },
                    ], showGrid: true),
                  ),
                Card(
                  margin: const EdgeInsets.symmetric(horizontal: 14),
                  child: Column(
                    children: [
                      for (final key in ['住家', '公司']) ...[
                        if (key == '公司') const Divider(height: 1),
                        ListTile(
                          leading: _ModeIcon(
                            key == '住家'
                                ? Icons.home_outlined
                                : Icons.business_outlined,
                          ),
                          minTileHeight: 94,
                          title: Text(draft[key]?['label'] ?? '選擇地點'),
                          subtitle: Text(_endpointLabel(key)),
                          onTap: () => change(key),
                          trailing: Wrap(
                            children: [
                              if (draft[key] != null)
                                IconButton(
                                  tooltip: '編輯${_endpointLabel(key)}名稱',
                                  icon: const Icon(Icons.edit_outlined),
                                  onPressed: () => change(key, rename: true),
                                ),
                              IconButton(
                                tooltip: '變更${_endpointLabel(key)}',
                                icon: const Icon(Icons.place_outlined),
                                onPressed: () => change(key),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (located)
                  _InfoStrip(
                    '兩地直線距離約 ${Geolocator.distanceBetween(start['lat'], start['lng'], end['lat'], end['lng']).round()} 公尺 · 建立接力後查詢可用班次',
                    icon: Icons.alt_route,
                  )
                else if (!ready)
                  const _InfoStrip('請選擇不同的起點與終點。'),
                if (ready) ...[
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 14),
                    child: _SectionBand('建議的接力'),
                  ),
                  Card(
                    margin: const EdgeInsets.symmetric(horizontal: 14),
                    child: ListTile(
                      leading: const _ModeIcon(Icons.alt_route),
                      title: Text("${start?['label']} → ${end?['label']}"),
                      subtitle: Text(switch (owner.widget.prefs?.getInt(
                        'workTime',
                      )) {
                        final goal? => '目標抵達時間 ${_clockText(goal)}',
                        null => '建立後查看可用班次',
                      }),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.pop(ctx, true),
                    ),
                  ),
                ],
              ],
            ),
            bottomNavigationBar: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    OutlinedButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('儲存'),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: ready
                            ? () => Navigator.pop(ctx, true)
                            : null,
                        icon: const Icon(Icons.push_pin_outlined),
                        label: const Text('建立接力'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
  if (plan == null || !owner.mounted) return;
  for (final entry in draft.entries) {
    if (owner.shortcuts[entry.key] != entry.value) {
      owner.shortcut(entry.key, entry.value);
    }
  }
  if (plan) {
    owner.selectRelayDirection(false);
    owner.selectTab(4);
  }
}

String _endpointLabel(String key) => key == '住家' ? '常用起點' : '常用終點';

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
          leading: compact
              ? null
              : _ModeIcon(
                  name == '住家' ? Icons.home_outlined : Icons.business_outlined,
                ),
          dense: true,
          title: compact
              ? Wrap(
                  spacing: 16,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      name == '住家' ? '起點' : '終點',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Text(
                      owner.shortcuts[name]?['label'] ?? '地址、站牌或車站',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                )
              : Text(_endpointLabel(name)),
          subtitle: compact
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
              '設定${_endpointLabel(name)}',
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
                      tooltip: '編輯常用地點 · ${_endpointLabel(name)}',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => _commutePlaces(context, owner),
                    ),
                    IconButton(
                      tooltip: '前往${owner.shortcuts[name]!['label']}',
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
