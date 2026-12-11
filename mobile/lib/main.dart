import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart' as geo;
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:url_launcher/url_launcher.dart';
part 'places.dart';
part 'guidance.dart';
part 'walk.dart';
part 'ride.dart';
part 'lifts.dart';
part 'metro_data.dart';
part 'metro.dart';
part 'regional.dart';
part 'live_details.dart';
part 'commute_tools.dart';
part 'screens.dart';
part 'preview.dart';

const teal = Color(0xff007f80);
const blue = Color(0xff1d69bb);
const green = Color(0xff16834b);
typedef Json = Map<String, dynamic>;
typedef Query = Future<Json> Function(String path, Json? body);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(GreenWay(prefs: await SharedPreferences.getInstance()));
}

Future<Json> api(String path, Json? body) async {
  const base = String.fromEnvironment(
    'API_BASE',
    defaultValue: 'http://10.0.2.2:5146',
  );
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
  try {
    final uri = Uri.parse('$base/api/v1/$path');
    final req = await client.openUrl(body == null ? 'GET' : 'POST', uri);
    if (body != null) {
      req.headers.contentType = ContentType.json;
      req.add(utf8.encode(jsonEncode(body)));
    }
    final res = await req.close().timeout(const Duration(seconds: 28));
    if (res.statusCode == 400) {
      throw const FormatException('請確認時間，示範模式僅支援現在出發。');
    }
    if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}');
    return jsonDecode(await utf8.decoder.bind(res).join()) as Json;
  } finally {
    client.close(force: true);
  }
}

class GreenWay extends StatefulWidget {
  const GreenWay({
    super.key,
    this.query = api,
    this.prefs,
    this.locate = locateOnce,
    this.search = searchAddress,
  });
  final Future<Json> Function() locate;
  final Future<List<Json>> Function(String) search;
  final SharedPreferences? prefs;
  final Query query;
  @override
  State<GreenWay> createState() => _GreenWayState();
}

class _GreenWayState extends State<GreenWay> {
  final navigator = GlobalKey<NavigatorState>();
  Json? activeRide;
  bool rideVisible = false;
  @override
  void initState() {
    super.initState();
    if (Platform.isAndroid) {
      _RideState.channel.setMethodCallHandler((call) async {
        if (call.method == 'resumeRide' &&
            mounted &&
            !rideVisible &&
            activeRide != null) {
          await openRide();
        }
      });
    }
    final raw = widget.prefs?.getString('activeRide');
    if (raw == null) return;
    activeRide = decodeRide(raw, DateTime.now());
    if (activeRide == null) {
      widget.prefs?.remove('activeRide');
      if (Platform.isAndroid) {
        _RideState.channel
            .invokeMethod<bool>('cancel')
            .catchError((_) => false);
      }
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) openRide();
      });
    }
  }

  @override
  void dispose() {
    if (Platform.isAndroid) _RideState.channel.setMethodCallHandler(null);
    super.dispose();
  }

  void saveRide(Json? value) {
    final changed = (value == null) != (activeRide == null);
    activeRide = value;
    if (value == null) {
      widget.prefs?.remove('activeRide');
    } else {
      widget.prefs?.setString('activeRide', jsonEncode(value));
    }
    if (changed && mounted) setState(() {});
  }

  Future<void> openRide({List<Json>? legs, bool demo = false}) async {
    if (rideVisible) return;
    final saved = activeRide;
    if (saved == null && legs == null) return;
    rideVisible = true;
    try {
      await navigator.currentState!.push(
        MaterialPageRoute(
          builder: (_) => _Ride(
            legs: saved == null ? legs! : (saved['legs'] as List).cast<Json>(),
            demo: saved?['demo'] ?? demo,
            restored: saved,
            save: saveRide,
          ),
        ),
      );
    } finally {
      rideVisible = false;
    }
  }

  bool preview = const bool.fromEnvironment('PREVIEW_FIRST');
  Json? pendingStop;
  late final savedStops = (widget.prefs?.getStringList('stops') ?? <String>[])
      .toSet();
  void toggleStop(String key) {
    setState(() {
      if (!savedStops.add(key)) savedStops.remove(key);
    });
    widget.prefs?.setStringList('stops', savedStops.toList());
  }

  void openStop(String key) {
    pendingStop = jsonDecode(key) as Json;
    setState(() => tab = 1);
  }

  void setPreview(bool value) => setState(() => preview = value);
  late bool dark = widget.prefs?.getBool('dark') ?? false;
  late Json origin = _BoardState.hubs[widget.prefs?.getInt('from') ?? 0],
      destination = _BoardState.hubs[widget.prefs?.getInt('to') ?? 1];
  late final shortcuts = <String, Json>{
    for (final name in ['住家', '公司'])
      if (widget.prefs?.getString(name) case final String value)
        name: jsonDecode(value) as Json,
  };
  void shortcut(String name, Json? point) {
    if (point == null) {
      shortcuts.remove(name);
      widget.prefs?.remove(name);
    } else {
      shortcuts[name] = point;
      widget.prefs?.setString(name, jsonEncode(point));
    }
    setState(() {});
  }

  late int speed = widget.prefs?.getInt('speed') ?? 1;
  late final saved = (widget.prefs?.getStringList('pairs') ?? <String>[])
      .toSet();
  void plan(int a, int b) => route(_BoardState.hubs[a], _BoardState.hubs[b]);
  void route(Json a, Json b) {
    origin = a;
    destination = b;
    final i = hubIndex(a), j = hubIndex(b);
    if (i >= 0 && j >= 0) {
      widget.prefs?.setInt('from', i);
      widget.prefs?.setInt('to', j);
    }
    if (tab != 0) setState(() => tab = 0);
  }

  void togglePair(String key) {
    setState(() {
      if (!saved.add(key)) saved.remove(key);
    });
    widget.prefs?.setStringList('pairs', saved.toList());
  }

  void chooseSpeed(int value) {
    setState(() => speed = value);
    widget.prefs?.setInt('speed', value);
  }

  void changeDark(bool value) {
    setState(() => dark = value);
    widget.prefs?.setBool('dark', value);
  }

  int tab = const bool.fromEnvironment('BUS_FIRST') ? 1 : 0;
  @override
  Widget build(BuildContext context) {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: teal,
          brightness: dark ? Brightness.dark : Brightness.light,
        ).copyWith(
          primary: dark ? const Color(0xff48d1c4) : teal,
          surface: dark ? const Color(0xff142f39) : Colors.white,
        );
    return MaterialApp(
      navigatorKey: navigator,
      debugShowCheckedModeBanner: false,
      title: '雙北綠行',
      theme: ThemeData(
        colorScheme: scheme,
        scaffoldBackgroundColor: dark
            ? const Color(0xff0d2029)
            : const Color(0xfff1f7f8),
        appBarTheme: const AppBarTheme(
          backgroundColor: teal,
          foregroundColor: Colors.white,
          centerTitle: false,
        ),
      ),
      home: Scaffold(
        appBar: AppBar(
          title: const FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              children: [
                Icon(Icons.eco),
                SizedBox(width: 8),
                Text(
                  'GreenWay ',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                Text('雙北綠行', style: TextStyle(fontSize: 15)),
              ],
            ),
          ),
          actions: [
            if (activeRide != null)
              IconButton(
                tooltip: '繼續行程',
                onPressed: () => openRide(),
                icon: const Icon(Icons.directions_transit_filled),
              ),
            if (preview)
              IconButton(
                tooltip: '返回線上模式',
                onPressed: () => setPreview(false),
                icon: const Icon(Icons.cloud_sync_outlined),
              ),
            IconButton(
              tooltip: '切換深淺色',
              onPressed: () {
                setState(() => dark = !dark);
                widget.prefs?.setBool('dark', dark);
              },
              icon: Icon(dark ? Icons.light_mode : Icons.dark_mode_outlined),
            ),
          ],
        ),
        body: SafeArea(
          child: switch (tab) {
            2 => NetworkPage(plan: plan),
            3 => _CommutePage(owner: this),
            _ => _Board(
              key: ValueKey((tab, preview)),
              bus: tab == 1,
              query: preview ? previewQuery : widget.query,
              owner: this,
            ),
          },
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (i) => setState(() => tab = i),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.route_outlined),
              label: '路線規劃',
            ),
            NavigationDestination(icon: Icon(Icons.radar), label: '即時看板'),
            NavigationDestination(icon: Icon(Icons.map_outlined), label: '路網圖'),
            NavigationDestination(
              icon: Icon(Icons.person_outline),
              label: '我的通勤',
            ),
          ],
        ),
      ),
    );
  }
}

class _Board extends StatefulWidget {
  const _Board({
    super.key,
    required this.bus,
    required this.query,
    required this.owner,
  });
  final _GreenWayState owner;
  final bool bus;
  final Query query;
  @override
  State<_Board> createState() => _BoardState();
}

class _BoardState extends State<_Board> {
  static const hubs = <Json>[
    {'label': '臺北車站', 'lat': 25.0458, 'lng': 121.5173},
    {'label': '台北101／世貿', 'lat': 25.0339, 'lng': 121.5645},
    {'label': '南京復興', 'lat': 25.0519, 'lng': 121.544},
    {'label': '西門', 'lat': 25.0422, 'lng': 121.5083},
    {'label': '西盛', 'lat': 25.01924, 'lng': 121.43325},
    {'label': '臺北大學正門', 'lat': 24.94491, 'lng': 121.37388},
    {'label': '市政府', 'lat': 25.03833, 'lng': 121.56375},
    {'label': '三峽老街', 'lat': 24.935495, 'lng': 121.3741},
    {'label': '板橋車站', 'lat': 25.0145, 'lng': 121.4638},
    {'label': '南港車站', 'lat': 25.052, 'lng': 121.607},
  ];
  late Json origin = widget.owner.origin,
      destination = widget.owner.destination;
  int filter = 0;
  String timeMode = 'now', pattern = '';
  DateTime? planned;

  Widget pointPicker(bool start) {
    final current = start ? origin : destination;
    final title = start ? '選擇起點' : '選擇終點';
    return ListTile(
      leading: Icon(
        start ? Icons.trip_origin : Icons.location_on_outlined,
        color: start ? teal : blue,
      ),
      title: Text(
        current['label'],
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Tooltip(message: title, child: const Icon(Icons.search)),
      onTap: () async {
        final point = await _pickPlace(context, widget.owner, title, current);
        if (!mounted || point == null) return;
        if (start) {
          if (samePoint(point, destination)) destination = origin;
          origin = point;
        } else {
          if (samePoint(point, origin)) origin = destination;
          destination = point;
        }
        load();
      },
    );
  }

  static const stations = [
    {
      'Taipei/307': '307 · 板橋－臺北',
      'Taipei/235': '235 · 新莊－臺北',
      'NewTaipei/939': '939 · 三峽－臺北',
    },
    {
      'ALL': '目前有資料的車站',
      'BL12': '臺北車站 · 板南線',
      'R10': '臺北車站 · 淡水信義線',
      'BL07': '板橋',
      'BL11': '西門',
      'R03': '台北101／世貿',
      'G09': '古亭',
      'BL22': '南港',
    },
    {
      '1000': '臺北',
      '1020': '板橋',
      '1010': '萬華',
      '0990': '松山',
      '0980': '南港',
      '1040': '樹林',
      '0960': '汐止',
    },
  ];
  int mode = 0;
  String station = 'Taipei/307';
  final stopSearch = TextEditingController();
  String? selectedUid;
  void clearStop() {
    stopSearch.clear();
    selectedUid = null;
  }

  String get boardPath => mode == 0
      ? 'bus/$station'
      : 'rail/${mode == 1 ? 'TRTC' : 'TRA'}/$station';
  int sort = 0, direction = 0, version = 0;
  Json? data;
  String? error;
  Timer? timer;
  bool stale = false;
  @override
  void initState() {
    super.initState();
    final target = widget.owner.pendingStop;
    if (widget.bus && target != null) {
      station = target['route'];
      direction = target['direction'];
      pattern = target['pattern'];
      stopSearch.text = target['name'];
      selectedUid = target['uid'];
      widget.owner.pendingStop = null;
    }
    load();
  }

  @override
  void dispose() {
    stopSearch.dispose();
    timer?.cancel();
    super.dispose();
  }

  Future<void> load() async {
    if (!widget.bus) widget.owner.route(origin, destination);
    final id = ++version;
    timer?.cancel();
    setState(() {
      data = null;
      error = null;
      stale = false;
    });
    try {
      final result = await widget.query(
        widget.bus ? boardPath : 'journey/realtime-board',
        widget.bus
            ? null
            : {
                'origin': requestPoint(origin, '起點'),
                'destination': requestPoint(destination, '終點'),
                'maxWalkMeters': 500,
                'walkSpeedMode': [
                  'SLOW',
                  'STANDARD',
                  'FAST',
                ][widget.owner.speed],
                'modes': const [
                  ['BUS', 'METRO', 'TRA', 'LIGHT_RAIL'],
                  ['BUS'],
                  ['METRO', 'TRA', 'LIGHT_RAIL'],
                ][filter],
                if (timeMode != 'now')
                  timeMode: planned!.toUtc().toIso8601String(),
                'sortBy': ['FASTEST', 'EASIEST', 'CHEAPEST'][sort],
                'needElevator': false,
              },
      );
      if (!mounted || id != version) return;
      setState(() {
        data = result;
      });
      final received = DateTime.now();
      timer = Timer.periodic(const Duration(seconds: 5), (t) {
        if (!mounted) return;
        setState(
          () => stale =
              t.tick >= 18 ||
              DateTime.now().difference(received).inSeconds >= 90,
        );
        if (stale) t.cancel();
      });
    } on FormatException catch (e) {
      if (mounted && id == version) setState(() => error = e.message);
    } catch (_) {
      if (mounted && id == version) {
        setState(() => error = '無法取得交通資料，請確認 API 已啟動與網路連線。');
      }
    }
  }

  Future<void> pickTime(String type) async {
    if (type == 'now') {
      timeMode = 'now';
      planned = null;
      load();
      return;
    }
    final now = DateTime.now().toUtc().add(const Duration(hours: 8));
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(now.add(const Duration(hours: 1))),
    );
    if (!mounted || picked == null) return;
    var at = DateTime.utc(
      now.year,
      now.month,
      now.day,
      picked.hour,
      picked.minute,
    );
    if (!at.isAfter(now)) at = at.add(const Duration(days: 1));
    planned = at.subtract(const Duration(hours: 8));
    timeMode = type;
    load();
  }

  Widget controls() {
    final key = pairKey(origin, destination);
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: DropdownButton<int>(
                value: filter,
                isExpanded: true,
                items: const [
                  DropdownMenuItem(value: 0, child: Text('全部運具')),
                  DropdownMenuItem(value: 1, child: Text('僅公車')),
                  DropdownMenuItem(value: 2, child: Text('僅軌道')),
                ],
                onChanged: (i) {
                  filter = i ?? 0;
                  load();
                },
              ),
            ),
            IconButton(
              tooltip: '交換起訖點',
              icon: const Icon(Icons.swap_vert),
              onPressed: () {
                final previous = origin;
                origin = destination;
                destination = previous;
                load();
              },
            ),
            IconButton(
              tooltip: '收藏起訖點',
              icon: Icon(
                widget.owner.saved.contains(key)
                    ? Icons.star
                    : Icons.star_outline,
              ),
              onPressed: () => widget.owner.togglePair(key),
            ),
          ],
        ),
        if (data?['source'] != 'Demo' || planned != null)
          Align(
            alignment: Alignment.centerLeft,
            child: PopupMenuButton<String>(
              onSelected: pickTime,
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'now', child: Text('現在出發')),
                PopupMenuItem(value: 'depart', child: Text('指定出發')),
                PopupMenuItem(value: 'arrival', child: Text('最晚抵達')),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.schedule, size: 18),
                    const SizedBox(width: 6),
                    Text(
                      planned == null
                          ? '現在出發'
                          : '${taipei(planned!.toIso8601String(), date: true)} ${timeMode == 'depart' ? '出發' : '前抵達'}',
                    ),
                    const Icon(Icons.expand_more),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: 6),
      ],
    );
  }

  Widget busRow(Json row) {
    final key = jsonEncode({
      'route': station,
      'direction': direction,
      'pattern': row['pattern'] ?? '',
      'uid': row['stopUid'],
      'name': row['name'],
    });
    final saved = widget.owner.savedStops.contains(key);
    final updated = DateTime.tryParse(row['updatedAt'] ?? '');
    final expired =
        stale ||
        row['status'] == 'STALE' ||
        (updated != null && DateTime.now().difference(updated).inSeconds > 90);
    final int? eta = row['etaSeconds'];
    final text = expired
        ? '資料延遲'
        : eta == null
        ? '無預估'
        : eta < 60
        ? '將進站'
        : '${(eta / 60).ceil()} 分';
    return Card(
      elevation: 0,
      child: ListTile(
        leading: IconButton(
          tooltip: saved ? '移除站牌' : '收藏站牌',
          icon: Icon(saved ? Icons.star : Icons.star_border, color: teal),
          onPressed: () => widget.owner.toggleStop(key),
        ),
        title: Text(row['name']),
        subtitle: Text('${row['seq']} · ${row['directionHint']}'),
        trailing: Text(
          text,
          style: TextStyle(
            color: expired || eta == null ? null : green,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Widget railRow(Json row) {
    final updated = DateTime.tryParse(row['updatedAt'] ?? '');
    final expired =
        stale ||
        row['status'] == 'STALE' ||
        updated == null ||
        DateTime.now().difference(updated).inSeconds > 90;
    final int? eta = row['etaSeconds'], delay = row['delayMinutes'];
    final String platform = row['platform'] ?? '';
    final scheduled = row['scheduled'] as String?;
    String status = '無預估';
    if (expired) {
      status = '資料延遲';
    } else if (mode == 1 && eta != null) {
      status = eta < 60 ? '將進站' : '${(eta / 60).ceil()} 分';
    } else if (mode == 2 && delay != null) {
      status = delay == 0
          ? '準點'
          : delay > 0
          ? '晚 $delay 分'
          : '早 ${-delay} 分';
    }
    return Card(
      elevation: 0,
      child: ListTile(
        leading: Icon(mode == 1 ? Icons.subway : Icons.train, color: blue),
        title: Text(
          station == 'ALL'
              ? "${row['name']} · ${row['service']}"
              : row['service'],
        ),
        subtitle: Text(
          [
            '往 ${row['destination']}',
            if (scheduled != null) '表定 $scheduled',
            if (platform.isNotEmpty) '$platform 月台',
          ].join(' · '),
        ),
        trailing: Text(
          status,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: expired
                ? null
                : (delay ?? 0) > 0
                ? Colors.deepOrange
                : Theme.of(context).colorScheme.primary,
          ),
        ),
      ),
    );
  }

  Widget option(Json row) {
    final bus = row['badgeType'] == 'BUS_DIRECT';
    final catchInfo = row['catchability'];
    if (row['badgeType'] == 'MAAS') return JourneyCard(row: row, stale: stale);
    if (row['liveBoard'] == true) {
      final updated = DateTime.tryParse(catchInfo['updatedAt'] ?? '');
      final expired =
          stale ||
          (updated != null &&
              DateTime.now().difference(updated).inSeconds > 90);
      final warning =
          catchInfo['status'] == 'MISSED' || catchInfo['status'] == 'TIGHT';
      return Card(
        elevation: 0,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                row['routeTitle'],
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(
                "${row['boardingStop']['name']} → ${row['alightingStop']['name']}",
              ),
              Text(
                "搭乘 ${row['stopCount']} 站 · 兩端直線距離 ${row['boardingStop']['walkMeters']} / ${row['alightingStop']['walkMeters']} m",
              ),
              if (row['waypoints'] is List)
                TextButton.icon(
                  onPressed: () => _showDirect(
                    context,
                    row,
                    origin,
                    destination,
                    widget.owner.speed,
                    data?['source'] == 'Demo',
                  ),
                  icon: const Icon(Icons.route),
                  label: const Text('逐站詳情與步行導引'),
                ),
              const SizedBox(height: 8),
              Text(
                expired ? '資料延遲，請更新' : catchInfo['note'],
                style: TextStyle(
                  color: expired
                      ? null
                      : warning
                      ? Colors.deepOrange
                      : Theme.of(context).colorScheme.primary,
                ),
              ),
            ],
          ),
        ),
      );
    }
    final color = bus ? const Color(0xffb56808) : blue;
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(17),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(bus ? Icons.directions_bus : Icons.train, color: color),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    row['routeTitle'],
                    style: TextStyle(color: color, fontWeight: FontWeight.bold),
                  ),
                ),
                Text("NT\$ ${row['fare']['amount']} · TPASS"),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              "${row['totalDurationMinutes']} 分鐘　→　${row['estimatedArrivalTime']} 抵達",
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              "步行至 ${row['boardingStop']['name']} · ${row['boardingStop']['walkMeters']} m",
            ),
            const SizedBox(height: 6),
            Text(
              stale ? '資料延遲，請更新' : catchInfo['note'],
              style: TextStyle(
                color: Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bus = widget.bus;
    final result = data;
    var rows = (result?[bus ? 'stops' : 'candidates'] as List? ?? [])
        .cast<Json>()
        .where((r) => !bus || mode != 0 || r['direction'] == direction)
        .toList();
    final patterns = bus && mode == 0
        ? rows.map((r) => r['pattern'] as String? ?? '').toSet().toList()
        : <String>[];
    final selected = patterns.contains(pattern)
        ? pattern
        : patterns.firstOrNull;
    if (patterns.length > 1) {
      rows = rows.where((r) => r['pattern'] == selected).toList();
    }
    if (bus && mode == 0 && stopSearch.text.trim().isNotEmpty) {
      final q = stopSearch.text.trim().replaceAll('臺', '台');
      rows = rows
          .where(
            (r) => selectedUid != null
                ? r['stopUid'] == selectedUid
                : (r['name'] as String).replaceAll('臺', '台').contains(q),
          )
          .toList();
    }
    return RefreshIndicator(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  bus
                      ? '即時看板 · ${[station.split('/').last, '北捷', '臺鐵'][mode]}'
                      : '路線規劃',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
              IconButton(
                onPressed: load,
                icon: const Icon(Icons.refresh),
                tooltip: '更新',
              ),
            ],
          ),
          if (bus) ...[
            SegmentedButton<int>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 0, label: Text('公車')),
                ButtonSegment(value: 1, label: Text('捷運')),
                ButtonSegment(value: 2, label: Text('臺鐵')),
              ],
              selected: {mode},
              onSelectionChanged: (v) {
                mode = v.first;
                clearStop();
                direction = 0;
                pattern = '';
                station = stations[mode].keys.first;
                load();
              },
            ),
            DropdownButton<String>(
              value: station,
              isExpanded: true,
              items: stations[mode].entries
                  .map(
                    (e) => DropdownMenuItem(value: e.key, child: Text(e.value)),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) {
                  station = value;
                  clearStop();
                  pattern = '';
                  direction = 0;
                  load();
                }
              },
            ),
          ],
          if (!bus)
            Card(
              elevation: 0,
              child: Column(
                children: [
                  pointPicker(true),
                  const Divider(height: 1, indent: 56),
                  pointPicker(false),
                ],
              ),
            ),
          const SizedBox(height: 10),
          if (!bus) controls(),
          if (mode == 0)
            SegmentedButton<int>(
              showSelectedIcon: false,
              segments: bus
                  ? const [
                      ButtonSegment(value: 0, label: Text('去程')),
                      ButtonSegment(value: 1, label: Text('返程')),
                    ]
                  : const [
                      ButtonSegment(value: 0, label: Text('最快抵達')),
                      ButtonSegment(value: 1, label: Text('少轉乘')),
                      ButtonSegment(value: 2, label: Text('最省錢')),
                    ],
              selected: {bus ? direction : sort},
              onSelectionChanged: (v) {
                if (bus) {
                  setState(() {
                    clearStop();
                    direction = v.first;
                  });
                } else {
                  sort = v.first;
                  load();
                }
              },
            ),
          const SizedBox(height: 15),
          if (patterns.length > 1)
            DropdownButton<String>(
              value: selected,
              isExpanded: true,
              items: patterns
                  .map((v) => DropdownMenuItem(value: v, child: Text('子路線 $v')))
                  .toList(),
              onChanged: (v) => setState(() {
                clearStop();
                pattern = v ?? '';
              }),
            ),
          if (bus && mode != 2)
            FilledButton.tonalIcon(
              icon: Icon(
                mode == 0 ? Icons.map_outlined : Icons.groups_outlined,
              ),
              label: Text(mode == 0 ? '公車車輛位置' : '月臺與車廂擁擠度'),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => LiveDetailPage(
                    query: widget.query,
                    path: boardPath,
                    direction: direction,
                    pattern: patterns.length > 1 ? selected : null,
                  ),
                ),
              ),
            ),
          if (bus && mode == 0 && result != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: TextField(
                controller: stopSearch,
                onChanged: (_) => setState(() => selectedUid = null),
                decoration: InputDecoration(
                  hintText: '搜尋此方向站牌',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: stopSearch.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: '清除搜尋',
                          onPressed: () => setState(clearStop),
                          icon: const Icon(Icons.clear),
                        ),
                ),
              ),
            ),
          if (error != null) ...[
            Text(error!),
            TextButton(onPressed: load, child: const Text('重新載入')),
            if (!widget.owner.preview)
              OutlinedButton(
                onPressed: () => widget.owner.setPreview(true),
                child: const Text('離線預覽 · 使用模擬資料'),
              ),
          ] else if (result == null)
            const LinearProgressIndicator()
          else ...[
            Text(
              result['source'] == 'Demo'
                  ? '示範資料 · 僅供功能驗證'
                  : stale
                  ? '資料延遲 · 請下拉更新'
                  : result['fallback'] == true
                  ? '部分資料暫時無法更新，請稍後重試'
                  : bus
                  ? 'TDX · 到站快照，請下拉更新'
                  : 'TDX · MaaS 表定規劃與公車即時直達',
            ),
            const SizedBox(height: 10),
            if (rows.isEmpty)
              Text(
                !bus
                    ? '查無符合條件的路線，請調整地點、運具或時間。'
                    : mode == 0
                    ? stopSearch.text.trim().isEmpty
                          ? '沒有可用班次'
                          : '查無站點，請清除搜尋或切換方向。'
                    : '本站暫無即時資料，請稍後更新或切換車站。',
              ),
            for (final row in rows)
              !bus
                  ? option(row)
                  : mode == 0
                  ? busRow(row)
                  : railRow(row),
          ],
        ],
      ),
    );
  }
}
