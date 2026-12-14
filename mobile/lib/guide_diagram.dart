part of 'main.dart';

// This offline example carries no geographic coordinates or live schedule.
List<Json> _guideExample() {
  String at(int minute) =>
      '2000-01-01T08:${minute.toString().padLeft(2, '0')}:00+08:00';
  Json leg(
    String name,
    List<String> names,
    int a,
    int b, {
    int meters = 0,
    String? direction,
  }) => {
    'example': true,
    'mode': direction == null ? 'WALK' : 'METRO',
    'name': name,
    'from': names.first,
    'to': names.last,
    'depart': at(a),
    'arrive': at(b),
    'waypoints': [
      for (final s in names) <String, dynamic>{'name': s},
    ],
    'meters': meters,
    'stops': names.length - 1,
    'headsign': direction,
  };
  return [
    leg('步行', ['七張站附近', '七張站'], 15, 18, meters: 210),
    leg(
      '松山新店線',
      ['七張', '大坪林', '景美', '萬隆', '公館', '台電大樓', '古亭'],
      18,
      32,
      direction: '松山',
    ),
    leg('站內轉乘', ['古亭', '古亭'], 32, 34, meters: 90),
    leg('中和新蘆線', ['古亭', '東門', '忠孝新生'], 36, 42, direction: '迴龍或蘆洲'),
    leg('步行', ['忠孝新生', '華山文創園區'], 42, 47, meters: 320),
  ];
}

Color _lineInk(Json leg) =>
    Color(0xff000000 | int.parse(_guideColor(leg).substring(1), radix: 16));

class _GuideDiagram extends CustomPainter {
  const _GuideDiagram(this.steps, this.index, this.interchange);
  final List<Json> steps;
  final int? index;
  final bool interchange;
  static const ink = Color(0xff193a40);
  static const foot = Color(0xff40636c);
  @override
  void paint(Canvas c, Size size) {
    c.save();
    c.clipRect(Offset.zero & size);
    c.drawColor(const Color(0xffedf1ee), BlendMode.src);
    final scale = (size.width / 390).clamp(0.0, size.height / 330);
    c.translate(size.width / 2 - 195 * scale, size.height / 2 - 165 * scale);
    c.scale(scale);
    final line = Paint()
      ..color = Colors.white
      ..strokeWidth = interchange ? 1 : 5;
    c.save();
    c.rotate(-.24);
    for (int i = -16; i < 24; i++) {
      c.drawLine(Offset(40.0 * i, -600), Offset(40.0 * i, 1000), line);
      c.drawLine(Offset(-600, 32.0 * i), Offset(1000, 32.0 * i), line);
    }
    c.restore();
    void text(
      String s,
      double x,
      double y, {
      Color color = ink,
      double width = 165,
      bool left = false,
      double font = 15,
    }) {
      final tp = TextPainter(
        text: TextSpan(
          text: s,
          style: TextStyle(
            color: color,
            fontSize: font,
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: width);
      final pos = Offset(left ? x - tp.width : x, y - tp.height / 2);
      c.drawRRect(
        RRect.fromRectAndRadius(
          (pos & tp.size).inflate(1),
          const Radius.circular(3),
        ),
        Paint()..color = Colors.white.withAlpha(200),
      );
      tp.paint(c, pos);
      tp.dispose();
    }

    void route(List<Offset> points, Color color, {bool dotted = false}) {
      final path = Path()..addPolygon(points, false);
      final p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 11
        ..color = Colors.white
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round;
      c.drawPath(path, p);
      p.color = color;
      p.strokeWidth = dotted ? 5 : 7;
      if (!dotted) {
        c.drawPath(path, p);
        return;
      }
      for (final m in path.computeMetrics()) {
        for (double d = 0; d < m.length; d += 13) {
          c.drawPath(m.extractPath(d, d + 3), p);
        }
      }
    }

    void stop(Offset o, Color color, [String s = '', bool left = false]) {
      final r = s.isEmpty ? 4.5 : 7.0;
      c.drawCircle(o, r + 1.5, Paint()..color = color);
      c.drawCircle(o, r - 1.5, Paint()..color = Colors.white);
      if (s.isNotEmpty) {
        text(
          s,
          o.dx + (left ? -14 : 14),
          o.dy,
          left: left,
          width: left ? o.dx - 18 : 372 - o.dx,
        );
      }
    }

    if (interchange) {
      final i = index!, before = steps[i - 1], after = steps[i + 1];
      final start = _lineInk(before), end = _lineInk(after);
      void platform(double y, Color color) {
        final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(24, y, 342, 61),
          const Radius.circular(14),
        );
        c.drawRRect(
          rect,
          Paint()..color = Color.alphaBlend(color.withAlpha(36), Colors.white),
        );
        c.drawRRect(
          rect,
          Paint()
            ..color = color.withAlpha(138)
            ..style = PaintingStyle.stroke,
        );
      }

      platform(62, end);
      platform(223, start);
      route([const Offset(25, 79), const Offset(365, 79)], end);
      route([const Offset(25, 266), const Offset(365, 266)], start);
      route(
        const [
          Offset(94, 245),
          Offset(94, 173),
          Offset(279, 173),
          Offset(279, 100),
        ],
        foot,
        dotted: true,
      );
      c.drawPath(
        Path()
          ..moveTo(182, 165)
          ..lineTo(194, 173)
          ..lineTo(182, 181),
        Paint()
          ..color = foot
          ..strokeWidth = 4
          ..style = PaintingStyle.stroke,
      );
      final heading = (after['headsign'] ?? '').toString().replaceAll('或', '・');
      stop(const Offset(94, 245), start, "${before['to'] ?? '本站'}下車");
      stop(
        const Offset(279, 100),
        end,
        heading.isEmpty ? '轉乘上車' : '往$heading',
        true,
      );
      text(
        after['line'] ?? after['name'] ?? '轉乘路線',
        28,
        43,
        color: end,
        width: 220,
      );
      text(
        before['line'] ?? before['name'] ?? '抵達路線',
        28,
        301,
        color: start,
        width: 236,
      );
      text(steps[i]['name'] == '站內轉乘' ? '站內轉乘通道' : '轉乘示意', 130, 151);
      text(
        steps[i]['name'] == '站內轉乘' ? '站內動線示意' : '動線示意',
        378,
        301,
        left: true,
        font: 11,
      );
    } else {
      final i = index;
      final green = _lineInk(steps[1]), orange = _lineInk(steps[3]);
      c.drawPath(
        Path()
          ..moveTo(-25, 30)
          ..quadraticBezierTo(110, 134, 69, 215)
          ..quadraticBezierTo(28, 296, 220, 365),
        Paint()
          ..color = const Color(0xffb8dff1)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 26,
      );
      for (final rect in const [
        Rect.fromLTWH(190, 40, 50, 46),
        Rect.fromLTWH(300, 130, 70, 55),
        Rect.fromLTWH(9, 222, 41, 57),
      ]) {
        c.drawRect(rect, Paint()..color = const Color(0xffcbe6ce));
      }
      text('文山區', 317, 215, color: const Color(0xff758987), font: 13);
      final points = i == 1
          ? const [
              Offset(260, 263),
              Offset(245, 225),
              Offset(206, 194),
              Offset(184, 154),
              Offset(145, 115),
              Offset(134, 76),
              Offset(102, 43),
            ]
          : const [
              Offset(207, 244),
              Offset(199, 218),
              Offset(177, 198),
              Offset(166, 176),
              Offset(141, 153),
              Offset(134, 128),
              Offset(107, 101),
            ];
      if (i == null) {
        route(
          const [
            Offset(164, 291),
            Offset(164, 266),
            Offset(207, 266),
            Offset(207, 244),
          ],
          foot,
          dotted: true,
        );
        route(const [
          Offset(107, 101),
          Offset(165, 72),
          Offset(258, 72),
        ], orange);
        route(
          const [Offset(258, 72), Offset(310, 72), Offset(310, 94)],
          foot,
          dotted: true,
        );
        stop(const Offset(165, 72), orange);
        stop(const Offset(258, 72), orange);
        text('忠孝新生', 247, 49, left: true);
        stop(const Offset(310, 94), const Color(0xffb73b36), '華山');
        stop(const Offset(164, 291), foot, '起點', true);
      }
      if (i == null || i == 1) {
        route(points, green);
        for (final (j, p) in points.indexed) {
          stop(
            p,
            green,
            i == 1 || j == 0 || j == 6 ? _points(steps[1])[j]['name'] : '',
            j == 6,
          );
        }
      } else {
        final pts = _points(steps[i]);
        final color = i == 3 ? orange : foot;
        final path = i == 3
            ? const [Offset(93, 249), Offset(160, 152), Offset(282, 100)]
            : const [
                Offset(100, 249),
                Offset(100, 145),
                Offset(238, 145),
                Offset(238, 88),
              ];
        route(path, color, dotted: i != 3);
        stop(path.first, color, pts.first['name']);
        if (i == 3) stop(path[1], color, '東門');
        stop(path.last, color, pts.last['name'], true);
      }
      text('路線示意', 378, 300, left: true, font: 11);
    }
    c.restore();
  }

  @override
  bool shouldRepaint(_GuideDiagram old) =>
      old.index != index ||
      old.steps != steps ||
      old.interchange != interchange;
}
