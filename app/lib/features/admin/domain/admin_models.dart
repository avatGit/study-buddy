class AdminDispute {
  const AdminDispute({
    required this.id,
    required this.sessionId,
    required this.type,
    required this.reason,
    required this.status,
    required this.priorSessionStatus,
    required this.createdAt,
    this.resolution,
  });

  final String id;
  final String sessionId;
  final String type;
  final String reason;
  final String status;
  final String priorSessionStatus;
  final DateTime createdAt;
  final AdminDisputeResolution? resolution;

  factory AdminDispute.fromJson(Map<Object?, Object?> json) => AdminDispute(
    id: _string(json, 'id'),
    sessionId: _string(json, 'sessionId'),
    type: _string(json, 'type'),
    reason: _string(json, 'reason'),
    status: _string(json, 'status'),
    priorSessionStatus: _string(json, 'priorSessionStatus'),
    createdAt: DateTime.parse(_string(json, 'createdAt')),
    resolution: json['resolution'] is Map
        ? AdminDisputeResolution.fromJson(
            Map<Object?, Object?>.from(json['resolution'] as Map),
          )
        : null,
  );
}

class AdminDisputeResolution {
  const AdminDisputeResolution({
    required this.outcome,
    required this.rationale,
    required this.resolvedAt,
  });

  final String outcome;
  final String rationale;
  final DateTime resolvedAt;

  factory AdminDisputeResolution.fromJson(Map<Object?, Object?> json) =>
      AdminDisputeResolution(
        outcome: _string(json, 'outcome'),
        rationale: _string(json, 'rationale'),
        resolvedAt: DateTime.parse(_string(json, 'resolvedAt')),
      );
}

class AdminDisputePage {
  const AdminDisputePage({
    required this.items,
    required this.page,
    required this.limit,
    required this.total,
  });

  final List<AdminDispute> items;
  final int page;
  final int limit;
  final int total;

  factory AdminDisputePage.fromJson(Map<Object?, Object?> json) {
    final items = json['items'];
    if (items is! List) throw const FormatException('Invalid dispute page.');
    return AdminDisputePage(
      items: items
          .whereType<Map>()
          .map(
            (item) => AdminDispute.fromJson(Map<Object?, Object?>.from(item)),
          )
          .toList(growable: false),
      page: _integer(json, 'page'),
      limit: _integer(json, 'limit'),
      total: _integer(json, 'total'),
    );
  }
}

class AdminDisputeDetail {
  const AdminDisputeDetail({
    required this.dispute,
    required this.session,
    required this.learner,
    required this.tutor,
    required this.subject,
  });

  final AdminDispute dispute;
  final Map<String, Object?> session;
  final Map<String, Object?>? learner;
  final Map<String, Object?>? tutor;
  final Map<String, Object?>? subject;

  factory AdminDisputeDetail.fromJson(Map<Object?, Object?> json) {
    final rawContext = json['context'];
    final context = rawContext is Map
        ? Map<Object?, Object?>.from(rawContext)
        : const <Object?, Object?>{};
    return AdminDisputeDetail(
      dispute: AdminDispute.fromJson(json),
      session: _map(json['session']),
      learner: _nullableMap(context['learner']),
      tutor: _nullableMap(context['tutor']),
      subject: _nullableMap(context['subject']),
    );
  }
}

class AdminTutor {
  const AdminTutor({
    required this.id,
    required this.displayName,
    required this.bio,
    required this.universityId,
    required this.averageRating,
    required this.reviewCount,
  });

  final String id;
  final String displayName;
  final String bio;
  final String? universityId;
  final num averageRating;
  final int reviewCount;

  factory AdminTutor.fromJson(Map<Object?, Object?> json) => AdminTutor(
    id: _string(json, 'id'),
    displayName: _string(json, 'displayName'),
    bio: _string(json, 'bio'),
    universityId: json['universityId'] as String?,
    averageRating: json['averageRating'] as num? ?? 0,
    reviewCount: _integer(json, 'reviewCount'),
  );
}

class AdminTutorPage {
  const AdminTutorPage({
    required this.items,
    required this.page,
    required this.limit,
    required this.total,
  });

  final List<AdminTutor> items;
  final int page;
  final int limit;
  final int total;

  factory AdminTutorPage.fromJson(Map<Object?, Object?> json) {
    final items = json['items'];
    if (items is! List) throw const FormatException('Invalid tutor page.');
    return AdminTutorPage(
      items: items
          .whereType<Map>()
          .map((item) => AdminTutor.fromJson(Map<Object?, Object?>.from(item)))
          .toList(growable: false),
      page: _integer(json, 'page'),
      limit: _integer(json, 'limit'),
      total: _integer(json, 'total'),
    );
  }
}

class AdminReview {
  const AdminReview({
    required this.id,
    required this.rating,
    required this.createdAt,
  });

  final String id;
  final int rating;
  final DateTime createdAt;

  factory AdminReview.fromJson(Map<Object?, Object?> json) => AdminReview(
    id: _string(json, 'id'),
    rating: _integer(json, 'rating'),
    createdAt: DateTime.parse(_string(json, 'createdAt')),
  );
}

class AdminReviewPage {
  const AdminReviewPage({
    required this.items,
    required this.page,
    required this.limit,
    required this.total,
  });

  final List<AdminReview> items;
  final int page;
  final int limit;
  final int total;

  factory AdminReviewPage.fromJson(Map<Object?, Object?> json) {
    final items = json['items'];
    if (items is! List) throw const FormatException('Invalid review page.');
    return AdminReviewPage(
      items: items
          .whereType<Map>()
          .map((item) => AdminReview.fromJson(Map<Object?, Object?>.from(item)))
          .toList(growable: false),
      page: _integer(json, 'page'),
      limit: _integer(json, 'limit'),
      total: _integer(json, 'total'),
    );
  }
}

class AdminModerationResult {
  const AdminModerationResult({
    required this.id,
    required this.status,
    required this.summary,
  });

  final String id;
  final String status;
  final String summary;
}

String _string(Map<Object?, Object?> json, String key) {
  final value = json[key];
  if (value is! String) throw FormatException('Invalid "$key" value.');
  return value;
}

int _integer(Map<Object?, Object?> json, String key) {
  final value = json[key];
  if (value is! num) throw FormatException('Invalid "$key" value.');
  return value.toInt();
}

Map<String, Object?> _map(Object? value) =>
    value is Map ? Map<String, Object?>.from(value) : const <String, Object?>{};

Map<String, Object?>? _nullableMap(Object? value) =>
    value is Map ? Map<String, Object?>.from(value) : null;
