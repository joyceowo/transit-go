part of 'main.dart';

// Schematic geometry from mobile-overview-v2.html, in its 390 × 556 view box.
const _strokes = <(Color, List<Offset>)>[
  (
    Color(0xffE3002C),
    [
      Offset(60, 34),
      Offset(115, 89),
      Offset(150, 124),
      Offset(150, 359),
      Offset(305, 359),
    ],
  ),
  (
    Color(0xff0070BD),
    [Offset(14, 390.2), Offset(33, 365.5), Offset(88, 294), Offset(355, 294)],
  ),
  (
    Color(0xff008659),
    [
      Offset(285, 265.4),
      Offset(252, 222.5),
      Offset(118, 222.5),
      Offset(118, 322.6),
      Offset(146, 359),
      Offset(150, 359),
      Offset(150, 404.5),
      Offset(185, 444),
      Offset(185, 536),
    ],
  ),
  (
    Color(0xffF8B61C),
    [
      Offset(88, 471),
      Offset(150, 404.5),
      Offset(185, 359),
      Offset(204, 334.3),
      Offset(204, 190),
      Offset(122, 190),
    ],
  ),
  (
    Color(0xffC48C31),
    [
      Offset(340, 474),
      Offset(301, 474),
      Offset(236, 404.5),
      Offset(236, 164),
      Offset(261, 139),
      Offset(330, 139),
      Offset(355, 164),
      Offset(355, 294),
    ],
  ),
  (
    Color(0xffFFDB00),
    [
      Offset(33, 214.7),
      Offset(33, 424),
      Offset(60, 451),
      Offset(150, 451),
      Offset(185, 486),
    ],
  ),
  (Color(0xff8246AF), [Offset(150, 249.8), Offset(60, 249.8), Offset(14, 190)]),
  (
    Color(0xff1F3B63),
    [Offset(40, 379.8), Offset(128, 265.4), Offset(378, 265.4)],
  ),
  (Color(0xffC8366B), [Offset(75, 49), Offset(75, 22), Offset(42, 22)]),
  (Color(0xffB8A36C), [Offset(168, 469), Offset(142, 495), Offset(112, 495)]),
];
const _diagramStops = <(String, Offset, Offset, double)>[
  ('淡水', Offset(60, 34), Offset(9, 4), 0),
  ('北投', Offset(115, 89), Offset(9, 5), 0),
  ('士林', Offset(150, 134), Offset(9, 4), 0),
  ('民權西路', Offset(150, 190), Offset(7, -7), 0),
  ('大橋頭', Offset(122, 190), Offset(0, -9), 0.5),
  ('中山', Offset(150, 222.5), Offset(7, -6), 0),
  ('北門', Offset(118, 222.5), Offset(-8, -6), 1),
  ('松江南京', Offset(204, 222.5), Offset(-7, 15), 1),
  ('南京復興', Offset(236, 222.5), Offset(7, -7), 0),
  ('松山', Offset(285, 265.4), Offset(4, -8), 0),
  ('西門', Offset(118, 294), Offset(-6, 16), 1),
  ('忠孝新生', Offset(204, 294), Offset(-6, 16), 1),
  ('忠孝復興', Offset(236, 294), Offset(6, -8), 0),
  ('市政府', Offset(283, 294), Offset(0, 16), 0.5),
  ('南港展覽館', Offset(355, 294), Offset(31, 16), 1),
  ('汐止', Offset(378, 265.4), Offset(0, -9), 1),
  ('中正紀念堂', Offset(150, 359), Offset(-8, 15), 1),
  ('東門', Offset(185, 359), Offset(6, 16), 0),
  ('大安', Offset(236, 359), Offset(7, 15), 0),
  ('台北101', Offset(272, 359), Offset(0, -9), 0.5),
  ('象山', Offset(305, 359), Offset(8, 4), 0),
  ('古亭', Offset(150, 404.5), Offset(-8, -4), 1),
  ('景安', Offset(108, 451), Offset(6, 15), 0),
  ('南勢角', Offset(88, 471), Offset(0, 16), 0.5),
  ('大坪林', Offset(185, 486), Offset(9, 4), 0),
  ('新店', Offset(185, 536), Offset(9, 4), 0),
  ('動物園', Offset(340, 474), Offset(0, -9), 0.5),
  ('內湖', Offset(300, 139), Offset(0, -9), 0.5),
  ('松山機場', Offset(236, 164), Offset(8, 14), 0),
  ('新北產業園區', Offset(33, 214.7), Offset(-7, -14), 0),
  ('三重', Offset(95, 249.8), Offset(0, 16), 0.5),
  ('萬華', Offset(78, 330.4), Offset(8, 5), 0),
  ('台北車站', Offset(150, 271.9), Offset(9, 13), 0),
  ('板橋', Offset(33, 365.5), Offset(-10, 4), 1),
  ('南港', Offset(330, 265.4), Offset(0, -10), 0.5),
];

class _NetworkDiagram extends StatelessWidget {
  const _NetworkDiagram();
  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 390 / 556,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: InteractiveViewer(
        maxScale: 4,
        child: LayoutBuilder(
          builder: (context, size) {
            final scale = size.maxWidth / 390;
            return GestureDetector(
              onTapUp: (event) {
                final point = event.localPosition / scale;
                final nearby =
                    _diagramStops
                        .where((s) => (point - s.$2).distance < 21)
                        .toList()
                      ..sort(
                        (a, b) => (point - a.$2).distance.compareTo(
                          (point - b.$2).distance,
                        ),
                      );
                if (nearby.isEmpty) return;
                final name = nearby.first.$1;
                final station = name == '台北101' ? '台北101/世貿' : name;
                if (!metroStations.containsKey(station)) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('$name · 此站尚未提供捷運站間票價')),
                  );
                  return;
                }
                showModalBottomSheet<void>(
                  context: context,
                  useSafeArea: true,
                  showDragHandle: true,
                  builder: (ctx) => Padding(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ListTile(
                          leading: const _ModeIcon(Icons.train, rail: true),
                          title: Text(station),
                          subtitle: Text(metroStations[station]![0]),
                        ),
                        Row(
                          children: [
                            for (final start in [true, false])
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 3,
                                  ),
                                  child: FilledButton.tonal(
                                    onPressed: () {
                                      Navigator.pop(ctx);
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => MetroPlanner(
                                            initialStation: start
                                                ? station
                                                : (station == '西門'
                                                      ? '台北車站'
                                                      : '西門'),
                                            destinationStation: start
                                                ? null
                                                : station,
                                          ),
                                        ),
                                      );
                                    },
                                    child: Text(start ? '設為起點' : '設為終點'),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        TextButton.icon(
                          onPressed: () {
                            Navigator.pop(ctx);
                            _access(context, [], station);
                          },
                          icon: const Icon(Icons.elevator_outlined),
                          label: const Text('出口與電梯'),
                        ),
                      ],
                    ),
                  ),
                );
              },
              child: Semantics(
                label: '雙北整合路網示意圖，可雙指縮放。亦可使用軌道分頁選站。',
                child: CustomPaint(
                  size: Size.infinite,
                  painter: _NetworkPainter(Theme.of(context).colorScheme),
                ),
              ),
            );
          },
        ),
      ),
    ),
  );
}

class _NetworkPainter extends CustomPainter {
  const _NetworkPainter(this.scheme);
  final ColorScheme scheme;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 390);
    final paint = Paint()..color = scheme.surface;
    canvas.drawRect(const Rect.fromLTWH(0, 0, 390, 556), paint);
    for (final line in _strokes) {
      final path = Path()..addPolygon(line.$2, false);
      paint
        ..color = line.$1
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(path, paint);
    }
    for (final s in _diagramStops) {
      paint
        ..style = PaintingStyle.fill
        ..color = scheme.onSurface;
      canvas.drawCircle(s.$2, 4.6, paint);
      canvas.drawCircle(s.$2, 2.9, paint..color = scheme.surface);
      final label = TextPainter(
        text: TextSpan(
          text: s.$1,
          style: TextStyle(
            color: scheme.onSurface,
            backgroundColor: scheme.surface.withAlpha(220),
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      label.paint(
        canvas,
        s.$2 + s.$3 - Offset(label.width * s.$4, label.height * .78),
      );
      label.dispose();
    }
  }

  @override
  bool shouldRepaint(_NetworkPainter oldDelegate) =>
      oldDelegate.scheme != scheme;
}
