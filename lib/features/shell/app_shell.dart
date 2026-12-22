import 'package:flutter/material.dart';

import '../../state/app_scope.dart';
import '../discover/discover_screen.dart';
import '../fridge/fridge_screen.dart';
import '../prep/prep_screen.dart';
import '../shop/shop_screen.dart';
import '../week/week_screen.dart';

class AppShell extends StatelessWidget {
  const AppShell({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    const screens = [
      DiscoverScreen(),
      WeekScreen(),
      PrepScreen(),
      ShopScreen(),
      FridgeScreen(),
    ];
    return Scaffold(
      body: IndexedStack(index: controller.selectedTab, children: screens),
      bottomNavigationBar: NavigationBar(
        selectedIndex: controller.selectedTab,
        onDestinationSelected: controller.setTab,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.explore_outlined),
            selectedIcon: Icon(Icons.explore_rounded),
            label: 'Discover',
            tooltip: 'Discover recipes',
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_today_outlined),
            selectedIcon: Icon(Icons.calendar_month_rounded),
            label: 'Week',
            tooltip: 'Week planner',
          ),
          NavigationDestination(
            icon: Icon(Icons.restaurant_menu_outlined),
            selectedIcon: Icon(Icons.restaurant_menu_rounded),
            label: 'Prep',
            tooltip: 'Prep workspace',
          ),
          NavigationDestination(
            icon: Icon(Icons.shopping_basket_outlined),
            selectedIcon: Icon(Icons.shopping_basket_rounded),
            label: 'Shop',
            tooltip: 'Shopping list',
          ),
          NavigationDestination(
            icon: Icon(Icons.kitchen_outlined),
            selectedIcon: Icon(Icons.kitchen_rounded),
            label: 'Fridge',
            tooltip: 'Fridge and leftovers',
          ),
        ],
      ),
    );
  }
}
