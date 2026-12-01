import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import '../../../firebase_options.dart';
import '../domain/android_push_messaging.dart';

class FirebaseAndroidPushMessagingClient implements AndroidPushMessagingClient {
  FirebaseAndroidPushMessagingClient(this._messaging);

  final FirebaseMessaging _messaging;

  @override
  Stream<String> get onRegistered => _messaging.onRegistered;

  @override
  Stream<PushNotificationPayload> get onForegroundMessage =>
      _payloads(FirebaseMessaging.onMessage);

  @override
  Stream<PushNotificationPayload> get onNotificationTap =>
      _payloads(FirebaseMessaging.onMessageOpenedApp);

  @override
  Future<PushNotificationPayload?> get initialMessage async {
    final message = await _messaging.getInitialMessage();
    return message == null
        ? null
        : PushNotificationPayload.tryParse(message.data);
  }

  @override
  Future<AndroidPushPermission> requestPermission() async {
    final settings = await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    return _isGranted(settings.authorizationStatus)
        ? AndroidPushPermission.granted
        : AndroidPushPermission.denied;
  }

  @override
  Future<bool> get hasNotificationPermission async {
    final settings = await _messaging.getNotificationSettings();
    return _isGranted(settings.authorizationStatus);
  }

  @override
  Future<void> register() => _messaging.register();

  bool _isGranted(AuthorizationStatus status) =>
      status == AuthorizationStatus.authorized ||
      status == AuthorizationStatus.provisional;

  Stream<PushNotificationPayload> _payloads(Stream<RemoteMessage> messages) =>
      messages
          .map((message) => PushNotificationPayload.tryParse(message.data))
          .where((payload) => payload != null)
          .cast<PushNotificationPayload>();
}

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage _) async {
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.android);
  }
}
