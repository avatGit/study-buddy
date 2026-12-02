import { MongoMemoryReplSet } from 'mongodb-memory-server';
import mongoose, { Types } from 'mongoose';
import request from 'supertest';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { createApp } from '../src/app.js';
import { loadEnvironment, type Environment } from '../src/config/env.js';
import { AuthSession } from '../src/modules/auth/models/auth-session.js';
import { User } from '../src/modules/auth/models/user.js';
import { Notification } from '../src/modules/notifications/models/notification.js';
import { recordNotificationEvent } from '../src/modules/notifications/notification.service.js';
import { University } from '../src/modules/universities/models/university.js';

const password = 'correct horse battery staple';

describe('in-app notifications API', () => {
  let replicaSet: MongoMemoryReplSet | undefined;
  let config: Environment;
  let app: ReturnType<typeof createApp>;
  let accountNumber = 0;

  beforeAll(async () => {
    replicaSet = await MongoMemoryReplSet.create({ replSet: { count: 1 } });
    config = loadEnvironment({
      NODE_ENV: 'test',
      MONGODB_URI: replicaSet.getUri(),
      ACCESS_TOKEN_SECRET: 'notifications-integration-test-secret-32',
    });
    await mongoose.connect(config.MONGODB_URI);
    await Promise.all([AuthSession.init(), User.init(), University.init(), Notification.init()]);
  }, 120_000);

  beforeEach(async () => {
    await Promise.all([AuthSession.deleteMany({}), User.deleteMany({}), University.deleteMany({}), Notification.deleteMany({})]);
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
      .send({ fullName: `Notification User ${accountNumber}`, email: `notification${accountNumber}@example.test`, password });
    expect(response.status).toBe(201);
    return { id: response.body.user.id as string, token: response.body.accessToken as string };
  }

  it('lists only the recipient’s records with pagination, read filtering, and privacy-safe DTOs', async () => {
    const owner = await createAccount();
    const other = await createAccount();
    const now = Date.now();
    const rows = await Notification.create([
      { recipientId: new Types.ObjectId(owner.id), type: 'SESSION_REQUEST_CREATED', resourceType: 'SESSION_REQUEST', resourceId: new Types.ObjectId(), eventKey: `a:${owner.id}`, readAt: null, createdAt: new Date(now - 3_000), updatedAt: new Date(now - 3_000) },
      { recipientId: new Types.ObjectId(owner.id), type: 'SESSION_REQUEST_ACCEPTED', resourceType: 'SESSION_REQUEST', resourceId: new Types.ObjectId(), eventKey: `b:${owner.id}`, readAt: new Date(now - 1_000), createdAt: new Date(now - 2_000), updatedAt: new Date(now - 2_000) },
      { recipientId: new Types.ObjectId(owner.id), type: 'SESSION_CANCELLED', resourceType: 'SESSION', resourceId: new Types.ObjectId(), eventKey: `c:${owner.id}`, readAt: null, createdAt: new Date(now - 1_000), updatedAt: new Date(now - 1_000) },
      { recipientId: new Types.ObjectId(other.id), type: 'DISPUTE_RESOLVED', resourceType: 'DISPUTE', resourceId: new Types.ObjectId(), eventKey: `d:${other.id}`, readAt: null },
    ]);

    const firstPage = await request(app).get('/api/notifications?page=1&limit=2').set('Authorization', `Bearer ${owner.token}`);
    expect(firstPage.status).toBe(200);
    expect(firstPage.body).toMatchObject({ page: 1, limit: 2, total: 3 });
    expect(firstPage.body.items.map((item: { id: string }) => item.id)).toEqual([rows[2]?._id.toString(), rows[1]?._id.toString()]);
    const serialized = JSON.stringify(firstPage.body);
    for (const privateField of ['recipientId', 'eventKey', 'passwordHash', 'accessToken', 'refreshToken', 'reason', 'rationale']) {
      expect(serialized).not.toContain(privateField);
    }
    expect(Object.keys(firstPage.body.items[0] as object).sort()).toEqual(['createdAt', 'id', 'readAt', 'resourceId', 'resourceType', 'type'].sort());

    const unread = await request(app).get('/api/notifications?read=false').set('Authorization', `Bearer ${owner.token}`);
    expect(unread.body.total).toBe(2);
    const read = await request(app).get('/api/notifications?read=true').set('Authorization', `Bearer ${owner.token}`);
    expect(read.body.total).toBe(1);
  });

  it('allows only the recipient to mark read and repeated reads preserve the original read time', async () => {
    const owner = await createAccount();
    const other = await createAccount();
    const [notification] = await Notification.create([{
      recipientId: new Types.ObjectId(owner.id),
      type: 'SESSION_CANCELLED',
      resourceType: 'SESSION',
      resourceId: new Types.ObjectId(),
      eventKey: `cancel:${owner.id}`,
      readAt: null,
    }]);
    if (!notification) throw new Error('Notification fixture creation failed.');

    const foreign = await request(app).patch(`/api/notifications/${notification.id}/read`).set('Authorization', `Bearer ${other.token}`);
    expect(foreign.status).toBe(404);
    expect(foreign.body.error.code).toBe('NOT_FOUND');
    const marked = await request(app).patch(`/api/notifications/${notification.id}/read`).set('Authorization', `Bearer ${owner.token}`);
    expect(marked.status).toBe(200);
    const repeated = await request(app).patch(`/api/notifications/${notification.id}/read`).set('Authorization', `Bearer ${owner.token}`);
    expect(repeated.status).toBe(200);
    expect(repeated.body.readAt).toBe(marked.body.readAt);
  });

  it('deduplicates the same event and recipient across a replayed transaction', async () => {
    const recipient = await createAccount();
    const recipientId = new Types.ObjectId(recipient.id);
    const eventId = new Types.ObjectId();
    const resourceId = new Types.ObjectId();
    for (let attempt = 0; attempt < 2; attempt += 1) {
      const session = await mongoose.startSession();
      try {
        await session.withTransaction(async () => {
          await recordNotificationEvent([recipientId], 'DISPUTE_RESOLVED', 'DISPUTE', resourceId, eventId, session);
        });
      } finally {
        await session.endSession();
      }
    }
    expect(await Notification.countDocuments({ recipientId, eventKey: `DISPUTE_RESOLVED:${eventId}:${recipient.id}` })).toBe(1);
  });
});
