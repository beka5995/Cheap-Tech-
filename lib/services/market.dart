import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/catalog.dart';

class Rate {
  const Rate(this.kztPerDollar, this.date);
  final double kztPerDollar;
  final String date;

  factory Rate.fromJson(Json data) {
    final value = data['rate'];
    final date = data['date'];
    if (data['base'] != 'USD' ||
        data['quote'] != 'KZT' ||
        value is! num ||
        !value.isFinite ||
        value <= 0 ||
        date is! String ||
        DateTime.tryParse(date) == null) {
      throw const FormatException('Invalid USD/KZT response');
    }
    return Rate(value.toDouble(), date);
  }
  Json toJson() => {
    'base': 'USD',
    'quote': 'KZT',
    'rate': kztPerDollar,
    'date': date,
  };
}

class RatesApi {
  RatesApi(this.client);
  final http.Client client;

  Future<Rate> load() async {
    try {
      final response = await client
          .get(Uri.https('api.frankfurter.dev', '/v2/rate/USD/KZT'))
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) {
        throw 'Exchange-rate service returned HTTP ${response.statusCode}.';
      }
      return Rate.fromJson(jsonDecode(response.body) as Json);
    } on TimeoutException {
      throw 'Exchange-rate request timed out.';
    } on http.ClientException {
      throw 'Check your internet and try again.';
    } on FormatException {
      throw 'The exchange-rate service returned invalid data.';
    } on TypeError {
      throw 'The exchange-rate service returned invalid data.';
    }
  }
}

class LocalStore {
  const LocalStore(this.prefs);
  final SharedPreferencesAsync prefs;
  Future<Json> read(String key) async {
    try {
      final value = jsonDecode(await prefs.getString(key) ?? '{}');
      return value is Json ? value : {};
    } on FormatException {
      return {};
    } on TypeError {
      return {};
    }
  }

  Future<void> write(String key, Json data) =>
      prefs.setString(key, jsonEncode(data));
}
