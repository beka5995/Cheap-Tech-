import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cheaptech/database/account_store.dart';
import 'package:cheaptech/main.dart';
import 'package:cheaptech/services/route.dart';
import 'package:cheaptech/models/catalog.dart';
import 'package:cheaptech/services/market.dart';
import 'package:cheaptech/state/catalog.dart';
import 'package:cheaptech/state/planner.dart';
import 'package:cheaptech/state/preferences.dart';
import 'package:cheaptech/ui/design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late String apiPayload;
  late List<Product> products;
  late Map<String, Product> catalog;
  late LocalStore store;
  const iphone = 'apple-iphone-16-128gb';
  const samsung = 'samsung-galaxy-s25-256gb';
  const mac = 'apple-macbook-air-m3';

  setUp(() async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    store = LocalStore(SharedPreferencesAsync());
    apiPayload = File('catalog_api/products.json').readAsStringSync();
    products = decodeCatalog(apiPayload);
    catalog = {for (final product in products) product.id: product};
  });

  test('every source category contains four devices and every original finish has a bundled photo', () async {
    expect(catalog.length, 24);
    final groups = <String, int>{};
    var finishes = 0;
    for (final product in products) {
      groups.update(product.category, (count) => count + 1, ifAbsent: () => 1);
      expect(product.history.length, 181);
      expect(product.offers.values.every((list) => list.isNotEmpty), isTrue);
      expect(
        (await rootBundle.load(product.image)).lengthInBytes,
        greaterThan(300),
      );
      for (final finish in product.finishes) {
        finishes++;
        for (final path in finish.gallery) {
          expect((await rootBundle.load(path)).lengthInBytes, greaterThan(300));
        }
      }
    }
    expect(groups.length, 6);
    expect(groups.values, everyElement(4));
    expect(finishes, 32);
    expect(catalog[iphone]!.finish(null)!.name, 'Ultramarine');
    expect(catalog[mac]!.finish(null)!.name, 'Silver');
    expect(
      catalog[iphone]!.finishes.map((finish) => finish.image).toSet().length,
      5,
    );
  });

  test('source delivered prices, eligibility, coupon and priority are applied correctly', () {
    final offers = catalog['samsung-galaxy-buds3-pro']!.offers['Silver']!;
    final now = DateTime.utc(2026, 12, 8);
    final coupon = Coupon('qazaq-tech', now.subtract(const Duration(days: 1)));
    final rows = rankOffers(
      offers,
      city: 'Almaty',
      priority: 'Lowest total',
      coupons: [coupon, coupon],
      now: now,
    );
    expect(rows.first.offer.storeId, 'qazaq-tech');
    expect(rows.first.total, 89710);
    expect(rows.first.discount, 1000);
    final expired = rankOffers(
      offers,
      city: 'Almaty',
      priority: 'Lowest total',
      coupons: [Coupon('qazaq-tech', now.subtract(const Duration(days: 31)))],
      now: now,
    );
    expect(expired.first.discount, 0);
    expect(
      rankOffers(
        offers,
        city: 'Shymkent',
        priority: 'With warranty',
      ).every((row) => row.offer.warranty != null),
      isTrue,
    );
  });

  test(
    'selection rejects mixed categories and saved colors and targets restore',
    () async {
      final bloc = PlannerBloc(store, catalog, PlannerState.fromJson({}));
      final picked = bloc.stream.firstWhere(
        (state) => state.selected.length == 2,
      );
      bloc.add(SelectModel([iphone, samsung]));
      await picked;
      final blocked = bloc.stream.firstWhere((state) => state.message != null);
      bloc.add(SelectModel([iphone, mac]));
      expect((await blocked).selected, [iphone, samsung]);
      final saved = bloc.stream.firstWhere((state) => state.targets.isNotEmpty);
      bloc
        ..add(SelectFinish(iphone, 'Teal'))
        ..add(SetTarget(Target(iphone, 'Astana', 'Teal', 400000)));
      await saved;
      await bloc.close();
      final restored = PlannerState.fromJson(await store.read('planner'));
      expect(restored.finishes[iphone], 'Teal');
      expect(restored.targets[iphone]!.amount, 400000);
      expect(restored.selected, [iphone, samsung]);
    },
  );

  test('settings restore and malformed local data falls back safely', () async {
    final config = PreferencesCubit(store, const Preferences());
    await Future.wait([
      config.change('dark', true),
      config.change('grid', false),
    ]);
    final restored = Preferences.fromJson(await store.read('preferences'));
    expect(restored.dark, isTrue);
    expect(restored.grid, isFalse);
    await config.close();
    await store.prefs.setString('planner', '{broken');
    expect(PlannerState.fromJson(await store.read('planner')).targets, isEmpty);
  });

  test('FX fetch validates malformed data and reports HTTP failure', () async {
    final api = RatesApi(
      MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/v2/rate/USD/KZT');
        return http.Response(
          '{"date":"2026-12-08","base":"USD","quote":"KZT","rate":459.9}',
          200,
        );
      }),
    );
    expect((await api.load()).kztPerDollar, 459.9);
    for (final response in [
      http.Response('{"rate":"x"}', 200),
      http.Response('', 503),
    ]) {
      expect(
        await RatesApi(MockClient((_) async => response))
            .load()
            .then<Object>((v) => v, onError: (Object error) => error),
        isA<String>(),
      );
    }
  });

  test('RatesCubit keeps the last valid rate and retries', () async {
    var calls = 0;
    final api = RatesApi(
      MockClient((_) async {
        if (++calls == 1) return http.Response('', 503);
        return http.Response(
          jsonEncode(const Rate(460, '2026-12-08').toJson()),
          200,
        );
      }),
    );
    final cubit = RatesCubit(api, store, const Rate(457, '2026-12-07'));
    await cubit.refresh();
    expect(cubit.state.error, isNotNull);
    expect(cubit.state.rate!.kztPerDollar, 457);
    await cubit.refresh();
    expect(cubit.state.error, isNull);
    expect(cubit.state.rate!.kztPerDollar, 460);
    await cubit.close();
  });

  RatesApi fakeApi() => RatesApi(
    MockClient(
      (_) async => http.Response(
        jsonEncode(const Rate(460, '2026-12-08').toJson()),
        200,
      ),
    ),
  );

  Future<void> openApp(
    WidgetTester tester, {
    Stream<Uri>? links,
    Json plan = const {},
    AccountStore? accounts,
    LocalAccount? account,
  }) async {
    await tester.pumpWidget(
      CheapTechApp(
        products: products,
        store: store,
        preferences: const Preferences(),
        plan: PlannerState.fromJson(plan),
        api: fakeApi(),
        links: links,
        accounts: accounts,
        account: account,
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Wi-Fi catalog blocks all routes offline and reloads on reconnect',
    (tester) async {
      final connections = StreamController<bool>();
      final links = StreamController<Uri>();
      final requests = <Completer<http.Response>>[];
      final urls = <Uri>[];
      final client = MockClient((request) {
        urls.add(request.url);
        final pending = Completer<http.Response>();
        requests.add(pending);
        return pending.future;
      });
      final cubit = CatalogCubit(
        client,
        Uri.parse('http://192.168.1.25:8080/products.json'),
        connections.stream,
      );
      addTearDown(() async {
        await cubit.close();
        await connections.close();
        await links.close();
      });

      await tester.pumpWidget(
        BlocProvider.value(
          value: cubit,
          child: CatalogShell(
            dark: false,
            app: (models) => CheapTechApp(
              products: models,
              store: store,
              preferences: const Preferences(),
              plan: PlannerState.fromJson({}),
              api: fakeApi(),
              links: links.stream,
            ),
          ),
        ),
      );

      expect(
        cubit.state.error,
        isFalse,
        reason: 'Started ${requests.length} requests',
      );
      expect(find.text('Loading catalog…'), findsOneWidget);
      expect(urls.single.toString(), 'http://192.168.1.25:8080/products.json');
      connections.add(false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.text('Connection lost'), findsOneWidget);
      requests[0].complete(http.Response.bytes(utf8.encode(apiPayload), 200));
      await tester.pump();
      expect(find.text('Connection lost'), findsOneWidget);
      expect(cubit.state.products, isNull);

      connections.add(true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(requests, hasLength(2));
      expect(find.text('Reconnecting to catalog…'), findsOneWidget);
      requests[1].complete(http.Response('server offline', 503));
      await tester.pumpAndSettle();
      expect(find.text('Catalog unavailable'), findsOneWidget);
      expect(
        find.text(
          'Connect the phone and computer to the same Wi-Fi and check the catalog server.',
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Try again'));
      await tester.pump();
      expect(find.text('Reconnecting to catalog…'), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
      requests[2].complete(http.Response.bytes(utf8.encode(apiPayload), 200));
      await tester.pumpAndSettle();
      expect(cubit.state.products, hasLength(24));
      expect(find.byTooltip('Search devices'), findsOneWidget);
      final refresh = tester
          .widget<RefreshIndicator>(find.byType(RefreshIndicator).first)
          .onRefresh();
      await tester.pump();
      expect(requests, hasLength(4));
      requests[3].complete(http.Response.bytes(utf8.encode(apiPayload), 200));
      await refresh;
      await tester.pumpAndSettle();

      links.add(Uri.parse('cheaptech://product/$iphone'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Copy product link'), findsOneWidget);
      connections.add(false);
      await tester.pumpAndSettle();
      expect(find.text('Connection lost'), findsOneWidget);
      expect(find.byTooltip('Copy product link'), findsNothing);

      connections.add(true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.text('Reconnecting to catalog…'), findsOneWidget);
      expect(find.byTooltip('Copy product link'), findsNothing);
      final updated = apiPayload.replaceFirst(
        catalog[iphone]!.title,
        'iPhone from refreshed API',
      );
      requests[4].complete(http.Response.bytes(utf8.encode(updated), 200));
      await tester.pumpAndSettle();
      expect(find.text('Connection lost'), findsNothing);
      expect(find.byTooltip('Copy product link'), findsOneWidget);
      expect(find.text('iPhone from refreshed API'), findsOneWidget);
    },
  );

  testWidgets('catalog server can be corrected from the startup error', (
    tester,
  ) async {
    final wrong = Uri.parse('http://10.0.2.2:8080/products.json');
    final right = Uri.parse('http://192.168.68.101:8080/products.json');
    final requested = <Uri>[];
    final saved = <Uri>[];
    final cubit = CatalogCubit(
      MockClient((request) async {
        requested.add(request.url);
        return request.url == right
            ? http.Response.bytes(utf8.encode(apiPayload), 200)
            : http.Response('Unavailable', 503);
      }),
      wrong,
      null,
      saveEndpoint: (url) async => saved.add(url),
    );
    addTearDown(cubit.close);
    await tester.pumpWidget(
      BlocProvider.value(
        value: cubit,
        child: CatalogShell(
          dark: false,
          app: (products) => MaterialApp(
            home: Scaffold(body: Text('Loaded ${products.length} models')),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(wrong.toString()), findsOneWidget);
    await tester.tap(find.text('Change server'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'bad URL');
    await tester.tap(find.text('Save and retry'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a full HTTP or HTTPS URL.'), findsOneWidget);
    expect(saved, isEmpty);

    await tester.enterText(find.byType(TextField), right.toString());
    await tester.tap(find.text('Save and retry'));
    await tester.pumpAndSettle();
    expect(saved, [right]);
    expect(requested, [wrong, right]);
    expect(find.text('Loaded 24 models'), findsOneWidget);
  });

  for (final size in [
    const Size(320, 568),
    const Size(390, 844),
    const Size(800, 360),
    const Size(1440, 900),
  ]) {
    testWidgets('catalog and layout toggle fit at $size', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await openApp(tester);
      expect(find.text('24 models'), findsOneWidget);
      final layout = find.byKey(const Key('catalog-layout'));
      await tester.ensureVisible(layout);
      await tester.pumpAndSettle();
      await tester.tap(layout);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Switch to grid'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'opening a product link and changing finish changes the bundled image',
    (tester) async {
      final stream = StreamController<Uri>();
      addTearDown(stream.close);
      await openApp(tester, links: stream.stream);
      stream.add(Uri.parse('cheaptech://product/$iphone'));
      await tester.pumpAndSettle();
      final swatch = find.byKey(
        const ValueKey('finish-apple-iphone-16-128gb-White'),
      );
      await tester.ensureVisible(swatch);
      await tester.pumpAndSettle();
      await tester.tap(swatch);
      await tester.pumpAndSettle();
      final image = catalog[iphone]!.finish('White')!.image;
      expect(find.byKey(ValueKey(image)), findsWidgets);
      expect((await store.read('planner'))['finishes'][iphone], 'White');
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'city-aware value filters by delivered budget and prefers local offers',
    () {
      final phones = products.where(
        (product) => product.category == 'Smartphones',
      );
      final rows = compareValue(
        phones,
        city: 'Almaty',
        budget: 450000,
        spec: (name: 'Weight', unit: 'g'),
      );
      expect(rows, isNotEmpty);
      expect(
        rows.every(
          (row) =>
              row.deal.total! <= 450000 &&
              storeOrigins[row.deal.offer.storeId] == 'Almaty',
        ),
        isTrue,
      );
      expect(
        compareValue(phones, city: 'Almaty', budget: 100, spec: null),
        isEmpty,
      );
    },
  );

  test(
    'road parser checks units and supplies a compatible Google pin',
    () async {
      final routes = StoreRoutes(
        MockClient((request) async {
          expect(request.url.path, contains('76.8897,43.2389'));
          return http.Response(
            '{"code":"Ok","routes":[{"distance":4200,"duration":720,"geometry":{"coordinates":[[76.8897,43.2389],[76.92,43.25]]}}]}',
            200,
          );
        }),
      );
      const from = (lat: 43.2389, lon: 76.8897);
      const to = (lat: 43.25, lon: 76.92);
      final road = await routes.load(from, to);
      expect(road.km, 4.2);
      expect(road.minutes, 12);
      expect(road.points.last, to);
      expect(googlePin(to).queryParameters['query'], '43.25,76.92');
      expect(
        googleRoute(to, from).queryParameters['origin'],
        '43.2389,76.8897',
      );
    },
  );

  test(
    'all 24 models have distinct totals for the three cities for each finish',
    () {
      for (final category in products.map((p) => p.category).toSet()) {
        final models = products.where((p) => p.category == category).toList();
        for (final city in cities) {
          final picks = compareValue(models, city: city, spec: null);
          expect(picks.length, 4, reason: '$category · $city');
          final prices = picks.map((pick) => pick.deal.total!).toList();
          expect(prices, orderedEquals([...prices]..sort()));
        }
        for (final model in models) {
          for (final finish in model.offers.keys) {
            final totals = <int>{};
            for (final city in cities) {
              final pick = compareValue(
                [model],
                city: city,
                spec: null,
                finishes: {model.id: finish},
              ).single;
              final offers = model.offers[finish]!;
              final hasLocalOffer = offers.any(
                (o) =>
                    storeOrigins[o.storeId] == city &&
                    o.stock &&
                    o.delivery[city]?.cost != null,
              );
              if (hasLocalOffer) {
                expect(storeOrigins[pick.deal.offer.storeId], city);
              }
              totals.add(pick.deal.total!);
            }
            expect(totals.length, 3, reason: '${model.id} · $finish');
          }
        }
      }
    },
  );

  test('filled action labels reach WCAG AA contrast in both themes', () {
    double ratio(Color a, Color b) {
      final luminance = [a.computeLuminance(), b.computeLuminance()]..sort();
      return (luminance.last + 0.05) / (luminance.first + 0.05);
    }

    for (final brightness in Brightness.values) {
      final theme = cheapTheme(brightness);
      final colors = theme.colorScheme;
      expect(
        ratio(theme.scaffoldBackgroundColor, colors.onSurface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        ratio(theme.cardTheme.color!, colors.onSurface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        ratio(
          theme.appBarTheme.backgroundColor!,
          theme.appBarTheme.foregroundColor!,
        ),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        ratio(colors.primary, colors.onPrimary),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        ratio(colors.secondaryContainer, colors.onSecondaryContainer),
        greaterThanOrEqualTo(4.5),
      );
    }
  });

  for (final signedIn in [false, true]) {
    testWidgets(
      'mobile notes can be saved, reopened and deleted (${signedIn ? 'signed in' : 'guest'})',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 760));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        AccountStore? accounts;
        LocalAccount? account;
        if (signedIn) {
          await tester.runAsync(() async {
            sqfliteFfiInit();
            final source = await AccountStore.open(
              inMemoryDatabasePath,
              factory: databaseFactoryFfiNoIsolate,
            );
            addTearDown(source.database.close);
            accounts = source;
            const email = 'notes@example.test';
            const password = 'Tests-only-password!23';
            await source.register(email, password);
            account = await source.signIn(email, password);
          });
          expect(account, isNotNull);
        }
        await openApp(tester, accounts: accounts, account: account);

        Future<void> openNotes() async {
          await tester.tap(find.byTooltip('Device notes'));
          await tester.pumpAndSettle();
        }

        await openNotes();
        await tester.tap(find.text('Add note'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextFormField).first, 'Pixel 9');
        await tester.enterText(
          find.byType(TextFormField).last,
          'Check the blue one',
        );
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(find.text('Pixel 9'), findsOneWidget);
        expect(find.text('Check the blue one'), findsOneWidget);

        await tester.pageBack();
        await tester.pumpAndSettle();
        await openNotes();
        expect(find.text('Pixel 9'), findsOneWidget);

        await tester.tap(find.byTooltip('Remove note'));
        await tester.pumpAndSettle();
        expect(find.text('No notes yet.'), findsOneWidget);
        if (signedIn) {
          expect(await accounts!.notes(account!.id), isEmpty);
          expect(await store.read('device-notes'), isEmpty);
        } else {
          expect((await store.read('device-notes'))['notes'], isEmpty);
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'search button focuses catalog, finds models by name and handles empty results',
    (tester) async {
      await openApp(tester);
      await tester.tap(find.byTooltip('Search devices'));
      await tester.pumpAndSettle();
      final search = find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.labelText == 'Search models or brands',
      );
      await tester.enterText(search, 'iPhone');
      await tester.pumpAndSettle();
      expect(find.text('1 models'), findsOneWidget);
      expect(find.text('Apple iPhone 16 128GB'), findsOneWidget);
      await tester.enterText(search, 'unlisted model');
      await tester.pumpAndSettle();
      expect(find.text('No devices found.'), findsOneWidget);
    },
  );

  test('all listed priorities lead with the best comparable eligible specification', () {
    for (final category in products.map((p) => p.category).toSet()) {
      final models = products
          .where((p) => p.category == category)
          .where((p) => p.offers.isNotEmpty)
          .toList();
      for (final spec in availableSpecs(models)) {
        final results = compareValue(
          models,
          city: 'Almaty',
          budget: 2000000,
          spec: spec,
        );
        expect(results.length, 4, reason: '$category · $spec');
        final actual = results.map((r) => specValue(r.model, spec)).toList();
        final known = actual.whereType<double>().toList()
          ..sort(
            (a, b) => spec.name == 'Weight' ? a.compareTo(b) : b.compareTo(a),
          );
        expect(actual, [
          ...known,
          ...List<double?>.filled(actual.length - known.length, null),
        ], reason: '$category · $spec');
      }
    }
  });

  test('weight, capacity and runtime produce different expected leaders', () {
    final phones = products.where((p) => p.category == 'Smartphones');
    List<ValuePick> rank(Iterable<Product> models, SpecPriority spec) =>
        compareValue(models, city: 'Almaty', budget: 800000, spec: spec);
    final weight = rank(phones, (name: 'Weight', unit: 'g'));
    expect(weight.first.model.id, samsung);
    final phonesBattery = rank(phones, (name: 'Battery', unit: 'mAh'));
    expect(phonesBattery.first.model.id, 'xiaomi-14t-256gb');
    expect(phonesBattery.last.model.id, iphone);
    final headphones = products.where((p) => p.category == 'Headphones');
    final battery = rank(headphones, (name: 'Battery life', unit: 'hours'));
    expect(battery.first.model.title, 'Sennheiser Momentum 4');
    final laptops = products.where((p) => p.category == 'Laptops');
    expect(
      rank(laptops, (name: 'Weight', unit: 'g')).first.model.id,
      'asus-zenbook-14-oled',
    );
    expect(
      winningSpecs('Battery', [catalog[iphone]!, catalog[samsung]!]),
      isEmpty,
    );
    expect(winningSpecs('Weight', [catalog[iphone]!, catalog[samsung]!]), {1});
  });

  testWidgets(
    'price controls change actual card order and keep a single selected chip',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(950, 1100));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await openApp(tester);
      ChoiceChip chip(String text) => tester.widget<ChoiceChip>(
        find.ancestor(of: find.text(text), matching: find.byType(ChoiceChip)),
      );
      final cards = find.byWidgetPredicate(
        (w) =>
            w is FilledButton &&
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('favorite-'),
      );
      final cheapest =
          (products.toList()..sort((a, b) => a.price.compareTo(b.price)))
              .first
              .id;
      final priciest =
          (products.toList()..sort((a, b) => b.price.compareTo(a.price)))
              .first
              .id;
      expect(chip('Lowest first').selected, isTrue);
      expect(tester.widget(cards.first).key, ValueKey('favorite-$cheapest'));
      await tester.tap(find.text('Highest first'));
      await tester.pumpAndSettle();
      expect(chip('Lowest first').selected, isFalse);
      expect(chip('Highest first').selected, isTrue);
      expect(tester.widget(cards.first).key, ValueKey('favorite-$priciest'));
      await tester.tap(find.text('Lowest first'));
      await tester.pumpAndSettle();
      expect(tester.widget(cards.first).key, ValueKey('favorite-$cheapest'));
    },
  );

  testWidgets('Favorite and Compare work in light grid and dark list layouts', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(950, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await openApp(tester);
    await tester.tap(find.text('Smartphones'));
    await tester.pumpAndSettle();
    final favorite = find.byKey(
      const ValueKey('favorite-apple-iphone-16-128gb'),
    );
    final comparison = find.byKey(const ValueKey('compare-$iphone'));
    await tester.ensureVisible(comparison);
    await tester.pumpAndSettle();
    await tester.tap(comparison);
    await tester.pumpAndSettle();
    expect((await store.read('planner'))['selected'], contains(iphone));
    await tester.ensureVisible(favorite);
    await tester.pumpAndSettle();
    await tester.tap(favorite);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: favorite, matching: find.text('Saved')),
      findsOneWidget,
    );
    expect((await store.read('planner'))['saved'], contains(iphone));
    await tester.tap(find.text('Saved').hitTestable().last);
    await tester.pumpAndSettle();
    expect(find.text('Favorites'), findsOneWidget);
    expect(find.text(catalog[iphone]!.title), findsOneWidget);
    await tester.tap(find.text('Discover'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Dark mode'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Light mode'), findsOneWidget);
    await tester.tap(find.byKey(const Key('catalog-layout')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(favorite);
    await tester.pumpAndSettle();
    await tester.tap(favorite);
    await tester.pumpAndSettle();
    expect((await store.read('planner'))['saved'], isEmpty);
    await tester.ensureVisible(comparison);
    await tester.pumpAndSettle();
    await tester.tap(comparison);
    await tester.pumpAndSettle();
    expect((await store.read('planner'))['selected'], isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'comparison priority puts the lightest model first and names it',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(950, 1100));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await openApp(
        tester,
        plan: {
          'selected': [iphone, samsung],
        },
      );
      final tab = find.ancestor(
        of: find.text('Compare'),
        matching: find.byType(NavigationDestination),
      );
      await tester.tap(tab);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('comparison-priority')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Weight').last);
      await tester.pumpAndSettle();
      expect(find.text('Lightest'), findsOneWidget);
      expect(find.text('${catalog[samsung]!.title} · 162 g'), findsOneWidget);
      final columns = tester.widget<DataTable>(find.byType(DataTable)).columns;
      expect(
        find.descendant(
          of: find.byWidget(columns[1].label),
          matching: find.text(catalog[samsung]!.title),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'best value updates the city and leads with the requested weight',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(950, 1100));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await openApp(tester);
      await tester.tap(find.text('Find best value'));
      await tester.pumpAndSettle();
      expect(find.text('Almaty · 4 models'), findsOneWidget);
      expect(find.text('Local dispatch only'), findsNothing);
      await tester.tap(find.byKey(const Key('value-city')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Shymkent').last);
      await tester.pumpAndSettle();
      expect(find.text('Shymkent · 4 models'), findsOneWidget);
      final localPicks = compareValue(
        products.where((model) => model.category == 'Smartphones'),
        city: 'Shymkent',
        spec: null,
      );
      for (final pick in localPicks) {
        expect(find.text(money(pick.deal.total!)), findsOneWidget);
      }

      final priority = find.byKey(const Key('value-priority'));
      await tester.tap(priority);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Weight').last);
      await tester.pumpAndSettle();
      final caption = find.text('Lightest');
      expect(caption, findsOneWidget);
      final leader = find.ancestor(
        of: caption,
        matching: find.byType(ListTile),
      );
      expect(
        find.descendant(
          of: leader,
          matching: find.text(catalog[samsung]!.title),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
