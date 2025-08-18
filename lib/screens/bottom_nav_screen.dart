import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'home_screen.dart';
import 'explore_effects_screen.dart';
import 'concierge_prompt_screen.dart';
import 'favorites_screen.dart';
import 'profile_screen.dart';
import 'recommended_screen.dart';

class BottomNavScreen extends StatefulWidget {
  const BottomNavScreen({super.key});

  @override
  State<BottomNavScreen> createState() => _BottomNavScreenState();
}

class _BottomNavScreenState extends State<BottomNavScreen> {
  int _currentIndex = 0;
  bool _hasNewConcierge = false;

  // Cache screens so they don't rebuild on every tab switch
  late final List<Widget> _screens = const [
    HomeScreen(),
    ExploreEffectsScreen(),
    ConciergePromptScreen(),
    FavoritesScreen(),
    ProfileScreen(),
    RecommendedScreen(),
  ];

  final List<String> _labels = const [
    'Home',
    'Explore',
    'Concierge',
    'Favorites',
    'Profile',
    'Recommended',
  ];

  final List<IconData> _icons = const [
    Icons.home,
    Icons.explore,
    Icons.question_answer,
    Icons.favorite,
    Icons.person,
    Icons.auto_awesome,
  ];

  @override
  void initState() {
    super.initState();
    _loadConciergeBadge();
  }

  Future<void> _loadConciergeBadge() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _hasNewConcierge = prefs.getBool('has_new_concierge') ?? false;
    });
  }

  Future<void> _clearConciergeBadge() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('has_new_concierge', false);
    setState(() => _hasNewConcierge = false);
  }

  Widget _navIcon(int i) {
    final icon = Icon(_icons[i]);
    // Concierge tab is index 2
    if (i != 2 || !_hasNewConcierge) return icon;

    // Tiny glow around the Concierge icon
    return Stack(
      alignment: Alignment.center,
      children: [
        // Soft animated glow
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.7, end: 1.0),
          duration: const Duration(seconds: 1),
          curve: Curves.easeInOut,
          builder: (context, val, child) {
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
        icon,
      ],
    );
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
          // If opening Concierge tab, clear the glow
          if (index == 2 && _hasNewConcierge) {
            await _clearConciergeBadge();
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
