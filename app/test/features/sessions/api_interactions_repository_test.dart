import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studybuddy_app/core/network/api_client.dart';
import 'package:studybuddy_app/core/storage/session_tokens.dart';
import 'package:studybuddy_app/core/storage/token_store.dart';
import 'package:studybuddy_app/features/sessions/data/api_interactions_repository.dart';

void main() {
  test(
    'uses the documented request response and role-scoped list queries',
    () async {
      final adapter = _InteractionsAdapter();
      final client = ApiClient(
        tokens: SessionTokens(_MemoryTokenStore()),
        adapter: adapter,
      );
      addTearDown(client.close);
      final repository = ApiInteractionsRepository(client: client);

      final created = await repository.createRequest(
        tutorProfileId: 'tutor-profile-1',
        subjectId: 'subject-1',
        startAt: DateTime.utc(2027, 1, 1, 10),
        endAt: DateTime.utc(2027, 1, 1, 11),
        timeZone: 'UTC',
      );
      final asLearner = await repository.requests(role: 'learner');
      final asTutor = await repository.requests(role: 'tutor');
      await repository.sessions(refresh: true);

      expect(created.id, 'request-1');
      expect(created.status, 'PENDING');
      expect(asLearner.single.id, 'request-1');
      expect(asTutor.single.id, 'request-1');
      expect(adapter.requestQueries.map((query) => query['role']).toList(), [
        'learner',
        'tutor',
      ]);
      expect(
        adapter.requestQueries.every((query) => !query.containsKey('status')),
        isTrue,
      );
      expect(adapter.sessionQuery, {'page': 1, 'limit': 100});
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

class _InteractionsAdapter implements HttpClientAdapter {
  final requestQueries = <Map<String, dynamic>>[];
  Map<String, Object?>? _request;
  Map<String, dynamic>? sessionQuery;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.path == '/api/session-requests' && options.method == 'POST') {
      _request = _requestJson;
      return _json(_request!, status: 201);
    }
    if (options.path == '/api/session-requests' && options.method == 'GET') {
      requestQueries.add(Map.of(options.queryParameters));
      final items = _request == null ? <Object>[] : [_request!];
      return _json({
        'items': items,
        'page': 1,
        'limit': 100,
        'total': items.length,
      });
    }
    if (options.path == '/api/sessions' && options.method == 'GET') {
      sessionQuery = Map.of(options.queryParameters);
      return _json({'items': <Object>[], 'page': 1, 'limit': 100, 'total': 0});
    }
    throw StateError('Unexpected ${options.method} ${options.path}');
  }

  Map<String, Object?> get _requestJson => {
    'id': 'request-1',
    'learnerId': 'learner-1',
    'tutorProfileId': 'tutor-profile-1',
    'subjectId': 'subject-1',
    'startAt': '2027-01-01T10:00:00.000Z',
    'endAt': '2027-01-01T11:00:00.000Z',
    'timeZone': 'UTC',
    'status': 'PENDING',
    'expiresAt': '2027-01-03T10:00:00.000Z',
    'createdAt': '2026-11-29T10:00:00.000Z',
    'updatedAt': '2026-11-29T10:00:00.000Z',
  };

  ResponseBody _json(Object body, {int status = 200}) =>
      ResponseBody.fromString(
        jsonEncode(body),
        status,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );

  @override
  void close({bool force = false}) {}
}
