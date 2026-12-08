import 'package:flutter_bloc/flutter_bloc.dart';

import '../models/catalog.dart';
import '../services/market.dart';

class Preferences {
  const Preferences({
    this.city = 'Almaty',
    this.priority = 'Lowest total',
    this.dark = false,
    this.grid = true,
    this.showUsd = false,
    this.applyCoupons = true,
  });
  factory Preferences.fromJson(Json json) => Preferences(
    city: cities.contains(json['city']) ? json['city'] as String : cities.first,
    priority: priorities.contains(json['priority'])
        ? json['priority'] as String
        : priorities.first,
    dark: json['dark'] == true,
    grid: json['grid'] != false,
    showUsd: json['showUsd'] == true,
    applyCoupons: json['applyCoupons'] != false,
  );
  final String city, priority;
  final bool dark, grid, showUsd, applyCoupons;

  Json toJson() => {
    'city': city,
    'priority': priority,
    'dark': dark,
    'grid': grid,
    'showUsd': showUsd,
    'applyCoupons': applyCoupons,
  };
}

class PreferencesCubit extends Cubit<Preferences> {
  PreferencesCubit(this.store, super.initialState);
  final LocalStore store;
  Future<void> _pending = Future.value();

  Future<void> change(String key, Object value) {
    final save = _pending.then((_) async {
      final next = Preferences.fromJson({...state.toJson(), key: value});
      await store.write('preferences', next.toJson());
      if (!isClosed) emit(next);
    });
    _pending = save.then<void>((_) {}, onError: (Object _) {});
    return save;
  }
}

class RateState {
  const RateState({this.rate, this.loading = false, this.error});
  final Rate? rate;
  final bool loading;
  final String? error;
}

class RatesCubit extends Cubit<RateState> {
  RatesCubit(this.api, this.store, Rate? initial)
    : super(RateState(rate: initial));
  final RatesApi api;
  final LocalStore store;
  Future<void>? _pending;

  Future<void> refresh() =>
      _pending ??= _request().whenComplete(() => _pending = null);

  Future<void> _request() async {
    emit(RateState(rate: state.rate, loading: true));
    try {
      final rate = await api.load();
      await store.write('rate', rate.toJson());
      if (!isClosed) emit(RateState(rate: rate));
    } catch (error) {
      if (!isClosed) emit(RateState(rate: state.rate, error: error.toString()));
    }
  }
}
