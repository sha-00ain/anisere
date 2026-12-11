import 'package:anisere/features/bdix/application/bdix_providers.dart';
import 'package:anisere/features/bdix/presentation/bdix_screen.dart';
import 'package:anisere/core/theme/app_theme.dart';
import 'package:anisere/features/live_tv/data/live_tv_controller.dart';
import 'package:anisere/features/live_tv/live_tv_screen.dart';
import 'package:anisere/features/media/presentation/drama_screen.dart';
import 'package:anisere/features/media/presentation/home_screen.dart';
import 'package:anisere/features/media/presentation/search_screen.dart';
import 'package:anisere/features/personalization/presentation/library_screen.dart';
import 'package:anisere/features/settings/presentation/settings_screen.dart';
import 'package:anisere/features/torrent/presentation/torrents_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key});

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  /// From this width on the navigation is a side rail instead of a bottom bar.
  static const double _wideBreakpoint = 900;

  int _index = 0;
  bool _railExtended = false;

  /// Tabs that were opened at least once. A tab is built when it is first opened, not at
  /// start-up, so the app starts faster and uses less memory.
  final Set<int> _opened = <int>{0};

  @override
  void initState() {
    super.initState();
    // Check the BDIX servers in the background once the first frame is shown.
    WidgetsBinding.instance.addPostFrameCallback((Duration timeStamp) {
      if (mounted) {
        _startBdix();
      }
    });
  }

  /// Checks which BDIX servers are up, then pre-loads their folder listings.
  Future<void> _startBdix() async {
    // Live TV: download the playlists and check the channels in the background.
    // It waits a little so that opening the app is not slowed down by hundreds of checks.
    if (ref.read(liveTvAutoStartProvider)) {
      Future<void>.delayed(const Duration(seconds: 30), () {
        if (mounted) {
          ref.read(liveTvControllerProvider);
        }
      });
    }
    final BdixHealthNotifier notifier = ref.read(bdixHealthProvider.notifier);
    await notifier.refresh();
    if (!mounted) {
      return;
    }
    await notifier.warmUp();
  }

  Widget _tab(int index, Widget screen) {
    return _opened.contains(index) ? screen : const SizedBox.shrink();
  }

  void _select(int value) {
    setState(() {
      _index = value;
      _opened.add(value);
    });
  }

  Widget _body(int index) {
    return IndexedStack(
      index: index,
      children: <Widget>[
        _tab(0, const HomeScreen()),
        _tab(1, const SearchScreen()),
        _tab(2, const DramaScreen()),
        _tab(3, const LiveTvScreen()),
        _tab(4, const LibraryScreen()),
        _tab(5, const BdixScreen()),
        _tab(6, const TorrentsScreen()),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // Wide windows (Windows, tablets, landscape) get a side bar; phones get a bottom bar.
    final bool wide = MediaQuery.sizeOf(context).width >= _wideBreakpoint;
    if (wide) {
      return Scaffold(
        body: Row(
          children: <Widget>[
            _Sidebar(
              selected: _index,
              extended: _railExtended,
              onSelect: _select,
              onToggle: () => setState(() => _railExtended = !_railExtended),
              onSettings: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (BuildContext routeContext) => const SettingsScreen()),
              ),
            ),
            Expanded(child: _body(_index)),
          ],
        ),
      );
    }
    // The phone bar has the five main tabs; BDIX, torrents and settings are in Home's top bar.
    final int barIndex = _index < _phoneTabCount ? _index : 0;
    return Scaffold(
      body: _body(barIndex),
      bottomNavigationBar: NavigationBar(
        selectedIndex: barIndex,
        onDestinationSelected: _select,
        destinations: <NavigationDestination>[
          for (final _Tab tab in _tabs.take(_phoneTabCount))
            NavigationDestination(
              icon: Icon(tab.icon),
              selectedIcon: Icon(tab.selectedIcon),
              label: tab.label,
            ),
        ],
      ),
    );
  }
}

class _Tab {
  const _Tab(this.label, this.icon, this.selectedIcon);

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

const int _phoneTabCount = 5;

const List<_Tab> _tabs = <_Tab>[
  _Tab('Home', Icons.home_outlined, Icons.home_rounded),
  _Tab('Search', Icons.search_rounded, Icons.search_rounded),
  _Tab('Drama', Icons.theaters_outlined, Icons.theaters_rounded),
  _Tab('Live TV', Icons.live_tv_outlined, Icons.live_tv_rounded),
  _Tab('Library', Icons.video_library_outlined, Icons.video_library_rounded),
  _Tab('BDIX', Icons.dns_outlined, Icons.dns_rounded),
  _Tab('Torrents', Icons.downloading_outlined, Icons.downloading_rounded),
];

/// The side bar of wide windows: logo on top, the tabs, then settings and a collapse button at
/// the bottom. It fills the full height and shrinks to icons only.
class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.selected,
    required this.extended,
    required this.onSelect,
    required this.onToggle,
    required this.onSettings,
  });

  final int selected;
  final bool extended;
  final ValueChanged<int> onSelect;
  final VoidCallback onToggle;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      width: extended ? 220 : 76,
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(right: BorderSide(color: AppColors.outline)),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  mainAxisAlignment: extended ? MainAxisAlignment.start : MainAxisAlignment.center,
                  children: <Widget>[
                    const Icon(Icons.play_circle_fill_rounded, color: AppColors.accent, size: 30),
                    if (extended) ...<Widget>[
                      const SizedBox(width: 10),
                      const Text(
                        'AniSere',
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, letterSpacing: -0.3),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 18),
              for (int i = 0; i < _tabs.length; i++)
                _SideItem(
                  icon: i == selected ? _tabs[i].selectedIcon : _tabs[i].icon,
                  label: _tabs[i].label,
                  active: i == selected,
                  extended: extended,
                  onTap: () => onSelect(i),
                ),
              const Spacer(),
              const Divider(height: 24),
              _SideItem(
                icon: Icons.settings_outlined,
                label: 'Settings',
                active: false,
                extended: extended,
                onTap: onSettings,
              ),
              _SideItem(
                icon: extended ? Icons.chevron_left_rounded : Icons.chevron_right_rounded,
                label: 'Collapse',
                active: false,
                extended: extended,
                onTap: onToggle,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SideItem extends StatelessWidget {
  const _SideItem({
    required this.icon,
    required this.label,
    required this.active,
    required this.extended,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final bool extended;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color color = active ? AppColors.textPrimary : AppColors.textSecondary;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Tooltip(
        message: extended ? '' : label,
        child: Material(
          color: active ? AppColors.accent.withValues(alpha: 0.16) : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                mainAxisAlignment: extended ? MainAxisAlignment.start : MainAxisAlignment.center,
                children: <Widget>[
                  Icon(icon, size: 22, color: active ? AppColors.accent : color),
                  if (extended) ...<Widget>[
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: color,
                          fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
