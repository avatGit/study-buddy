import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studybuddy_app/core/errors/app_failure.dart';
import 'package:studybuddy_app/features/auth/domain/auth_repository.dart';
import 'package:studybuddy_app/features/auth/domain/study_user.dart';
import 'package:studybuddy_app/features/auth/presentation/auth_cubit.dart';
import 'package:studybuddy_app/features/auth/presentation/auth_state.dart';
import 'package:studybuddy_app/features/notifications/domain/push_installation_repository.dart';

class _Repository implements AuthRepository {
  _Repository({
    this.loginResult,
    this.loginFailure,
    this.logoutFailure,
    this.passwordFailure,
    this.callOrder,
  });

  final StudyUser? loginResult;
  final AppFailure? loginFailure;
  final Object? logoutFailure;
  final AppFailure? passwordFailure;
  final List<String>? callOrder;

  @override
  Future<StudyUser> login({
    required String email,
    required String password,
  }) async {
    if (loginFailure case final failure?) throw failure;
    return loginResult!;
  }

  @override
  Future<StudyUser?> restoreSession() async => null;

  @override
  Future<StudyUser> currentUser() async => loginResult!;

  @override
  Future<StudyUser> updateFullName({required String fullName}) async =>
      StudyUser(
        id: loginResult!.id,
        fullName: fullName,
        email: loginResult!.email,
        role: loginResult!.role,
        universityId: loginResult!.universityId,
      );

  @override
  Future<StudyUser> uploadAvatar({
    required List<int> bytes,
    required String filename,
    required String mimeType,
    void Function(int sent, int total)? onSendProgress,
  }) async => loginResult!;

  @override
  Future<StudyUser> removeAvatar() async => loginResult!;

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    if (passwordFailure case final failure?) throw failure;
  }

  @override
  Future<StudyUser> register({
    required String fullName,
    required String email,
    required String password,
    String? universityId,
  }) async => loginResult!;

  @override
  Future<void> logout() async {
    callOrder?.add('logout');
    if (logoutFailure case final failure?) throw failure;
  }

  @override
  Future<List<UniversityOption>> universities() async => const [];
}

void main() {
  const user = StudyUser(id: '1', email: 'lea@example.test', role: 'USER');

  blocTest<AuthCubit, AuthState>(
    'emits submitting and authenticated on successful login',
    build: () => AuthCubit(_Repository(loginResult: user)),
    act: (cubit) => cubit.login(email: user.email, password: 'Secret123!'),
    expect: () => [
      isA<AuthState>().having(
        (state) => state.status,
        'status',
        AuthStatus.submitting,
      ),
      isA<AuthState>()
          .having((state) => state.status, 'status', AuthStatus.authenticated)
          .having((state) => state.user?.id, 'user id', user.id)
          .having(
            (state) => state.successMessage,
            'success',
            'Connexion réussie.',
          ),
    ],
  );

  blocTest<AuthCubit, AuthState>(
    'updates the authenticated name without losing the session',
    build: () => AuthCubit(_Repository(loginResult: user)),
    seed: () => const AuthState(status: AuthStatus.authenticated, user: user),
    act: (cubit) => cubit.updateFullName(fullName: ' Updated Name '),
    expect: () => [
      isA<AuthState>()
          .having((state) => state.status, 'status', AuthStatus.updatingAccount)
          .having((state) => state.user?.id, 'user', user.id),
      isA<AuthState>()
          .having((state) => state.status, 'status', AuthStatus.authenticated)
          .having((state) => state.user?.fullName, 'name', 'Updated Name')
          .having((state) => state.user?.email, 'email', user.email)
          .having(
            (state) => state.successMessage,
            'success',
            'Nom mis à jour.',
          ),
    ],
  );

  blocTest<AuthCubit, AuthState>(
    'clears authenticated state after successful password change',
    build: () => AuthCubit(_Repository(loginResult: user)),
    seed: () => const AuthState(status: AuthStatus.authenticated, user: user),
    act: (cubit) => cubit.changePassword(
      currentPassword: 'current-password',
      newPassword: 'new-password-123',
    ),
    expect: () => [
      isA<AuthState>()
          .having(
            (state) => state.status,
            'status',
            AuthStatus.changingPassword,
          )
          .having((state) => state.user?.id, 'user', user.id),
      isA<AuthState>()
          .having((state) => state.status, 'status', AuthStatus.unauthenticated)
          .having((state) => state.user, 'user', isNull)
          .having(
            (state) => state.successMessage,
            'success',
            'Mot de passe modifié. Connecte-toi à nouveau.',
          ),
    ],
  );

  blocTest<AuthCubit, AuthState>(
    'preserves the authenticated state when password change fails',
    build: () => AuthCubit(
      _Repository(
        loginResult: user,
        passwordFailure: const AppFailure(
          kind: FailureKind.validation,
          message: 'Vérifie le mot de passe actuel.',
        ),
      ),
    ),
    seed: () => const AuthState(status: AuthStatus.authenticated, user: user),
    act: (cubit) => cubit.changePassword(
      currentPassword: 'wrong-password',
      newPassword: 'new-password-123',
    ),
    expect: () => [
      isA<AuthState>().having(
        (state) => state.status,
        'status',
        AuthStatus.changingPassword,
      ),
      isA<AuthState>()
          .having((state) => state.status, 'status', AuthStatus.authenticated)
          .having((state) => state.user?.id, 'user', user.id)
          .having(
            (state) => state.passwordFailure?.message,
            'failure',
            'Vérifie le mot de passe actuel.',
          ),
    ],
  );

  blocTest<AuthCubit, AuthState>(
    'emits a typed error after failed login',
    build: () => AuthCubit(
      _Repository(
        loginFailure: const AppFailure(
          kind: FailureKind.unauthenticated,
          message: 'Identifiants incorrects',
        ),
      ),
    ),
    act: (cubit) => cubit.login(email: user.email, password: 'bad'),
    expect: () => [
      isA<AuthState>().having(
        (state) => state.status,
        'status',
        AuthStatus.submitting,
      ),
      isA<AuthState>()
          .having((state) => state.status, 'status', AuthStatus.unauthenticated)
          .having(
            (state) => state.failure?.kind,
            'failure kind',
            FailureKind.unauthenticated,
          )
          .having(
            (state) => state.failure?.message,
            'failure message',
            'Identifiants incorrects',
          ),
    ],
  );

  blocTest<AuthCubit, AuthState>(
    'clears the authenticated state after successful logout',
    build: () => AuthCubit(_Repository(loginResult: user)),
    seed: () => const AuthState(status: AuthStatus.authenticated, user: user),
    act: (cubit) => cubit.logout(),
    expect: () => [
      isA<AuthState>()
          .having((state) => state.status, 'status', AuthStatus.loggingOut)
          .having((state) => state.user?.id, 'user', user.id),
      isA<AuthState>().having(
        (state) => state.status,
        'status',
        AuthStatus.unauthenticated,
      ),
    ],
  );

  blocTest<AuthCubit, AuthState>(
    'clears the authenticated state after failed logout',
    build: () => AuthCubit(
      _Repository(loginResult: user, logoutFailure: Exception('offline')),
    ),
    seed: () => const AuthState(status: AuthStatus.authenticated, user: user),
    act: (cubit) => cubit.logout(),
    expect: () => [
      isA<AuthState>().having(
        (state) => state.status,
        'status',
        AuthStatus.loggingOut,
      ),
      isA<AuthState>().having(
        (state) => state.status,
        'status',
        AuthStatus.unauthenticated,
      ),
    ],
  );

  test(
    'detaches the Android installation before clearing the auth session',
    () async {
      final order = <String>[];
      final cubit = AuthCubit(
        _Repository(loginResult: user, callOrder: order),
        pushSessionLifecycle: _PushLifecycle(order),
      );

      await cubit.logout();

      expect(order, ['detach', 'logout']);
      await cubit.close();
    },
  );
}

class _PushLifecycle implements PushSessionLifecycle {
  _PushLifecycle(this._callOrder);

  final List<String> _callOrder;

  @override
  Future<bool> unregisterCurrentInstallation() async {
    _callOrder.add('detach');
    return true;
  }
}
