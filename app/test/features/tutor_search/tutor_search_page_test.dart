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
    expect(find.text('Note minimum'), findsOneWidget);
    expect(find.text('Disponibilité hebdomadaire'), findsOneWidget);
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
    await tester.tap(find.byTooltip('Effacer la recherche'));
    await tester.pumpAndSettle();
    expect(find.text('Maya Lin'), findsOneWidget);
    expect(find.text('Marcus Vance'), findsOneWidget);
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
}
