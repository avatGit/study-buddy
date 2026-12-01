import 'package:flutter_test/flutter_test.dart';
import 'package:studybuddy_app/core/errors/app_failure.dart';
import 'package:studybuddy_app/features/admin/domain/admin_models.dart';
import 'package:studybuddy_app/features/admin/domain/admin_repository.dart';
import 'package:studybuddy_app/features/admin/presentation/admin_disputes_cubit.dart';
import 'package:studybuddy_app/features/admin/presentation/admin_moderation_cubit.dart';

final _dispute = AdminDispute(
  id: '670000000000000000000001',
  sessionId: '670000000000000000000002',
  type: 'CONTEST_HELD',
  reason: 'The session did not take place.',
  status: 'OPEN',
  priorSessionStatus: 'HELD',
  createdAt: DateTime.utc(2026, 11, 30),
);

void main() {
  test(
    'loads and resolves a dispute, then refreshes list and detail',
    () async {
      final repository = _FakeAdminRepository();
      final cubit = AdminDisputesCubit(repository);
      addTearDown(cubit.close);

      await cubit.load();
      expect(cubit.state.items.single.id, _dispute.id);
      expect(repository.lastDisputeFilter, 'OPEN');

      await cubit.select(_dispute.id);
      expect(cubit.state.detail?.dispute.id, _dispute.id);

      await cubit.resolve(
        disputeId: _dispute.id,
        outcome: 'HELD',
        rationale: 'Evidence supports the reported session.',
      );
      expect(repository.resolved, isTrue);
      expect(repository.resolveOutcome, 'HELD');
      expect(cubit.state.actionSuccess, contains('resolved'));
      expect(cubit.state.detail?.dispute.status, 'RESOLVED');
      expect(repository.disputeListRequests, 2);
    },
  );

  test('keeps API failures visible and prevents false success', () async {
    final repository = _FakeAdminRepository()..failDisputeDetail = true;
    final cubit = AdminDisputesCubit(repository);
    addTearDown(cubit.close);

    await cubit.load();
    await cubit.select(_dispute.id);
    expect(cubit.state.detailFailure?.kind, FailureKind.forbidden);
    expect(cubit.state.detail, isNull);
  });

  test('moderation refreshes data only after API success', () async {
    final repository = _FakeAdminRepository();
    final cubit = AdminModerationCubit(repository);
    addTearDown(cubit.close);

    await cubit.loadTutors();
    expect(cubit.state.tutors.single.id, '670000000000000000000003');

    await cubit.suspendTutor(
      '670000000000000000000003',
      'Repeated policy violations',
    );
    expect(repository.tutorSuspended, isTrue);
    expect(cubit.state.actionSuccess, contains('suspended'));
    expect(repository.tutorListRequests, 2);

    repository.failModeration = true;
    await cubit.restoreTutor('670000000000000000000003');
    expect(cubit.state.actionFailure?.kind, FailureKind.forbidden);
    expect(cubit.state.isActing, isFalse);
  });
}

class _FakeAdminRepository implements AdminRepository {
  bool failDisputeDetail = false;
  bool failModeration = false;
  bool resolved = false;
  bool tutorSuspended = false;
  String? lastDisputeFilter;
  String? resolveOutcome;
  int disputeListRequests = 0;
  int tutorListRequests = 0;

  AdminDispute get currentDispute => AdminDispute(
    id: _dispute.id,
    sessionId: _dispute.sessionId,
    type: _dispute.type,
    reason: _dispute.reason,
    status: resolved ? 'RESOLVED' : 'OPEN',
    priorSessionStatus: _dispute.priorSessionStatus,
    createdAt: _dispute.createdAt,
  );

  @override
  Future<AdminDisputePage> disputes({required int page, String? status}) async {
    disputeListRequests++;
    lastDisputeFilter = status;
    return AdminDisputePage(
      items: [currentDispute],
      page: page,
      limit: 20,
      total: 1,
    );
  }

  @override
  Future<AdminDisputeDetail> dispute(String id) async {
    if (failDisputeDetail) {
      throw const AppFailure(
        kind: FailureKind.forbidden,
        message: 'Administrator access is required.',
      );
    }
    return AdminDisputeDetail(
      dispute: currentDispute,
      session: const {},
      learner: null,
      tutor: null,
      subject: null,
    );
  }

  @override
  Future<AdminDispute> resolveDispute({
    required String id,
    required String outcome,
    required String rationale,
  }) async {
    resolved = true;
    resolveOutcome = outcome;
    return currentDispute;
  }

  @override
  Future<AdminTutorPage> tutors({required int page}) async {
    tutorListRequests++;
    return AdminTutorPage(
      items: const [
        AdminTutor(
          id: '670000000000000000000003',
          displayName: 'Alex Tutor',
          bio: 'A tutor profile.',
          universityId: null,
          averageRating: 4.5,
          reviewCount: 2,
        ),
      ],
      page: page,
      limit: 20,
      total: 1,
    );
  }

  @override
  Future<AdminReviewPage> tutorReviews({
    required String tutorId,
    required int page,
  }) async => AdminReviewPage(items: const [], page: page, limit: 20, total: 0);

  @override
  Future<AdminModerationResult> suspendTutor({
    required String id,
    required String reason,
  }) async {
    if (failModeration) throw _forbidden;
    tutorSuspended = true;
    return AdminModerationResult(
      id: id,
      status: 'SUSPENDED',
      summary: 'Tutor profile suspended.',
    );
  }

  @override
  Future<AdminModerationResult> restoreTutor(String id) async {
    if (failModeration) throw _forbidden;
    return AdminModerationResult(
      id: id,
      status: 'ACTIVE',
      summary: 'Tutor profile restored.',
    );
  }

  @override
  Future<AdminModerationResult> hideReview({
    required String id,
    required String reason,
  }) async {
    if (failModeration) throw _forbidden;
    return AdminModerationResult(
      id: id,
      status: 'HIDDEN',
      summary: 'Review hidden.',
    );
  }

  @override
  Future<AdminModerationResult> restoreReview(String id) async {
    if (failModeration) throw _forbidden;
    return AdminModerationResult(
      id: id,
      status: 'VISIBLE',
      summary: 'Review restored.',
    );
  }

  static const _forbidden = AppFailure(
    kind: FailureKind.forbidden,
    message: 'Administrator access is required.',
  );
}
