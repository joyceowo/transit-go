import 'dart:convert';
import 'dart:io';

// Allowlist only arrival offsets. Never copy labels, credentials, coordinates,
// request URLs or raw payloads into the repository.
Map<String, dynamic> projectBoard(Map<String, dynamic> board) {
  final etas = <int>[
    for (final row in (board['stops'] as List).whereType<Map>())
      if (row['etaSeconds'] case final int seconds
          when seconds >= 0 && seconds <= 86400)
        (seconds / 60).ceil(),
  ]..sort();
  if (etas.isEmpty) throw const FormatException('缺少有效到站時間');
  return {'title': '已錄製到站時間', 'recordedEtas': etas.take(80).toList()};
}

Future<void> main(List<String> args) async {
  if (args.length != 2 || !RegExp(r'^R[0-9]{2}$').hasMatch(args[0])) {
    throw const FormatException(
      'dart run tool/record_replay.dart R01 <approved-board.json>',
    );
  }
  final catalog = File('assets/replay/v1.json');
  final data = jsonDecode(await catalog.readAsString()) as Map;
  final scenes = data['scenarios'] as Map;
  if (data['version'] != 1 || scenes.containsKey(args.first)) {
    throw const FormatException('版本不符或編號已使用');
  }
  final board = jsonDecode(await File(args.last).readAsString());
  scenes[args.first] = projectBoard(board);
  await catalog.writeAsString(
    '${const JsonEncoder.withIndent('  ').convert(data)}\n',
  );
}
