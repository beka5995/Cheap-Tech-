import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../models/catalog.dart';
import '../state/catalog.dart';
import '../state/planner.dart';
import '../state/preferences.dart';
import 'design.dart';
import 'account_pages.dart';
import 'store_route.dart';
import 'support.dart';

class ProductPage extends StatelessWidget {
  const ProductPage(this.initialProduct, {super.key, this.heroTag});
  final Product initialProduct;
  final String? heroTag;

  @override
  Widget build(BuildContext context) {
    final freshProduct = context.select(
      (CatalogCubit? cubit) => cubit?.state.products
          ?.where((model) => model.id == initialProduct.id)
          .firstOrNull,
    );
    final product = freshProduct ?? initialProduct;
    final plan = context.watch<PlannerBloc>().state;
    final finish = product.finish(plan.finishes[product.id]);
    final photos = finish?.gallery ?? [product.image];
    return Scaffold(
      appBar: AppBar(
        title: Text(product.category),
        actions: [
          IconButton(
            tooltip: 'Copy product link',
            icon: const Icon(Icons.link),
            onPressed: () async {
              await Clipboard.setData(
                ClipboardData(
                  text: kIsWeb
                      ? Uri.base
                            .replace(queryParameters: {'product': product.id})
                            .toString()
                      : 'narxoz://store/product/${product.id}',
                ),
              );
              if (context.mounted) toast(context, 'Product link copied.');
            },
          ),
        ],
      ),
      body: ScrollPage(
        onRefresh: () => refreshShoppingData(context),
        children: [
          _Gallery(
            key: ValueKey(finish?.name),
            product: product,
            photos: photos,
            tag: heroTag,
          ),
          const SizedBox(height: 14),
          Text(
            product.title,
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          Text(product.displayDescription(finish)),
          if (finish != null) ...[
            const SizedBox(height: 8),
            Text(finish.name, style: Theme.of(context).textTheme.titleSmall),
            FinishPicker(product),
          ],
          const SizedBox(height: 8),
          DeviceActions(product),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => _setTarget(context, product, finish),
                icon: const Icon(Icons.track_changes),
                label: const Text('Set price target'),
              ),
              OutlinedButton.icon(
                onPressed: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => NotesPage(initialModel: product.title),
                  ),
                ),
                icon: const Icon(Icons.note_add_outlined),
                label: const Text('Add note'),
              ),
              OutlinedButton.icon(
                onPressed: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(builder: (_) => ReportDamage(product)),
                ),
                icon: const Icon(Icons.support_agent),
                label: const Text('Report damage'),
              ),
            ],
          ),
          OfferBoard(product, finish),
          const Section('Price history'),
          _HistoryChart(product.history),
          const Section('Full specifications'),
          for (final group in product.specs.entries)
            Panel(
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(group.key),
                children: [
                  for (final row in group.value.entries)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(row.key),
                      subtitle: Text(row.value),
                    ),
                ],
              ),
            ),
          const Section('My store price'),
          _PhotoQuote(product),
        ],
      ),
    );
  }
}

Future<int?> askPrice(
  BuildContext context, {
  required String title,
  int? initial,
}) {
  final key = GlobalKey<FormState>();
  var raw = initial?.toString() ?? '';
  return showDialog<int>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Form(
        key: key,
        child: TextFormField(
          initialValue: raw,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(9),
          ],
          decoration: const InputDecoration(labelText: 'Amount in ₸'),
          onChanged: (value) => raw = value,
          validator: (value) => (int.tryParse(value ?? '') ?? 0) > 0
              ? null
              : 'Enter a positive amount.',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (key.currentState!.validate()) {
              Navigator.pop(context, int.parse(raw));
            }
          },
          child: const Text('Save'),
        ),
      ],
    ),
  );
}

Future<void> _setTarget(
  BuildContext context,
  Product product,
  Finish? finish,
) async {
  final city = context.read<PreferencesCubit>().state.city;
  final plan = context.read<PlannerBloc>();
  final price = await askPrice(
    context,
    title: 'Set a delivered price for $city',
    initial: plan.state.targets[product.id]?.amount,
  );
  if (price != null && context.mounted) {
    plan.add(SetTarget(Target(product.id, city, finish?.name ?? '', price)));
    toast(context, 'Price target saved.');
  }
}

class OfferBoard extends StatelessWidget {
  const OfferBoard(this.product, this.finish, {super.key});
  final Product product;
  final Finish? finish;

  @override
  Widget build(BuildContext context) {
    final prefs = context.watch<PreferencesCubit>().state;
    final coupons = context.select((PlannerBloc bloc) => bloc.state.coupons);
    final rows = rankOffers(
      product.offers[finish?.name ?? ''] ?? [],
      city: prefs.city,
      priority: prefs.priority,
      applyCoupons: prefs.applyCoupons,
      coupons: coupons,
    );
    final recommended = rows
        .where((row) => row.offer.stock && row.total != null)
        .firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Section('Where to buy'),
        const Text('Includes delivery'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 6,
          children: [
            DropdownButton<String>(
              value: prefs.city,
              items: [
                for (final city in cities)
                  DropdownMenuItem(value: city, child: Text(city)),
              ],
              onChanged: (city) {
                if (city != null) changePreference(context, 'city', city);
              },
            ),
            DropdownButton<String>(
              value: prefs.priority,
              items: [
                for (final priority in priorities)
                  DropdownMenuItem(value: priority, child: Text(priority)),
              ],
              onChanged: (priority) {
                if (priority != null) {
                  changePreference(context, 'priority', priority);
                }
              },
            ),
            FilterChip(
              label: const Text('Apply coupons'),
              selected: prefs.applyCoupons,
              onSelected: (value) =>
                  changePreference(context, 'applyCoupons', value),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (recommended == null)
          const Panel(
            child: Text(
              'No in-stock offer with a known shipping cost matches your filters.',
            ),
          ),
        for (final row in rows)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 10,
                    runSpacing: 5,
                    children: [
                      Text(
                        row.offer.store,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      if (row == recommended) Chip(label: Text(prefs.priority)),
                    ],
                  ),
                  if (row.total case final total?)
                    PriceText(total)
                  else
                    const Text('Total unconfirmed'),
                  const SizedBox(height: 4),
                  Text(
                    '${money(row.offer.price)} product · ${row.delivery == null ? 'Shipping unknown' : '${money(row.delivery!)} delivery'}'
                    '${row.discount > 0 ? ' · −${money(row.discount)} coupon' : ''}',
                  ),
                  Text(
                    row.offer.stock
                        ? '${row.days} days · ${row.offer.warranty ?? 'Warranty not stated'}'
                        : 'Out of stock',
                  ),
                  TextButton.icon(
                    onPressed: () => Navigator.push<void>(
                      context,
                      MaterialPageRoute(builder: (_) => StoreRoute(row.offer)),
                    ),
                    icon: const Icon(Icons.place_outlined),
                    label: const Text('Pickup location'),
                  ),
                  ExpansionTile(
                    title: const Text('Offer details'),
                    tilePadding: EdgeInsets.zero,
                    children: [
                      ListTile(
                        title: const Text('Returns'),
                        subtitle: Text(row.offer.terms),
                      ),
                      ListTile(
                        title: const Text('Seller details'),
                        subtitle: Text(row.offer.identity),
                      ),
                      if (row.offer.payment case final payment?)
                        ListTile(title: Text(payment)),
                      if (row.offer.warning case final warning?)
                        ListTile(title: Text(warning)),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _Gallery extends StatelessWidget {
  const _Gallery({
    super.key,
    required this.product,
    required this.photos,
    this.tag,
  });
  final Product product;
  final List<String> photos;
  final String? tag;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SizedBox(
        height: 220,
        child: PageView.builder(
          itemCount: photos.length,
          itemBuilder: (context, index) => Semantics(
            button: true,
            label: 'Open photo ${index + 1}',
            child: InkWell(
              onTap: () => Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => Scaffold(
                    appBar: AppBar(title: Text(product.title)),
                    body: Center(
                      child: InteractiveViewer(
                        maxScale: 5,
                        child: ProductPhoto(
                          product: product,
                          source: photos[index],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              child: ProductPhoto(
                product: product,
                source: photos[index],
                tag: index == 0 ? tag : null,
              ),
            ),
          ),
        ),
      ),
      if (photos.length > 1)
        const Padding(
          padding: EdgeInsets.only(top: 6),
          child: Text('Swipe for another angle', textAlign: TextAlign.center),
        ),
    ],
  );
}

class _HistoryChart extends StatefulWidget {
  const _HistoryChart(this.history);
  final List<PricePoint> history;
  @override
  State<_HistoryChart> createState() => _HistoryChartState();
}

class _HistoryChartState extends State<_HistoryChart> {
  int _days = 30;
  int? _selection;

  @override
  Widget build(BuildContext context) {
    final data = widget.history
        .skip(widget.history.length - _days - 1)
        .toList();
    final min = data.map((p) => p.price).reduce((a, b) => a < b ? a : b);
    final max = data.map((p) => p.price).reduce((a, b) => a > b ? a : b);
    final selected = _selection ?? data.length - 1;
    final point = data[selected];
    final change =
        (data.last.price - data.first.price) / data.first.price * 100;
    final color = Theme.of(context).colorScheme.primary;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Estimated price history'),
          Wrap(
            spacing: 8,
            children: [
              for (final days in [30, 90, 180])
                ChoiceChip(
                  label: Text('$days days'),
                  selected: _days == days,
                  onSelected: (_) => setState(() {
                    _days = days;
                    _selection = null;
                  }),
                ),
            ],
          ),
          SizedBox(
            height: 140,
            child: CustomPaint(
              painter: _LinePainter(data, min, max, selected, color),
            ),
          ),
          Slider(
            min: 0,
            max: (data.length - 1).toDouble(),
            value: selected.toDouble(),
            semanticFormatterCallback: (value) =>
                money(data[value.round()].price),
            onChanged: (value) => setState(() => _selection = value.round()),
          ),
          PriceText(point.price),
          Text(
            'Low ${money(min)} · High ${money(max)} · ${change.toStringAsFixed(1)}%',
          ),
        ],
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  const _LinePainter(this.data, this.low, this.high, this.selected, this.color);
  final List<PricePoint> data;
  final int low, high, selected;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final range = high == low ? 1 : high - low;
    final points = [
      for (var i = 0; i < data.length; i++)
        Offset(
          5 + (size.width - 10) * i / (data.length - 1),
          size.height - 7 - (size.height - 14) * (data[i].price - low) / range,
        ),
    ];
    final grid = Paint()
      ..color = color.withValues(alpha: .13)
      ..strokeWidth = 1;
    for (final ratio in [.2, .55, .9]) {
      canvas.drawLine(
        Offset(0, size.height * ratio),
        Offset(size.width, size.height * ratio),
        grid,
      );
    }
    final path = Path()..addPolygon(points, false);
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
    canvas.drawCircle(points[selected], 5, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_LinePainter before) =>
      before.data != data ||
      before.selected != selected ||
      before.color != color;
}

class _PhotoQuote extends StatefulWidget {
  const _PhotoQuote(this.product);
  final Product product;
  @override
  State<_PhotoQuote> createState() => _PhotoQuoteState();
}

class _PhotoQuoteState extends State<_PhotoQuote> {
  bool _working = false;

  Future<void> _attach(ImageSource source) async {
    setState(() => _working = true);
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 84,
      );
      if (picked == null || !mounted) return;
      final price = await askPrice(context, title: 'Price shown on the tag');
      if (price == null || !mounted) return;
      final String saved;
      if (kIsWeb) {
        if (await picked.length() > 600000) {
          if (mounted) {
            toast(context, 'Choose a photo under 600 KB for browser storage.');
          }
          return;
        }
        saved = 'base64:${base64Encode(await picked.readAsBytes())}';
      } else {
        final folder = await getApplicationDocumentsDirectory();
        saved =
            '${folder.path}/quote-${DateTime.now().microsecondsSinceEpoch}.jpg';
        await picked.saveTo(saved);
      }
      if (mounted) {
        context.read<PlannerBloc>().add(
          AttachPhoto(widget.product.id, PricePhoto(saved, price)),
        );
      }
    } catch (_) {
      if (mounted) {
        toast(context, 'Could not attach the photo. Check camera permissions.');
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final photo = context.select(
      (PlannerBloc bloc) => bloc.state.photos[widget.product.id],
    );
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Save a shop price'),
          if (photo != null) ...[
            const SizedBox(height: 12),
            FutureBuilder<Uint8List>(
              future: Future.sync(
                () => photo.path.startsWith('base64:')
                    ? base64Decode(photo.path.substring(7))
                    : XFile(photo.path).readAsBytes(),
              ),
              builder: (context, snapshot) {
                if (snapshot.hasError) return const Text('Photo unavailable');
                if (!snapshot.hasData) return const SizedBox(height: 120);
                return Image.memory(
                  snapshot.data!,
                  height: 120,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const Text('Photo unavailable'),
                );
              },
            ),
            PriceText(photo.amount),
            TextButton(
              onPressed: () => context.read<PlannerBloc>().add(
                AttachPhoto(widget.product.id, null),
              ),
              child: const Text('Remove note'),
            ),
          ],
          Wrap(
            spacing: 8,
            children: [
              if (!kIsWeb)
                TextButton.icon(
                  onPressed: _working
                      ? null
                      : () => _attach(ImageSource.camera),
                  icon: const Icon(Icons.camera_alt_outlined),
                  label: const Text('Take photo'),
                ),
              TextButton.icon(
                onPressed: _working ? null : () => _attach(ImageSource.gallery),
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Choose photo'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
