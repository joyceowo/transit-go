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
    final thick = [0.0, 3.4, 4.6, 5.5][level] / zoom;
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
    for (final key in [..._lines.keys.where((k) => k != filter), ?filter]) {
      for (final e in railLines.entries.where((e) => _lineId(e.key) == key)) {
        final active = filter == null || filter == key;
        final trail = railStroke(e.value).map(project).toList();
        final path = Path();
        for (int i = 1; i < trail.length; i++) {
          final a = trail[i - 1], b = trail[i];
          if (!drawn.add('$key:$a:$b')) continue;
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
    final occupied = <Rect>[];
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
    final order = <String>{
      ?selected,
      ?origin,
      '台北車站',
      '板橋',
      '淡水',
      '南港展覽館',
      '北投',
      '新店',
      '大坪林',
      '西門',
      '中山',
      '景安',
      '南京復興',
      '老街溪',
      '動物園',
      '雙城',
      '蘆洲',
      '汐止',
      '樹林',
      ..._terminals,
      ..._hubs,
      if (level > 1 || filter != null) ...points.keys,
    };
    for (final name in order) {
      final p = points[name];
      if (p == null) continue;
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
            fontWeight: FontWeight.w700,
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
      final gap = (focus ? 11 : 8) / zoom, w = label.width, h = label.height;
      for (final d in [
        Offset(gap, -h / 2),
        Offset(-w - gap, -h / 2),
        Offset(-w / 2, gap),
        Offset(-w / 2, -h - gap),
        Offset(gap, gap),
        Offset(-w - gap, gap),
        Offset(gap, -h - gap),
        Offset(-w - gap, -h - gap),
        if (focus || name == '台北車站' || name == '板橋')
          for (double t = 16; t <= 125; t += 4) ...[
            Offset(-w - t / zoom, -h - t / zoom),
            Offset(-w - t / zoom, t / zoom),
            Offset(t / zoom, -h - t / zoom),
            Offset(-w / 2, -h - t / zoom),
            Offset(-w / 2, t / zoom),
          ],
      ]) {
        final rect = (p + d & label.size).inflate(1.5 / zoom);
        if (!(Offset.zero & size).contains(rect.topLeft) ||
            !(Offset.zero & size).contains(rect.bottomRight) ||
            occupied.any(rect.overlaps)) {
          continue;
        }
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
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, Radius.circular(2 / zoom)),
          pen..color = scheme.surface.withValues(alpha: .92),
        );
        label.paint(canvas, p + d);
        break;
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
