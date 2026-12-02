import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studybuddy_app/core/errors/app_failure.dart';
import 'package:studybuddy_app/core/network/api_client.dart';
import 'package:studybuddy_app/core/network/api_paths.dart';
import 'package:studybuddy_app/core/storage/session_tokens.dart';
import 'package:studybuddy_app/core/storage/token_store.dart';
import 'package:studybuddy_app/features/auth/data/api_auth_repository.dart';

class _MemoryTokenStore implements TokenStore {
  String? value;

  @override
  Future<String?> readRefreshToken() async => value;

  @override
  Future<void> writeRefreshToken(String token) async => value = token;

  @override
  Future<void> clear() async => value = null;
}

class _RequestAdapter implements HttpClientAdapter {
  Object? registrationBody;
  Object? nameUpdateBody;
  Object? passwordChangeBody;
  FormData? avatarUploadBody;
  RequestOptions? avatarUploadRequest;
  RequestOptions? avatarDeleteRequest;
  bool failNameUpdate = false;
  bool failPasswordChange = false;
  bool failLogout = false;
  RequestOptions? logoutRequest;
  final universityQueries = <Map<String, dynamic>>[];
  int universityCount = 1;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.path == ApiPaths.currentUserAvatar && options.method == 'PUT') {
      avatarUploadRequest = options;
      avatarUploadBody = options.data as FormData;
      return _json({
        'user': {
          'id': 'user-1',
          'fullName': 'Aïcha Diallo',
          'email': 'aicha@example.test',
          'role': 'USER',
          'universityId': null,
          'avatarUrl': 'https://res.cloudinary.com/test/avatar.webp',
        },
      });
    }
    if (options.path == ApiPaths.currentUserAvatar &&
        options.method == 'DELETE') {
      avatarDeleteRequest = options;
      return ResponseBody.fromString('', 204);
    }
    if (options.path == ApiPaths.currentUser && options.method == 'GET') {
      return _json({
        'user': {
          'id': 'user-1',
          'fullName': 'Aïcha Diallo',
          'email': 'aicha@example.test',
          'role': 'USER',
          'universityId': null,
          'avatarUrl': null,
        },
      });
    }
    if (options.path == '/api/auth/logout') {
      logoutRequest = options;
      if (failLogout) {
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        );
      }
      return ResponseBody.fromString('', 204);
    }
    if (options.path == ApiPaths.updateCurrentUser) {
      final body = options.data;
      nameUpdateBody = body is String ? jsonDecode(body) : body;
      if (failNameUpdate) {
        return _validationError('fullName', 'Name is required.');
      }
      return _json({
        'user': {
          'id': 'user-1',
          'fullName': 'Updated Name',
          'email': 'aicha@example.test',
          'role': 'USER',
          'universityId': null,
        },
      });
    }
    if (options.path == ApiPaths.changeCurrentPassword) {
      final body = options.data;
      passwordChangeBody = body is String ? jsonDecode(body) : body;
      if (failPasswordChange) {
        return _validationError(
          'currentPassword',
          'The current password is incorrect.',
        );
      }
      return ResponseBody.fromString('', 204);
    }
    if (options.path == '/api/auth/register') {
      final body = options.data;
      registrationBody = body is String ? jsonDecode(body) : body;
      return _json({
        'user': {
          'id': 'user-1',
          'fullName': 'Aïcha Diallo',
          'email': 'aicha@example.test',
          'role': 'USER',
          'universityId': '670000000000000000000001',
        },
        'accessToken': 'access-token',
        'refreshToken': 'refresh-token',
      });
    }
    final query = Map<String, dynamic>.from(options.queryParameters);
    universityQueries.add(query);
    final page = query['page'] as int;
    final start = (page - 1) * 100;
    final end = (start + 100).clamp(0, universityCount);
    return _json({
      'items': [
        for (var index = start; index < end; index++)
          {
            'id': (index + 1).toRadixString(16).padLeft(24, '0'),
            'name': 'Université ${index + 1}',
          },
      ],
      'page': page,
      'limit': 100,
      'total': universityCount,
    });
  }

  ResponseBody _json(Object body, {int status = 200}) =>
      ResponseBody.fromString(
        jsonEncode(body),
        status,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );

  ResponseBody _validationError(String path, String message) => _json({
    'error': {
      'code': 'VALIDATION_ERROR',
      'message': 'Request validation failed.',
      'status': 422,
      'details': [
        {'path': path, 'message': message},
      ],
    },
  }, status: 422);

  @override
  void close({bool force = false}) {}
}

void main() {
  test(
    'uploads multipart avatar and refetches the current user after deletion',
    () async {
      final tokens = SessionTokens(_MemoryTokenStore());
      await tokens.save(accessToken: 'access', refreshToken: 'refresh');
      final adapter = _RequestAdapter();
      final client = ApiClient(tokens: tokens, adapter: adapter);
      addTearDown(client.close);
      final repository = ApiAuthRepository(client: client, tokens: tokens);

      final uploaded = await repository.uploadAvatar(
        bytes: [1, 2, 3],
        filename: 'profile.png',
        mimeType: 'image/png',
      );
      expect(uploaded.avatarUrl, 'https://res.cloudinary.com/test/avatar.webp');
      expect(adapter.avatarUploadRequest?.path, ApiPaths.currentUserAvatar);
      expect(adapter.avatarUploadBody?.files.single.key, 'avatar');
      expect(
        adapter.avatarUploadBody?.files.single.value.filename,
        'profile.png',
      );
      expect(
        adapter.avatarUploadRequest?.headers['Authorization'],
        'Bearer access',
      );

      final removed = await repository.removeAvatar();
      expect(adapter.avatarDeleteRequest?.path, ApiPaths.currentUserAvatar);
      expect(removed.avatarUrl, isNull);
    },
  );

  test(
    'maps API validation failures and retains tokens after password failure',
    () async {
      final store = _MemoryTokenStore()..value = 'refresh';
      final tokens = SessionTokens(store);
      await tokens.save(accessToken: 'access', refreshToken: 'refresh');
      final adapter = _RequestAdapter()
        ..failNameUpdate = true
        ..failPasswordChange = true;
      final client = ApiClient(tokens: tokens, adapter: adapter);
      addTearDown(client.close);
      final repository = ApiAuthRepository(client: client, tokens: tokens);

      await expectLater(
        repository.updateFullName(fullName: 'Invalid'),
        throwsA(
          isA<AppFailure>().having(
            (failure) => failure.fieldErrors['fullName'],
            'full name error',
            'Saisis ton nom complet.',
          ),
        ),
      );
      await expectLater(
        repository.changePassword(
          currentPassword: 'wrong-password',
          newPassword: 'new-password-123',
        ),
        throwsA(
          isA<AppFailure>().having(
            (failure) => failure.fieldErrors['currentPassword'],
            'current password error',
            'Le mot de passe actuel est incorrect.',
          ),
        ),
      );
      expect(tokens.accessToken, 'access');
      expect(await tokens.refreshToken, 'refresh');
    },
  );

  test(
    'updates the name and clears local tokens after password success',
    () async {
      final store = _MemoryTokenStore();
      final tokens = SessionTokens(store);
      await tokens.save(accessToken: 'access', refreshToken: 'refresh');
      final adapter = _RequestAdapter();
      final client = ApiClient(tokens: tokens, adapter: adapter);
      addTearDown(client.close);
      final repository = ApiAuthRepository(client: client, tokens: tokens);

      final updated = await repository.updateFullName(
        fullName: '  Updated Name  ',
      );
      expect(updated.fullName, 'Updated Name');
      expect(adapter.nameUpdateBody, {'fullName': 'Updated Name'});
      expect(await tokens.refreshToken, 'refresh');

      await repository.changePassword(
        currentPassword: 'current-password',
        newPassword: 'new-password-123',
      );
      expect(adapter.passwordChangeBody, {
        'currentPassword': 'current-password',
        'newPassword': 'new-password-123',
      });
      expect(tokens.accessToken, isNull);
      expect(await tokens.refreshToken, isNull);
    },
  );

  test(
    'sends the API registration schema fields and optional university ID',
    () async {
      final tokens = SessionTokens(_MemoryTokenStore());
      final adapter = _RequestAdapter();
      final client = ApiClient(tokens: tokens, adapter: adapter);
      addTearDown(client.close);
      final repository = ApiAuthRepository(client: client, tokens: tokens);

      await repository.register(
        fullName: ' Aïcha Diallo ',
        email: ' aicha@example.test ',
        password: 'A secure password 123',
        universityId: '670000000000000000000001',
      );

      expect(adapter.registrationBody, {
        'fullName': 'Aïcha Diallo',
        'email': 'aicha@example.test',
        'password': 'A secure password 123',
        'universityId': '670000000000000000000001',
      });

      await repository.register(
        fullName: 'Aïcha Diallo',
        email: 'aicha@example.test',
        password: 'A secure password 123',
      );
      expect(adapter.registrationBody, {
        'fullName': 'Aïcha Diallo',
        'email': 'aicha@example.test',
        'password': 'A secure password 123',
      });
    },
  );

  test('loads every page of the university catalogue', () async {
    final tokens = SessionTokens(_MemoryTokenStore());
    final adapter = _RequestAdapter();
    adapter.universityCount = 101;
    final client = ApiClient(tokens: tokens, adapter: adapter);
    addTearDown(client.close);
    final repository = ApiAuthRepository(client: client, tokens: tokens);

    final options = await repository.universities();

    expect(adapter.universityQueries, [
      {'page': 1, 'limit': 100},
      {'page': 2, 'limit': 100},
    ]);
    expect(options, hasLength(101));
    expect(options.first.id, '000000000000000000000001');
    expect(options.first.name, 'Université 1');
    expect(options.last.name, 'Université 101');
  });

  for (final failLogout in [false, true]) {
    test(
      'logout clears local tokens when network fails: $failLogout',
      () async {
        final store = _MemoryTokenStore()..value = 'refresh-token';
        final tokens = SessionTokens(store);
        await tokens.save(
          accessToken: 'access-token',
          refreshToken: 'refresh-token',
        );
        final adapter = _RequestAdapter()..failLogout = failLogout;
        final client = ApiClient(tokens: tokens, adapter: adapter);
        addTearDown(client.close);
        final repository = ApiAuthRepository(client: client, tokens: tokens);

        if (failLogout) {
          await expectLater(repository.logout(), throwsA(isA<Object>()));
        } else {
          await repository.logout();
        }

        expect(
          adapter.logoutRequest?.headers['Authorization'],
          'Bearer access-token',
        );
        expect(tokens.accessToken, isNull);
        expect(await tokens.refreshToken, isNull);
      },
    );
  }
}
