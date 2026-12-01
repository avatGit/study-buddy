import 'dart:developer' as developer;

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:dio/dio.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/errors/failure_mapper.dart';
import '../../notifications/domain/push_installation_repository.dart';
import '../domain/auth_repository.dart';
import '../domain/study_user.dart';
import 'auth_state.dart';

class AuthCubit extends Cubit<AuthState> {
  AuthCubit(this._repository, {PushSessionLifecycle? pushSessionLifecycle})
    : _pushSessionLifecycle = pushSessionLifecycle,
      super(const AuthState.restoring());

  final AuthRepository _repository;
  final PushSessionLifecycle? _pushSessionLifecycle;

  Future<List<UniversityOption>> universities() => _repository.universities();

  Future<void> restoreSession() async {
    emit(const AuthState.restoring());
    try {
      final user = await _repository.restoreSession();
      emit(
        user == null
            ? const AuthState.unauthenticated()
            : AuthState(status: AuthStatus.authenticated, user: user),
      );
    } catch (_) {
      emit(const AuthState.unauthenticated());
    }
  }

  Future<void> login({required String email, required String password}) =>
      _authenticate(
        () => _repository.login(email: email, password: password),
        'Connexion réussie.',
      );

  Future<void> register({
    required String fullName,
    required String email,
    required String password,
    String? universityId,
  }) => _authenticate(
    () => _repository.register(
      fullName: fullName,
      email: email,
      password: password,
      universityId: universityId,
    ),
    'Ton compte StudyBuddy est créé.',
  );

  Future<void> updateFullName({required String fullName}) async {
    final user = state.user;
    if (user == null) return;
    emit(AuthState(status: AuthStatus.updatingAccount, user: user));
    try {
      final updated = await _repository.updateFullName(
        fullName: fullName.trim(),
      );
      emit(
        AuthState(
          status: AuthStatus.authenticated,
          user: updated,
          successMessage: 'Nom mis à jour.',
        ),
      );
    } catch (error) {
      emit(
        AuthState(
          status: AuthStatus.authenticated,
          user: user,
          accountFailure: _failure(error),
        ),
      );
    }
  }

  Future<void> uploadAvatar({
    required List<int> bytes,
    required String filename,
    required String mimeType,
  }) async {
    final user = state.user;
    if (user == null || state.isBusy) return;
    emit(AuthState(status: AuthStatus.uploadingAvatar, user: user));
    try {
      final updated = await _repository.uploadAvatar(
        bytes: bytes,
        filename: filename,
        mimeType: mimeType,
        onSendProgress: (sent, total) {
          if (isClosed || state.status != AuthStatus.uploadingAvatar) return;
          emit(
            AuthState(
              status: AuthStatus.uploadingAvatar,
              user: user,
              avatarUploadProgress: total > 0
                  ? (sent / total).clamp(0, 1).toDouble()
                  : null,
            ),
          );
        },
      );
      emit(
        AuthState(
          status: AuthStatus.authenticated,
          user: updated,
          successMessage: 'Photo de profil mise à jour.',
        ),
      );
    } catch (error) {
      emit(
        AuthState(
          status: AuthStatus.authenticated,
          user: user,
          avatarFailure: _failure(error),
        ),
      );
    }
  }

  Future<void> removeAvatar() async {
    final user = state.user;
    if (user == null || state.isBusy) return;
    emit(AuthState(status: AuthStatus.removingAvatar, user: user));
    try {
      final updated = await _repository.removeAvatar();
      emit(
        AuthState(
          status: AuthStatus.authenticated,
          user: updated,
          successMessage: 'Photo de profil supprimée.',
        ),
      );
    } catch (error) {
      emit(
        AuthState(
          status: AuthStatus.authenticated,
          user: user,
          avatarFailure: _failure(error),
        ),
      );
    }
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final user = state.user;
    if (user == null) return;
    emit(AuthState(status: AuthStatus.changingPassword, user: user));
    try {
      await _repository.changePassword(
        currentPassword: currentPassword,
        newPassword: newPassword,
      );
      emit(
        const AuthState(
          status: AuthStatus.unauthenticated,
          successMessage: 'Mot de passe modifié. Connecte-toi à nouveau.',
        ),
      );
    } catch (error) {
      emit(
        AuthState(
          status: AuthStatus.authenticated,
          user: user,
          passwordFailure: _failure(error),
        ),
      );
    }
  }

  AppFailure _failure(Object error) => switch (error) {
    AppFailure failure => failure,
    DioException dioError => mapDioFailure(dioError),
    _ => const AppFailure(
      kind: FailureKind.unknown,
      message: 'Une erreur est survenue. Réessaie.',
    ),
  };

  Future<void> _authenticate(
    Future<StudyUser> Function() action,
    String success,
  ) async {
    emit(const AuthState(status: AuthStatus.submitting));
    try {
      final user = await action();
      emit(
        AuthState(
          status: AuthStatus.authenticated,
          user: user,
          successMessage: success,
        ),
      );
    } on AppFailure catch (failure) {
      emit(AuthState(status: AuthStatus.unauthenticated, failure: failure));
    } on DioException catch (error) {
      emit(
        AuthState(
          status: AuthStatus.unauthenticated,
          failure: mapDioFailure(error),
        ),
      );
    } catch (_) {
      emit(
        const AuthState(
          status: AuthStatus.unauthenticated,
          failure: AppFailure(
            kind: FailureKind.unknown,
            message: 'Une erreur est survenue. Réessaie.',
          ),
        ),
      );
    }
  }

  Future<void> logout() async {
    final user = state.user;
    emit(AuthState(status: AuthStatus.loggingOut, user: user));
    try {
      final detached = await _pushSessionLifecycle
          ?.unregisterCurrentInstallation();
      if (detached == false) {
        developer.log(
          'Android push registration could not be removed at logout.',
        );
      }
    } catch (_) {
      developer.log(
        'Android push registration could not be removed at logout.',
      );
    }
    try {
      await _repository.logout();
    } catch (_) {
      // L'implémentation API efface les jetons localement même si la requête échoue.
    } finally {
      if (!isClosed) emit(const AuthState.unauthenticated());
    }
  }
}
