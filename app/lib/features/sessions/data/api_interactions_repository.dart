import 'package:dio/dio.dart';

import '../../../core/errors/failure_mapper.dart';
import '../../../core/network/api_client.dart';
import '../../auth/domain/study_user.dart';
import '../domain/interaction_models.dart';

class ApiInteractionsRepository {
  ApiInteractionsRepository({required ApiClient client}) : _client = client;
  final ApiClient _client;
  List<SessionRecord>? _sessionCache;
  DateTime? _sessionCacheExpiresAt;

  Future<List<SessionRequestRecord>> requests({String? role}) async {
    try {
      final response = await _client.dio.get<Object?>(
        '/api/session-requests',
        queryParameters: {'page': 1, 'limit': 100, 'role': ?role},
      );
      return _items(
        response.data,
        'session requests',
      ).map(SessionRequestRecord.fromJson).toList(growable: false);
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  Future<SessionRequestRecord> createRequest({
    required String tutorProfileId,
    required String subjectId,
    required DateTime startAt,
    required DateTime endAt,
    required String timeZone,
  }) async => _requestMutation(
    'POST',
    '/api/session-requests',
    data: {
      'tutorProfileId': tutorProfileId,
      'subjectId': subjectId,
      'startAt': startAt.toUtc().toIso8601String(),
      'endAt': endAt.toUtc().toIso8601String(),
      'timeZone': timeZone,
    },
  );

  Future<SessionRequestRecord> request(String id) async {
    try {
      final response = await _client.dio.get<Object?>(
        '/api/session-requests/$id',
      );
      return SessionRequestRecord.fromJson(_map(response.data));
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  Future<SessionRecord> acceptRequest(String id) =>
      _sessionMutation('/api/session-requests/$id/accept');
  Future<SessionRequestRecord> rejectRequest(String id) =>
      _requestMutation('POST', '/api/session-requests/$id/reject');
  Future<SessionRequestRecord> cancelRequest(String id) =>
      _requestMutation('POST', '/api/session-requests/$id/cancel');
  Future<SessionRecord> acceptCounterProposal(String id) =>
      _sessionMutation('/api/session-requests/$id/accept-counter-proposal');
  Future<SessionRequestRecord> counterPropose(
    String id, {
    required DateTime startAt,
    required DateTime endAt,
    required String timeZone,
  }) => _requestMutation(
    'POST',
    '/api/session-requests/$id/counter-proposals',
    data: {
      'startAt': startAt.toUtc().toIso8601String(),
      'endAt': endAt.toUtc().toIso8601String(),
      'timeZone': timeZone,
    },
  );

  Future<List<SessionRecord>> sessions({bool refresh = false}) async {
    if (!refresh &&
        _sessionCache != null &&
        _sessionCacheExpiresAt?.isAfter(DateTime.now()) == true) {
      return _sessionCache!;
    }
    try {
      final response = await _client.dio.get<Object?>(
        '/api/sessions',
        queryParameters: {'page': 1, 'limit': 100},
      );
      final items = _items(
        response.data,
        'sessions',
      ).map(SessionRecord.fromJson).toList(growable: false);
      _sessionCache = List.unmodifiable(items);
      _sessionCacheExpiresAt = DateTime.now().add(const Duration(minutes: 2));
      return _sessionCache!;
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  void invalidateSessions() {
    _sessionCache = null;
    _sessionCacheExpiresAt = null;
  }

  Future<SessionRecord> session(String id) async {
    try {
      final response = await _client.dio.get<Object?>('/api/sessions/$id');
      return SessionRecord.fromJson(_map(response.data));
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  Future<bool> ownsTutorProfile(String tutorProfileId) async {
    try {
      final response = await _client.dio.get<Object?>('/api/tutors/me/profile');
      final body = _map(response.data);
      return body['id'] == tutorProfileId;
    } on DioException catch (error) {
      if (error.response?.statusCode == 404) return false;
      throw mapDioFailure(error);
    }
  }

  Future<SessionRecord> cancelSession(String id, String reason) async {
    try {
      final response = await _client.dio.post<Object?>(
        '/api/sessions/$id/cancel',
        data: {'reason': reason},
      );
      invalidateSessions();
      return SessionRecord.fromJson(_map(response.data));
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  Future<SessionRecord> completeSession(String id, String outcome) async {
    try {
      final response = await _client.dio.post<Object?>(
        '/api/sessions/$id/complete',
        data: {'outcome': outcome},
      );
      invalidateSessions();
      return SessionRecord.fromJson(_map(response.data));
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  Future<void> openDispute(String id, String type, String reason) async {
    try {
      await _client.dio.post<Object?>(
        '/api/sessions/$id/disputes',
        data: {'type': type, 'reason': reason},
      );
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  Future<void> createReview(String id, int rating) async {
    try {
      await _client.dio.post<Object?>(
        '/api/sessions/$id/reviews',
        data: {'rating': rating},
      );
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  Future<List<TutorReviewRecord>> tutorReviews(String id) async {
    try {
      final response = await _client.dio.get<Object?>(
        '/api/tutors/$id/reviews',
        queryParameters: {'page': 1, 'limit': 20},
      );
      return _items(
        response.data,
        'reviews',
      ).map(TutorReviewRecord.fromJson).toList(growable: false);
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  Future<NotificationPageRecord> notifications({
    bool? read,
    int page = 1,
  }) async {
    try {
      final response = await _client.dio.get<Object?>(
        '/api/notifications',
        queryParameters: {'page': page, 'limit': 20, 'read': ?read},
      );
      final body = _map(response.data);
      return NotificationPageRecord(
        items: _items(
          body,
          'notifications',
        ).map(NotificationRecord.fromJson).toList(growable: false),
        page: (body['page'] as num).toInt(),
        limit: (body['limit'] as num).toInt(),
        total: (body['total'] as num).toInt(),
      );
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  Future<ParticipantDisputeRecord> dispute(String id) async {
    try {
      final response = await _client.dio.get<Object?>('/api/disputes/$id');
      return ParticipantDisputeRecord.fromJson(_map(response.data));
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  Future<NotificationRecord> markRead(String id) async {
    try {
      final response = await _client.dio.patch<Object?>(
        '/api/notifications/$id/read',
      );
      return NotificationRecord.fromJson(_map(response.data));
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  Future<SessionRequestRecord> _requestMutation(
    String method,
    String path, {
    Object? data,
  }) async {
    try {
      final response = await _client.dio.request<Object?>(
        path,
        data: data,
        options: Options(method: method),
      );
      return SessionRequestRecord.fromJson(_map(response.data));
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  Future<SessionRecord> _sessionMutation(String path) async {
    try {
      final response = await _client.dio.post<Object?>(path);
      invalidateSessions();
      return SessionRecord.fromJson(_map(response.data));
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  List<Map> _items(Object? value, String label) {
    final raw = _map(value)['items'];
    if (raw is! List) throw FormatException('Invalid $label response');
    return raw.whereType<Map>().toList(growable: false);
  }

  Map _map(Object? value) {
    if (value is! Map) throw const FormatException('Invalid API response');
    return value;
  }
}

class TutorRequestsCache {
  List<SessionRequestRecord>? _items;
  DateTime? _expiresAt;

  List<SessionRequestRecord>? read() =>
      _expiresAt?.isAfter(DateTime.now()) == true ? _items : null;

  void write(List<SessionRequestRecord> items) {
    _items = List.unmodifiable(items);
    _expiresAt = DateTime.now().add(const Duration(minutes: 2));
  }

  void invalidate() {
    _items = null;
    _expiresAt = null;
  }
}

String sessionStatusLabel(String status) => switch (status) {
  'UPCOMING' => 'À venir',
  'CANCELLED' => 'Annulée',
  'HELD' => 'Effectuée',
  'NO_SHOW_LEARNER' => 'Apprenant absent',
  'NO_SHOW_TUTOR' => 'Tuteur absent',
  'DISPUTED' => 'Litige en cours',
  'RESOLVED_NO_FAULT' => 'Résolue sans faute',
  _ => status,
};

String sessionRequestStatusLabel(String status) => switch (status) {
  'PENDING' => 'En attente',
  'COUNTER_PROPOSED' => 'Contre-proposition',
  'ACCEPTED' => 'Confirmée',
  'REJECTED' => 'Refusée',
  'CANCELLED' => 'Annulée',
  'EXPIRED' => 'Expirée',
  _ => 'Statut inconnu',
};

bool canReviewSession(SessionRecord session, StudyUser user) =>
    session.learnerId == user.id && session.status == 'HELD';
