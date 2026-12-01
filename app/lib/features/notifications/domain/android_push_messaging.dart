enum AndroidPushPermission { granted, denied }

class PushNotificationPayload {
  const PushNotificationPayload({
    required this.notificationId,
    required this.resourceType,
    required this.resourceId,
  });

  final String notificationId;
  final String resourceType;
  final String resourceId;

  static final _objectIdPattern = RegExp(r'^[a-fA-F0-9]{24}$');

  static PushNotificationPayload? tryParse(Map<String, dynamic> data) {
    final notificationId = data['notificationId'];
    final resourceType = data['resourceType'];
    final resourceId = data['resourceId'];
    if (notificationId is! String ||
        !_objectIdPattern.hasMatch(notificationId) ||
        resourceType is! String ||
        !const {
          'SESSION_REQUEST',
          'SESSION',
          'DISPUTE',
        }.contains(resourceType) ||
        resourceId is! String ||
        !_objectIdPattern.hasMatch(resourceId)) {
      return null;
    }
    return PushNotificationPayload(
      notificationId: notificationId,
      resourceType: resourceType,
      resourceId: resourceId,
    );
  }
}

abstract interface class AndroidPushMessagingClient {
  Stream<String> get onRegistered;
  Stream<PushNotificationPayload> get onForegroundMessage;
  Stream<PushNotificationPayload> get onNotificationTap;
  Future<PushNotificationPayload?> get initialMessage;
  Future<AndroidPushPermission> requestPermission();
  Future<bool> get hasNotificationPermission;
  Future<void> register();
}
