import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../models/catalog.dart';
import '../state/catalog.dart';
import '../state/planner.dart';
import '../state/preferences.dart';
import 'design.dart';
import 'product_page.dart';
import 'store_route.dart';

class BestValue extends StatefulWidget {
  const BestValue(this.catalog, this.openProduct, {super.key});
  final List<Product> catalog;
  final void Function(Product, String?) openProduct;
  @override
  State<BestValue> createState() => _BestValueState();
}

class _BestValueState extends State<BestValue> {
  String _category = 'Smartphones';
  SpecPriority? _spec;
  int? _budget;

  @override
  Widget build(BuildContext context) {
    final prefs = context.watch<PreferencesCubit>().state;
    final plan = context.watch<PlannerBloc>().state;
    final catalog =
        context.select((CatalogCubit? cubit) => cubit?.state.products) ??
        widget.catalog;
    final products = catalog
        .where((product) => product.category == _category)
        .toList();
    final metrics = availableSpecs(products).toList()
      ..sort((a, b) => specTitle(a).compareTo(specTitle(b)));
    final budget = _budget;
    final picks = compareValue(
      products,
      city: prefs.city,
      budget: budget,
      spec: _spec,
      coupons: plan.coupons,
      applyCoupons: prefs.applyCoupons,
      finishes: plan.finishes,
    );
    final reported = _spec == null
        ? picks.length
        : picks.where((item) => specValue(item.model, _spec!) != null).length;
    final priority = _spec;
    final firstValue = priority == null || picks.isEmpty
        ? null
        : specValue(picks.first.model, priority);
    final tie =
        priority != null &&
        firstValue != null &&
        picks
                .where((item) => specValue(item.model, priority) == firstValue)
                .length >
            1;
    return Scaffold(
      appBar: AppBar(title: const Text('Find best value')),
      body: ScrollPage(
        onRefresh: () => refreshShoppingData(context),
        children: [
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  textInputAction: TextInputAction.search,
                  decoration: const InputDecoration(
                    labelText: 'Search by address',
                    hintText: 'City, street',
                    prefixIcon: Icon(Icons.place_outlined),
                  ),
                  onSubmitted: (value) {
                    final address = value.toLowerCase();
                    final detected =
                        {
                              'Almaty': RegExp('almaty|алматы|алма-ата'),
                              'Astana': RegExp('astana|астана'),
                              'Shymkent': RegExp('shymkent|шымкент|чимкент'),
                            }.entries
                            .where((entry) => entry.value.hasMatch(address))
                            .firstOrNull;
                    if (detected == null) {
                      toast(context, 'Enter Almaty, Astana or Shymkent.');
                      return;
                    }
                    changePreference(context, 'city', detected.key);
                  },
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    DropdownButton<String>(
                      key: const Key('value-category'),
                      value: _category,
                      items: [
                        for (final category
                            in catalog.map((p) => p.category).toSet())
                          DropdownMenuItem(
                            value: category,
                            child: Text(category),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setState(() {
                            _category = value;
                            _spec = null;
                          });
                        }
                      },
                    ),
                    DropdownButton<String>(
                      key: const Key('value-city'),
                      value: prefs.city,
                      items: [
                        for (final city in cities)
                          DropdownMenuItem(value: city, child: Text(city)),
                      ],
                      onChanged: (city) {
                        if (city != null) {
                          changePreference(context, 'city', city);
                        }
                      },
                    ),
                    DropdownButton<SpecPriority?>(
                      key: const Key('value-priority'),
                      value: _spec,
                      items: [
                        const DropdownMenuItem(
                          value: null,
                          child: Text('Price only'),
                        ),
                        for (final metric in metrics)
                          DropdownMenuItem(
                            value: metric,
                            child: Text(specTitle(metric)),
                          ),
                      ],
                      onChanged: (metric) => setState(() => _spec = metric),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    OutlinedButton.icon(
                      icon: const Icon(Icons.account_balance_wallet_outlined),
                      label: Text(
                        budget == null ? 'Set budget' : money(budget),
                      ),
                      onPressed: () async {
                        final value = await askPrice(
                          context,
                          title: 'Maximum delivered price',
                          initial: budget,
                        );
                        if (mounted && value != null) {
                          setState(() => _budget = value);
                        }
                      },
                    ),
                    if (budget != null)
                      TextButton(
                        onPressed: () => setState(() => _budget = null),
                        child: const Text('Clear budget'),
                      ),
                  ],
                ),
              ],
            ),
          ),
          Section('${prefs.city} · ${picks.length} models'),
          if (picks.isEmpty)
            const Panel(child: Text('No offers within budget.')),
          for (var i = 0; i < picks.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: SizedBox(
                        width: 48,
                        height: 48,
                        child: ProductPhoto(product: picks[i].model),
                      ),
                      title: Text(picks[i].model.title),
                      subtitle: Text(
                        priority == null && i == 0
                            ? 'Lowest delivered price'
                            : priority == null
                            ? '#${i + 1}'
                            : specValue(picks[i].model, priority) == null
                            ? '${specTitle(priority)} unavailable'
                            : specValue(picks[i].model, priority) == firstValue
                            ? (reported == 1
                                  ? 'Only listed measurement'
                                  : tie
                                  ? '${specTitle(priority)} · tied leaders'
                                  : specLeaderLabel(priority))
                            : '#${i + 1}',
                      ),
                      onTap: () => widget.openProduct(picks[i].model, null),
                    ),
                    const Text('Estimated total'),
                    PriceText(picks[i].deal.total!),
                    Text(
                      '${picks[i].deal.offer.store} · ${storeOrigins[picks[i].deal.offer.storeId]}',
                    ),
                    if (_spec case final spec?)
                      Text(
                        '${specTitle(spec)} · ${specValue(picks[i].model, spec) == null ? 'Not comparable' : picks[i].model.allSpecs[spec.name] ?? 'Not specified'}',
                      ),
                    const SizedBox(height: 8),
                    DeviceActions(picks[i].model),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.place_outlined),
                      label: const Text('Map'),
                      onPressed: () => Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => StoreRoute(picks[i].deal.offer),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
