import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart';

void main() {
  for (final arriveBy in [false, true]) {
    testWidgets('summary without stop sequences, arriveBy=$arriveBy', (
      t,
    ) async {
      final spec = replayCatalog['scenarios']['S07']['v11']['comparison']['21'];
      final start = appNow().subtract(const Duration(minutes: 1));
      String at(int minutes) =>
          start.add(Duration(minutes: minutes)).toIso8601String();
      for (final width in [320.0, 390.0]) {
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: SizedBox(
                  width: width,
                  child: JourneyCard(
                    arriveBy: arriveBy,
                    awards: const ['快', '少', '省'],
                    stale: false,
                    onDetails: () {},
                    row: {
                      'legs': <Json>[
                        {'mode': 'WALK', 'minutes': spec['firstWalk']},
                        {
                          'mode': 'TRA',
                          'name': spec['lines'][0],
                          'depart': at(spec['depart']),
                          'nextMinutes': spec['following'],
                        },
                        {'mode': 'BUS', 'name': spec['lines'][1]},
                      ],
                      'transferCount': 1,
                      'price': spec['fare'],
                      'delayMinutes': spec['delay'],
                      'departure': at(0),
                      'arrival': at(spec['minutes']),
                      'totalDurationMinutes': spec['minutes'],
                    },
                  ),
                ),
              ),
            ),
          ),
        );
        expect(t.takeException(), isNull);
        expect(find.text('區間車 1142'), findsOneWidget);
        expect(find.text('207'), findsOneWidget);
        expect(find.text(arriveBy ? '已來不及出發' : '下一班 14 分後'), findsOneWidget);
      }
    });
  }
}
