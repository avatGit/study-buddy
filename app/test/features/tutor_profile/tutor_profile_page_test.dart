import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studybuddy_app/features/tutor_profile/data/mock_tutor_profile_repository.dart';
import 'package:studybuddy_app/features/tutor_profile/domain/tutor_profile_repository.dart';
import 'package:studybuddy_app/features/tutor_profile/presentation/tutor_profile_cubit.dart';
import 'package:studybuddy_app/features/tutor_profile/presentation/tutor_profile_page.dart';

void main() {
  testWidgets('catalogue subjects are selected from a dropdown', (
    tester,
  ) async {
    final repository = MockTutorProfileRepository();
    final cubit = TutorProfileCubit(repository);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        ),
        home: Scaffold(
          body: BlocProvider.value(
            value: cubit,
            child: const TutorProfileEditorPage(displayName: 'Nikie'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final selector = find.byType(DropdownButtonFormField<String>);
    await tester.scrollUntilVisible(
      find.text('Catalogue des matières'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(selector, findsOneWidget);
    expect(find.text('Physique'), findsNothing);
    await tester.ensureVisible(selector);
    await tester.pumpAndSettle();
    await tester.tap(selector);
    await tester.pumpAndSettle();
    expect(find.text('Physique'), findsOneWidget);
    await tester.tap(find.text('Mathématiques').last);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('selected-subject-math')), findsOneWidget);
    expect(cubit.state.profile!.subjectIds, contains('math'));
    await cubit.close();
  });

  testWidgets('a failed custom subject save keeps the entry visible', (
    tester,
  ) async {
    final cubit = TutorProfileCubit(_FailingSubjectRepository());
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BlocProvider.value(
            value: cubit,
            child: const TutorProfileEditorPage(displayName: 'Nikie'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Autres'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Autres'));
    await tester.pumpAndSettle();
    final field = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.labelText == 'Autre matière',
    );
    await tester.enterText(field, 'Algorithmique avancée');
    await tester.tap(find.byTooltip('Ajouter la matière'));
    await tester.pumpAndSettle();

    expect(
      tester.widget<TextField>(field).controller!.text,
      'Algorithmique avancée',
    );
    expect(find.text('Échec réseau pendant l’enregistrement'), findsOneWidget);
    await cubit.close();
  });

  testWidgets('a custom subject is retained after a successful save', (
    tester,
  ) async {
    final cubit = TutorProfileCubit(MockTutorProfileRepository());
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BlocProvider.value(
            value: cubit,
            child: const TutorProfileEditorPage(displayName: 'Nikie'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Autres'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Autres'));
    await tester.pumpAndSettle();
    final field = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.labelText == 'Autre matière',
    );
    await tester.enterText(field, 'Algorithmique avancée');
    await tester.tap(find.byTooltip('Ajouter la matière'));
    await tester.pumpAndSettle();

    expect(
      cubit.state.profile!.customSubjects,
      contains('Algorithmique avancée'),
    );
    expect(find.text('Algorithmique avancée'), findsOneWidget);
    await cubit.close();
  });

  testWidgets(
    'draft shows missing publication requirements and saved study level',
    (tester) async {
      final cubit = TutorProfileCubit(MockTutorProfileRepository());
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
          ),
          home: Scaffold(
            body: BlocProvider.value(
              value: cubit,
              child: const TutorProfileEditorPage(displayName: 'Nikie'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Profil en brouillon'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Niveau d’étude'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Niveau d’étude'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Pour publier, il manque :'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Pour publier, il manque :'), findsOneWidget);
      expect(find.text('Demandes reçues'), findsNothing);
      await cubit.close();
    },
  );

  testWidgets('draft preview shows missing fields without publishing', (
    tester,
  ) async {
    final repository = MockTutorProfileRepository();
    final cubit = TutorProfileCubit(repository);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        ),
        home: Scaffold(
          body: BlocProvider.value(
            value: cubit,
            child: const TutorProfileEditorPage(displayName: 'Nikie'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final previewButton = find.widgetWithText(
      OutlinedButton,
      'Prévisualiser mon profil',
    );
    await tester.scrollUntilVisible(
      previewButton,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(previewButton);
    await tester.pumpAndSettle();

    expect(find.text('Preview'), findsOneWidget);
    expect(find.text('Aperçu privé · statut : brouillon'), findsOneWidget);
    expect(
      find.text('Brouillon incomplet · informations à compléter'),
      findsOneWidget,
    );
    expect(find.text('• Biographie'), findsOneWidget);
    expect(find.text('• Au moins une matière'), findsOneWidget);
    expect(
      find.text('• Au moins une disponibilité hebdomadaire'),
      findsOneWidget,
    );
    expect(find.text('Avis récents'), findsNothing);
    expect(find.text('Publier mon profil'), findsNothing);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    final persisted = await repository.myProfile(displayName: 'Nikie');
    expect(persisted.status, TutorProfileStatus.draft);
    expect(persisted.bio, isEmpty);
    await cubit.close();
  });

  testWidgets(
    'preview uses unsaved edits and returning preserves editor values',
    (tester) async {
      final repository = MockTutorProfileRepository();
      final cubit = TutorProfileCubit(repository);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
          ),
          home: Scaffold(
            body: BlocProvider.value(
              value: cubit,
              child: const TutorProfileEditorPage(displayName: 'Nikie'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final nameField = find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.labelText == 'Nom affiché',
      );
      final bioField = find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.labelText == 'Biographie',
      );
      await tester.enterText(nameField, 'Nom non enregistré');
      await tester.enterText(bioField, 'Biographie non enregistrée');
      final previewButton = find.widgetWithText(
        OutlinedButton,
        'Prévisualiser mon profil',
      );
      await tester.scrollUntilVisible(
        previewButton,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(previewButton);
      await tester.pumpAndSettle();
      expect(find.text('Nom non enregistré'), findsOneWidget);
      expect(find.text('Biographie non enregistrée'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView).first, const Offset(0, 12000));
      await tester.pumpAndSettle();
      expect(nameField, findsOneWidget);
      expect(bioField, findsOneWidget);
      expect(
        tester.widget<TextField>(nameField).controller!.text,
        'Nom non enregistré',
      );
      expect(
        tester.widget<TextField>(bioField).controller!.text,
        'Biographie non enregistrée',
      );
      final persisted = await repository.myProfile(displayName: 'Nikie');
      expect(persisted.displayName, 'Nikie');
      expect(persisted.bio, isEmpty);
      expect(persisted.status, TutorProfileStatus.draft);
      await cubit.close();
    },
  );

  testWidgets('suspended profile has no publish or hide action', (
    tester,
  ) async {
    final cubit = TutorProfileCubit(
      MockTutorProfileRepository(status: TutorProfileStatus.suspended),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        ),
        home: Scaffold(
          body: BlocProvider.value(
            value: cubit,
            child: const TutorProfileEditorPage(displayName: 'Nikie'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Profil suspendu par l’administration'), findsOneWidget);
    expect(find.text('Publier mon profil'), findsNothing);
    expect(find.text('Masquer mon profil'), findsNothing);
    await cubit.close();
  });
}

class _FailingSubjectRepository extends MockTutorProfileRepository {
  @override
  Future<OwnedTutorProfile> saveSubjects(
    List<String> subjectIds, {
    List<String> customSubjects = const [],
  }) async => throw StateError('Échec réseau pendant l’enregistrement');
}
