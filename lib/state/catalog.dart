import 'dart:async';
import 'dart:convert';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:http/http.dart' as http;

import '../models/catalog.dart';

List<Product> decodeCatalog(String source) {
  final products = (jsonDecode(source) as List)
      .map((row) => Product.fromJson(row as Json))
      .toList(growable: false);
  if (products.isEmpty ||
      products.map((model) => model.id).toSet().length != products.length) {
    throw const FormatException('Invalid catalog');
  }
  return products;
}

class CatalogState {
  const CatalogState({
    this.products,
    this.offline = false,
    this.error = false,
    this.recovering = false,
  });
  final List<Product>? products;
  final bool offline;
  final bool error;
  final bool recovering;
  bool get blocked => products == null || offline || error || recovering;
}

class CatalogCubit extends Cubit<CatalogState> {
  CatalogCubit(
    this.client,
    Uri endpoint,
    Stream<bool>? connections, {
    this.saveEndpoint,
  }) : _endpoint = endpoint,
       super(const CatalogState()) {
    _connection = connections?.distinct().listen(
      _onConnection,
      onError: (Object _) {},
    );
    unawaited(refresh());
  }

  final http.Client client;
  final Future<void> Function(Uri)? saveEndpoint;
  Uri _endpoint;
  Uri get endpoint => _endpoint;

  Future<void> changeEndpoint(Uri next) async {
    await saveEndpoint?.call(next);
    if (isClosed) return;
    _endpoint = next;
    ++_generation;
    _pending = null;
    emit(CatalogState(offline: state.offline, recovering: !state.offline));
    await refresh();
  }

  StreamSubscription<bool>? _connection;
  Future<void>? _pending;
  int _generation = 0;

  void _onConnection(bool online) {
    if (!online) {
      ++_generation;
      _pending = null;
      emit(CatalogState(products: state.products, offline: true));
    } else if (state.offline || state.error) {
      emit(CatalogState(products: state.products, recovering: true));
      unawaited(refresh());
    }
  }

  Future<void> refresh() async {
    if (state.offline || isClosed) return;
    if (_pending case final pending?) return pending;
    if (state.error) {
      emit(CatalogState(products: state.products, recovering: true));
    }
    final generation = ++_generation;
    final pending = _fetch(generation);
    _pending = pending;
    try {
      await pending;
    } finally {
      if (_pending == pending) _pending = null;
    }
  }

  Future<void> _fetch(int generation) async {
    try {
      final response = await client
          .get(endpoint)
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) {
        throw const FormatException('Catalog request failed');
      }
      final products = decodeCatalog(utf8.decode(response.bodyBytes));
      if (!isClosed && generation == _generation) {
        emit(CatalogState(products: products));
      }
    } catch (_) {
      if (!isClosed && generation == _generation) {
        emit(CatalogState(products: state.products, error: true));
      }
    }
  }

  @override
  Future<void> close() async {
    ++_generation;
    await _connection?.cancel();
    client.close();
    await super.close();
  }
}
