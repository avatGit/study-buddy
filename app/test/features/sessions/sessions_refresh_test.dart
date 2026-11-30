import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studybuddy_app/core/network/api_client.dart';
import 'package:studybuddy_app/core/storage/session_tokens.dart';
import 'package:studybuddy_app/core/storage/token_store.dart';
import 'package:studybuddy_app/features/auth/domain/study_user.dart';
import 'package:studybuddy_app/features/home/presentation/main_shell.dart';
import 'package:studybuddy_app/features/sessions/data/api_interactions_repository.dart';
import 'package:studybuddy_app/features/sessions/presentation/interactions_pages.dart';

void main() {
  testWidgets(
    'session errors can be retried and an empty list can be refreshed',
    (tester) async {
      final adapter = _SessionAdapter()..failedRequestLists = 1;
      final client = ApiClient(
        tokens: SessionTokens(_MemoryTokenStore()),
        adapter: adapter,
      );
      addTearDown(client.close);
      final repository = ApiInteractionsRepository(client: client);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SessionsPage(
              repository: repository,
              user: const StudyUser(
                id: 'learner-1',
                email: 'learner@example.test',
                role: 'USER',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Impossible de charger tes séances.'), findsOneWidget);
      expect(find.text('Réessayer'), findsOneWidget);

      await tester.tap(find.text('Réessayer'));
      await tester.pumpAndSettle();
      expect(find.text('Aucune demande envoyée.'), findsOneWidget);

      final previousCalls = adapter.requestListCalls;
      await tester.drag(find.byType(ListView), const Offset(0, 200));
      await tester.pumpAndSettle();
      expect(adapter.requestListCalls, greaterThan(previousCalls));
    },
  );

  testWidgets(
    'a request sent from Search appears on returning to My Sessions',
    (tester) async {
      final adapter = _SessionAdapter();
      final client = ApiClient(
        tokens: SessionTokens(_MemoryTokenStore()),
        adapter: adapter,
      );
      final repository = ApiInteractionsRepository(client: client);
      final router = GoRouter(
        initialLocation: '/sessions',
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (context, state, navigationShell) =>
                MainShell(navigationShell: navigationShell),
            branches: [
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/home',
                    builder: (context, state) => const Text('Accueil'),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/search',
                    builder: (context, state) => Center(
                      child: TextButton(
                        onPressed: () => repository.createRequest(
                          tutorProfileId: 'tutor-profile-1',
                          subjectId: 'subject-1',
                          startAt: DateTime.utc(2027, 1, 1, 10),
                          endAt: DateTime.utc(2027, 1, 1, 11),
                          timeZone: 'UTC',
                        ),
                        child: const Text('Envoyer une demande'),
                      ),
                    ),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/sessions',
                    builder: (context, state) => SessionsPage(
                      repository: repository,
                      user: const StudyUser(
                        id: 'learner-1',
                        email: 'learner@example.test',
                        role: 'USER',
                      ),
                    ),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/profile',
                    builder: (context, state) => const Text('Profil'),
                  ),
                ],
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      addTearDown(client.close);

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      expect(find.text('Aucune demande envoyée.'), findsOneWidget);

      await tester.tap(find.text('Rechercher'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Envoyer une demande'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mes séances'));
      await tester.pumpAndSettle();

      expect(find.text('Demande · En attente'), findsOneWidget);
      expect(find.textContaining('UTC'), findsOneWidget);
      expect(
        find.textContaining('27/01/01 · 10:00 – 27/01/01 · 11:00'),
        findsOneWidget,
      );
      await tester.tap(find.text('Reçues'));
      await tester.pumpAndSettle();
      expect(find.text('Demande · En attente'), findsOneWidget);
      expect(find.textContaining('UTC'), findsOneWidget);
      expect(
        find.textContaining('27/01/01 · 10:00 – 27/01/01 · 11:00'),
        findsOneWidget,
      );
    },
  );

  testWidgets('upcoming sessions use compact date and time formatting', (
    tester,
  ) async {
    final adapter = _SessionAdapter()
      ..sessions.add({
        'id': 'session-1',
        'requestId': 'request-1',
        'learnerId': 'learner-1',
        'tutorProfileId': 'tutor-profile-1',
        'subjectId': 'subject-1',
        'startAt': '2027-01-01T10:00:00.000Z',
        'endAt': '2027-01-01T11:00:00.000Z',
        'timeZone': 'UTC',
        'status': 'UPCOMING',
        'tutorFullName': 'Aminata Traoré',
        'learnerFullName': 'Nikie Diallo',
        'subjectName': 'Algèbre linéaire',
      });
    final client = ApiClient(
      tokens: SessionTokens(_MemoryTokenStore()),
      adapter: adapter,
    );
    final repository = ApiInteractionsRepository(client: client);
    addTearDown(client.close);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SessionsPage(
            repository: repository,
            upcomingOnly: true,
            user: const StudyUser(
              id: 'learner-1',
              email: 'learner@example.test',
              role: 'USER',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('27/01/01 · 10:00'), findsOneWidget);
    expect(find.text('Tuteur · Aminata Traoré'), findsOneWidget);
    expect(find.text('Matière · Algèbre linéaire'), findsOneWidget);
  });
}

class _MemoryTokenStore implements TokenStore {
  @override
  Future<String?> readRefreshToken() async => null;

  @override
  Future<void> writeRefreshToken(String token) async {}

  @override
  Future<void> clear() async {}
}

class _SessionAdapter implements HttpClientAdapter {
  final List<Map<String, Object?>> _requests = [];
  final List<Map<String, Object?>> sessions = [];
  int failedRequestLists = 0;
  int requestListCalls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.path == '/api/session-requests' && options.method == 'GET') {
      requestListCalls++;
      if (failedRequestLists > 0) {
        failedRequestLists--;
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        );
      }
      final role = options.queryParameters['role'];
      final items = _requests
          .where((request) {
            if (role == 'learner') return request['learnerId'] == 'learner-1';
            if (role == 'tutor') {
              return request['tutorProfileId'] == 'tutor-profile-1';
            }
            return true;
          })
          .toList(growable: false);
      return _json({
        'items': items,
        'page': 1,
        'limit': 100,
        'total': items.length,
      });
    }
    if (options.path == '/api/session-requests' && options.method == 'POST') {
      final request = <String, Object?>{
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
      _requests.add(request);
      return _json(request, status: 201);
    }
    if (options.path == '/api/sessions') {
      return _json({
        'items': sessions,
        'page': 1,
        'limit': 100,
        'total': sessions.length,
      });
    }
    throw StateError('Unexpected ${options.method} ${options.path}');
  }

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
