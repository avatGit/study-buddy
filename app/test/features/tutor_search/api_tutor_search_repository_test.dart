import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studybuddy_app/core/network/api_client.dart';
import 'package:studybuddy_app/core/storage/session_tokens.dart';
import 'package:studybuddy_app/core/storage/token_store.dart';
import 'package:studybuddy_app/features/tutor_search/data/api_tutor_search_repository.dart';
import 'package:studybuddy_app/features/tutor_search/domain/tutor.dart';

void main() {
  test(
    'search sends only documented filters and maps the tutor card',
    () async {
      final adapter = _TutorAdapter();
      final client = ApiClient(
        tokens: SessionTokens(_MemoryTokenStore()),
        baseUrl: 'https://studybuddy.test',
        adapter: adapter,
      );
      final repository = ApiTutorSearchRepository(client: client);

      final result = await repository.searchTutors(
        page: 2,
        filters: const TutorSearchFilters(
          subjectId: '670000000000000000000002',
          minRating: 4.5,
          dayOfWeek: 4,
        ),
      );

      expect(adapter.searchQuery, {
        'page': 2,
        'limit': 20,
        'subjectId': '670000000000000000000002',
        'minRating': 4.5,
        'dayOfWeek': 4,
      });
      expect(result.total, 1);
      expect(result.items.single.displayName, 'Maya Lin');
      expect(result.items.single.averageRating, 4.9);
      client.close();
    },
  );

  test(
    'profile maps weekly availability without assuming review fields',
    () async {
      final adapter = _TutorAdapter();
      final client = ApiClient(
        tokens: SessionTokens(_MemoryTokenStore()),
        baseUrl: 'https://studybuddy.test',
        adapter: adapter,
      );
      final repository = ApiTutorSearchRepository(client: client);

      final profile = await repository.tutorProfile('670000000000000000000021');

      expect(profile.availabilities.single.dayOfWeek, 4);
      expect(profile.averageRating, isNull);
      expect(profile.reviewCount, isNull);
      client.close();
    },
  );

  test(
    'loads subjects from all university scopes for tutor discovery',
    () async {
      final adapter = _TutorAdapter();
      final client = ApiClient(
        tokens: SessionTokens(_MemoryTokenStore()),
        baseUrl: 'https://studybuddy.test',
        adapter: adapter,
      );
      final repository = ApiTutorSearchRepository(client: client);

      final subjects = await repository.subjects();

      expect(adapter.subjectQuery, {'page': 1, 'limit': 100, 'scope': 'all'});
      expect(subjects.single.name, 'Physique');
      client.close();
    },
  );
}

class _MemoryTokenStore implements TokenStore {
  @override
  Future<String?> readRefreshToken() async => null;

  @override
  Future<void> writeRefreshToken(String token) async {}

  @override
  Future<void> clear() async {}
}

class _TutorAdapter implements HttpClientAdapter {
  Map<String, dynamic>? searchQuery;
  Map<String, dynamic>? subjectQuery;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.path == '/api/universities') {
      return _json({
        'items': [
          {'id': 'university-1', 'name': 'Université de test'},
        ],
        'page': 1,
        'limit': 100,
        'total': 1,
      });
    }
    if (options.path == '/api/subjects') {
      subjectQuery = Map.from(options.queryParameters);
      return _json({
        'items': [
          {'id': 'subject-1', 'name': 'Physique'},
        ],
        'page': 1,
        'limit': 100,
        'total': 1,
      });
    }
    if (options.path == '/api/tutors') {
      searchQuery = Map.from(options.queryParameters);
      return _json({
        'items': [
          {
            'id': '670000000000000000000021',
            'displayName': 'Maya Lin',
            'bio': 'Tutrice en mathématiques',
            'universityId': null,
            'subjects': [
              {'id': 'subject-1', 'name': 'Algèbre', 'code': 'MATH'},
            ],
            'averageRating': 4.9,
            'reviewCount': 24,
          },
        ],
        'page': 2,
        'limit': 20,
        'total': 1,
      });
    }
    return _json({
      'id': '670000000000000000000021',
      'displayName': 'Maya Lin',
      'bio': 'Tutrice en mathématiques',
      'universityId': null,
      'subjects': [
        {'id': 'subject-1', 'name': 'Algèbre', 'code': 'MATH'},
      ],
      'availabilities': [
        {
          'id': 'slot-1',
          'dayOfWeek': 4,
          'startTime': '14:00',
          'endTime': '17:00',
          'timeZone': 'Africa/Ouagadougou',
        },
      ],
    });
  }

  ResponseBody _json(Object value) => ResponseBody.fromString(
    jsonEncode(value),
    200,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );

  @override
  void close({bool force = false}) {}
}
