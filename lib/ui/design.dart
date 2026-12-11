import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../models/catalog.dart';
import '../state/catalog.dart';
import '../state/preferences.dart';
import '../state/planner.dart';

ThemeData cheapTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final background = dark ? const Color(0xFF101D34) : const Color(0xFFD5E5FF);
  final panel = dark ? const Color(0xFF1B2C4A) : const Color(0xFFF0F5FF);
  final header = dark ? const Color(0xFF19335D) : const Color(0xFF1745A0);
  final colors =
      ColorScheme.fromSeed(
        seedColor: const Color(0xFF2563EB),
        brightness: brightness,
      ).copyWith(
        primary: dark ? const Color(0xFFADC5FF) : const Color(0xFF1D4ED8),
        onPrimary: dark ? const Color(0xFF102452) : Colors.white,
        surface: panel,
        onSurface: dark ? const Color(0xFFF1F5FF) : const Color(0xFF172B51),
        secondaryContainer: dark
            ? const Color(0xFF324B7D)
            : const Color(0xFFDCE7FF),
        onSecondaryContainer: dark
            ? const Color(0xFFF2F5FF)
            : const Color(0xFF142D60),
      );
  return ThemeData(
    colorScheme: colors,
    fontFamily: 'Noto Local',
    scaffoldBackgroundColor: background,
    appBarTheme: AppBarThemeData(
      backgroundColor: header,
      foregroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: panel,
      indicatorColor: colors.secondaryContainer,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? const Color(0xFF233858) : const Color(0xFFE4EEFF),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.55)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 46),
        side: BorderSide(color: colors.outline),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(0, 46)),
    ),
  );
}

String money(int amount) =>
    '${amount.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ' ')} ₸';

void toast(BuildContext context, String text) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}

Future<void> changePreference(
  BuildContext context,
  String key,
  Object value,
) async {
  try {
    await context.read<PreferencesCubit>().change(key, value);
  } catch (_) {
    if (context.mounted) toast(context, 'Could not save the preference.');
  }
}

class Section extends StatelessWidget {
  const Section(this.title, {super.key});
  final String title;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 10),
    child: Text(
      title,
      style: Theme.of(context).textTheme.titleLarge
          ?.copyWith(fontWeight: FontWeight.w700),
    ),
  );
}

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });
  final Widget child;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(padding: padding, child: child),
  );
}

class ScrollPage extends StatelessWidget {
  const ScrollPage({super.key, required this.children, this.onRefresh});
  final List<Widget> children;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final list = ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 950),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ],
    );
    return SafeArea(
      top: false,
      child: onRefresh == null
          ? list
          : RefreshIndicator(onRefresh: onRefresh!, child: list),
    );
  }
}

class ProductPhoto extends StatelessWidget {
  const ProductPhoto({
    super.key,
    required this.product,
    this.source,
    this.tag,
    this.radius = 14,
  });
  final Product product;
  final String? source, tag;
  final double radius;
  @override
  Widget build(BuildContext context) {
    final path =
        source ??
        product
            .finish(
              context.select(
                (PlannerBloc bloc) => bloc.state.finishes[product.id],
              ),
            )
            ?.image ??
        product.image;
    final photo = ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: ColoredBox(
        color: Colors.white,
        child: Padding(
          padding: const EdgeInsets.all(7),
          child: Image.asset(
            path,
            key: ValueKey(path),
            fit: BoxFit.contain,
            semanticLabel: product.title,
            errorBuilder: (_, _, _) => const Center(
              child: Icon(Icons.broken_image_outlined, color: Colors.grey),
            ),
          ),
        ),
      ),
    );
    return tag == null ? photo : Hero(tag: tag!, child: photo);
  }
}

class FinishPicker extends StatelessWidget {
  const FinishPicker(this.product, {super.key, this.compact = false});
  final Product product;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final current = product.finish(
      context.select((PlannerBloc bloc) => bloc.state.finishes[product.id]),
    );
    if (current == null) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    return Wrap(
      spacing: compact ? 2 : 5,
      runSpacing: 2,
      children: [
        for (final finish in product.finishes)
          Tooltip(
            message: finish.name,
            child: Semantics(
              button: true,
              selected: finish == current,
              child: InkWell(
                key: ValueKey('finish-${product.id}-${finish.name}'),
                borderRadius: BorderRadius.circular(24),
                onTap: () => context.read<PlannerBloc>().add(
                  SelectFinish(product.id, finish.name),
                ),
                child: Padding(
                  padding: EdgeInsets.all(compact ? 3 : 7),
                  child: Container(
                    width: compact ? 21 : 28,
                    height: compact ? 21 : 28,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(
                        int.parse(
                          finish.hex.replaceFirst('#', 'FF'),
                          radix: 16,
                        ),
                      ),
                      border: Border.all(
                        color: finish == current
                            ? colors.primary
                            : colors.outlineVariant,
                        width: finish == current ? 3 : 1,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class PriceText extends StatelessWidget {
  const PriceText(this.amount, {super.key, this.style});
  final int amount;
  final TextStyle? style;
  @override
  Widget build(BuildContext context) {
    final showUsd = context.select(
      (PreferencesCubit cubit) => cubit.state.showUsd,
    );
    final rate = context.select((RatesCubit cubit) => cubit.state.rate);
    return Text(
      showUsd && rate != null
          ? '${money(amount)} · ~\$${(amount / rate.kztPerDollar).toStringAsFixed(2)}'
          : money(amount),
      style:
          style ??
          Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
            color: Theme.of(context).colorScheme.primary,
          ),
    );
  }
}

void toggleComparison(BuildContext context, Product product) {
  context.read<PlannerBloc>().add(ToggleModel(product.id));
}

class DeviceActions extends StatelessWidget {
  const DeviceActions(this.product, {super.key});
  final Product product;

  @override
  Widget build(BuildContext context) {
    final favorite = context.select(
      (PlannerBloc bloc) => bloc.state.saved.contains(product.id),
    );
    final selected = context.select(
      (PlannerBloc bloc) => bloc.state.selected.contains(product.id),
    );
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        FilledButton.icon(
          key: ValueKey('favorite-${product.id}'),
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 10),
          ),
          icon: Icon(
            favorite ? Icons.favorite : Icons.favorite_border,
            size: 18,
          ),
          label: Text(favorite ? 'Saved' : 'Favorite'),
          onPressed: () =>
              context.read<PlannerBloc>().add(SaveModel(product.id)),
        ),
        FilledButton.tonalIcon(
          key: ValueKey('compare-${product.id}'),
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 10),
          ),
          icon: Icon(selected ? Icons.check : Icons.compare_arrows, size: 18),
          label: Text(selected ? 'Added' : 'Compare'),
          onPressed: () => toggleComparison(context, product),
        ),
      ],
    );
  }
}

Future<void> refreshShoppingData(BuildContext context) async {
  final catalog = context.read<CatalogCubit?>();
  final rates = context.read<RatesCubit>();
  await Future.wait([if (catalog != null) catalog.refresh(), rates.refresh()]);
}

class CatalogStatusView extends StatefulWidget {
  const CatalogStatusView(this.state, {super.key});
  final CatalogState state;

  @override
  State<CatalogStatusView> createState() => _CatalogStatusViewState();
}

class _CatalogStatusViewState extends State<CatalogStatusView> {
  final _server = TextEditingController();
  bool _editing = false;
  bool _saving = false;
  String? _serverError;

  @override
  void dispose() {
    _server.dispose();
    super.dispose();
  }

  Future<void> _saveServer(CatalogCubit catalog) async {
    final next = Uri.tryParse(_server.text.trim());
    if (next == null ||
        (next.scheme != 'http' && next.scheme != 'https') ||
        next.host.isEmpty ||
        next.userInfo.isNotEmpty) {
      setState(() => _serverError = 'Enter a full HTTP or HTTPS URL.');
      return;
    }
    setState(() {
      _saving = true;
      _serverError = null;
    });
    try {
      await catalog.changeEndpoint(next);
      if (mounted) setState(() => _editing = false);
    } catch (_) {
      if (mounted) {
        setState(() => _serverError = 'Could not save this address.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final colors = Theme.of(context).colorScheme;
    final catalog = context.read<CatalogCubit>();
    final host = catalog.endpoint.host;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (state.offline || state.error) ...[
                  Icon(
                    state.offline ? Icons.wifi_off_rounded : Icons.cloud_off,
                    size: 48,
                    color: colors.primary,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    state.offline ? 'Connection lost' : 'Catalog unavailable',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    state.offline
                        ? 'Reconnect to the internet.'
                        : host == '127.0.0.1'
                        ? 'Start the catalog server and reconnect ADB port 8080.'
                        : catalog.endpoint.scheme == 'http' &&
                              host != '10.0.2.2'
                        ? 'Connect the phone and computer to the same Wi-Fi and check the catalog server.'
                        : 'Check that the catalog API is running.',
                    textAlign: TextAlign.center,
                  ),
                  if (!state.offline) ...[
                    const SizedBox(height: 16),
                    SelectableText(
                      catalog.endpoint.toString(),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    if (!_editing)
                      FilledButton(
                        onPressed: catalog.refresh,
                        child: const Text('Try again'),
                      ),
                    if (_editing) ...[
                      TextField(
                        controller: _server,
                        enabled: !_saving,
                        keyboardType: TextInputType.url,
                        autocorrect: false,
                        decoration: InputDecoration(
                          labelText: 'Catalog URL',
                          errorText: _serverError,
                        ),
                      ),
                      FilledButton(
                        onPressed: _saving ? null : () => _saveServer(catalog),
                        child: const Text('Save and retry'),
                      ),
                    ] else if (catalog.saveEndpoint != null &&
                        state.products == null)
                      TextButton(
                        onPressed: () {
                          _server.text = catalog.endpoint.toString();
                          setState(() => _editing = true);
                        },
                        child: const Text('Change server'),
                      ),
                  ],
                ] else ...[
                  const CircularProgressIndicator(),
                  const SizedBox(height: 16),
                  Text(
                    state.recovering
                        ? 'Reconnecting to catalog…'
                        : 'Loading catalog…',
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
