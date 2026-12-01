import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studybuddy_app/core/errors/app_failure.dart';
import 'package:studybuddy_app/core/network/api_client.dart';
import 'package:studybuddy_app/core/storage/session_tokens.dart';
import 'package:studybuddy_app/core/storage/token_store.dart';
import 'package:studybuddy_app/features/admin/data/api_admin_repository.dart';

void main() {
  late _AdminAdapter adapter;
  late ApiClient client;
  late ApiAdminRepository repository;

  setUp(() async {
    adapter = _AdminAdapter();
    final tokens = SessionTokens(_MemoryTokenStore());
    await tokens.save(
      accessToken: 'admin-access',
      refreshToken: 'admin-refresh',
    );
    client = ApiClient(
      tokens: tokens,
      baseUrl: 'https://studybuddy.test',
      adapter: adapter,
    );
    repository = ApiAdminRepository(client: client);
  });

  tearDown(() => client.close());

  test(
    'uses the documented dispute list, detail, and resolution contracts',
    () async {
      final page = await repository.disputes(page: 2, status: 'OPEN');
      expect(page.items.single.type, 'CONTEST_HELD');
      expect(adapter.calls.first.path, '/api/admin/disputes');
      expect(adapter.calls.first.query, {
        'page': 2,
        'limit': 20,
        'status': 'OPEN',
      });
      expect(adapter.calls.first.authorization, 'Bearer admin-access');

      final detail = await repository.dispute('670000000000000000000001');
      expect(detail.learner?['email'], 'learner@example.test');
      expect(detail.session['status'], 'DISPUTED');

      final resolved = await repository.resolveDispute(
        id: '670000000000000000000001',
        outcome: 'HELD',
        rationale: ' Evidence reviewed. ',
      );
      expect(resolved.status, 'RESOLVED');
      expect(
        adapter.calls.last.path,
        '/api/admin/disputes/670000000000000000000001/resolve',
      );
      expect(adapter.calls.last.body, {
        'outcome': 'HELD',
        'rationale': 'Evidence reviewed.',
      });
    },
  );

  test(
    'uses only documented public tutor/review reads and admin mutations',
    () async {
      final tutors = await repository.tutors(page: 1);
      expect(tutors.items.single.displayName, 'Alex Tutor');
      expect(adapter.calls.last.path, '/api/tutors');
      expect(adapter.calls.last.query, {
        'page': 1,
        'limit': 20,
        'sort': 'name_asc',
      });

      final reviews = await repository.tutorReviews(
        tutorId: '670000000000000000000003',
        page: 1,
      );
      expect(reviews.items.single.rating, 5);
      expect(
        adapter.calls.last.path,
        '/api/tutors/670000000000000000000003/reviews',
      );
      expect(reviews.items.single.id, isNotEmpty);

      await repository.suspendTutor(
        id: '670000000000000000000003',
        reason: 'Repeated reports',
      );
      expect(
        adapter.calls.last.path,
        '/api/admin/tutors/670000000000000000000003/suspend',
      );
      expect(adapter.calls.last.body, {'reason': 'Repeated reports'});

      await repository.restoreTutor('670000000000000000000003');
      expect(
        adapter.calls.last.path,
        '/api/admin/tutors/670000000000000000000003/restore',
      );
      expect(adapter.calls.last.body, isNull);

      await repository.hideReview(
        id: '670000000000000000000004',
        reason: 'Personal information',
      );
      expect(
        adapter.calls.last.path,
        '/api/admin/reviews/670000000000000000000004/hide',
      );
      expect(adapter.calls.last.body, {'reason': 'Personal information'});

      await repository.restoreReview('670000000000000000000004');
      expect(
        adapter.calls.last.path,
        '/api/admin/reviews/670000000000000000000004/restore',
      );
      expect(adapter.calls.last.body, isNull);
    },
  );

  test('maps forbidden responses through the shared failure mapper', () async {
    adapter.forbidden = true;
    await expectLater(
      repository.disputes(page: 1),
      throwsA(
        isA<AppFailure>().having(
          (failure) => failure.kind,
          'kind',
          FailureKind.forbidden,
        ),
      ),
    );
  });
}

class _AdminAdapter implements HttpClientAdapter {
  final calls = <_RequestRecord>[];
  bool forbidden = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls.add(
      _RequestRecord(
        path: options.path,
        method: options.method,
        query: Map<String, Object?>.from(options.queryParameters),
        body: options.data is Map
            ? Map<String, Object?>.from(options.data as Map)
            : null,
        authorization: options.headers['Authorization'] as String?,
      ),
    );
    if (forbidden) {
      return _json({
        'error': {
          'code': 'FORBIDDEN',
          'message': 'Administrator access is required.',
          'status': 403,
          'details': [],
        },
      }, status: 403);
    }
    final path = options.path;
    if (path == '/api/admin/disputes') {
      return _json({
        'items': [_disputeJson()],
        'page': 2,
        'limit': 20,
        'total': 1,
      });
    }
    if (path.endsWith('/resolve')) {
      return _json({..._disputeJson(), 'status': 'RESOLVED'});
    }
    if (path == '/api/admin/disputes/670000000000000000000001') {
      return _json({
        ..._disputeJson(),
        'session': {
          'id': '670000000000000000000002',
          'status': 'DISPUTED',
          'startAt': '2026-11-29T09:00:00.000Z',
          'endAt': '2026-11-29T10:00:00.000Z',
          'timeZone': 'Europe/Paris',
        },
        'context': {
          'learner': {
            'id': '670000000000000000000005',
            'fullName': 'Learner Name',
            'email': 'learner@example.test',
          },
          'tutor': {
            'profileId': '670000000000000000000003',
            'displayName': 'Alex Tutor',
            'userId': '670000000000000000000006',
            'fullName': 'Tutor Name',
            'email': 'tutor@example.test',
          },
          'subject': {'id': '670000000000000000000007', 'name': 'Mathematics'},
        },
      });
    }
    if (path == '/api/tutors') {
      return _json({
        'items': [
          {
            'id': '670000000000000000000003',
            'displayName': 'Alex Tutor',
            'bio': 'Tutor profile.',
            'universityId': null,
            'averageRating': 4.5,
            'reviewCount': 3,
          },
        ],
        'page': 1,
        'limit': 20,
        'total': 1,
      });
    }
    if (path.endsWith('/reviews') && options.method == 'GET') {
      return _json({
        'items': [
          {
            'id': '670000000000000000000004',
            'rating': 5,
            'createdAt': '2026-11-29T10:00:00.000Z',
          },
        ],
        'page': 1,
        'limit': 20,
        'total': 1,
      });
    }
    if (path.contains('/admin/tutors/') && path.endsWith('/restore')) {
      return _json({
        'id': '670000000000000000000003',
        'status': 'ACTIVE',
        'moderationHistory': [],
      });
    }
    if (path.contains('/admin/tutors/')) {
      return _json({
        'id': '670000000000000000000003',
        'status': 'SUSPENDED',
        'moderationHistory': [],
      });
    }
    if (path.endsWith('/hide')) {
      return _json({
        'id': '670000000000000000000004',
        'rating': 5,
        'isHidden': true,
        'moderationHistory': [],
      });
    }
    if (path.endsWith('/restore')) {
      return _json({
        'id': '670000000000000000000004',
        'rating': 5,
        'isHidden': false,
        'moderationHistory': [],
      });
    }
    throw StateError('Unexpected API request: ${options.method} $path');
  }

  static Map<String, Object?> _disputeJson() => {
    'id': '670000000000000000000001',
    'sessionId': '670000000000000000000002',
    'openedBy': '670000000000000000000005',
    'type': 'CONTEST_HELD',
    'reason': 'The session did not take place.',
    'status': 'OPEN',
    'priorSessionStatus': 'HELD',
    'createdAt': '2026-11-29T10:00:00.000Z',
    'updatedAt': '2026-11-29T10:00:00.000Z',
  };

  static ResponseBody _json(Object body, {int status = 200}) =>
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

class _RequestRecord {
  const _RequestRecord({
    required this.path,
    required this.method,
    required this.query,
    required this.body,
    required this.authorization,
  });

  final String path;
  final String method;
  final Map<String, Object?> query;
  final Map<String, Object?>? body;
  final String? authorization;
}

class _MemoryTokenStore implements TokenStore {
  String? value;

  @override
  Future<void> clear() async => value = null;

  @override
  Future<String?> readRefreshToken() async => value;

  @override
  Future<void> writeRefreshToken(String token) async => value = token;
}
