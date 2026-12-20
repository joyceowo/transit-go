import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart' as app;
import 'package:shared_preferences/shared_preferences.dart';

import '../tool/record_replay.dart';

class InvalidBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => ByteData(1);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('錄製只保留到站分鐘數，不保存個資或 Token', () {
    final sanitized = projectBoard({
      'access_token': 'secret',
      'address': 'private',
      'stops': [
        {'name': 'private', 'lat': 25.12, 'lng': 121.123, 'etaSeconds': 301},
        {'etaSeconds': 60},
        {'etaSeconds': -1},
      ],
    });
    expect(sanitized, {
      'title': '已錄製到站時間',
      'recordedEtas': [1, 6],
    });
  });
  test('原生背景連線入口需檢查建置模式，App Group 分離', () {
    const base = 'android/app/src/main/kotlin/tw/greenway/greenway/';
    for (final file in ['StopWidget', 'TransferMonitor', 'OfflineJob']) {
      final source = File('$base$file.kt').readAsStringSync();
      final guard = source.indexOf('!BuildConfig.TRANSIT_LIVE');
      expect(guard, greaterThanOrEqualTo(0));
      expect(
        guard,
        lessThan(
          source.indexOf(
            file == 'OfflineJob' ? 'FlutterEngine(this' : '.openConnection()',
          ),
        ),
      );
    }
    for (final file in [
      'LastServiceJob',
      'LastServiceReceiver',
      'CommuteReceiver',
    ]) {
      expect(
        File('$base$file.kt').readAsStringSync(),
        isNot(contains('openConnection(')),
      );
    }
    final widget = File('ios/StopWidget/StopWidget.swift').readAsStringSync();
    expect(widget, contains('guard transitLive'));
    expect(
      widget.indexOf('guard transitLive'),
      lessThan(widget.indexOf('URLSession.shared')),
    );
    expect(
      File('ios/Runner/AppDelegate.swift').readAsStringSync(),
      contains('guard transitLive'),
    );
    final project = File(
      'ios/Runner.xcodeproj/project.pbxproj',
    ).readAsStringSync();
    expect(
      'TRANSIT_GROUP = group.tw.greenway.greenway.dev;'
          .allMatches(project)
          .length,
      4,
    );
    expect(
      'TRANSIT_GROUP = group.tw.greenway.greenway;'.allMatches(project).length,
      2,
    );
  });
  const path = 'journey/realtime-board';
  const body = {
    'origin': {'label': '臺北車站', 'lat': 25.0458, 'lng': 121.5173},
    'destination': {'label': '台北101／世貿', 'lat': 25.0339, 'lng': 121.5645},
    'modes': ['BUS', 'METRO'],
  };

  test('20 個情境使用本機資料，含錯誤、轉乘、過期與大量班次', () async {
    expect(app.transitData.mode, app.DataMode.replay);
    final clock = app.ReplayClock(DateTime.utc(2026, 12, 17))..pause();
    app.replayClock = clock;
    addTearDown(() => app.replayClock = null);
    for (var i = 1; i <= 20; i++) {
      final id = 'S${i.toString().padLeft(2, '0')}';
      final data = app.TransitData(app.DataMode.replay, id);
      final spec = await data.load();
      if (i == 14 || i == 15) {
        await expectLater(data.query(path, body), throwsFormatException);
        continue;
      }
      final response = await data.query(path, body);
      final rows = response['candidates'] as List;
      expect(response['scenario'], id);
      expect(rows.length, {6: 2, 7: 4, 11: 0, 20: 80}[i] ?? 1);
      if (i == 2) expect(spec['home'], true);
      if (i >= 3 && i <= 6) {
        expect(
          rows[0]['catchability']['etaSeconds'],
          [60, 300, 900, -60][i - 3],
        );
      }
      if (i == 8 || i == 9) {
        final modes = (rows[0]['legs'] as List).map((l) => l['mode']).toList();
        expect(
          modes.sublist(2, 4),
          i == 8 ? ['BUS', 'METRO'] : ['METRO', 'BUS'],
        );
      }
      if (i == 10) expect(spec['start'], contains('23:57'));
      if (i == 12) expect(rows[0]['legs'][2]['lowFloor'], true);
      if (i == 13) expect(response['fallback'], true);
      if (i == 16) {
        expect(
          clock
              .now()
              .difference(DateTime.parse(rows[0]['catchability']['updatedAt']))
              .inSeconds,
          120,
        );
      }
      if (i == 17) expect(rows[0]['legs'][2]['from'].length, greaterThan(15));
      if (i == 18) expect(spec['fresh'], true);
      if (i == 19) expect(spec['denied'], true);
    }
  });

  test('缺少、損壞與未收錄資料不切換 Live', () async {
    await expectLater(
      app.TransitData(app.DataMode.replay, 'absent').query(path, body),
      throwsFormatException,
    );
    await expectLater(
      app.TransitData(
        app.DataMode.replay,
        'S01',
        bundle: InvalidBundle(),
      ).load(),
      throwsFormatException,
    );
    await expectLater(app.api('missing', null), throwsFormatException);
    expect(
      (await app.TransitData(
        app.DataMode.mock,
        '',
      ).query(path, body))['source'],
      'Demo',
    );
    final audit = app.TransitAudit();
    expect(() => audit.beforeNetwork('journey/test'), throwsStateError);
    expect(audit.unexpected, 1);
    expect(audit.verifyOffline, throwsStateError);
  });

  test('僅快取模式保留來源時間，90 秒後拒絕到站建議', () async {
    const board = 'bus/Taipei/307';
    final now = DateTime.now().toUtc();
    final raw = jsonEncode({
      'at': now.toIso8601String(),
      'value': {
        'stops': [
          {'updatedAt': now.toIso8601String()},
        ],
      },
    });
    SharedPreferences.setMockInitialValues({'board.v1.$board': raw});
    final cache = app.TransitData(app.DataMode.cacheOnly, '');
    expect((await cache.query(board, null))['cached'], true);
    await expectLater(
      cache.query('bus/Taipei/235', null),
      throwsFormatException,
    );
    await expectLater(cache.query(path, body), throwsFormatException);
    expect(
      () => app.TransitData.readBoardCache(
        raw,
        now.add(const Duration(seconds: 90)),
      ),
      throwsFormatException,
    );
    expect(
      () => app.TransitData.readBoardCache('{', now),
      throwsFormatException,
    );
  });

  test('重播可暫停、快轉跨日、重置與恢復', () {
    final clock = app.ReplayClock(DateTime(2026, 12, 17, 23, 57))..pause();
    clock.reset();
    clock.advance(const Duration(minutes: 5));
    expect(clock.now(), DateTime(2026, 12, 18, 0, 2));
    clock.reset();
    expect(clock.now(), clock.start);
    clock.resume();
  });

  testWidgets('預設首頁重播與週期更新不連線', (tester) async {
    await tester.runAsync(() => app.transitData.load());
    await tester.pumpWidget(const app.GreenWay());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.textContaining('示範資料'), findsWidgets);
    await tester.pump(const Duration(seconds: 31));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.textContaining('示範資料'), findsWidgets);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('過期資料不提供可趕車保證', (tester) async {
    final data = app.TransitData(app.DataMode.replay, 'S16');
    await tester.runAsync(data.load);
    SharedPreferences.setMockInitialValues({
      '住家': jsonEncode(body['origin']),
      '公司': jsonEncode(body['destination']),
    });
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(app.GreenWay(query: data.query, prefs: prefs));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.textContaining('資料延遲'), findsWidgets);
    expect(find.textContaining('緩衝 '), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
