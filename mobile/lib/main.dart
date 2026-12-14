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
part 'transit_ui.dart';
part 'network_diagram.dart';
part 'service_notices.dart';
part 'official_transit.dart';
part 'preview.dart';

const teal = Color(0xff00777f);
const blue = Color(0xff1763cf);
const green = Color(0xff17803f);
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
  late bool explainedLocation =
      widget.prefs?.getBool('explainedLocation') ?? false;
  late bool explainedNotifications =
      widget.prefs?.getBool('explainedNotifications') ?? false;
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

  Future<void> openRide({
    List<Json>? legs,
    bool demo = false,
    List<String>? modes,
  }) async {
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
            query: widget.query,
            modes:
                (saved?['modes'] as List?)?.whereType<String>().toList() ??
                modes,
            speed:
                (saved?['speed'] as String?) ??
                ['SLOW', 'STANDARD', 'FAST'][speed],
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

  void refreshCommute() => setState(() {});

  void selectTab(int index) => setState(() => tab = index);

  final recentPlaces = <(Json, Json)>[];
  int tab = const bool.fromEnvironment('BUS_FIRST') ? 1 : 4;
  @override
  Widget build(BuildContext context) {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: teal,
          brightness: dark ? Brightness.dark : Brightness.light,
        ).copyWith(
          primary: dark ? const Color(0xff45cccf) : teal,
          secondary: dark ? const Color(0xff82b2ff) : blue,
          onSurface: dark ? const Color(0xffe7f1f1) : const Color(0xff0d2a2f),
          onSurfaceVariant: dark
              ? const Color(0xffa6babd)
              : const Color(0xff48606a),
          outlineVariant: dark
              ? const Color(0xff223b3f)
              : const Color(0xffd7e3e5),
          surface: dark ? const Color(0xff0f2124) : Colors.white,
        );
    return MaterialApp(
      navigatorKey: navigator,
      debugShowCheckedModeBanner: false,
      title: '順搭 SHUNDA',
      theme: ThemeData(
        colorScheme: scheme,
        scaffoldBackgroundColor: dark
            ? const Color(0xff071315)
            : const Color(0xffecf2f3),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: scheme.surface,
          prefixIconColor: scheme.primary,
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: scheme.outlineVariant),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: scheme.primary, width: 2),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 44),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            backgroundColor: scheme.surface,
            side: BorderSide(color: scheme.outlineVariant),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        listTileTheme: ListTileThemeData(
          iconColor: scheme.primary,
          titleTextStyle: TextStyle(
            color: scheme.onSurface,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
          subtitleTextStyle: TextStyle(
            color: scheme.onSurfaceVariant,
            fontSize: 13,
          ),
        ),
        cardTheme: CardThemeData(
          color: scheme.surface,
          elevation: 0,
          shape: RoundedRectangleBorder(
            side: BorderSide(
              color: dark ? const Color(0xff223b3f) : const Color(0xffd7e3e5),
            ),
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        navigationBarTheme: NavigationBarThemeData(
          height: 66,
          backgroundColor: scheme.surface,
          indicatorColor: dark
              ? const Color(0xff0f3b3f)
              : const Color(0xffd9f0f0),
        ),
        appBarTheme: AppBarTheme(
          backgroundColor: dark ? const Color(0xff0b2428) : teal,
          foregroundColor: Colors.white,
          centerTitle: false,
        ),
      ),
      home: Scaffold(
        appBar: AppBar(
          title: tab != 4
              ? Text(['路線規劃', '即時看板', '整合路網', '我的通勤'][tab])
              : const FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    children: [
                      _RelayMark(),
                      SizedBox(width: 8),
                      Text(
                        '順搭 ',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        'SHUNDA',
                        style: TextStyle(fontSize: 12, letterSpacing: 2),
                      ),
                    ],
                  ),
                ),
          actions: [
            if (tab == 4)
              IconButton(
                tooltip: '營運快訊',
                icon: const Icon(Icons.notifications_none),
                onPressed: () => navigator.currentState!.push(
                  MaterialPageRoute(
                    builder: (_) => _ServiceNotices(owner: this),
                  ),
                ),
              ),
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
            4 => _RelayHome(owner: this),
            2 => NetworkPage(
              plan: plan,
              openOfficial: (context) => _openOfficialTransit(context, this),
              openRegionalOfficial: (context, mode, from, to) =>
                  _openOfficialTransit(
                    context,
                    this,
                    mode: mode,
                    selection: from,
                    destination: to,
                    view: _OfficialView.live,
                  ),
            ),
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
          selectedIndex: (tab + 1) % 5,
          onDestinationSelected: (i) => setState(() => tab = (i + 4) % 5),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.timeline), label: '接力'),
            NavigationDestination(
              icon: Icon(Icons.route_outlined),
              label: '規劃',
            ),
            NavigationDestination(icon: Icon(Icons.radar), label: '即時'),
            NavigationDestination(icon: Icon(Icons.map_outlined), label: '路線'),
            NavigationDestination(
              icon: Icon(Icons.person_outline),
              label: '我的',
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
    this.relay = false,
    required this.query,
    required this.owner,
  });
  final _GreenWayState owner;
  final bool bus;
  final bool relay;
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
  late Json origin = widget.relay
          ? widget.owner.shortcuts['住家']!
          : widget.owner.origin,
      destination = widget.relay
          ? widget.owner.shortcuts['公司']!
          : widget.owner.destination;
  bool showingResults = false;
  bool returningHome = false;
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
      subtitle: Text(start ? '起點' : '終點'),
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
  bool allBoards = false, favoritesOnly = false;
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
  late DateTime receivedAt;
  String? error;
  Timer? timer;
  bool stale = false;
  @override
  void initState() {
    super.initState();
    final target = widget.owner.pendingStop;
    allBoards =
        widget.bus &&
        target == null &&
        !const bool.fromEnvironment('BUS_FIRST');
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
    if (!widget.bus && !widget.relay) widget.owner.route(origin, destination);
    final id = ++version;
    timer?.cancel();
    setState(() {
      data = null;
      error = null;
      stale = false;
    });
    try {
      final result = allBoards
          ? await loadOverview()
          : await widget.query(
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
      final received = receivedAt = DateTime.now();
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

  Future<Json> loadOverview() async {
    final feeds = [
      ('bus/Taipei/307', 0, '307'),
      ('rail/TRTC/ALL', 1, '捷運'),
      ('rail/TRA/1000', 2, '臺鐵臺北'),
    ];
    final snapshots = await Future.wait(
      feeds.map((feed) async {
        try {
          final snapshot = await widget.query(feed.$1, null);
          return (
            snapshot['source'],
            [
              for (final stop
                  in (snapshot['stops'] as List? ?? []).cast<Json>())
                if (feed.$2 != 0 || stop['direction'] == 0)
                  {...stop, 'boardMode': feed.$2, 'routeLabel': feed.$3},
            ],
          );
        } catch (_) {
          return (null, <Json>[]);
        }
      }),
    );
    if (snapshots.every((s) => s.$1 == null)) {
      throw const HttpException('看板暫時無法載入');
    }
    final rows = [for (final snapshot in snapshots) ...snapshot.$2];
    rows.sort(
      (a, b) => ((a['etaSeconds'] as int?) ?? 999999).compareTo(
        (b['etaSeconds'] as int?) ?? 999999,
      ),
    );
    return {
      'source': snapshots.any((s) => s.$1 == 'Demo') ? 'Demo' : 'Tdx',
      'fallback': snapshots.any((s) => s.$1 == null),
      'stops': rows,
    };
  }

  void changeBoard(int next) {
    allBoards = next < 0;
    favoritesOnly = false;
    mode = allBoards ? 0 : next;
    clearStop();
    direction = 0;
    pattern = '';
    station = stations[mode].keys.first;
    load();
  }

  Widget overviewBoards() {
    final rows = (data?['stops'] as List? ?? []).cast<Json>();
    return RefreshIndicator(
      onRefresh: load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        children: [
          Wrap(
            spacing: 6,
            children: [
              ChoiceChip(
                label: const Text('全部'),
                selected: !favoritesOnly,
                onSelected: (_) => setState(() => favoritesOnly = false),
              ),
              for (final (i, label) in ['公車', '捷運', '臺鐵'].indexed)
                ActionChip(label: Text(label), onPressed: () => changeBoard(i)),
              ChoiceChip(
                label: const Text('收藏'),
                selected: favoritesOnly,
                onSelected: (_) => setState(() => favoritesOnly = true),
              ),
            ],
          ),
          _SectionBand(
            favoritesOnly ? '收藏站牌' : '即時到站',
            action: IconButton(
              tooltip: '更新',
              onPressed: load,
              icon: const Icon(Icons.refresh),
            ),
          ),
          if (favoritesOnly) ...[
            if (widget.owner.savedStops.isEmpty)
              const _InfoStrip('尚無收藏站牌，可在公車看板點選星號。'),
            for (final key in widget.owner.savedStops)
              _CommutePage(owner: widget.owner).stopTile(
                key,
                onOpen: () {
                  allBoards = false;
                  final target = jsonDecode(key) as Json;
                  mode = 0;
                  station = target['route'];
                  direction = target['direction'];
                  pattern = target['pattern'] ?? '';
                  stopSearch.text = target['name'];
                  selectedUid = target['uid'];
                  load();
                },
              ),
          ] else if (error != null) ...[
            _InfoStrip(error!),
            TextButton(onPressed: load, child: const Text('重新載入')),
            if (!widget.owner.preview)
              OutlinedButton(
                onPressed: () => widget.owner.setPreview(true),
                child: const Text('離線預覽 · 使用模擬資料'),
              ),
          ] else if (data == null)
            const LinearProgressIndicator()
          else ...[
            if (data?['fallback'] == true) const _InfoStrip('部分看板暫時無法載入'),
            if (rows.isEmpty) const _InfoStrip('目前沒有可用班次。'),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final (index, r) in rows.take(24).indexed) ...[
                    if (index > 0) const Divider(height: 1),
                    ListTile(
                      leading: _ModeIcon(
                        r['boardMode'] == 0
                            ? Icons.directions_bus
                            : Icons.train,
                        rail: r['boardMode'] != 0,
                      ),
                      title: Text(
                        "${r['routeLabel']} · ${r['name'] ?? r['service'] ?? '車站'}",
                      ),
                      subtitle: Text(
                        r['directionHint'] ?? "往 ${r['destination'] ?? '未提供'}",
                      ),
                      trailing: Text(
                        overviewEta(r),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.primary,
                          fontWeight: FontWeight.w800,
                          fontSize: 18,
                        ),
                      ),
                      onTap: () {
                        allBoards = false;
                        favoritesOnly = false;
                        mode = r['boardMode'];
                        clearStop();
                        direction = r['direction'] ?? 0;
                        pattern = r['pattern'] ?? '';
                        station = stations[mode].keys.first;
                        if (mode == 0) {
                          stopSearch.text = r['name'];
                          selectedUid = r['stopUid'];
                        } else if (stations[mode].containsKey(r['stationId'])) {
                          station = r['stationId'];
                        }
                        load();
                      },
                    ),
                  ],
                ],
              ),
            ),
            _InfoStrip(
              data?['source'] == 'Demo'
                  ? '示範資料 · 僅供功能驗證'
                  : '307、北捷與臺鐵臺北站 · 下拉更新',
            ),
          ],
        ],
      ),
    );
  }

  String overviewEta(Json row) {
    final updated = DateTime.tryParse(row['updatedAt'] ?? '');
    if (stale ||
        row['status'] == 'STALE' ||
        updated == null ||
        DateTime.now().difference(updated).inSeconds >= 90) {
      return '資料延遲';
    }
    if (row['boardMode'] == 2) {
      return (row['scheduled'] as String?)?.split(':').take(2).join(':') ??
          '無時刻';
    }
    final eta = row['etaSeconds'] as int?;
    return eta == null
        ? '無預估'
        : eta < 60
        ? '將進站'
        : '${(eta / 60).ceil()} 分';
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
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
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

  Future<void> chooseMode() async {
    final choice = await _chooseOption(context, '運具與偏好', [
      '全部運具',
      '僅公車',
      '僅軌道',
    ], filter);
    if (!mounted || choice == null) return;
    filter = choice;
    load();
  }

  Future<void> chooseTime() async {
    const modes = ['now', 'depart', 'arrival'];
    final choice = await _chooseOption(context, '時間設定', [
      '現在出發',
      '指定出發',
      '最晚抵達',
    ], modes.indexOf(timeMode));
    if (mounted && choice != null) await pickTime(modes[choice]);
  }

  Widget controls() {
    final key = pairKey(origin, destination);
    return Row(
      children: [
        if (data?['source'] != 'Demo' ||
            widget.owner.preview ||
            planned != null)
          Expanded(
            child: TextButton.icon(
              onPressed: chooseTime,
              icon: const Icon(Icons.schedule, size: 16),
              label: Text(planningTimeLabel),
            ),
          ),
        Expanded(
          child: TextButton.icon(
            onPressed: chooseMode,
            icon: const Icon(Icons.tune, size: 16),
            label: Text(['全部運具', '僅公車', '僅軌道'][filter]),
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
            widget.owner.saved.contains(key) ? Icons.star : Icons.star_outline,
          ),
          onPressed: () => widget.owner.togglePair(key),
        ),
      ],
    );
  }

  String get planningTimeLabel {
    final time = planned;
    if (time == null) return '現在出發';
    return "${taipei(time.toIso8601String())} ${timeMode == 'depart' ? '出發' : '前抵達'}";
  }

  void searchRoutes() {
    final recent = widget.owner.recentPlaces;
    recent.removeWhere(
      (pair) => samePoint(pair.$1, origin) && samePoint(pair.$2, destination),
    );
    recent.insert(0, (origin, destination));
    if (recent.length > 5) recent.removeLast();
    setState(() => showingResults = true);
    load();
  }

  Widget plannerForm() {
    final owner = widget.owner;
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 16),
      children: [
        Card(
          child: Column(
            children: [
              pointPicker(true),
              const Divider(height: 1, indent: 56),
              pointPicker(false),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: controls(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: searchRoutes,
          icon: const Icon(Icons.search),
          label: const Text('搜尋路線'),
        ),
        Wrap(
          spacing: 8,
          children: [
            for (final name in ['住家', '公司'])
              ActionChip(
                avatar: Icon(
                  name == '住家' ? Icons.home_outlined : Icons.work_outline,
                  size: 16,
                ),
                label: Text(name),
                onPressed: () async {
                  final point =
                      owner.shortcuts[name] ??
                      await _pickPlace(context, owner, '設定$name', destination);
                  if (!mounted || point == null) return;
                  if (owner.shortcuts[name] == null) {
                    owner.shortcut(name, point);
                  }
                  if (samePoint(point, origin)) origin = destination;
                  destination = point;
                  load();
                },
              ),
            ActionChip(
              avatar: const Icon(Icons.map_outlined, size: 16),
              label: const Text('地圖選點'),
              onPressed: () async {
                final picked = await Navigator.push<Json>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => _PickMap(initial: destination),
                  ),
                );
                if (!mounted || picked == null) return;
                if (samePoint(picked, origin)) origin = destination;
                destination = picked;
                load();
              },
            ),
          ],
        ),
        if (error != null) ...[
          _InfoStrip(error!),
          if (!owner.preview)
            OutlinedButton(
              onPressed: () => owner.setPreview(true),
              child: const Text('離線預覽 · 使用模擬資料'),
            ),
        ],
        if (owner.recentPlaces.isNotEmpty) ...[
          const _SectionBand('最近搜尋'),
          Card(
            child: Column(
              children: [
                for (final pair in owner.recentPlaces)
                  ListTile(
                    leading: const _ModeIcon(Icons.history),
                    title: Text("${pair.$1['label']} → ${pair.$2['label']}"),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      origin = pair.$1;
                      destination = pair.$2;
                      searchRoutes();
                    },
                  ),
              ],
            ),
          ),
        ],
        const _SectionBand('快速查詢'),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const _ModeIcon(Icons.nights_stay_outlined),
                title: const Text('末班車返家'),
                subtitle: const Text('查看離線時刻表與末班車倒數'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => CommuteTools(
                      prefs: owner.widget.prefs,
                      section: CommuteSection.schedule,
                    ),
                  ),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const _ModeIcon(Icons.confirmation_number_outlined),
                title: const Text('官方班表與票價'),
                subtitle: const Text('公車、捷運、輕軌與臺鐵'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _openOfficialTransit(context, owner),
              ),
            ],
          ),
        ),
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
            fontWeight: FontWeight.w800,
            fontSize: 19,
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
        leading: _ModeIcon(mode == 1 ? Icons.subway : Icons.train, rail: true),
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
    if (row['badgeType'] == 'MAAS') {
      return JourneyCard(
        row: row,
        stale: stale,
        modes: const [
          ['BUS', 'METRO', 'TRA', 'LIGHT_RAIL'],
          ['BUS'],
          ['METRO', 'TRA', 'LIGHT_RAIL'],
        ][filter],
        pin: () {
          final key = pairKey(origin, destination);
          if (!widget.owner.saved.contains(key)) widget.owner.togglePair(key);
        },
        changeService: data?['source'] == 'Demo' && !widget.owner.preview
            ? null
            : (later) {
                final proposed = DateTime.parse(
                  row['departure'],
                ).toUtc().add(Duration(minutes: later ? 10 : -10));
                final now = DateTime.now().toUtc();
                planned = proposed.isBefore(now) ? now : proposed;
                timeMode = 'depart';
                load();
              },
      );
    }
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
    if (widget.bus && allBoards) return overviewBoards();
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
    if (widget.relay) {
      final first = rows.firstOrNull;
      final arrival = first?['arrival'];
      return RefreshIndicator(
        onRefresh: load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            Container(
              color: Theme.of(context).appBarTheme.backgroundColor,
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 44),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final (value, name) in [(false, '上班'), (true, '回家')])
                        ChoiceChip(
                          label: Text(name),
                          selected: value == returningHome,
                          onSelected: (_) {
                            if (value == returningHome) return;
                            returningHome = value;
                            final previous = origin;
                            origin = destination;
                            destination = previous;
                            load();
                          },
                        ),
                    ],
                  ),
                  Text(
                    "${origin['label']} → ${destination['label']}",
                    style: const TextStyle(color: Colors.white),
                  ),
                  Text(
                    arrival is String
                        ? '預計 ${taipei(arrival)} ${returningHome ? '到家' : '到公司'}'
                        : '我的通勤接力',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 26,
                    ),
                  ),
                  if (result != null)
                    Text(
                      result['source'] == 'Demo'
                          ? '示範資料 · 僅供功能驗證'
                          : stale
                          ? '資料延遲 · 請下拉更新'
                          : '通勤路線 · 下拉更新',
                      style: const TextStyle(color: Colors.white),
                    ),
                ],
              ),
            ),
            Transform.translate(
              offset: const Offset(0, -26),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (error != null)
                      Card(
                        child: ListTile(
                          title: Text(error!),
                          trailing: IconButton(
                            tooltip: '重新載入',
                            onPressed: load,
                            icon: const Icon(Icons.refresh),
                          ),
                        ),
                      )
                    else if (result == null)
                      const LinearProgressIndicator()
                    else if (first == null)
                      _StatePanel(
                        icon: Icons.alt_route,
                        title: '查無符合條件的路線',
                        detail: '可以調整起訖點、時間或運具再搜尋。',
                        action: FilledButton.tonal(
                          onPressed: () =>
                              widget.owner.route(origin, destination),
                          child: const Text('調整搜尋條件'),
                        ),
                      )
                    else if (first['badgeType'] == 'MAAS') ...[
                      Card(
                        child: Column(
                          children: [
                            ListTile(
                              leading: const _ModeIcon(Icons.timeline),
                              title: Text(first['routeTitle']),
                              subtitle: Text(
                                "全程 ${first['totalDurationMinutes']} 分 · 步行 ${first['walkMeters']} m",
                              ),
                            ),
                            const Divider(height: 1),
                            for (final leg
                                in (first['legs'] as List).cast<Json>().where(
                                  _rideLeg,
                                ))
                              ListTile(
                                leading: _ModeIcon(
                                  leg['mode'] == 'BUS'
                                      ? Icons.directions_bus
                                      : Icons.train,
                                  rail: leg['mode'] != 'BUS',
                                ),
                                title: Text(leg['name']),
                                subtitle: Text("${leg['from']} → ${leg['to']}"),
                                trailing: Text(taipei(leg['depart'])),
                              ),
                            Padding(
                              padding: const EdgeInsets.all(12),
                              child: FilledButton.icon(
                                icon: const Icon(Icons.navigation_outlined),
                                label: const Text('開始導引'),
                                onPressed: () => widget.owner.openRide(
                                  legs: (first['legs'] as List).cast<Json>(),
                                  demo: first['demo'] == true,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else
                      option(first),
                    FilledButton.icon(
                      icon: const Icon(Icons.swap_vert),
                      label: const Text('查看其他班次'),
                      onPressed: () => widget.owner.route(origin, destination),
                    ),
                    for (final key in widget.owner.saved)
                      _savedPair(widget.owner, key),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }
    if (!bus && !showingResults) return plannerForm();
    return PopScope(
      canPop: bus || !showingResults,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !bus) setState(() => showingResults = false);
      },
      child: RefreshIndicator(
        onRefresh: load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            if (bus) ...[
              Row(
                children: [
                  Expanded(
                    child: SegmentedButton<int>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: -1, label: Text('全部')),
                        ButtonSegment(value: 0, label: Text('公車')),
                        ButtonSegment(value: 1, label: Text('捷運')),
                        ButtonSegment(value: 2, label: Text('臺鐵')),
                      ],
                      selected: {mode},
                      onSelectionChanged: (v) => changeBoard(v.first),
                    ),
                  ),
                  IconButton(
                    tooltip: '更新',
                    onPressed: load,
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
              DropdownButton<String>(
                value: station,
                isExpanded: true,
                items: stations[mode].entries
                    .map(
                      (e) =>
                          DropdownMenuItem(value: e.key, child: Text(e.value)),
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
            if (!bus) ...[
              Row(
                children: [
                  IconButton(
                    tooltip: '修改搜尋條件',
                    icon: const Icon(Icons.arrow_back),
                    onPressed: () => setState(() => showingResults = false),
                  ),
                  Expanded(
                    child: Text(
                      "${origin['label']} → ${destination['label']}",
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: '收藏起訖點',
                    icon: Icon(
                      widget.owner.saved.contains(pairKey(origin, destination))
                          ? Icons.star
                          : Icons.star_outline,
                    ),
                    onPressed: () =>
                        widget.owner.togglePair(pairKey(origin, destination)),
                  ),
                  IconButton(
                    tooltip: '更新',
                    onPressed: load,
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                children: [
                  if (result?['source'] != 'Demo' ||
                      widget.owner.preview ||
                      planned != null)
                    ActionChip(
                      avatar: const Icon(Icons.schedule, size: 16),
                      label: Text(planningTimeLabel),
                      onPressed: chooseTime,
                    ),
                  ActionChip(
                    avatar: const Icon(Icons.tune, size: 16),
                    label: Text(['全部運具', '僅公車', '僅軌道'][filter]),
                    onPressed: chooseMode,
                  ),
                ],
              ),
            ],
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
                    .map(
                      (v) => DropdownMenuItem(value: v, child: Text('子路線 $v')),
                    )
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
            if (bus && mode != 0 && result != null)
              OutlinedButton.icon(
                icon: const Icon(Icons.schedule),
                label: Text(mode == 1 ? '月臺發車時刻表' : '臺鐵班次時刻'),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => _DepartureList(
                      title: stations[mode][station]!,
                      rows: rows,
                      demo: result['source'] == 'Demo',
                      metro: mode == 1,
                      receivedAt: receivedAt,
                    ),
                  ),
                ),
              ),
            if (bus && !widget.owner.preview && (mode != 1 || station != 'ALL'))
              OutlinedButton.icon(
                icon: const Icon(Icons.event_note),
                label: const Text('官方全日班表與票價'),
                onPressed: () => _openOfficialTransit(
                  context,
                  widget.owner,
                  mode: mode,
                  selection: station,
                ),
              ),
            if (bus && mode == 0 && result != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: TextField(
                  controller: stopSearch,
                  onChanged: (_) => setState(() => selectedUid = null),
                  decoration: InputDecoration(
                    labelText: '搜尋此方向站牌',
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
              _InfoStrip(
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
              if (rows.isEmpty && !bus)
                _StatePanel(
                  icon: Icons.alt_route,
                  title: '查無符合條件的路線',
                  detail: '可以調整起訖點、時間或運具再搜尋。',
                  action: FilledButton.tonal(
                    onPressed: () => setState(() => showingResults = false),
                    child: const Text('調整搜尋條件'),
                  ),
                )
              else if (rows.isEmpty &&
                  mode == 0 &&
                  stopSearch.text.trim().isNotEmpty)
                _StatePanel(
                  icon: Icons.search_off,
                  title: '查無站點',
                  detail: '請清除搜尋或切換方向。',
                  action: FilledButton.tonal(
                    onPressed: () => setState(clearStop),
                    child: const Text('清除搜尋'),
                  ),
                )
              else if (rows.isEmpty)
                _InfoStrip(mode == 0 ? '沒有可用班次' : '本站暫無即時資料，請稍後更新或切換車站。'),
              for (final row in rows)
                !bus
                    ? option(row)
                    : mode == 0
                    ? busRow(row)
                    : railRow(row),
            ],
          ],
        ),
      ),
    );
  }
}
