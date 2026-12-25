import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../widgets/app_surface.dart';
import '../widgets/liquid_dock.dart';
import 'home_screen.dart';
import 'profile_screen.dart';
import 'quick_search.dart';
import 'statistics_screen.dart';

class NavigationShell extends StatefulWidget {
  const NavigationShell({super.key, this.ratingKey});
  final GlobalKey? ratingKey;
  @override
  State<NavigationShell> createState() => _NavigationShellState();
}

class _NavigationShellState extends State<NavigationShell> {
  final _calendarSwipes = CalendarSwipeTarget();
  late final _pages = [
    const StatisticsScreen(),
    HomeScreen(
      hasDock: true,
      onStats: () => _selectPage(0),
      ratingKey: widget.ratingKey,
      calendarSwipes: _calendarSwipes,
    ),
    const ProfileScreen(),
  ];
  final _pagesController = PageController(initialPage: 1);
  final _query = TextEditingController();
  int _currentIndex = 1;
  bool _compact = false, _searching = false;
  double _travel = 0;

  @override
  void dispose() {
    _pagesController.dispose();
    _query.dispose();
    super.dispose();
  }

  void _selectPage(int index) {
    if (_compact) setState(() => _compact = false);
    _travel = 0;
    if (MediaQuery.disableAnimationsOf(context)) {
      _pagesController.jumpToPage(index);
      return;
    }
    _pagesController.animateToPage(
      index,
      duration: const Duration(milliseconds: 330),
      curve: Curves.easeOutCubic,
    );
  }

  bool _scroll(ScrollUpdateNotification n) {
    if (_searching ||
        n.depth != 0 ||
        n.metrics.axis != Axis.vertical ||
        n.metrics.outOfRange) {
      return false;
    }
    final delta = n.scrollDelta ?? 0;
    if (delta.sign != _travel.sign) _travel = 0;
    _travel += delta;
    final atTop = n.metrics.extentBefore < 3;
    if (_compact && (atTop || _travel < -14)) {
      setState(() => _compact = false);
      _travel = 0;
    } else if (!_compact &&
        !atTop &&
        _travel > 22 &&
        n.metrics.extentBefore > 24) {
      setState(() => _compact = true);
      _travel = 0;
    }
    return false;
  }

  void _search(bool open) {
    if (open) {
      _query.clear();
    } else {
      FocusScope.of(context).unfocus();
    }
    setState(() {
      _searching = open;
      _compact = false;
      _travel = 0;
    });
  }

  void _onTabPointerDown(PointerDownEvent event) {
    if (_searching || _currentIndex != 1) return;
    if (_pagesController.position.shouldIgnorePointer) {
      _calendarSwipes.handlePointerDown(event);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: PopScope(
        canPop: !_searching,
        onPopInvokedWithResult: (popped, result) {
          if (!popped && _searching) _search(false);
        },
        child: WallpaperScaffold(
          body: SafeArea(
            bottom: false,
            child: Builder(
              builder: (context) {
                final media = MediaQuery.of(context);
                final bottom = media.padding.bottom + 8;
                final height = LiquidDock.extent(context);
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    Visibility(
                      visible: !_searching,
                      maintainState: true,
                      maintainAnimation: true,
                      maintainSize: true,
                      child: TickerMode(
                        enabled: !_searching,
                        child: MediaQuery(
                          data: media.copyWith(
                            padding: media.padding.copyWith(
                              bottom: bottom + height + 8,
                            ),
                          ),
                          child: AppSurface(
                            dockInset: bottom + (_compact ? 50 : height) + 4,
                            child: PageView(
                              key: const ValueKey('navigation-pages'),
                              controller: _pagesController,
                              onPageChanged: (index) => setState(() {
                                _currentIndex = index;
                                _compact = false;
                                _travel = 0;
                              }),
                              children: [
                                for (final page in _pages)
                                  NotificationListener<
                                    ScrollUpdateNotification
                                  >(onNotification: _scroll, child: page),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Above the tab viewport but below the dock. A translucent
                    // listener lets the page still handle every other gesture.
                    Listener(
                      behavior: HitTestBehavior.translucent,
                      onPointerDown: _onTabPointerDown,
                    ),
                    IgnorePointer(
                      ignoring: !_searching,
                      child: AnimatedSwitcher(
                        duration: Duration(milliseconds: reduced ? 0 : 210),
                        switchInCurve: Curves.easeOut,
                        child: _searching
                            ? QuickSearch(
                                controller: _query,
                                onClose: () => _search(false),
                              )
                            : null,
                      ),
                    ),
                    // Scroll-edge shading is independent of the clipped live glass.
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: IgnorePointer(
                        child: AnimatedContainer(
                          duration: Duration(milliseconds: reduced ? 0 : 280),
                          height:
                              bottom +
                              (_compact || _searching ? 72 : height + 5),
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Color(0x000F1014),
                                Color(0x160F1014),
                                Color(0x530F1014),
                                Color(0xFF0F1014),
                                Color(0xFF0F1014),
                              ],
                              stops: [0, .5, .78, .96, 1],
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: bottom,
                      left: _searching ? 16 : 14,
                      right: _searching ? 16 : 14,
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 465),
                          child: LiquidDock(
                            currentIndex: _currentIndex,
                            controller: _pagesController,
                            onSelected: _selectPage,
                            compact: _compact,
                            onSearch: () => _search(!_searching),
                            searching: _searching,
                            query: _query,
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
