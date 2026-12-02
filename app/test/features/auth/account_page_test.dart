import 'dart:async';
import 'dart:convert';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studybuddy_app/core/errors/app_failure.dart';
import 'package:studybuddy_app/core/router/app_router.dart' show authRedirect;
import 'package:studybuddy_app/features/auth/domain/auth_repository.dart';
import 'package:studybuddy_app/features/auth/domain/study_user.dart';
import 'package:studybuddy_app/features/auth/presentation/account_page.dart';
import 'package:studybuddy_app/features/auth/presentation/auth_cubit.dart';
import 'package:studybuddy_app/features/auth/presentation/auth_state.dart';
import 'package:studybuddy_app/features/auth/presentation/manage_account_page.dart';
import 'package:studybuddy_app/features/auth/presentation/password_security_page.dart';

void main() {
  const user = StudyUser(
    id: 'user-1',
    fullName: 'Nikie Diallo',
    email: 'nikie@example.test',
    role: 'USER',
    universityId: 'university-1',
  );

  testWidgets('profile landing shows identity and destinations, no forms', (
    tester,
  ) async {
    final cubit = await _loggedInCubit(user);
    await _openProfile(tester, cubit);

    expect(find.text(user.fullName!), findsOneWidget);
    expect(find.text(user.email), findsOneWidget);
    expect(find.text('ND'), findsOneWidget);
    expect(find.text('Compte'), findsOneWidget);
    expect(find.text('Gérer le compte'), findsOneWidget);
    expect(find.text('Mot de passe et sécurité'), findsOneWidget);
    expect(find.text('Notifications'), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);

    await tester.tap(find.text('Gérer le compte'));
    await tester.pumpAndSettle();
    expect(find.byType(ManageAccountPage), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mot de passe et sécurité'));
    await tester.pumpAndSettle();
    expect(find.byType(PasswordSecurityPage), findsOneWidget);
    await cubit.close();
  });

  testWidgets('notification and tutor rows open their destinations', (
    tester,
  ) async {
    final cubit = await _loggedInCubit(user);
    await _openProfile(tester, cubit);
    await tester.tap(find.text('Notifications'));
    await tester.pumpAndSettle();
    expect(find.text('Notifications screen'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mon espace tuteur'));
    await tester.pumpAndSettle();
    expect(find.text('Tutor screen'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(AccountPage), findsOneWidget);
    await cubit.close();
  });

  testWidgets('logout still asks for confirmation', (tester) async {
    final cubit = await _loggedInCubit(user);
    await _openProfile(tester, cubit);
    await tester.tap(find.text('Se déconnecter'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(cubit.state.isAuthenticated, isTrue);
    await tester.tap(find.text('Se déconnecter'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Se déconnecter'));
    await tester.pumpAndSettle();
    expect(cubit.state.status, AuthStatus.unauthenticated);
    await cubit.close();
  });

  testWidgets(
    'avatar picker previews selection, shows progress, and refreshes user',
    (tester) async {
      final repository = _Repository(user)
        ..pendingAvatarUpload = Completer<StudyUser>();
      final cubit = await _loggedInCubit(user, repository: repository);
      await _openProfile(tester, cubit, selectAvatar: _selectedAvatar);
      await tester.tap(find.text('Gérer le compte'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choisir une photo'));
      await tester.pumpAndSettle();
      expect(find.text('Envoyer la photo'), findsOneWidget);
      await tester.tap(find.text('Envoyer la photo'));
      await tester.pump();
      expect(find.textContaining('Envoi de la photo…'), findsOneWidget);
      expect(cubit.state.avatarUploadProgress, 0.5);
      expect(repository.avatarUploadCount, 1);
      repository.pendingAvatarUpload!.complete(
        StudyUser(
          id: user.id,
          fullName: user.fullName,
          email: user.email,
          role: user.role,
          universityId: user.universityId,
          avatarUrl: 'https://example.test/avatar.webp',
        ),
      );
      await tester.pumpAndSettle();
      expect(cubit.state.user?.avatarUrl, 'https://example.test/avatar.webp');
      expect(find.text('Supprimer la photo'), findsOneWidget);
      await cubit.close();
    },
  );

  testWidgets('avatar upload errors keep selection available for retry', (
    tester,
  ) async {
    final repository = _Repository(user)..failAvatarUpload = true;
    final cubit = await _loggedInCubit(user, repository: repository);
    await _openProfile(tester, cubit, selectAvatar: _selectedAvatar);
    await tester.tap(find.text('Gérer le compte'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choisir une photo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Envoyer la photo'));
    await tester.pumpAndSettle();
    expect(find.text('La photo n’a pas pu être envoyée.'), findsOneWidget);
    expect(find.text('Réessayer l’envoi'), findsOneWidget);
    repository.failAvatarUpload = false;
    await tester.tap(find.text('Réessayer l’envoi'));
    await tester.pumpAndSettle();
    expect(cubit.state.user?.avatarUrl, 'https://example.test/avatar.webp');
    await cubit.close();
  });

  testWidgets('avatar removal requires confirmation and updates user', (
    tester,
  ) async {
    const userWithAvatar = StudyUser(
      id: 'user-1',
      fullName: 'Nikie Diallo',
      email: 'nikie@example.test',
      role: 'USER',
      universityId: 'university-1',
      avatarUrl: 'https://example.test/avatar.webp',
    );
    final repository = _Repository(userWithAvatar);
    final cubit = await _loggedInCubit(userWithAvatar, repository: repository);
    await _openProfile(tester, cubit, selectAvatar: _selectedAvatar);
    await tester.tap(find.text('Gérer le compte'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Supprimer la photo'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(repository.avatarRemoveCount, 0);
    await tester.tap(find.text('Supprimer').last);
    await tester.pumpAndSettle();
    expect(repository.avatarRemoveCount, 1);
    expect(cubit.state.user?.avatarUrl, isNull);
    await cubit.close();
  });

  testWidgets(
    'account email is read-only, name edits save, and back returns to Profile',
    (tester) async {
      final repository = _Repository(user);
      final cubit = await _loggedInCubit(user, repository: repository);
      await _openProfile(tester, cubit);
      await tester.tap(find.text('Gérer le compte'));
      await tester.pumpAndSettle();

      expect(
        find.text('L’adresse e-mail ne peut pas être modifiée.'),
        findsOneWidget,
      );
      final emailField = find.byKey(const Key('account-email-read-only'));
      expect(
        tester
            .widget<TextField>(
              find.descendant(of: emailField, matching: find.byType(TextField)),
            )
            .readOnly,
        isTrue,
      );
      expect(tester.widget<TextFormField>(emailField).initialValue, user.email);

      await tester.enterText(find.byKey(const Key('account-full-name')), '   ');
      await tester.tap(find.text('Enregistrer mon nom'));
      await tester.pumpAndSettle();
      expect(find.text('Ce champ est obligatoire.'), findsOneWidget);
      expect(repository.updatedFullName, isNull);

      await tester.enterText(
        find.byKey(const Key('account-full-name')),
        '  Aïcha Example  ',
      );
      await tester.tap(find.text('Enregistrer mon nom'));
      await tester.pumpAndSettle();
      expect(repository.updatedFullName, 'Aïcha Example');
      expect(cubit.state.user?.email, user.email);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gérer le compte'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('account-full-name')))
            .controller!
            .text,
        'Aïcha Example',
      );
      await cubit.close();
    },
  );

  testWidgets('name API failures preserve form input', (tester) async {
    final cubit = await _loggedInCubit(
      user,
      repository: _Repository(user)..failNameUpdate = true,
    );
    await _openProfile(tester, cubit);
    await tester.tap(find.text('Gérer le compte'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('account-full-name')),
      'Name to keep',
    );
    await tester.tap(find.text('Enregistrer mon nom'));
    await tester.pumpAndSettle();
    expect(find.text('Le nom n’a pas pu être enregistré.'), findsOneWidget);
    expect(
      tester
          .widget<TextFormField>(find.byKey(const Key('account-full-name')))
          .controller!
          .text,
      'Name to keep',
    );
    await cubit.close();
  });

  testWidgets('password confirmation validates and success signs out', (
    tester,
  ) async {
    final repository = _Repository(user);
    final cubit = await _loggedInCubit(user, repository: repository);
    await _openProfile(tester, cubit);
    await tester.tap(find.text('Mot de passe et sécurité'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('current-password')),
      'password123',
    );
    await tester.enterText(
      find.byKey(const Key('new-password')),
      'new-password-123',
    );
    await tester.enterText(
      find.byKey(const Key('password-confirmation')),
      'different-password',
    );
    await tester.tap(find.text('Changer le mot de passe'));
    await tester.pumpAndSettle();
    expect(
      find.text('Les mots de passe ne correspondent pas.'),
      findsOneWidget,
    );
    expect(repository.passwordChanged, isFalse);

    await tester.enterText(
      find.byKey(const Key('password-confirmation')),
      'new-password-123',
    );
    await tester.tap(find.text('Changer le mot de passe'));
    await tester.pumpAndSettle();
    expect(repository.passwordChanged, isTrue);
    expect(cubit.state.status, AuthStatus.unauthenticated);
    expect(cubit.state.successMessage, contains('Connecte-toi à nouveau'));
    await cubit.close();
  });

  testWidgets('password API failures preserve values', (tester) async {
    final cubit = await _loggedInCubit(
      user,
      repository: _Repository(user)..failPasswordChange = true,
    );
    await _openProfile(tester, cubit);
    await tester.tap(find.text('Mot de passe et sécurité'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('current-password')),
      'wrong-password',
    );
    await tester.enterText(
      find.byKey(const Key('new-password')),
      'new-password-123',
    );
    await tester.enterText(
      find.byKey(const Key('password-confirmation')),
      'new-password-123',
    );
    await tester.tap(find.text('Changer le mot de passe'));
    await tester.pumpAndSettle();
    expect(find.text('Le mot de passe actuel est incorrect.'), findsOneWidget);
    expect(
      tester
          .widget<TextFormField>(find.byKey(const Key('current-password')))
          .controller!
          .text,
      'wrong-password',
    );
    expect(cubit.state.isAuthenticated, isTrue);
    await cubit.close();
  });

  test(
    'auth redirect sends the signed-out user to sign in after password change',
    () {
      expect(
        authRedirect(const AuthState.unauthenticated(), '/profile/security'),
        '/auth',
      );
    },
  );
}

Future<AuthCubit> _loggedInCubit(
  StudyUser user, {
  AuthRepository? repository,
}) async {
  final cubit = AuthCubit(repository ?? _Repository(user));
  await cubit.login(email: user.email, password: 'password123');
  return cubit;
}

Future<void> _openProfile(
  WidgetTester tester,
  AuthCubit cubit, {
  AvatarSelectionHandler? selectAvatar,
}) async {
  final router = GoRouter(
    initialLocation: '/profile',
    routes: [
      GoRoute(
        path: '/profile',
        builder: (context, state) => const Scaffold(body: AccountPage()),
      ),
      GoRoute(
        path: '/profile/account',
        builder: (context, state) =>
            ManageAccountPage(selectAvatar: selectAvatar),
      ),
      GoRoute(
        path: '/profile/security',
        builder: (context, state) => const PasswordSecurityPage(),
      ),
      GoRoute(
        path: '/notifications',
        builder: (context, state) => Scaffold(
          appBar: AppBar(title: const Text('Notifications test')),
          body: const Text('Notifications screen'),
        ),
      ),
      GoRoute(
        path: '/profile/tutor',
        builder: (context, state) => Scaffold(
          appBar: AppBar(title: const Text('Tutor test')),
          body: const Text('Tutor screen'),
        ),
      ),
    ],
  );
  await tester.pumpWidget(
    BlocProvider.value(
      value: cubit,
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

class _Repository implements AuthRepository {
  _Repository(this.user);

  StudyUser user;
  bool failNameUpdate = false;
  bool failPasswordChange = false;
  bool failAvatarUpload = false;
  int avatarUploadCount = 0;
  int avatarRemoveCount = 0;
  Completer<StudyUser>? pendingAvatarUpload;
  bool passwordChanged = false;
  String? updatedFullName;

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
  Future<StudyUser> updateFullName({required String fullName}) async {
    if (failNameUpdate) {
      throw const AppFailure(
        kind: FailureKind.network,
        message: 'Le nom n’a pas pu être enregistré.',
      );
    }
    updatedFullName = fullName.trim();
    user = StudyUser(
      id: user.id,
      fullName: updatedFullName!,
      email: user.email,
      role: user.role,
      universityId: user.universityId,
    );
    return user;
  }

  @override
  Future<StudyUser> uploadAvatar({
    required List<int> bytes,
    required String filename,
    required String mimeType,
    void Function(int sent, int total)? onSendProgress,
  }) async {
    avatarUploadCount++;
    if (failAvatarUpload) {
      throw const AppFailure(
        kind: FailureKind.network,
        message: 'La photo n’a pas pu être envoyée.',
      );
    }
    onSendProgress?.call(50, 100);
    if (pendingAvatarUpload != null) return pendingAvatarUpload!.future;
    final updated = StudyUser(
      id: user.id,
      fullName: user.fullName,
      email: user.email,
      role: user.role,
      universityId: user.universityId,
      avatarUrl: 'https://example.test/avatar.webp',
    );
    user = updated;
    return updated;
  }

  @override
  Future<StudyUser> removeAvatar() async {
    avatarRemoveCount++;
    final updated = StudyUser(
      id: user.id,
      fullName: user.fullName,
      email: user.email,
      role: user.role,
      universityId: user.universityId,
    );
    user = updated;
    return updated;
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    if (failPasswordChange) {
      throw const AppFailure(
        kind: FailureKind.validation,
        message: 'Le mot de passe actuel est incorrect.',
        fieldErrors: {
          'currentPassword': 'Le mot de passe actuel est incorrect.',
        },
      );
    }
    passwordChanged = true;
  }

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

Future<SelectedAvatar?> _selectedAvatar() async => SelectedAvatar(
  bytes: base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/wioAAAAASUVORK5CYII=',
  ),
  filename: 'selected.png',
  mimeType: 'image/png',
);
