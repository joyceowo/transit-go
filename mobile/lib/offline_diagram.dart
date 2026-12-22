part of 'main.dart';

// Plot supplied coordinates without fetching map tiles. This is not street routing.
class _OfflineDiagram extends StatelessWidget {
  const _OfflineDiagram(
    this.legs, {
    this.vehicles = const [],
    this.showGrid = true,
  });
  final List<Json> legs, vehicles;
  final bool showGrid;
  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      InteractiveViewer(
        maxScale: 6,
        child: CustomPaint(
          painter: _OfflinePainter(
            Theme.of(context).colorScheme,
            legs,
            vehicles,
            showGrid,
          ),
        ),
      ),
      Positioned(
        left: 10,
        top: 10,
        child: Material(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 9),
            child: Text(
              vehicles.isEmpty ? '離線示意 · 非道路導航' : '車輛位置示意',
              style: Theme.of(context).textTheme.labelMedium,
            ),
          ),
        ),
      ),
    ],
  );
}

class _OfflinePainter extends CustomPainter {
  _OfflinePainter(this.colors, this.legs, this.vehicles, this.showGrid);
  final bool showGrid;
  final ColorScheme colors;
  final List<Json> legs, vehicles;
  @override
  void paint(Canvas canvas, Size size) {
    final pts = [...vehicles, ...legs.expand(_path)].where(_located).toList();
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    if (showGrid) {
      _drawSchematicGrid(canvas, size, colors);
    } else {
      canvas.drawColor(colors.surfaceContainer, BlendMode.src);
    }
    final brush = Paint()
      ..color = colors.outlineVariant
      ..strokeWidth = 1;
    if (pts.isEmpty) {
      canvas.restore();
      return;
    }
    Offset geo(Json p) => Offset(
      (p['lng'] as num).toDouble() * .91,
      -(p['lat'] as num).toDouble(),
    );
    final xs = pts.map((p) => geo(p).dx).toList()..sort(),
        ys = pts.map((p) => geo(p).dy).toList()..sort();
    final rect = Rect.fromLTRB(xs.first, ys.first, xs.last, ys.last);
    final guided =
        legs.length == 1 &&
        legs.first['mode'] == 'WALK' &&
        legs.first['footPath'] != null;
    final x =
        (size.width - (guided ? 186 : 86)).clamp(1.0, double.infinity) /
        rect.width.clamp(.00001, double.infinity);
    final y =
        (size.height - (guided ? 264 : 144)).clamp(1.0, double.infinity) /
        rect.height.clamp(.00001, double.infinity);
    Offset pos(Json p) =>
        size.center(Offset(0, guided ? 32 : 0)) +
        (geo(p) - rect.center) * (x < y ? x : y);
    final used = <Rect>[];
    void mark(Json p, String label) {
      final at = pos(p);
      if (guided && identical(p, pts.first)) {
        canvas.drawCircle(at, 14, brush..color = colors.surface);
        canvas.drawCircle(at, 10, brush..color = colors.secondary);
      } else if (showGrid) {
        final tip = at.translate(0, -11);
        final pin = Path()
          ..moveTo(at.dx, at.dy)
          ..lineTo(at.dx - 9, at.dy - 12)
          ..lineTo(at.dx + 9, at.dy - 12)
          ..close();
        brush
          ..color = guided ? colors.primary : colors.onSurface
          ..style = PaintingStyle.fill;
        canvas.drawPath(pin, brush);
        canvas.drawCircle(tip, 10, brush);
        canvas.drawCircle(tip, 4, brush..color = colors.surface);
      } else {
        canvas.drawCircle(
          at,
          16,
          brush..color = colors.primary.withValues(alpha: .13),
        );
        canvas.drawCircle(at, 10, brush..color = colors.surface);
        canvas.drawCircle(at, 8, brush..color = colors.primary);
        canvas.drawCircle(at, 4, brush..color = colors.surface);
      }
      final t = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            fontFamily: 'Roboto',
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: colors.onSurface,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: size.width * .65);
      for (final dy in [14.0, -14 - t.height, 40.0, -40 - t.height]) {
        final anchor = Offset(
          (at.dx - t.width / 2).clamp(
            5.0,
            (size.width - t.width - 5).clamp(5.0, double.infinity),
          ),
          at.dy + dy,
        );
        final box = (anchor & t.size).inflate(3);
        if (box.top < 0 || box.bottom > size.height || used.any(box.overlaps)) {
          continue;
        }
        used.add(box);
        canvas.drawRRect(
          RRect.fromRectAndRadius(box, const Radius.circular(5)),
          brush..color = colors.surface,
        );
        t.paint(canvas, anchor);
        break;
      }
      t.dispose();
    }

    for (final l in legs) {
      final path = _path(l).where(_located).map(pos).toList();
      brush
        ..color = l['mode'] == 'WALK' ? colors.secondary : _lineInk(l)
        ..strokeWidth = l['mode'] == 'WALK' ? 4 : 5
        ..strokeCap = StrokeCap.round;
      if (l['mode'] == 'WALK') {
        final halo = Paint()
          ..color = colors.surface
          ..strokeWidth = 10
          ..strokeCap = StrokeCap.round;
        for (int i = 1; i < path.length; i++) {
          canvas.drawLine(path[i - 1], path[i], halo);
        }
      }
      for (int i = 1; i < path.length; i++) {
        final a = path[i - 1], b = path[i];
        if (l['mode'] == 'WALK') {
          final d = (a - b).distance;
          for (double j = 0; j < d; j += 11) {
            canvas.drawLine(
              Offset.lerp(a, b, j / d)!,
              Offset.lerp(a, b, ((j + 2) / d).clamp(0, 1))!,
              brush,
            );
          }
        } else {
          canvas.drawLine(a, b, brush);
        }
      }
    }
    if (vehicles.isNotEmpty) {
      for (final p in pts) {
        mark(p, p['plate'] ?? '公車');
      }
    } else {
      mark(pts.first, _name(pts.first, '起點'));
      mark(pts.last, _name(pts.last, '終點'));
      for (final leg in legs.skip(1)) {
        final start = _path(leg).where(_located).firstOrNull;
        if (start != null &&
            pos(start) != pos(pts.first) &&
            pos(start) != pos(pts.last) &&
            !used.any((b) => b.contains(pos(start)))) {
          canvas.drawCircle(pos(start), 4, brush..color = colors.primary);
        }
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_OfflinePainter old) =>
      old.showGrid != showGrid ||
      old.colors != colors ||
      old.legs != legs ||
      old.vehicles != vehicles;
}

void _drawSchematicGrid(Canvas canvas, Size size, ColorScheme colors) {
  canvas.drawColor(
    colors.brightness == Brightness.dark
        ? colors.surfaceContainerHighest
        : const Color(0xffdfe9ec),
    BlendMode.src,
  );
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(
        size.width * .78,
        size.height * .4,
        size.width * .16,
        size.height * .22,
      ),
      const Radius.circular(6),
    ),
    Paint()..color = green.withAlpha(42),
  );
  final road = Paint()
    ..color = colors.surface
    ..strokeWidth = 6;
  canvas.save();
  canvas.rotate(-.15);
  for (double x = 0; x < size.width + 100; x += 87) {
    canvas.drawLine(Offset(x, -10), Offset(x, size.height * 2), road);
  }
  for (double y = 0; y < size.height + 150; y += 75) {
    canvas.drawLine(Offset(-80, y), Offset(size.width + 80, y), road);
  }
  canvas.restore();
}

// Onboarding artwork, never used to draw a real route.
class _LocationExample extends CustomPainter {
  const _LocationExample(this.colors);
  final ColorScheme colors;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    _drawSchematicGrid(canvas, size, colors);
    canvas.drawPath(
      Path()
        ..moveTo(0, size.height * .30)
        ..cubicTo(
          size.width * .55,
          size.height * .42,
          size.width * .54,
          size.height * .05,
          size.width,
          size.height * .07,
        ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 34
        ..color = Colors.lightBlue.withValues(alpha: .18),
    );
    final a = Offset(size.width * .34, size.height * .76),
        b = Offset(size.width * .53, size.height * .53);
    final road = Paint()..color = colors.surface;
    canvas.drawLine(a, b, road..strokeWidth = 9);
    for (double n = 0; n < 1; n += .06) {
      canvas.drawLine(
        Offset.lerp(a, b, n)!,
        Offset.lerp(a, b, n + .028)!,
        road
          ..strokeWidth = 3
          ..color = colors.primary,
      );
    }
    for (final (point, text) in [(a, '汐止區公所 · 160 m'), (b, '車站 · 450 m')]) {
      final label = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            color: colors.onSurface,
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final pos = point == a
          ? Offset((a.dx - label.width - 10).clamp(4.0, size.width), a.dy + 10)
          : Offset(b.dx + 10, b.dy - 52);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          (pos & label.size).inflate(4),
          const Radius.circular(6),
        ),
        Paint()..color = colors.surface,
      );
      label.paint(canvas, pos);
      label.dispose();
    }
    canvas.drawCircle(b, 24, Paint()..color = blue.withValues(alpha: .16));
    for (final p in [a, b]) {
      canvas.drawCircle(p, 10, Paint()..color = colors.surface);
      canvas.drawCircle(
        p,
        7,
        Paint()..color = p == a ? colors.onSurface : blue,
      );
    }
  }

  @override
  bool shouldRepaint(_LocationExample old) => colors != old.colors;
}
