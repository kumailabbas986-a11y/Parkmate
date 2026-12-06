import { createHmac, randomUUID } from 'node:crypto';
import request from 'supertest';
import { beforeEach, describe, expect, it } from 'vitest';
import { createApp } from '../src/create-app.js';
import { PaymentVerificationError } from '../src/errors.js';
import { MockPaymentGateway } from '../src/payments/mock.js';
import { MemoryRepository } from '../src/store/memory.js';

function setup() {
  const repo = new MemoryRepository();
  const gateway = new MockPaymentGateway({
    publicAppUrl: 'http://localhost:4000',
    webhookSecret: 'mock-webhook-secret',
  });
  const built = createApp({
    repository: repo,
    gateway,
    jwtSecret: 'test-jwt-secret-at-least-long-enough',
    holdMinutes: 15,
  });
  return { ...built, repo, gateway, api: request(built.app) };
}

async function register(
  api: ReturnType<typeof setup>['api'],
  email = `driver-${randomUUID()}@example.com`,
) {
  const response = await api.post('/api/auth/register').send({
    name: 'Test Driver',
    email,
    password: 'correct-horse-battery',
  });
  expect(response.status).toBe(201);
  return response.body as {
    token: string;
    user: { id: string; email: string; role: string };
  };
}

async function createReservation(
  api: ReturnType<typeof setup>['api'],
  token: string,
  spotId: string,
  hours = 2,
) {
  const response = await api
    .post('/api/reservations')
    .set('Authorization', `Bearer ${token}`)
    .send({
      spotId,
      startsAt: new Date(Date.now() + 60 * 60 * 1000).toISOString(),
      hours,
      totalPrice: 1,
    });
  expect(response.status).toBe(201);
  return response.body.reservation as {
    id: string;
    totalPrice: number;
    status: string;
    paymentStatus: string;
    spot: { id: string; availableSpaces: number; hourlyRate: number };
  };
}

function webhook(
  type: string,
  payment: { tracker: string | null; amount: number; currency: string },
  extra: Record<string, unknown> = {},
) {
  const body = JSON.stringify({
    token: `evt_${randomUUID()}`,
    version: '2.0.0',
    merchant_api_key: 'sec_test',
    type,
    endpoint: 'http://localhost:4000/api/payments/webhook',
    data: {
      tracker: payment.tracker,
      amount: payment.amount,
      currency: payment.currency,
      state: 'TRACKER_ENDED',
      ...extra,
    },
    created_at: { seconds: Math.floor(Date.now() / 1000), nanos: 0 },
  });
  const signature = createHmac('sha512', 'mock-webhook-secret').update(body).digest('hex');
  return { body, signature };
}

async function sendWebhook(
  api: ReturnType<typeof setup>['api'],
  payload: { body: string; signature: string },
) {
  return api
    .post('/api/payments/webhook')
    .set('Content-Type', 'application/json')
    .set('X-SFPY-SIGNATURE', payload.signature)
    .send(payload.body);
}

describe('ParkMate API', () => {
  let context: ReturnType<typeof setup>;

  beforeEach(() => {
    context = setup();
  });

  it('registers, rejects duplicate emails, and logs in', async () => {
    const email = 'ali@example.com';
    const registered = await context.api.post('/api/auth/register').send({
      name: 'Ali Khan',
      email,
      password: 'correct-horse-battery',
    });
    expect(registered.status).toBe(201);
    expect(registered.body.user.email).toBe(email);
    expect(registered.body.token).toBeTruthy();

    const duplicate = await context.api.post('/api/auth/register').send({
      name: 'Ali Again',
      email: email.toUpperCase(),
      password: 'correct-horse-battery',
    });
    expect(duplicate.status).toBe(409);

    const wrongPassword = await context.api
      .post('/api/auth/login')
      .send({ email, password: 'not-the-password' });
    expect(wrongPassword.status).toBe(401);

    const login = await context.api
      .post('/api/auth/login')
      .send({ email, password: 'correct-horse-battery' });
    expect(login.status).toBe(200);

    const me = await context.api
      .get('/api/auth/me')
      .set('Authorization', `Bearer ${login.body.token}`);
    expect(me.status).toBe(200);
    expect(me.body.user.name).toBe('Ali Khan');
  });

  it('lists seeded spots and keeps admin creation protected', async () => {
    const list = await context.api.get('/api/spots');
    expect(list.status).toBe(200);
    expect(list.body.spots.length).toBeGreaterThanOrEqual(6);

    const driver = await register(context.api);
    const body = {
      name: 'New Lot',
      landmark: 'Test landmark',
      address: 'Test address',
      latitude: 33.7,
      longitude: 73.0,
      hourlyRate: 60,
      totalSpaces: 5,
      vehicleTypes: 'Car, Bike',
      rating: 4.2,
      isCovered: false,
    };
    const forbidden = await context.api
      .post('/api/spots')
      .set('Authorization', `Bearer ${driver.token}`)
      .send(body);
    expect(forbidden.status).toBe(403);

    const admin = await context.auth.register({
      name: 'Admin',
      email: 'admin@example.com',
      password: 'admin-password-123',
      role: 'admin',
    });
    const created = await context.api
      .post('/api/spots')
      .set('Authorization', `Bearer ${admin.token}`)
      .send(body);
    expect(created.status).toBe(201);
    expect(created.body.spot.totalSpaces).toBe(5);
    expect(created.body.spot.availableSpaces).toBe(5);
    expect(created.body.spot.vehicleTypes).toBe('Car, Bike');
  });

  it('shows admins all users, bookings and payments but hides internals', async () => {
    const driver = await register(context.api, 'admin-view-driver@example.com');
    const admin = await context.auth.register({
      name: 'Admin Viewer',
      email: 'admin-view@example.com',
      password: 'admin-password-123',
      role: 'admin',
    });
    const spots = await context.api.get('/api/spots');
    const spot = spots.body.spots[0];
    const reservation = await createReservation(context.api, driver.token, spot.id, 1);
    const checkout = await context.api
      .post('/api/payments/checkout')
      .set('Authorization', `Bearer ${driver.token}`)
      .send({ reservationId: reservation.id });
    expect(checkout.status).toBe(201);
    const tracker = new URL(checkout.body.checkoutUrl).searchParams.get('tracker');
    context.gateway.completeMockPayment(String(tracker));
    const paid = await context.api
      .get(`/api/payments/${checkout.body.payment.id}/status`)
      .set('Authorization', `Bearer ${driver.token}`);
    expect(paid.body.payment.status).toBe('succeeded');

    const forbidden = await context.api
      .get('/api/admin/users')
      .set('Authorization', `Bearer ${driver.token}`);
    expect(forbidden.status).toBe(403);

    const users = await context.api
      .get('/api/admin/users')
      .set('Authorization', `Bearer ${admin.token}`);
    expect(users.status).toBe(200);
    expect(
      users.body.users.some(
        (user: { email: string }) => user.email === driver.user.email,
      ),
    ).toBe(true);
    expect(
      users.body.users.every(
        (user: Record<string, unknown>) => !('passwordHash' in user),
      ),
    ).toBe(true);

    const reservations = await context.api
      .get('/api/admin/reservations')
      .set('Authorization', `Bearer ${admin.token}`);
    expect(reservations.status).toBe(200);
    const sharedReservation = reservations.body.reservations.find(
      (item: { id: string }) => item.id === reservation.id,
    );
    expect(sharedReservation.userEmail).toBe(driver.user.email);
    expect(sharedReservation.spot.id).toBe(spot.id);

    const payments = await context.api
      .get('/api/admin/payments')
      .set('Authorization', `Bearer ${admin.token}`);
    expect(payments.status).toBe(200);
    const sharedPayment = payments.body.payments.find(
      (item: { id: string }) => item.id === checkout.body.payment.id,
    );
    expect(sharedPayment.userName).toBe('Test Driver');
    expect(sharedPayment.status).toBe('succeeded');
    expect(sharedPayment.tracker).toBeUndefined();
    expect(sharedPayment.rawPayload).toBeUndefined();

    const overview = await context.api
      .get('/api/admin/overview')
      .set('Authorization', `Bearer ${admin.token}`);
    expect(overview.status).toBe(200);
    expect(overview.body.overview.succeededPayments).toBe(1);
    expect(overview.body.overview.revenueMinor).toBe(
      checkout.body.payment.amount,
    );
  });

  it('calculates price on the server and holds one space', async () => {
    const user = await register(context.api);
    const spots = await context.api.get('/api/spots');
    const spot = spots.body.spots[0];

    const reservation = await createReservation(context.api, user.token, spot.id, 3);
    expect(reservation.totalPrice).toBe(spot.hourlyRate * 3);
    expect(reservation.status).toBe('pending_payment');

    const after = await context.api.get(`/api/spots/${spot.id}`);
    expect(after.body.spot.availableSpaces).toBe(spot.availableSpaces - 1);
  });

  it('never oversells the last parking space', async () => {
    const user = await register(context.api);
    const spot = await context.repo.createSpot({
      name: 'One Space Only',
      landmark: 'Testing',
      address: 'Testing',
      latitude: 33.7,
      longitude: 73.0,
      hourlyRate: 50,
      totalSpaces: 1,
      vehicleTypes: 'Car',
      rating: 4,
      isCovered: false,
      ownerId: null,
      university: null,
    });
    const payload = {
      spotId: spot.id,
      startsAt: new Date(Date.now() + 60 * 60 * 1000).toISOString(),
      hours: 1,
    };
    const [first, second] = await Promise.all([
      context.api.post('/api/reservations').set('Authorization', `Bearer ${user.token}`).send(payload),
      context.api.post('/api/reservations').set('Authorization', `Bearer ${user.token}`).send(payload),
    ]);
    expect([first.status, second.status].sort()).toEqual([201, 409]);
    const after = await context.api.get(`/api/spots/${spot.id}`);
    expect(after.body.spot.availableSpaces).toBe(0);
  });

  it('creates a checkout without leaking provider secrets', async () => {
    const user = await register(context.api);
    const spots = await context.api.get('/api/spots');
    const reservation = await createReservation(context.api, user.token, spots.body.spots[0].id);

    const checkout = await context.api
      .post('/api/payments/checkout')
      .set('Authorization', `Bearer ${user.token}`)
      .send({ reservationId: reservation.id });
    expect(checkout.status).toBe(201);
    expect(checkout.body.checkoutUrl).toContain('/api/payments/mock/checkout');
    expect(checkout.body.payment.amount).toBe(reservation.totalPrice * 100);
    expect(checkout.body.payment.status).toBe('pending');
    expect(checkout.body.payment.tracker).toBeUndefined();
    expect(checkout.body.payment.rawPayload).toBeUndefined();
  });

  it('verifies and idempotently applies a successful webhook', async () => {
    const user = await register(context.api);
    const spots = await context.api.get('/api/spots');
    const reservation = await createReservation(context.api, user.token, spots.body.spots[0].id);
    const checkout = await context.api
      .post('/api/payments/checkout')
      .set('Authorization', `Bearer ${user.token}`)
      .send({ reservationId: reservation.id });
    const payment = await context.repo.getPaymentByReservation(reservation.id);
    expect(payment?.tracker).toBeTruthy();
    context.gateway.completeMockPayment(payment!.tracker!);

    const payload = webhook('payment.succeeded', payment!);
    const first = await sendWebhook(context.api, payload);
    expect(first.status).toBe(200);
    expect(first.body.duplicate).toBe(false);

    const second = await sendWebhook(context.api, payload);
    expect(second.status).toBe(200);
    expect(second.body.duplicate).toBe(true);

    const saved = await context.repo.getReservation(user.user.id, reservation.id);
    expect(saved?.status).toBe('confirmed');
    expect(saved?.paymentStatus).toBe('paid');
    expect(checkout.status).toBe(201);
  });

  it('rejects a webhook with an invalid signature', async () => {
    const payload = webhook('payment.succeeded', {
      tracker: 'track_unknown',
      amount: 100,
      currency: 'PKR',
    });
    const response = await context.api
      .post('/api/payments/webhook')
      .set('Content-Type', 'application/json')
      .set('X-SFPY-SIGNATURE', 'not-valid')
      .send(payload.body);
    expect(response.status).toBe(401);
  });

  it('confirms payment through server-side status lookup and hides other users data', async () => {
    const owner = await register(context.api);
    const other = await register(context.api);
    const spots = await context.api.get('/api/spots');
    const reservation = await createReservation(context.api, owner.token, spots.body.spots[0].id);
    const checkout = await context.api
      .post('/api/payments/checkout')
      .set('Authorization', `Bearer ${owner.token}`)
      .send({ reservationId: reservation.id });
    const payment = await context.repo.getPaymentByReservation(reservation.id);
    context.gateway.completeMockPayment(payment!.tracker!);

    const hidden = await context.api
      .get(`/api/payments/${checkout.body.payment.id}/status`)
      .set('Authorization', `Bearer ${other.token}`);
    expect(hidden.status).toBe(404);

    const status = await context.api
      .get(`/api/payments/${checkout.body.payment.id}/status`)
      .set('Authorization', `Bearer ${owner.token}`);
    expect(status.status).toBe(200);
    expect(status.body.payment.status).toBe('succeeded');
    expect(status.body.reservation.status).toBe('confirmed');
  });

  it('restores availability when an unpaid reservation is cancelled', async () => {
    const user = await register(context.api);
    const spots = await context.api.get('/api/spots');
    const spot = spots.body.spots[0];
    const reservation = await createReservation(context.api, user.token, spot.id);

    const cancelled = await context.api
      .delete(`/api/reservations/${reservation.id}`)
      .set('Authorization', `Bearer ${user.token}`);
    expect(cancelled.status).toBe(200);
    expect(cancelled.body.reservation.status).toBe('cancelled');

    const after = await context.api.get(`/api/spots/${spot.id}`);
    expect(after.body.spot.availableSpaces).toBe(spot.availableSpaces);

    const checkout = await context.api
      .post('/api/payments/checkout')
      .set('Authorization', `Bearer ${user.token}`)
      .send({ reservationId: reservation.id });
    expect(checkout.status).toBe(409);
  });

  it('refunds a paid reservation on cancellation', async () => {
    const user = await register(context.api);
    const spots = await context.api.get('/api/spots');
    const spot = spots.body.spots[0];
    const reservation = await createReservation(context.api, user.token, spot.id);
    const checkout = await context.api
      .post('/api/payments/checkout')
      .set('Authorization', `Bearer ${user.token}`)
      .send({ reservationId: reservation.id });
    const payment = await context.repo.getPaymentByReservation(reservation.id);
    context.gateway.completeMockPayment(payment!.tracker!);
    await context.api
      .get(`/api/payments/${checkout.body.payment.id}/status`)
      .set('Authorization', `Bearer ${user.token}`);

    const cancelled = await context.api
      .delete(`/api/reservations/${reservation.id}`)
      .set('Authorization', `Bearer ${user.token}`);
    expect(cancelled.status).toBe(200);
    expect(cancelled.body.reservation.paymentStatus).toBe('refunded');
    expect(cancelled.body.payment.status).toBe('refunded');

    const after = await context.api.get(`/api/spots/${spot.id}`);
    expect(after.body.spot.availableSpaces).toBe(spot.availableSpaces);
  });

  it('auto-refunds a payment that arrives after cancellation', async () => {
    const user = await register(context.api);
    const spots = await context.api.get('/api/spots');
    const reservation = await createReservation(context.api, user.token, spots.body.spots[0].id);
    await context.api
      .post('/api/payments/checkout')
      .set('Authorization', `Bearer ${user.token}`)
      .send({ reservationId: reservation.id });
    const payment = await context.repo.getPaymentByReservation(reservation.id);
    await context.api
      .delete(`/api/reservations/${reservation.id}`)
      .set('Authorization', `Bearer ${user.token}`);

    context.gateway.completeMockPayment(payment!.tracker!);
    const response = await sendWebhook(context.api, webhook('payment.succeeded', payment!));
    expect(response.status).toBe(200);

    const savedPayment = await context.repo.getPaymentByReservation(reservation.id);
    expect(savedPayment?.status).toBe('refunded');
    const savedReservation = await context.repo.getReservation(user.user.id, reservation.id);
    expect(savedReservation?.status).toBe('cancelled');
    expect(savedReservation?.paymentStatus).toBe('refunded');
  });

  it('expires stale holds and restores the space', async () => {
    const user = await register(context.api);
    const spots = await context.api.get('/api/spots');
    const spot = spots.body.spots[0];
    const reservation = await createReservation(context.api, user.token, spot.id);

    const expired = await context.repo.expirePendingReservations(
      new Date(Date.now() + 60 * 60 * 1000),
    );
    expect(expired).toBe(1);
    const saved = await context.repo.getReservation(user.user.id, reservation.id);
    expect(saved?.status).toBe('expired');
    const after = await context.api.get(`/api/spots/${spot.id}`);
    expect(after.body.spot.availableSpaces).toBe(spot.availableSpaces);
  });

  it('rejects a settlement when amount or currency does not match', async () => {
    const user = await register(context.api);
    const spots = await context.api.get('/api/spots');
    const reservation = await createReservation(context.api, user.token, spots.body.spots[0].id);
    await context.api
      .post('/api/payments/checkout')
      .set('Authorization', `Bearer ${user.token}`)
      .send({ reservationId: reservation.id });
    const payment = await context.repo.getPaymentByReservation(reservation.id);

    await expect(
      context.repo.settlePayment(
        payment!.tracker!,
        payment!.amount + 1,
        payment!.currency,
        {},
      ),
    ).rejects.toBeInstanceOf(PaymentVerificationError);
    await expect(
      context.repo.settlePayment(
        payment!.tracker!,
        payment!.amount,
        'USD',
        {},
      ),
    ).rejects.toBeInstanceOf(PaymentVerificationError);
  });

  async function createProvider(
    adminToken: string,
    university = 'Riphah International University',
    email = `provider-${randomUUID()}@example.com`,
  ) {
    const created = await context.api
      .post('/api/admin/providers')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        name: `${university} Provider`,
        email,
        password: 'provider-password-123',
        university,
      });
    expect(created.status).toBe(201);
    const login = await context.api
      .post('/api/auth/login')
      .send({ email, password: 'provider-password-123' });
    expect(login.status).toBe(200);
    expect(login.body.user.role).toBe('provider');
    expect(login.body.user.university).toBe(university);
    return login.body.token as string;
  }

  async function adminToken() {
    const admin = await context.auth.register({
      name: 'Admin',
      email: 'admin@example.com',
      password: 'admin-password-123',
      role: 'admin',
    });
    return admin.token;
  }

  it('holds university bookings until the provider approves them', async () => {
    const admin = await adminToken();
    const provider = await createProvider(admin);
    const user = await register(context.api);
    const spots = await context.api.get('/api/spots');
    const riphah = spots.body.spots.find(
      (spot: { name: string }) => spot.name === 'Riphah Parking Lot',
    );
    expect(riphah.university).toBe('Riphah International University');

    const reservation = await createReservation(context.api, user.token, riphah.id);
    expect(reservation.status).toBe('pending_approval');

    const earlyCheckout = await context.api
      .post('/api/payments/checkout')
      .set('Authorization', `Bearer ${user.token}`)
      .send({ reservationId: reservation.id });
    expect(earlyCheckout.status).toBe(409);

    const scopedSpots = await context.api
      .get('/api/provider/spots')
      .set('Authorization', `Bearer ${provider}`);
    expect(scopedSpots.status).toBe(200);
    expect(
      scopedSpots.body.spots.every(
        (spot: { university: string }) => spot.university === 'Riphah International University',
      ),
    ).toBe(true);

    const pending = await context.api
      .get('/api/provider/reservations')
      .set('Authorization', `Bearer ${provider}`);
    const request = pending.body.reservations.find(
      (item: { id: string }) => item.id === reservation.id,
    );
    expect(request.status).toBe('pending_approval');
    expect(request.userEmail).toBe(user.user.email);

    const approved = await context.api
      .post(`/api/provider/reservations/${reservation.id}/approve`)
      .set('Authorization', `Bearer ${provider}`);
    expect(approved.status).toBe(200);
    expect(approved.body.reservation.status).toBe('pending_payment');

    const checkout = await context.api
      .post('/api/payments/checkout')
      .set('Authorization', `Bearer ${user.token}`)
      .send({ reservationId: reservation.id });
    expect(checkout.status).toBe(201);
  });

  it('keeps providers scoped to their university and records rejection reasons', async () => {
    const admin = await adminToken();
    const riphahProvider = await createProvider(admin);
    const nustProvider = await createProvider(admin, 'NUST');
    const user = await register(context.api);
    const spots = await context.api.get('/api/spots');
    const riphah = spots.body.spots.find(
      (spot: { name: string }) => spot.name === 'Riphah Parking Lot',
    );

    const reservation = await createReservation(context.api, user.token, riphah.id);

    const nustRequests = await context.api
      .get('/api/provider/reservations')
      .set('Authorization', `Bearer ${nustProvider}`);
    expect(
      nustRequests.body.reservations.some(
        (item: { id: string }) => item.id === reservation.id,
      ),
    ).toBe(false);

    const foreignApprove = await context.api
      .post(`/api/provider/reservations/${reservation.id}/approve`)
      .set('Authorization', `Bearer ${nustProvider}`);
    expect(foreignApprove.status).toBe(404);

    const foreignEdit = await context.api
      .patch(`/api/provider/spots/${riphah.id}`)
      .set('Authorization', `Bearer ${nustProvider}`)
      .send({ hourlyRate: 999 });
    expect(foreignEdit.status).toBe(404);

    const rejected = await context.api
      .post(`/api/provider/reservations/${reservation.id}/reject`)
      .set('Authorization', `Bearer ${riphahProvider}`)
      .send({ reason: 'Campus is closed for the event.' });
    expect(rejected.status).toBe(200);
    expect(rejected.body.reservation.status).toBe('rejected');
    expect(rejected.body.reservation.rejectionReason).toBe(
      'Campus is closed for the event.',
    );

    const after = await context.api.get(`/api/spots/${riphah.id}`);
    expect(after.body.spot.availableSpaces).toBe(riphah.availableSpaces);

    const checkout = await context.api
      .post('/api/payments/checkout')
      .set('Authorization', `Bearer ${user.token}`)
      .send({ reservationId: reservation.id });
    expect(checkout.status).toBe(409);
  });

  it('lets providers manage only their own spots', async () => {
    const admin = await adminToken();
    const provider = await createProvider(admin, 'CUST');
    const body = {
      name: 'CUST Overflow Lot',
      landmark: 'CUST back gate',
      address: 'Islamabad Expressway',
      latitude: 33.55,
      longitude: 73.16,
      hourlyRate: 80,
      totalSpaces: 10,
      vehicleTypes: 'Car',
      rating: 4,
      isCovered: false,
    };

    const created = await context.api
      .post('/api/provider/spots')
      .set('Authorization', `Bearer ${provider}`)
      .send(body);
    expect(created.status).toBe(201);
    expect(created.body.spot.university).toBe('CUST');

    const updated = await context.api
      .patch(`/api/provider/spots/${created.body.spot.id}`)
      .set('Authorization', `Bearer ${provider}`)
      .send({ hourlyRate: 95 });
    expect(updated.status).toBe(200);
    expect(updated.body.spot.hourlyRate).toBe(95);

    const deleted = await context.api
      .delete(`/api/provider/spots/${created.body.spot.id}`)
      .set('Authorization', `Bearer ${provider}`);
    expect(deleted.status).toBe(204);

    const driver = await register(context.api);
    const forbidden = await context.api
      .get('/api/provider/spots')
      .set('Authorization', `Bearer ${driver.token}`);
    expect(forbidden.status).toBe(403);
  });

  it('allows a new checkout attempt after a failed payment', async () => {
    const user = await register(context.api);
    const spots = await context.api.get('/api/spots');
    const reservation = await createReservation(context.api, user.token, spots.body.spots[0].id);
    const firstCheckout = await context.api
      .post('/api/payments/checkout')
      .set('Authorization', `Bearer ${user.token}`)
      .send({ reservationId: reservation.id });
    const payment = await context.repo.getPaymentByReservation(reservation.id);
    context.gateway.failMockPayment(payment!.tracker!);

    const failed = await sendWebhook(context.api, webhook('payment.failed', payment!));
    expect(failed.status).toBe(200);
    expect((await context.repo.getPaymentByReservation(reservation.id))?.status).toBe('failed');

    const retry = await context.api
      .post('/api/payments/checkout')
      .set('Authorization', `Bearer ${user.token}`)
      .send({ reservationId: reservation.id });
    expect(retry.status).toBe(201);
    expect(retry.body.payment.id).toBe(firstCheckout.body.payment.id);
    expect(retry.body.checkoutUrl).toContain('/api/payments/mock/checkout');
  });

  it('lets admins remove users but protects admins and providers with spots', async () => {
    const admin = await adminToken();
    const adminUser = await context.repo.findUserByEmail('admin@example.com');
    const driver = await register(context.api, 'delete-me@example.com');

    const selfDelete = await context.api
      .delete(`/api/admin/users/${adminUser!.id}`)
      .set('Authorization', `Bearer ${admin}`);
    expect(selfDelete.status).toBe(400);

    await createProvider(admin, 'Riphah International University');
    const riphahUser = (await context.repo.listUsers()).find(
      (user) =>
        user.role === 'provider' &&
        user.university === 'Riphah International University',
    );
    const seededCampusBlocked = await context.api
      .delete(`/api/admin/users/${riphahUser!.id}`)
      .set('Authorization', `Bearer ${admin}`);
    expect(seededCampusBlocked.status).toBe(409);

    const driverDelete = await context.api
      .delete(`/api/admin/users/${driver.user.id}`)
      .set('Authorization', `Bearer ${admin}`);
    expect(driverDelete.status).toBe(204);
    const login = await context.api
      .post('/api/auth/login')
      .send({ email: 'delete-me@example.com', password: 'correct-horse-battery' });
    expect(login.status).toBe(401);

    const providerToken = await createProvider(admin, 'NUTECH');
    const spot = await context.api
      .post('/api/provider/spots')
      .set('Authorization', `Bearer ${providerToken}`)
      .send({
        name: 'NUTECH Overflow Lot',
        landmark: 'NUTECH back gate',
        address: 'IJP Road, I-12',
        latitude: 33.65,
        longitude: 72.98,
        hourlyRate: 70,
        totalSpaces: 8,
        vehicleTypes: 'Car',
        rating: 4,
        isCovered: false,
      });
    expect(spot.status).toBe(201);

    const providerUser = (await context.repo.listUsers()).find(
      (user) => user.role === 'provider' && user.university === 'NUTECH',
    );
    const blocked = await context.api
      .delete(`/api/admin/users/${providerUser!.id}`)
      .set('Authorization', `Bearer ${admin}`);
    expect(blocked.status).toBe(409);

    await context.api
      .delete(`/api/provider/spots/${spot.body.spot.id}`)
      .set('Authorization', `Bearer ${providerToken}`);
    const remainingNutech = (await context.repo.listSpots()).find(
      (item) => item.university === 'NUTECH',
    );
    await context.api
      .delete(`/api/spots/${remainingNutech!.id}`)
      .set('Authorization', `Bearer ${admin}`);
    const removed = await context.api
      .delete(`/api/admin/users/${providerUser!.id}`)
      .set('Authorization', `Bearer ${admin}`);
    expect(removed.status).toBe(204);

    const forbidden = await context.api
      .delete('/api/admin/users/00000000-0000-4000-8000-000000000000')
      .set('Authorization', `Bearer ${driver.token}`);
    expect(forbidden.status).toBe(403);
  });
});
