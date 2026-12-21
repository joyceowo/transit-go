import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('全新安裝可先操作首頁，偏好設定就緒後保留目前分頁並能儲存', (t) async {
    SharedPreferences.setMockInitialValues({});
    final pending = Completer<SharedPreferences>();
    await t.pumpWidget(FirstLaunch(preferences: pending.future));
    await t.pumpAndSettle();
    expect(find.text('找出我的接力'), findsOneWidget);
    await t.tap(find.widgetWithText(NavigationDestination, '規劃'));
    await t.pumpAndSettle();
    final settings = await SharedPreferences.getInstance();
    pending.complete(settings);
    await t.pumpAndSettle();
    expect(find.text('路線規劃'), findsOneWidget);
    await t.tap(find.widgetWithText(NavigationDestination, '我的'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('切換深淺色'));
    await t.pumpAndSettle();
    expect(settings.getBool('dark'), isTrue);
  });

  test('Android 分階段註冊涵蓋所有 Flutter 原生外掛，且沒有重複', () {
    const src = 'android/app/src/main';
    final generated = File(
      '$src/java/io/flutter/plugins/GeneratedPluginRegistrant.java',
    ).readAsStringSync();
    final activity = File(
      '$src/kotlin/tw/greenway/greenway/MainActivity.kt',
    ).readAsStringSync();
    final expected = RegExp(
      r'getPlugins\(\)\.add\(new ([\w.]+)\(',
    ).allMatches(generated).map((match) => match[1]!).toList();
    final registered = RegExp(
      r'\badd\(([\w.]+Plugin)\(\)\)',
    ).allMatches(activity).map((match) => match[1]!).toList();
    expect(expected, isNotEmpty);
    expect(registered, unorderedEquals(expected));
    expect(activity, isNot(contains('super.configureFlutterEngine(')));
  });
}
