import { cert, initializeApp } from 'firebase-admin/app';
import { getMessaging as getFirebaseMessaging } from 'firebase-admin/messaging';
import type { PushMessageSender } from '../modules/notifications/push-sender.js';

export function createFirebasePushSender(
  serviceAccountPath: string,
): PushMessageSender {
  let messaging: ReturnType<typeof getFirebaseMessaging>;
  try {
    const app = initializeApp(
      { credential: cert(serviceAccountPath) },
      'studybuddy-api-push',
    );
    messaging = getFirebaseMessaging(app);
  } catch {
    throw new Error('Firebase Admin initialization failed.');
  }

  return {
    async send(fid, payload) {
      await messaging.send({
        fid,
        ...payload,
        android: { priority: 'normal' },
      });
    },
  };
}
