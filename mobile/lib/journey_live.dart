part of 'main.dart';

// Recheck imminent rides in sequence so a late arrival is reflected in the
// following transfer. Always send the original schedule for service matching.
extension on _JourneyDetailState {
  Future<void> verifyConnections() async {
    if (checking ||
        busy ||
        widget.demo ||
        plan.rides.isEmpty ||
        plan.row['liveBoard'] == true ||
        widget.owner.rideVisible) {
      return;
    }
    final original = plan;
    var updated = original;
    checking = true;
    try {
      for (final i in original.rides.asMap().keys) {
        final ride = original.rides[i];
        final depart = _time(ride['scheduledDepart'] ?? ride['depart']);
        final arrival = _time(ride['scheduledArrive'] ?? ride['arrive']);
        final now = DateTime.now().toUtc();
        if (depart == null ||
            arrival == null ||
            depart.isAfter(now.add(const Duration(minutes: 18)))) {
          break;
        }
        final ready = i == 0
            ? (_time(widget.request['depart']) ?? now)
            : _time(updated.rides[i - 1]['arrive'])!;
        final from = i == 0
            ? widget.origin
            : _points(updated.rides[i - 1]).last;
        final board = _points(ride).first, off = _points(ride).last;
        if (![from, board, off].every(_located)) continue;
        Json point(Json p) => {
          'lat': p['lat'],
          'lng': p['lng'],
          'label': p['name'] ?? '起點',
        };
        final response = await widget.query('journey/transfer', {
          'origin': point(from),
          'destination': widget.request['destination'],
          'secondsToAlight': ready.difference(now).inSeconds.clamp(0, 7200),
          'walkSeconds': updated.walkSeconds(i),
          'walkSpeedMode': widget.request['walkSpeedMode'],
          'modes': widget.request['modes'],
          'findAlternatives': true,
          'connection': {
            'mode': ride['mode'],
            'name': ride['name'],
            'headsign': ride['headsign'],
            'serviceNumber': ride['serviceNumber'],
            'city': ride['city'],
            'departure': depart.toIso8601String(),
            'arrival': arrival.toIso8601String(),
            'board': point(board),
            'alight': point(off),
          },
        });
        if (!mounted ||
            plan != original ||
            busy ||
            ModalRoute.of(context)?.isCurrent != true) {
          return;
        }
        if (response['source'] != 'Tdx' || response['assessment'] is! Json) {
          continue;
        }
        final assessment = response['assessment'] as Json;
        final checked = _time(response['checkedAt']) ?? DateTime.now().toUtc();
        if (DateTime.now().difference(checked).inSeconds > 90) continue;
        final basis = assessment['basis'];
        final suspended = basis == 'TDX_SUSPENDED';
        if (suspended && response['suspensionDetail'] is String) {
          message(response['suspensionDetail']);
        }
        final live =
            !suspended &&
            basis != null &&
            basis != 'SCHEDULE' &&
            assessment['live'] != null;
        final effective = live
            ? _time(assessment['effectiveDeparture']) ?? depart
            : depart;
        final delta = effective.difference(depart);
        final index = original.legs.indexOf(ride);
        final legs = List<Json>.of(updated.legs);
        legs[index] = {
          ...ride,
          'scheduledDepart': depart.toIso8601String(),
          'scheduledArrive': arrival.toIso8601String(),
          'depart': effective.toIso8601String(),
          'arrive': arrival.add(delta).toIso8601String(),
          'live': live,
          'asOfNow': i == 0 && widget.request['depart'] == null,
          'delayMinutes': delta.inMinutes,
          'suspended': suspended,
          'serviceEnded': basis == 'TDX_SERVICE_ENDED',
          'missed': assessment['status'] == 'MISSED',
          if (response['trainNo'] != null) 'trainNo': response['trainNo'],
        };
        final row = {...updated.row, 'legs': legs};
        if (i == original.rides.length - 1 && original.end != null) {
          final end = _time(original.row['scheduledEnd']) ?? original.end!;
          row['scheduledEnd'] = end.toIso8601String();
          row['arrival'] = end.add(delta).toIso8601String();
          row['totalDurationMinutes'] = end
              .add(delta)
              .difference(updated.start)
              .inMinutes;
        }
        updated = _Plan(row);
        if (response['precaution'] case final String reason) {
          message(reason);
          final options = (response['candidates'] as List? ?? [])
              .whereType<Json>()
              .map(_Plan.new)
              .where((tail) => tail.rides.isNotEmpty)
              .map((tail) => updated.join(i, tail))
              .where((p) => p.issue < 0)
              .toList();
          if (options.isNotEmpty &&
              mounted &&
              plan == original &&
              !busy &&
              ModalRoute.of(context)?.isCurrent == true) {
            await showOptions(
              _ChoiceList(
                plan: updated,
                index: i,
                options: options,
                deadline: deadline,
                recovery: true,
              ),
            );
            return;
          }
        }
        if (updated.issue == i) {
          final tails = (response['candidates'] as List? ?? [])
              .whereType<Json>()
              .map(_Plan.new);
          alternatives = [
            for (final tail in tails)
              if (tail.rides.isNotEmpty) updated.join(i, tail),
          ];
          break;
        }
      }
    } catch (_) {
      // A failed observation must never advance the freshness stamp.
      if (mounted && plan == original) reportLiveFailure();
      return;
    } finally {
      checking = false;
    }
    if (!mounted ||
        busy ||
        plan != original ||
        updated == original ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    applyObservation(updated);
  }
}
