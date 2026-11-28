import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'core/network/api_client.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/data/auth_repository_provider.dart';
import 'features/auth/presentation/auth_cubit.dart';
import 'features/tutor_search/data/api_tutor_search_repository.dart';
import 'features/tutor_search/data/mock_tutor_search_repository.dart';
import 'features/tutor_search/domain/tutor_search_repository.dart';

class StudyBuddyApp extends StatefulWidget {
  const StudyBuddyApp({
    super.key,
    this.dependencies,
    this.tutorSearchRepository,
  });

  final AuthDependencies? dependencies;
  final TutorSearchRepository? tutorSearchRepository;

  @override
  State<StudyBuddyApp> createState() => _StudyBuddyAppState();
}

class _StudyBuddyAppState extends State<StudyBuddyApp> {
  late final AuthCubit _authCubit;
  late final TutorSearchRepository _tutorSearchRepository;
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
    _authCubit = AuthCubit(dependencies.repository);
    _routerRefresh = AuthRouterRefresh(_authCubit);
    _router = createAppRouter(
      _authCubit,
      refreshListenable: _routerRefresh,
      tutorSearchRepository: _tutorSearchRepository,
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
      themeMode: ThemeMode.light,
      routerConfig: _router,
    ),
  );
}
