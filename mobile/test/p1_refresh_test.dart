import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart' as app;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final original = app.transitData;
  tearDown(() {
    app.transitData = original;
    app.replayNetwork = app.ReplayNetwork.normal;
    app.replayClock = null;
  });
  test('重播目錄與版本化 JSON 相同', () {
    expect(
      app.replayCatalog,
      jsonDecode(File('assets/replay/v1.json').readAsStringSync()),
    );
  });
  test('首頁依等待、閒置及故障狀態決定下次刷新', () {
    final now = DateTime.utc(2026, 12, 17);
    int? interval(
      int minutes, {
      bool idle = false,
      bool wait = false,
      bool failed = false,
    }) => app.refreshSeconds(
      now: now,
      next: now.add(Duration(minutes: minutes)),
      idle: idle,
      activelyWaiting: wait,
      failed: failed,
    );
    expect(interval(16), 60);
    expect(interval(10), 30);
    expect(interval(3, idle: true), isNull);
    expect(interval(3, idle: true, wait: true), 30);
    expect(interval(3, failed: true), 60);
    expect(interval(-1, idle: true, wait: true), isNull);
  });

  Future<void> open(WidgetTester t, {String id = 'S01'}) async {
    app.transitData = app.TransitData(app.DataMode.replay, id);
    await app.transitData.load();
    app.replayClock = app.ReplayClock(DateTime.utc(2026, 12, 17))
      ..pause()
      ..reset();
    await t.pumpWidget(const app.GreenWay());
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
  }

  testWidgets('面板切換 S16、暫停快轉、模擬斷線和 429 並恢復', (t) async {
    await open(t);
    Future<void> panel() async {
      await t.tap(find.byTooltip('離線測試面板'));
      await t.pumpAndSettle();
    }

    Future<void> apply() async {
      await t.tap(find.text('套用至接力首頁'));
      await t.pumpAndSettle();
    }

    await panel();
    await t.tap(find.text('+5 分'));
    await t.pump();
    expect(find.textContaining('08:05:00'), findsOneWidget);
    await t.tap(find.byType(DropdownButton<String>));
    await t.pumpAndSettle();
    final stale = find.textContaining('S16 ·');
    await t.scrollUntilVisible(
      stale,
      250,
      scrollable: find.byType(Scrollable).last,
    );
    await t.pumpAndSettle();
    await t.tap(stale.last);
    await t.pumpAndSettle();
    await apply();
    expect(find.textContaining('資料延遲'), findsWidgets);
    for (final (button, expected) in [
      ('斷線', '模擬斷線'),
      ('429 限流', '查詢次數已達上限'),
      ('正常', '資料延遲'),
    ]) {
      await panel();
      await t.tap(find.text(button));
      await apply();
      expect(find.textContaining(expected), findsWidgets);
    }
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('延遲情境滿兩秒才回應', (t) async {
    var done = false;
    final request = app.ReplayNetwork.slow.apply().then((_) => done = true);
    await t.pump(const Duration(milliseconds: 1999));
    expect(done, isFalse);
    await t.pump(const Duration(milliseconds: 1));
    expect(done, isTrue);
    await request;
  });
  testWidgets('背景暫停、90 秒失效、前景重查、模擬 24 小時閒置不輪詢', (t) async {
    await open(t);
    int calls() => app.transitAudit.sources['journey'] ?? 0;
    final initial = calls();
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    app.replayClock!.advance(const Duration(seconds: 89));
    await t.pump(const Duration(seconds: 89));
    expect(find.textContaining('資料延遲'), findsNothing);
    app.replayClock!.advance(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    expect(find.textContaining('資料延遲'), findsWidgets);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await t.pump(const Duration(minutes: 1));
    expect(calls(), initial);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump();
    expect(calls(), initial + 1);
    await t.pump(const Duration(minutes: 4));
    final idle = calls();
    app.replayClock!.advance(const Duration(hours: 24));
    await t.pump(const Duration(hours: 24));
    expect(calls(), idle);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('延遲中的相同查詢合併，切換方向仍取得新結果', (t) async {
    SharedPreferences.setMockInitialValues({
      '住家': jsonEncode(app.place('住家', 25.04, 121.5)),
      '公司': jsonEncode(app.place('公司', 25.03, 121.56)),
    });
    final prefs = await SharedPreferences.getInstance();
    final pending = Completer<app.Json>();
    int count = 0;
    await t.pumpWidget(
      app.GreenWay(
        prefs: prefs,
        query: (p, b) {
          count++;
          return pending.future;
        },
      ),
    );
    await t.pump();
    final refresh = t
        .widget<RefreshIndicator>(find.byType(RefreshIndicator))
        .onRefresh;
    await Future.wait([refresh(), refresh()]);
    expect(count, 1);
    await t.tap(find.text('返程'));
    await t.pump();
    expect(count, 2);
    pending.complete({'source': 'Tdx', 'candidates': <app.Json>[]});
    await t.pump();
    await t.pumpWidget(const SizedBox());
  });
}
