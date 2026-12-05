import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;

import 'catalog/catalog_model.dart';
import 'catalog/catalog_view.dart';
import 'data/cat_api.dart';
import 'data/cat_repository.dart';
import 'discovery/discovery_model.dart';
import 'discovery/discovery_view.dart';
import 'ui/cat_photo.dart';

void main() => runApp(const MainApp());

class MainApp extends StatefulWidget {
  const MainApp({
    super.key,
    this.api,
    this.preparePhoto = prepareCatPhoto,
    this.imageFor = catImage,
  });

  final CatApi? api;
  final PreparePhoto preparePhoto;
  final CatImageBuilder imageFor;

  @override
  State<MainApp> createState() => _MainAppState();
}

class _MainAppState extends State<MainApp> {
  http.Client? _client;
  late final DiscoveryModel _discovery;
  late final CatalogModel _catalog;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.imageCache.maximumSize = 100;
    PaintingBinding.instance.imageCache.maximumSizeBytes = 80 * 1024 * 1024;
    final api = widget.api ?? CatApi(_client = http.Client());
    final repository = CatRepository(api);
    _discovery = DiscoveryModel(repository, widget.preparePhoto)..load();
    _catalog = CatalogModel(repository);
  }

  @override
  void dispose() {
    _discovery.dispose();
    _catalog.dispose();
    _client?.close();
    super.dispose();
  }

  ThemeData _theme(Brightness brightness) => ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFFB64F36),
      brightness: brightness,
    ),
  );

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Кототиндер',
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      themeMode: ThemeMode.system,
      home: Scaffold(
        appBar: AppBar(
          title: Text(_tab == 0 ? 'Кототиндер' : 'Породы'),
          actions: [
            if (_tab == 0)
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: ListenableBuilder(
                  listenable: _discovery,
                  builder: (context, _) => Semantics(
                    identifier: 'like_counter',
                    child: Chip(
                      avatar: const Icon(Icons.favorite_outline, size: 17),
                      label: Text(
                        'Лайки: ${_discovery.likes}',
                        key: const ValueKey('like_counter'),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        body: SafeArea(
          bottom: false,
          child: IndexedStack(
            index: _tab,
            children: [
              TickerMode(
                enabled: _tab == 0,
                child: DiscoveryView(
                  model: _discovery,
                  imageFor: widget.imageFor,
                ),
              ),
              TickerMode(
                enabled: _tab == 1,
                child: CatalogView(model: _catalog, imageFor: widget.imageFor),
              ),
            ],
          ),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (index) {
            setState(() => _tab = index);
            if (index == 1) _catalog.load();
          },
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.pets_outlined),
              label: 'Коты',
            ),
            NavigationDestination(
              icon: Semantics(
                identifier: 'breeds_tab',
                child: const Icon(Icons.list_alt, key: ValueKey('breeds_tab')),
              ),
              label: 'Породы',
            ),
          ],
        ),
      ),
    );
  }
}
