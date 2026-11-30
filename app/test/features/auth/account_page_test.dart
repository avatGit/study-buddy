import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studybuddy_app/features/auth/domain/auth_repository.dart';
import 'package:studybuddy_app/features/auth/domain/study_user.dart';
import 'package:studybuddy_app/features/auth/presentation/account_page.dart';
import 'package:studybuddy_app/features/auth/presentation/auth_cubit.dart';

void main() {
  testWidgets('shows account details and asks before logging out', (
    tester,
  ) async {
    const user = StudyUser(
      id: 'user-1',
      fullName: 'Nikie Diallo',
      email: 'nikie@example.test',
      role: 'USER',
      universityId: 'university-1',
    );
    const repository = _Repository(user);
    final cubit = AuthCubit(repository);
    await cubit.login(email: user.email, password: 'password123');

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: cubit,
          child: const Scaffold(body: AccountPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Mon compte'), findsOneWidget);
    expect(find.text('Nikie Diallo'), findsOneWidget);
    expect(find.text('nikie@example.test'), findsOneWidget);
    expect(find.byType(OutlinedButton), findsNWidgets(2));

    await tester.tap(find.byType(FilledButton).first);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(cubit.state.isAuthenticated, isTrue);
    await tester.tap(find.widgetWithText(TextButton, 'Annuler'));
    await tester.pumpAndSettle();
    expect(cubit.state.isAuthenticated, isTrue);

    await tester.tap(find.byType(FilledButton).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FilledButton).last);
    await tester.pumpAndSettle();
    expect(cubit.state.status.name, 'unauthenticated');
    await cubit.close();
  });
}

class _Repository implements AuthRepository {
  const _Repository(this.user);

  final StudyUser user;

  @override
  Future<StudyUser> login({
    required String email,
    required String password,
  }) async => user;

  @override
  Future<StudyUser?> restoreSession() async => user;

  @override
  Future<StudyUser> currentUser() async => user;

  @override
  Future<StudyUser> register({
    required String fullName,
    required String email,
    required String password,
    String? universityId,
  }) async => user;

  @override
  Future<void> logout() async {}

  @override
  Future<List<UniversityOption>> universities() async => const [
    UniversityOption(id: 'university-1', name: 'Université de test'),
  ];
}
