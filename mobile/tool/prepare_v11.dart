// Run from mobile/. Build a disposable entry point without changing the release app.
import 'dart:io';

void main() {
  final dir = Directory('build/v11')..createSync(recursive: true);
  final src = File('lib/main.dart').readAsStringSync();
  for (final match in RegExp("part '([^']+)';").allMatches(src)) {
    File('lib/${match[1]}').copySync('${dir.path}/${match[1]}');
  }
  File('${dir.path}/main.dart').writeAsStringSync(
    "import 'dart:ui' as ui;\nimport 'package:flutter/rendering.dart';\n"
    "${src.replaceFirst('void> main(', 'void> productionMain(')}\n"
    "${File('tool/v11_capture.dart.txt').readAsStringSync()}",
  );
}
