class SessionRequestRecord {
  const SessionRequestRecord({
    required this.id,
    required this.learnerId,
    required this.tutorProfileId,
    required this.subjectId,
    required this.startAt,
    required this.endAt,
    required this.status,
    required this.timeZone,
    required this.expiresAt,
    this.counterStartAt,
    this.counterEndAt,
    this.sessionId,
  });

  final String id;
  final String learnerId;
  final String tutorProfileId;
  final String subjectId;
  final DateTime startAt;
  final DateTime endAt;
  final String status;
  final String timeZone;
  final DateTime expiresAt;
  final DateTime? counterStartAt;
  final DateTime? counterEndAt;
  final String? sessionId;

  factory SessionRequestRecord.fromJson(Map json) => SessionRequestRecord(
    id: json['id'] as String,
    learnerId: json['learnerId'] as String,
    tutorProfileId: json['tutorProfileId'] as String,
    subjectId: json['subjectId'] as String,
    startAt: DateTime.parse(json['startAt'] as String),
    endAt: DateTime.parse(json['endAt'] as String),
    status: json['status'] as String,
    timeZone: json['timeZone'] as String,
    expiresAt: DateTime.parse(json['expiresAt'] as String),
    counterStartAt: (json['counterProposal'] as Map?)?['startAt'] == null
        ? null
        : DateTime.parse((json['counterProposal'] as Map)['startAt'] as String),
    counterEndAt: (json['counterProposal'] as Map?)?['endAt'] == null
        ? null
        : DateTime.parse((json['counterProposal'] as Map)['endAt'] as String),
    sessionId: json['sessionId'] as String?,
  );
}

class SessionRecord {
  const SessionRecord({
    required this.id,
    required this.requestId,
    required this.learnerId,
    required this.tutorProfileId,
    required this.subjectId,
    required this.startAt,
    required this.endAt,
    required this.timeZone,
    required this.status,
    this.tutorFullName,
    this.learnerFullName,
    this.subjectName,
    this.cancellationReason,
    this.completedAt,
  });

  final String id;
  final String requestId;
  final String learnerId;
  final String tutorProfileId;
  final String subjectId;
  final DateTime startAt;
  final DateTime endAt;
  final String timeZone;
  final String status;
  final String? tutorFullName;
  final String? learnerFullName;
  final String? subjectName;
  final String? cancellationReason;
  final DateTime? completedAt;

  factory SessionRecord.fromJson(Map json) => SessionRecord(
    id: json['id'] as String,
    requestId: json['requestId'] as String,
    learnerId: json['learnerId'] as String,
    tutorProfileId: json['tutorProfileId'] as String,
    subjectId: json['subjectId'] as String,
    startAt: DateTime.parse(json['startAt'] as String),
    endAt: DateTime.parse(json['endAt'] as String),
    timeZone: json['timeZone'] as String,
    status: json['status'] as String,
    tutorFullName: json['tutorFullName'] as String?,
    learnerFullName: json['learnerFullName'] as String?,
    subjectName: json['subjectName'] as String?,
    cancellationReason: json['cancellationReason'] as String?,
    completedAt: json['completedAt'] == null
        ? null
        : DateTime.parse(json['completedAt'] as String),
  );
}

class NotificationRecord {
  const NotificationRecord({
    required this.id,
    required this.type,
    required this.resourceType,
    required this.resourceId,
    required this.createdAt,
    required this.readAt,
  });

  final String id;
  final String type;
  final String resourceType;
  final String resourceId;
  final DateTime createdAt;
  final DateTime? readAt;

  factory NotificationRecord.fromJson(Map json) => NotificationRecord(
    id: json['id'] as String,
    type: json['type'] as String,
    resourceType: json['resourceType'] as String,
    resourceId: json['resourceId'] as String,
    createdAt: DateTime.parse(json['createdAt'] as String),
    readAt: json['readAt'] == null
        ? null
        : DateTime.parse(json['readAt'] as String),
  );
}

class NotificationPageRecord {
  const NotificationPageRecord({
    required this.items,
    required this.page,
    required this.limit,
    required this.total,
  });
  final List<NotificationRecord> items;
  final int page;
  final int limit;
  final int total;
}

class ParticipantDisputeRecord {
  const ParticipantDisputeRecord({
    required this.id,
    required this.sessionId,
    required this.type,
    required this.status,
    required this.createdAt,
    this.outcome,
    this.resolvedAt,
  });
  final String id;
  final String sessionId;
  final String type;
  final String status;
  final DateTime createdAt;
  final String? outcome;
  final DateTime? resolvedAt;

  factory ParticipantDisputeRecord.fromJson(Map json) =>
      ParticipantDisputeRecord(
        id: json['id'] as String,
        sessionId: json['sessionId'] as String,
        type: json['type'] as String,
        status: json['status'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String),
        outcome: json['outcome'] as String?,
        resolvedAt: json['resolvedAt'] == null
            ? null
            : DateTime.parse(json['resolvedAt'] as String),
      );
}

class TutorReviewRecord {
  const TutorReviewRecord({
    required this.id,
    required this.rating,
    required this.createdAt,
  });

  final String id;
  final int rating;
  final DateTime createdAt;

  factory TutorReviewRecord.fromJson(Map json) => TutorReviewRecord(
    id: json['id'] as String,
    rating: (json['rating'] as num).toInt(),
    createdAt: DateTime.parse(json['createdAt'] as String),
  );
}
