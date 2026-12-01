import { MongoMemoryReplSet } from 'mongodb-memory-server';
import mongoose, { Types } from 'mongoose';
import request from 'supertest';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { createApp } from '../src/app.js';
import { loadEnvironment, type Environment } from '../src/config/env.js';
import { AuthSession } from '../src/modules/auth/models/auth-session.js';
import { User } from '../src/modules/auth/models/user.js';
import { Notification } from '../src/modules/notifications/models/notification.js';
import { PushInstallation } from '../src/modules/notifications/models/push-installation.js';
import { createNotificationPushDispatcher } from '../src/modules/notifications/notification.service.js';
import type { PushMessagePayload } from '../src/modules/notifications/push-sender.js';
import { University } from '../src/modules/universities/models/university.js';

const password = 'correct horse battery staple';

describe('Android push installations', () => {
  let replicaSet: MongoMemoryReplSet | undefined;
  let config: Environment;
  let app: ReturnType<typeof createApp>;
  let accountNumber = 0;

  beforeAll(async () => {
    replicaSet = await MongoMemoryReplSet.create({ replSet: { count: 1 } });
    config = loadEnvironment({
      NODE_ENV: 'test',
      MONGODB_URI: replicaSet.getUri(),
      ACCESS_TOKEN_SECRET: 'push-installation-integration-secret-32',
    });
    await mongoose.connect(config.MONGODB_URI);
    await Promise.all([
      AuthSession.init(),
      User.init(),
      University.init(),
      Notification.init(),
      PushInstallation.init(),
    ]);
  }, 120_000);

  beforeEach(async () => {
    await Promise.all([
      AuthSession.deleteMany({}),
      User.deleteMany({}),
      University.deleteMany({}),
      Notification.deleteMany({}),
      PushInstallation.deleteMany({}),
    ]);
    app = createApp(config);
  });

  afterAll(async () => {
    await mongoose.disconnect();
    if (replicaSet) await replicaSet.stop();
  });

  async function createAccount() {
    accountNumber += 1;
    const response = await request(app)
      .post('/api/auth/register')
      .send({
        fullName: `Push User ${accountNumber}`,
        email: `push${accountNumber}@example.test`,
        password,
      });
    expect(response.status).toBe(201);
    return {
      id: response.body.user.id as string,
      token: response.body.accessToken as string,
    };
  }

  it('requires authentication and validates the FID-only request body', async () => {
    const unauthenticated = await request(app)
      .post('/api/push-installations')
      .send({ fid: 'c12345678901234567890A' });
    expect(unauthenticated.status).toBe(401);

    const user = await createAccount();
    const malformed = await request(app)
      .post('/api/push-installations')
      .set('Authorization', `Bearer ${user.token}`)
      .send({ fid: 'not-an-installation-id' });
    expect(malformed.status).toBe(422);

    const clientAssignedOwner = await request(app)
      .post('/api/push-installations')
      .set('Authorization', `Bearer ${user.token}`)
      .send({ fid: 'c12345678901234567890A', userId: user.id });
    expect(clientAssignedOwner.status).toBe(422);
    expect(await PushInstallation.countDocuments({})).toBe(0);
  });

  it('reassigns an installation on account switch and scopes removal to its current owner', async () => {
    const first = await createAccount();
    const second = await createAccount();
    const fid = 'c12345678901234567890A';

    const firstRegistration = await request(app)
      .post('/api/push-installations')
      .set('Authorization', `Bearer ${first.token}`)
      .send({ fid });
    expect(firstRegistration.status).toBe(204);

    const secondRegistration = await request(app)
      .post('/api/push-installations')
      .set('Authorization', `Bearer ${second.token}`)
      .send({ fid });
    expect(secondRegistration.status).toBe(204);
    expect(await PushInstallation.countDocuments({ fid })).toBe(1);
    expect((await PushInstallation.findOne({ fid }).lean())?.userId.toString()).toBe(
      second.id,
    );

    const formerOwnerRemoval = await request(app)
      .delete('/api/push-installations')
      .set('Authorization', `Bearer ${first.token}`)
      .send({ fid });
    expect(formerOwnerRemoval.status).toBe(204);
    expect(await PushInstallation.exists({ fid, userId: second.id })).not.toBeNull();

    const currentOwnerRemoval = await request(app)
      .delete('/api/push-installations')
      .set('Authorization', `Bearer ${second.token}`)
      .send({ fid });
    expect(currentOwnerRemoval.status).toBe(204);
    expect(await PushInstallation.exists({ fid })).toBeNull();
  });

  it('keeps in-app notifications on transient delivery errors and removes only invalid FIDs', async () => {
    const user = await createAccount();
    const fid = 'c12345678901234567890A';
    await request(app)
      .post('/api/push-installations')
      .set('Authorization', `Bearer ${user.token}`)
      .send({ fid })
      .expect(204);

    const notification = await Notification.create({
      recipientId: new Types.ObjectId(user.id),
      type: 'DISPUTE_OPENED',
      resourceType: 'DISPUTE',
      resourceId: new Types.ObjectId(),
      eventKey: `push-test:${user.id}`,
      readAt: null,
    });
    const payloads: PushMessagePayload[] = [];
    const transientDispatcher = createNotificationPushDispatcher({
      async send(_fid, payload) {
        payloads.push(payload);
        const failure = new Error('test transient failure');
        Object.assign(failure, { code: 'messaging/server-unavailable' });
        throw failure;
      },
    });

    await transientDispatcher([notification._id]);
    expect(payloads).toHaveLength(1);
    expect(payloads[0]?.data).toEqual({
      notificationId: notification.id,
      resourceType: 'DISPUTE',
      resourceId: notification.resourceId.toString(),
    });
    expect(payloads[0]?.notification.body).not.toContain('reason');
    expect(await Notification.exists({ _id: notification._id })).not.toBeNull();
    expect(await PushInstallation.exists({ fid, userId: user.id })).not.toBeNull();

    const invalidDispatcher = createNotificationPushDispatcher({
      async send() {
        const failure = new Error('test invalid installation');
        Object.assign(failure, {
          code: 'messaging/registration-token-not-registered',
        });
        throw failure;
      },
    });
    await invalidDispatcher([notification._id]);

    expect(await Notification.exists({ _id: notification._id })).not.toBeNull();
    expect(await PushInstallation.exists({ fid })).toBeNull();
  });
});
