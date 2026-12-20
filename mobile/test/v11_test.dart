import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart' as app;

void main() {
  test('全部站點及八方向折線', () {
    expect(app.railLayout.length, 164);
    expect(
      app.railLines.values.expand((l) => l).toSet(),
      app.railLayout.keys.toSet(),
    );
    for (final line in app.railLines.entries) {
      final path = app.railStroke(line.value).toList();
      for (int i = 1; i < path.length; i++) {
        final d = path[i] - path[i - 1];
        expect(
          d.dx == 0 || d.dy == 0 || d.dx.abs() == d.dy.abs(),
          true,
          reason: '${line.key} $d',
        );
      }
    }
  });
  testWidgets('S07 台北車站依重播紀錄顯示班次，不額外推算短線', (t) async {
    final saved = app.transitData;
    addTearDown(() => app.transitData = saved);
    app.transitData = app.TransitData(app.DataMode.replay, 'S07');
    final data = await app.transitData.query('rail/TRTC/BL12', null);
    expect((data['stops'] as List).map((s) => s['etaSeconds']), [180, 120]);
  });
  test('站號與示範班次一致', () async {
    final stops =
        (await app.previewQuery('rail/TRTC/R26', null))['stops'] as List;
    expect(stops.first['name'], '竹圍');
    expect(stops.first['stationId'], 'R26');
    expect(stops.map((r) => r['destination']), contains('淡水'));
    final trains =
        (await app.previewQuery('rail/TRA/0960', null))['stops'] as List;
    expect(trains.first['name'], '汐止');
    expect(trains.map((r) => app.railDirection('0960', r)), ['北上', '南下']);
  });
  test('抵達分享只包含時間和目標差異', () {
    final now = app.appNow();
    expect(app.arrivalMessage(now, null), startsWith('預計 '));
    expect(app.arrivalMessage(now, null, done: true), isNot(contains('預計')));
    expect(
      app.arrivalMessage(now, now.subtract(const Duration(minutes: 5))),
      contains('晚 5 分'),
    );
  });
  testWidgets('站號定位、起訖、全圖、交換及清除', (t) async {
    t.view.physicalSize = const Size(320, 690);
    t.view.devicePixelRatio = 1;
    addTearDown(() {
      t.view.resetPhysicalSize();
      t.view.resetDevicePixelRatio();
    });
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: app.NetworkPage(plan: (_, _) {}, railPreview: app.previewQuery),
        ),
      ),
    );
    Future<void> tap(String s) async {
      final f = find.text(s).first;
      await t.ensureVisible(f);
      await t.tap(f);
      await t.pumpAndSettle();
    }

    Future<void> search(String code, String name) async {
      await tap('搜尋站名或站號');
      await t.enterText(find.byType(TextField), code);
      await t.pumpAndSettle();
      await tap(name);
    }

    await search('R26', '竹圍');
    await tap('設為起點');
    await search('A13', '機場第二航廈');
    await tap('A13 班次');
    expect(find.text('往 老街溪'), findsOneWidget);
    Navigator.pop(t.element(find.text('往 老街溪')));
    await t.pumpAndSettle();
    await tap('設為終點');
    await tap('全圖');
    expect(find.textContaining('次轉乘'), findsOneWidget);
    await t.tap(find.byTooltip('交換起迄站'));
    await t.pumpAndSettle();
    expect(
      t.getCenter(find.text('竹圍')).dx,
      greaterThan(t.getCenter(find.text('機場第二航廈')).dx),
    );
    await tap('清除起訖');
    expect(find.textContaining('次轉乘'), findsNothing);
  });
}
