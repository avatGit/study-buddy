import 'package:dio/dio.dart';

import '../../../core/errors/failure_mapper.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_paths.dart';
import '../domain/admin_models.dart';
import '../domain/admin_repository.dart';

class ApiAdminRepository implements AdminRepository {
  ApiAdminRepository({required ApiClient client}) : _client = client;

  final ApiClient _client;

  @override
  Future<AdminDisputePage> disputes({required int page, String? status}) async {
    try {
      final response = await _client.dio.get<Object?>(
        ApiPaths.adminDisputes,
        queryParameters: {'page': page, 'limit': 20, 'status': ?status},
      );
      return AdminDisputePage.fromJson(_object(response.data));
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  @override
  Future<AdminDisputeDetail> dispute(String id) async {
    try {
      final response = await _client.dio.get<Object?>(
        ApiPaths.adminDispute(id),
      );
      return AdminDisputeDetail.fromJson(_object(response.data));
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  @override
  Future<AdminDispute> resolveDispute({
    required String id,
    required String outcome,
    required String rationale,
  }) async {
    try {
      final response = await _client.dio.post<Object?>(
        ApiPaths.resolveAdminDispute(id),
        data: {'outcome': outcome, 'rationale': rationale.trim()},
      );
      return AdminDispute.fromJson(_object(response.data));
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  @override
  Future<AdminTutorPage> tutors({required int page}) async {
    try {
      final response = await _client.dio.get<Object?>(
        ApiPaths.tutors,
        queryParameters: {'page': page, 'limit': 20, 'sort': 'name_asc'},
      );
      return AdminTutorPage.fromJson(_object(response.data));
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  @override
  Future<AdminReviewPage> tutorReviews({
    required String tutorId,
    required int page,
  }) async {
    try {
      final response = await _client.dio.get<Object?>(
        ApiPaths.tutorReviews(tutorId),
        queryParameters: {'page': page, 'limit': 20},
      );
      return AdminReviewPage.fromJson(_object(response.data));
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  @override
  Future<AdminModerationResult> suspendTutor({
    required String id,
    required String reason,
  }) => _moderate(
    ApiPaths.suspendAdminTutor(id),
    body: {'reason': reason.trim()},
    summary: 'Tutor profile suspended.',
  );

  @override
  Future<AdminModerationResult> restoreTutor(String id) => _moderate(
    ApiPaths.restoreAdminTutor(id),
    summary: 'Tutor profile restored.',
  );

  @override
  Future<AdminModerationResult> hideReview({
    required String id,
    required String reason,
  }) => _moderate(
    ApiPaths.hideAdminReview(id),
    body: {'reason': reason.trim()},
    summary: 'Review hidden.',
  );

  @override
  Future<AdminModerationResult> restoreReview(String id) =>
      _moderate(ApiPaths.restoreAdminReview(id), summary: 'Review restored.');

  Future<AdminModerationResult> _moderate(
    String path, {
    Map<String, Object?>? body,
    required String summary,
  }) async {
    try {
      final response = await _client.dio.post<Object?>(path, data: body);
      final json = _object(response.data);
      final id = json['id'];
      final status = json['status'];
      return AdminModerationResult(
        id: id is String ? id : _throwInvalidResponse(),
        status: status is String
            ? status
            : json['isHidden'] == true
            ? 'HIDDEN'
            : 'VISIBLE',
        summary: summary,
      );
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  static Map<Object?, Object?> _object(Object? value) {
    if (value is! Map) throw const FormatException('Invalid API response.');
    return Map<Object?, Object?>.from(value);
  }

  static Never _throwInvalidResponse() =>
      throw const FormatException('Invalid moderation response.');
}
