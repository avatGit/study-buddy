import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studybuddy_app/core/network/api_client.dart';
import 'package:studybuddy_app/core/storage/session_tokens.dart';
import 'package:studybuddy_app/core/storage/token_store.dart';
import 'package:studybuddy_app/features/notifications/presentation/notifications_page.dart';
import 'package:studybuddy_app/features/sessions/data/api_interactions_repository.dart';

void main() {
  late _NotificationAdapter adapter;
  late ApiClient client;
  late ApiInteractionsRepository repository;
  late NotificationsBloc bloc;

  setUp(() {
    adapter = _NotificationAdapter();
    client = ApiClient(
      tokens: SessionTokens(_MemoryTokenStore()),
      baseUrl: 'https://studybuddy.test',
      adapter: adapter,
    );
    repository = ApiInteractionsRepository(client: client);
    bloc = NotificationsBloc(repository);
  });

  tearDown(() async {
    await bloc.close();
    client.close();
  });

  test(
    'passes read filter and page to API and appends the requested page',
    () async {
      bloc.add(const LoadNotifications(read: false));
      await bloc.stream.firstWhere((state) => state.items.isNotEmpty);
      bloc.add(const LoadNotifications(read: false, page: 2));
      final pageTwo = await bloc.stream.firstWhere((state) => state.page == 2);
      expect(pageTwo.items.map((item) => item.id), [
        'notification-1',
        'notification-2',
      ]);
      expect(adapter.queries, [
        {'page': 1, 'limit': 20, 'read': false},
        {'page': 2, 'limit': 20, 'read': false},
      ]);
    },
  );

  test('optimistic read rolls back when the API write fails', () async {
    bloc.add(const LoadNotifications(read: false));
    await bloc.stream.firstWhere((state) => state.items.isNotEmpty);
    adapter.failRead = true;
    bloc.add(const ReadNotification('notification-1'));
    final rolledBack = await bloc.stream.firstWhere((state) => state.error);
    expect(rolledBack.items.single.readAt, isNull);
  });
}

class _NotificationAdapter implements HttpClientAdapter {
  final queries = <Map<String, Object?>>[];
  bool failRead = false;
  int _listRequests = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.method == 'PATCH' && failRead) {
      return ResponseBody.fromString(
        jsonEncode({
          'error': {
            'code': 'SERVER_ERROR',
            'message': 'failure',
            'status': 500,
            'details': [],
          },
        }),
        500,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    queries.add(Map<String, Object?>.from(options.queryParameters));
    _listRequests++;
    final id = _listRequests == 1 ? 'notification-1' : 'notification-2';
    return ResponseBody.fromString(
      jsonEncode({
        'items': [
          {
            'id': id,
            'type': 'SESSION_REQUEST_CREATED',
            'resourceType': 'SESSION_REQUEST',
            'resourceId': 'request-1',
            'createdAt': '2026-11-29T10:00:00.000Z',
            'readAt': null,
          },
        ],
        'page': _listRequests,
        'limit': 20,
        'total': 2,
      }),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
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
