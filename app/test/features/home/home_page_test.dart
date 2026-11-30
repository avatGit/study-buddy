import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studybuddy_app/core/theme/app_theme.dart';
import 'package:studybuddy_app/features/home/presentation/home_page.dart';
import 'package:studybuddy_app/features/tutor_profile/data/mock_tutor_profile_repository.dart';
import 'package:studybuddy_app/features/tutor_search/data/mock_tutor_search_repository.dart';
import 'package:studybuddy_app/features/tutor_search/domain/tutor.dart';
import 'package:studybuddy_app/features/tutor_search/domain/tutor_search_repository.dart';

void main() {
  testWidgets('renders learner home sections and reuses tutor cards', (
    tester,
  ) async {
    final router = _router(
      searchRepository: MockTutorSearchRepository(),
      profileRepository: MockTutorProfileRepository(hasProfile: false),
    );
    await tester.pumpWidget(
      MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    );
    await tester.pumpAndSettle();

    expect(find.text('Bonjour, Nikie'), findsOneWidget);
    expect(find.text('Mes prochaines séances'), findsOneWidget);
    expect(find.text('Voir mes rendez-vous'), findsOneWidget);
    expect(find.text('Tuteurs à découvrir'), findsOneWidget);
    expect(find.text('Mathématiques'), findsWidgets);
    await tester.scrollUntilVisible(
      find.text('Maya Lin'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Maya Lin'), findsOneWidget);
    expect(find.text('Niveau d’étude : Non renseigné'), findsWidgets);
    await tester.scrollUntilVisible(
      find.text('Devenir tuteur'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Devenir tuteur'), findsOneWidget);
    router.dispose();
  });

  testWidgets(
    'subject shortcut opens search with the selected subject filter',
    (tester) async {
      final router = _router(
        searchRepository: MockTutorSearchRepository(),
        profileRepository: MockTutorProfileRepository(),
      );
      await tester.pumpWidget(
        MaterialApp.router(theme: AppTheme.light, routerConfig: router),
      );
      await tester.pumpAndSettle();

      final mathChip = find.widgetWithText(ActionChip, 'Mathématiques').first;
      await tester.ensureVisible(mathChip);
      await tester.tap(mathChip);
      await tester.pumpAndSettle();

      expect(
        router.routeInformationProvider.value.uri.queryParameters['subjectId'],
        '670000000000000000000002',
      );
      router.dispose();
    },
  );

  testWidgets('upcoming sessions card opens the upcoming sessions view', (
    tester,
  ) async {
    final router = _router(
      searchRepository: MockTutorSearchRepository(),
      profileRepository: MockTutorProfileRepository(),
    );
    await tester.pumpWidget(
      MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Voir mes rendez-vous'));
    await tester.pumpAndSettle();

    expect(router.routeInformationProvider.value.uri.path, '/sessions');
    expect(
      router.routeInformationProvider.value.uri.queryParameters['view'],
      'upcoming',
    );
    router.dispose();
  });

  testWidgets('empty results show a tappable tutor discovery card', (
    tester,
  ) async {
    final router = _router(
      searchRepository: _EmptyHomeSearchRepository(),
      profileRepository: MockTutorProfileRepository(hasProfile: false),
    );
    await tester.pumpWidget(
      MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Aucune matière à afficher pour le moment.'),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('tutor-discovery-banner')),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byType(Image), findsWidgets);
    final bannerRect = tester.getRect(
      find.byKey(const ValueKey('tutor-discovery-banner')),
    );
    await tester.tapAt(Offset(bannerRect.center.dx, bannerRect.top + 40));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/search');
    router.dispose();
  });
}

GoRouter _router({
  required TutorSearchRepository searchRepository,
  required MockTutorProfileRepository profileRepository,
}) => GoRouter(
  initialLocation: '/home',
  routes: [
    GoRoute(
      path: '/home',
      builder: (context, state) => Scaffold(
        body: LearnerHomePage(
          fullName: 'Nikie',
          universityId: null,
          searchRepository: searchRepository,
          profileRepository: profileRepository,
        ),
      ),
    ),
    GoRoute(
      path: '/search',
      builder: (context, state) => Scaffold(
        body: Center(
          child: Text(
            'Recherche · ${state.uri.queryParameters['subjectId'] ?? 'tous'}',
          ),
        ),
      ),
    ),
    GoRoute(
      path: '/search/tutors/:id',
      builder: (context, state) => const Scaffold(body: Text('Profil tuteur')),
    ),
    GoRoute(
      path: '/profile',
      builder: (context, state) => const Scaffold(body: Text('Espace tuteur')),
    ),
    GoRoute(
      path: '/sessions',
      builder: (context, state) => const Text('Sessions'),
    ),
  ],
);

class _EmptyHomeSearchRepository implements TutorSearchRepository {
  @override
  Future<TutorPage> searchTutors({
    required int page,
    required TutorSearchFilters filters,
  }) async => const TutorPage(items: [], page: 1, limit: 20, total: 0);

  @override
  Future<List<SubjectOption>> subjects() async => const [];

  @override
  Future<List<UniversityOption>> universities() async => const [];

  @override
  Future<TutorProfile> tutorProfile(String id) async =>
      throw UnimplementedError();
}
