import 'package:anisere/features/bdix/application/bdix_providers.dart';
import 'package:anisere/features/bdix/presentation/bdix_screen.dart';
import 'package:anisere/features/media/presentation/home_screen.dart';
import 'package:anisere/features/media/presentation/search_screen.dart';
import 'package:anisere/features/torrent/presentation/torrents_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key});

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  int _index = 0;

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
    final BdixHealthNotifier notifier = ref.read(bdixHealthProvider.notifier);
    await notifier.refresh();
    if (!mounted) {
      return;
    }
    await notifier.warmUp();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: const <Widget>[HomeScreen(), SearchScreen(), BdixScreen(), TorrentsScreen()],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (int value) => setState(() => _index = value),
        destinations: const <NavigationDestination>[
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.search),
            selectedIcon: Icon(Icons.search),
            label: 'Search',
          ),
          NavigationDestination(
            icon: Icon(Icons.dns_outlined),
            selectedIcon: Icon(Icons.dns),
            label: 'BDIX',
          ),
          NavigationDestination(
            icon: Icon(Icons.downloading_outlined),
            selectedIcon: Icon(Icons.downloading),
            label: 'Torrents',
          ),
        ],
      ),
    );
  }
}
