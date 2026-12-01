import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'core/network/api_client.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/admin/data/api_admin_repository.dart';
import 'features/admin/domain/admin_repository.dart';
import 'features/auth/data/auth_repository_provider.dart';
import 'features/auth/presentation/auth_cubit.dart';
import 'features/tutor_search/data/api_tutor_search_repository.dart';
import 'features/tutor_search/data/mock_tutor_search_repository.dart';
import 'features/tutor_search/domain/tutor_search_repository.dart';
import 'features/tutor_profile/data/api_tutor_profile_repository.dart';
import 'features/tutor_profile/data/mock_tutor_profile_repository.dart';
import 'features/tutor_profile/domain/tutor_profile_repository.dart';

class StudyBuddyApp extends StatefulWidget {
  const StudyBuddyApp({
    super.key,
    this.dependencies,
    this.tutorSearchRepository,
    this.tutorProfileRepository,
  });

  final AuthDependencies? dependencies;
  final TutorSearchRepository? tutorSearchRepository;
  final TutorProfileRepository? tutorProfileRepository;

  @override
  State<StudyBuddyApp> createState() => _StudyBuddyAppState();
}

class _StudyBuddyAppState extends State<StudyBuddyApp> {
  late final AuthCubit _authCubit;
  late final TutorSearchRepository _tutorSearchRepository;
  late final TutorProfileRepository _tutorProfileRepository;
  late final AdminRepository? _adminRepository;
  late final AuthRouterRefresh _routerRefresh;
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    final dependencies = widget.dependencies ?? AuthDependencies.create();
    if (widget.tutorSearchRepository case final repository?) {
      _tutorSearchRepository = repository;
    } else if (dependencies.tokens case final tokens?) {
      _tutorSearchRepository = ApiTutorSearchRepository(
        client: ApiClient(tokens: tokens),
      );
    } else {
      _tutorSearchRepository = MockTutorSearchRepository();
    }
    if (widget.tutorProfileRepository case final repository?) {
      _tutorProfileRepository = repository;
    } else if (dependencies.tokens case final tokens?) {
      _tutorProfileRepository = ApiTutorProfileRepository(
        client: ApiClient(tokens: tokens),
      );
    } else {
      _tutorProfileRepository = MockTutorProfileRepository();
    }
    final tokenSession = dependencies.tokens;
    _adminRepository = tokenSession == null
        ? null
        : ApiAdminRepository(client: ApiClient(tokens: tokenSession));
    _authCubit = AuthCubit(dependencies.repository);
    _routerRefresh = AuthRouterRefresh(_authCubit);
    _router = createAppRouter(
      _authCubit,
      refreshListenable: _routerRefresh,
      tutorSearchRepository: _tutorSearchRepository,
      tutorProfileRepository: _tutorProfileRepository,
      adminRepository: _adminRepository,
      tokens: dependencies.tokens,
    );
    _authCubit.restoreSession();
  }

  @override
  void dispose() {
    _router.dispose();
    _routerRefresh.dispose();
    _authCubit.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BlocProvider.value(
    value: _authCubit,
    child: MaterialApp.router(
      title: 'StudyBuddy',
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      routerConfig: _router,
    ),
  );
}
