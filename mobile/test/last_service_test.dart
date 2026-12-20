import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('22:30 顯示下一班自訂末班，跨日後過站轉入改道，04:00 清除', () async {
    SharedPreferences.setMockInitialValues({
      'myTimetable': [
        'broken',
        jsonEncode({'title': '晚班', 'first': 360, 'last': 1400}),
        jsonEncode({'title': '夜車', 'first': 400, 'last': 10}),
      ],
    });
    final prefs = await SharedPreferences.getInstance();
    String? at(int h, int m) =>
        returnCountdown(prefs, DateTime.utc(2026, 12, 17, h, m));
    expect(at(22, 29), isNull);
    expect(at(22, 30), '晚班 · 23:20 · 還有 50 分鐘');
    expect(at(23, 59), '夜車 · 00:10 · 還有 11 分鐘');
    expect(at(0, 10), contains('本分鐘發車'));
    expect(at(0, 11), contains('查替代路線'));
    expect(at(3, 59), contains('已過末班'));
    expect(at(4, 0), isNull);
  });
  test('離線首末班分清營運日、臺鐵發車日、停駛、班距時段', () {
    final rows = <Json>[
      {'time': '00:20'},
      {'time': '06:00'},
      {'time': '00:45', 'suspended': true},
    ];
    expect(offlineRange(rows, train: false), '首班 06:00 · 末班 次日 00:20');
    expect(offlineRange(rows, train: true), '首班 00:20 · 末班 06:00');
    rows.first['dayOffset'] = 1;
    expect(offlineRange(rows, train: true), '首班 06:00 · 末班 次日 00:20');
    expect(
      offlineRange([
        {'time': '23:00', 'end': '00:40', 'minMinutes': 10},
      ], train: false),
      contains('服務時段 23:00–次日 00:40'),
    );
    expect(offlineRange([rows.last], train: false), contains('沒有可用'));
  });
  testWidgets('一般鬧鐘需說明深度休眠風險，允許後不再引導', (t) async {
    var taps = 0;
    for (final exact in [false, true]) {
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LastAlertAccess(
              exact: exact,
              notifications: true,
              open: () => taps++,
            ),
          ),
        ),
      );
      if (!exact) {
        expect(find.textContaining('深度休眠'), findsOneWidget);
        await t.tap(find.text('設定精準鬧鐘'));
        expect(taps, 1);
      } else {
        expect(find.text('設定精準鬧鐘'), findsNothing);
        expect(find.textContaining('已使用精準鬧鐘'), findsOneWidget);
      }
    }
  });
  testWidgets('通知被封鎖時優先處理通知權限，不會顯示準備完成', (t) async {
    for (final exact in [false, true]) {
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LastAlertAccess(
              exact: exact,
              notifications: false,
              open: () {},
            ),
          ),
        ),
      );
      expect(find.text('末班提醒無法顯示'), findsOneWidget);
      expect(find.text('開啟通知設定'), findsOneWidget);
      expect(find.text('設定精準鬧鐘'), findsNothing);
      expect(find.textContaining('已使用精準鬧鐘'), findsNothing);
    }
  });

  TestWidgetsFlutterBinding.ensureInitialized();

  test('第一次啟用預留十分鐘，重開後保留新設定', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    expect(lastServiceMargin(prefs), 10);
    await rememberLastMargin(prefs);
    await prefs.setStringList('myTimetable', [
      jsonEncode({'title': '末班', 'first': 360, 'last': 10, 'lead': 10}),
    ]);
    await prefs.reload();
    expect(lastServiceMargin(prefs), 10);
    await prefs.setInt('lastMarginMinutes', 3);
    await rememberLastMargin(prefs);
    expect(lastServiceMargin(prefs), 3);
  });

  test('一般鬧鐘沿用舊版一分鐘預留與關閉偏好', () async {
    SharedPreferences.setMockInitialValues({
      'myTimetable': [
        jsonEncode({'title': '末班', 'first': 360, 'last': 10, 'lead': 10}),
      ],
    });
    final prefs = await SharedPreferences.getInstance();
    expect(lastServiceMargin(prefs), 1);
    await prefs.setBool('lastCushion', false);
    expect(lastServiceMargin(prefs), 0);
    await prefs.setBool('lastCushion', true);
    expect(lastServiceMargin(prefs), 1);
  });

  test('延長預留可停用，重載後保留，無效數值回復一分鐘', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    for (final n in [3, 5, 10]) {
      await prefs.setInt('lastMarginMinutes', n);
      await prefs.reload();
      expect(lastServiceMargin(prefs), n);
      await prefs.setBool('lastCushion', false);
      expect(lastServiceMargin(prefs), 0);
      await prefs.setBool('lastCushion', true);
    }
    await prefs.setInt('lastMarginMinutes', 90);
    expect(lastServiceMargin(prefs), 1);
  });
}
