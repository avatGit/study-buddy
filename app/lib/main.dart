import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'features/notifications/data/firebase_android_push_messaging.dart';
import 'features/notifications/domain/android_push_messaging.dart';
import 'firebase_options.dart';
import 'study_buddy_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  AndroidPushMessagingClient? pushMessaging;
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.android);
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
    pushMessaging = FirebaseAndroidPushMessagingClient(
      FirebaseMessaging.instance,
    );
  }
  runApp(StudyBuddyApp(androidPushMessaging: pushMessaging));
}
