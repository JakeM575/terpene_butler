// lib/screens/bottom_nav_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'home_screen.dart';
import 'explore_effects_screen.dart';
import 'concierge_prompt_screen.dart';
import 'favorites_screen.dart';
import 'profile_screen.dart';
import 'recommended_screen.dart';
import 'terpene_catalog_screen.dart';

class BottomNavScreen extends StatefulWidget {
  const BottomNavScreen({super.key});

  // 👉 Programmatic switcher to the Profile tab (index 4)
  static const int profileTabIndex = 4;
  static void goToProfile(BuildContext context) {
    final state = context.findAncestorStateOfType<_BottomNavScreenState>();
    state?.setState(() => state._currentIndex = profileTabIndex);
  }

  @override
  State<BottomNavScreen> createState() => _BottomNavScreenState();
}

class _BottomNavScreenState extends State<BottomNavScreen> {
  static const int _conciergeIndex = 2;
  static const int _catalogIndex = 6;

  static const _kConciergeBadgeKey = 'has_new_concierge';
  static const _kCatalogBadgeKey = 'has_new_catalog';

  int _currentIndex = 0;
  bool _hasNewConcierge = false;
  bool _hasNewCatalog = false;

  _BottomNavScreenState() {
    assert(
      _screens.length == _labels.length && _labels.length == _icons.length,
      'BottomNav: screens/labels/icons lengths must match',
    );
  }

  // Cache screens so they don't rebuild on every tab switch
  late final List<Widget> _screens = [
    const HomeScreen(),
    const ExploreEffectsScreen(),
    const ConciergePromptScreen(), // index 2
    const FavoritesScreen(),
    const ProfileScreen(),
    const RecommendedScreen(),
    TerpeneCatalogScreen(), // index 6 (not const)
  ];

  final List<String> _labels = const [
    'Home',
    'Explore',
    'Concierge',
    'Favorites',
    'Profile',
    'Recommended',
    'Catalog',
  ];

  final List<IconData> _icons = const [
    Icons.home,
    Icons.explore,
    Icons.question_answer,
    Icons.favorite,
    Icons.person,
    Icons.auto_awesome,
    Icons.local_florist_outlined,
  ];

  @override
  void initState() {
    super.initState();
    _loadConciergeBadge();
    _loadCatalogBadge();
  }

  Future<void> _loadConciergeBadge() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() => _hasNewConcierge = prefs.getBool(_kConciergeBadgeKey) ?? false);
  }

  Future<void> _clearConciergeBadge() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kConciergeBadgeKey, false);
    if (mounted) setState(() => _hasNewConcierge = false);
  }

  Future<void> _loadCatalogBadge() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() => _hasNewCatalog = prefs.getBool(_kCatalogBadgeKey) ?? false);
  }

  Future<void> _setCatalogBadge(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kCatalogBadgeKey, value);
    if (mounted) setState(() => _hasNewCatalog = value);
  }

  Future<void> _clearCatalogBadge() async => _setCatalogBadge(false);

  Widget _glow(Widget child) {
    return Stack(
      alignment: Alignment.center,
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.7, end: 1.0),
          duration: const Duration(seconds: 1),
          curve: Curves.easeInOut,
          builder: (_, val, __) {
            return Container(
              width: 34 * val,
              height: 34 * val,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFC5A253).withOpacity(0.55),
                    blurRadius: 12 * val,
                    spreadRadius: 2 * val,
                  ),
                ],
              ),
            );
          },
        ),
        child,
      ],
    );
  }

  Widget _navIcon(int i) {
    final icon = Icon(_icons[i]);

    if (i == _conciergeIndex && _hasNewConcierge) return _glow(icon);
    if (i == _catalogIndex && _hasNewCatalog) return _glow(icon);

    return icon;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: IndexedStack(
        index: _currentIndex,
        children: _screens,
      ),
      bottomNavigationBar: BottomNavigationBar(
        backgroundColor: Colors.grey.shade900,
        currentIndex: _currentIndex,
        selectedItemColor: const Color(0xFFC5A253),
        unselectedItemColor: Colors.white54,
        type: BottomNavigationBarType.fixed,
        onTap: (index) async {
          HapticFeedback.selectionClick();

          if (index == _conciergeIndex && _hasNewConcierge) {
            await _clearConciergeBadge();
          }
          if (index == _catalogIndex && _hasNewCatalog) {
            await _clearCatalogBadge();
          }

          setState(() => _currentIndex = index);
        },
        items: List.generate(_labels.length, (i) {
          return BottomNavigationBarItem(
            icon: _navIcon(i),
            label: _labels[i],
          );
        }),
      ),
    );
  }
}
