// Run explicitly with the loopback router active. No user coordinates or API keys.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart';

void main() {
  test('臺北市區路網回傳可解析的雙向步行路徑，保留室內轉乘時間', () async {
    final client = HttpClient()..findProxy = (_) => 'DIRECT';
    addTearDown(() => client.close(force: true));
    final a = place('西門', 25.04219, 121.50812);
    final b = place('北門', 25.04936, 121.51020);
    String xy(Json p) => "${p['lng']},${p['lat']}";
    for (final (from, to) in [(a, b), (b, a)]) {
      final url = Uri.parse(
        'http://127.0.0.1:55146/route/v1/foot/${xy(from)};${xy(to)}?steps=true&geometries=geojson&overview=full',
      );
      final req = await client.getUrl(url);
      req.followRedirects = false;
      final res = await req.close().timeout(const Duration(seconds: 10));
      expect(res.statusCode, 200);
      final result = jsonDecode(await utf8.decoder.bind(res).join());
      final route = parseFootRoute(result, from, to);
      final seconds = (route['minutes'] as int) * 60;
      expect(seconds, greaterThan(180));
      expect(route['steps'], isNotEmpty);
      expect(transferWalkSeconds({'minutes': 3, 'footPath': route}), seconds);
      expect(
        transferWalkSeconds({
          'minutes': route['minutes'] + 2,
          'footPath': route,
        }),
        seconds + 120,
      );
      // ignore: avoid_print
      print(
        'meters=${route["meters"]} minutes=${route["minutes"]} steps=${route["steps"].length}',
      );
    }
  });
}
