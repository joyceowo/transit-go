part of 'main.dart';

const _sortLabels = {
  'FASTEST': '最快抵達',
  'EASIEST': '最少轉乘',
  'LEAST_WALK': '最少步行',
  'CHEAPEST': '最省錢',
};

num? journeyWalk(Json row) {
  if (row['walkMeters'] case final num meters) return meters;
  final start = row['boardingStop']?['walkMeters'];
  final end = row['alightingStop']?['walkMeters'];
  if (start is num && end is num) return start + end;
  final walks = (row['legs'] as List? ?? []).where((l) => l['mode'] == 'WALK');
  if (walks.isEmpty || walks.any((l) => l['meters'] is! num)) return null;
  return walks.fold<num>(0, (sum, leg) => sum + (leg['meters'] as num));
}

final _stationExits = (jsonDecode(_exitData) as Json).cast<String, List>();

// A platform change inside the same station does not need a street exit.
Iterable<({String station, bool entry, String? planned})> _streetEnds(
  List<Json> legs,
) sync* {
  final rides = legs.where(_rideLeg).toList();
  for (final (i, ride) in rides.indexed) {
    if (ride['mode'] != 'METRO') continue;
    for (final entry in [true, false]) {
      final points = _points(ride);
      final station = metroName(
        (entry ? ride['from'] : ride['to']) ??
            (points.isEmpty
                ? ''
                : _name(entry ? points.first : points.last, '')),
      );
      if (station.isEmpty) continue;
      final next = i + (entry ? -1 : 1);
      if (next >= 0 && next < rides.length) {
        final other = rides[next];
        if (other['mode'] == 'METRO' &&
            metroName(other[entry ? 'to' : 'from'] ?? '') == station) {
          continue;
        }
        if (other['mode'] != 'BUS' && other['mode'] != 'METRO') continue;
      }
      final index = legs.indexOf(ride);
      final adjacent = entry
          ? legs.take(index).toList().reversed
          : legs.skip(index + 1);
      String? planned;
      for (final leg in adjacent.takeWhile((l) => !_rideLeg(l))) {
        final stops = _points(leg);
        for (final p in entry ? stops.reversed : stops) {
          if (p['kind'] != 'entrance') continue;
          final name = _station(_name(p, '')).toUpperCase();
          final match = RegExp(
            r'(?:出口|^)(M?\d+[A-Z]?)$|(?<![A-Z0-9])(M?\d+[A-Z]?)號?出口$',
          ).firstMatch(name);
          if (match != null) {
            planned = match[1] ?? match[2];
            break;
          }
        }
        if (planned != null) break;
      }
      yield (station: station, entry: entry, planned: planned);
    }
  }
}

// A one-way escalator can lead into or out of a station depending on its level.
Map<String, String> _preferredExits(String station) {
  final exits = _stationExits[station]?[1] as Json? ?? {};
  final confirmed = _exits[station] ?? [];
  final choices = <String, String>{};
  for (final e in exits.entries) {
    final id = e.key.replaceFirst(RegExp('^出口'), '');
    // The station icon can refer to a connecting building's lift.
    if (e.value.contains('電梯') &&
        confirmed.contains(id == '單一出口' ? '單一' : id)) {
      choices[id] = '電梯';
    } else if (e.value.contains('向上及向下電扶梯')) {
      choices[id] = '雙向手扶梯';
    }
  }
  return choices;
}

List<String> exitSuggestions(List<Json> legs) {
  final hints = <String>[];
  for (final end in _streetEnds(legs)) {
    final choices = _preferredExits(end.station);
    final label = '${end.station}${end.entry ? "進站" : "出站"}';
    final planned = end.planned;
    if (planned != null && choices.containsKey(planned)) {
      hints.add('$label · 表定 $planned 出口有${choices[planned]}');
    } else if (choices.isNotEmpty) {
      final groups = <String>[];
      for (final type in ['電梯', '雙向手扶梯']) {
        final ids = choices.keys.where((id) => choices[id] == type);
        if (ids.isNotEmpty) groups.add('$type ${ids.join("、")}');
      }
      hints.add('$label · 建議出口 · ${groups.join(" ／ ")}');
    } else {
      hints.add('$label · 出口設備待確認');
    }
  }
  return hints;
}

List<Json> rankJourneys(List<Json> rows, String sort, bool preferLifts) {
  if (sort != 'LEAST_WALK' && !preferLifts) return rows;
  num primary(Json row) => switch (sort) {
    'LEAST_WALK' => journeyWalk(row) ?? double.infinity,
    'CHEAPEST' => row['price'] ?? row['fare']?['amount'] ?? double.infinity,
    'EASIEST' => row['transferCount'] ?? double.infinity,
    _ =>
      DateTime.tryParse(row['arrival'] ?? '')?.millisecondsSinceEpoch ??
          double.infinity,
  };
  int access(Json row) {
    if (!preferLifts) return 0;
    final ends = _streetEnds((row['legs'] as List? ?? []).cast<Json>());
    var match = false;
    for (final end in ends) {
      if (end.planned == null) continue;
      if (_preferredExits(end.station).containsKey(end.planned)) {
        match = true;
      } else if (_stationExits[end.station] != null) {
        return 1;
      }
    }
    return match ? -1 : 0;
  }

  final keys = [for (final row in rows) (primary(row), access(row))];
  final indices = List.generate(rows.length, (i) => i)
    ..sort((a, b) {
      final order = keys[a].$1.compareTo(keys[b].$1);
      if (order != 0) return order;
      final facilities = keys[a].$2.compareTo(keys[b].$2);
      return facilities != 0 ? facilities : a.compareTo(b);
    });
  return [for (final i in indices) rows[i]];
}
