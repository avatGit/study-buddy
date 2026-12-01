import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

import '../../../features/auth/presentation/auth_state.dart';
import '../../../features/auth/domain/study_user.dart';
import '../domain/android_push_messaging.dart';
import '../domain/push_installation_repository.dart';

typedef ForegroundPushHandler =
    void Function(PushNotificationPayload payload, VoidCallback onOpen);

class NotificationPushNavigator {
  NotificationPushNavigator({
    required Stream<AuthState> authChanges,
    required AuthState initialAuthState,
    required void Function(String location) navigate,
  }) : _authState = initialAuthState,
       _navigate = navigate {
    _authSubscription = authChanges.listen((state) {
      _authState = state;
      _openPending();
    });
  }

  AuthState _authState;
  final void Function(String location) _navigate;
  late final StreamSubscription<AuthState> _authSubscription;
  PushNotificationPayload? _pending;

  void open(PushNotificationPayload payload) {
    _pending = payload;
    _openPending();
  }

  void _openPending() {
    final payload = _pending;
    final user = _authState.user;
    if (payload == null ||
        user == null ||
        !_authState.isAuthenticated ||
        _authState.isLoggingOut) {
      return;
    }

    _pending = null;
    _navigate(_locationFor(payload, user));
  }

  String _locationFor(PushNotificationPayload payload, StudyUser user) {
    if (payload.resourceType == 'DISPUTE') {
      return user.role == 'ADMIN'
          ? '/admin/disputes/${payload.resourceId}'
          : '/disputes/${payload.resourceId}';
    }
    return '/sessions?resourceType=${payload.resourceType}'
        '&resourceId=${payload.resourceId}';
  }

  void dispose() {
    unawaited(_authSubscription.cancel());
  }
}

class AndroidPushManager implements PushSessionLifecycle {
  AndroidPushManager({
    required AndroidPushMessagingClient messaging,
    required PushInstallationRepository installations,
  }) : _messaging = messaging,
       _installations = installations;

  final AndroidPushMessagingClient _messaging;
  final PushInstallationRepository _installations;
  StreamSubscription<String>? _registrationSubscription;
  StreamSubscription<PushNotificationPayload>? _foregroundSubscription;
  StreamSubscription<PushNotificationPayload>? _tapSubscription;
  StreamSubscription<AuthState>? _authSubscription;
  NotificationPushNavigator? _navigator;
  String? _userId;
  String? _currentFid;
  String? _registeredFid;
  String? _registeredUserId;
  bool _permissionGranted = false;
  bool _started = false;
  Completer<bool>? _registrationResult;

  void start({
    required Stream<AuthState> authChanges,
    required AuthState initialAuthState,
    required void Function(String location) navigate,
    required ForegroundPushHandler onForeground,
  }) {
    if (_started) throw StateError('Android push manager already started.');
    _started = true;
    _navigator = NotificationPushNavigator(
      authChanges: authChanges,
      initialAuthState: initialAuthState,
      navigate: navigate,
    );
    _registrationSubscription = _messaging.onRegistered.listen(
      _onRegistered,
      onError: (Object _) =>
          developer.log('Android push registration stream failed.'),
    );
    _foregroundSubscription = _messaging.onForegroundMessage.listen(
      (payload) => onForeground(payload, () => _navigator?.open(payload)),
      onError: (Object _) =>
          developer.log('Android foreground push stream failed.'),
    );
    _tapSubscription = _messaging.onNotificationTap.listen(
      (payload) => _navigator?.open(payload),
      onError: (Object _) =>
          developer.log('Android notification tap stream failed.'),
    );
    unawaited(_loadInitialMessage());
    _handleAuthState(initialAuthState);
    _authSubscription = authChanges.listen(_handleAuthState);
  }

  Future<bool> enableNotifications() async {
    if (!_started || _userId == null) return false;
    try {
      final permission = await _messaging.requestPermission();
      _permissionGranted = permission == AndroidPushPermission.granted;
      if (!_permissionGranted) return false;

      final result = Completer<bool>();
      _registrationResult = result;
      await _messaging.register();
      return await result.future.timeout(
        const Duration(seconds: 15),
        onTimeout: () => false,
      );
    } catch (_) {
      developer.log('Android push registration failed.');
      return false;
    } finally {
      _registrationResult = null;
    }
  }

  @override
  Future<bool> unregisterCurrentInstallation() async {
    final fid = _registeredFid ?? _currentFid;
    if (fid == null) return true;
    try {
      await _installations.remove(fid);
      _registeredFid = null;
      _registeredUserId = null;
      return true;
    } catch (_) {
      developer.log('Android push installation could not be removed.');
      return false;
    }
  }

  void _handleAuthState(AuthState state) {
    final nextUserId = state.isAuthenticated && !state.isLoggingOut
        ? state.user?.id
        : null;
    if (nextUserId == _userId) return;
    _userId = nextUserId;
    if (nextUserId != null) unawaited(_registerIfPermissionGranted());
  }

  Future<void> _registerIfPermissionGranted() async {
    try {
      if (!await _messaging.hasNotificationPermission) return;
      _permissionGranted = true;
      await _messaging.register();
    } catch (_) {
      developer.log('Could not refresh Android push registration.');
    }
  }

  Future<void> _onRegistered(String fid) async {
    _currentFid = fid;
    final userId = _userId;
    if (userId == null || !_permissionGranted) return;
    final registered = await _syncInstallation(fid, userId);
    final result = _registrationResult;
    if (result != null && !result.isCompleted) result.complete(registered);
  }

  Future<bool> _syncInstallation(String fid, String userId) async {
    if (_registeredFid == fid && _registeredUserId == userId) return true;
    final previousFid = _registeredFid;
    if (previousFid != null && previousFid != fid) {
      try {
        await _installations.remove(previousFid);
      } catch (_) {
        developer.log(
          'A previous Android push installation could not be removed.',
        );
      }
    }
    try {
      await _installations.register(fid);
      _registeredFid = fid;
      _registeredUserId = userId;
      return true;
    } catch (_) {
      developer.log('Android push installation registration failed.');
      return false;
    }
  }

  Future<void> _loadInitialMessage() async {
    try {
      final payload = await _messaging.initialMessage;
      if (payload != null) _navigator?.open(payload);
    } catch (_) {
      developer.log('Could not read the initial Android push message.');
    }
  }

  void dispose() {
    unawaited(_registrationSubscription?.cancel());
    unawaited(_foregroundSubscription?.cancel());
    unawaited(_tapSubscription?.cancel());
    unawaited(_authSubscription?.cancel());
    _navigator?.dispose();
  }
}
