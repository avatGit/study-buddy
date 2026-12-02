import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studybuddy_app/core/network/api_client.dart';
import 'package:studybuddy_app/core/storage/session_tokens.dart';
import 'package:studybuddy_app/core/storage/token_store.dart';
import 'package:studybuddy_app/features/notifications/data/api_push_installation_repository.dart';

void main() {
  test(
    'registers and removes an FID in the JSON body without a user ID',
    () async {
      final adapter = _PushInstallationAdapter();
      final client = ApiClient(
        tokens: SessionTokens(_MemoryTokenStore()),
        baseUrl: 'https://studybuddy.test',
        adapter: adapter,
      );
      final repository = ApiPushInstallationRepository(client: client);

      await repository.register('c12345678901234567890A');
      await repository.remove('c12345678901234567890A');

      expect(adapter.requests, hasLength(2));
      expect(adapter.requests[0].$1, 'POST');
      expect(adapter.requests[0].$2, '/api/push-installations');
      expect(adapter.requests[0].$3, {'fid': 'c12345678901234567890A'});
      expect(adapter.requests[1].$1, 'DELETE');
      expect(adapter.requests[1].$2, '/api/push-installations');
      expect(adapter.requests[1].$3, {'fid': 'c12345678901234567890A'});
      expect(
        adapter.requests.every((request) => !request.$3.containsKey('userId')),
        isTrue,
      );
      client.close();
    },
  );
}

class _PushInstallationAdapter implements HttpClientAdapter {
  final requests = <(String, String, Map<String, dynamic>)>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add((
      options.method,
      options.path,
      Map<String, dynamic>.from(options.data as Map),
    ));
    return ResponseBody.fromString('', 204);
  }

  @override
  void close({bool force = false}) {}
}

class _MemoryTokenStore implements TokenStore {
  @override
  Future<void> clear() async {}

  @override
  Future<String?> readRefreshToken() async => null;

  @override
  Future<void> writeRefreshToken(String token) async {}
}
