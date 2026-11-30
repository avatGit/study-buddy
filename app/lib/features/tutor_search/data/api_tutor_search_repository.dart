import 'package:dio/dio.dart';

import '../../../core/errors/failure_mapper.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_paths.dart';
import '../domain/tutor.dart';
import '../domain/tutor_search_repository.dart';
import 'tutor_dto.dart';

class ApiTutorSearchRepository implements TutorSearchRepository {
  ApiTutorSearchRepository({required ApiClient client}) : _client = client;

  final ApiClient _client;

  @override
  Future<TutorPage> searchTutors({
    required int page,
    required TutorSearchFilters filters,
  }) async {
    try {
      final response = await _client.dio.get<Object?>(
        ApiPaths.tutors,
        queryParameters: {
          'page': page,
          'limit': 20,
          if (filters.subjectId != null) 'subjectId': filters.subjectId,
          if (filters.minRating != null) 'minRating': filters.minRating,
          if (filters.dayOfWeek != null) 'dayOfWeek': filters.dayOfWeek,
        },
      );
      final body = response.data;
      if (body is! Map || body['items'] is! List) {
        throw const FormatException('Invalid tutor search response');
      }
      return TutorPage(
        items: (body['items'] as List)
            .whereType<Map>()
            .map((json) => TutorDto(json).toCard())
            .toList(growable: false),
        page: _integer(body['page']),
        limit: _integer(body['limit']),
        total: _integer(body['total']),
      );
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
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
          queryParameters: {'page': page, 'limit': 100, 'scope': 'all'},
        );
        final body = response.data;
        if (body is! Map || body['items'] is! List || body['total'] is! num) {
          throw const FormatException('Invalid subject list response');
        }
        final currentItems = (body['items'] as List)
            .whereType<Map>()
            .map((json) => SubjectDto(json).toEntity())
            .toList(growable: false);
        items.addAll(currentItems);
        total = _integer(body['total']);
        if (currentItems.isEmpty) break;
        page++;
      } while (items.length < total);
      return List.unmodifiable(items);
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  @override
  Future<List<UniversityOption>> universities() async {
    try {
      final universities = <UniversityOption>[];
      var page = 1;
      var total = 0;
      do {
        final response = await _client.dio.get<Object?>(
          ApiPaths.universities,
          queryParameters: {'page': page, 'limit': 100},
        );
        final body = response.data;
        if (body is! Map || body['items'] is! List || body['total'] is! num) {
          throw const FormatException('Invalid university list response');
        }
        final items = (body['items'] as List)
            .whereType<Map>()
            .map((item) {
              final id = item['id'];
              final name = item['name'];
              if (id is! String || name is! String) {
                throw const FormatException('Invalid university item');
              }
              return UniversityOption(id: id, name: name);
            })
            .toList(growable: false);
        universities.addAll(items);
        total = _integer(body['total']);
        if (items.isEmpty) break;
        page++;
      } while (universities.length < total);
      return List.unmodifiable(universities);
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  @override
  Future<TutorProfile> tutorProfile(String id) async {
    try {
      final response = await _client.dio.get<Object?>(
        ApiPaths.tutorProfile(id),
      );
      if (response.data is! Map) {
        throw const FormatException('Invalid tutor profile response');
      }
      return TutorDto(response.data as Map).toProfile();
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  static int _integer(Object? value) => value is num ? value.toInt() : 0;
}
