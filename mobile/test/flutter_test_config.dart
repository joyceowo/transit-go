import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart' as app;

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  if (app.liveEnabled) throw StateError('Flutter tests cannot run in Live mode');
  tearDownAll(app.transitAudit.verifyOffline);
  await testMain();
}
