import 'package:dio/dio.dart';

import '../../../core/errors/failure_mapper.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_paths.dart';
import '../../../core/storage/session_tokens.dart';
import '../../../core/errors/app_failure.dart';
import '../domain/auth_repository.dart';
import '../domain/study_user.dart';
import 'auth_dto.dart';

class ApiAuthRepository implements AuthRepository {
  ApiAuthRepository({required ApiClient client, required SessionTokens tokens})
    : _client = client,
      _tokens = tokens;

  final ApiClient _client;
  final SessionTokens _tokens;

  @override
  Future<StudyUser?> restoreSession() async {
    final refreshToken = await _tokens.refreshToken;
    if (refreshToken == null || refreshToken.isEmpty) return null;
    if (_tokens.accessToken == null && !await _client.refreshSession()) {
      return null;
    }
    try {
      return await currentUser();
    } on AppFailure catch (failure) {
      if (failure.kind == FailureKind.unauthenticated) return null;
      rethrow;
    }
  }

  @override
  Future<StudyUser> currentUser() async {
    try {
      final response = await _client.dio.get<Object?>(ApiPaths.currentUser);
      final body = response.data;
      if (body is! Map || body['user'] is! Map) {
        throw const FormatException('Invalid current user response');
      }
      return StudyUserDto.fromJson(body['user'] as Map).toEntity();
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  @override
  Future<StudyUser> updateFullName({required String fullName}) async {
    try {
      final response = await _client.dio.patch<Object?>(
        ApiPaths.updateCurrentUser,
        data: {'fullName': fullName.trim()},
      );
      final body = response.data;
      if (body is! Map || body['user'] is! Map) {
        throw const FormatException('Invalid current user response');
      }
      return StudyUserDto.fromJson(body['user'] as Map).toEntity();
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  @override
  Future<StudyUser> uploadAvatar({
    required List<int> bytes,
    required String filename,
    required String mimeType,
    void Function(int sent, int total)? onSendProgress,
  }) async {
    try {
      final response = await _client.dio.put<Object?>(
        ApiPaths.currentUserAvatar,
        data: FormData.fromMap({
          'avatar': MultipartFile.fromBytes(
            bytes,
            filename: filename,
            contentType: DioMediaType.parse(mimeType),
          ),
        }),
        options: Options(contentType: Headers.multipartFormDataContentType),
        onSendProgress: onSendProgress,
      );
      final body = response.data;
      if (body is! Map || body['user'] is! Map) {
        throw const FormatException('Invalid current user response');
      }
      return StudyUserDto.fromJson(body['user'] as Map).toEntity();
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  @override
  Future<StudyUser> removeAvatar() async {
    try {
      await _client.dio.delete<void>(ApiPaths.currentUserAvatar);
      return await currentUser();
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    try {
      await _client.dio.post<void>(
        ApiPaths.changeCurrentPassword,
        data: {'currentPassword': currentPassword, 'newPassword': newPassword},
      );
      _client.cancelPendingRequests();
      await _tokens.clear();
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  @override
  Future<StudyUser> login({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _client.dio.post<Object?>(
        ApiPaths.login,
        data: {'email': email.trim(), 'password': password},
      );
      final dto = AuthDto.fromJson(response.data as Map);
      await _tokens.save(
        accessToken: dto.accessToken,
        refreshToken: dto.refreshToken,
      );
      return dto.user;
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  @override
  Future<StudyUser> register({
    required String fullName,
    required String email,
    required String password,
    String? universityId,
  }) async {
    try {
      final normalizedUniversityId = universityId?.trim();
      final data = <String, Object?>{
        'fullName': fullName.trim(),
        'email': email.trim(),
        'password': password,
        'universityId': ?normalizedUniversityId,
      };
      final response = await _client.dio.post<Object?>(
        ApiPaths.register,
        data: data,
      );
      final dto = AuthDto.fromJson(response.data as Map);
      await _tokens.save(
        accessToken: dto.accessToken,
        refreshToken: dto.refreshToken,
      );
      return dto.user;
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  @override
  Future<void> logout() async {
    _client.cancelPendingRequests();
    try {
      await _client.dio.post<void>(ApiPaths.logout);
    } on DioException catch (error) {
      throw mapDioFailure(error);
    } finally {
      await _tokens.clear();
    }
  }

  @override
  Future<List<UniversityOption>> universities() async {
    try {
      const pageSize = 100;
      final universities = <UniversityOption>[];
      var page = 1;
      var total = 0;
      do {
        final response = await _client.dio.get<Object?>(
          ApiPaths.universities,
          queryParameters: {'page': page, 'limit': pageSize},
        );
        final body = response.data;
        if (body is! Map || body['items'] is! List || body['total'] is! num) {
          throw const FormatException('Invalid university list response');
        }
        final items = (body['items'] as List)
            .whereType<Map>()
            .map(UniversityDto.fromJson)
            .map((dto) => dto.toEntity())
            .toList(growable: false);
        universities.addAll(items);
        total = (body['total'] as num).toInt();
        if (items.isEmpty) break;
        page++;
      } while (universities.length < total);
      return List.unmodifiable(universities);
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }
}
