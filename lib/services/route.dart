import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';

import '../models/catalog.dart';

typedef Coordinate = ({double lat, double lon});
typedef Road = ({double km, double minutes, List<Coordinate> points});

const demoPickup = <String, Coordinate>{
  'budget-byte': (lat: 43.2520, lon: 76.9286),
  'qazaq-tech': (lat: 43.2389, lon: 76.8897),
  'steppe-electronics': (lat: 42.3417, lon: 69.5901),
  'nomad-digital': (lat: 51.1694, lon: 71.4491),
};

Uri googlePin(Coordinate pin) => Uri.https('www.google.com', '/maps/search/', {
  'api': '1',
  'query': '${pin.lat},${pin.lon}',
});

Uri googleRoute(Coordinate pin, Coordinate? origin) =>
    Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      if (origin != null) 'origin': '${origin.lat},${origin.lon}',
      'destination': '${pin.lat},${pin.lon}',
      'travelmode': 'driving',
    });

class StoreRoutes {
  StoreRoutes(this.httpClient);
  final http.Client httpClient;
  DateTime? _lastRequest;

  Future<Road> load(Coordinate from, Coordinate to) async {
    final now = DateTime.now();
    if (_lastRequest != null &&
        now.difference(_lastRequest!) < const Duration(seconds: 1)) {
      throw StateError('Wait a moment before retrying.');
    }
    _lastRequest = now;
    final pairs = '${from.lon},${from.lat};${to.lon},${to.lat}';
    final response = await httpClient
        .get(
          Uri.https(
            'routing.openstreetmap.de',
            '/routed-car/route/v1/driving/$pairs',
            {'overview': 'simplified', 'geometries': 'geojson'},
          ),
          headers: {
            if (!kIsWeb) 'User-Agent': 'CheapTech/1.0 (course project)',
          },
        )
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) {
      throw FormatException('Routing service HTTP ${response.statusCode}.');
    }
    final json = jsonDecode(response.body) as Json;
    if (json['code'] != 'Ok') {
      throw const FormatException('No driving route found.');
    }
    final routes = json['routes'] as List;
    if (routes.isEmpty) throw const FormatException('No driving route found.');
    final road = routes.first as Json;
    final distance = road['distance'];
    final duration = road['duration'];
    if (distance is! num ||
        !distance.isFinite ||
        distance < 0 ||
        duration is! num ||
        !duration.isFinite ||
        duration < 0) {
      throw const FormatException('Invalid route measurements.');
    }
    final geometry = (road['geometry'] as Json)['coordinates'] as List;
    final points = <Coordinate>[];
    for (final point in geometry) {
      if (point case [num lon, num lat]
          when lat.isFinite &&
              lon.isFinite &&
              lat.abs() <= 90 &&
              lon.abs() <= 180) {
        points.add((lat: lat.toDouble(), lon: lon.toDouble()));
      } else {
        throw const FormatException('Invalid route coordinates.');
      }
    }
    if (points.length < 2) throw const FormatException('No route geometry.');
    return (
      km: distance.toDouble() / 1000,
      minutes: duration.toDouble() / 60,
      points: points,
    );
  }
}
