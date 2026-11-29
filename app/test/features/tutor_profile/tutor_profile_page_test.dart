import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studybuddy_app/features/tutor_profile/data/mock_tutor_profile_repository.dart';
import 'package:studybuddy_app/features/tutor_profile/domain/tutor_profile_repository.dart';
import 'package:studybuddy_app/features/tutor_profile/presentation/tutor_profile_cubit.dart';
import 'package:studybuddy_app/features/tutor_profile/presentation/tutor_profile_page.dart';

void main() {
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
