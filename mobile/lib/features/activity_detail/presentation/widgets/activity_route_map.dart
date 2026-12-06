import 'dart:convert';
import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../domain/activity_detail_models.dart';

class ActivityRouteMap extends StatefulWidget {
  const ActivityRouteMap({
    required this.stream,
    required this.activeIndex,
    required this.isDark,
    this.useFallbackPainter = false,
    super.key,
  });

  final ActivityStream stream;
  final ValueNotifier<int?> activeIndex;
  final bool isDark;
  final bool useFallbackPainter;

  @override
  State<ActivityRouteMap> createState() => _ActivityRouteMapState();
}

class _ActivityRouteMapState extends State<ActivityRouteMap> {
  MapLibreMapController? _controller;
  Circle? _activeMarker;
  bool _styleLoaded = false;

  late List<({int sampleIndex, LatLng latLng})> _points;
  late Map<int, LatLng> _bySampleIndex;

  @override
  void initState() {
    super.initState();
    _rebuildPoints();
    widget.activeIndex.addListener(_onActiveIndexChanged);
  }

  @override
  void didUpdateWidget(covariant ActivityRouteMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeIndex != widget.activeIndex) {
      oldWidget.activeIndex.removeListener(_onActiveIndexChanged);
      widget.activeIndex.addListener(_onActiveIndexChanged);
    }
    if (oldWidget.stream != widget.stream) {
      _rebuildPoints();
      if (_styleLoaded) {
        _renderRouteAndMarker();
      }
    }
  }

  @override
  void dispose() {
    widget.activeIndex.removeListener(_onActiveIndexChanged);
    super.dispose();
  }

  void _rebuildPoints() {
    final pts = <({int sampleIndex, LatLng latLng})>[];
    final byIdx = <int, LatLng>{};
    final len = math.min(widget.stream.lat.length, widget.stream.lng.length);
    for (var i = 0; i < len; i++) {
      final lat = widget.stream.lat[i];
      final lng = widget.stream.lng[i];
      if (lat != null && lng != null && lat.isFinite && lng.isFinite) {
        final ll = LatLng(lat, lng);
        pts.add((sampleIndex: i, latLng: ll));
        byIdx[i] = ll;
      }
    }
    _points = pts;
    _bySampleIndex = byIdx;
  }

  LatLng? _resolvePointForSample(int? idx) {
    if (_points.isEmpty) return null;
    if (idx == null) return _points.first.latLng;
    final exact = _bySampleIndex[idx];
    if (exact != null) return exact;
    var best = _points.first;
    var bestDist = (best.sampleIndex - idx).abs();
    for (final p in _points) {
      final d = (p.sampleIndex - idx).abs();
      if (d < bestDist) {
        best = p;
        bestDist = d;
      }
    }
    return best.latLng;
  }

  Future<void> _onStyleLoaded() async {
    _styleLoaded = true;
    await _renderRouteAndMarker();
  }

  Future<void> _renderRouteAndMarker() async {
    final controller = _controller;
    if (controller == null || _points.length < 2) return;

    await controller.clearLines();
    await controller.clearCircles();
    _activeMarker = null;

    final coords = _points.map((p) => p.latLng).toList();
    await controller.addLine(
      LineOptions(
        geometry: coords,
        lineColor: widget.isDark ? '#5AA9FF' : '#2563EB',
        lineWidth: 4.0,
        lineOpacity: 0.92,
      ),
    );

    final bounds = _computeBounds(coords);
    await controller.moveCamera(
      CameraUpdate.newLatLngBounds(
        bounds,
        left: 36,
        top: 28,
        right: 36,
        bottom: 28,
      ),
    );

    final startPoint = _resolvePointForSample(widget.activeIndex.value);
    if (startPoint != null) {
      _activeMarker = await controller.addCircle(
        CircleOptions(
          geometry: startPoint,
          circleRadius: 7.0,
          circleColor: widget.isDark ? '#4ADE80' : '#16A34A',
          circleStrokeColor: '#FFFFFF',
          circleStrokeWidth: 2.0,
        ),
      );
    }
  }

  Future<void> _onActiveIndexChanged() async {
    if (widget.useFallbackPainter) return;
    final controller = _controller;
    final marker = _activeMarker;
    if (controller == null || marker == null || !_styleLoaded) return;
    final target = _resolvePointForSample(widget.activeIndex.value);
    if (target == null) return;
    await controller.updateCircle(
      marker,
      CircleOptions(geometry: target),
    );
  }

  LatLngBounds _computeBounds(List<LatLng> coords) {
    var minLat = coords.first.latitude;
    var maxLat = coords.first.latitude;
    var minLng = coords.first.longitude;
    var maxLng = coords.first.longitude;
    for (final c in coords) {
      if (c.latitude < minLat) minLat = c.latitude;
      if (c.latitude > maxLat) maxLat = c.latitude;
      if (c.longitude < minLng) minLng = c.longitude;
      if (c.longitude > maxLng) maxLng = c.longitude;
    }
    return LatLngBounds(
      southwest: LatLng(minLat, minLng),
      northeast: LatLng(maxLat, maxLng),
    );
  }

  String _inlineMapStyleJson(bool isDark) {
    final tileUrl = isDark
        ? 'https://basemaps.cartocdn.com/dark_all/{z}/{x}/{y}.png'
        : 'https://basemaps.cartocdn.com/light_all/{z}/{x}/{y}.png';
    return jsonEncode({
      'version': 8,
      'sources': {
        'carto': {
          'type': 'raster',
          'tiles': [tileUrl],
          'tileSize': 256,
        },
      },
      'layers': [
        {
          'id': 'carto-tiles',
          'type': 'raster',
          'source': 'carto',
          'minzoom': 0,
          'maxzoom': 19,
        },
      ],
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;

    if (_points.length < 2) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(Icons.map_outlined, color: t.muted),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Tidak ada data rute GPS (aktivitas indoor / treadmill).',
                  style: TextStyle(color: t.muted, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (widget.useFallbackPainter) {
      return Card(
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          height: 184,
          width: double.infinity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              RepaintBoundary(
                child: CustomPaint(
                  painter: _FallbackRoutePainter(
                    points: _points,
                    activeIndex: widget.activeIndex,
                    tokens: t,
                  ),
                ),
              ),
              _MapCornerLabel(tokens: t),
            ],
          ),
        ),
      );
    }

    return Card(
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        height: 196,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: [
            MapLibreMap(
              styleString: _inlineMapStyleJson(widget.isDark),
              initialCameraPosition: CameraPosition(
                target: _points.first.latLng,
                zoom: 14,
              ),
              compassEnabled: false,
              rotateGesturesEnabled: false,
              tiltGesturesEnabled: false,
              onMapCreated: (controller) {
                _controller = controller;
              },
              onStyleLoadedCallback: _onStyleLoaded,
            ),
            _MapCornerLabel(tokens: t),
          ],
        ),
      ),
    );
  }
}

class _MapCornerLabel extends StatelessWidget {
  const _MapCornerLabel({required this.tokens});

  final AppColorTokens tokens;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 12,
      bottom: 10,
      child: IgnorePointer(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: tokens.surface.withValues(alpha: 0.86),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            'PETA RUTE',
            style: TextStyle(
              color: tokens.muted,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
            ),
          ),
        ),
      ),
    );
  }
}

class _FallbackRoutePainter extends CustomPainter {
  _FallbackRoutePainter({
    required this.points,
    required this.activeIndex,
    required this.tokens,
  }) : super(repaint: activeIndex);

  final List<({int sampleIndex, LatLng latLng})> points;
  final ValueNotifier<int?> activeIndex;
  final AppColorTokens tokens;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;

    var minLat = points.first.latLng.latitude;
    var maxLat = minLat;
    var minLng = points.first.latLng.longitude;
    var maxLng = minLng;
    for (final p in points) {
      if (p.latLng.latitude < minLat) minLat = p.latLng.latitude;
      if (p.latLng.latitude > maxLat) maxLat = p.latLng.latitude;
      if (p.latLng.longitude < minLng) minLng = p.latLng.longitude;
      if (p.latLng.longitude > maxLng) maxLng = p.latLng.longitude;
    }

    final dLat = math.max(0.0001, maxLat - minLat);
    final dLng = math.max(0.0001, maxLng - minLng);
    const pad = 20.0;
    final w = math.max(1.0, size.width - pad * 2);
    final h = math.max(1.0, size.height - pad * 2);

    Offset project(LatLng ll) {
      final x = pad + ((ll.longitude - minLng) / dLng) * w;
      final y = pad + (1 - (ll.latitude - minLat) / dLat) * h;
      return Offset(x, y);
    }

    final firstPt = project(points.first.latLng);
    final path = Path()..moveTo(firstPt.dx, firstPt.dy);
    for (final p in points.skip(1)) {
      final pt = project(p.latLng);
      path.lineTo(pt.dx, pt.dy);
    }

    canvas.drawPath(
      path,
      Paint()
        ..color = tokens.pace
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    final idx = activeIndex.value;
    var activePoint = points.first;
    if (idx != null) {
      var bestDist = (activePoint.sampleIndex - idx).abs();
      for (final p in points) {
        final d = (p.sampleIndex - idx).abs();
        if (d < bestDist) {
          activePoint = p;
          bestDist = d;
        }
      }
    }
    final marker = project(activePoint.latLng);
    canvas.drawCircle(marker, 6, Paint()..color = tokens.accent);
    canvas.drawCircle(
      marker,
      6,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant _FallbackRoutePainter oldDelegate) {
    return oldDelegate.points != points || oldDelegate.tokens != tokens;
  }
}
