import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studybuddy_app/core/theme/app_theme.dart';
import 'package:studybuddy_app/core/network/api_client.dart';
import 'package:studybuddy_app/core/storage/session_tokens.dart';
import 'package:studybuddy_app/core/storage/token_store.dart';
import 'package:studybuddy_app/features/auth/data/mock_auth_repository.dart';
import 'package:studybuddy_app/features/auth/presentation/auth_cubit.dart';
import 'package:studybuddy_app/features/auth/presentation/auth_page.dart';
import 'package:studybuddy_app/features/auth/domain/study_user.dart';
import 'package:studybuddy_app/features/home/presentation/home_page.dart';
import 'package:studybuddy_app/features/tutor_profile/data/mock_tutor_profile_repository.dart';
import 'package:studybuddy_app/features/tutor_profile/domain/tutor_profile_repository.dart';
import 'package:studybuddy_app/features/tutor_profile/presentation/tutor_profile_cubit.dart';
import 'package:studybuddy_app/features/tutor_profile/presentation/tutor_profile_page.dart';
import 'package:studybuddy_app/features/tutor_profile/presentation/tutor_profile_preview_page.dart';
import 'package:studybuddy_app/features/sessions/data/api_interactions_repository.dart';
import 'package:studybuddy_app/features/sessions/presentation/interactions_pages.dart';
import 'package:studybuddy_app/features/notifications/presentation/notifications_page.dart';
import 'package:studybuddy_app/features/tutor_search/data/mock_tutor_search_repository.dart';
import 'package:studybuddy_app/features/tutor_search/presentation/tutor_search_cubit.dart'
    as search;
import 'package:studybuddy_app/features/tutor_search/presentation/tutor_search_page.dart';
import 'package:studybuddy_app/features/tutor_search/presentation/tutor_profile_page.dart'
    as public_profile;

void main() {
  const sizes = [
    Size(320, 568),
    Size(360, 640),
    Size(412, 915),
    Size(800, 1280),
  ];

  for (final screen in [
    'auth',
    'home',
    'search',
    'publicProfile',
    'tutorSpace',
    'preview',
    'sessions',
    'notifications',
    'dispute',
  ]) {
    testWidgets('$screen fits phone and web sizes at normal and large text', (
      tester,
    ) async {
      for (final size in sizes) {
        for (final scale in [1.0, 1.5]) {
          tester.view
            ..physicalSize = size
            ..devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = scale;

          final repository = MockTutorSearchRepository();
          final tokens = SessionTokens(_MemoryTokenStore());
          final client = ApiClient(tokens: tokens, adapter: _EmptyAdapter());
          final interactions = ApiInteractionsRepository(client: client);
          final tutor = await repository.tutorProfile(
            '670000000000000000000021',
          );
          final Widget page = switch (screen) {
            'auth' => BlocProvider(
              create: (_) =>
                  AuthCubit(MockAuthRepository(delay: Duration.zero)),
              child: const AuthPage(),
            ),
            'home' => LearnerHomePage(
              fullName: 'Nikie Diallo',
              universityId: null,
              searchRepository: repository,
              profileRepository: MockTutorProfileRepository(),
            ),
            'publicProfile' => BlocProvider(
              create: (_) => search.TutorProfileCubit(repository),
              child: const public_profile.TutorProfilePage(
                tutorId: '670000000000000000000021',
              ),
            ),
            'tutorSpace' => BlocProvider(
              create: (_) => TutorProfileCubit(MockTutorProfileRepository()),
              child: const TutorProfileEditorPage(displayName: 'Nikie'),
            ),
            'preview' => TutorProfilePreviewPage(
              tutor: tutor,
              status: TutorProfileStatus.draft,
              missingFields: const [],
            ),
            'sessions' => SessionsPage(
              repository: interactions,
              user: const StudyUser(
                id: 'user-1',
                fullName: 'Nikie',
                email: 'nikie@example.test',
                role: 'USER',
              ),
            ),
            'notifications' => NotificationCenterPage(repository: interactions),
            'dispute' => ParticipantDisputePage(
              disputeId: 'dispute-1',
              repository: interactions,
            ),
            _ => BlocProvider(
              create: (_) => search.TutorSearchCubit(repository),
              child: const TutorSearchPage(),
            ),
          };

          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.light,
              home: Scaffold(body: page),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            tester.takeException(),
            isNull,
            reason: '$screen at ${size.width}x${size.height}, text $scale',
          );
          client.close();
        }
      }
      tester.platformDispatcher.clearTextScaleFactorTestValue();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }
}

class _MemoryTokenStore implements TokenStore {
  @override
  Future<String?> readRefreshToken() async => null;

  @override
  Future<void> writeRefreshToken(String token) async {}

  @override
  Future<void> clear() async {}
}

class _EmptyAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final status = options.path.startsWith('/api/disputes/') ? 404 : 200;
    final body = status == 404
        ? {
            'error': {
              'code': 'NOT_FOUND',
              'message': 'Indisponible',
              'status': 404,
            },
          }
        : {'items': <Object>[], 'page': 1, 'limit': 100, 'total': 0};
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
