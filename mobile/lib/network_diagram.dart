part of 'main.dart';

// Route grouping affects presentation only. Preserve branches in railLines.
const _lines = <String, (String, Color)>{
  'R': ('淡水信義線', Color(0xffe3002c)),
  'BL': ('板南線', Color(0xff0070bd)),
  'G': ('松山新店線', Color(0xff008659)),
  'O': ('中和新蘆線', Color(0xffe99b00)),
  'BR': ('文湖線', Color(0xffad7332)),
  'Y': ('環狀線', Color(0xffe2bb00)),
  'A': ('機場捷運', Color(0xff8246af)),
  'V': ('淡海輕軌', Color(0xff4095b9)),
  'K': ('安坑輕軌', Color(0xff919d1d)),
  'T': ('臺鐵', Color(0xff435e89)),
};
String _lineId(String service) {
  for (final pair in const {
    '淡海': 'V',
    '安坑': 'K',
    '臺鐵': 'T',
    '機場': 'A',
    '淡水': 'R',
    '北投': 'R',
    '松山': 'G',
    '七張': 'G',
    '動物園': 'BR',
    '南港展覽館': 'BL',
    '南勢角': 'O',
  }.entries) {
    if (service.startsWith(pair.key)) return pair.value;
  }
  return 'Y';
}

final _lineStops = {
  for (final k in _lines.keys)
    k: {
      for (final e in railLines.entries)
        if (_lineId(e.key) == k) ...e.value,
    },
};
final _hubs = <String>{
  '北投',
  '七張',
  '大橋頭',
  '濱海沙崙',
  for (final s in _codes.keys)
    if (_codes[s]!.contains('/')) s,
};
final _terminals = {
  for (final e in railLines.values) ...[e.first, e.last],
};
Iterable<Offset> railStroke(List<String> stops) sync* {
  yield railLayout[stops.first]!;
  for (int i = 1; i < stops.length; i++) {
    final a = stops[i - 1], b = stops[i];
    yield* _railTurns['$a|$b'] ??
        _railTurns['$b|$a']?.reversed ??
        const <Offset>[];
    yield railLayout[b]!;
  }
}

class _RailPainter extends CustomPainter {
  _RailPainter(
    this.scheme,
    this.origin,
    this.selected,
    this.zoom, {
    this.filter,
    this.hitLabels,
  });
  final ColorScheme scheme;
  final String? origin, selected, filter;
  final double zoom;
  final Map<String, Rect>? hitLabels;
  @override
  void paint(Canvas canvas, Size size) {
    hitLabels?.clear();
    final level = zoom < 1.55
        ? 1
        : zoom < 4
        ? 2
        : 3;
    final thick = [0.0, 3.6, 5.0, 5.5][level] / zoom;
    final pen = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    Offset project(Offset p) =>
        size.center(Offset.zero) +
        (p - const Offset(432.5, 377.5)) * _railScale(size);
    final points = {
      for (final e in railLayout.entries)
        if (filter == null || _lineStops[filter]!.contains(e.key))
          e.key: project(e.value),
    };
    final drawn = <String>{};
    final segments = <Rect>[];
    for (final key in [..._lines.keys.where((k) => k != filter), ?filter]) {
      for (final e in railLines.entries.where((e) => _lineId(e.key) == key)) {
        final active = filter == null || filter == key;
        final trail = railStroke(e.value).map(project).toList();
        final path = Path();
        for (int i = 1; i < trail.length; i++) {
          final a = trail[i - 1], b = trail[i];
          if (!drawn.add('$key:$a:$b')) continue;
          if (active) segments.add(Rect.fromPoints(a, b).inflate(.1));
          path.moveTo(a.dx, a.dy);
          path.lineTo(b.dx, b.dy);
        }
        pen.style = PaintingStyle.stroke;
        if (active) {
          canvas.drawPath(
            path,
            pen
              ..color = scheme.surface
              ..strokeWidth = thick + 2 / zoom,
          );
        }
        var color = _lines[key]!.$2;
        if (scheme.brightness == Brightness.dark) {
          color = Color.lerp(color, Colors.white, .19)!;
        }
        pen
          ..color = color.withValues(alpha: active ? 1 : .14)
          ..strokeWidth = thick;
        if (key == 'T') {
          pen
            ..strokeCap = StrokeCap.butt
            ..strokeWidth = thick * .8;
          for (final m in path.computeMetrics()) {
            for (double t = 0; t < m.length; t += 8 / zoom) {
              canvas.drawPath(m.extractPath(t, t + 5 / zoom), pen);
            }
          }
          pen.strokeCap = StrokeCap.round;
        } else {
          canvas.drawPath(path, pen);
        }
      }
    }
    final occupied = <Rect>[
      if (zoom == 1) Rect.fromLTWH(size.width - 60, 0, 60, 141),
    ];
    pen.style = PaintingStyle.fill;
    for (final MapEntry(key: s, value: p) in points.entries) {
      final hub = _hubs.contains(s), active = s == origin || s == selected;
      final r =
          (active
              ? 8.0
              : hub
              ? 4.9
              : _terminals.contains(s)
              ? 3.5
              : level == 1
              ? 1.8
              : 3.6) /
          zoom;
      final k =
          filter ??
          _lineStops.keys.firstWhere((k) => _lineStops[k]!.contains(s));
      canvas.drawCircle(
        p,
        r,
        pen..color = hub || active ? scheme.onSurface : _lines[k]!.$2,
      );
      canvas.drawCircle(
        p,
        r * .68,
        pen..color = active ? const Color(0xffffc64b) : scheme.surface,
      );
      if (hub && !active) {
        canvas.drawCircle(p, r * .32, pen..color = scheme.onSurface);
      }
      occupied.add(Rect.fromCircle(center: p, radius: r + 1 / zoom));
    }
    // Offsets relative to station markers on the V11 overview.
    const overviewLabels = <String, Offset>{
      '淡水': Offset(0, -15),
      '紅樹林': Offset(27, -15),
      '濱海沙崙': Offset(33, -15),
      '崁頂': Offset(22, 0),
      '新北投': Offset(27, 0),
      '北投': Offset(22, 15),
      '蘆洲': Offset(-21, 0),
      '新北產業園區': Offset(-28, -15),
      '頭前庄': Offset(-27, -15),
      '三重': Offset(16, 14),
      '西門': Offset(-21, 0),
      '台北車站': Offset(34, 14),
      '古亭': Offset(21, 5),
      '景安': Offset(-16, -15),
      '南勢角': Offset(-27, 0),
      '大坪林': Offset(-25, -15),
      '小碧潭': Offset(27, 0),
      '雙城': Offset(-21, 0),
      '新店': Offset(21, 0),
      '動物園': Offset(27, 0),
      '汐止': Offset(8, -15),
      '松山': Offset(29, 5),
      '南港': Offset(2, 14),
      '南京復興': Offset(35, -15),
      '忠孝復興': Offset(28, 14),
      '頂埔': Offset(0, 14),
      '板橋': Offset(-21, -15),
      '廣慈/奉天宮': Offset(0, 14),
    };
    final overview =
        zoom == 1 &&
        filter == null &&
        origin == null &&
        selected == null &&
        size.width >= 355 &&
        size.height >= 360;
    final order = <String>{
      if (overview) ...overviewLabels.keys,
      ?selected,
      ?origin,
      '台北車站',
      '板橋',
      '淡水',
      '北投',
      '南港',
      '新店',
      '動物園',
      '古亭',
      '中山',
      '景安',
      '大坪林',
      '南京復興',
      '忠孝復興',
      '市政府',
      '西門',
      '新北產業園區',
      '松山',
      '頭前庄',
      '三重',
      '紅樹林',
      '新北投',
      '蘆洲',
      '頂埔',
      '迴龍',
      '老街溪',
      '雙城',
      '崁頂',
      '機場第二航廈',
      '南勢角',
      '十四張',
      '汐止',
      '樹林',
      '南港展覽館',
      '廣慈/奉天宮',
      '小碧潭',
      '淡水漁人碼頭',
      ..._hubs,
      ..._terminals,
      if (level > 1 || filter != null) ...points.keys,
    };
    for (final name in order) {
      final p = points[name];
      if (p == null) continue;
      if (overview && !overviewLabels.containsKey(name)) continue;
      final focus = name == selected || name == origin;
      final label = TextPainter(
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
        text: TextSpan(
          text: name,
          style: TextStyle(
            fontFamily: 'Roboto',
            color: focus ? scheme.primary : scheme.onSurface,
            fontSize:
                (level == 1
                    ? 12
                    : level == 2
                    ? 13
                    : 15) /
                zoom,
            fontWeight: FontWeight.w600,
            height: 1.5,
            shadows: [
              for (final x in [-1.0, 0.0, 1.0])
                for (final y in [-1.0, 0.0, 1.0])
                  Shadow(
                    offset: Offset(x / zoom, y / zoom),
                    color: scheme.brightness == Brightness.light
                        ? const Color(0xfff5f8f8)
                        : scheme.surfaceContainerLow,
                  ),
            ],
          ),
          children: [
            if (level == 3 || focus)
              TextSpan(
                text: '\n${_codes[name]}',
                style: TextStyle(
                  fontSize: 11 / zoom,
                  color: scheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      )..layout();
      final gap = (level == 1 ? 6 : 10) / zoom,
          w = label.width + 8 / zoom,
          h = label.height;
      if (overview) {
        final center = p + overviewLabels[name]!;
        final target = Rect.fromCenter(
          center: center,
          width: label.width,
          height: label.height,
        );
        final rect = target.shift(
          Offset(
            target.left.clamp(2.0, size.width - target.width - 2) - target.left,
            0,
          ),
        );
        hitLabels?[name] = rect;
        label.paint(canvas, rect.topLeft);
        label.dispose();
        continue;
      }
      Rect? best;
      int cost = 1 << 30;
      final preferred = switch (name) {
        '迴龍' => const Offset(7, 2),
        '機場第二航廈' => const Offset(6, -41),
        '南港展覽館' => Offset(-w + 23, 24),
        '老街溪' => const Offset(-29, 6),
        '樹林' => Offset(-19, -h - 6),
        '淡水漁人碼頭' => Offset(6, -h + 3),
        '汐止' => Offset(-w + 11, -h - 6),
        '松山' => Offset(-w - 7, -h - 12),
        '中山' => Offset(6, -h - 3),
        '新北產業園區' => Offset(-w + 12, -h - 6),
        '十四張' => Offset(-w - 6, 8),
        _ => null,
      };
      for (final d in [
        if (zoom == 1 && filter == null && preferred != null) preferred,
        Offset(gap, -h / 2),
        Offset(-w - gap, -h / 2),
        Offset(-w / 2, -h - gap),
        Offset(-w / 2, gap),
        Offset(gap, gap),
        Offset(-w - gap, -h - gap),
        Offset(gap, -h - gap),
        Offset(-w - gap, gap),
        if (zoom == 1 &&
            filter == null &&
            (_hubs.contains(name) || _terminals.contains(name)))
          for (final delta in [7.0, 14.0])
            for (final f in [.25, .75, 0.0, 1.0]) ...[
              Offset(-w * f, -h - delta),
              Offset(-w * f, delta),
              Offset(delta, -h * f),
              Offset(-w - delta, -h * f),
            ],
        if (focus || name == '台北車站' || name == '板橋')
          for (double t = 16; t <= 125; t += 4) ...[
            Offset(-w - t / zoom, -h - t / zoom),
            Offset(-w - t / zoom, t / zoom),
            Offset(t / zoom, -h - t / zoom),
            Offset(-w / 2, -h - t / zoom),
            Offset(-w / 2, t / zoom),
          ],
      ]) {
        final rect = p + d & Size(w, h);
        if (!(Offset.zero & size).contains(rect.topLeft) ||
            !(Offset.zero & size).contains(rect.bottomRight) ||
            occupied.any(rect.overlaps)) {
          continue;
        }
        final count = segments.where((s) => s.overlaps(rect)).length;
        if (count < cost) {
          best = rect;
          cost = count;
        }
        if (count == 0) break;
      }
      if (best != null) {
        final rect = best;
        final anchor = Offset(
          p.dx.clamp(rect.left, rect.right),
          p.dy.clamp(rect.top, rect.bottom),
        );
        if ((p - anchor).distance > 15 / zoom) {
          canvas.drawLine(
            p,
            anchor,
            pen
              ..color = scheme.onSurfaceVariant
              ..strokeWidth = 1 / zoom,
          );
        }
        occupied.add(rect);
        hitLabels?[name] = rect;
        label.paint(canvas, rect.topLeft + Offset(4 / zoom, 0));
      }
      label.dispose();
    }
  }

  @override
  bool shouldRepaint(_RailPainter old) =>
      old.zoom != zoom ||
      old.selected != selected ||
      old.scheme != scheme ||
      old.origin != origin ||
      old.filter != filter;
}
