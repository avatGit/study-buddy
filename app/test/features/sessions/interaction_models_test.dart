import 'package:flutter_test/flutter_test.dart';
import 'package:studybuddy_app/features/auth/domain/study_user.dart';
import 'package:studybuddy_app/features/sessions/data/api_interactions_repository.dart';
import 'package:studybuddy_app/features/sessions/domain/interaction_models.dart';

void main() {
  const learner = StudyUser(
    id: 'learner-1',
    email: 'learner@example.test',
    role: 'USER',
  );
  final session = SessionRecord(
    id: 'session-1',
    requestId: 'request-1',
    learnerId: 'learner-1',
    tutorProfileId: 'tutor-1',
    subjectId: 'subject-1',
    startAt: _time,
    endAt: _end,
    timeZone: 'UTC',
    status: 'HELD',
  );

  test('only the learner can review an eligible HELD session', () {
    expect(canReviewSession(session, learner), isTrue);
    expect(
      canReviewSession(
        session,
        const StudyUser(id: 'other', email: 'x', role: 'USER'),
      ),
      isFalse,
    );
    expect(
      canReviewSession(
        SessionRecord(
          id: 's',
          requestId: 'r',
          learnerId: 'learner-1',
          tutorProfileId: 't',
          subjectId: 'sub',
          startAt: _time,
          endAt: _end,
          timeZone: 'UTC',
          status: 'DISPUTED',
        ),
        learner,
      ),
      isFalse,
    );
  });

  test('notification DTO keeps a minimal resource reference only', () {
    final notification = NotificationRecord.fromJson({
      'id': 'notification-1',
      'type': 'DISPUTE_OPENED',
      'resourceType': 'DISPUTE',
      'resourceId': 'dispute-1',
      'createdAt': '2026-11-29T00:00:00.000Z',
      'readAt': null,
      'email': 'private@example.test',
      'reason': 'sensitive details',
      'accessToken': 'secret',
    });
    expect(notification.resourceType, 'DISPUTE');
    expect(notification.resourceId, 'dispute-1');
    expect(notification.type, 'DISPUTE_OPENED');
  });

  test('session request lifecycle statuses have French labels', () {
    expect(
      [
        'PENDING',
        'COUNTER_PROPOSED',
        'ACCEPTED',
        'REJECTED',
        'CANCELLED',
        'EXPIRED',
      ].map(sessionRequestStatusLabel).toList(),
      [
        'En attente',
        'Contre-proposition',
        'Confirmée',
        'Refusée',
        'Annulée',
        'Expirée',
      ],
    );
  });
}

final _time = DateTime.utc(2026, 11, 29, 10);
final _end = DateTime.utc(2026, 11, 29, 11);
