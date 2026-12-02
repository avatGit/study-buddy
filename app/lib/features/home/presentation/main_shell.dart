import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/coming_soon_view.dart';

class MainShell extends StatelessWidget {
  const MainShell({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final compact = screenWidth < 400;
    final veryNarrow = screenWidth < 340;
    final destinations = [
      NavigationDestination(
        icon: const Icon(Icons.home_outlined),
        selectedIcon: const Icon(Icons.home),
        label: veryNarrow ? 'Acc…' : 'Accueil',
      ),
      NavigationDestination(
        icon: const Icon(Icons.search),
        label: compact ? 'Rech…' : 'Rechercher',
      ),
      NavigationDestination(
        icon: const Icon(Icons.event_note_outlined),
        selectedIcon: const Icon(Icons.event_note),
        label: veryNarrow
            ? 'Séanc…'
            : compact
            ? 'Séances'
            : 'Mes séances',
      ),
      NavigationDestination(
        icon: const Icon(Icons.person_outline),
        selectedIcon: const Icon(Icons.person),
        label: veryNarrow ? 'Prof…' : 'Profil',
      ),
    ];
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
        labelBehavior: compact
            ? NavigationDestinationLabelBehavior.onlyShowSelected
            : NavigationDestinationLabelBehavior.alwaysShow,
        destinations: destinations,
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
