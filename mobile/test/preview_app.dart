import 'package:flutter/widgets.dart';
import 'package:greenway/main.dart' show GreenWay;
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  runApp(GreenWay(prefs: prefs, previewFirst: true));
}
