import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';

import '../models/catalog.dart';
import '../state/planner.dart';
import '../state/preferences.dart';
import 'design.dart';
import 'account_pages.dart';
import 'product_page.dart';

class Plans extends StatelessWidget {
  const Plans({super.key, required this.catalog, required this.openProduct});
  final Map<String, Product> catalog;
  final void Function(Product, String?) openProduct;

  @override
  Widget build(BuildContext context) {
    final prefs = context.watch<PreferencesCubit>().state;
    return BlocBuilder<PlannerBloc, PlannerState>(
      builder: (context, state) => ScrollPage(
        onRefresh: () => refreshShoppingData(context),
        children: [
          const Section('Favorites'),
          if (state.saved.isEmpty)
            const Panel(child: Text('No favorites yet.')),
          for (final id in state.saved)
            if (catalog[id] case final product?)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Panel(
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    onTap: () => openProduct(product, null),
                    leading: SizedBox(
                      width: 45,
                      height: 45,
                      child: ProductPhoto(product: product),
                    ),
                    title: Text(product.title),
                    trailing: IconButton(
                      tooltip: 'Remove from favorites',
                      icon: const Icon(Icons.bookmark),
                      onPressed: () =>
                          context.read<PlannerBloc>().add(SaveModel(id)),
                    ),
                  ),
                ),
              ),
          const Section('Price targets'),
          const SizedBox(height: 8),
          if (state.targets.isEmpty)
            const Panel(child: Text('Set a target from a model’s details.')),
          for (final target in state.targets.values)
            if (catalog[target.productId] case final product?)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Dismissible(
                  key: ValueKey(target.productId),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 20),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.errorContainer,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Icon(Icons.delete_outline),
                  ),
                  confirmDismiss: (_) async {
                    final bloc = context.read<PlannerBloc>();
                    bloc.add(RemoveTarget(target.productId));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: const Text('Price target removed.'),
                        action: SnackBarAction(
                          label: 'Undo',
                          onPressed: () => bloc.add(SetTarget(target)),
                        ),
                      ),
                    );
                    return false;
                  },
                  child: _TargetTile(
                    product,
                    target,
                    prefs,
                    state.coupons,
                    () => openProduct(product, null),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class _TargetTile extends StatelessWidget {
  const _TargetTile(
    this.product,
    this.target,
    this.prefs,
    this.coupons,
    this.open,
  );
  final Product product;
  final Target target;
  final Preferences prefs;
  final List<Coupon> coupons;
  final VoidCallback open;
  @override
  Widget build(BuildContext context) {
    final finish = product.finish(target.finish);
    final current = rankOffers(
      product.offers[finish?.name ?? ''] ?? [],
      city: target.city,
      priority: priorities.first,
      coupons: coupons,
      applyCoupons: prefs.applyCoupons,
    ).where((row) => row.offer.stock && row.total != null).firstOrNull;
    final total = current?.total;
    final reached = total != null && total <= target.amount;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            onTap: open,
            leading: SizedBox(
              width: 43,
              height: 45,
              child: ProductPhoto(product: product, source: finish?.image),
            ),
            title: Text(product.title),
            subtitle: Text(
              [target.city, if (finish != null) finish.name].join(' · '),
            ),
          ),
          Text(
            'Target ${money(target.amount)} · ${total == null ? 'Total unconfirmed' : 'Estimated total ${money(total)}'}',
          ),
          if (reached)
            const Chip(
              label: Text('Target reached'),
              avatar: Icon(Icons.check),
            ),
          TextButton(
            onPressed: () async {
              final amount = await askPrice(
                context,
                title: 'Edit target',
                initial: target.amount,
              );
              if (amount != null && context.mounted) {
                context.read<PlannerBloc>().add(
                  SetTarget(
                    Target(
                      target.productId,
                      target.city,
                      target.finish,
                      amount,
                    ),
                  ),
                );
              }
            },
            child: const Text('Edit target'),
          ),
        ],
      ),
    );
  }
}

class Profile extends StatefulWidget {
  const Profile({super.key});
  @override
  State<Profile> createState() => _ProfileState();
}

class _ProfileState extends State<Profile> {
  bool _locating = false;

  Future<void> _useLocation() async {
    setState(() => _locating = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw 'Turn on location services.';
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission != LocationPermission.whileInUse &&
          permission != LocationPermission.always) {
        throw 'Allow location in your phone settings or select a city manually.';
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 10),
        ),
      );
      const locations = {
        'Almaty': (43.2389, 76.8897),
        'Astana': (51.1694, 71.4491),
        'Shymkent': (42.3417, 69.5901),
      };
      final sorted = locations.entries.toList();
      double distance(MapEntry<String, (double, double)> city) =>
          Geolocator.distanceBetween(
            position.latitude,
            position.longitude,
            city.value.$1,
            city.value.$2,
          );
      sorted.sort((a, b) => distance(a).compareTo(distance(b)));
      if (!mounted) return;
      final city = sorted.first.key;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Use $city?'),
          content: const Text('This is the closest available delivery city.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Use city'),
            ),
          ],
        ),
      );
      if (confirmed == true && mounted) {
        await changePreference(context, 'city', city);
      }
    } catch (error) {
      if (mounted) {
        toast(
          context,
          error is String
              ? error
              : 'Could not get location. Choose a city manually.',
        );
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _name(String current) async {
    var raw = current;
    final form = GlobalKey<FormState>();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Local profile'),
        content: Form(
          key: form,
          child: TextFormField(
            initialValue: current,
            maxLength: 35,
            autofocus: true,
            onChanged: (value) => raw = value.trim(),
            decoration: const InputDecoration(labelText: 'Display name'),
            validator: (value) => (value?.trim().length ?? 0) < 2
                ? 'Enter at least two characters.'
                : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(context, raw);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (name != null && mounted) {
      context.read<PlannerBloc>().add(SaveName(name));
    }
  }

  @override
  Widget build(BuildContext context) {
    final prefs = context.watch<PreferencesCubit>().state;
    final profile = context.watch<PlannerBloc>().state;
    return ScrollPage(
      children: [
        const Section('Profile and settings'),
        const AccountPanel(),
        const SizedBox(height: 10),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.account_circle_outlined),
                title: Text(profile.name.isEmpty ? 'Guest' : profile.name),
                trailing: TextButton(
                  onPressed: () => _name(profile.name),
                  child: const Text('Edit name'),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Dark mode'),
                value: prefs.dark,
                onChanged: (value) => changePreference(context, 'dark', value),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Show USD estimate'),
                value: prefs.showUsd,
                onChanged: (value) async {
                  await changePreference(context, 'showUsd', value);
                  if (context.mounted && value) {
                    context.read<RatesCubit>().refresh();
                  }
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Delivery city'),
                trailing: DropdownButton<String>(
                  value: prefs.city,
                  items: [
                    for (final city in cities)
                      DropdownMenuItem(value: city, child: Text(city)),
                  ],
                  onChanged: (city) {
                    if (city != null) changePreference(context, 'city', city);
                  },
                ),
              ),
              TextButton.icon(
                onPressed: _locating ? null : _useLocation,
                icon: const Icon(Icons.my_location),
                label: Text(_locating ? 'Locating…' : 'Use my location'),
              ),
            ],
          ),
        ),
        const Section('Rewards'),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${profile.points} points'),
              const Text('Add a name to earn 100 points.'),
              const Text('100 points = 1 000 ₸ off orders from 50 000 ₸.'),
              for (final partner in partners.entries)
                TextButton(
                  onPressed: profile.points >= 100
                      ? () => context.read<PlannerBloc>().add(
                          RedeemCoupon(partner.key),
                        )
                      : null,
                  child: Text('Redeem for ${partner.value}'),
                ),
              for (final coupon in profile.coupons)
                Text('${partners[coupon.store]} · 1 000 ₸ coupon'),
            ],
          ),
        ),
      ],
    );
  }
}
