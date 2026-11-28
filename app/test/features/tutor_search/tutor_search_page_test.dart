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
    expect(find.text('Choisir une matière'), findsOneWidget);
    await tester.tap(find.text('Filtres'));
    await tester.pumpAndSettle();
    expect(find.text('Note minimum'), findsOneWidget);
    expect(find.text('Disponibilité hebdomadaire'), findsOneWidget);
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
      find.text(
        'Les avis détaillés seront disponibles dans une prochaine étape.',
      ),
      250,
    );
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Les avis détaillés seront disponibles dans une prochaine étape.',
      ),
      findsOneWidget,
    );
    final requestButton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Demander une séance'),
    );
    expect(requestButton.onPressed, isNull);
  });
}
