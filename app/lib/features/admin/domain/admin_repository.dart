import 'admin_models.dart';

abstract interface class AdminRepository {
  Future<AdminDisputePage> disputes({required int page, String? status});

  Future<AdminDisputeDetail> dispute(String id);

  Future<AdminDispute> resolveDispute({
    required String id,
    required String outcome,
    required String rationale,
  });

  Future<AdminTutorPage> tutors({required int page});

  Future<AdminReviewPage> tutorReviews({
    required String tutorId,
    required int page,
  });

  Future<AdminModerationResult> suspendTutor({
    required String id,
    required String reason,
  });

  Future<AdminModerationResult> restoreTutor(String id);

  Future<AdminModerationResult> hideReview({
    required String id,
    required String reason,
  });

  Future<AdminModerationResult> restoreReview(String id);
}
