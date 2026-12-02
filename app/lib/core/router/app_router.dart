import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../features/auth/presentation/auth_cubit.dart';
import '../../../features/auth/presentation/auth_page.dart';
import '../../../features/auth/presentation/auth_state.dart';
import '../../../features/admin/data/api_admin_repository.dart';
import '../../../features/admin/domain/admin_repository.dart';
import '../../../features/admin/presentation/admin_portal_page.dart';
import '../../../features/home/presentation/main_shell.dart';
import '../../../features/home/presentation/home_page.dart';
import '../../../features/tutor_search/data/mock_tutor_search_repository.dart';
import '../../../features/tutor_search/domain/tutor_search_repository.dart';
import '../../../features/tutor_search/presentation/tutor_profile_page.dart';
import '../../../features/tutor_search/presentation/tutor_search_cubit.dart';
import '../../../features/tutor_search/presentation/tutor_search_page.dart';
import '../../../features/tutor_profile/data/mock_tutor_profile_repository.dart';
import '../../../features/tutor_profile/domain/tutor_profile_repository.dart';
import '../../../features/tutor_profile/presentation/tutor_profile_cubit.dart'
    as editor;
import '../../../features/tutor_profile/presentation/tutor_profile_page.dart';
import '../../../features/sessions/data/api_interactions_repository.dart';
import '../../../features/sessions/presentation/interactions_pages.dart';
import '../../../features/notifications/presentation/notifications_page.dart';
import '../../../features/auth/presentation/account_page.dart';
import '../../../features/auth/presentation/manage_account_page.dart';
import '../../../features/auth/presentation/password_security_page.dart';
import '../../../core/network/api_client.dart';
import '../../../core/storage/session_tokens.dart';
import '../../../shared/widgets/brand_splash.dart';
import '../../../shared/widgets/coming_soon_view.dart';

String? authRedirect(AuthState auth, String location, {bool isWeb = kIsWeb}) {
  if (auth.status == AuthStatus.restoring) return location == '/' ? null : '/';
  if (!auth.isAuthenticated) {
    return location == '/auth' ? null : '/auth';
  }

  final isAdmin = auth.user?.role == 'ADMIN';
  if (isAdmin) {
    if (!isWeb) {
      return location == '/admin-web-required' ? null : '/admin-web-required';
    }
    if (location == '/' ||
        location == '/auth' ||
        location == '/admin-web-required') {
      return '/admin';
    }
    return location == '/admin' || location.startsWith('/admin/disputes/')
        ? null
        : '/admin';
  }

  if (location == '/' ||
      location == '/auth' ||
      location == '/admin' ||
      location == '/admin-web-required') {
    return '/home';
  }
  return location.startsWith('/admin') ? '/home' : null;
}

class AuthRouterRefresh extends ChangeNotifier {
  AuthRouterRefresh(AuthCubit cubit) {
    _subscription = cubit.stream.listen((_) => notifyListeners());
  }

  late final StreamSubscription<AuthState> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}

GoRouter createAppRouter(
  AuthCubit cubit, {
  AuthRouterRefresh? refreshListenable,
  TutorSearchRepository? tutorSearchRepository,
  TutorProfileRepository? tutorProfileRepository,
  AdminRepository? adminRepository,
  SessionTokens? tokens,
  Future<bool> Function()? enablePushNotifications,
  bool? isWeb,
}) {
  final refresh = refreshListenable ?? AuthRouterRefresh(cubit);
  final tutorRepository = tutorSearchRepository ?? MockTutorSearchRepository();
  final profileRepository =
      tutorProfileRepository ?? MockTutorProfileRepository();
  final interactions = tokens == null
      ? null
      : ApiInteractionsRepository(client: ApiClient(tokens: tokens));
  final admin =
      adminRepository ??
      (tokens == null
          ? null
          : ApiAdminRepository(client: ApiClient(tokens: tokens)));
  return GoRouter(
    initialLocation: '/',
    refreshListenable: refresh,
    redirect: (context, state) => authRedirect(
      cubit.state,
      state.matchedLocation,
      isWeb: isWeb ?? kIsWeb,
    ),
    routes: [
      GoRoute(path: '/', builder: (context, state) => const BrandSplash()),
      GoRoute(path: '/auth', builder: (context, state) => const AuthPage()),
      GoRoute(
        path: '/admin-web-required',
        builder: (context, state) => const AdminWebRequiredPage(),
      ),
      GoRoute(
        path: '/admin',
        builder: (context, state) => admin == null
            ? const _AdminPortalUnavailablePage()
            : AdminPortalPage(repository: admin),
      ),
      GoRoute(
        path: '/admin/disputes/:id',
        builder: (context, state) => admin == null
            ? const _AdminPortalUnavailablePage()
            : AdminPortalPage(
                key: ValueKey(state.pathParameters['id']),
                repository: admin,
                initialDisputeId: state.pathParameters['id'],
              ),
      ),
      GoRoute(
        path: '/v2/:feature',
        builder: (context, state) {
          final feature = state.pathParameters['feature'];
          final (title, message, icon) = switch (feature) {
            'notifications' => (
              'Notifications',
              'Les notifications StudyBuddy arrivent en V2.',
              Icons.notifications_none,
            ),
            'reviews' => (
              'Avis',
              'Les avis seront disponibles en V2.',
              Icons.star_outline,
            ),
            'disputes' => (
              'Litiges',
              'Le suivi des litiges sera disponible en V2.',
              Icons.gavel_outlined,
            ),
            'administration' => (
              'Administration',
              'L’espace d’administration sera disponible en V2.',
              Icons.admin_panel_settings_outlined,
            ),
            _ => (
              'Demandes et séances',
              'Les demandes et séances seront disponibles en V2.',
              Icons.event_note_outlined,
            ),
          };
          return Scaffold(
            appBar: AppBar(
              leading: IconButton(
                tooltip: 'Retour',
                onPressed: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/home');
                  }
                },
                icon: const Icon(Icons.arrow_back),
              ),
              title: Text(title),
            ),
            body: ComingSoonView(
              icon: icon,
              message: message,
              onBack: () {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go('/home');
                }
              },
            ),
          );
        },
      ),
      if (interactions != null)
        GoRoute(
          path: '/notifications',
          builder: (context, state) => NotificationCenterPage(
            repository: interactions,
            onEnablePushNotifications: enablePushNotifications,
          ),
        ),
      if (interactions != null)
        GoRoute(
          path: '/disputes/:id',
          builder: (context, state) => ParticipantDisputePage(
            disputeId: state.pathParameters['id']!,
            repository: interactions,
          ),
        ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            MainShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                builder: (context, state) => LearnerHomePage(
                  fullName: cubit.state.user?.fullName,
                  universityId: cubit.state.user?.universityId,
                  searchRepository: tutorRepository,
                  profileRepository: profileRepository,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/search',
                builder: (context, state) => BlocProvider(
                  create: (_) => TutorSearchCubit(tutorRepository),
                  child: TutorSearchPage(
                    initialSubjectId: state.uri.queryParameters['subjectId'],
                  ),
                ),
              ),
              GoRoute(
                path: '/search/tutors/:id',
                builder: (context, state) => BlocProvider(
                  create: (_) => TutorProfileCubit(tutorRepository),
                  child: TutorProfilePage(
                    tutorId: state.pathParameters['id']!,
                    interactions: interactions,
                    user: cubit.state.user,
                  ),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/sessions',
                builder: (context, state) =>
                    interactions == null || cubit.state.user == null
                    ? const SessionsPlaceholder()
                    : SessionsPage(
                        repository: interactions,
                        user: cubit.state.user!,
                        upcomingOnly:
                            state.uri.queryParameters['view'] == 'upcoming',
                        resourceType: state.uri.queryParameters['resourceType'],
                        resourceId: state.uri.queryParameters['resourceId'],
                      ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/profile',
                builder: (context, state) => const AccountPage(),
              ),
              GoRoute(
                path: '/profile/account',
                builder: (context, state) => const ManageAccountPage(),
              ),
              GoRoute(
                path: '/profile/security',
                builder: (context, state) => const PasswordSecurityPage(),
              ),
              GoRoute(
                path: '/profile/tutor',
                builder: (context, state) => BlocProvider(
                  create: (_) => editor.TutorProfileCubit(profileRepository),
                  child: TutorProfileEditorPage(
                    displayName: cubit.state.user?.fullName ?? 'Mon profil',
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    ],
  );
}

class _AdminPortalUnavailablePage extends StatelessWidget {
  const _AdminPortalUnavailablePage();

  @override
  Widget build(BuildContext context) => const Scaffold(
    body: Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text('Administrator services are not configured.'),
      ),
    ),
  );
}
