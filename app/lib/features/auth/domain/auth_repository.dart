import '../../../core/errors/app_failure.dart';
import 'study_user.dart';

abstract interface class AuthRepository {
  Future<StudyUser?> restoreSession();
  Future<StudyUser> currentUser();
  Future<StudyUser> updateFullName({required String fullName});
  Future<StudyUser> uploadAvatar({
    required List<int> bytes,
    required String filename,
    required String mimeType,
    void Function(int sent, int total)? onSendProgress,
  });
  Future<StudyUser> removeAvatar();
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  });
  Future<StudyUser> login({required String email, required String password});
  Future<StudyUser> register({
    required String fullName,
    required String email,
    required String password,
    String? universityId,
  });
  Future<void> logout();
  Future<List<UniversityOption>> universities();
}

AppFailure validationFailure(Map<String, String> errors) => AppFailure(
  kind: FailureKind.validation,
  message: 'Vérifie les champs indiqués.',
  fieldErrors: errors,
  code: 'VALIDATION_ERROR',
  statusCode: 422,
);
