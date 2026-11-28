import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../features/auth/presentation/auth_cubit.dart';
import '../../../features/auth/presentation/auth_page.dart';
import '../../../features/auth/presentation/auth_state.dart';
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
import '../../../shared/widgets/app_states.dart';
import '../../../shared/widgets/coming_soon_view.dart';

String? authRedirect(AuthState auth, String location) {
  if (auth.status == AuthStatus.restoring) return location == '/' ? null : '/';
  if (auth.isAuthenticated) {
    return location == '/' || location == '/auth' ? '/home' : null;
  }
  return location == '/auth' ? null : '/auth';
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
}) {
  final refresh = refreshListenable ?? AuthRouterRefresh(cubit);
  final tutorRepository = tutorSearchRepository ?? MockTutorSearchRepository();
  final profileRepository =
      tutorProfileRepository ?? MockTutorProfileRepository();
  return GoRouter(
    initialLocation: '/',
    refreshListenable: refresh,
    redirect: (context, state) =>
        authRedirect(cubit.state, state.matchedLocation),
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const Scaffold(body: LoadingView()),
      ),
      GoRoute(path: '/auth', builder: (context, state) => const AuthPage()),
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
                  child: TutorProfilePage(tutorId: state.pathParameters['id']!),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/sessions',
                builder: (context, state) => const SessionsPlaceholder(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/profile',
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
