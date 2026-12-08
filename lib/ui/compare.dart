import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../models/catalog.dart';
import '../state/planner.dart';
import 'design.dart';

class ComparePage extends StatefulWidget {
  const ComparePage({
    super.key,
    required this.catalog,
    required this.openProduct,
  });
  final Map<String, Product> catalog;
  final void Function(Product, String?) openProduct;
  @override
  State<ComparePage> createState() => _ComparePageState();
}

class _ComparePageState extends State<ComparePage> {
  bool _differences = false;
  SpecPriority? _priority;
  final _horizontal = ScrollController();

  @override
  void dispose() {
    _horizontal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BlocBuilder<PlannerBloc, PlannerState>(
    builder: (context, state) {
      final items = state.selected
          .map((id) => widget.catalog[id])
          .whereType<Product>()
          .toList();
      final options = availableSpecs(items).toList()
        ..sort((a, b) => specTitle(a).compareTo(specTitle(b)));
      final priority = options.contains(_priority) ? _priority : null;
      if (priority != null) {
        items.sort((a, b) {
          final spec = compareBySpec(a, b, priority);
          return spec != 0 ? spec : a.price.compareTo(b.price);
        });
      }
      final labels = items.expand((p) => p.allSpecs.keys).toSet();
      final measurementCount = priority == null
          ? 0
          : items.where((item) => specValue(item, priority) != null).length;
      final firstMeasurement = priority == null
          ? null
          : specValue(items.first, priority);
      final priorityLeaders = [
        if (priority != null)
          for (final item in items)
            if (specValue(item, priority) == firstMeasurement) item,
      ];
      final leaders = List.filled(items.length, 0);
      final wins = {
        for (final label in labels)
          label: winningSpecs(label, items, priority: priority),
      };
      for (final indexes in wins.values) {
        for (final index in indexes) {
          leaders[index]++;
        }
      }
      final high = leaders.fold<int>(
        0,
        (best, next) => next > best ? next : best,
      );
      final top = <String>[
        for (var i = 0; i < items.length; i++)
          if (high > 0 && leaders[i] == high) items[i].title,
      ];
      return ScrollPage(
        children: [
          const Section('Compare specifications'),
          Text(
            items.isEmpty
                ? 'Choose 2–3 models in one category.'
                : '${items.first.category} · ${items.length} of 3 models',
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                onPressed: items.length >= 3
                    ? null
                    : () => _choose(context, items),
                icon: const Icon(Icons.add),
                label: const Text('Choose model'),
              ),
              if (items.isNotEmpty)
                TextButton(
                  onPressed: () =>
                      context.read<PlannerBloc>().add(SelectModel([])),
                  child: const Text('Clear'),
                ),
              if (items.length >= 2)
                TextButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(
                      ClipboardData(
                        text: 'cheaptech://compare/${state.selected.join('/')}',
                      ),
                    );
                    if (context.mounted) {
                      toast(context, 'Comparison link copied.');
                    }
                  },
                  icon: const Icon(Icons.link),
                  label: const Text('Copy comparison link'),
                ),
            ],
          ),
          if (items.length >= 2)
            Align(
              alignment: Alignment.centerLeft,
              child: FilterChip(
                label: const Text('Only differences'),
                selected: _differences,
                onSelected: (value) => setState(() => _differences = value),
              ),
            ),
          if (items.length >= 2 && options.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: DropdownButton<SpecPriority?>(
                key: const Key('comparison-priority'),
                value: priority,
                items: [
                  const DropdownMenuItem(
                    value: null,
                    child: Text('All specifications'),
                  ),
                  for (final option in options)
                    DropdownMenuItem(
                      value: option,
                      child: Text(specTitle(option)),
                    ),
                ],
                onChanged: (option) => setState(() => _priority = option),
              ),
            ),
          if (priority != null &&
              items.length >= 2 &&
              priorityLeaders.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      measurementCount == 1
                          ? 'Only listed measurement'
                          : priorityLeaders.length == 1
                          ? specLeaderLabel(priority)
                          : '${specTitle(priority)} · tied leaders',
                    ),
                    for (final item in priorityLeaders)
                      Text('${item.title} · ${item.allSpecs[priority.name]}'),
                    if (measurementCount < items.length)
                      Text(
                        'Available on $measurementCount of ${items.length} models',
                      ),
                  ],
                ),
              ),
            ),
          if (priority == null && top.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Panel(
                child: Text(
                  '${top.length == 1 ? 'Most spec advantages' : 'Joint leaders'} · ${top.join(', ')} ($high)',
                ),
              ),
            ),
          if (items.isNotEmpty)
            Panel(
              padding: const EdgeInsets.all(5),
              child: Scrollbar(
                controller: _horizontal,
                thumbVisibility: true,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  controller: _horizontal,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: DataTable(
                      columnSpacing: 17,
                      dataRowMinHeight: 55,
                      dataRowMaxHeight: 78,
                      headingRowHeight: 136,
                      columns: [
                        const DataColumn(label: Text('Specification')),
                        for (final product in items)
                          DataColumn(
                            label: SizedBox(
                              width: 110,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  InkWell(
                                    onTap: () =>
                                        widget.openProduct(product, null),
                                    child: SizedBox(
                                      width: 104,
                                      height: 51,
                                      child: ProductPhoto(product: product),
                                    ),
                                  ),
                                  Text(
                                    product.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  TextButton(
                                    style: TextButton.styleFrom(
                                      minimumSize: const Size(0, 26),
                                      padding: EdgeInsets.zero,
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    onPressed: () =>
                                        toggleComparison(context, product),
                                    child: const Text('Remove'),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                      rows: [
                        DataRow(
                          cells: [
                            const DataCell(Text('Catalog price')),
                            for (final product in items)
                              DataCell(
                                SizedBox(
                                  width: 110,
                                  child: PriceText(product.price),
                                ),
                              ),
                          ],
                        ),
                        for (final label in labels)
                          if (!_differences ||
                              items
                                      .map((p) => p.allSpecs[label])
                                      .toSet()
                                      .length >
                                  1)
                            DataRow(
                              cells: [
                                DataCell(
                                  SizedBox(width: 110, child: Text(label)),
                                ),
                                for (var i = 0; i < items.length; i++)
                                  DataCell(
                                    SizedBox(
                                      width: 110,
                                      child: Text(
                                        items[i].allSpecs[label] ?? '—',
                                        maxLines: 3,
                                        overflow: TextOverflow.ellipsis,
                                        style: wins[label]!.contains(i)
                                            ? TextStyle(
                                                fontWeight: FontWeight.w800,
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .primary,
                                              )
                                            : null,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );

  Future<void> _choose(BuildContext context, List<Product> items) async {
    final ids = items.map((product) => product.id).toSet();
    final choices = widget.catalog.values.where(
      (product) =>
          !ids.contains(product.id) &&
          (items.isEmpty || items.first.category == product.category),
    );
    final selected = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          children: [
            for (final product in choices)
              ListTile(
                title: Text(product.title),
                subtitle: Text(product.category),
                onTap: () => Navigator.pop(context, product.id),
              ),
          ],
        ),
      ),
    );
    if (selected != null && context.mounted) {
      final bloc = context.read<PlannerBloc>();
      bloc.add(SelectModel([...bloc.state.selected, selected]));
    }
  }
}
