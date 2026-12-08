import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/catalog.dart';
import '../services/route.dart';
import 'design.dart';

class StoreRoute extends StatefulWidget {
  const StoreRoute(this.offer, {super.key});
  final Offer offer;
  @override
  State<StoreRoute> createState() => _StoreRouteState();
}

class _StoreRouteState extends State<StoreRoute> {
  Coordinate? _origin;
  Road? _road;
  String? _error;
  bool _busy = false;

  Future<void> _find(Coordinate pin) async {
    final routes = context.read<StoreRoutes>();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw 'Turn on location services or use Google Maps.';
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission != LocationPermission.whileInUse &&
          permission != LocationPermission.always) {
        throw 'Location permission is off. You can still open the destination in Google Maps.';
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 12),
        ),
      );
      if (!mounted) return;
      final from = (lat: position.latitude, lon: position.longitude);
      setState(() => _origin = from);
      final road = await routes.load(from, pin);
      if (mounted) setState(() => _road = road);
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is String
              ? error
              : 'Could not calculate the route. Try again or open Google Maps.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(Uri url) async {
    try {
      if (await launchUrl(url, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // Leave the page and coordinates available if no maps app can be opened.
    }
    if (mounted) toast(context, 'Could not open the map.');
  }

  @override
  Widget build(BuildContext context) {
    final pin = demoPickup[widget.offer.storeId]!;
    final road = _road;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Pickup location')),
      body: ScrollPage(
        children: [
          const Section('Approximate pickup point'),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${widget.offer.store} · ${storeOrigins[widget.offer.storeId]}',
                  style: theme.textTheme.titleMedium,
                ),
                SelectableText(
                  '${pin.lat.toStringAsFixed(5)}, ${pin.lon.toStringAsFixed(5)}',
                ),
                const Text('Coordinates are approximate.'),
                if (_origin case final origin?)
                  Text(
                    'Your location · ${origin.lat.toStringAsFixed(5)}, ${origin.lon.toStringAsFixed(5)}',
                  ),
                if (_busy) const LinearProgressIndicator(),
                if (_error case final error?) Text(error),
                if (road != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    '${road.km.toStringAsFixed(1)} km · about ${road.minutes.ceil()} min',
                  ),
                  SizedBox(
                    height: 188,
                    width: double.infinity,
                    child: CustomPaint(
                      painter: _RoadPainter(
                        road.points,
                        theme.colorScheme.primary,
                      ),
                    ),
                  ),
                  const Text('Route diagram · start / destination'),
                  TextButton(
                    onPressed: () => _open(
                      Uri.parse('https://www.openstreetmap.org/copyright'),
                    ),
                    child: const Text(
                      'FOSSGIS / OSRM · © OpenStreetMap contributors',
                    ),
                  ),
                ],
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: _busy ? null : () => _find(pin),
                      icon: const Icon(Icons.my_location),
                      label: const Text('Find route from me'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _open(googlePin(pin)),
                      icon: const Icon(Icons.place_outlined),
                      label: const Text('Show pin in Google Maps'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _open(googleRoute(pin, _origin)),
                      icon: const Icon(Icons.directions),
                      label: const Text('Directions in Google Maps'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RoadPainter extends CustomPainter {
  const _RoadPainter(this.points, this.color);
  final List<Coordinate> points;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final lats = points.map((point) => point.lat);
    final lons = points.map((point) => point.lon);
    final south = lats.reduce(math.min), north = lats.reduce(math.max);
    final west = lons.reduce(math.min), east = lons.reduce(math.max);
    final mid = (north + south) / 2;
    final ratio = math.max(.01, math.cos(mid * math.pi / 180));
    final scale = math.min(
      (size.width - 38) / math.max(.000001, (east - west) * ratio),
      (size.height - 38) / math.max(.000001, north - south),
    );
    final offsets = [
      for (final point in points)
        Offset(
          size.width / 2 + (point.lon - (east + west) / 2) * scale * ratio,
          size.height / 2 - (point.lat - mid) * scale,
        ),
    ];
    final backdrop = Paint()..color = color.withValues(alpha: .10);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(16)),
      backdrop,
    );
    final path = Path()..addPolygon(offsets, false);
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(offsets.first, 7, Paint()..color = Colors.green);
    canvas.drawCircle(offsets.last, 7, Paint()..color = Colors.redAccent);
  }

  @override
  bool shouldRepaint(_RoadPainter previous) =>
      previous.points != points || previous.color != color;
}
