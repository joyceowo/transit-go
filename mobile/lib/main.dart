import 'dart:async';
import 'package:flutter/cupertino.dart'
    show CupertinoTimerPicker, CupertinoTimerPickerMode;
import 'dart:convert';
import 'dart:io';
import 'dart:math' show pi;
import 'dart:ui' show FrameTiming;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kDebugMode;
import 'package:flutter/services.dart';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart' as geo;
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:url_launcher/url_launcher.dart';
part 'places.dart';
part 'guidance.dart';
part 'route_guide.dart';
part 'guide_diagram.dart';
part 'offline_diagram.dart';
part 'walk.dart';
part 'ride.dart';
part 'lifts.dart';
part 'lift_levels.dart';
part 'regional_access.dart';
part 'metro_data.dart';
part 'metro_exits.dart';
part 'journey_preferences.dart';
part 'metro.dart';
part 'regional.dart';
part 'live_details.dart';
part 'station_timetable.dart';
part 'commute_tools.dart';
part 'screens.dart';
part 'stop_search.dart';
part 'rail_atlas.dart';
part 'rail_layout.dart';
part 'privacy.dart';
part 'transit_ui.dart';
part 'network_diagram.dart';
part 'rail_map.dart';
part 'service_notices.dart';
part 'official_transit.dart';
part 'downloads.dart';
part 'transit_directory.dart';
part 'preview.dart';
part 'transit_data.dart';
part 'replay_catalog.dart';
part 'debug_panel.dart';
part 'relay_home.dart';
part 'journey_ui.dart';
part 'journey_detail.dart';
part 'journey_options.dart';
part 'journey_live.dart';
part 'journey_pin.dart';
part 'trip_actions.dart';
part 'relay_departures.dart';

const teal = Color(0xff00777f);
const blue = Color(0xff1763cf);
const green = Color(0xff17803f);
typedef Json = Map<String, dynamic>;
typedef Query = Future<Json> Function(String path, Json? body);

Future<void> main(List<String> args) async {
  final elapsed = Stopwatch()..start();
  if (Platform.isAndroid) debugPrint('TransitStartup main');
  WidgetsFlutterBinding.ensureInitialized();
  final bindingMs = elapsed.elapsedMilliseconds;
  if (Platform.isAndroid) {
    void firstFrame(List<FrameTiming> frames) {
      if (frames.isEmpty) return;
      WidgetsBinding.instance.removeTimingsCallback(firstFrame);
      final frame = frames.first;
      debugPrint(
        'TransitStartup frame buildUs=${frame.buildDuration.inMicroseconds} rasterUs=${frame.rasterDuration.inMicroseconds} totalUs=${frame.totalSpan.inMicroseconds}',
      );
    }

    WidgetsBinding.instance.addTimingsCallback(firstFrame);
  }
  if (!liveEnabled && transitData.mode == DataMode.replay) {
    try {
      final spec = await transitData.load();
      replayClock = ReplayClock(
        DateTime.parse(spec['start'] ?? '2026-12-17T08:00:00+08:00'),
      );
    } on FormatException catch (error) {
      runApp(
        MaterialApp(
          home: Scaffold(body: Center(child: Text(error.message))),
        ),
      );
      return;
    }
  }
  if (!liveEnabled && const bool.fromEnvironment('STANDBY_AUDIT')) {
    Timer.periodic(const Duration(minutes: 1), (_) {
      debugPrint(
        'StandbyAudit ${transitData.mode.name} ${jsonEncode(transitAudit.report)}',
      );
    });
  }
  final prefs = SharedPreferences.getInstance();
  if (Platform.isAndroid && args.contains('emptyPreferences')) {
    // The native store is known to be empty. Build the real default home
    // while the write-capable preferences instance is being connected.
    debugPrint(
      'TransitStartup runApp fresh bindingMs=$bindingMs elapsedMs=${elapsed.elapsedMilliseconds}',
    );
    runApp(
      RootRestorationScope(
        restorationId: 'greenway',
        child: FirstLaunch(preferences: prefs),
      ),
    );
    return;
  }
  // Normal launches cannot have an initial widget selection. Native code
  // queues later taps until the first Flutter frame installs the handler.
  final stop =
      (Platform.isAndroid || _iosRide) && !args.contains('restorePreferences')
      ? await _RideState.channel.invokeMethod<String>('initialStop')
      : null;
  final stopMs = elapsed.elapsedMilliseconds;
  final settings = await prefs;
  if (Platform.isAndroid) {
    debugPrint(
      'TransitStartup runApp bindingMs=$bindingMs stopMs=$stopMs elapsedMs=${elapsed.elapsedMilliseconds}',
    );
  }
  runApp(
    RootRestorationScope(
      restorationId: 'greenway',
      child: GreenWay(prefs: settings, initialStop: stop),
    ),
  );
}

class FirstLaunch extends StatelessWidget {
  const FirstLaunch({super.key, required this.preferences});
  final Future<SharedPreferences> preferences;

  @override
  Widget build(BuildContext context) => FutureBuilder<SharedPreferences>(
    future: preferences,
    builder: (context, snapshot) => GreenWay(prefs: snapshot.data),
  );
}

Json checkOnlineResponse(Json result) {
  final rows = result['candidates'];
  if (result['source'] == 'Demo' ||
      result['demo'] == true ||
      (rows is List && rows.whereType<Json>().any((r) => r['demo'] == true))) {
    throw const FormatException('伺服器回傳測試資料，請確認已啟用 TDX。');
  }
  if (rows is List &&
      rows.isEmpty &&
      result['fallback'] == true &&
      (result['excluded'] as Map?)?.isNotEmpty != true) {
    throw FormatException(switch (result['maasStatus']) {
      'AUTH_FAILED' => '交通服務的 TDX 驗證失敗，請聯絡服務管理員檢查憑證。',
      'RATE_LIMITED' => '行程查詢次數已達上限，請稍後再試。',
      'ACCESSIBILITY_UNVERIFIED' => '目前無法確認全程無障礙動線。',
      _ => '暫時無法取得完整行程資料，請稍後重試。',
    });
  }
  return result;
}

bool get _iosRide => defaultTargetPlatform == TargetPlatform.iOS;

final _apiBase =
    const String.fromEnvironment('API_BASE', defaultValue: '').isEmpty
    ? (_iosRide ? 'http://localhost:5146' : 'http://10.0.2.2:5146')
    : const String.fromEnvironment('API_BASE');

class _QuotaDelay extends FormatException {
  const _QuotaDelay(this.seconds) : super('查詢次數已達上限，請稍後再試。');
  final int seconds;
}

String? _busServiceLabel(Object? status) => switch (status) {
  'NOT_DEPARTED' => '尚未發車',
  'SKIPPED' => '交管不停靠',
  'SERVICE_ENDED' => '末班車已過',
  'NO_SERVICE' => '今日未營運',
  _ => null,
};

Future<Json> _liveApi(String path, Json? body) async {
  transitAudit.beforeNetwork(path);
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
  try {
    final uri = Uri.parse('$_apiBase/api/v1/$path');
    final req = await client.openUrl(body == null ? 'GET' : 'POST', uri);
    req.followRedirects = false;
    if (body != null) {
      req.headers.contentType = ContentType.json;
      req.add(utf8.encode(jsonEncode(body)));
    }
    final res = await req.close().timeout(const Duration(seconds: 28));
    if (res.statusCode == 400) {
      throw const FormatException('查詢條件無效，請確認站點與時間。');
    }
    if (res.statusCode == 429) {
      throw _QuotaDelay(
        int.tryParse(res.headers.value('retry-after') ?? '') ?? 60,
      );
    }
    if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}');
    return checkOnlineResponse(
      jsonDecode(await utf8.decoder.bind(res).join()) as Json,
    );
  } finally {
    client.close(force: true);
  }
}

class GreenWay extends StatefulWidget {
  const GreenWay({
    super.key,
    this.query = api,
    this.previewFirst = false,
    this.prefs,
    this.initialStop,
    this.locate = locateOnce,
    this.search = searchAddress,
    this.reverse = reverseAddress,
    this.latestDepartureFromLocation,
  });
  // Optional last departure from the user's location, not a train's station time.
  final TimeOfDay? latestDepartureFromLocation;
  final Future<Json> Function() locate;
  final Future<String?> Function(double, double) reverse;
  final Future<List<Json>> Function(String) search;
  final SharedPreferences? prefs;
  final String? initialStop;
  final Query query;
  final bool previewFirst;
  @override
  State<GreenWay> createState() => _GreenWayState();
}

class _GreenWayState extends State<GreenWay> with RestorationMixin {
  // Android activity state only. Do not add unsaved locations to preferences.
  final _draft = RestorableStringN(null);
  @override
  String get restorationId => 'planner';
  @override
  void restoreState(RestorationBucket? oldBucket, bool initialRestore) {
    registerForRestoration(_draft, 'endpoints');
    final raw = _draft.value;
    if (raw == null) return;
    if (widget.initialStop != null || activeRide != null || stopRevision != 0) {
      _draft.value = null;
      return;
    }
    try {
      final points = readPair(raw);
      if (points.length == 2 &&
          points.every(
            (p) => p['label'] is String && _located(p) && inRegion(p),
          )) {
        origin = points.first;
        destination = points.last;
        tab = 0;
        return;
      }
    } catch (_) {
      // Ignore obsolete activity state.
    }
    _draft.value = null;
  }

  final networkKey = GlobalKey<_NetworkPageState>();
  final navigator = GlobalKey<NavigatorState>();
  Json? activeRide;
  bool rideVisible = false;
  late bool preferLifts = widget.prefs?.getBool('preferLifts') ?? false;
  late String journeySort = widget.prefs?.getString('journeySort') ?? 'FASTEST';
  late bool explainedLocation =
      widget.prefs?.getBool('explainedLocation') ?? false;
  late bool explainedNotifications =
      widget.prefs?.getBool('explainedNotifications') ?? false;
  @override
  void initState() {
    super.initState();
    if ((widget.query == api ? transitData.scenario : null)
        case final Json spec) {
      relayReturningHome = spec['home'] == true;
      if (spec['fresh'] == true) {
        shortcuts.clear();
      } else if (shortcuts.isEmpty) {
        shortcuts.addAll({
          '住家': _BoardState.hubs[0],
          '公司': _BoardState.hubs[1],
        });
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) restorePlaceNames();
    });
    if (widget.initialStop case final String key) {
      pendingStop = jsonDecode(key) as Json;
      _tab = 1;
    }
    if (Platform.isAndroid || _iosRide) {
      _RideState.channel.setMethodCallHandler((call) async {
        if (call.method == 'openStop' && mounted) {
          navigator.currentState?.popUntil((route) => route.isFirst);
          if (preview) leavePreview();
          openStop(call.arguments as String);
        }
        if (call.method == 'resumeRide' &&
            mounted &&
            !rideVisible &&
            activeRide != null) {
          await openRide();
        }
      });
    }
    if (_iosRide) {
      unawaited(_RideState.channel.invokeMethod<void>('ready'));
    }
    final raw = widget.prefs?.getString('activeRide');
    if (raw == null) return;
    activeRide = decodeRide(raw, appNow());
    if (!preview &&
        widget.query != previewQuery &&
        activeRide?['demo'] == true) {
      activeRide = null;
    }
    if (activeRide == null) {
      if (Platform.isAndroid) unawaited(_nativeJourney('relayWidget'));
      widget.prefs?.remove('activeRide');
      if (Platform.isAndroid || _iosRide) {
        _RideState.channel
            .invokeMethod<bool>('cancel')
            .catchError((_) => false);
      }
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.initialStop == null && stopRevision == 0) {
          openRide();
        }
      });
    }
  }

  @override
  void dispose() {
    _draft.dispose();
    if (Platform.isAndroid || _iosRide) {
      _RideState.channel.setMethodCallHandler(null);
    }
    super.dispose();
  }

  void saveRide(Json? value) {
    final changed = (value == null) != (activeRide == null);
    activeRide = value;
    if (Platform.isAndroid) {
      unawaited(_nativeJourney("relayWidget", rideWidgetSnapshot(value)));
    }
    if (value == null) {
      widget.prefs?.remove('activeRide');
    } else {
      widget.prefs?.setString('activeRide', jsonEncode(value));
    }
    if (changed && mounted) setState(() {});
  }

  Future<void> openRide({
    String? tripKey,
    DateTime? goal,
    Json? reminders,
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
            tripKey: saved == null ? tripKey : saved["tripKey"],
            goal: saved == null ? goal : _time(saved["goal"]),
            legs: saved == null ? legs! : (saved['legs'] as List).cast<Json>(),
            demo: saved?['demo'] ?? demo,
            restored: saved,
            reminders:
                saved?['reminders'] ??
                reminders ??
                (saved == null &&
                        (widget.prefs?.containsKey('defaultStopReminder') ==
                                true ||
                            widget.prefs?.containsKey(
                                  'defaultMissedReminder',
                                ) ==
                                true)
                    ? <String, dynamic>{
                        'stop':
                            widget.prefs!.getBool('defaultStopReminder') ??
                            true,
                        'missed': widget.prefs!.getBool(
                          'defaultMissedReminder',
                        ),
                      }
                    : null),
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

  late bool preview = widget.previewFirst;
  late final TransitDirectories directories = TransitDirectories(
    widget.query,
    widget.prefs,
  );
  Json? pendingStop;
  late final savedStops = (widget.prefs?.getStringList('stops') ?? <String>[])
      .toSet();
  void toggleStop(String key, {Json? board}) {
    setState(() {
      if (!savedStops.add(key)) savedStops.remove(key);
    });
    final prefs = widget.prefs;
    if (prefs == null) return;
    prefs.setStringList('stops', savedStops.toList());
    final stop = jsonDecode(key) as Json;
    final sequence = _sequenceKey(stop);
    if (savedStops.contains(key)) {
      if (!preview && board != null) {
        unawaited(saveStopSequence(prefs, stop, board));
      }
    } else if (!savedStops.any(
      (raw) => _sequenceKey(jsonDecode(raw)) == sequence,
    )) {
      prefs.remove(sequence);
    }
  }

  int stopRevision = 0;
  void openStop(String key) {
    stopRevision++;
    pendingStop = jsonDecode(key) as Json;
    setState(() => tab = 1);
  }

  void openBusRoute(Json route) {
    pendingStop = {
      ...route,
      'route': route['id'],
      'label': _directoryLabel(route),
      'name': route['stopName'] ?? '',
    };
    setState(() => tab = 1);
  }

  void leavePreview() {
    if (activeRide?['demo'] == true) saveRide(null);
    setState(() => preview = false);
  }

  late bool dark = widget.prefs?.getBool('dark') ?? false;
  late Json origin = _BoardState.hubs[widget.prefs?.getInt('from') ?? 0],
      destination = _BoardState.hubs[widget.prefs?.getInt('to') ?? 1];
  late final shortcuts = <String, Json>{
    for (final name in ['住家', '公司'])
      if (widget.prefs?.getString(name) case final String value)
        name: jsonDecode(value) as Json,
  };
  void shortcut(String name, Json? point) {
    final old = shortcuts[name];
    if (old != null && point != null && samePoint(old, point)) {
      renameSavedPlace(old, point);
    }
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
    _draft.value = pairKey(a, b);
    final i = hubIndex(a), j = hubIndex(b);
    if (i >= 0 && j >= 0) {
      widget.prefs?.setInt('from', i);
      widget.prefs?.setInt('to', j);
    }
    if (tab != 0) setState(() => tab = 0);
  }

  late final pins = <String, Json>{
    for (final value
        in widget.prefs?.getStringList('journeyPins') ?? <String>[])
      if (jsonDecode(value) case final Json pin) pin['key'] as String: pin,
  };
  void togglePair(String key) {
    setState(() {
      if (!saved.add(key)) {
        saved.remove(key);
        removePin(key);
      }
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

  Future<void> openReplayPanel() async {
    final result =
        await showModalBottomSheet<(String, ReplayNetwork, ReplayClock)>(
          context: navigator.currentState!.overlay!.context,
          isScrollControlled: true,
          builder: (_) => const _ReplayPanel(),
        );
    if (result == null || !mounted) return;
    final (id, network, clock) = result;
    final next = TransitData(DataMode.replay, id);
    final spec = await next.load();
    if (!mounted) return;
    setState(() {
      replayNetwork = network;
      replayClock = clock;
      transitData = next;
      relayReturningHome = spec['home'] == true;
      shortcuts.clear();
      if (spec['fresh'] != true) {
        shortcuts.addAll({
          '住家': _BoardState.hubs[0],
          '公司': _BoardState.hubs[1],
        });
      }
      tab = 4;
    });
  }

  void refreshCommute() => setState(() {});

  void selectTab(int index) => setState(() => tab = index);
  void selectRelayDirection(bool home) =>
      setState(() => relayReturningHome = home);

  final recentPlaces = <(Json, Json, DateTime, String)>[];
  int _tab = const bool.fromEnvironment('BUS_FIRST') ? 1 : 4;
  bool plannerResults = false;
  void setPlannerResults(bool value) => setState(() => plannerResults = value);
  int get tab => _tab;
  set tab(int value) {
    _tab = value;
    if (value != 0) {
      plannerResults = false;
      _draft.value = null;
    }
  }

  bool relayReturningHome = false;
  // Reuse the theme when the preferences future completes or tabs change.
  late final _lightTheme = _makeTheme(false);
  late final _darkTheme = _makeTheme(true);

  static ThemeData _makeTheme(bool dark) {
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
          surfaceContainerLow: dark
              ? const Color(0xff0d2c30)
              : const Color(0xffeef8f8),
          surfaceContainerHighest: dark
              ? const Color(0xff13292d)
              : const Color(0xffeff4f4),
          secondaryContainer: dark
              ? const Color(0xff0f3b3f)
              : const Color(0xffd9f0f0),
          onSecondaryContainer: dark
              ? const Color(0xff86dee0)
              : const Color(0xff00585f),
          error: dark ? const Color(0xffff948b) : const Color(0xffbe302a),
          errorContainer: dark
              ? const Color(0xff401e1b)
              : const Color(0xfffce7e5),
          onErrorContainer: dark
              ? const Color(0xffff948b)
              : const Color(0xffbe302a),
          outline: dark ? const Color(0xff5f7a7f) : const Color(0xff7c9296),
        );
    final platformFont = Typography.material2021(
      platform: defaultTargetPlatform,
    ).black.bodyMedium?.fontFamily;
    return ThemeData(
      colorScheme: scheme,
      switchTheme: SwitchThemeData(
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.disabled) ? null : Colors.transparent,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? null
              : states.contains(WidgetState.selected)
              ? scheme.primary
              : (dark ? const Color(0xff476064) : const Color(0xff849da3)),
        ),
        thumbColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.disabled) ? null : Colors.white,
        ),
      ),

      scaffoldBackgroundColor: dark
          ? const Color(0xff071315)
          : const Color(0xffeff4f4),
      bottomSheetTheme: BottomSheetThemeData(
        modalBarrierColor: dark ? Colors.black54 : const Color(0x550d2a2f),
        backgroundColor: scheme.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
      ),

      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          side: const WidgetStatePropertyAll(BorderSide.none),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? scheme.primary
                : scheme.surface,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? scheme.onPrimary
                : scheme.onSurfaceVariant,
          ),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(
              fontFamily: 'Roboto',
              fontWeight: FontWeight.w700,
              fontSize: 14,
            ),
          ),
        ),
      ),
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
          fontFamily: platformFont,
          color: scheme.onSurface,
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
        subtitleTextStyle: TextStyle(
          fontFamily: platformFont,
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
        titleSpacing: 12,
        titleTextStyle: TextStyle(
          fontFamily: platformFont,
          color: Colors.white,
          fontSize: 18,
          letterSpacing: .54,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  final relayAnchor = GlobalKey();
  _BoardState? get relayBoard =>
      relayAnchor.currentContext?.findAncestorStateOfType<_BoardState>();
  Future<void> toggleHomeLocation() async {
    await relayBoard?.toggleRelayOrigin();
    if (mounted && relayFront) setState(() {});
  }

  bool get relayFront => tab == 4 && _hasRelayRoute(shortcuts);
  bool get plannerFront => tab == 0 && !plannerResults;
  @override
  Widget build(BuildContext context) {
    final homePoint = shortcuts[relayReturningHome ? '公司' : '住家'];
    final home = relayFront;
    final located = home && relayBoard?.locatedRelay == true;
    AppBar header() => AppBar(
      toolbarHeight: tab == 2 || tab == 3 || tab == 1
          ? _v11ToolbarHeight(context)
          : home
          ? 70
          : null,
      shape: tab == 4 && !home
          ? const Border(bottom: BorderSide(color: Colors.white24))
          : null,
      scrolledUnderElevation: tab == 4 ? 0 : null,
      titleSpacing: tab == 2
          ? 18
          : tab == 4
          ? home
                ? 14
                : 16
          : null,
      actionsPadding: home
          ? const EdgeInsets.only(top: 22, right: 2)
          : tab == 2
          ? const EdgeInsets.only(top: 22)
          : null,
      title: tab == 2
          ? InkWell(
              onTap: () => networkKey.currentState?.tools(),
              child: const Padding(
                padding: EdgeInsets.only(top: 22),
                child: Text('路線'),
              ),
            )
          : tab != 4
          ? Text(['路線規劃', '即時看板', '路線', '我的'][tab])
          : FittedBox(
              fit: BoxFit.scaleDown,
              child: Padding(
                padding: EdgeInsets.only(top: home ? 22 : 0),
                child: _RelayBrand(
                  configured: _hasRelayRoute(shortcuts),
                  located: located,
                  location: located
                      ? '目前位置'
                      : (home && homePoint != null
                                ? homePoint['district']
                                : null) ??
                            homePoint?['label'],
                  onLocate: home ? toggleHomeLocation : null,
                ),
              ),
            ),
      actions: [
        if (kDebugMode &&
            !liveEnabled &&
            widget.query == api &&
            transitData.scenario != null)
          IconButton(
            tooltip: '離線測試面板',
            onPressed: openReplayPanel,
            icon: const Icon(Icons.science_outlined),
          ),
        if (tab == 1 && !preview)
          Builder(
            builder: (ctx) => IconButton(
              tooltip: '搜尋站點',
              icon: const Icon(Icons.search),
              onPressed: () async {
                final stop = await _showStopSearch(
                  ctx,
                  directories.query,
                  owner: this,
                  nearby:
                      (ctx
                                      .findAncestorStateOfType<_BoardState>()
                                      ?.data?['stops']
                                  as List? ??
                              [])
                          .cast<Json>(),
                  openNetwork: () => selectTab(2),
                );
                if (mounted && stop != null) {
                  if ((stop['boardMode'] ?? 0) != 0) {
                    openStop(
                      jsonEncode({
                        'route': stop['id'],
                        'mode': stop['boardMode'],
                        'label': stop['stopName'],
                      }),
                    );
                  } else {
                    stopRevision++;
                    openBusRoute(stop);
                  }
                }
              },
            ),
          ),
        if (tab == 4 && !_hasRelayRoute(shortcuts))
          IconButton(
            tooltip: '什麼是接力？',
            icon: const Icon(Icons.info_outline),
            onPressed: () => _relayHelp(navigator.currentContext!),
          ),
        if (tab == 4)
          IconButton(
            tooltip: '搜尋路線',
            icon: home
                ? const Padding(
                    padding: EdgeInsets.only(left: 9, top: 2),
                    child: Icon(Icons.search, size: 22),
                  )
                : const Icon(Icons.search),
            constraints: home
                ? const BoxConstraints.tightFor(width: 44, height: 44)
                : null,
            onPressed: () => selectTab(0),
          ),
        if (tab == 4)
          IconButton(
            tooltip: '營運快訊',
            constraints: home
                ? const BoxConstraints.tightFor(width: 44, height: 44)
                : null,
            icon: Badge(
              isLabelVisible:
                  home && widget.prefs?.getBool('unreadNotices') == true,
              smallSize: 8,
              backgroundColor: const Color(0xffffbf47),
              child: home
                  ? const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(Icons.notifications_none, size: 21),
                    )
                  : const Icon(Icons.notifications_none),
            ),
            onPressed: () {
              if (home && widget.prefs?.getBool('unreadNotices') == true) {
                widget.prefs?.setBool('unreadNotices', false);
                setState(() {});
              }
              navigator.currentState!.push(
                MaterialPageRoute(builder: (_) => _ServiceNotices(owner: this)),
              );
            },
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
            onPressed: leavePreview,
            icon: const Icon(Icons.cloud_sync_outlined),
          ),
        if (tab == 2) ...[
          IconButton(
            tooltip: '搜尋車站',
            onPressed: () => networkKey.currentState?.searchStation(),
            icon: const Icon(Icons.search, size: 20),
          ),
          IconButton(
            tooltip: '定位附近站點',
            onPressed: () => selectTab(1),
            icon: const Icon(Icons.gps_fixed, size: 20),
          ),
        ] else if (tab != 0 &&
            tab != 1 &&
            (tab != 4 || !_hasRelayRoute(shortcuts)))
          IconButton(
            tooltip: '切換深淺色',
            onPressed: () {
              setState(() => dark = !dark);
              widget.prefs?.setBool('dark', dark);
            },
            icon: Icon(dark ? Icons.light_mode : Icons.dark_mode_outlined),
          ),
      ],
    );
    return MaterialApp(
      navigatorKey: navigator,
      debugShowCheckedModeBanner: false,
      title: '搭搭虎',
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('zh', 'TW')],
      theme: dark ? _darkTheme : _lightTheme,
      home: Scaffold(
        appBar: tab == 0 || tab == 1 ? null : header(),
        body: SafeArea(
          top: tab != 0 && tab != 1,
          child: switch (tab) {
            4 => KeyedSubtree(
              key: ObjectKey(transitData),
              child: _RelayHome(owner: this),
            ),
            2 => NetworkPage(
              key: networkKey,
              plan: plan,
              railPreview:
                  !liveEnabled && transitData.mode != DataMode.cacheOnly
                  ? (preview ? previewQuery : widget.query)
                  : null,
              directories: preview ? null : directories,
              openBusRoute: openBusRoute,
              openRail: (mode, code, name) {
                pendingStop = {
                  'mode': mode,
                  'route': code,
                  'label': '$name · $code',
                };
                stopRevision++;
                selectTab(1);
              },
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
              key: ValueKey((tab, preview, stopRevision)),
              plannerBar: header(),
              bus: tab == 1,
              query: preview ? previewQuery : widget.query,
              owner: this,
            ),
          },
        ),
        bottomNavigationBar:
            tab == 0 && plannerResults && journeySort != 'LEAST_WALK'
            ? null
            : navigation(context),
      ),
    );
  }

  Widget navigation(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: (dark ? _darkTheme : _lightTheme).colorScheme.surface,
      border: plannerFront
          ? Border(
              top: BorderSide(
                color: (dark ? _darkTheme : _lightTheme)
                    .colorScheme
                    .outlineVariant,
              ),
            )
          : null,
    ),
    child: Padding(
      padding: EdgeInsets.only(
        left: tab == 1 || tab == 2 || relayFront || plannerFront ? 4 : 0,
        right: tab == 1 || tab == 2 || relayFront || plannerFront ? 4 : 0,
        bottom: tab == 2 || tab == 0 || tab == 1 || relayFront
            ? ((24.0 - MediaQuery.paddingOf(context).bottom).clamp(0.0, 20.0) -
                      (plannerFront ? 1.0 : 0.0))
                  .clamp(0.0, 20.0)
            : 0,
      ),
      child: _RelayNavigation(
        front: relayFront || plannerFront,
        relay: true,
        child: NavigationBar(
          selectedIndex: (tab + 1) % 5,
          onDestinationSelected: (i) => setState(() => tab = (i + 4) % 5),
          destinations: const [
            NavigationDestination(
              icon: _NavIcon(_NavSymbol.relay),
              label: '接力',
            ),
            NavigationDestination(icon: _NavIcon(_NavSymbol.plan), label: '規劃'),
            NavigationDestination(icon: _NavIcon(_NavSymbol.live), label: '即時'),
            NavigationDestination(
              icon: _NavIcon(_NavSymbol.network),
              label: '路線',
            ),
            NavigationDestination(
              icon: _NavIcon(_NavSymbol.profile),
              label: '我的',
            ),
          ],
        ),
      ),
    ),
  );
}

// Planner glyphs follow the 24-unit viewBox in the V11 artwork.
enum _PlannerGlyph { home, office, moon, ticket, chevron, search, clock }

class _PlannerIcon extends CustomPainter {
  const _PlannerIcon(this.glyph, this.color);
  final _PlannerGlyph glyph;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth =
          glyph == _PlannerGlyph.office || glyph == _PlannerGlyph.home
          ? 2.2
          : 1.9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path();
    switch (glyph) {
      case _PlannerGlyph.home:
        path
          ..moveTo(4, 11)
          ..lineTo(12, 4)
          ..lineTo(20, 11)
          ..moveTo(6, 9.5)
          ..lineTo(6, 20)
          ..lineTo(18, 20)
          ..lineTo(18, 9.5)
          ..moveTo(10, 20)
          ..lineTo(10, 14.5)
          ..lineTo(14, 14.5)
          ..lineTo(14, 20);
      case _PlannerGlyph.office:
        path.addRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(5, 3.5, 14, 17),
            const Radius.circular(1.5),
          ),
        );
        for (final y in [8.0, 12.0]) {
          path
            ..moveTo(9, y)
            ..lineTo(10.5, y)
            ..moveTo(13.5, y)
            ..lineTo(15, y);
        }
        path
          ..moveTo(10.5, 20.5)
          ..lineTo(10.5, 16)
          ..lineTo(13.5, 16)
          ..lineTo(13.5, 20.5);
      case _PlannerGlyph.moon:
        path
          ..moveTo(19.5, 14.5)
          ..arcToPoint(const Offset(9.5, 4.5), radius: const Radius.circular(8))
          ..arcToPoint(
            const Offset(19.5, 14.5),
            radius: const Radius.circular(8),
            largeArc: true,
            clockwise: false,
          )
          ..close();
      case _PlannerGlyph.ticket:
        const r = Radius.circular(2);
        path
          ..moveTo(3.5, 8)
          ..arcToPoint(const Offset(5.5, 6), radius: r)
          ..lineTo(18.5, 6)
          ..arcToPoint(const Offset(20.5, 8), radius: r)
          ..lineTo(20.5, 10)
          ..arcToPoint(const Offset(20.5, 14), radius: r, clockwise: false)
          ..lineTo(20.5, 16)
          ..arcToPoint(const Offset(18.5, 18), radius: r)
          ..lineTo(5.5, 18)
          ..arcToPoint(const Offset(3.5, 16), radius: r)
          ..lineTo(3.5, 14)
          ..arcToPoint(const Offset(3.5, 10), radius: r, clockwise: false)
          ..close();
        for (double y = 6.5; y < 17; y += 4.6) {
          path
            ..moveTo(14, y)
            ..lineTo(14, y + 2);
        }
      case _PlannerGlyph.chevron:
        path
          ..moveTo(9.5, 5.5)
          ..lineTo(16, 12)
          ..lineTo(9.5, 18.5);
      case _PlannerGlyph.search:
        canvas.drawCircle(const Offset(11, 11), 6.5, pen);
        path
          ..moveTo(16, 16)
          ..lineTo(20.5, 20.5);
      case _PlannerGlyph.clock:
        canvas.drawCircle(const Offset(12, 12), 8.5, pen);
        path
          ..moveTo(12, 7.5)
          ..lineTo(12, 12)
          ..lineTo(15, 14);
    }
    canvas.drawPath(path, pen);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PlannerIcon old) =>
      old.glyph != glyph || old.color != color;
}

class _Board extends StatefulWidget {
  const _Board({
    super.key,
    required this.bus,
    this.relay = false,
    this.plannerBar,
    required this.query,
    required this.owner,
  });
  final _GreenWayState owner;
  final bool bus;
  final bool relay;
  final AppBar? plannerBar;
  final Query query;
  @override
  State<_Board> createState() => _BoardState();
}

int? refreshSeconds({
  required bool idle,
  required DateTime? next,
  required DateTime now,
  bool failed = false,
  bool nearby = false,
  bool activelyWaiting = false,
}) {
  final remaining = next?.difference(now).inSeconds;
  final waiting = remaining != null && remaining >= 0 && remaining <= 300;
  if (idle && !(activelyWaiting && waiting)) return null;
  if (failed) return 60;
  if (waiting || nearby || remaining != null && remaining <= 900) return 30;
  return 60;
}

class _BoardState extends State<_Board> with WidgetsBindingObserver {
  Timer? _idle;
  bool _sleeping = false;
  String? _pending;
  int? _pendingVersion;
  DateTime? _cooldown;

  void _touch() {
    final wake = _sleeping;
    _sleeping = false;
    _idle?.cancel();
    _idle = Timer(const Duration(minutes: 3), () {
      _sleeping = true;
    });
    if (wake) _resume();
  }

  bool get _visible =>
      mounted &&
      ModalRoute.of(context)?.isCurrent == true &&
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  void _resume() {
    if (_visible &&
        (widget.relay || allBoards) &&
        !fetchingLater &&
        !locatingRelay &&
        !locating &&
        (!allBoards || center != null && !favoritesOnly) &&
        (stale ||
            data == null ||
            appNow().difference(receivedAt).inSeconds >= 30)) {
      unawaited(load(background: true));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _sleeping = false;
      _touch();
      _resume();
    }
  }

  void _scheduleRefresh(int id) {
    var elapsed = 0;
    relayRefresh = Timer.periodic(const Duration(seconds: 5), (tick) {
      if (!mounted || id != version) {
        tick.cancel();
        return;
      }
      elapsed += 5;
      if (!_visible ||
          fetchingLater ||
          locatingRelay ||
          locating ||
          (allBoards && favoritesOnly)) {
        return;
      }
      final rows = (data?['candidates'] as List? ?? []).cast<Json>();
      final next = rows.isEmpty
          ? null
          : _busOptions(
              rows,
              receivedAt,
            ).where((b) => b.index == relayCandidate).firstOrNull?.depart;
      final seconds = refreshSeconds(
        idle: _sleeping,
        next: next,
        now: appNow(),
        failed: error != null,
        nearby: allBoards,
        activelyWaiting: manualRelay,
      );
      if (seconds != null && elapsed >= seconds) {
        unawaited(load(background: true));
      }
    });
  }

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
          ? widget.owner.shortcuts[returningHome ? '公司' : '住家']!
          : widget.owner.origin,
      destination = widget.relay
          ? widget.owner.shortcuts[returningHome ? '住家' : '公司']!
          : widget.owner.destination;
  bool get showingResults =>
      !widget.bus && !widget.relay && widget.owner.plannerResults;
  set showingResults(bool value) {
    if (!widget.bus && !widget.relay && widget.owner.plannerResults != value) {
      widget.owner.setPlannerResults(value);
    }
  }

  bool get returningHome => widget.owner.relayReturningHome;
  int relayCandidate = 0;
  void updateRelay(VoidCallback change) => setState(change);
  int? relayReserve;
  bool fetchingLater = false, laterFailed = false, expandedDepartures = false;
  bool manualRelay = false, locatingRelay = false, locatedRelay = false;
  Timer? relayRefresh;
  bool refreshingRelay = false;
  int filter = 0;
  String timeMode = 'now', pattern = '';
  DateTime? planned;
  Timer? _clockTick;
  void _updatePlannerClock() {
    _clockTick?.cancel();
    if (planned != null || showingResults) return;
    _clockTick = Timer(Duration(seconds: 60 - _wallNow().second), () {
      if (mounted) setState(() {});
    });
  }

  Widget pointPicker(bool start) {
    final current = start ? origin : destination;
    final title = start ? '選擇起點' : '選擇終點';
    return Tooltip(
      message: title,
      child: InkWell(
        child: Container(
          constraints: const BoxConstraints(minHeight: 54),
          foregroundDecoration: start
              ? null
              : BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
                ),
          padding: const EdgeInsets.fromLTRB(16, 8, 60, 8),
          child: Row(
            children: [
              Text(
                start ? '起點' : '終點',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Text(
                  current['label'],
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0,
                    fontSize: 18,
                  ),
                ),
              ),
            ],
          ),
        ),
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
      ),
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
      '0970': '汐科',
      '1030': '浮洲',
    },
  ];
  String? trainDirection;
  int mode = 0;
  bool allBoards = false, favoritesOnly = false;
  String station = 'Taipei/307';
  final boardNames = <(int, String), String>{};
  String get boardName =>
      boardNames[(mode, station)] ??
      stations[mode][station] ??
      (mode == 0 ? station.substring(station.indexOf('/') + 1) : station);
  final stopSearch = TextEditingController();
  bool searchStops = false;
  String? selectedUid;
  int? selectedSeq;
  void clearStop() {
    searchStops = false;
    stopSearch.clear();
    selectedUid = null;
    selectedSeq = null;
  }

  String get boardPath => mode == 0
      ? 'bus/${_busPath(station)}'
      : 'rail/${mode == 1 ? 'TRTC' : 'TRA'}/$station';

  void selectBoard(String id) {
    trainDirection = null;
    station = id;
    clearStop();
    pattern = '';
    direction = 0;
    load();
  }

  Future<void> pickBoard() async {
    final choice = await _pickTransit(
      context,
      widget.owner.directories,
      _officialSystems[mode],
      includeAll: mode == 1,
    );
    if (!mounted || choice == null) return;
    final id = choice['id'] as String;
    boardNames[(mode, id)] = _directoryLabel(choice);
    selectBoard(id);
  }

  int direction = 0, version = 0;
  String get sort => !_sortLabels.containsKey(widget.owner.journeySort)
      ? 'FASTEST'
      : widget.owner.journeySort;

  Widget sorting() => _SelectionBar(
    _sortLabels.values.toList(),
    _sortLabels.keys.toList().indexOf(sort),
    (i) {
      final key = _sortLabels.keys.elementAt(i);
      if (key == sort) return;
      setState(() => widget.owner.journeySort = key);
      widget.owner.refreshCommute();
      widget.owner.widget.prefs?.setString('journeySort', key);
      if (showingResults) load();
    },
    inset: showingResults,
  );

  Widget preferences() => Column(
    children: [
      sorting(),
      SwitchListTile.adaptive(
        contentPadding: EdgeInsets.zero,
        title: const Text('優先使用電梯／手扶梯'),
        subtitle: widget.owner.preferLifts
            ? const Text('優先推薦北捷電梯或雙向手扶梯出口，運轉狀態依現場為準。')
            : null,
        value: widget.owner.preferLifts,
        onChanged: (v) {
          setState(() => widget.owner.preferLifts = v);
          widget.owner.widget.prefs?.setBool('preferLifts', v);
        },
      ),
      if (sort == 'LEAST_WALK') const Text('依全程步行總距離排序，含轉乘。即時直達公車採兩端直線估算。'),
    ],
  );
  Json? data;
  late DateTime receivedAt;
  String? error;
  Timer? timer;
  bool stale = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _touch();
    final target = widget.owner.pendingStop;
    allBoards =
        widget.bus &&
        target == null &&
        !const bool.fromEnvironment('BUS_FIRST');
    if (widget.bus && target != null) {
      mode = target['mode'] as int? ?? 0;
      station = target['route'];
      direction = target['direction'] as int? ?? 0;
      pattern = target['pattern'] as String? ?? '';
      stopSearch.text = target['name'] as String? ?? '';
      selectedUid = target['uid'] as String?;
      selectedSeq = target['seq'] as int?;
      if (target['label'] case final String label) {
        boardNames[(mode, station)] = label;
      }
      widget.owner.pendingStop = null;
    }
    if (allBoards) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && allBoards) locateBoard();
      });
    } else if (widget.relay) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && version == 0) load();
      });
    } else {
      load();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _idle?.cancel();
    relayRefresh?.cancel();
    _clockTick?.cancel();
    stopSearch.dispose();
    timer?.cancel();
    super.dispose();
  }

  Json journeyRequest() => {
    'origin': requestPoint(origin, '起點'),
    'destination': requestPoint(destination, '終點'),
    'maxWalkMeters': 500,
    'walkSpeedMode': ['SLOW', 'STANDARD', 'FAST'][widget.owner.speed],
    'modes': const [
      ['BUS', 'METRO', 'TRA', 'LIGHT_RAIL'],
      ['BUS'],
      ['METRO', 'TRA', 'LIGHT_RAIL'],
    ][filter],
    if (timeMode != 'now') timeMode: planned!.toUtc().toIso8601String(),
    'sortBy': sort,
    'needElevator': false,
  };

  Future<void> load({bool background = false, bool retry = false}) async {
    if (!widget.bus && !widget.relay) {
      widget.owner.route(origin, destination);
      if (!showingResults) {
        if (mounted) setState(() {});
        version++;
        timer?.cancel();
        relayRefresh?.cancel();
        return;
      }
    }
    if (allBoards && center == null) return locateBoard();
    // Only the one-shot Retry-After timer can issue a scheduled retry.
    if (!retry && _cooldown?.isAfter(appNow()) == true) {
      if (!background) {
        setState(() {
          data = null;
          error = '查詢冷卻中，請稍後再試。';
        });
      }
      return;
    }
    final key = jsonEncode(
      allBoards
          ? [center, radius]
          : widget.bus
          ? boardPath
          : journeyRequest(),
    );
    if (_pending == key && _pendingVersion == version) return;
    _pending = key;
    _pendingVersion = version + 1;
    relayRefresh?.cancel();
    refreshingRelay = background;
    fetchingLater = false;
    laterFailed = false;
    final id = ++version;
    timer?.cancel();
    setState(() {
      if (!background) {
        data = null;
        stale = false;
        manualRelay = false;
        relayCandidate = 0;
      }
      error = null;
    });

    void retryAfter(int seconds) {
      if (seconds > 0) _cooldown = appNow().add(Duration(seconds: seconds));
      if (retry || widget.relay || allBoards || seconds < 1 || seconds > 90) {
        return;
      }
      relayRefresh = Timer(Duration(seconds: seconds + 1), () {
        if (mounted &&
            id == version &&
            (widget.bus || showingResults) &&
            ModalRoute.of(context)?.isCurrent == true &&
            WidgetsBinding.instance.lifecycleState ==
                AppLifecycleState.resumed) {
          load(background: true, retry: true);
        }
      });
    }

    try {
      final response = allBoards
          ? await loadOverview()
          : await widget.query(
              widget.bus ? boardPath : 'journey/realtime-board',
              widget.bus ? null : journeyRequest(),
            );
      if (!mounted || id != version) return;
      final received = appNow();
      final result = {...response};
      if (result['retryAfterSeconds'] case final int seconds) {
        retryAfter(seconds);
      }
      final prefs = widget.owner.widget.prefs;
      if (widget.bus &&
          mode == 0 &&
          !allBoards &&
          !widget.owner.preview &&
          prefs != null) {
        final seen = <String>{};
        for (final raw in widget.owner.savedStops) {
          final stop = jsonDecode(raw) as Json;
          if (stop['route'] == station && !seen.contains(_sequenceKey(stop))) {
            unawaited(saveStopSequence(prefs, stop, result));
            if (readStopSequence(prefs, stop) != null) {
              seen.add(_sequenceKey(stop));
            }
          }
        }
      }
      if (widget.relay) updateDepartures(result, received, background);
      receivedAt = received;
      setState(() {
        data = result;
        stale = false;
      });

      timer = Timer.periodic(const Duration(seconds: 5), (t) {
        if (!mounted) return;
        setState(
          () => stale =
              (replayClock == null && t.tick >= 18) ||
              appNow().difference(received).inSeconds >= 90,
        );
        if (stale) t.cancel();
      });
    } on _QuotaDelay catch (e) {
      if (!mounted || id != version) return;
      retryAfter(e.seconds);
      setState(() => error = e.message);
    } on FormatException catch (e) {
      if (mounted && id == version) setState(() => error = e.message);
    } catch (_) {
      if (mounted && id == version) {
        setState(() => error = '無法取得交通資料，請確認 API 已啟動與網路連線。');
      }
    } finally {
      if (version == id && _pending == key) _pending = null;
      if (mounted && id == version && (allBoards || widget.relay)) {
        refreshingRelay = false;
        if (error != null && background) setState(() => stale = true);
        _scheduleRefresh(id);
      }
    }
  }

  Json? center;
  int radius = 500;
  int? nearbyMode;
  String stationFilter = '';
  bool fastest = false, locating = false;
  String? locationMessage;

  Future<void> locateBoard() async {
    if (locating) return;
    final request = ++version;
    relayRefresh?.cancel();
    setState(() {
      locating = true;
      center = data = null;
      error = locationMessage = null;
    });
    try {
      final owner = widget.owner;
      if (!owner.preview &&
          (Platform.isAndroid || Platform.isIOS) &&
          !owner.explainedLocation) {
        final accepted = await _permissionGuide(context, location: true);
        if (!mounted || request != version) return;
        if (!accepted) throw LocationIssue.denied;
        owner.explainedLocation = true;
        owner.widget.prefs?.setBool('explainedLocation', true);
      }
      final point = owner.preview ? hubs.first : await owner.widget.locate();
      if (!mounted || request != version) return;
      center = {...point, 'label': owner.preview ? '臺北車站 · 模擬定位' : '目前位置'};
    } catch (issue) {
      if (!mounted || request != version) return;
      locationMessage = switch (issue) {
        LocationIssue.disabled => '定位服務已關閉，請開啟定位或手動選地點。',
        LocationIssue.blocked => '請至系統設定允許定位，或手動選地點。',
        LocationIssue.denied => '未授權定位，仍可選地點、查路線或查看收藏。',
        _ => '無法取得位置，請重新定位或手動選地點。',
      };
    } finally {
      if (mounted && request == version) setState(() => locating = false);
    }
    if (center != null) await load();
  }

  Future<void> chooseCenter() async {
    final point = await _pickPlace(
      context,
      widget.owner,
      '選擇附近查詢地點',
      center ?? hubs.first,
    );
    if (!mounted || point == null) return;
    center = point;
    locating = false;
    locationMessage = null;
    await load();
  }

  Future<Json> loadOverview() async {
    final response = await widget.query('stops/board', {
      'lat': center!['lat'],
      'lng': center!['lng'],
      'radius': radius,
    });
    return {
      ...response,
      'stops': [
        for (final group in (response['groups'] as List).cast<Json>())
          for (final row in (group['rows'] as List).cast<Json>())
            <String, dynamic>{
              ...row,
              'boardMode': const [
                'BUS',
                'TRTC',
                'TRA',
              ].indexOf(group['system']),
              'routeLabel': group['label'],
              'boardId': group['id'],
              'meters': group['meters'],
            },
      ],
    };
  }

  void changeBoard(int next) {
    locating = false;
    allBoards = next < 0;
    favoritesOnly = false;
    mode = allBoards ? 0 : next;
    clearStop();
    direction = 0;
    pattern = '';
    trainDirection = null;
    station = stations[mode].keys.first;
    load();
  }

  String nearbySubtitle(Json row) {
    final mode = row['boardMode'] as int;
    final detail = switch (mode) {
      0 => row['name'] ?? '站牌',
      1 =>
        row['directionHint'] ??
            (row['destination'] == null ? null : '往 ${row['destination']}'),
      _ => null,
    };
    return [
      const ['公車', '捷運', '臺鐵'][mode],
      ?detail,
      "${row['meters']}\u00a0m",
    ].join('  ·  ');
  }

  Widget overviewBoards() {
    final railList = nearbyMode == 1 || nearbyMode == 2;
    final selectedFilter = favoritesOnly
        ? 3
        : nearbyMode == null
        ? 0
        : nearbyMode == 0
        ? 1
        : 2;
    final rows = (data?['stops'] as List? ?? [])
        .cast<Json>()
        .where(
          (r) =>
              nearbyMode == null ||
              (nearbyMode == 3
                  ? r['boardMode'] != 0
                  : r['boardMode'] == nearbyMode),
        )
        .toList();
    if (railList && stationFilter.trim().isNotEmpty) {
      rows.removeWhere(
        (r) => !_station(
          "${r['name']} ${r['boardId']}",
        ).contains(_station(stationFilter.trim())),
      );
    }
    int eta(Json r) => r['etaSeconds'] ?? 999999;
    int distance(Json r) => r['meters'];
    rows.sort((a, b) {
      final first = fastest ? eta : distance;
      final second = fastest ? distance : eta;
      final order = first(a).compareTo(first(b));
      return order != 0 ? order : second(a).compareTo(second(b));
    });
    return RefreshIndicator(
      onRefresh: load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        children: [
          if (railList)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${center?["label"] ?? "目前位置"}周邊${data?["source"] == "Demo" ? " · 模擬定位" : ""}',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    onChanged: (v) => setState(() => stationFilter = v),
                    decoration: const InputDecoration(
                      hintText: '搜尋捷運站名或站號',
                      filled: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _SelectionBar(
                    const ['全部', '公車', '捷運／輕軌', '臺鐵'],
                    nearbyMode! + 1,
                    (i) => setState(() {
                      nearbyMode = i == 0 ? null : i - 1;
                      stationFilter = '';
                    }),
                    inset: true,
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            )
          else
            Container(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                border: Border(
                  bottom: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Wrap(
                spacing: 8,
                runSpacing: 5,
                children: [
                  for (final (i, label) in const [
                    '全部',
                    '公車',
                    '軌道',
                    '收藏',
                  ].indexed)
                    if ((i == 1 || i == 2) &&
                        (center == null || error != null)) ...[
                      for (final mode in i == 1 ? const [0] : const [1, 2])
                        ActionChip(
                          label: Text(const ['公車', '捷運', '臺鐵'][mode]),
                          onPressed: () => changeBoard(mode),
                        ),
                    ] else
                      ChoiceChip(
                        labelPadding: const EdgeInsets.symmetric(horizontal: 8),
                        showCheckmark: false,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.standard,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 7,
                        ),
                        shape: const StadiumBorder(),
                        side: BorderSide(
                          color: selectedFilter == i
                              ? Theme.of(context).colorScheme.primary
                              : const Color(0xff849da3),
                        ),

                        selectedColor: Theme.of(context).colorScheme.primary,
                        labelStyle: TextStyle(
                          fontSize: 13,
                          height: 1.54,
                          letterSpacing: 0,
                          fontWeight: selectedFilter == i
                              ? FontWeight.w700
                              : FontWeight.w400,
                          color: selectedFilter == i
                              ? Theme.of(context).colorScheme.onPrimary
                              : Theme.of(context).colorScheme.onSurface,
                        ),
                        label: Text(label),
                        selected: selectedFilter == i,
                        onSelected: (v) => setState(() {
                          favoritesOnly = i == 3;
                          if (!favoritesOnly) {
                            nearbyMode = !v || i == 0
                                ? null
                                : i == 1
                                ? 0
                                : 3;
                          }
                        }),
                      ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!favoritesOnly) ...[
                  if (locationMessage != null) _InfoStrip(locationMessage!),
                  if (stale && data != null)
                    Material(
                      color: _TransitStatus.tight.background(
                        Theme.of(context).brightness,
                      ),
                      borderRadius: BorderRadius.circular(12),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.cloud_off_outlined, size: 16),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                '即時資料延遲 ${appNow().difference(receivedAt).inMinutes} 分鐘。暫停即時倒數，僅列已知表定班次。',
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                            OutlinedButton(
                              onPressed: load,
                              child: const Text('重新整理'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (center == null)
                    ListTile(
                      dense: true,
                      leading: const _ModeIcon(Icons.place_outlined),
                      title: Text(locating ? '正在定位…' : '選擇查詢地點'),
                      onTap: chooseCenter,
                      trailing: IconButton(
                        tooltip: '重新定位',
                        onPressed: locating ? null : locateBoard,
                        icon: const Icon(Icons.my_location),
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.only(left: 4, right: 4, top: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              nearbyMode == 0
                                  ? '公車站牌'
                                  : nearbyMode == 1
                                  ? '捷運與輕軌 · 附近到站'
                                  : nearbyMode == 3
                                  ? '附近軌道站'
                                  : '附近站點',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          PopupMenuButton<int>(
                            tooltip: '距離與排序',
                            onSelected: (v) {
                              if (v == -6 || v == -7) {
                                setState(() {
                                  nearbyMode = v == -6 ? 1 : 2;
                                  stationFilter = '';
                                });
                              } else if (v == -2) {
                                chooseCenter();
                              } else if (v == -3) {
                                changeBoard(0);
                              } else if (v == -4) {
                                changeBoard(1);
                              } else if (v == -5) {
                                changeBoard(2);
                              } else if (v == 0) {
                                setState(() => fastest = !fastest);
                              } else if (v < 0) {
                                locateBoard();
                              } else {
                                radius = v;
                                load();
                              }
                            },
                            itemBuilder: (_) => [
                              const PopupMenuItem(
                                value: -6,
                                child: Text('捷運與輕軌到站'),
                              ),
                              const PopupMenuItem(
                                value: -7,
                                child: Text('臺鐵附近到站'),
                              ),
                              PopupMenuItem(
                                value: 0,
                                child: Text(fastest ? '改為距離最近' : '改為最快到站'),
                              ),
                              for (final m in [300, 500, 1000, 2000])
                                CheckedPopupMenuItem(
                                  value: m,
                                  checked: radius == m,
                                  child: Text('直線 $m 公尺內'),
                                ),
                              const PopupMenuItem(
                                value: -1,
                                child: Text('重新定位'),
                              ),
                              const PopupMenuItem(
                                value: -2,
                                child: Text('選擇查詢地點'),
                              ),
                              const PopupMenuItem(
                                value: -3,
                                child: Text('公車路線'),
                              ),
                              const PopupMenuItem(
                                value: -4,
                                child: Text('捷運車站'),
                              ),
                              const PopupMenuItem(
                                value: -5,
                                child: Text('臺鐵車站'),
                              ),
                            ],
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              child: Text(
                                fastest ? '依到站時間' : '依距離',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  height: 1.4,
                                  fontWeight: FontWeight.w700,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
                if (favoritesOnly || center == null)
                  _SectionBand(
                    favoritesOnly
                        ? '收藏站牌'
                        : switch (nearbyMode) {
                            0 =>
                              data?['source'] == 'Demo'
                                  ? '公車站牌 · 示範資料'
                                  : '公車站牌',
                            1 => '捷運與輕軌 · 附近到站',
                            2 => '臺鐵車站',
                            _ => '附近站點',
                          },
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
                        selectedSeq = null;
                        load();
                      },
                    ),
                ] else if (error != null) ...[
                  _InfoStrip(error!),
                  TextButton(onPressed: load, child: const Text('重新載入')),
                ] else if (data == null && center != null)
                  const LinearProgressIndicator()
                else if (data != null) ...[
                  if (data?['fallback'] == true)
                    const _InfoStrip('僅顯示部分路線或班次，請另查個別看板。'),
                  if (rows.isEmpty) const _InfoStrip('附近暫無班次，請擴大範圍或更換地點。'),
                  if (rows.isNotEmpty)
                    Card(
                      margin: EdgeInsets.zero,
                      elevation: 1,
                      shadowColor: const Color(0x260d2a2f),
                      surfaceTintColor: Colors.transparent,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: BorderSide(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          const SizedBox(height: 1),
                          for (final (index, r) in rows.indexed) ...[
                            if (index > 0)
                              const Divider(
                                height: 1,
                                indent: 64,
                                endIndent: 16,
                              ),
                            InkWell(
                              child: railList
                                  ? Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 12,
                                      ),
                                      child: Row(
                                        children: [
                                          const _ModeIcon(Icons.train_outlined),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  r['name'] ?? r['routeLabel'],
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 16,
                                                  ),
                                                ),
                                                Text(
                                                  r['directionHint'] ??
                                                      r['destination'] ??
                                                      r['routeLabel'],
                                                  style: Theme.of(
                                                    context,
                                                  ).textTheme.bodySmall,
                                                ),
                                              ],
                                            ),
                                          ),
                                          Text(
                                            overviewEta(r),
                                            style: TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w800,
                                              color: Theme.of(
                                                context,
                                              ).colorScheme.primary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    )
                                  : ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        minHeight: 72.25,
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 12.75,
                                        ),
                                        child: Row(
                                          children: [
                                            _TransportBadge(
                                              r['boardMode'],
                                              outlined: true,
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  nearbyTitle(r),
                                                  const SizedBox(height: 1),
                                                  Text(
                                                    nearbySubtitle(r),
                                                    style: TextStyle(
                                                      color: Theme.of(context)
                                                          .colorScheme
                                                          .onSurfaceVariant,
                                                      fontSize: 13,
                                                      height: 1.49,
                                                      fontWeight:
                                                          FontWeight.normal,
                                                      letterSpacing: 0.1,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            ConstrainedBox(
                                              constraints: BoxConstraints(
                                                maxWidth:
                                                    MediaQuery.sizeOf(
                                                      context,
                                                    ).width *
                                                    0.24,
                                              ),
                                              child: nearbyArrival(r),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                              onTap: () {
                                allBoards = false;
                                favoritesOnly = false;
                                mode = r['boardMode'];
                                clearStop();
                                direction = r['direction'] ?? 0;
                                pattern = r['pattern'] ?? '';
                                station = r['boardId'];
                                boardNames[(mode, station)] = r['routeLabel'];
                                if (mode == 0) {
                                  stopSearch.text = r['name'];
                                  selectedUid = r['stopUid'];
                                  selectedSeq = null;
                                } else if (r['stationId'] case final String id
                                    when !widget.owner.preview ||
                                        stations[mode].containsKey(id)) {
                                  station = id;
                                  if (r['name'] case final String name) {
                                    boardNames[(mode, id)] = name;
                                  }
                                }
                                load();
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  if (data?['source'] == 'Demo')
                    const Center(child: Text('示範資料 · 僅供功能驗證')),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget nearbyArrival(Json row) {
    final colors = Theme.of(context).colorScheme;
    final fallback = stale ? _scheduleFallback(row) : null;
    final eta = stale ? fallback ?? '—' : overviewEta(row);
    final minutes = int.tryParse(eta.split(' ').first);
    final urgent = minutes != null && minutes <= 3;
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (minutes != null && eta.endsWith(' 分'))
            Transform.translate(
              offset: const Offset(0, -2),
              child: Text.rich(
                TextSpan(
                  text: '$minutes',
                  children: const [
                    TextSpan(text: ' 分', style: TextStyle(fontSize: 12)),
                  ],
                ),
                style: TextStyle(
                  fontSize: 26,
                  height: 1.07,
                  fontWeight: FontWeight.w800,
                  color: urgent ? colors.primary : colors.onSurface,
                ),
              ),
            )
          else
            Text(
              eta,
              style: TextStyle(
                color: colors.primary,
                fontWeight: FontWeight.w700,
                fontSize: 17,
              ),
            ),
          if (fallback != null)
            const Text('時刻表', style: TextStyle(fontSize: 12)),
          if (!stale && row['nextMinutes'] != null)
            Text(
              "${row['boardMode'] == 0 ? '下一班' : '之後'} ${row['nextMinutes']} 分",
              style: TextStyle(
                fontSize: 12,
                height: 1.35,
                fontWeight: FontWeight.normal,
                color: colors.onSurfaceVariant,
              ),
            ),
          if (!stale && row['delayMinutes'] is num && row['delayMinutes'] > 0)
            Text(
              "誤點 +${row['delayMinutes']}",
              style: const TextStyle(
                fontSize: 12,
                height: 1.35,
                fontWeight: FontWeight.bold,
                color: Color(0xffb56808),
              ),
            ),
        ],
      ),
    );
  }

  Widget nearbyTitle(Json row) {
    final mode = row['boardMode'];
    final direction =
        row['directionHint'] ??
        (mode == 2
            ? [
                row['service'],
                row['trainNo'],
                if (row['destination'] != null) '往 ${row['destination']}',
              ].whereType<String>().join(' ')
            : null);
    final title = mode == 0
        ? row['routeLabel']
        : mode == 1
        ? row['name']
        : '臺鐵 ${row['name'] ?? row['routeLabel']}';
    return Wrap(
      spacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          title ?? row['routeLabel'] ?? '車站',
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 16,
            height: 1.35,
          ),
        ),
        if (mode != 1 && direction is String && direction.isNotEmpty)
          Text(
            direction,
            style: TextStyle(
              fontWeight: FontWeight.normal,
              fontSize: 13,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        if (row['lines'] is List && row['lines'].isNotEmpty)
          Wrap(
            children: [
              for (final code in row['lines'] ?? const [])
                CircleAvatar(
                  radius: 11,
                  backgroundColor: switch (code) {
                    'R' => const Color(0xffe7002a),
                    'A' => const Color(0xff8646ac),
                    'G' => const Color(0xff00855c),
                    _ => const Color(0xff0070ba),
                  },
                  child: Text(
                    code,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }

  String? _scheduleFallback(Json row) {
    final at = DateTime.tryParse(row['scheduledAt'] as String? ?? '');
    if (at == null ||
        row['suspended'] == true ||
        row['status'] == 'SUSPENDED') {
      return null;
    }
    final remaining = at.difference(appNow()).inSeconds;
    return remaining > 0 ? '${(remaining / 60).ceil()} 分' : null;
  }

  String overviewEta(Json row) {
    final updated = DateTime.tryParse(row['updatedAt'] ?? '');
    if (row['status'] == 'UNAVAILABLE') return '無預估';
    if (stale ||
        row['status'] == 'STALE' ||
        updated == null ||
        appNow().difference(updated).inSeconds >= 90) {
      return '資料延遲';
    }
    if (_busServiceLabel(row['status']) case final String label) return label;
    if (row['boardMode'] == 2 && row['etaSeconds'] == null) {
      return row['estimatedDeparture'] as String? ??
          (row['scheduled'] as String?)?.split(':').take(2).join(':') ??
          '無時刻';
    }
    final eta = row['etaSeconds'] as int?;
    return eta == null
        ? '無預估'
        : eta < 60
        ? '將進站'
        : '${(eta / 60).ceil()} 分';
  }

  Future<void> chooseMode() async {
    final choice = await _chooseOption(context, '運具與偏好', _journeyModes, filter);
    if (!mounted || choice == null) return;
    filter = choice;
    load();
  }

  Future<void> resultPreferences() async {
    final owner = widget.owner;
    final choice = await showModalBottomSheet<(int, bool)>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      barrierColor: const Color(0x800d2a2f),
      builder: (_) => _JourneyPreferencesSheet(filter, owner.preferLifts),
    );
    if (!mounted || choice == null) return;
    final reload = choice.$1 != filter;
    setState(() {
      filter = choice.$1;
      owner.preferLifts = choice.$2;
    });
    owner.widget.prefs?.setBool('preferLifts', choice.$2);
    if (reload) load();
  }

  void shiftTime(int minutes) {
    final now = appNow();
    final next = (planned ?? now).add(Duration(minutes: minutes));
    if (!next.isAfter(now)) {
      if (planned == null) {
        chooseTime();
        return;
      }
      planned = null;
      timeMode = 'now';
    } else {
      planned = next;
      if (timeMode == 'now') timeMode = 'depart';
    }
    load();
  }

  Future<void> chooseTime() async {
    final wall = _wallNow();
    final initial =
        planned?.toUtc().add(const Duration(hours: 8)) ??
        wall.add(const Duration(minutes: 15));
    String mode = timeMode;
    var pickerVersion = 0;
    Duration picked = Duration(hours: initial.hour, minutes: initial.minute);
    final result = await showModalBottomSheet<(String, Duration)>(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surface,
      barrierColor: const Color(0x800d2a2f),
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) {
          final tomorrow = picked.inMinutes <= wall.hour * 60 + wall.minute;
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '時間設定',
                    style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _SelectionBar(
                    const ['現在', '出發', '抵達'],
                    const ['now', 'depart', 'arrival'].indexOf(mode),
                    (i) => update(
                      () => mode = const ['now', 'depart', 'arrival'][i],
                    ),
                    inset: true,
                  ),
                  Container(
                    margin: const EdgeInsets.symmetric(vertical: 14),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: Theme.of(ctx).colorScheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Theme.of(ctx).colorScheme.outlineVariant,
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            mode == 'now'
                                ? '現在 ${_clockText(wall.hour * 60 + wall.minute)}'
                                : "${tomorrow ? '明天' : '今天'}  ${_clockText(picked.inMinutes)}",
                            style: const TextStyle(
                              fontSize: 22,
                              fontFeatures: [FontFeature.tabularFigures()],
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const Icon(Icons.schedule),
                      ],
                    ),
                  ),
                  CupertinoTimerPicker(
                    key: ValueKey(pickerVersion),
                    mode: CupertinoTimerPickerMode.hm,
                    initialTimerDuration: picked,
                    onTimerDurationChanged: (v) => update(() {
                      picked = v;
                      if (mode == 'now') mode = 'depart';
                    }),
                  ),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    children: [
                      for (final minutes in [15, 30])
                        OutlinedButton(
                          onPressed: () => update(() {
                            picked = Duration(
                              minutes:
                                  (wall.hour * 60 + wall.minute + minutes) %
                                  1440,
                            );
                            pickerVersion++;
                            if (mode == 'now') mode = 'depart';
                          }),
                          child: Text('$minutes 分鐘後'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton(
                          onPressed: () => Navigator.pop(ctx, (mode, picked)),
                          child: const Text('套用時間'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      FilledButton.tonal(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('取消'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (!mounted || result == null) return;
    final now = _wallNow();
    var target = DateTime.utc(now.year, now.month, now.day).add(result.$2);
    if (!target.isAfter(now)) target = target.add(const Duration(days: 1));
    setState(() {
      timeMode = result.$1;
      planned = timeMode == 'now'
          ? null
          : target.subtract(const Duration(hours: 8));
    });
    if (showingResults) await load();
  }

  String get planningTimeLabel {
    final time = planned;
    if (time == null) return '現在出發';
    final today = appNow().toUtc().add(const Duration(hours: 8));
    final at = time.toUtc().add(const Duration(hours: 8));
    final prefix = today.day == at.day ? '' : '次日 ';
    return "$prefix${taipei(time.toIso8601String())} ${timeMode == 'depart' ? '出發' : '前抵達'}";
  }

  void searchRoutes() {
    final recent = widget.owner.recentPlaces;
    recent.removeWhere(
      (pair) => samePoint(pair.$1, origin) && samePoint(pair.$2, destination),
    );
    recent.insert(0, (origin, destination, _wallNow(), _journeyModes[filter]));
    if (recent.length > 5) recent.removeLast();
    setState(() => showingResults = true);
    load();
  }

  AppBar plannerHeader() => AppBar(
    toolbarHeight: _v11ToolbarHeight(context),
    titleSpacing: 18,
    title: const Padding(
      padding: EdgeInsets.only(top: 22),
      child: Text(
        '路線規劃',
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.54,
        ),
      ),
    ),
    actionsPadding: const EdgeInsets.only(top: 22, right: 2),
    actions: [
      ...?widget.plannerBar?.actions,
      IconButton(
        tooltip: '設定出發與抵達時間',
        icon: const Icon(Icons.schedule, size: 20),
        onPressed: chooseTime,
      ),
    ],
  );

  Widget plannerForm() {
    _updatePlannerClock();
    final owner = widget.owner;
    final c = Theme.of(context).colorScheme;
    final key = pairKey(origin, destination);
    final wall = _wallNow();
    final accentSurface = c.brightness == Brightness.light
        ? const Color(0xffd9f0f0)
        : c.primary.withAlpha(26);
    final light = c.brightness == Brightness.light;
    final strong = light ? const Color(0xff00585f) : c.primary;
    final outline = light ? const Color(0xff7c9296) : c.outline;
    final latest = owner.widget.latestDepartureFromLocation;
    Widget panel(Widget child, {bool form = false}) => Padding(
      padding: EdgeInsets.symmetric(horizontal: form ? 0 : 2),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            if (light)
              const BoxShadow(
                color: Color(0x08103d42),
                offset: Offset(0, 2),
                blurRadius: 5,
              ),
            BoxShadow(
              color: light ? const Color(0x0c103d42) : c.outlineVariant,
              spreadRadius: 1,
            ),
          ],
        ),
        child: Material(
          color: c.surface,
          clipBehavior: Clip.antiAlias,
          borderRadius: BorderRadius.circular(20),
          child: child,
        ),
      ),
    );
    Widget heading(String title, {Widget? action}) => Padding(
      padding: const EdgeInsets.only(top: 7, left: 6),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 40),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  color: c.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.84,
                  fontSize: 14,
                ),
              ),
            ),
            ?action,
          ],
        ),
      ),
    );
    Widget tile(
      _PlannerGlyph glyph,
      String title,
      String description,
      VoidCallback tap, {
      bool recent = false,
      bool pinned = false,
      bool divider = false,
    }) => Stack(
      children: [
        InkWell(
          onTap: tap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 68),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: accentSurface,
                      borderRadius: BorderRadius.circular(recent ? 18 : 10),
                    ),
                    child: Center(
                      child: CustomPaint(
                        size: const Size.square(20),
                        painter: _PlannerIcon(glyph, strong),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                            height: 1.3,
                            letterSpacing: 0,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          description,
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.4,
                            letterSpacing: pinned ? 0.2 : 0,
                            wordSpacing: recent ? 3 : 2,
                            color: c.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 2),
                      ],
                    ),
                  ),
                  if (pinned &&
                      MediaQuery.textScalerOf(context).scale(12) < 16) ...[
                    const SizedBox(width: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      constraints: const BoxConstraints(minHeight: 24),
                      decoration: BoxDecoration(
                        color: accentSurface,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          CustomPaint(
                            size: const Size.square(13),
                            painter: _NavPainter(_NavSymbol.relay, strong),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '接力',
                            style: TextStyle(
                              fontSize: 13,
                              color: strong,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(width: 12),
                  CustomPaint(
                    size: const Size.square(18),
                    painter: _PlannerIcon(
                      _PlannerGlyph.chevron,
                      light ? const Color(0xff587075) : c.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (divider)
          Positioned(
            top: 0,
            left: 64,
            right: 16,
            child: Divider(height: 1, thickness: 1, color: c.outlineVariant),
          ),
      ],
    );
    Widget history(
      (Json, Json, DateTime, String) pair, {
      required bool divider,
    }) {
      final date = pair.$3;
      final days = DateUtils.dateOnly(
        wall,
      ).difference(DateUtils.dateOnly(date)).inDays;
      final day = days == 0
          ? '今天'
          : days == 1
          ? '昨天'
          : days < 7
          ? '週${'一二三四五六日'[date.weekday - 1]}'
          : '${date.month}/${date.day}';
      final pinned = owner.pins.containsKey(pairKey(pair.$1, pair.$2));
      return tile(
        _PlannerGlyph.clock,
        "${pair.$1['label']} → ${pair.$2['label']}",
        pinned
            ? '$day · 已釘選為接力'
            : '$day ${_clockText(date.hour * 60 + date.minute)} · ${pair.$4}',
        () {
          origin = pair.$1;
          destination = pair.$2;
          searchRoutes();
        },
        recent: true,
        divider: divider,
        pinned: pinned,
      );
    }

    return SingleChildScrollView(
      child: Stack(
        children: [
          Positioned(
            top: -1,
            left: 0,
            right: 0,
            height: 57,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: light
                      ? const [Color(0xff005960), Color(0xff008489)]
                      : const [Color(0xff0b2428), Color(0xff105055)],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                panel(
                  form: true,
                  Column(
                    children: [
                      Stack(
                        alignment: Alignment.centerRight,
                        children: [
                          Column(
                            children: [pointPicker(true), pointPicker(false)],
                          ),
                          Padding(
                            padding: const EdgeInsets.only(right: 10),
                            child: IconButton.outlined(
                              tooltip: '交換起訖點',
                              style: IconButton.styleFrom(
                                backgroundColor: c.surface,
                                foregroundColor: strong,
                                minimumSize: const Size.square(44),
                                side: BorderSide(color: outline, width: 1.5),
                              ),
                              icon: CustomPaint(
                                size: const Size.square(20),
                                painter: _NavPainter(_NavSymbol.plan, strong),
                              ),
                              onPressed: () {
                                final previous = origin;
                                origin = destination;
                                destination = previous;
                                load();
                              },
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 1),
                      IntrinsicHeight(
                        child: Row(
                          children: [
                            Expanded(
                              child: TextButton(
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(0, 45),
                                  padding: const EdgeInsets.fromLTRB(
                                    8,
                                    0,
                                    8,
                                    2,
                                  ),
                                  foregroundColor: strong,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  textStyle: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                  ),
                                ),
                                onPressed: chooseTime,
                                child: Text(
                                  planned == null
                                      ? '${_clockText(wall.hour * 60 + wall.minute)} 出發'
                                      : planningTimeLabel,
                                ),
                              ),
                            ),
                            const VerticalDivider(width: 1),
                            Expanded(
                              child: Tooltip(
                                message: '運具篩選：${_journeyModes[filter]}',
                                child: TextButton(
                                  style: TextButton.styleFrom(
                                    minimumSize: const Size(0, 45),
                                    padding: const EdgeInsets.fromLTRB(
                                      8,
                                      0,
                                      8,
                                      2,
                                    ),
                                    foregroundColor: strong,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    textStyle: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                    ),
                                  ),
                                  onPressed: chooseMode,
                                  child: Text(_journeyModes[filter]),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 14, 4, 14),
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 50),
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 2),
                      textStyle: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0,
                      ),
                    ),
                    onPressed: searchRoutes,
                    icon: CustomPaint(
                      size: const Size.square(20),
                      painter: _PlannerIcon(_PlannerGlyph.search, c.onPrimary),
                    ),
                    label: const Text('搜尋路線'),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChipTheme(
                    data: ChipTheme.of(context).copyWith(
                      shape: const StadiumBorder(),
                      side: BorderSide(color: outline),
                      labelStyle: TextStyle(
                        color: c.onSurfaceVariant,
                        fontSize: 13,
                        height: 20 / 13,
                        letterSpacing: 0,
                        fontWeight: FontWeight.w500,
                      ),
                      labelPadding: const EdgeInsets.symmetric(horizontal: 5),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 7,
                      ),
                      backgroundColor: c.surface,
                    ),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final name in ['住家', '公司'])
                          ActionChip(
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            avatar: Center(
                              child: CustomPaint(
                                size: const Size.square(15),
                                painter: _PlannerIcon(
                                  name == '住家'
                                      ? _PlannerGlyph.home
                                      : _PlannerGlyph.office,
                                  c.onSurfaceVariant,
                                ),
                              ),
                            ),
                            label: Text(
                              owner.shortcuts[name]?['label'] ??
                                  _endpointLabel(name),
                            ),
                            onPressed: () async {
                              final point =
                                  owner.shortcuts[name] ??
                                  await _pickPlace(
                                    context,
                                    owner,
                                    '設定${_endpointLabel(name)}',
                                    destination,
                                  );
                              if (!mounted || point == null) return;
                              if (owner.shortcuts[name] == null) {
                                owner.shortcut(name, point);
                              }
                              if (samePoint(point, origin)) {
                                origin = destination;
                              }
                              destination = point;
                              load();
                            },
                          ),
                        ActionChip(
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,

                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 7,
                          ),
                          label: const Text('路網選站'),
                          onPressed: () => owner.selectTab(2),
                        ),
                      ],
                    ),
                  ),
                ),
                if (error != null) _InfoStrip(error!),
                _ReturnNotice(owner),
                if (owner.recentPlaces.isNotEmpty) ...[
                  heading(
                    '最近搜尋',
                    action: TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(40, 40),
                        padding: EdgeInsets.zero,
                        textStyle: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () => setState(owner.recentPlaces.clear),
                      child: const Text('清除'),
                    ),
                  ),
                  panel(
                    Column(
                      children: [
                        for (final (i, pair) in owner.recentPlaces.indexed)
                          history(pair, divider: i > 0),
                      ],
                    ),
                  ),
                ],
                heading('快速查詢'),
                panel(
                  Column(
                    children: [
                      tile(
                        _PlannerGlyph.moon,
                        '末班車查詢',
                        latest == null
                            ? '查看離線時刻表與末班車倒數'
                            : '從目前位置出發 · 最晚 ${_clockText(latest.hour * 60 + latest.minute)} 出門',
                        () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => CommuteTools(
                              prefs: owner.widget.prefs,
                              nightServices: owner.nightServices,
                              section: CommuteSection.schedule,
                            ),
                          ),
                        ),
                      ),
                      tile(
                        _PlannerGlyph.ticket,
                        '站間票價',
                        '捷運、臺鐵票價與首末班車',
                        () => _openOfficialTransit(context, owner),
                        divider: true,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                heading('規劃工具'),
                Wrap(
                  spacing: 8,
                  children: [
                    IconButton(
                      tooltip: '收藏起訖點',
                      onPressed: () => owner.togglePair(key),
                      icon: Icon(
                        owner.saved.contains(key)
                            ? Icons.star
                            : Icons.star_outline,
                      ),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.pin_drop_outlined, size: 16),
                      label: const Text('地圖選點'),
                      onPressed: () async {
                        final picked = await Navigator.push<Json>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => _PlacePicker.map(
                              owner: owner,
                              initial: destination,
                            ),
                          ),
                        );
                        if (!mounted || picked == null) return;
                        if (samePoint(picked, origin)) origin = destination;
                        destination = picked;
                        load();
                      },
                    ),
                    if (_hasRelayRoute(owner.shortcuts))
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final home in [true, false])
                            ActionChip(
                              avatar: Icon(
                                home ? Icons.home_outlined : Icons.work_outline,
                                size: 17,
                              ),
                              label: Text(home ? '回家' : '常用行程'),
                              onPressed: () {
                                origin = owner.shortcuts[home ? '公司' : '住家']!;
                                destination =
                                    owner.shortcuts[home ? '住家' : '公司']!;
                                searchRoutes();
                              },
                            ),
                        ],
                      ),
                  ],
                ),
                if (owner.preview || owner.widget.query == previewQuery)
                  FilledButton.tonalIcon(
                    onPressed: () =>
                        _openRouteGuide(context, _guideExample(), true),
                    icon: const Icon(Icons.map_outlined),
                    label: const Text('分步地圖示範 · 七張 → 華山'),
                  ),

                preferences(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget busRow(Json row, {required bool first, required bool last}) {
    final stop = {
      'route': station,
      'direction': direction,
      'pattern': row['pattern'] ?? '',
      'uid': row['stopUid'],
      'name': row['name'],
    };
    final key = jsonEncode(stop);
    final compact = data?['serviceSpan'] != null;
    final saved = widget.owner.savedStops.contains(key);
    final updated = DateTime.tryParse(row['updatedAt'] ?? '');
    final expired =
        stale ||
        row['status'] == 'STALE' ||
        (updated != null && appNow().difference(updated).inSeconds > 90);
    final int? eta = row['etaSeconds'];
    final text = expired
        ? '資料延遲'
        : eta == null
        ? _busServiceLabel(row['status']) ?? '無預估'
        : eta < 60
        ? (compact ? '進站' : '將進站')
        : '${(eta / 60).ceil()} 分';
    final colors = Theme.of(context).colorScheme;
    final color = expired || eta == null
        ? colors.onSurfaceVariant
        : colors.primary;
    return Stack(
      children: [
        Positioned(
          top: first ? (compact ? 22 : 32) : 0,
          bottom: last ? (compact ? 22 : 32) : 0,
          left: compact ? 69 : 85,
          width: 3,
          child: ColoredBox(color: colors.onSurfaceVariant),
        ),
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 8),
          horizontalTitleGap: 10,
          leading: SizedBox(
            width: compact ? 68 : 89,
            child: Row(
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      text,
                      style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 9),
                Container(
                  width: compact ? 12 : 21,
                  height: compact ? 12 : 21,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: compact && eta != null && eta < 60 && !expired
                        ? colors.onSurfaceVariant
                        : colors.surface,
                    border: Border.all(
                      color: colors.onSurfaceVariant,
                      width: 3,
                    ),
                  ),
                ),
              ],
            ),
          ),
          trailing: IconButton(
            constraints: compact
                ? const BoxConstraints.tightFor(width: 40, height: 40)
                : null,
            iconSize: compact ? 18 : null,
            tooltip: saved ? '移除站牌' : '收藏站牌',
            icon: Icon(saved ? Icons.star : Icons.star_border, color: teal),
            onPressed: () => widget.owner.toggleStop(key, board: data),
          ),
          title: Text(row['name']),
          subtitle: !compact
              ? Text('${row['seq']} · ${row['directionHint']}')
              : null,
          minTileHeight: compact ? 44 : 55,
          minVerticalPadding: compact ? 0 : null,
          onTap:
              data?['cached'] == true ||
                  !(Platform.isAndroid || _iosRide) ||
                  widget.owner.preview ||
                  data?['source'] != 'Tdx'
              ? null
              : () async {
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('設定公車到站小工具'),
                      content: Text(
                        "${station.split('/').last} · ${row['name']} · ${row['directionHint']}\n所有公車小工具會顯示這個站牌。${_iosRide ? '由系統安排更新，點小工具可回看板。' : '系統約每 30 分鐘更新，點時間可重查，點站名可回看板。'}",
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('取消'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('設定站牌'),
                        ),
                      ],
                    ),
                  );
                  if (!mounted || confirmed != true) return;
                  var ok = false;
                  try {
                    ok =
                        await const MethodChannel(
                          'greenway/ride',
                        ).invokeMethod<bool>('pinStop', {
                          'url': '$_apiBase/api/v1/$boardPath?once=true',
                          'stop': jsonEncode({...stop, 'seq': row['seq']}),
                          'title':
                              "${station.split('/').last} · ${row['name']} · ${row['directionHint']}",
                          'uid': row['stopUid'],
                          'seq': row['seq'],
                          'pattern': row['pattern'],
                          'direction': row['direction'],
                        }) ==
                        true;
                  } on PlatformException {
                    ok = false;
                  }
                  if (mounted && (!ok || _iosRide)) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          _iosRide && !ok
                              ? '無法儲存站牌，請檢查小工具設定。'
                              : '請從桌面小工具清單加入搭搭虎公車到站。',
                        ),
                      ),
                    );
                  }
                },
        ),
      ],
    );
  }

  // Only link platforms that share an interchange in the local rail network.
  List<(int, String, String)> get connections {
    if (mode < 1 || station == 'ALL') return [];
    for (final entry in _codes.entries) {
      final codes = entry.value.split(RegExp(r'\s*/\s*'));
      if (!codes.contains(station)) continue;
      return [
        for (final id in codes)
          if (id != station &&
              RegExp(
                r'^(?:[0-9]{4}|(?:BL|BR|R|G|O|Y)[0-9]{2}A?)$',
              ).hasMatch(id))
            (int.tryParse(id) == null ? 1 : 2, id, entry.key),
      ];
    }
    return [];
  }

  Widget interchange(int system, String code, String name) => ListTile(
    leading: _TransportBadge(system),
    title: Text('${system == 1 ? "捷運" : "臺鐵"} $name'),
    subtitle: Text('$code · 查看本站班次'),
    dense: mode == 2,
    trailing: const Icon(Icons.chevron_right),
    onTap: () {
      mode = system;
      boardNames[(system, code)] = stations[system][code] ?? '$name · $code';
      selectBoard(code);
    },
  );

  Widget stationFacilities(String name, Iterable<Json> rows) {
    final metro = metroName(name);
    final hasExits = metroStations.containsKey(metro);
    final platforms = {
      for (final row in rows)
        if ((row['platform'] ?? '').toString().isNotEmpty)
          "${row['service']} 往 ${row['destination']} · ${row['platform']} 月台",
    };
    final summary = [
      if (hasExits) '捷運電梯或坡道 · ${metroStations[metro]![1]}',
      if (platforms.isNotEmpty) platforms.first,
    ];
    return ListTile(
      leading: const _ModeIcon(Icons.exit_to_app),
      title: const Text('出口與月台'),
      subtitle: Text(
        summary.isEmpty ? '本站暫無出口與月台資料' : summary.join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        builder: (ctx) => ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(16),
          children: [
            _SectionBand(
              '$name · 出口與月台',
              action: IconButton(
                tooltip: '關閉',
                onPressed: () => Navigator.pop(ctx),
                icon: const Icon(Icons.close),
              ),
            ),
            if (hasExits) Text('捷運設施 · ${metroDetails(metro)}'),
            const Divider(),
            Text(
              mode == 2 ? '臺鐵月台' : '捷運月台',
              style: Theme.of(ctx).textTheme.titleMedium,
            ),
            if (platforms.isEmpty)
              const Text('未提供月台資訊，請依現場公告。')
            else
              for (final item in platforms) Text(item),
            if (stale || data?['source'] == 'Demo')
              const Text('資料延遲或為示範資料，請依現場公告。'),
          ],
        ),
      ),
    );
  }

  Widget railRow(Json row, {bool compact = false}) {
    final updated = DateTime.tryParse(row['updatedAt'] ?? '');
    final expired =
        stale ||
        row['status'] == 'STALE' ||
        updated == null ||
        appNow().difference(updated).inSeconds > 90;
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
    final showClock =
        mode == 2 &&
        scheduled != null &&
        station != 'ALL' &&
        MediaQuery.textScalerOf(context).scale(14) <= 17;
    final details = [
      '往 ${row['destination']}',
      if (mode == 2) ?railDirection(row['stationId'] ?? station, row),
      if (!showClock && scheduled != null) '表定 $scheduled',
      if (!expired && row['estimatedDeparture'] != null)
        "預估 ${row['estimatedDeparture']} 發車",
      if (platform.isNotEmpty) '$platform 月台',
      if (mode == 1 && !expired && row['note'] is String) row['note'] as String,
    ];
    final colors = Theme.of(context).colorScheme;
    final indicator = Text(
      status,
      style: TextStyle(
        fontWeight: FontWeight.w900,
        fontSize: compact ? 29 : 14,
        color: expired
            ? colors.onSurfaceVariant
            : mode == 2 && delay == 0
            ? _TransitStatus.ready.foreground(colors.brightness)
            : (delay ?? 0) > 0
            ? colors.error
            : colors.primary,
      ),
    );
    if (showClock && MediaQuery.sizeOf(context).width >= 360) {
      final service = row['service'] as String;
      final express = service.contains('自強') || service.contains('普悠瑪');
      return Tooltip(
        message: details.join(' · '),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: Row(
            children: [
              SizedBox(
                width: 58,
                child: Text(
                  scheduled.endsWith(':00') && scheduled.length == 8
                      ? scheduled.substring(0, 5)
                      : scheduled,
                  style: TextStyle(
                    color: colors.primary,
                    fontWeight: FontWeight.w900,
                    fontSize: 17,
                  ),
                ),
              ),
              Expanded(
                flex: 4,
                child: Text(
                  service,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: express
                        ? _TransitStatus.tight.foreground(colors.brightness)
                        : colors.onSurface,
                  ),
                ),
              ),
              Expanded(flex: 5, child: Text(row['destination'] ?? '—')),
              indicator,
            ],
          ),
        ),
      );
    }
    if (compact) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                row['service'],
                style: Theme.of(context).textTheme.bodySmall,
              ),
              Text(
                details.first,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 17,
                ),
              ),
              const SizedBox(height: 6),
              indicator,
              if (details.length > 1)
                Text(
                  details.skip(1).join(' · '),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          ),
        ),
      );
    }
    return Card(
      margin: mode == 2 ? EdgeInsets.zero : null,
      shape: mode == 2 ? const RoundedRectangleBorder() : null,
      child: ListTile(
        dense: mode == 2,
        visualDensity: mode == 2 ? VisualDensity.compact : null,
        leading: showClock
            ? Text(
                scheduled.length == 8 && scheduled.endsWith(':00')
                    ? scheduled.substring(0, 5)
                    : scheduled,
                style: TextStyle(
                  color: colors.primary,
                  fontWeight: FontWeight.w900,
                  fontSize: 17,
                ),
              )
            : _TransportBadge(mode),
        title: Text(
          station == 'ALL'
              ? "${row['name']} · ${row['service']}"
              : row['service'],
        ),
        subtitle: Text(details.join(' · ')),
        trailing: indicator,
      ),
    );
  }

  Widget option(
    Json row, {
    List<String> awards = const [],
    bool compact = false,
    bool highlighted = false,
  }) {
    final bus = row['badgeType'] == 'BUS_DIRECT';
    final catchInfo = row['catchability'];
    if (row['badgeType'] == 'MAAS') {
      return JourneyCard(
        awards: awards,
        compactSummary: compact,
        arriveBy: timeMode == 'arrival' && planned != null,
        highlighted: highlighted,
        preferLifts: widget.owner.preferLifts,
        timetableOnly: data?['fallback'] == true,
        row: row,
        stale: stale,
        onDetails: () => showJourney(row),
      );
    }
    if (row['liveBoard'] == true) {
      return _LiveBusCard(
        row,
        stale,
        row['waypoints'] is List ? () => showJourney(row) : null,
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
            TextButton(
              onPressed: () => showJourney(row),
              child: const Text("直達行程"),
            ),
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
    if (widget.bus && allBoards) {
      final simulated = data?['source'] == 'Demo';
      final area = center?['label']?.toString().split(' · ').first;
      return Scaffold(
        backgroundColor: Theme.of(context).brightness == Brightness.light
            ? const Color(0xffeff4f4)
            : null,
        appBar: AppBar(
          toolbarHeight:
              (nearbyMode == 1 || nearbyMode == 2
                  ? _v11ToolbarHeight(context)
                  : 70.0) +
              (MediaQuery.textScalerOf(context).scale(18) - 18).clamp(0, 40) *
                  2,
          titleSpacing: 18,
          actionsPadding: const EdgeInsets.only(top: 22, right: 2),
          title: InkWell(
            onTap: chooseCenter,
            child: Padding(
              padding: const EdgeInsets.only(top: 27),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '即時看板',
                    style: TextStyle(fontSize: 18, height: 1.2),
                  ),
                  if (area != null)
                    Text(
                      '$area周邊 ${radius == 1000 ? "1 公里" : "$radius 公尺"}${simulated ? " · 模擬定位" : ""}',
                      style: const TextStyle(
                        fontSize: 12,
                        height: 1.45,
                        fontWeight: FontWeight.w500,
                        color: Colors.white,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
          ),
          actions: [
            for (final action in widget.plannerBar?.actions ?? const <Widget>[])
              SizedBox(width: 40, child: action),
            IconButton(
              tooltip: '更新',
              onPressed: load,
              icon: const Icon(Icons.refresh, size: 24),
            ),
          ],
        ),
        body: overviewBoards(),
      );
    }
    final bus = widget.bus;
    final result = data;
    final demoResults =
        !bus &&
        result?['source'] == 'Demo' &&
        result?['fallback'] != true &&
        !stale;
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
    final patternStops = rows;
    if (bus && mode == 0 && stopSearch.text.trim().isNotEmpty) {
      final q = stopSearch.text.trim().replaceAll('臺', '台');
      rows = rows
          .where(
            (r) => selectedUid != null
                ? r['stopUid'] == selectedUid &&
                      (selectedSeq == null || r['seq'] == selectedSeq)
                : (r['name'] as String).replaceAll('臺', '台').contains(q),
          )
          .toList();
    }
    if (widget.relay) {
      return Listener(
        onPointerDown: (_) => _touch(),
        key: widget.owner.relayAnchor,
        child: relayDashboard(rows),
      );
    }
    if (!bus && !showingResults) {
      return Scaffold(
        backgroundColor: Theme.of(context).brightness == Brightness.light
            ? const Color(0xffeff4f4)
            : null,
        appBar: plannerHeader(),
        body: plannerForm(),
      );
    }
    if (!bus) rows = rankJourneys(rows, sort, widget.owner.preferLifts);
    final canFilterTrain =
        bus &&
        mode == 2 &&
        rows.any((r) => railDirection(r['stationId'] ?? station, r) != null);
    final visibleRows = canFilterTrain && trainDirection != null
        ? rows.where(
            (r) =>
                railDirection(r['stationId'] ?? station, r) == trainDirection,
          )
        : rows;
    final precaution = result?['precaution'] as Map? ?? const {};
    final pendingAlerts = <String>{
      for (final row in rows)
        if (precaution[row['candidateId']] case final String reason) reason,
    };
    final pairedMetro =
        bus &&
        mode == 1 &&
        station != 'ALL' &&
        rows.length >= 2 &&
        rows[0]['destination'] != rows[1]['destination'] &&
        MediaQuery.sizeOf(context).width >= 360 &&
        MediaQuery.textScalerOf(context).scale(14) <= 17;
    Widget stationTool({
      required Icon icon,
      required Text label,
      required VoidCallback onPressed,
    }) => mode == 2 && icon.icon == Icons.schedule && !widget.owner.preview
        ? Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: onPressed,
              label: label,
              icon: const Icon(Icons.chevron_right),
              iconAlignment: IconAlignment.end,
            ),
          )
        : mode == 0
        ? (icon.icon == Icons.map_outlined
              ? FilledButton.tonalIcon(
                  icon: icon,
                  label: label,
                  onPressed: onPressed,
                )
              : OutlinedButton.icon(
                  icon: icon,
                  label: label,
                  onPressed: onPressed,
                ))
        : ListTile(
            leading: _ModeIcon(icon.icon!),
            title: label,
            subtitle: mode == 2
                ? Text(icon.icon == Icons.schedule ? '查看完整班次與方向' : '查詢當日班表及車資')
                : null,
            onTap: onPressed,
            trailing: const Icon(Icons.chevron_right),
          );
    void openLiveDetail() {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => LiveDetailPage(
            query: widget.query,
            path: boardPath,
            direction: direction,
            pattern: patterns.length > 1 ? selected : null,
          ),
        ),
      );
    }

    final routeSummary = bus && mode == 0 && result?['serviceSpan'] is String;
    void openTimetable() {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => result?['source'] != 'Demo' && !widget.owner.preview
              ? StationTimetable(
                  prefs: widget.owner.preview
                      ? null
                      : widget.owner.widget.prefs,
                  query: widget.query,
                  system: mode == 1 ? 'TRTC' : 'TRA',
                  station: station == 'ALL' ? 'BL12' : station,
                  label: station == 'ALL' ? '臺北車站 · 板南線' : boardName,
                  directories: widget.owner.directories,
                  afterLast: widget.owner.afterLast,
                  snapshot: rows,
                  received: result == null ? appNow() : receivedAt,
                )
              : _DepartureList(
                  title: boardName,
                  rows: rows,
                  demo: true,
                  metro: mode == 1,
                  receivedAt: receivedAt,
                ),
        ),
      );
    }

    final boardTools = <Widget>[
      if (bus && mode != 2)
        stationTool(
          icon: Icon(mode == 0 ? Icons.map_outlined : Icons.groups_outlined),
          label: Text(mode == 0 ? '公車車輛位置' : '月臺與車廂擁擠度'),
          onPressed: openLiveDetail,
        ),
      if (bus &&
          mode == 0 &&
          !widget.owner.preview &&
          selected != null &&
          selected.isNotEmpty &&
          patternStops.where(_located).length >= 2)
        _BusMapButton(
          key: ValueKey((boardPath, selected, direction)),
          query: widget.query,
          path: boardPath,
          stops: patternStops,
          pattern: selected,
          direction: direction,
          name: station.split('/').last,
        ),
      if (bus && mode != 0 && (result != null || !widget.owner.preview))
        stationTool(
          icon: const Icon(Icons.schedule),
          label: Text(mode == 1 ? '月臺發車時刻表' : '臺鐵班次時刻'),
          onPressed: openTimetable,
        ),
      if (bus &&
          !widget.owner.preview &&
          (mode == 0 || mode == 1 && station != 'ALL'))
        stationTool(
          icon: const Icon(Icons.event_note),
          label: const Text('官方全日班表與票價'),
          onPressed: () => _openOfficialTransit(
            context,
            widget.owner,
            mode: mode,
            selection: station,
          ),
        ),
    ];
    final transfers = bus ? connections : const <(int, String, String)>[];
    final stationHeader =
        bus && mode > 0 && station != 'ALL' && !widget.owner.preview;
    final stationName = !stationHeader
        ? ''
        : transfers.isEmpty
        ? boardName.split(' · ').first
        : transfers.first.$3;
    final hub = stationHeader
        ? hubs
              .where(
                (p) =>
                    _station(p['label']) == _station(stationName) ||
                    _station(p['label']) == '${_station(stationName)}車站',
              )
              .firstOrNull
        : null;

    final inlinePlan =
        !bus &&
        (result?['excluded'] != null ||
            _hasRelayRoute(widget.owner.shortcuts) &&
                samePoint(destination, widget.owner.shortcuts['住家']!));
    final filtersFirst =
        !bus &&
        (sort == 'LEAST_WALK' ||
            result?['fallback'] == true ||
            (result != null && rows.isEmpty));
    final summaryTools =
        !filtersFirst &&
        !bus &&
        !inlinePlan &&
        sort != 'LEAST_WALK' &&
        result?['fallback'] != true &&
        !widget.owner.preferLifts;
    final winners = <String, Json>{};
    if (!bus && !inlinePlan && rows.length > 1) {
      void award(String label, num? Function(Json) metric) {
        num best = double.infinity;
        for (final row in rows) {
          final value = metric(row);
          if (value != null && value < best) {
            winners[label] = row;
            best = value;
          }
        }
      }

      award('快', (r) => _time(r['arrival'])?.millisecondsSinceEpoch);
      award('少', (r) => r['transferCount']);
      award('省', (r) => r['price'] ?? r['fare']?['amount']);
    }
    final mapLegs = !bus && rows.isNotEmpty && rows.first['legs'] is List
        ? (rows.first['legs'] as List).cast<Json>()
        : const <Json>[];
    final content = PopScope(
      canPop: bus || !showingResults,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !bus) setState(() => showingResults = false);
      },
      child: RefreshIndicator(
        onRefresh: load,
        child: ListView(
          key: bus ? ValueKey((mode, station)) : null,
          padding: bus
              ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
              : EdgeInsets.zero,
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            if (bus) ...[
              if (!stationHeader && (mode != 0 || widget.owner.preview))
                Row(
                  children: [
                    Expanded(
                      child: SegmentedButton<int>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(value: -1, label: Text('附近')),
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
              if (stationHeader && mode == 1) ...[
                _SelectionBar(const ['捷運車站', '車廂擁擠度', '時刻表'], 0, (i) {
                  if (i == 1) openLiveDetail();
                  if (i == 2) openTimetable();
                }, inset: true),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final code in [
                        station,
                        for (final t in transfers)
                          if (t.$1 == 1) t.$2,
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            showCheckmark: false,
                            shape: const StadiumBorder(),
                            selected: code == station,
                            selectedColor: teal,
                            labelStyle: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: code == station
                                  ? Colors.white
                                  : Theme.of(context).colorScheme.onSurface,
                            ),
                            label: Text(
                              _lines[code.replaceAll(RegExp(r'\d.*'), '')]
                                      ?.$1 ??
                                  code,
                            ),
                            avatar: CircleAvatar(
                              backgroundColor:
                                  _lines[code.replaceAll(RegExp(r'\d.*'), '')]
                                      ?.$2 ??
                                  Theme.of(context).colorScheme.primary,
                              child: Text(
                                code.replaceAll(RegExp(r'\d.*'), ''),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                ),
                              ),
                            ),
                            onSelected: (_) => selectBoard(code),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              if (canFilterTrain) ...[
                _SelectionBar(
                  const ['全部', '南下', '北上'],
                  const [null, '南下', '北上'].indexOf(trainDirection),
                  (i) => setState(
                    () => trainDirection = const [null, '南下', '北上'][i],
                  ),
                  inset: true,
                ),
                if (rows.isNotEmpty && visibleRows.isEmpty)
                  const _InfoStrip('此方向目前沒有班次，請切換至全部。'),
              ],
              if (widget.owner.preview)
                DropdownButton<String>(
                  hint: Text(boardName),
                  value: stations[mode].containsKey(station) ? station : null,
                  isExpanded: true,
                  items: [
                    for (final e in stations[mode].entries)
                      DropdownMenuItem(value: e.key, child: Text(e.value)),
                  ],
                  onChanged: (value) {
                    if (value != null) selectBoard(value);
                  },
                )
              else if (mode == 1 && !stationHeader)
                Card(
                  child: ListTile(
                    dense: true,
                    leading: _TransportBadge(mode),
                    title: Text(boardName),
                    subtitle: Text(station),
                    trailing: const Icon(Icons.search),
                    onTap: pickBoard,
                  ),
                ),
            ],

            if (!bus) ...[
              Container(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: summaryTools
                      ? BorderRadius.zero
                      : const BorderRadius.vertical(
                          bottom: Radius.circular(20),
                        ),
                ),
                padding: EdgeInsets.fromLTRB(
                  14,
                  10,
                  14,
                  summaryTools ? (filter == 0 ? 6 : 16) : 0,
                ),
                child: Column(
                  children: [
                    if (inlinePlan) ...[
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Wrap(
                          spacing: 8,
                          children: [
                            for (final home in [true, false])
                              ActionChip(
                                avatar: Icon(
                                  home
                                      ? Icons.home_outlined
                                      : Icons.business_outlined,
                                  size: 16,
                                ),
                                label: Text(home ? '回家' : '常用行程'),
                                onPressed: () {
                                  final shortcut = widget
                                      .owner
                                      .shortcuts[home ? '住家' : '公司'];
                                  if (shortcut == null) {
                                    showingResults = false;
                                    return;
                                  }
                                  if (samePoint(shortcut, origin)) {
                                    origin = destination;
                                  }
                                  destination = shortcut;
                                  searchRoutes();
                                },
                              ),
                          ],
                        ),
                      ),
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          color: Theme.of(
                            context,
                          ).colorScheme.surfaceContainerLow,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                children: [
                                  for (final (isOrigin, point) in [
                                    (true, origin),
                                    (false, destination),
                                  ])
                                    ListTile(
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                            horizontal: 12,
                                          ),
                                      horizontalTitleGap: 8,
                                      minLeadingWidth: 18,
                                      dense: true,
                                      visualDensity: VisualDensity.compact,
                                      leading: Icon(
                                        isOrigin
                                            ? Icons.trip_origin
                                            : Icons.location_on_outlined,
                                        size: 18,
                                      ),
                                      title: Text(
                                        "${isOrigin ? '起點' : '終點'}　${point['label']}",
                                      ),
                                      onTap: () => setState(
                                        () => showingResults = false,
                                      ),
                                    ),
                                ],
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
                          ],
                        ),
                      ),
                    ],
                    if (!filtersFirst && !inlinePlan) ...[
                      sorting(),
                      const SizedBox(height: 6),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: TextButton.icon(
                            style: filtersFirst
                                ? TextButton.styleFrom(
                                    backgroundColor: Theme.of(
                                      context,
                                    ).colorScheme.surfaceContainerLow,
                                    side: BorderSide(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.outlineVariant,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  )
                                : null,
                            onPressed: chooseTime,
                            icon: const Icon(Icons.schedule, size: 16),
                            label: Text(
                              summaryTools ? '時間' : planningTimeLabel,
                            ),
                          ),
                        ),
                        Expanded(
                          child: TextButton.icon(
                            style: filtersFirst
                                ? TextButton.styleFrom(
                                    backgroundColor: Theme.of(
                                      context,
                                    ).colorScheme.surfaceContainerLow,
                                    side: BorderSide(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.outlineVariant,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  )
                                : null,
                            onPressed: resultPreferences,
                            icon: const Icon(Icons.tune, size: 16),
                            label: Text(
                              summaryTools ? '運具偏好' : _journeyModes[filter],
                            ),
                          ),
                        ),
                        if (summaryTools &&
                            mapLegs.any((leg) => _points(leg).length >= 2))
                          Expanded(
                            child: TextButton.icon(
                              onPressed: () => _openRouteGuide(
                                context,
                                mapLegs,
                                result?['source'] == 'Demo',
                              ),
                              icon: const Icon(Icons.map_outlined, size: 16),
                              label: const Text('地圖'),
                            ),
                          ),
                      ],
                    ),
                    if (inlinePlan)
                      Row(
                        children: [
                          Expanded(child: _SectionBand('推薦路線（${rows.length}）')),
                          Text(planningTimeLabel),
                          TextButton.icon(
                            onPressed:
                                !mapLegs.any((l) => _points(l).length >= 2)
                                ? null
                                : () => _openRouteGuide(
                                    context,
                                    mapLegs,
                                    result?['source'] == 'Demo',
                                  ),
                            icon: const Icon(Icons.map_outlined),
                            label: const Text('地圖'),
                          ),
                        ],
                      ),
                    if (filtersFirst || inlinePlan)
                      SizedBox(height: inlinePlan ? 12 : 8),
                    if (filtersFirst || inlinePlan) sorting(),
                  ],
                ),
              ),
              if ((summaryTools && filter == 0) || inlinePlan)
                const SizedBox(height: 10)
              else if (summaryTools && filter == 1)
                Container(
                  color: Theme.of(context).brightness == Brightness.light
                      ? const Color(0xffd9f0f0)
                      : Theme.of(context).colorScheme.primaryContainer,
                  padding: const EdgeInsets.symmetric(
                    vertical: 10,
                    horizontal: 16,
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.directions_bus_outlined, size: 18),
                      SizedBox(width: 8),
                      Expanded(child: Text('僅顯示公車方案 · 含轉乘步行')),
                    ],
                  ),
                )
              else if (filter == 2 &&
                  sort != 'LEAST_WALK' &&
                  result?['fallback'] != true)
                Container(
                  color: Theme.of(context).brightness == Brightness.light
                      ? const Color(0xffd9f0f0)
                      : Theme.of(context).colorScheme.primaryContainer,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 11.5,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.directions_walk, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '趕車評估以你的步行速度 ${[60, 75, 90][widget.owner.speed]} 公尺／分鐘計算。並請預留進站、下月台時間。',
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                )
              else if (filtersFirst && sort != 'LEAST_WALK')
                const SizedBox(height: 14)
              else if (result?['fallback'] != true)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          [
                            if (demoResults) '示範資料',
                            filter == 1
                                ? '僅顯示公車方案'
                                : filter == 2
                                ? '僅顯示軌道方案 · 含轉乘步行'
                                : timeMode == 'arrival' && planned != null
                                ? '${_hm(planned)} 前抵達 · ${rows.length} 個方案'
                                : sort == 'LEAST_WALK'
                                ? '步行由少到多 · 兩端直線估算'
                                : widget.owner.preferLifts
                                ? '優先使用電梯／手扶梯'
                                : _sortLabels[sort]!,
                          ].join(' · '),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      TextButton(
                        onPressed: resultPreferences,
                        child: const Text('更多偏好'),
                      ),
                    ],
                  ),
                ),
            ] else if (mode == 0)
              Row(
                children: [
                  Expanded(
                    child: _SelectionBar(
                      routeSummary
                          ? const ['去程', '返程', '車輛位置']
                          : const ['去程', '返程'],
                      direction,
                      (i) {
                        if (i == 2) {
                          openLiveDetail();
                          return;
                        }
                        setState(() {
                          clearStop();
                          direction = i;
                        });
                      },
                      inset: true,
                    ),
                  ),
                  IconButton(
                    tooltip: '搜尋此方向站牌',
                    icon: Icon(
                      searchStops || stopSearch.text.isNotEmpty
                          ? Icons.close
                          : Icons.search,
                    ),
                    onPressed: () => setState(() {
                      if (searchStops || stopSearch.text.isNotEmpty) {
                        clearStop();
                      } else {
                        searchStops = true;
                      }
                    }),
                  ),
                ],
              ),
            if (bus)
              SizedBox(
                height: mode == 0
                    ? 6
                    : mode == 2
                    ? 20
                    : 15,
              ),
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
            if (result == null) ...boardTools,
            if (bus &&
                mode == 0 &&
                result != null &&
                (searchStops || stopSearch.text.isNotEmpty))
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: TextField(
                  autofocus: searchStops,
                  controller: stopSearch,
                  onChanged: (_) => setState(() => selectedUid = null),
                  decoration: InputDecoration(
                    isDense: true,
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
            ] else if (result == null)
              const LinearProgressIndicator()
            else ...[
              if (!bus && pendingAlerts.isNotEmpty)
                _InfoStrip(
                  '尚無已核實的替代方案，保留原候選供確認。\n${pendingAlerts.take(3).join("、")}',
                ),
              if (result['uncheckedSystems'] case final List systems
                  when !bus && systems.isNotEmpty)
                _InfoStrip(
                  '部分營運公告尚未核實（${systems.map((s) => switch (s) {
                    "Taipei" => "臺北公車",
                    "NewTaipei" => "新北公車",
                    "NTMC" => "環狀線",
                    _ => s,
                  }).join("、")}），請留意現場資訊。',
                ),
              if (stale ||
                  result['fallback'] == true ||
                  (bus || result['source'] == 'Demo' && !demoResults) &&
                      !(bus &&
                          mode == 0 &&
                          result['source'] == 'Demo' &&
                          !widget.owner.preview) &&
                      !(stationHeader && result['source'] == 'Demo'))
                _InfoStrip(
                  icon: stale || result['fallback'] == true
                      ? Icons.cloud_off_outlined
                      : Icons.info_outline,
                  stale
                      ? (!bus &&
                                rows.isNotEmpty &&
                                rows.every((r) => r['badgeType'] == 'MAAS')
                            ? '即時資料無法更新，以下為表定行程，請以站內看板為準。'
                            : '資料延遲 · 請下拉更新')
                      : result['source'] == 'Demo'
                      ? result['fallback'] == true
                            ? '示範資料 · 即時資料無法更新，以下為表定行程，請以站內看板為準。'
                            : '示範資料 · 僅供功能驗證'
                      : result['cached'] == true ||
                            rows.any((r) => r['status'] == 'CACHED')
                      ? '快取資料 · ${taipei(result['fetched'] ?? receivedAt.toUtc().toIso8601String())} 取得'
                      : result['retryAfterSeconds'] != null
                      ? 'TDX 查詢額度暫時用完，部分資料待更新。'
                      : result['fallback'] == true
                      ? (!bus &&
                                rows.isNotEmpty &&
                                rows.every((r) => r['badgeType'] == 'MAAS')
                            ? '即時資料暫時無法更新，以下為表定行程，請以現場資訊為準。'
                            : '部分資料暫時無法更新，請稍後重試')
                      : 'TDX · 到站快照，請下拉更新',
                  status: stale || result['fallback'] == true
                      ? _TransitStatus.tight
                      : null,
                ),
              const SizedBox(height: 6),
              if (rows.isEmpty && !bus && result['retryAfterSeconds'] != null)
                TextButton(onPressed: load, child: const Text('重新載入'))
              else if (rows.isEmpty && !bus)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: _CaptainPanel(
                    filter == 1 && planned != null ? '這個時段查無公車路線' : '查無符合條件的路線',
                    '已保留起點和終點，可以改搭其他運具，或往前調整時間。',
                    [
                      if (filter != 0)
                        FilledButton(
                          onPressed: () {
                            filter = 0;
                            load();
                          },
                          child: const Text('改用全部運具'),
                        ),
                      OutlinedButton.icon(
                        onPressed: chooseTime,
                        icon: const Icon(Icons.schedule),
                        label: const Text('調整出發時間'),
                      ),
                      TextButton(
                        onPressed: () => setState(() => showingResults = false),
                        child: const Text('調整搜尋條件'),
                      ),
                    ],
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
              if (bus && mode != 0) ...[
                if (stationHeader && mode == 2)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: boardTools.first,
                  ),
                if (mode == 2 && visibleRows.isNotEmpty)
                  Card(
                    clipBehavior: Clip.antiAlias,
                    margin: EdgeInsets.zero,
                    child: Column(
                      children: [
                        if (MediaQuery.sizeOf(context).width >= 360 &&
                            MediaQuery.textScalerOf(context).scale(14) <= 17 &&
                            visibleRows.every(
                              (row) => row["scheduled"] != null,
                            ))
                          const Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            child: Row(
                              children: [
                                SizedBox(width: 58, child: Text('開車')),
                                Expanded(flex: 4, child: Text('車種')),
                                Expanded(flex: 5, child: Text('開往')),
                                Text('狀態'),
                              ],
                            ),
                          ),
                        for (final row in visibleRows) ...[
                          const Divider(height: 1),
                          railRow(row),
                        ],
                      ],
                    ),
                  )
                else if (pairedMetro) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final row in rows.take(2))
                        Expanded(child: railRow(row, compact: true)),
                    ],
                  ),
                  for (final row in visibleRows.skip(2)) railRow(row),
                ] else
                  for (final row in visibleRows) railRow(row),
                if (mode == 1)
                  const _SectionBand('車站資訊')
                else
                  const SizedBox(height: 14),
                Card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (stationHeader && mode == 2 && hub != null)
                        ListTile(
                          leading: const _ModeIcon(Icons.alt_route),
                          title: const Text('用這座車站建立接力'),
                          subtitle: Text('從${hub['label']}出發 · 規劃轉乘與步行'),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () {
                            final owner = widget.owner;
                            owner.route(
                              hub,
                              samePoint(hub, owner.destination)
                                  ? owner.origin
                                  : owner.destination,
                            );
                          },
                        ),
                      if (stationHeader && mode == 2)
                        stationFacilities(stationName, visibleRows),
                      for (final (i, tool)
                          in boardTools
                              .skip(
                                stationHeader && mode == 2
                                    ? 1
                                    : stationHeader && mode == 1
                                    ? 2
                                    : 0,
                              )
                              .indexed) ...[
                        if (stationHeader && mode == 1 && i == 0)
                          stationFacilities(stationName, visibleRows),
                        if (i > 0 || stationHeader && mode == 2)
                          const Divider(height: 1),
                        tool,
                      ],
                    ],
                  ),
                ),
                if (transfers.any(
                  (t) => mode != 1 || t.$1 != 1 || !stationHeader,
                )) ...[
                  const _SectionBand('可轉乘'),
                  Card(
                    child: Column(
                      children: [
                        for (final (system, id, name) in transfers)
                          if (mode != 1 || system != 1 || !stationHeader)
                            interchange(system, id, name),
                      ],
                    ),
                  ),
                ],
              ],
              if (!bus)
                for (final (i, row) in rows.indexed)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: option(
                      row,
                      awards: [
                        for (final item in winners.entries)
                          if (identical(item.value, row)) item.key,
                      ],
                      compact: inlinePlan,
                      highlighted: inlinePlan && i == 0,
                    ),
                  )
              else if (mode == 0 && rows.isNotEmpty)
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (final (i, row) in rows.indexed)
                        busRow(row, first: i == 0, last: i == rows.length - 1),
                    ],
                  ),
                ),

              if (bus && mode == 0 && result['serviceSpan'] is String)
                _InfoStrip(result['serviceSpan'], icon: Icons.schedule),
              if (bus && mode == 0)
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 6,
                  children: routeSummary
                      ? boardTools.skip(1).toList()
                      : boardTools,
                ),
              if (!bus && rows.isNotEmpty && result['source'] != 'Demo')
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
                  child: Text(
                    rows.every((r) => r['liveBoard'] == true)
                        ? 'TDX 公車即時資料 · ${_hm(receivedAt)} 更新'
                        : 'TDX · MaaS 表定規劃與公車即時直達 · ${_hm(receivedAt)} 更新',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
            ],
          ],
        ),
      ),
    );
    if (bus) {
      return Scaffold(
        appBar: stationHeader || mode == 0 && !widget.owner.preview
            ? AppBar(
                leading: IconButton(
                  tooltip: '回到附近看板',
                  icon: const Icon(Icons.arrow_back),
                  onPressed: () => changeBoard(-1),
                ),
                titleSpacing: 0,
                toolbarHeight: _v11ToolbarHeight(context),
                title: ListTile(
                  contentPadding: EdgeInsets.zero,
                  textColor: Colors.white,
                  onTap: pickBoard,
                  title: Text(
                    mode == 1 ? stationName : boardName,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    mode == 0
                        ? '公車 · ${direction == 0 ? "去程" : "返程"}${result?["source"] == "Demo" ? " · 示範資料" : ""}'
                        : '${mode == 2 ? "臺鐵" : "捷運"} · $station${result?["source"] == "Demo" ? " · 示範資料" : ""}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                actions: [
                  IconButton(
                    tooltip: mode == 0 ? '選擇路線' : '選擇車站',
                    onPressed: pickBoard,
                    icon: const Icon(Icons.search),
                  ),
                  IconButton(
                    tooltip: '更新',
                    onPressed: load,
                    icon: const Icon(Icons.refresh),
                  ),
                  PopupMenuButton<int>(
                    tooltip: '切換看板',
                    onSelected: (i) {
                      if (i == 3) {
                        _openOfficialTransit(
                          context,
                          widget.owner,
                          mode: mode,
                          selection: station,
                        );
                      } else {
                        changeBoard(i);
                      }
                    },
                    itemBuilder: (_) => [
                      if (mode == 2)
                        const PopupMenuItem(value: 3, child: Text('官方全日班表與票價')),
                      for (final (i, n) in ['附近', '公車', '捷運', '臺鐵'].indexed)
                        PopupMenuItem(value: i - 1, child: Text(n)),
                    ],
                  ),
                ],
              )
            : widget.plannerBar,
        body: Listener(onPointerDown: (_) => _touch(), child: content),
      );
    }
    final key = pairKey(origin, destination);
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: _v11ToolbarHeight(context),
        titleSpacing: 0,
        leading: inlinePlan
            ? IconButton(
                tooltip: '修改搜尋條件',
                icon: const _StationMaster(width: 34),
                onPressed: () => setState(() => showingResults = false),
              )
            : IconButton(
                tooltip: '修改搜尋條件',
                icon: const Icon(Icons.arrow_back),
                onPressed: () => setState(() => showingResults = false),
              ),
        title: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              inlinePlan
                  ? '路線規劃'
                  : "${origin['label']} → ${destination['label']}",
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            if (result?['excluded'] case final Map excluded
                when excluded.isNotEmpty)
              Tooltip(
                message: excluded.values.toSet().join('、'),
                child: Text(
                  [
                    if (demoResults) '示範資料',
                    rows.isEmpty ? '目前沒有替代方案' : '已重新規劃',
                    '排除${excluded.values.toSet().take(3).join("、")}',
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
              )
            else
              Text(
                [
                  planningTimeLabel,
                  _journeyModes[filter],
                  if (demoResults &&
                      (summaryTools ||
                          inlinePlan ||
                          filtersFirst && rows.isEmpty))
                    '示範資料',
                  if (result != null) '${rows.length} 個方案',
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12),
              ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: '收藏起訖點',
            icon: Icon(
              widget.owner.saved.contains(key)
                  ? Icons.star
                  : Icons.star_outline,
            ),
            onPressed: () => widget.owner.togglePair(key),
          ),
          IconButton(
            tooltip: '更新',
            onPressed: load,
            icon: const Icon(Icons.refresh),
          ),
          if (widget.owner.activeRide != null)
            IconButton(
              tooltip: '繼續行程',
              onPressed: () => widget.owner.openRide(),
              icon: const Icon(Icons.directions_transit_filled),
            ),
        ],
      ),
      bottomNavigationBar: sort == 'LEAST_WALK'
          ? null
          : rows.isEmpty || inlinePlan || result?['fallback'] == true
          ? widget.owner.navigation(context)
          : Material(
              color: Theme.of(context).colorScheme.surface,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: FilledButton.tonal(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 50),
                        ),
                        onPressed: () => shiftTime(-10),
                        child: const Text('較早'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 50),
                        ),
                        onPressed: chooseTime,
                        child: Text(
                          planned == null
                              ? '${_hm(appNow())} 出發'
                              : planningTimeLabel,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.tonal(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 50),
                        ),
                        onPressed: () => shiftTime(10),
                        child: const Text('較晚'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
      body: content,
    );
  }
}
