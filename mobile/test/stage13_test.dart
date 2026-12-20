import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenway/main.dart';

void main() {
  const channel = MethodChannel('greenway/ride');
  final calls = <MethodCall>[];
  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return call.method == 'ready' ? null : true;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  testWidgets(
    'iOS 站牌回看與設定保留重複站位的站序',
    (t) async {
      await t.pumpWidget(
        GreenWay(
          initialStop: jsonEncode({
            'route': 'Taipei/307',
            'direction': 0,
            'pattern': '主線',
            'uid': 'b',
            'seq': 8,
            'name': '臺北車站',
          }),
          query: (path, body) async => {
            'source': 'Tdx',
            'fallback': false,
            'stops': [
              for (final seq in [2, 8])
                <String, dynamic>{
                  'direction': 0,
                  'seq': seq,
                  'pattern': '主線',
                  'stopUid': 'b',
                  'name': '臺北車站',
                  'directionHint': '往板橋',
                  'status': 'OK',
                  'etaSeconds': 120,
                },
            ],
          },
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('2 · 往板橋'), findsNothing);
      await t.tap(find.text('8 · 往板橋'));
      await t.pumpAndSettle();
      await t.tap(find.text('設定站牌'));
      await t.pumpAndSettle();
      final args =
          calls.singleWhere((c) => c.method == 'pinStop').arguments as Map;
      expect(args['seq'], 8);
      expect(jsonDecode(args['stop'])['seq'], 8);
      expect(args['url'], endsWith('?once=true'));
      expect(calls.first.method, 'ready');
      final second = jsonDecode(args['stop']) as Map;
      second['seq'] = 2;
      await t.binding.defaultBinaryMessenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(
          MethodCall('openStop', jsonEncode(second)),
        ),
        null,
      );
      await t.pumpAndSettle();
      expect(find.text('8 · 往板橋'), findsNothing);
      expect(find.text('2 · 往板橋'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'iOS 上車授權、前一站排程、手動提前與下車取消',
    (t) async {
      await t.pumpWidget(const GreenWay(query: previewQuery));
      await t.pumpAndSettle();
      Future<void> tap(String text) async {
        final f = find.text(text).first;
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await tap('規劃');
      await tap('搜尋路線');
      await tap('轉乘示範 · 公車 → 捷運');
      await tap('開始導引');
      await tap('已上車，開始提醒');
      await tap('開啟通知');
      final schedule =
          calls.singleWhere((c) => c.method == 'schedule').arguments as Map;
      final event = (schedule['events'] as List).single;
      expect(event['time'], lessThan(event['until']));
      await tap('下一站');
      expect(
        calls.singleWhere((c) => c.method == 'fire').arguments['token'],
        schedule['token'],
      );
      await tap('已下車，前往轉乘');
      expect(
        calls.map((c) => c.method),
        containsAllInOrder(['enable', 'schedule', 'fire', 'cancel']),
      );
      await t.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}
