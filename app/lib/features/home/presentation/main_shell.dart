import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/coming_soon_view.dart';

class MainShell extends StatelessWidget {
  const MainShell({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  static const _destinations = [
    NavigationDestination(
      icon: Icon(Icons.home_outlined),
      selectedIcon: Icon(Icons.home),
      label: 'Accueil',
    ),
    NavigationDestination(icon: Icon(Icons.search), label: 'Rechercher'),
    NavigationDestination(
      icon: Icon(Icons.event_note_outlined),
      selectedIcon: Icon(Icons.event_note),
      label: 'Mes séances',
    ),
    NavigationDestination(
      icon: Icon(Icons.person_outline),
      selectedIcon: Icon(Icons.person),
      label: 'Profil',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    final profileOpen = location.startsWith('/search/tutors/');
    final title = switch (navigationShell.currentIndex) {
      1 => profileOpen ? 'Profil du tuteur' : 'Rechercher un tuteur',
      2 => 'Mes séances',
      3 => 'Profil',
      _ => 'StudyBuddy',
    };
    return Scaffold(
      appBar: AppBar(
        leading: profileOpen
            ? IconButton(
                tooltip: 'Retour à la recherche',
                onPressed: context.pop,
                icon: const Icon(Icons.arrow_back),
              )
            : null,
        title: Text(title),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            onPressed: () => context.push('/notifications'),
            icon: const Icon(Icons.notifications_none),
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
      ),
      body: ResponsiveContent(child: navigationShell),
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigationShell.currentIndex,
        destinations: _destinations,
        onDestinationSelected: (index) => navigationShell.goBranch(
          index,
          initialLocation: index == navigationShell.currentIndex,
        ),
      ),
    );
  }
}

class SessionsPlaceholder extends StatelessWidget {
  const SessionsPlaceholder({super.key});

  @override
  Widget build(BuildContext context) => ComingSoonView(
    icon: Icons.event_note_outlined,
    message: 'Les demandes, séances et litiges arrivent en V2.',
    onBack: () => context.go('/home'),
  );
}
