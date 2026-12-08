import 'package:flutter_bloc/flutter_bloc.dart';

import '../models/catalog.dart';
import '../services/market.dart';

class Target {
  const Target(this.productId, this.city, this.finish, this.amount);
  final String productId, city, finish;
  final int amount;
  Json toJson() => {
    'id': productId,
    'city': city,
    'finish': finish,
    'amount': amount,
  };
  static Target? decode(Object? data) {
    if (data
        case {
          'id': String id,
          'city': String city,
          'finish': String finish,
          'amount': int amount,
        }
        when cities.contains(city) && amount > 0) {
      return Target(id, city, finish, amount);
    }
    return null;
  }
}

class PricePhoto {
  const PricePhoto(this.path, this.amount);
  final String path;
  final int amount;
  Json toJson() => {'path': path, 'amount': amount};
  static PricePhoto? decode(Object? data) {
    if (data case {'path': String path, 'amount': int amount} when amount > 0) {
      return PricePhoto(path, amount);
    }
    return null;
  }
}

class PlannerState {
  PlannerState.fromJson(Json json, {this.message})
    : selected = List.unmodifiable(_strings(json['selected']).take(3)),
      saved = Set.unmodifiable(_strings(json['saved'])),
      finishes = Map.unmodifiable({
        for (final entry in _map(json['finishes']).entries)
          if (entry.value is String) entry.key: entry.value as String,
      }),
      targets = Map.unmodifiable({
        for (final entry in _map(json['targets']).entries)
          entry.key: ?Target.decode(entry.value),
      }),
      photos = Map.unmodifiable({
        for (final entry in _map(json['photos']).entries)
          entry.key: ?PricePhoto.decode(entry.value),
      }),
      name = json['name'] is String ? json['name'] as String : '',
      points = json['points'] is int ? json['points'] as int : 0,
      claimed = json['claimed'] == true,
      coupons = List.unmodifiable(
        (json['coupons'] is List ? json['coupons'] as List : [])
            .map(Coupon.decode)
            .whereType<Coupon>(),
      );
  final List<String> selected;
  final Set<String> saved;
  final Map<String, String> finishes;
  final Map<String, Target> targets;
  final Map<String, PricePhoto> photos;
  final String name;
  final int points;
  final bool claimed;
  final List<Coupon> coupons;
  final String? message;

  static Iterable<String> _strings(Object? value) =>
      value is List ? value.whereType<String>().toSet() : const [];
  static Json _map(Object? value) => value is Json ? value : {};

  Json toJson() => {
    'selected': selected,
    'saved': saved.toList(),
    'finishes': finishes,
    'targets': targets.map((key, value) => MapEntry(key, value.toJson())),
    'photos': photos.map((key, value) => MapEntry(key, value.toJson())),
    'name': name,
    'points': points,
    'claimed': claimed,
    'coupons': coupons.map((coupon) => coupon.toJson()).toList(),
  };
}

sealed class PlanEvent {}

class SelectModel extends PlanEvent {
  SelectModel(this.ids);
  final List<String> ids;
}

class ToggleModel extends PlanEvent {
  ToggleModel(this.id);
  final String id;
}

class SelectFinish extends PlanEvent {
  SelectFinish(this.id, this.finish);
  final String id, finish;
}

class SaveModel extends PlanEvent {
  SaveModel(this.id);
  final String id;
}

class SetTarget extends PlanEvent {
  SetTarget(this.target);
  final Target target;
}

class RemoveTarget extends PlanEvent {
  RemoveTarget(this.id);
  final String id;
}

class AttachPhoto extends PlanEvent {
  AttachPhoto(this.id, this.photo);
  final String id;
  final PricePhoto? photo;
}

class SaveName extends PlanEvent {
  SaveName(this.name);
  final String name;
}

class RedeemCoupon extends PlanEvent {
  RedeemCoupon(this.store);
  final String store;
}

class PlannerBloc extends Bloc<PlanEvent, PlannerState> {
  PlannerBloc(this.store, this.catalog, super.initialState) {
    on<PlanEvent>(
      _apply,
      transformer: (events, mapper) => events.asyncExpand(mapper),
    );
  }
  final LocalStore store;
  final Map<String, Product> catalog;

  Future<void> _apply(PlanEvent event, Emitter<PlannerState> emit) async {
    final json = state.toJson();
    String? message;
    switch (event) {
      case SelectModel() || ToggleModel():
        final next = switch (event) {
          SelectModel(:final ids) => ids.toSet(),
          ToggleModel(:final id) =>
            state.selected.contains(id)
                ? {...state.selected.where((selected) => selected != id)}
                : {...state.selected, id},
          _ => throw StateError('Unexpected selection event'),
        };
        if (next.length > 3 ||
            next.map((id) => catalog[id]?.category).toSet().length > 1 ||
            next.any((id) => !catalog.containsKey(id))) {
          message = 'Choose up to three models from one category.';
        } else {
          json['selected'] = next.toList();
        }
      case SelectFinish(:final id, :final finish):
        if (catalog[id]?.finishes.any((options) => options.name == finish) ??
            false) {
          json['finishes'] = {...state.finishes, id: finish};
        }
      case SaveModel(:final id):
        final saved = {...state.saved};
        if (!saved.remove(id)) saved.add(id);
        json['saved'] = saved.toList();
      case SetTarget(:final target):
        (json['targets'] as Json)[target.productId] = target.toJson();
      case RemoveTarget(:final id):
        (json['targets'] as Json).remove(id);
      case AttachPhoto(:final id, :final photo):
        final photos = json['photos'] as Json;
        if (photo == null) {
          photos.remove(id);
        } else {
          photos[id] = photo.toJson();
        }
      case SaveName(:final name):
        json['name'] = name;
        if (!state.claimed) {
          json['claimed'] = true;
          json['points'] = state.points + 100;
        }
      case RedeemCoupon(store: final partner):
        if (state.points < 100 || !partners.containsKey(partner)) {
          message = 'A coupon costs 100 points.';
        } else {
          json['points'] = state.points - 100;
          json['coupons'] = [
            ...state.coupons,
            Coupon(partner, DateTime.now()),
          ].map((value) => value.toJson()).toList();
          message = 'Coupon saved.';
        }
    }
    try {
      await store.write('planner', json);
      emit(PlannerState.fromJson(json, message: message));
    } catch (_) {
      emit(
        PlannerState.fromJson(
          state.toJson(),
          message: 'Could not save changes. Try again.',
        ),
      );
    }
  }
}
