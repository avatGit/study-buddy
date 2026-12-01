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
import 'features/notifications/data/api_push_installation_repository.dart';
import 'features/notifications/domain/android_push_messaging.dart';
import 'features/notifications/domain/push_installation_repository.dart';
import 'features/notifications/presentation/android_push_manager.dart';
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
    this.androidPushMessaging,
    this.pushInstallationRepository,
  });

  final AuthDependencies? dependencies;
  final TutorSearchRepository? tutorSearchRepository;
  final TutorProfileRepository? tutorProfileRepository;
  final AndroidPushMessagingClient? androidPushMessaging;
  final PushInstallationRepository? pushInstallationRepository;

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
  late final AndroidPushManager? _pushManager;
  ApiClient? _pushApiClient;
  final _scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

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
    final pushRepository =
        widget.pushInstallationRepository ??
        (tokenSession == null
            ? null
            : ApiPushInstallationRepository(
                client: _pushApiClient = ApiClient(tokens: tokenSession),
              ));
    _pushManager = widget.androidPushMessaging == null || pushRepository == null
        ? null
        : AndroidPushManager(
            messaging: widget.androidPushMessaging!,
            installations: pushRepository,
          );
    _adminRepository = tokenSession == null
        ? null
        : ApiAdminRepository(client: ApiClient(tokens: tokenSession));
    _authCubit = AuthCubit(
      dependencies.repository,
      pushSessionLifecycle: _pushManager,
    );
    _routerRefresh = AuthRouterRefresh(_authCubit);
    _router = createAppRouter(
      _authCubit,
      refreshListenable: _routerRefresh,
      tutorSearchRepository: _tutorSearchRepository,
      tutorProfileRepository: _tutorProfileRepository,
      adminRepository: _adminRepository,
      tokens: dependencies.tokens,
      enablePushNotifications: _pushManager?.enableNotifications,
    );
    _pushManager?.start(
      authChanges: _authCubit.stream,
      initialAuthState: _authCubit.state,
      navigate: (location) => _router.go(location),
      onForeground: (_, onOpen) {
        _scaffoldMessengerKey.currentState?.showSnackBar(
          SnackBar(
            content: const Text('A new StudyBuddy notification is available.'),
            action: SnackBarAction(label: 'Open', onPressed: onOpen),
          ),
        );
      },
    );
    _authCubit.restoreSession();
  }

  @override
  void dispose() {
    _router.dispose();
    _routerRefresh.dispose();
    _pushManager?.dispose();
    _pushApiClient?.close();
    _authCubit.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BlocProvider.value(
    value: _authCubit,
    child: MaterialApp.router(
      title: 'StudyBuddy',
      scaffoldMessengerKey: _scaffoldMessengerKey,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      routerConfig: _router,
    ),
  );
}
