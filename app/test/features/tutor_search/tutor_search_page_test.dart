import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studybuddy_app/features/tutor_search/data/mock_tutor_search_repository.dart';
import 'package:studybuddy_app/features/tutor_search/presentation/tutor_profile_page.dart';
import 'package:studybuddy_app/features/tutor_search/presentation/tutor_search_cubit.dart';
import 'package:studybuddy_app/features/tutor_search/presentation/tutor_search_page.dart';

void main() {
  testWidgets('shows tutor results and opens the documented filter controls', (
    tester,
  ) async {
    final repository = MockTutorSearchRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider(
          create: (_) => TutorSearchCubit(repository),
          child: const Scaffold(body: TutorSearchPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Maya Lin'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    await tester.tap(find.text('Filtres'));
    await tester.pumpAndSettle();
    expect(find.text('Note minimale'), findsOneWidget);
    expect(find.text('Disponibilité hebdomadaire'), findsOneWidget);
    expect(find.text('Tous'), findsOneWidget);
  });

  testWidgets('search field filters locally and can be cleared', (
    tester,
  ) async {
    final repository = MockTutorSearchRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider(
          create: (_) => TutorSearchCubit(repository),
          child: const Scaffold(body: TutorSearchPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final searchField = find.byType(TextField);
    expect(searchField, findsOneWidget);
    await tester.enterText(searchField, 'maya');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();

    expect(find.text('Maya Lin'), findsOneWidget);
    expect(find.text('Marcus Vance'), findsNothing);
    expect(
      find.text('1 tuteur trouvé parmi les profils chargés'),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Effacer la recherche'));
    await tester.pumpAndSettle();
    expect(find.text('Maya Lin'), findsOneWidget);
    expect(find.text('Marcus Vance'), findsOneWidget);

    await tester.enterText(searchField, 'introuvable');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(
      find.text('Aucun tuteur pour cette recherche parmi les profils chargés.'),
      findsOneWidget,
    );
  });

  testWidgets('rating and weekly availability filters change tutor results', (
    tester,
  ) async {
    final cubit = TutorSearchCubit(MockTutorSearchRepository());
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: cubit,
          child: const Scaffold(body: TutorSearchPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Filtres'));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(DropdownButtonFormField<double?>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('4,0 et plus').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<int?>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vendredi').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Appliquer les filtres'));
    await tester.pumpAndSettle();

    expect(cubit.state.filters.minRating, 4.0);
    expect(cubit.state.filters.dayOfWeek, 5);
    expect(cubit.state.total, 1);
    expect(find.text('Maya Lin'), findsOneWidget);
    expect(find.text('Marcus Vance'), findsNothing);
    await cubit.close();
  });

  testWidgets('shows the tutor biography, subject and weekly availability', (
    tester,
  ) async {
    final repository = MockTutorSearchRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider(
          create: (_) => TutorProfileCubit(repository),
          child: const Scaffold(
            body: TutorProfilePage(tutorId: '670000000000000000000021'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Maya Lin'), findsOneWidget);
    expect(find.text('À propos'), findsOneWidget);
    expect(find.text('Algèbre linéaire'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Jeudi'), 180);
    expect(find.text('Jeudi'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.widgetWithText(FilledButton, 'Demander une séance'),
      250,
    );
    await tester.pumpAndSettle();
    expect(
      find.widgetWithText(FilledButton, 'Demander une séance'),
      findsOneWidget,
    );
    final requestButton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Demander une séance'),
    );
    expect(requestButton.onPressed, isNull);
  });

  testWidgets('active filters expose a reset button on the results page', (
    tester,
  ) async {
    final cubit = TutorSearchCubit(MockTutorSearchRepository());
    await cubit.load();
    await cubit.updateFilters(
      cubit.state.filters.copyWith(subjectId: cubit.state.subjects.first.id),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: cubit,
          child: const Scaffold(body: TutorSearchPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final resetButton = find.text('Réinitialiser les filtres').first;
    await tester.ensureVisible(resetButton);
    expect(resetButton, findsOneWidget);
    await tester.tap(resetButton);
    await tester.pumpAndSettle();
    expect(cubit.state.filters.hasActiveFilters, isFalse);
    await cubit.close();
  });

  testWidgets('filter panel scrolls on a small screen with enlarged text', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(360, 640)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider(
          create: (_) => TutorSearchCubit(MockTutorSearchRepository()),
          child: const Scaffold(body: TutorSearchPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Filtres'));
    await tester.pumpAndSettle();

    expect(find.text('Note minimale'), findsOneWidget);
    expect(tester.takeException(), isNull);
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
