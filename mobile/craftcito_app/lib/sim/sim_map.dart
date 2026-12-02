import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../design/design_system.dart';
import '../design/reduced_motion.dart';

/// Geometría del mapa esquemático de Aguascalientes que entrega `/v1/sim/mapa`.
class SimMapData {
  SimMapData({
    required this.nodes, required this.edges, required this.streetsH, required this.streetsV,
    required this.branches, required this.colonias, required this.landmarks,
    required this.parks, required this.river,
  });

  final List<Offset> nodes;
  final List<SimEdge> edges;
  final List<(String, double)> streetsH;
  final List<(String, double)> streetsV;
  final List<SimBranch> branches;
  final List<SimColonia> colonias;
  final List<(String, Offset)> landmarks;
  final List<Rect> parks;
  final Path river;

  static const size = Size(1000, 720);

  factory SimMapData.fromJson(Map<String, dynamic> json) {
    Offset at(Map m) => Offset((m['x'] as num).toDouble(), (m['y'] as num).toDouble());
    return SimMapData(
      nodes: [for (final n in json['nodos'] as List) at(n as Map)],
      edges: [for (final e in json['tramos'] as List)
        SimEdge((e as Map)['id'] as int, e['a'] as int, e['b'] as int,
          e['nombre'] as String, e['clase'] as String)],
      streetsH: [for (final c in json['calles_h'] as List)
        ((c as Map)['nombre'] as String, (c['y'] as num).toDouble())],
      streetsV: [for (final c in json['calles_v'] as List)
        ((c as Map)['nombre'] as String, (c['x'] as num).toDouble())],
      branches: [for (final s in json['sucursales'] as List)
        SimBranch((s as Map)['zona'] as String, s['nombre'] as String, s['clave'] as String,
          s['nodo'] as int, at(s))],
      colonias: [for (final c in json['colonias'] as List)
        SimColonia((c as Map)['nombre'] as String, c['nodo'] as int, c['etiqueta'] as String)],
      landmarks: [for (final r in json['referencias'] as List)
        ((r as Map)['nombre'] as String, at(r))],
      parks: [for (final p in json['parques'] as List)
        Rect.fromLTWH(((p as Map)['x'] as num).toDouble(), (p['y'] as num).toDouble(),
          (p['w'] as num).toDouble(), (p['h'] as num).toDouble())],
      river: parseSvgPath(json['rio'] as String),
    );
  }

  int nearestNode(Offset p, {bool skipBranches = false}) {
    final skip = skipBranches ? branches.map((b) => b.node).toSet() : <int>{};
    var best = 0;
    var bestD = double.infinity;
    for (var i = 0; i < nodes.length; i++) {
      if (skip.contains(i)) continue;
      final d = (nodes[i] - p).distanceSquared;
      if (d < bestD) { bestD = d; best = i; }
    }
    return best;
  }

  String zoneFor(Offset p) => branches.reduce((a, b) =>
      (a.pos - p).distanceSquared <= (b.pos - p).distanceSquared ? a : b).zone;

  /// Toda la ciudad, para vistas generales.
  static const city = [Offset(40, 30), Offset(960, 690)];
}

class SimEdge {
  const SimEdge(this.id, this.a, this.b, this.name, this.kind);
  final int id, a, b;
  final String name, kind;
}

class SimBranch {
  const SimBranch(this.zone, this.name, this.key, this.node, this.pos);
  final String zone, name, key;
  final int node;
  final Offset pos;
}

class SimColonia {
  const SimColonia(this.name, this.node, this.label);
  final String name, label;
  final int node;
}

/// Comandos absolutos M, C y S del trazo del río.
Path parseSvgPath(String d) {
  final tokens = RegExp(r'[MCS]|-?\d+(?:\.\d+)?').allMatches(d).map((m) => m.group(0)!).toList();
  final path = Path();
  var i = 0;
  String cmd = 'M';
  Offset? lastCtrl;
  Offset current = Offset.zero;
  double next() => double.parse(tokens[i++]);
  while (i < tokens.length) {
    if (RegExp(r'[MCS]').hasMatch(tokens[i])) cmd = tokens[i++];
    switch (cmd) {
      case 'M':
        current = Offset(next(), next());
        path.moveTo(current.dx, current.dy);
        lastCtrl = null;
      case 'C':
        final c1 = Offset(next(), next()), c2 = Offset(next(), next()), p = Offset(next(), next());
        path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p.dx, p.dy);
        lastCtrl = c2; current = p;
      case 'S':
        final c1 = lastCtrl == null ? current : current * 2 - lastCtrl;
        final c2 = Offset(next(), next()), p = Offset(next(), next());
        path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p.dx, p.dy);
        lastCtrl = c2; current = p;
    }
  }
  return path;
}

Offset pointOf(dynamic p) => p is Map
    ? Offset((p['x'] as num).toDouble(), (p['y'] as num).toDouble())
    : Offset(((p as List)[0] as num).toDouble(), (p[1] as num).toDouble());

List<Offset> pointsOf(dynamic list) => list == null ? const [] : [for (final p in list as List) pointOf(p)];

Color colorOf(String? hex, [Color fallback = CraftPalette.copper]) {
  if (hex == null || hex.length != 7) return fallback;
  return Color(int.parse('FF${hex.substring(1)}', radix: 16));
}

class SimCourierMark {
  const SimCourierMark({required this.id, required this.pos, required this.angle, required this.color,
    this.label, this.faded = false, this.halo = false, this.small = false});
  final int id;
  final Offset pos;
  final double angle;
  final Color color;
  final String? label;
  final bool faded, halo, small;
}

class SimRoute {
  const SimRoute(this.points, {required this.color, this.width = 6, this.dashed = false, this.opacity = 1});
  final List<Offset> points;
  final Color color;
  final double width, opacity;
  final bool dashed;
}

class SimPin {
  const SimPin(this.pos, {required this.color, this.label, this.small = false, this.pulse = false});
  final Offset pos;
  final Color color;
  final String? label;
  final bool small, pulse;
}

/// Mapa animado: suaviza la cámara y el movimiento de cada repartidor entre sondeos.
class SimMapView extends StatefulWidget {
  const SimMapView({
    super.key, required this.data, this.couriers = const [], this.routes = const [],
    this.pins = const [], this.focus = SimMapData.city, this.minWidth = 260, this.padding = 70,
    this.zones = false, this.closed = const {}, this.onTapNode, this.hint,
  });

  final SimMapData data;
  final List<SimCourierMark> couriers;
  final List<SimRoute> routes;
  final List<SimPin> pins;
  final List<Offset> focus;
  final double minWidth, padding;
  final bool zones;
  final Set<int> closed;
  final ValueChanged<int>? onTapNode;
  final String? hint;

  @override
  State<SimMapView> createState() => _SimMapViewState();
}

class _SimMapViewState extends State<SimMapView> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  Rect? _view;
  Size _size = Size.zero;
  final Map<int, Offset> _shown = {};
  final Map<int, double> _angle = {};
  double _pulse = 0;
  ui.Picture? _base;
  Object? _baseKey;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _base?.dispose();
    super.dispose();
  }

  void _tick(Duration now) {
    final dt = ((now - _last).inMicroseconds / 1e6).clamp(0.0, 0.1);
    _last = now;
    if (_size.isEmpty) return;
    final snap = reduceCraftMotion(context);
    final k = snap ? 1.0 : 1 - math.exp(-dt * 5);
    final target = _fit(_size);
    _view = _view == null || snap ? target : Rect.fromLTRB(
      _lerp(_view!.left, target.left, k), _lerp(_view!.top, target.top, k),
      _lerp(_view!.right, target.right, k), _lerp(_view!.bottom, target.bottom, k));
    final m = snap ? 1.0 : 1 - math.exp(-dt * 3.2);
    final ids = <int>{};
    for (final c in widget.couriers) {
      ids.add(c.id);
      final prev = _shown[c.id];
      _shown[c.id] = prev == null || (prev - c.pos).distance > 160 ? c.pos : Offset.lerp(prev, c.pos, m)!;
      final a = _angle[c.id] ?? c.angle;
      var diff = c.angle - a;
      while (diff > math.pi) { diff -= 2 * math.pi; }
      while (diff < -math.pi) { diff += 2 * math.pi; }
      _angle[c.id] = a + diff * m;
    }
    _shown.removeWhere((id, _) => !ids.contains(id));
    _pulse = (_pulse + dt / 1.6) % 1;
    setState(() {});
  }

  static double _lerp(double a, double b, double t) => a + (b - a) * t;

  Rect _fit(Size size) {
    final aspect = size.width / size.height;
    final pts = widget.focus.isEmpty ? SimMapData.city : widget.focus;
    var x0 = double.infinity, y0 = double.infinity, x1 = -double.infinity, y1 = -double.infinity;
    for (final p in pts) {
      x0 = math.min(x0, p.dx); y0 = math.min(y0, p.dy);
      x1 = math.max(x1, p.dx); y1 = math.max(y1, p.dy);
    }
    var w = math.max(x1 - x0 + 2 * widget.padding, widget.minWidth);
    var h = w / aspect;
    if (h < y1 - y0 + 2 * widget.padding) {
      h = y1 - y0 + 2 * widget.padding;
      w = h * aspect;
    }
    final c = Offset((x0 + x1) / 2, (y0 + y1) / 2);
    return Rect.fromCenter(center: c, width: w, height: h);
  }

  ui.Picture _basePicture(bool dark) {
    final key = Object.hash(widget.data, dark, widget.zones, Object.hashAllUnordered(widget.closed));
    if (_base != null && _baseKey == key) return _base!;
    _base?.dispose();
    final recorder = ui.PictureRecorder();
    _MapBase(widget.data, dark, widget.zones, widget.closed).paint(Canvas(recorder));
    _baseKey = key;
    return _base = recorder.endRecording();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return LayoutBuilder(builder: (context, constraints) {
      _size = constraints.biggest;
      final view = _view ?? _fit(_size);
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: widget.onTapNode == null ? null : (details) {
          final s = _size.width / view.width;
          final p = view.topLeft + details.localPosition / s;
          widget.onTapNode!(widget.data.nearestNode(p, skipBranches: true));
        },
        child: Stack(fit: StackFit.expand, children: [
          ClipRect(child: CustomPaint(painter: _SimPainter(
            base: _basePicture(dark), view: view, dark: dark, data: widget.data,
            couriers: [for (final c in widget.couriers)
              (c, _shown[c.id] ?? c.pos, _angle[c.id] ?? c.angle)],
            routes: widget.routes, pins: widget.pins, pulse: _pulse,
          ))),
          Positioned(left: 8, bottom: 8, child: _Badge('GPS simulado · mapa esquemático', dark: dark)),
          if (widget.hint != null)
            Positioned(left: 8, right: 8, top: 8, child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: CraftPalette.petroleum.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(12)),
              child: Text(widget.hint!, style: CraftType.body(size: 13, color: Colors.white, weight: FontWeight.w700)),
            )),
        ]),
      );
    });
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text, {required this.dark});
  final String text;
  final bool dark;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
    decoration: BoxDecoration(
      color: (dark ? CraftPalette.nightCard : Colors.white).withValues(alpha: 0.92),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: dark ? CraftPalette.nightLine : CraftPalette.line)),
    child: Text(text, style: CraftType.body(size: 10.5, color: dark ? CraftPalette.nightQuiet : CraftPalette.quiet)),
  );
}

const zoneColors = {'norte': Color(0xFF0B6E8C), 'centro': Color(0xFFE5A100), 'sur': Color(0xFF7A4FD1)};

/// Capa estática (calles, parques, río, nombres y sucursales) en coordenadas del mapa.
class _MapBase {
  _MapBase(this.data, this.dark, this.zones, this.closed);
  final SimMapData data;
  final bool dark, zones;
  final Set<int> closed;

  void paint(Canvas canvas) {
    final bg = dark ? const Color(0xFF0C2229) : const Color(0xFFE4EBED);
    canvas.drawRect(const Rect.fromLTWH(-600, -600, 2200, 1920), Paint()..color = bg);
    if (zones) {
      for (var x = -200.0; x < 1200; x += 25) {
        for (var y = -200.0; y < 920; y += 25) {
          final zone = data.zoneFor(Offset(x + 12, y + 12));
          canvas.drawRect(Rect.fromLTWH(x, y, 25, 25),
            Paint()..color = zoneColors[zone]!.withValues(alpha: dark ? 0.14 : 0.09));
        }
      }
    }
    final park = Paint()..color = dark ? const Color(0xFF1C4433) : const Color(0xFFCBE2C2);
    for (final r in data.parks) {
      canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(8)), park);
    }
    canvas.drawPath(data.river, Paint()
      ..color = dark ? const Color(0xFF1D5468) : const Color(0xFFA5D0E2)
      ..style = PaintingStyle.stroke..strokeWidth = 16..strokeCap = StrokeCap.round);
    const widths = {'anillo': (14.0, 10.0), 'avenida': (11.0, 7.5), 'calle': (8.0, 5.0)};
    final casing = Paint()..color = dark ? const Color(0xFF2A4952) : const Color(0xFFBFCBD1)..strokeCap = StrokeCap.round;
    final fill = Paint()..color = dark ? const Color(0xFF3B5C66) : Colors.white..strokeCap = StrokeCap.round;
    for (final e in data.edges) {
      final w = widths[e.kind] ?? (8.0, 5.0);
      canvas.drawLine(data.nodes[e.a], data.nodes[e.b], casing..strokeWidth = w.$1);
    }
    for (final e in data.edges) {
      final w = widths[e.kind] ?? (8.0, 5.0);
      canvas.drawLine(data.nodes[e.a], data.nodes[e.b], fill..strokeWidth = w.$2);
    }
    for (final e in data.edges.where((e) => closed.contains(e.id))) {
      _dashed(canvas, [data.nodes[e.a], data.nodes[e.b]], Paint()
        ..color = const Color(0xFFD64545)..strokeWidth = 6..strokeCap = StrokeCap.round, 8, 6);
      _text(canvas, '×', (data.nodes[e.a] + data.nodes[e.b]) / 2, 18, const Color(0xFFD64545), bold: true);
    }
    final street = dark ? const Color(0xFF8FAEB5) : const Color(0xFF6C7E87);
    for (final (name, y) in data.streetsH) {
      _text(canvas, name, Offset(845, y - 10), 8.5, street);
    }
    for (final (name, x) in data.streetsV) {
      canvas.save();
      canvas.translate(x - 9, 125);
      canvas.rotate(-math.pi / 2);
      _text(canvas, name, Offset.zero, 8.5, street);
      canvas.restore();
    }
    final mark = dark ? const Color(0xFFCDE3DF) : const Color(0xFF3C535E);
    for (final (name, at) in data.landmarks) {
      _text(canvas, name, at, name == 'UAA' ? 11 : 9.5, mark, bold: true);
    }
    canvas.drawCircle(const Offset(500, 360), 5, Paint()..color = mark);
    for (final b in data.branches) {
      final r = RRect.fromRectAndRadius(Rect.fromCenter(center: b.pos, width: 26, height: 26), const Radius.circular(7));
      canvas.drawRRect(r, Paint()..color = const Color(0xFF0B6E8C));
      canvas.drawRRect(r, Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 3);
      _text(canvas, b.key, b.pos, 14, Colors.white, bold: true, halo: false);
      _text(canvas, b.name, b.pos + const Offset(0, 25), 9, dark ? CraftPalette.mint : const Color(0xFF07566E), bold: true);
    }
  }
}

void _text(Canvas canvas, String text, Offset center, double size, Color color, {bool bold = false, bool halo = true}) {
  final style = TextStyle(fontSize: size, color: color, fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
  );
  if (halo) {
    final outline = TextPainter(text: TextSpan(text: text, style: style.copyWith(
      foreground: Paint()..style = PaintingStyle.stroke..strokeWidth = 3
        ..color = color.computeLuminance() > 0.5 ? const Color(0xCC0C2229) : const Color(0xE6FFFFFF))),
      textDirection: TextDirection.ltr)..layout();
    outline.paint(canvas, center - Offset(outline.width / 2, outline.height / 2));
  }
  final painter = TextPainter(text: TextSpan(text: text, style: style), textDirection: TextDirection.ltr)..layout();
  painter.paint(canvas, center - Offset(painter.width / 2, painter.height / 2));
}

void _dashed(Canvas canvas, List<Offset> pts, Paint paint, double on, double off) {
  for (var i = 0; i < pts.length - 1; i++) {
    final a = pts[i], b = pts[i + 1];
    final len = (b - a).distance;
    if (len == 0) continue;
    final dir = (b - a) / len;
    for (var d = 0.0; d < len; d += on + off) {
      canvas.drawLine(a + dir * d, a + dir * math.min(d + on, len), paint);
    }
  }
}

class _SimPainter extends CustomPainter {
  _SimPainter({required this.base, required this.view, required this.dark, required this.data,
    required this.couriers, required this.routes, required this.pins, required this.pulse});
  final ui.Picture base;
  final Rect view;
  final bool dark;
  final SimMapData data;
  final List<(SimCourierMark, Offset, double)> couriers;
  final List<SimRoute> routes;
  final List<SimPin> pins;
  final double pulse;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / view.width;
    canvas.save();
    canvas.scale(s);
    canvas.translate(-view.left, -view.top);
    canvas.drawPicture(base);
    for (final r in routes) {
      if (r.points.length < 2) continue;
      final paint = Paint()
        ..color = r.color.withValues(alpha: r.opacity)..strokeWidth = r.width
        ..style = PaintingStyle.stroke..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
      if (r.dashed) {
        _dashed(canvas, r.points, paint, r.width * 1.4, r.width * 1.6);
      } else {
        canvas.drawPath(Path()..addPolygon(r.points, false), paint);
      }
    }
    for (final p in pins) {
      final k = p.small ? 0.75 : 1.0;
      canvas.save();
      canvas.translate(p.pos.dx, p.pos.dy);
      canvas.scale(k);
      if (p.pulse) {
        canvas.drawCircle(Offset.zero, 10 + 22 * pulse, Paint()..color = p.color.withValues(alpha: 0.35 * (1 - pulse)));
      }
      final drop = Path()
        ..moveTo(0, 0)..lineTo(-7, -14)
        ..arcToPoint(const Offset(7, -14), radius: const Radius.circular(9), largeArc: true)
        ..close();
      canvas.drawPath(drop, Paint()..color = p.color);
      canvas.drawPath(drop, Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 2);
      canvas.drawCircle(const Offset(0, -19), 3.5, Paint()..color = Colors.white);
      if (p.label != null) {
        _text(canvas, p.label!, const Offset(0, 14), 9.5, dark ? Colors.white : const Color(0xFF10222B), bold: true);
      }
      canvas.restore();
    }
    for (final (c, pos, angle) in couriers) {
      final k = c.small ? 0.7 : 1.0;
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.scale(k);
      final color = c.faded ? c.color.withValues(alpha: 0.55) : c.color;
      if (c.halo) canvas.drawCircle(Offset.zero, 18, Paint()..color = c.color.withValues(alpha: 0.28));
      canvas.drawCircle(Offset.zero, 10.5, Paint()..color = color);
      canvas.drawCircle(Offset.zero, 10.5, Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 3);
      canvas.save();
      canvas.rotate(angle + math.pi / 2);
      canvas.drawPath(Path()..moveTo(0, -6)..lineTo(5, 5)..lineTo(0, 2.5)..lineTo(-5, 5)..close(),
        Paint()..color = Colors.white);
      canvas.restore();
      if (c.label != null) {
        _text(canvas, c.label!, const Offset(0, 25), 10, dark ? Colors.white : const Color(0xFF10222B), bold: true);
      }
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SimPainter old) => true;
}
