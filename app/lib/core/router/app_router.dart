import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../features/auth/presentation/auth_cubit.dart';
import '../../../features/auth/presentation/auth_page.dart';
import '../../../features/auth/presentation/auth_state.dart';
import '../../../features/home/presentation/main_shell.dart';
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
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            MainShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                builder: (context, state) => const HomePlaceholder(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/search',
                builder: (context, state) => BlocProvider(
                  create: (_) => TutorSearchCubit(tutorRepository),
                  child: const TutorSearchPage(),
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
