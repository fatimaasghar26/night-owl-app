import 'package:flutter/material.dart';

import 'contacts_screen.dart';
import 'history_screen.dart';
import 'home_screen.dart';
import 'profile_screen.dart';
import 'walk_watcher.dart';

/// Bottom-navigation shell shown once the user is signed in and verified.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) => WalkWatcher(
        child: Scaffold(
          body: IndexedStack(
            index: _index,
            children: [
              HomeScreen(
                onOpenContacts: () => setState(() => _index = 2),
                onOpenHistory: () => setState(() => _index = 1),
              ),
              const HistoryScreen(),
              const ContactsScreen(),
              const ProfileScreen(),
            ],
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _index,
            onDestinationSelected: (i) => setState(() => _index = i),
            destinations: const [
              NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
              NavigationDestination(icon: Icon(Icons.history), label: 'History'),
              NavigationDestination(
                  icon: Icon(Icons.shield_outlined), selectedIcon: Icon(Icons.shield), label: 'Circle'),
              NavigationDestination(
                  icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Profile'),
            ],
          ),
        ),
      );
}
