// Dedicated emulator package. Observe the actual periodic job without forcing it.
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:greenway/main.dart' as app;
import 'package:shared_preferences/shared_preferences.dart';

@pragma('vm:entry-point')
Future<void> refreshOffline() => app.refreshOffline();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('greenway/ride');
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getBool('offlineAuto') != true) {
    await prefs.setStringList('offlinePlan', [
      jsonEncode({'system': 'TRTC', 'id': 'BL07', 'label': '北捷 · 板橋'}),
    ]);
    final ok = await app.configureOfflineUpdates(
      prefs,
      true,
      (value) async =>
          await channel.invokeMethod<bool>('offlineAuto', {'enabled': value}) ??
          false,
    );
    if (!ok) throw StateError('Unable to schedule offline observation');
  }
  runApp(
    const MaterialApp(
      home: Scaffold(body: Center(child: Text('板橋班表 · 12 小時自動更新測試'))),
    ),
  );
}
