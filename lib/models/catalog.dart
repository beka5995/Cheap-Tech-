typedef Json = Map<String, dynamic>;

const cities = ['Almaty', 'Astana', 'Shymkent'];
const priorities = ['Lowest total', 'Fastest delivery', 'With warranty'];
const partners = {
  'qazaq-tech': 'QazaqTech Market',
  'nomad-digital': 'Nomad Digital',
};

class Finish {
  Finish.fromJson(Json data)
    : name = data['name'] as String,
      hex = data['hex'] as String,
      image = data['image'] as String,
      gallery = [
        data['image'] as String,
        for (final extra in data['extraImages'] as List? ?? [])
          extra['src'] as String,
      ];
  final String name;
  final String hex;
  final String image;
  final List<String> gallery;
}

class Product {
  Product.fromJson(Json data)
    : id = data['id'] as String,
      title = data['name'] as String,
      brand = data['brand'] as String,
      description = data['specification'] as String,
      category = data['category'] as String,
      image = data['image'] as String,
      price = data['priceValue'] as int,
      specs = {
        for (final group in data['specifications'] as List)
          group['title'] as String: {
            for (final row in group['rows'] as List)
              row['label'] as String: row['value'] as String,
          },
      },
      finishes = (data['colors'] as List)
          .map((row) => Finish.fromJson(row as Json))
          .toList(growable: false),
      offers = (data['offersByColor'] as Json).map(
        (name, rows) => MapEntry(
          name,
          (rows as List).map((row) => Offer.fromJson(row as Json)).toList(),
        ),
      ),
      history = (data['priceHistory'] as List)
          .map((row) => PricePoint(row['date'] as String, row['price'] as int))
          .toList(growable: false),
      metrics = (data['metrics'] as Json).map(
        (name, row) => MapEntry(name, (
          value: (row['value'] as num).toDouble(),
          unit: row['unit'] as String,
        )),
      );
  final String id, title, brand, description, category, image;
  final int price;
  final Map<String, Map<String, String>> specs;
  final List<Finish> finishes;
  final Map<String, List<Offer>> offers;
  final List<PricePoint> history;
  final Map<String, ({double value, String unit})> metrics;

  Map<String, String> get allSpecs => {
    for (final rows in specs.values) ...rows,
  };

  Finish? finish(String? name) {
    for (final finish in finishes) {
      if (finish.name == name) return finish;
    }
    return finishes.firstOrNull;
  }

  String displayDescription(Finish? finish) {
    if (finish == null || finishes.first.name == finish.name) {
      return description;
    }
    return description.replaceFirst(
      ' · ${finishes.first.name}',
      ' · ${finish.name}',
    );
  }
}

class PricePoint {
  const PricePoint(this.date, this.price);
  final String date;
  final int price;
}

class Offer {
  Offer.fromJson(Json data)
    : id = data['id'] as String,
      storeId = data['storeId'] as String,
      store = data['store'] as String,
      price = data['price'] as int,
      stock = data['inStock'] as bool,
      warranty = data['warranty'] as String?,
      reliability = data['reliability'] as String,
      rating = (data['rating'] as num).toDouble(),
      terms = data['returns'] as String,
      identity = data['identity'] as String,
      payment = data['payment'] as String?,
      warning = data['warning'] as String?,
      delivery = (data['delivery'] as Json).map(
        (city, value) => MapEntry(city, (
          cost: value['cost'] as int?,
          days: value['days'] as int,
        )),
      );
  final String id, storeId, store, reliability, terms, identity;
  final String? warranty, payment, warning;
  final int price;
  final bool stock;
  final double rating;
  final Map<String, ({int? cost, int days})> delivery;
}

class Coupon {
  const Coupon(this.store, this.created);
  final String store;
  final DateTime created;
  DateTime get expires => created.add(const Duration(days: 30));
  bool active(DateTime now) => !now.isBefore(created) && now.isBefore(expires);
  Json toJson() => {'store': store, 'created': created.toIso8601String()};
  static Coupon? decode(Object? value) {
    if (value case {'store': String store, 'created': String date}
        when partners.containsKey(store)) {
      final created = DateTime.tryParse(date);
      if (created != null) return Coupon(store, created);
    }
    return null;
  }
}

typedef OfferResult = ({
  Offer offer,
  int? total,
  int discount,
  int? delivery,
  int days,
});

List<OfferResult> rankOffers(
  List<Offer> offers, {
  required String city,
  required String priority,
  List<Coupon> coupons = const [],
  bool applyCoupons = true,
  DateTime? now,
}) {
  final date = now ?? DateTime.now();
  final rows = <OfferResult>[];
  for (final offer in offers) {
    final delivery = offer.delivery[city];
    if (delivery == null ||
        (priority == priorities[2] && offer.warranty == null)) {
      continue;
    }
    final discount =
        applyCoupons &&
            offer.stock &&
            offer.price >= 50000 &&
            coupons.any(
              (coupon) => coupon.store == offer.storeId && coupon.active(date),
            )
        ? 1000
        : 0;
    final cost = delivery.cost;
    rows.add((
      offer: offer,
      total: cost == null ? null : offer.price + cost - discount,
      discount: discount,
      delivery: cost,
      days: delivery.days,
    ));
  }
  rows.sort((a, b) {
    final available = (b.offer.stock ? 1 : 0).compareTo(a.offer.stock ? 1 : 0);
    if (available != 0) return available;
    final known = (b.total != null ? 1 : 0).compareTo(a.total != null ? 1 : 0);
    if (known != 0) return known;
    if (priority == priorities[1] && a.days != b.days) {
      return a.days.compareTo(b.days);
    }
    final cost = (a.total ?? 0).compareTo(b.total ?? 0);
    if (cost != 0) return cost;
    final locality = (storeOrigins[b.offer.storeId] == city ? 1 : 0).compareTo(
      storeOrigins[a.offer.storeId] == city ? 1 : 0,
    );
    if (locality != 0) return locality;
    final rating = b.offer.rating.compareTo(a.offer.rating);
    return rating == 0 ? a.offer.id.compareTo(b.offer.id) : rating;
  });
  return rows;
}

typedef SpecPriority = ({String name, String unit});

Set<SpecPriority> availableSpecs(Iterable<Product> products) => {
  for (final product in products)
    for (final metric in product.metrics.entries)
      (name: metric.key, unit: metric.value.unit),
};

double? specValue(Product product, SpecPriority spec) {
  final measurement = product.metrics[spec.name];
  return measurement?.unit == spec.unit ? measurement?.value : null;
}

String specTitle(SpecPriority spec) => switch (spec) {
  (name: 'Battery', unit: 'mAh') => 'Battery capacity',
  (name: 'Battery', unit: 'hours') => 'Battery runtime',
  _ => spec.name,
};

String specLeaderLabel(SpecPriority spec) => switch (spec) {
  (name: 'Weight', unit: _) => 'Lightest',
  (name: 'Battery', unit: 'mAh') => 'Largest battery capacity',
  (unit: 'hours', name: _) => 'Longest stated runtime',
  _ => 'Highest ${specTitle(spec).toLowerCase()}',
};

int compareBySpec(Product a, Product b, SpecPriority spec) {
  final first = specValue(a, spec);
  final second = specValue(b, spec);
  if (first == null) return second == null ? 0 : 1;
  if (second == null) return -1;
  return spec.name == 'Weight'
      ? first.compareTo(second)
      : second.compareTo(first);
}

Set<int> winningSpecs(
  String label,
  List<Product> products, {
  SpecPriority? priority,
}) {
  final options = availableSpecs(products).where((spec) => spec.name == label);
  final spec = priority?.name == label ? priority : options.singleOrNull;
  if (spec == null) return {};
  final values = <int, double>{
    for (var i = 0; i < products.length; i++) i: ?specValue(products[i], spec),
  };
  if (values.values.toSet().length < 2) return {};
  final best = values.keys.reduce(
    (a, b) => compareBySpec(products[a], products[b], spec) <= 0 ? a : b,
  );
  return {
    for (final index in values.keys)
      if (values[index] == values[best]) index,
  };
}

const storeOrigins = {
  'budget-byte': 'Almaty',
  'qazaq-tech': 'Almaty',
  'steppe-electronics': 'Shymkent',
  'nomad-digital': 'Astana',
};

typedef ValuePick = ({Product model, OfferResult deal});

List<ValuePick> compareValue(
  Iterable<Product> models, {
  required String city,
  int? budget,
  required SpecPriority? spec,
  bool applyCoupons = true,
  List<Coupon> coupons = const [],
  Map<String, String> finishes = const {},
}) {
  final candidates = <ValuePick>[];
  for (final model in models) {
    final offers =
        model.offers[model.finish(finishes[model.id])?.name ?? ''] ?? [];
    final ranked = rankOffers(
      offers,
      city: city,
      priority: priorities.first,
      coupons: coupons,
      applyCoupons: applyCoupons,
    );
    final eligible = ranked.where(
      (row) =>
          row.offer.stock &&
          row.total != null &&
          (budget == null || row.total! <= budget),
    );
    final deal =
        eligible
            .where((row) => storeOrigins[row.offer.storeId] == city)
            .firstOrNull ??
        eligible.firstOrNull;
    if (deal == null) continue;
    candidates.add((model: model, deal: deal));
  }
  candidates.sort((a, b) {
    if (spec != null) {
      final result = compareBySpec(a.model, b.model, spec);
      if (result != 0) return result;
    }
    final price = a.deal.total!.compareTo(b.deal.total!);
    if (price != 0) return price;
    final locality = (storeOrigins[b.deal.offer.storeId] == city ? 1 : 0)
        .compareTo(storeOrigins[a.deal.offer.storeId] == city ? 1 : 0);
    return locality != 0 ? locality : a.model.id.compareTo(b.model.id);
  });
  return candidates;
}
