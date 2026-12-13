import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_colors.dart';
import '../widgets/peak_bottom_navigation.dart';
import 'home_screen.dart';
import 'profile_screen.dart';
import 'statistics_screen.dart';
import '../store.dart';

class NavigationShell extends StatefulWidget {
  const NavigationShell({super.key});

  @override
  State<NavigationShell> createState() => _NavigationShellState();
}

class _NavigationShellState extends State<NavigationShell> {
  late final _pages = [
    const StatisticsScreen(),
    HomeScreen(onStats: () => _selectPage(0)),
    const ProfileScreen(),
  ];
  static const _pageTransitionDuration = Duration(milliseconds: 320);

  late final PageController _pageController = PageController(initialPage: 1);
  int _currentIndex = 1;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _selectPage(int index) {
    if (index == _currentIndex) return;

    setState(() => _currentIndex = index);
    _pageController.animateToPage(
      index,
      duration: _pageTransitionDuration,
      curve: Curves.easeInOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (_, _) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: AppColors.navigationBackground,
          statusBarIconBrightness: Brightness.light,
          systemNavigationBarColor: AppColors.navigationBackground,
          systemNavigationBarIconBrightness: Brightness.light,
        ),
        child: Scaffold(
          backgroundColor: AppColors.navigationBackground,
          body: SafeArea(
            child: PageView(
              controller: _pageController,
              physics: const PageScrollPhysics(),
              onPageChanged: (index) {
                if (index != _currentIndex) {
                  setState(() => _currentIndex = index);
                }
              },
              children: _pages,
            ),
          ),
          bottomNavigationBar: SafeArea(
            top: false,
            child: SizedBox(
              height: (98 - MediaQuery.paddingOf(context).bottom).clamp(
                64.0,
                98.0,
              ),
              child: PeakBottomNavigation(
                currentIndex: _currentIndex,
                onSelected: _selectPage,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
