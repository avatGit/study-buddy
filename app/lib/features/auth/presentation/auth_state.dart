import '../../../core/errors/app_failure.dart';
import '../domain/study_user.dart';

enum AuthStatus {
  restoring,
  unauthenticated,
  submitting,
  authenticated,
  updatingAccount,
  uploadingAvatar,
  removingAvatar,
  changingPassword,
  loggingOut,
}

class AuthState {
  const AuthState({
    required this.status,
    this.user,
    this.failure,
    this.accountFailure,
    this.passwordFailure,
    this.avatarFailure,
    this.avatarUploadProgress,
    this.successMessage,
  });

  const AuthState.restoring() : this(status: AuthStatus.restoring);
  const AuthState.unauthenticated() : this(status: AuthStatus.unauthenticated);

  final AuthStatus status;
  final StudyUser? user;
  final AppFailure? failure;
  final AppFailure? accountFailure;
  final AppFailure? passwordFailure;
  final AppFailure? avatarFailure;
  final double? avatarUploadProgress;
  final String? successMessage;

  bool get isAuthenticated =>
      status == AuthStatus.authenticated ||
      status == AuthStatus.updatingAccount ||
      status == AuthStatus.uploadingAvatar ||
      status == AuthStatus.removingAvatar ||
      status == AuthStatus.changingPassword ||
      status == AuthStatus.loggingOut;
  bool get isLoggingOut => status == AuthStatus.loggingOut;
  bool get isUpdatingAccount => status == AuthStatus.updatingAccount;
  bool get isUploadingAvatar => status == AuthStatus.uploadingAvatar;
  bool get isRemovingAvatar => status == AuthStatus.removingAvatar;
  bool get isChangingPassword => status == AuthStatus.changingPassword;
  bool get isBusy =>
      isLoggingOut ||
      isUpdatingAccount ||
      isChangingPassword ||
      isUploadingAvatar ||
      isRemovingAvatar;
  Map<String, String> get fieldErrors => failure?.fieldErrors ?? const {};
}
