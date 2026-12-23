import 'package:flutter/material.dart';

import '../../core/favorites.dart';
import '../../core/settings.dart';
import '../diwans/diwan_list_screen.dart';
import '../favorites/favorites_screen.dart';
import '../home/home_screen.dart';
import '../search/search_screen.dart';

/// Root 4-tab navigation shell: Home, Diwans, Search, Favorites.
class MainShell extends StatefulWidget {
  const MainShell({super.key, this.initialIndex = 0});

  final int initialIndex;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  late int _index = widget.initialIndex;

  void _selectTab(int index) {
    setState(() => _index = index);
  }

  @override
  Widget build(BuildContext context) {
    final strings = SettingsScope.of(context).strings;
    final favCount = FavoritesScope.of(context).count;

    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          HomeScreen(onOpenDiwans: () => _selectTab(1)),
          const DiwanListScreen(),
          const SearchScreen(),
          FavoritesScreen(onBrowseDiwans: () => _selectTab(1)),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _selectTab,
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.home_outlined),
            selectedIcon: const Icon(Icons.home),
            label: strings.t('nav.home'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.menu_book_outlined),
            selectedIcon: const Icon(Icons.menu_book),
            label: strings.t('menu.diwans'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.search_outlined),
            selectedIcon: const Icon(Icons.search),
            label: strings.t('menu.search'),
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: favCount > 0,
              label: Text('$favCount'),
              child: const Icon(Icons.favorite_border),
            ),
            selectedIcon: Badge(
              isLabelVisible: favCount > 0,
              label: Text('$favCount'),
              child: const Icon(Icons.favorite),
            ),
            label: strings.t('menu.favorites'),
          ),
        ],
      ),
    );
  }
}
