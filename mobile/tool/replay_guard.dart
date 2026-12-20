import 'package:greenway/main.dart' as app;

Future<void> main() async {
  if (app.dataModeName != 'replay') throw StateError('Requires Replay');
  await app.main([]);
}
