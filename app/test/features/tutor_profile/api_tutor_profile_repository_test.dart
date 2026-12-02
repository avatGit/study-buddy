import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studybuddy_app/core/network/api_client.dart';
import 'package:studybuddy_app/core/storage/session_tokens.dart';
import 'package:studybuddy_app/core/storage/token_store.dart';
import 'package:studybuddy_app/features/tutor_profile/data/api_tutor_profile_repository.dart';
import 'package:studybuddy_app/features/tutor_profile/domain/tutor_profile_repository.dart';

void main() {
  test('checking profile presence does not create a missing profile', () async {
    final adapter = _ProfileAdapter(missingProfile: true);
    final client = ApiClient(
      tokens: SessionTokens(_MemoryTokenStore()),
      baseUrl: 'https://studybuddy.test',
      adapter: adapter,
    );
    final repository = ApiTutorProfileRepository(client: client);

    expect(await repository.existingProfile(), isNull);
    expect(adapter.calls.map((call) => call.method), ['GET']);
    client.close();
  });

  test('sends documented tutor setup request paths and bodies', () async {
    final adapter = _ProfileAdapter();
    final client = ApiClient(
      tokens: SessionTokens(_MemoryTokenStore()),
      baseUrl: 'https://studybuddy.test',
      adapter: adapter,
    );
    final repository = ApiTutorProfileRepository(client: client);

    await repository.myProfile(displayName: 'Nikie');
    await repository.subjects();
    await repository.saveProfile(
      displayName: 'Nikie',
      bio: 'Tutor bio',
      studyLevel: TutorStudyLevel.master,
    );
    await repository.saveSubjects(
      ['subject-1'],
      customSubjects: ['Algorithmique avancée'],
    );
    await repository.addAvailability(
      dayOfWeek: 1,
      startTime: '09:00',
      endTime: '11:00',
      timeZone: 'Africa/Ouagadougou',
    );
    await repository.updateAvailability(
      'slot-1',
      startTime: '10:00',
      endTime: '12:00',
    );
    await repository.addException(
      date: '2027-02-01',
      kind: 'BLOCK_TIME',
      timeZone: 'Africa/Ouagadougou',
      startTime: '10:00',
      endTime: '11:00',
    );
    await repository.updateException(
      'exception-1',
      date: '2027-02-02',
      startTime: '11:00',
      endTime: '12:00',
    );
    await repository.publish();
    await repository.unpublish();

    expect(adapter.calls.map((call) => '${call.method} ${call.path}'), [
      'GET /api/tutors/me/profile',
      'GET /api/subjects',
      'PUT /api/tutors/me/profile',
      'PUT /api/tutors/me/subjects',
      'POST /api/tutors/me/availabilities',
      'PATCH /api/tutors/me/availabilities/slot-1',
      'POST /api/tutors/me/exceptions',
      'PATCH /api/tutors/me/exceptions/exception-1',
      'POST /api/tutors/me/publish',
      'POST /api/tutors/me/unpublish',
    ]);
    expect(adapter.calls[2].body, {
      'displayName': 'Nikie',
      'bio': 'Tutor bio',
      'studyLevel': 'MASTER',
    });
    expect(adapter.calls[3].body, {
      'subjectIds': ['subject-1'],
      'customSubjects': ['Algorithmique avancée'],
    });
    expect(adapter.calls[4].body, {
      'dayOfWeek': 1,
      'startTime': '09:00',
      'endTime': '11:00',
      'timeZone': 'Africa/Ouagadougou',
    });
    expect(adapter.calls[5].body, {'startTime': '10:00', 'endTime': '12:00'});
    expect(adapter.calls[6].body, {
      'date': '2027-02-01',
      'kind': 'BLOCK_TIME',
      'timeZone': 'Africa/Ouagadougou',
      'startTime': '10:00',
      'endTime': '11:00',
    });
    expect(adapter.calls[7].body, {
      'date': '2027-02-02',
      'startTime': '11:00',
      'endTime': '12:00',
    });
    expect(adapter.calls[8].body, isNull);
    client.close();
  });
}

class _Call {
  const _Call(this.method, this.path, this.body);
  final String method;
  final String path;
  final Object? body;
}

class _MemoryTokenStore implements TokenStore {
  @override
  Future<String?> readRefreshToken() async => null;
  @override
  Future<void> writeRefreshToken(String token) async {}
  @override
  Future<void> clear() async {}
}

class _ProfileAdapter implements HttpClientAdapter {
  _ProfileAdapter({this.missingProfile = false});

  final bool missingProfile;
  final calls = <_Call>[];
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final bytes = requestStream == null
        ? <int>[]
        : await requestStream.fold<List<int>>(
            [],
            (all, next) => all..addAll(next),
          );
    final body = bytes.isEmpty ? null : jsonDecode(utf8.decode(bytes));
    calls.add(_Call(options.method, options.path, body));
    if (missingProfile &&
        options.path == '/api/tutors/me/profile' &&
        options.method == 'GET') {
      return ResponseBody.fromString(
        jsonEncode({
          'error': {
            'code': 'NOT_FOUND',
            'message': 'Tutor profile was not found.',
            'status': 404,
          },
        }),
        404,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    final response = switch (options.path) {
      '/api/subjects' => {
        'items': [
          {'id': 'subject-1', 'name': 'Mathématiques'},
        ],
        'page': 1,
        'limit': 100,
        'total': 1,
      },
      '/api/tutors/me/availabilities' => {
        'id': 'slot-1',
        'dayOfWeek': 1,
        'startTime': '09:00',
        'endTime': '11:00',
        'timeZone': 'Africa/Ouagadougou',
      },
      '/api/tutors/me/exceptions' => {
        'id': 'exception-1',
        'date': '2027-02-01',
        'kind': 'BLOCK_TIME',
        'timeZone': 'Africa/Ouagadougou',
        'startTime': '10:00',
        'endTime': '11:00',
      },
      '/api/tutors/me/availabilities/slot-1' => {
        'id': 'slot-1',
        'dayOfWeek': 1,
        'startTime': '10:00',
        'endTime': '12:00',
        'timeZone': 'Africa/Ouagadougou',
      },
      '/api/tutors/me/exceptions/exception-1' => {
        'id': 'exception-1',
        'date': '2027-02-02',
        'kind': 'BLOCK_TIME',
        'timeZone': 'Africa/Ouagadougou',
        'startTime': '11:00',
        'endTime': '12:00',
      },
      _ => {
        'id': 'profile-1',
        'displayName': 'Nikie',
        'bio': 'Tutor bio',
        'universityId': null,
        'subjectIds': ['subject-1'],
        'status': options.path.endsWith('/unpublish') ? 'DRAFT' : 'ACTIVE',
      },
    };
    return ResponseBody.fromString(
      jsonEncode(response),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
