import 'package:dio/dio.dart';

import '../../../core/errors/failure_mapper.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_paths.dart';
import '../../tutor_search/domain/tutor.dart';
import '../domain/tutor_profile_repository.dart';

class ApiTutorProfileRepository implements TutorProfileRepository {
  ApiTutorProfileRepository({required ApiClient client}) : _client = client;
  final ApiClient _client;

  @override
  Future<OwnedTutorProfile?> existingProfile() async {
    try {
      final response = await _client.dio.get<Object?>(ApiPaths.myTutorProfile);
      return _profile(_map(response.data));
    } on DioException catch (error) {
      if (error.response?.statusCode == 404) return null;
      throw mapDioFailure(error);
    }
  }

  @override
  Future<OwnedTutorProfile> myProfile({required String displayName}) async {
    final existing = await existingProfile();
    return existing ??
        saveProfile(
          displayName: displayName,
          bio: '',
          studyLevel: TutorStudyLevel.licence,
        );
  }

  @override
  Future<List<SubjectOption>> subjects() async {
    try {
      final items = <SubjectOption>[];
      var page = 1;
      var total = 0;
      do {
        final response = await _client.dio.get<Object?>(
          ApiPaths.subjects,
          queryParameters: {'page': page, 'limit': 100},
        );
        final body = _map(response.data);
        final raw = body['items'];
        if (raw is! List) {
          throw const FormatException('Invalid subjects response');
        }
        items.addAll(
          raw.whereType<Map>().map(
            (item) => SubjectOption(
              id: _str(item, 'id'),
              name: _str(item, 'name'),
              code: item['code'] as String?,
            ),
          ),
        );
        total = body['total'] is num
            ? (body['total'] as num).toInt()
            : items.length;
        page++;
      } while (items.length < total);
      return List.unmodifiable(items);
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  @override
  Future<List<WeeklyAvailability>> availabilities() async {
    try {
      final body = _map(
        (await _client.dio.get<Object?>(ApiPaths.myTutorAvailabilities)).data,
      );
      final raw = body['items'];
      if (raw is! List) {
        throw const FormatException('Invalid availability response');
      }
      return raw
          .whereType<Map>()
          .map(
            (item) => WeeklyAvailability(
              id: _str(item, 'id'),
              dayOfWeek: (item['dayOfWeek'] as num).toInt(),
              startTime: _str(item, 'startTime'),
              endTime: _str(item, 'endTime'),
              timeZone: _str(item, 'timeZone'),
            ),
          )
          .toList(growable: false);
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  @override
  Future<List<AvailabilityException>> exceptions() async {
    try {
      final body = _map(
        (await _client.dio.get<Object?>(ApiPaths.myTutorExceptions)).data,
      );
      final raw = body['items'];
      if (raw is! List) {
        throw const FormatException('Invalid exceptions response');
      }
      return raw.whereType<Map>().map(_exception).toList(growable: false);
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  @override
  Future<OwnedTutorProfile> saveProfile({
    required String displayName,
    required String bio,
    required TutorStudyLevel studyLevel,
    String? universityId,
  }) async {
    try {
      final response = await _client.dio.put<Object?>(
        ApiPaths.myTutorProfile,
        data: {
          'displayName': displayName.trim(),
          'bio': bio.trim(),
          'studyLevel': studyLevel.wireValue,
          'universityId': ?universityId,
        },
      );
      return _profile(_map(response.data));
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  @override
  Future<OwnedTutorProfile> saveSubjects(
    List<String> subjectIds, {
    List<String> customSubjects = const [],
  }) async {
    try {
      final response = await _client.dio.put<Object?>(
        ApiPaths.myTutorSubjects,
        data: {'subjectIds': subjectIds, 'customSubjects': customSubjects},
      );
      return _profile(_map(response.data));
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  @override
  Future<WeeklyAvailability> addAvailability({
    required int dayOfWeek,
    required String startTime,
    required String endTime,
    required String timeZone,
  }) async {
    try {
      final response = await _client.dio.post<Object?>(
        ApiPaths.myTutorAvailabilities,
        data: {
          'dayOfWeek': dayOfWeek,
          'startTime': startTime,
          'endTime': endTime,
          'timeZone': timeZone,
        },
      );
      final item = _map(response.data);
      return WeeklyAvailability(
        id: _str(item, 'id'),
        dayOfWeek: (item['dayOfWeek'] as num).toInt(),
        startTime: _str(item, 'startTime'),
        endTime: _str(item, 'endTime'),
        timeZone: _str(item, 'timeZone'),
      );
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  @override
  Future<void> deleteAvailability(String id) async {
    try {
      await _client.dio.delete<Object?>(
        '${ApiPaths.myTutorAvailabilities}/$id',
      );
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  @override
  Future<WeeklyAvailability> updateAvailability(
    String id, {
    required String startTime,
    required String endTime,
  }) async {
    try {
      final response = await _client.dio.patch<Object?>(
        '${ApiPaths.myTutorAvailabilities}/$id',
        data: {'startTime': startTime, 'endTime': endTime},
      );
      final item = _map(response.data);
      return WeeklyAvailability(
        id: _str(item, 'id'),
        dayOfWeek: (item['dayOfWeek'] as num).toInt(),
        startTime: _str(item, 'startTime'),
        endTime: _str(item, 'endTime'),
        timeZone: _str(item, 'timeZone'),
      );
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  @override
  Future<AvailabilityException> addException({
    required String date,
    required String kind,
    required String timeZone,
    String? startTime,
    String? endTime,
  }) async {
    try {
      final response = await _client.dio.post<Object?>(
        ApiPaths.myTutorExceptions,
        data: {
          'date': date,
          'kind': kind,
          'timeZone': timeZone,
          if (kind == 'BLOCK_TIME') 'startTime': startTime,
          if (kind == 'BLOCK_TIME') 'endTime': endTime,
        },
      );
      return _exception(_map(response.data));
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  @override
  Future<void> deleteException(String id) async {
    try {
      await _client.dio.delete<Object?>('${ApiPaths.myTutorExceptions}/$id');
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  @override
  Future<AvailabilityException> updateException(
    String id, {
    required String date,
    String? startTime,
    String? endTime,
  }) async {
    try {
      final currentKind = startTime == null ? 'BLOCK_DAY' : 'BLOCK_TIME';
      final response = await _client.dio.patch<Object?>(
        '${ApiPaths.myTutorExceptions}/$id',
        data: {
          'date': date,
          if (currentKind == 'BLOCK_TIME') 'startTime': startTime,
          if (currentKind == 'BLOCK_TIME') 'endTime': endTime,
        },
      );
      return _exception(_map(response.data));
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  @override
  Future<OwnedTutorProfile> publish() async {
    try {
      return _profile(
        _map(
          (await _client.dio.post<Object?>(
            ApiPaths.publishMyTutorProfile,
          )).data,
        ),
      );
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  @override
  Future<OwnedTutorProfile> unpublish() async {
    try {
      return _profile(
        _map(
          (await _client.dio.post<Object?>(
            ApiPaths.unpublishMyTutorProfile,
          )).data,
        ),
      );
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  static Map _map(Object? value) {
    if (value is Map) return value;
    throw const FormatException('Invalid API response');
  }

  static String _str(Map value, String key) {
    final result = value[key];
    if (result is String) return result;
    throw FormatException('Missing $key');
  }

  static OwnedTutorProfile _profile(Map json) => OwnedTutorProfile(
    id: _str(json, 'id'),
    displayName: _str(json, 'displayName'),
    bio: _str(json, 'bio'),
    universityId: json['universityId'] as String?,
    subjectIds: (json['subjectIds'] as List? ?? const [])
        .whereType<String>()
        .toList(growable: false),
    customSubjects: (json['customSubjects'] as List? ?? const [])
        .whereType<String>()
        .toList(growable: false),
    status: TutorProfileStatusWire.parse(json['status']),
    studyLevel: TutorStudyLevelWire.parse(json['studyLevel']),
  );
  static AvailabilityException _exception(Map json) => AvailabilityException(
    id: _str(json, 'id'),
    date: _str(json, 'date'),
    kind: _str(json, 'kind'),
    timeZone: _str(json, 'timeZone'),
    startTime: json['startTime'] as String?,
    endTime: json['endTime'] as String?,
  );
}
