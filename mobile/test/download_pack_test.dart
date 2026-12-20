import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final wall = DateTime.utc(2026, 12, 17, 2);
  late SharedPreferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'offlineDays': 2,
      'offlinePlan': [
        for (final (system, id) in [
          ('TRTC', 'BL12'),
          ('TRA', '1000'),
          ('BUS', 'Taipei/212夜'),
        ])
          jsonEncode({'system': system, 'id': id, 'label': system}),
      ],
    });
    prefs = await SharedPreferences.getInstance();
  });
  Json response(String path) => {
    'source': 'Tdx',
    'date': Uri.parse(path).queryParameters['date'],
    'rows': [
      {'time': '00:15'},
    ],
  };
  test('背景班表 12 小時前不取用額度，到期重抓，失敗保留舊檔', () async {
    final first = DateTime.utc(2026, 12, 16, 18);
    var count = 0;
    Future<Json> query(String path, Json? body) async {
      count++;
      if (count > 6) throw Exception('offline');
      return response(path);
    }

    for (final seconds in [0, 43199, 43200]) {
      await downloadPack(
        prefs,
        query,
        wall,
        automatic: true,
        checkedAt: first.add(Duration(seconds: seconds)),
      );
      expect(count, seconds < 43200 ? 6 : 12);
    }
    expect(
      prefs.getKeys().where((s) => s.startsWith('official-schedule')),
      hasLength(6),
    );
  });
  test('先取各站當日再取次日，臺鐵以日曆日查詢，背景跳過有效快取', () async {
    final paths = <String>[];
    Future<Json> query(String path, Json? body) async {
      paths.add(path);
      return response(path);
    }

    expect(await downloadPack(prefs, query, wall), contains('6/6'));
    expect(paths[0], contains('TRTC/BL12/schedule?date=2026-12-16'));
    expect(paths[1], contains('TRA/1000/schedule?date=2026-12-17'));
    expect(
      paths[2],
      contains('bus/Taipei/212%E5%A4%9C/schedule?date=2026-12-16'),
    );
    expect(paths[4], contains('2026-12-18'));
    await downloadPack(prefs, query, wall, automatic: true);
    expect(paths.length, 6);
  });
  test('拒收錯日、示範、無班、錯誤時間與斷線資料，繼續處理其餘班表', () async {
    var i = 0;
    final result = await downloadPack(
      prefs,
      (p, b) async => switch (i++) {
        0 => {...response(p), 'date': '2020-01-01'},
        1 => {...response(p), 'source': 'Demo'},
        2 => {...response(p), 'rows': []},
        3 => {
          ...response(p),
          'rows': [
            {'time': '25:61'},
          ],
        },
        4 => throw Exception(),
        _ => response(p),
      },
      wall,
    );
    expect(result, contains('1/6'));
    expect(
      prefs.getKeys().where((k) => k.startsWith('official-schedule')),
      hasLength(1),
    );
  });
  test('換日清除整批舊檔，保留手動下載與失敗站點', () async {
    const key = 'official-schedule-v1/TRTC/BL12/2026-12-16/false';
    await saveSchedule(prefs, key, {
      'date': '2026-12-16',
      'rows': [
        {'time': '00:10'},
      ],
    });
    await downloadPack(prefs, (p, b) async => response(p), wall);
    await downloadPack(
      prefs,
      (p, b) async => p.contains('/TRA/') ? throw Exception() : response(p),
      wall.add(const Duration(days: 3)),
    );
    expect(prefs.containsKey(key), isTrue);
    expect(
      prefs.containsKey('official-schedule-v1/TRTC/BL12/2026-12-17/false'),
      isFalse,
    );
    expect(
      prefs.containsKey('official-schedule-v1/TRA/1000/2026-12-17/false'),
      isTrue,
    );
  });
  test('首次排程啟動前已持久化開關，失敗時復原', () async {
    final snapshots = <bool?>[];
    final enabled = await configureOfflineUpdates(prefs, true, (value) async {
      await prefs.reload();
      snapshots.add(prefs.getBool('offlineAuto'));
      return value;
    });
    expect(enabled, isTrue);
    expect(snapshots, [true]);
    expect(
      await configureOfflineUpdates(prefs, false, (_) async => false),
      isFalse,
    );
    await prefs.reload();
    expect(prefs.getBool('offlineAuto'), isTrue);
    expect(
      await configureOfflineUpdates(prefs, false, (_) async => true),
      isTrue,
    );
    expect(prefs.getBool('offlineAuto'), isFalse);
  });

  test('額度冷卻期間不發出查詢', () async {
    await prefs.setInt(
      'offlineRetry',
      DateTime.now().millisecondsSinceEpoch + 60000,
    );
    expect(
      await downloadPack(prefs, (p, b) => fail('發出多餘請求'), wall),
      contains('額度暫停'),
    );
  });
}
