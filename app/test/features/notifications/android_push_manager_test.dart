import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studybuddy_app/features/auth/domain/study_user.dart';
import 'package:studybuddy_app/features/auth/presentation/auth_state.dart';
import 'package:studybuddy_app/features/notifications/domain/android_push_messaging.dart';
import 'package:studybuddy_app/features/notifications/domain/push_installation_repository.dart';
import 'package:studybuddy_app/features/notifications/presentation/android_push_manager.dart';

const _fid = 'c12345678901234567890A';
const _notificationId = '670000000000000000000001';
const _resourceId = '670000000000000000000002';
const _payload = PushNotificationPayload(
  notificationId: _notificationId,
  resourceType: 'SESSION_REQUEST',
  resourceId: _resourceId,
);
const _learner = StudyUser(
  id: 'learner-id',
  email: 'learner@example.test',
  role: 'USER',
);
const _secondUser = StudyUser(
  id: 'second-user-id',
  email: 'second@example.test',
  role: 'USER',
);

void main() {
  test(
    'registers on demand, tracks FID changes, rebinds accounts, and detaches on logout',
    () async {
      final authChanges = StreamController<AuthState>.broadcast(sync: true);
      final messaging = _FakeMessaging()..fid = _fid;
      final installations = _FakeInstallations();
      final manager = AndroidPushManager(
        messaging: messaging,
        installations: installations,
      );
      manager.start(
        authChanges: authChanges.stream,
        initialAuthState: const AuthState.restoring(),
        navigate: (_) {},
        onForeground: (_, _) {},
      );

      authChanges.add(
        const AuthState(status: AuthStatus.authenticated, user: _learner),
      );
      expect(messaging.permissionRequests, 0);
      expect(await manager.enableNotifications(), isTrue);
      expect(messaging.permissionRequests, 1);
      expect(installations.registeredFids, [_fid]);

      const updatedFid = 'd12345678901234567890A';
      messaging.emitRegistered(updatedFid);
      await Future<void>.delayed(Duration.zero);
      expect(installations.removedFids, [_fid]);
      expect(installations.registeredFids, [_fid, updatedFid]);

      authChanges.add(
        const AuthState(status: AuthStatus.authenticated, user: _secondUser),
      );
      await Future<void>.delayed(Duration.zero);
      expect(installations.registeredFids, [_fid, updatedFid, updatedFid]);

      expect(await manager.unregisterCurrentInstallation(), isTrue);
      expect(installations.removedFids, [_fid, updatedFid]);

      manager.dispose();
      await authChanges.close();
    },
  );

  test(
    'queues a cold-start tap until auth restoration and opens its resource',
    () async {
      final authChanges = StreamController<AuthState>.broadcast(sync: true);
      final messaging = _FakeMessaging()..initial = _payload;
      final manager = AndroidPushManager(
        messaging: messaging,
        installations: _FakeInstallations(),
      );
      final locations = <String>[];
      manager.start(
        authChanges: authChanges.stream,
        initialAuthState: const AuthState.restoring(),
        navigate: locations.add,
        onForeground: (_, _) {},
      );

      await Future<void>.delayed(Duration.zero);
      expect(locations, isEmpty);

      authChanges.add(const AuthState.unauthenticated());
      expect(locations, isEmpty);

      authChanges.add(
        const AuthState(status: AuthStatus.authenticated, user: _learner),
      );
      expect(locations, [
        '/sessions?resourceType=SESSION_REQUEST&resourceId=$_resourceId',
      ]);

      manager.dispose();
      await authChanges.close();
    },
  );

  test(
    'foreground messages expose an open action that uses existing routes',
    () async {
      final authChanges = StreamController<AuthState>.broadcast(sync: true);
      final messaging = _FakeMessaging();
      final manager = AndroidPushManager(
        messaging: messaging,
        installations: _FakeInstallations(),
      );
      final locations = <String>[];
      PushNotificationPayload? received;
      VoidCallback? open;
      manager.start(
        authChanges: authChanges.stream,
        initialAuthState: const AuthState(
          status: AuthStatus.authenticated,
          user: _learner,
        ),
        navigate: locations.add,
        onForeground: (payload, onOpen) {
          received = payload;
          open = onOpen;
        },
      );

      messaging.taps.add(_payload);
      expect(
        locations.single,
        contains('/sessions?resourceType=SESSION_REQUEST'),
      );
      locations.clear();

      messaging.foregroundMessages.add(_payload);
      expect(received, _payload);
      open!();
      expect(
        locations.single,
        contains('/sessions?resourceType=SESSION_REQUEST'),
      );

      manager.dispose();
      await authChanges.close();
    },
  );

  test(
    'routes admin dispute taps to the existing admin detail route',
    () async {
      final authChanges = StreamController<AuthState>.broadcast(sync: true);
      final navigation = NotificationPushNavigator(
        authChanges: authChanges.stream,
        initialAuthState: const AuthState(
          status: AuthStatus.authenticated,
          user: StudyUser(
            id: 'admin-id',
            email: 'admin@example.test',
            role: 'ADMIN',
          ),
        ),
        navigate: (location) =>
            expect(location, '/admin/disputes/$_resourceId'),
      );

      navigation.open(
        const PushNotificationPayload(
          notificationId: _notificationId,
          resourceType: 'DISPUTE',
          resourceId: _resourceId,
        ),
      );

      navigation.dispose();
      await authChanges.close();
    },
  );
}

class _FakeMessaging implements AndroidPushMessagingClient {
  final _registered = StreamController<String>.broadcast(sync: true);
  final foregroundMessages =
      StreamController<PushNotificationPayload>.broadcast(sync: true);
  final taps = StreamController<PushNotificationPayload>.broadcast(sync: true);
  String? fid;
  PushNotificationPayload? initial;
  AndroidPushPermission permission = AndroidPushPermission.granted;
  bool hasPermission = false;
  int permissionRequests = 0;
  int registerCalls = 0;

  void emitRegistered(String nextFid) {
    fid = nextFid;
    _registered.add(nextFid);
  }

  @override
  Stream<String> get onRegistered => _registered.stream;

  @override
  Stream<PushNotificationPayload> get onForegroundMessage =>
      foregroundMessages.stream;

  @override
  Stream<PushNotificationPayload> get onNotificationTap => taps.stream;

  @override
  Future<PushNotificationPayload?> get initialMessage async => initial;

  @override
  Future<AndroidPushPermission> requestPermission() async {
    permissionRequests += 1;
    hasPermission = permission == AndroidPushPermission.granted;
    return permission;
  }

  @override
  Future<bool> get hasNotificationPermission async => hasPermission;

  @override
  Future<void> register() async {
    registerCalls += 1;
    final nextFid = fid;
    if (nextFid != null) _registered.add(nextFid);
  }
}

class _FakeInstallations implements PushInstallationRepository {
  final registeredFids = <String>[];
  final removedFids = <String>[];

  @override
  Future<void> register(String fid) async {
    registeredFids.add(fid);
  }

  @override
  Future<void> remove(String fid) async {
    removedFids.add(fid);
  }
}
