import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../models/catalog.dart';
import '../state/planner.dart';
import '../state/preferences.dart';
import 'design.dart';
import 'product_page.dart' show askPrice;
import 'value.dart';

const categoryIcons = <String, IconData>{
  'Smartphones': Icons.smartphone,
  'Laptops': Icons.laptop_mac,
  'Headphones': Icons.headphones,
  'Tablets': Icons.tablet_mac,
  'Accessories': Icons.earbuds,
  'Gaming': Icons.sports_esports_outlined,
};

class Discover extends StatefulWidget {
  const Discover({
    super.key,
    required this.products,
    required this.openProduct,
    this.searchFocus,
  });
  final List<Product> products;
  final FocusNode? searchFocus;
  final void Function(Product, String?) openProduct;
  @override
  State<Discover> createState() => _DiscoverState();
}

class _DiscoverState extends State<Discover> {
  String _category = '', _query = '', _brand = '';
  bool _lowestFirst = true;
  int? _maximum;

  @override
  Widget build(BuildContext context) {
    final preferences = context.watch<PreferencesCubit>().state;
    final theme = Theme.of(context);
    final catalog = widget.products;
    final filtered = catalog
        .where(
          (p) =>
              (_category.isEmpty || p.category == _category) &&
              (_brand.isEmpty || p.brand == _brand) &&
              (_maximum == null || p.price <= _maximum!) &&
              '${p.title} ${p.brand}'.toLowerCase().contains(_query),
        )
        .toList();
    filtered.sort((a, b) {
      final priceOrder = _lowestFirst
          ? a.price.compareTo(b.price)
          : b.price.compareTo(a.price);
      return priceOrder != 0 ? priceOrder : a.title.compareTo(b.title);
    });
    return ScrollPage(
      onRefresh: () => refreshShoppingData(context),
      children: [
        if (_category.isEmpty && _query.isEmpty && _brand.isEmpty)
          _HeroPanel(
            catalog.first,
            () => widget.openProduct(catalog.first, null),
          ),
        const SizedBox(height: 12),
        TextField(
          focusNode: widget.searchFocus,
          onChanged: (value) =>
              setState(() => _query = value.trim().toLowerCase()),
          decoration: const InputDecoration(
            labelText: 'Search models or brands',
            prefixIcon: Icon(Icons.search),
          ),
        ),
        const SizedBox(height: 10),
        FilledButton.tonalIcon(
          icon: const Icon(Icons.insights),
          label: const Text('Find best value'),
          onPressed: () => Navigator.push<void>(
            context,
            MaterialPageRoute(
              builder: (_) => BestValue(catalog, widget.openProduct),
            ),
          ),
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final category in ['', ...categoryIcons.keys])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    avatar: Icon(
                      categoryIcons[category] ?? Icons.apps,
                      size: 17,
                    ),
                    label: Text(category.isEmpty ? 'All categories' : category),
                    selected: _category == category,
                    onSelected: (_) => setState(() => _category = category),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          children: [
            Text(
              '${filtered.length} models',
              style: theme.textTheme.titleMedium,
            ),
            IconButton(
              tooltip: 'Filter by brand',
              icon: const Icon(Icons.filter_list),
              onPressed: _pickBrand,
            ),
            IconButton(
              tooltip: 'Maximum catalog price',
              icon: const Icon(Icons.price_change_outlined),
              onPressed: () async {
                final value = await askPrice(
                  context,
                  title: 'Maximum catalog price',
                  initial: _maximum,
                );
                if (mounted && value != null) setState(() => _maximum = value);
              },
            ),
            ChoiceChip(
              label: const Text('Lowest first'),
              selected: _lowestFirst,
              onSelected: (_) => setState(() => _lowestFirst = true),
            ),
            ChoiceChip(
              label: const Text('Highest first'),
              selected: !_lowestFirst,
              onSelected: (_) => setState(() => _lowestFirst = false),
            ),
            IconButton(
              key: const Key('catalog-layout'),
              tooltip: preferences.grid ? 'Switch to list' : 'Switch to grid',
              onPressed: () =>
                  changePreference(context, 'grid', !preferences.grid),
              icon: Icon(
                preferences.grid ? Icons.view_list_outlined : Icons.grid_view,
              ),
            ),
          ],
        ),
        if (_brand.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: InputChip(
              label: Text(_brand),
              onDeleted: () => setState(() => _brand = ''),
            ),
          ),
        if (_maximum case final maximum?)
          Align(
            alignment: Alignment.centerLeft,
            child: InputChip(
              label: Text('Up to ${money(maximum)}'),
              onDeleted: () => setState(() => _maximum = null),
            ),
          ),
        const SizedBox(height: 8),
        if (filtered.isEmpty) const Panel(child: Text('No devices found.')),
        if (preferences.grid)
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 750
                  ? 4
                  : constraints.maxWidth >= 510
                  ? 3
                  : 2;
              final width =
                  (constraints.maxWidth - 10 * (columns - 1)) / columns;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final product in filtered)
                    SizedBox(
                      width: width,
                      child: _DeviceCard(
                        product: product,
                        grid: true,
                        open: () => widget.openProduct(
                          product,
                          'catalog-${product.id}',
                        ),
                      ),
                    ),
                ],
              );
            },
          )
        else
          for (final product in filtered)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _DeviceCard(
                product: product,
                grid: false,
                open: () =>
                    widget.openProduct(product, 'catalog-${product.id}'),
              ),
            ),
      ],
    );
  }

  Future<void> _pickBrand() async {
    final brands = widget.products.map((p) => p.brand).toSet().toList()..sort();
    final brand = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => ListView(
        shrinkWrap: true,
        children: [
          for (final brand in ['', ...brands])
            ListTile(
              title: Text(brand.isEmpty ? 'All brands' : brand),
              onTap: () => Navigator.pop(context, brand),
            ),
        ],
      ),
    );
    if (mounted && brand != null) setState(() => _brand = brand);
  }
}

class _HeroPanel extends StatelessWidget {
  const _HeroPanel(this.product, this.open);
  final Product product;
  final VoidCallback open;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(24),
      gradient: const LinearGradient(
        colors: [Color(0xFF142C79), Color(0xFF2563EB)],
      ),
    ),
    child: Row(
      children: [
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Compare devices',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 24,
                  height: 1.13,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 82,
          height: 92,
          child: InkWell(
            onTap: open,
            borderRadius: BorderRadius.circular(16),
            child: ProductPhoto(product: product),
          ),
        ),
      ],
    ),
  );
}

class _DeviceCard extends StatelessWidget {
  const _DeviceCard({
    required this.product,
    required this.grid,
    required this.open,
  });
  final Product product;
  final bool grid;
  final VoidCallback open;

  @override
  Widget build(BuildContext context) {
    final finish = product.finish(
      context.select((PlannerBloc bloc) => bloc.state.finishes[product.id]),
    );
    final photo = InkWell(
      onTap: open,
      child: ProductPhoto(product: product, tag: 'catalog-${product.id}'),
    );
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(product.brand, style: Theme.of(context).textTheme.labelMedium),
        InkWell(
          onTap: open,
          child: Text(
            product.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 4),
        PriceText(product.price),
        if (!grid)
          Text(
            product.displayDescription(finish),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        if (finish != null) ...[
          FinishPicker(product, compact: true),
          Text(
            finish.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
        const SizedBox(height: 6),
        DeviceActions(product),
      ],
    );
    return Panel(
      padding: const EdgeInsets.all(10),
      child: grid
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AspectRatio(aspectRatio: 1.2, child: photo),
                const SizedBox(height: 8),
                details,
              ],
            )
          : Row(
              children: [
                SizedBox(width: 90, height: 95, child: photo),
                const SizedBox(width: 14),
                Expanded(child: details),
              ],
            ),
    );
  }
}
