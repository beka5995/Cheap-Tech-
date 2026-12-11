import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'database/account_store.dart';
import 'database/platform_database.dart'
    if (dart.library.js_interop) 'database/platform_database_web.dart';
import 'models/catalog.dart';
import 'services/market.dart';
import 'services/route.dart';
import 'state/auth.dart';
import 'state/catalog.dart';
import 'ui/account_pages.dart';
import 'state/planner.dart';
import 'state/preferences.dart';
import 'ui/compare.dart';
import 'ui/design.dart';
import 'ui/discover.dart';
import 'ui/plans.dart';
import 'ui/product_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final links = kIsWeb ? null : AppLinks().uriLinkStream;
  final store = LocalStore(SharedPreferencesAsync());
  final preferences = Preferences.fromJson(await store.read('preferences'));
  final plan = PlannerState.fromJson(await store.read('planner'));
  AccountStore? accounts;
  LocalAccount? account;
  try {
    accounts = await openAccounts();
    final session = await store.read('session');
    if (session['id'] case final int id) account = await accounts.restore(id);
  } catch (_) {
    // The shopping tools remain available when local account storage is unavailable.
  }
  Rate? last;
  try {
    last = Rate.fromJson(await store.read('rate'));
  } on FormatException {
    // Fetch the next valid rate when the app opens.
  }
  final connections = !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? const EventChannel('kz.cheaptech.mobile/connection')
            .receiveBroadcastStream()
            .cast<bool>()
      : null;
  const configuredEndpoint = String.fromEnvironment(
    'CHEAPTECH_CATALOG_URL',
    defaultValue:
        'https://raw.githubusercontent.com/beka5995/Cheap-Tech-/main/'
        'catalog_api/products.json',
  );
  final savedEndpoint = kDebugMode ? await store.read('catalogEndpoint') : null;
  final savedUrl = savedEndpoint?['url'];
  final endpoint =
      (savedUrl is String ? Uri.tryParse(savedUrl) : null) ??
      Uri.parse(configuredEndpoint);
  runApp(
    BlocProvider(
      create: (_) => CatalogCubit(
        http.Client(),
        endpoint,
        connections,
        saveEndpoint: kDebugMode
            ? (url) => store.write('catalogEndpoint', {'url': url.toString()})
            : null,
      ),
      child: CatalogShell(
        dark: preferences.dark,
        app: (products) => CheapTechApp(
          products: products,
          store: store,
          preferences: preferences,
          plan: plan,
          rate: last,
          links: links,
          accounts: accounts,
          account: account,
        ),
      ),
    ),
  );
}

class CatalogShell extends StatelessWidget {
  const CatalogShell({super.key, required this.dark, required this.app});
  final bool dark;
  final Widget Function(List<Product>) app;

  @override
  Widget build(BuildContext context) => BlocBuilder<CatalogCubit, CatalogState>(
    builder: (context, state) {
      if (state.products case final products?) return app(products);
      return MaterialApp(
        title: 'CheapTech',
        debugShowCheckedModeBanner: false,
        theme: cheapTheme(dark ? Brightness.dark : Brightness.light),
        home: Builder(
          builder: (context) =>
              CatalogStatusView(context.watch<CatalogCubit>().state),
        ),
      );
    },
  );
}

class CheapTechApp extends StatefulWidget {
  const CheapTechApp({
    super.key,
    required this.products,
    required this.store,
    required this.preferences,
    required this.plan,
    this.links,
    this.rate,
    this.api,
    this.accounts,
    this.account,
  });

  final List<Product> products;
  final LocalStore store;
  final Preferences preferences;
  final PlannerState plan;
  final Stream<Uri>? links;
  final Rate? rate;
  final RatesApi? api;
  final AccountStore? accounts;
  final LocalAccount? account;

  @override
  State<CheapTechApp> createState() => _CheapTechAppState();
}

class _CheapTechAppState extends State<CheapTechApp> {
  late final _catalog = {
    for (final product in widget.products) product.id: product,
  };

  @override
  void didUpdateWidget(CheapTechApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.products, widget.products)) {
      _catalog
        ..clear()
        ..addEntries(
          widget.products.map((product) => MapEntry(product.id, product)),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return RepositoryProvider<StoreRoutes>(
      create: (_) => StoreRoutes(http.Client()),
      dispose: (service) => service.httpClient.close(),
      child: RepositoryProvider<RatesApi>(
        create: (_) => widget.api ?? RatesApi(http.Client()),
        dispose: (service) {
          if (widget.api == null) service.client.close();
        },
        child: MultiBlocProvider(
          providers: [
            if (widget.accounts case final source?)
              BlocProvider(
                create: (_) => AuthCubit(source, widget.store, widget.account),
              ),
            BlocProvider(
              create: (_) => PreferencesCubit(widget.store, widget.preferences),
            ),
            BlocProvider(
              create: (_) => PlannerBloc(widget.store, _catalog, widget.plan),
            ),
            BlocProvider(
              create: (context) => RatesCubit(
                context.read<RatesApi>(),
                widget.store,
                widget.rate,
              )..refresh(),
            ),
          ],
          child: _MaterialShell(_catalog, widget.links),
        ),
      ),
    );
  }
}

class _MaterialShell extends StatelessWidget {
  const _MaterialShell(this.catalog, this.links);
  final Map<String, Product> catalog;
  final Stream<Uri>? links;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'CheapTech',
    debugShowCheckedModeBanner: false,
    theme: cheapTheme(Brightness.light),
    darkTheme: cheapTheme(Brightness.dark),
    themeMode: context.watch<PreferencesCubit>().state.dark
        ? ThemeMode.dark
        : ThemeMode.light,
    builder: (context, child) {
      final state = context.watch<CatalogCubit?>()?.state;
      final blocked = state?.blocked ?? false;
      return Stack(
        fit: StackFit.expand,
        children: [
          Offstage(
            offstage: blocked,
            child: ExcludeFocus(
              excluding: blocked,
              child: TickerMode(enabled: !blocked, child: child!),
            ),
          ),
          if (blocked) CatalogStatusView(state!),
        ],
      );
    },
    home: _Home(catalog, links),
  );
}

class _Home extends StatefulWidget {
  const _Home(this.catalog, this.links);
  final Map<String, Product> catalog;
  final Stream<Uri>? links;
  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> {
  int _tab = 0;
  StreamSubscription<Uri>? _links;
  final _search = FocusNode();

  @override
  void initState() {
    super.initState();
    if (kIsWeb) {
      final id = Uri.base.queryParameters['product'];
      if (id != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _openLink(
              Uri(
                scheme: 'narxoz',
                host: 'store',
                pathSegments: ['product', id],
              ),
            );
          }
        });
      }
    }
    _links = widget.links?.listen((uri) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openLink(uri);
      });
      WidgetsBinding.instance.ensureVisualUpdate();
    }, onError: (Object _) {});
  }

  void _openLink(Uri uri) {
    final ids = uri.pathSegments;
    final id = productIdFromUri(uri);
    if (id != null) {
      final product = widget.catalog[id];
      if (product != null) {
        _open(product, null);
      } else {
        toast(context, 'This model is unavailable.');
      }
    }
    if (uri.scheme == 'cheaptech' && uri.host == 'compare' && ids.isNotEmpty) {
      context.read<PlannerBloc>().add(SelectModel(ids));
      setState(() => _tab = 1);
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  void _open(Product product, String? tag) => Navigator.of(context).push<void>(
    MaterialPageRoute(builder: (_) => ProductPage(product, heroTag: tag)),
  );

  @override
  void dispose() {
    _links?.cancel();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = context.select(
      (PlannerBloc value) => value.state.selected.length,
    );
    final city = context.select((PreferencesCubit value) => value.state.city);
    final dark = context.select((PreferencesCubit value) => value.state.dark);
    final wide = MediaQuery.sizeOf(context).width >= 1050;
    final screens = IndexedStack(
      index: _tab,
      children: [
        Discover(
          products: widget.catalog.values.toList(),
          openProduct: _open,
          searchFocus: _search,
        ),
        ComparePage(catalog: widget.catalog, openProduct: _open),
        Plans(catalog: widget.catalog, openProduct: _open),
        const Profile(),
      ],
    );
    final compareIcon = Badge(
      isLabelVisible: count > 0,
      label: Text('$count'),
      child: const Icon(Icons.compare_arrows),
    );
    return BlocListener<PlannerBloc, PlannerState>(
      listener: (context, state) {
        if (state.message case final message?) toast(context, message);
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text(
            'CheapTech',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          actions: [
            IconButton(
              tooltip: 'Search devices',
              icon: const Icon(Icons.search),
              onPressed: () {
                setState(() => _tab = 0);
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _search.requestFocus();
                });
              },
            ),
            IconButton(
              tooltip: 'Device notes',
              icon: const Icon(Icons.edit_note),
              onPressed: () => Navigator.push<void>(
                context,
                MaterialPageRoute(builder: (_) => const NotesPage()),
              ),
            ),
            IconButton(
              tooltip: dark ? 'Light mode' : 'Dark mode',
              icon: Icon(
                dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
              ),
              onPressed: () => changePreference(context, 'dark', !dark),
            ),
            IconButton(
              tooltip: 'Delivery city: $city',
              icon: const Icon(Icons.place_outlined),
              onPressed: () => setState(() => _tab = 3),
            ),

            const SizedBox(width: 8),
          ],
        ),
        body: wide
            ? Row(
                children: [
                  NavigationRail(
                    labelType: NavigationRailLabelType.all,
                    selectedIndex: _tab,
                    onDestinationSelected: (index) =>
                        setState(() => _tab = index),
                    destinations: [
                      const NavigationRailDestination(
                        icon: Icon(Icons.dashboard_outlined),
                        label: Text('Discover'),
                      ),
                      NavigationRailDestination(
                        icon: compareIcon,
                        label: const Text('Compare'),
                      ),
                      const NavigationRailDestination(
                        icon: Icon(Icons.bookmarks_outlined),
                        label: Text('Saved'),
                      ),
                      const NavigationRailDestination(
                        icon: Icon(Icons.tune),
                        label: Text('Settings'),
                      ),
                    ],
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(child: screens),
                ],
              )
            : screens,
        bottomNavigationBar: wide
            ? null
            : NavigationBar(
                selectedIndex: _tab,
                onDestinationSelected: (index) => setState(() => _tab = index),
                destinations: [
                  const NavigationDestination(
                    icon: Icon(Icons.dashboard_outlined),
                    label: 'Discover',
                  ),
                  NavigationDestination(icon: compareIcon, label: 'Compare'),
                  const NavigationDestination(
                    icon: Icon(Icons.bookmarks_outlined),
                    label: 'Saved',
                  ),
                  const NavigationDestination(
                    icon: Icon(Icons.tune),
                    label: 'Settings',
                  ),
                ],
              ),
      ),
    );
  }
}

String? productIdFromUri(Uri uri) {
  final path = uri.pathSegments;
  if (uri.scheme == 'narxoz' &&
      uri.host == 'store' &&
      path.length == 2 &&
      path.first == 'product') {
    return path.last;
  }
  if (uri.scheme == 'cheaptech' && uri.host == 'product' && path.length == 1) {
    return path.single;
  }
  return null;
}
