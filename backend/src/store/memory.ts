import { randomUUID } from 'node:crypto';
import { AppError, PaymentVerificationError } from '../errors.js';
import type {
  AdminPayment,
  AdminReservation,
  NewParkingSpot,
  ParkingSpot,
  PasswordResetRecord,
  Payment,
  Reservation,
  ReservationWithSpot,
  SettlementResult,
  User,
} from '../types.js';
import type { Repository } from './types.js';

const seedSpots: Array<NewParkingSpot & { id: string }> = [
  {
    id: '11111111-1111-4111-8111-111111111111',
    name: 'University Gate Parking',
    landmark: 'Near University Main Gate',
    address: 'H-11, Islamabad',
    latitude: 33.6938,
    longitude: 73.0572,
    hourlyRate: 50,
    totalSpaces: 40,
    vehicleTypes: 'Car',
    rating: 4.7,
    isCovered: false,
    ownerId: null,
    university: null,
  },
  {
    id: '22222222-2222-4222-8222-222222222222',
    name: 'Library Street Garage',
    landmark: 'Opposite Central Library',
    address: 'G-9, Islamabad',
    latitude: 33.6902,
    longitude: 73.0721,
    hourlyRate: 75,
    totalSpaces: 25,
    vehicleTypes: 'Car, Bike',
    rating: 4.8,
    isCovered: true,
    ownerId: null,
    university: null,
  },
  {
    id: '33333333-3333-4333-8333-333333333333',
    name: 'Civic Center Parking',
    landmark: 'Beside Civic Center',
    address: 'G-10, Islamabad',
    latitude: 33.6965,
    longitude: 73.0224,
    hourlyRate: 45,
    totalSpaces: 35,
    vehicleTypes: 'Car, Bike',
    rating: 4.4,
    isCovered: false,
    ownerId: null,
    university: null,
  },
  {
    id: '44444444-4444-4444-8444-444444444444',
    name: 'Market Square Garage',
    landmark: 'Above Market Square',
    address: 'F-11, Islamabad',
    latitude: 33.7031,
    longitude: 72.9864,
    hourlyRate: 90,
    totalSpaces: 30,
    vehicleTypes: 'Car, Van',
    rating: 4.6,
    isCovered: true,
    ownerId: null,
    university: null,
  },
  {
    id: '55555555-5555-4555-8555-555555555555',
    name: 'Riphah Parking Lot',
    landmark: 'Riphah International University',
    address: 'I-14, Islamabad',
    latitude: 33.6691,
    longitude: 73.1118,
    hourlyRate: 140,
    totalSpaces: 50,
    vehicleTypes: 'Car, Bike, Van',
    rating: 4.5,
    isCovered: false,
    ownerId: null,
    university: 'Riphah International University',
  },
  {
    id: '66666666-6666-4666-8666-666666666666',
    name: 'Playground Parking',
    landmark: 'Near Children’s Playground',
    address: 'F-10, Islamabad',
    latitude: 33.6977,
    longitude: 73.0162,
    hourlyRate: 100,
    totalSpaces: 100,
    vehicleTypes: 'Car, Truck',
    rating: 4.3,
    isCovered: false,
    ownerId: null,
    university: null,
  },
  {
    id: '77777777-7777-4777-8777-777777777777',
    name: 'AIOU Campus Parking',
    landmark: 'Allama Iqbal University',
    address: 'Sector H-8, Islamabad',
    latitude: 33.6859,
    longitude: 73.0582,
    hourlyRate: 100,
    totalSpaces: 45,
    vehicleTypes: 'Car, Bike',
    rating: 4.4,
    isCovered: false,
    ownerId: null,
    university: 'Allama Iqbal University',
  },
  {
    id: '88888888-8888-4888-8888-888888888888',
    name: 'NUST Campus Parking',
    landmark: 'NUST Main Campus',
    address: 'Sector H-12, Islamabad',
    latitude: 33.6415,
    longitude: 72.9925,
    hourlyRate: 120,
    totalSpaces: 60,
    vehicleTypes: 'Car, Bike, Van',
    rating: 4.8,
    isCovered: true,
    ownerId: null,
    university: 'NUST',
  },
  {
    id: '99999999-9999-4999-8999-999999999999',
    name: 'CUST Campus Parking',
    landmark: 'Capital University of Science & Technology',
    address: 'Islamabad Expressway, Islamabad',
    latitude: 33.5589,
    longitude: 73.1605,
    hourlyRate: 110,
    totalSpaces: 40,
    vehicleTypes: 'Car, Bike',
    rating: 4.3,
    isCovered: false,
    ownerId: null,
    university: 'CUST',
  },
  {
    id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    name: 'NUTECH Campus Parking',
    landmark: 'National University of Technology',
    address: 'IJP Road, Sector I-12, Islamabad',
    latitude: 33.659,
    longitude: 72.976,
    hourlyRate: 90,
    totalSpaces: 35,
    vehicleTypes: 'Car, Bike',
    rating: 4.2,
    isCovered: false,
    ownerId: null,
    university: 'NUTECH',
  },
];

function clone<T>(value: T): T {
  return structuredClone(value);
}

export class MemoryRepository implements Repository {
  private readonly users = new Map<string, User>();
  private readonly passwordResets = new Map<string, PasswordResetRecord>();
  private readonly spots = new Map<string, ParkingSpot>();
  private readonly reservations = new Map<string, Reservation>();
  private readonly payments = new Map<string, Payment>();
  private readonly webhookEvents = new Map<
    string,
    { eventId: string; payload: Record<string, unknown>; processed: boolean; createdAt: Date }
  >();
  private readonly seen = new Map<
    string,
    { reservations: Date; requests: Date; users: Date }
  >();
  private readonly deviceTokens = new Map<string, Set<string>>();
  private readonly remindersSent = new Set<string>();

  constructor(seed = true) {
    if (!seed) return;
    const available = [12, 8, 16, 6, 10, 30, 18, 25, 15, 12];
    for (const [index, seedSpot] of seedSpots.entries()) {
      const { id, ...spot } = seedSpot;
      this.spots.set(id, {
        ...spot,
        id,
        availableSpaces: available[index],
        createdAt: new Date(),
      });
    }
  }

  async createUser(user: User) {
    this.users.set(user.id, clone(user));
    this.seen.set(user.id, {
      reservations: new Date(),
      requests: new Date(),
      users: new Date(),
    });
    return clone(user);
  }

  async findUserByEmail(email: string) {
    const user = [...this.users.values()].find(
      (item) => item.email === email.toLowerCase(),
    );
    return user ? clone(user) : null;
  }

  async findUserById(id: string) {
    const user = this.users.get(id);
    return user ? clone(user) : null;
  }

  async listUsers() {
    return clone(
      [...this.users.values()].sort(
        (a, b) => b.createdAt.getTime() - a.createdAt.getTime(),
      ),
    );
  }

  async deleteUser(id: string) {
    if (!this.users.delete(id)) return false;
    this.seen.delete(id);
    for (const [reservationId, reservation] of this.reservations) {
      if (reservation.userId === id) this.reservations.delete(reservationId);
    }
    for (const [paymentId, payment] of this.payments) {
      if (payment.userId === id) this.payments.delete(paymentId);
    }
    for (const spot of this.spots.values()) {
      if (spot.ownerId === id) spot.ownerId = null;
    }
    for (const [token, owners] of this.deviceTokens) {
      owners.delete(id);
      if (owners.size === 0) this.deviceTokens.delete(token);
    }
    return true;
  }

  async updateUserPassword(userId: string, passwordHash: string) {
    const user = this.users.get(userId);
    if (!user) return false;
    user.passwordHash = passwordHash;
    return true;
  }

  async upsertPasswordReset(
    email: string,
    otpHash: string,
    expiresAt: Date,
    sentAt: Date,
  ) {
    this.passwordResets.set(email.toLowerCase(), {
      email: email.toLowerCase(),
      otpHash,
      expiresAt,
      attempts: 0,
      sentAt,
    });
  }

  async getPasswordReset(email: string) {
    const record = this.passwordResets.get(email.toLowerCase());
    return record ? clone(record) : null;
  }

  async incrementPasswordResetAttempts(email: string) {
    const record = this.passwordResets.get(email.toLowerCase());
    if (record) record.attempts += 1;
  }

  async deletePasswordReset(email: string) {
    return this.passwordResets.delete(email.toLowerCase());
  }

  private seenFor(userId: string) {
    let entry = this.seen.get(userId);
    if (!entry) {
      entry = {
        reservations: new Date(0),
        requests: new Date(0),
        users: new Date(0),
      };
      this.seen.set(userId, entry);
    }
    return entry;
  }

  async getSeenTimestamps(userId: string) {
    const entry = this.seenFor(userId);
    return { ...entry };
  }

  async countReviewedReservationsSince(userId: string, since: Date) {
    return [...this.reservations.values()].filter(
      (reservation) =>
        reservation.userId === userId &&
        reservation.reviewedAt !== null &&
        reservation.reviewedAt.getTime() > since.getTime(),
    ).length;
  }

  async countPendingApprovalsSince(university: string, since: Date) {
    return [...this.reservations.values()].filter(
      (reservation) =>
        this.spots.get(reservation.spotId)?.university === university &&
        reservation.status === 'pending_approval' &&
        reservation.createdAt.getTime() > since.getTime(),
    ).length;
  }

  async countNewUsersSince(since: Date) {
    return [...this.users.values()].filter(
      (user) =>
        user.role === 'driver' && user.createdAt.getTime() > since.getTime(),
    ).length;
  }

  async markSectionSeen(
    userId: string,
    section: 'reservations' | 'requests' | 'users',
  ) {
    const entry = this.seenFor(userId);
    entry[section] = new Date();
  }

  async addDeviceToken(userId: string, token: string, _platform: string) {
    let owners = this.deviceTokens.get(token);
    if (!owners) {
      owners = new Set();
      this.deviceTokens.set(token, owners);
    }
    owners.add(userId);
  }

  async removeDeviceToken(userId: string, token: string) {
    const owners = this.deviceTokens.get(token);
    if (!owners) return;
    owners.delete(userId);
    if (owners.size === 0) this.deviceTokens.delete(token);
  }

  async listDeviceTokens(userIds: string[]) {
    const wanted = new Set(userIds);
    return [...this.deviceTokens.entries()]
      .filter(([, owners]) => [...owners].some((id) => wanted.has(id)))
      .map(([token]) => token);
  }

  async removeDeviceTokens(tokens: string[]) {
    for (const token of tokens) this.deviceTokens.delete(token);
  }

  async listProviderUserIds(university: string) {
    return [...this.users.values()]
      .filter((user) => user.role === 'provider' && user.university === university)
      .map((user) => user.id);
  }

  async listReservationsExpiringBetween(after: Date, before: Date) {
    return clone(
      [...this.reservations.values()].filter(
        (reservation) =>
          reservation.status === 'pending_payment' &&
          !this.remindersSent.has(reservation.id) &&
          reservation.expiresAt.getTime() > after.getTime() &&
          reservation.expiresAt.getTime() <= before.getTime(),
      ),
    );
  }

  async markReminderSent(id: string) {
    this.remindersSent.add(id);
  }

  async listSpots() {
    return clone([...this.spots.values()]);
  }

  async listSpotsByUniversity(university: string) {
    return clone(
      [...this.spots.values()].filter((spot) => spot.university === university),
    );
  }

  async getSpot(id: string) {
    const spot = this.spots.get(id);
    return spot ? clone(spot) : null;
  }

  async createSpot(spot: NewParkingSpot) {
    const created: ParkingSpot = {
      ...spot,
      id: randomUUID(),
      availableSpaces: spot.totalSpaces,
      createdAt: new Date(),
    };
    this.spots.set(created.id, clone(created));
    return clone(created);
  }

  async updateSpot(id: string, update: Partial<NewParkingSpot>) {
    const spot = this.spots.get(id);
    if (!spot) return null;
    const updated = { ...spot, ...update };
    if (updated.availableSpaces > updated.totalSpaces) {
      updated.availableSpaces = updated.totalSpaces;
    }
    this.spots.set(id, clone(updated));
    return clone(updated);
  }

  async deleteSpot(id: string) {
    return this.spots.delete(id);
  }

  async createReservation(input: Parameters<Repository['createReservation']>[0]) {
    const spot = this.spots.get(input.spotId);
    if (!spot) throw new AppError(404, 'Parking spot not found', 'SPOT_NOT_FOUND');
    if (spot.availableSpaces <= 0) {
      throw new AppError(409, 'No parking spaces are available', 'SPOT_FULL');
    }
    spot.availableSpaces -= 1;
    const reservation: Reservation = {
      ...input,
      id: randomUUID(),
      status: spot.university ? 'pending_approval' : 'pending_payment',
      paymentStatus: 'unpaid',
      rejectionReason: null,
      reviewedAt: null,
      createdAt: new Date(),
    };
    this.reservations.set(reservation.id, clone(reservation));
    return clone(reservation);
  }

  private withSpot(reservation: Reservation): ReservationWithSpot {
    const spot = this.spots.get(reservation.spotId);
    if (!spot) throw new Error(`Reservation ${reservation.id} has no parking spot`);
    return { ...clone(reservation), spot: clone(spot) };
  }

  async listReservations(userId: string) {
    return [...this.reservations.values()]
      .filter((item) => item.userId === userId)
      .sort((a, b) => b.createdAt.getTime() - a.createdAt.getTime())
      .map((item) => this.withSpot(item));
  }

  async listAllReservations(): Promise<AdminReservation[]> {
    return [...this.reservations.values()]
      .sort((a, b) => b.createdAt.getTime() - a.createdAt.getTime())
      .map((reservation) => this.withUser(this.withSpot(reservation)));
  }

  async listReservationsByUniversity(university: string): Promise<AdminReservation[]> {
    return [...this.reservations.values()]
      .sort((a, b) => b.createdAt.getTime() - a.createdAt.getTime())
      .filter((reservation) => this.spots.get(reservation.spotId)?.university === university)
      .map((reservation) => this.withUser(this.withSpot(reservation)));
  }

  private withUser(reservation: ReservationWithSpot): AdminReservation {
    const user = this.users.get(reservation.userId);
    return {
      ...reservation,
      userName: user?.name ?? 'Unknown user',
      userEmail: user?.email ?? '',
    };
  }

  async getReservation(userId: string, id: string) {
    const reservation = this.reservations.get(id);
    return reservation?.userId === userId ? this.withSpot(reservation) : null;
  }

  async getAdminReservation(id: string) {
    const reservation = this.reservations.get(id);
    return reservation ? this.withUser(this.withSpot(reservation)) : null;
  }

  async cancelReservation(id: string, nextPaymentStatus: Reservation['paymentStatus']) {
    const reservation = this.reservations.get(id);
    if (!reservation) return null;
    if (
      reservation.status === 'pending_approval' ||
      reservation.status === 'pending_payment' ||
      reservation.status === 'confirmed'
    ) {
      const spot = this.spots.get(reservation.spotId);
      if (spot) spot.availableSpaces = Math.min(spot.totalSpaces, spot.availableSpaces + 1);
    }
    reservation.status = 'cancelled';
    reservation.paymentStatus = nextPaymentStatus;
    this.reservations.set(id, clone(reservation));
    return clone(reservation);
  }

  async approveReservation(id: string, expiresAt: Date) {
    const reservation = this.reservations.get(id);
    if (!reservation || reservation.status !== 'pending_approval') return null;
    reservation.status = 'pending_payment';
    reservation.expiresAt = expiresAt;
    reservation.reviewedAt = new Date();
    reservation.rejectionReason = null;
    this.reservations.set(id, clone(reservation));
    return clone(reservation);
  }

  async rejectReservation(id: string, reason: string) {
    const reservation = this.reservations.get(id);
    if (!reservation || reservation.status !== 'pending_approval') return null;
    const spot = this.spots.get(reservation.spotId);
    if (spot) spot.availableSpaces = Math.min(spot.totalSpaces, spot.availableSpaces + 1);
    reservation.status = 'rejected';
    reservation.rejectionReason = reason;
    reservation.reviewedAt = new Date();
    this.reservations.set(id, clone(reservation));
    return clone(reservation);
  }

  async updateReservationPaymentStatus(
    id: string,
    paymentStatus: Reservation['paymentStatus'],
  ) {
    const reservation = this.reservations.get(id);
    if (!reservation) return null;
    reservation.paymentStatus = paymentStatus;
    this.reservations.set(id, clone(reservation));
    return clone(reservation);
  }

  async createOrGetPayment(payment: Payment) {
    const existing = [...this.payments.values()].find(
      (item) => item.reservationId === payment.reservationId,
    );
    if (existing) return clone(existing);
    this.payments.set(payment.id, clone(payment));
    return clone(payment);
  }

  async savePayment(payment: Payment) {
    this.payments.set(payment.id, clone(payment));
    return clone(payment);
  }

  async getPayment(id: string) {
    const payment = this.payments.get(id);
    return payment ? clone(payment) : null;
  }

  async getPaymentByReservation(reservationId: string) {
    const payment = [...this.payments.values()].find(
      (item) => item.reservationId === reservationId,
    );
    return payment ? clone(payment) : null;
  }

  async listAllPayments(): Promise<AdminPayment[]> {
    return [...this.payments.values()]
      .sort((a, b) => b.createdAt.getTime() - a.createdAt.getTime())
      .map((payment) => this.adminPayment(payment));
  }

  async listPaymentsByUniversity(university: string): Promise<AdminPayment[]> {
    return [...this.payments.values()]
      .sort((a, b) => b.createdAt.getTime() - a.createdAt.getTime())
      .filter((payment) => {
        const reservation = this.reservations.get(payment.reservationId);
        const spot = reservation ? this.spots.get(reservation.spotId) : undefined;
        return spot?.university === university;
      })
      .map((payment) => this.adminPayment(payment));
  }

  private adminPayment(payment: Payment): AdminPayment {
    const user = this.users.get(payment.userId);
    const reservation = this.reservations.get(payment.reservationId);
    return {
      ...clone(payment),
      userName: user?.name ?? 'Unknown user',
      userEmail: user?.email ?? '',
      reservationStatus: reservation?.status ?? 'cancelled',
    };
  }

  async findPaymentByTracker(tracker: string) {
    const payment = [...this.payments.values()].find((item) => item.tracker === tracker);
    if (!payment) return null;
    const reservation = this.reservations.get(payment.reservationId);
    return reservation ? { payment: clone(payment), reservation: clone(reservation) } : null;
  }

  async settlePayment(
    tracker: string,
    amount: number,
    currency: string,
    rawPayload: Record<string, unknown>,
  ): Promise<SettlementResult> {
    const found = await this.findPaymentByTracker(tracker);
    if (!found) throw new PaymentVerificationError('Payment tracker was not found');
    const { payment, reservation } = found;
    if (payment.status === 'succeeded' || payment.status === 'refunded') {
      return {
        payment,
        reservation,
        requiresRefund:
          payment.status !== 'refunded' && reservation.status !== 'confirmed',
      };
    }
    if (payment.amount !== amount || payment.currency !== currency) {
      throw new PaymentVerificationError('Paid amount or currency does not match the reservation');
    }
    payment.status = 'succeeded';
    payment.rawPayload = rawPayload;
    payment.updatedAt = new Date();
    let requiresRefund = false;
    if (reservation.status === 'pending_payment') {
      reservation.status = 'confirmed';
      reservation.paymentStatus = 'paid';
    } else {
      requiresRefund = true;
    }
    this.payments.set(payment.id, clone(payment));
    this.reservations.set(reservation.id, clone(reservation));
    return { payment: clone(payment), reservation: clone(reservation), requiresRefund };
  }

  async expirePendingReservations(now: Date) {
    let expired = 0;
    for (const reservation of this.reservations.values()) {
      if (
        (reservation.status !== 'pending_approval' &&
          reservation.status !== 'pending_payment') ||
        reservation.expiresAt > now
      ) {
        continue;
      }
      const spot = this.spots.get(reservation.spotId);
      if (spot) spot.availableSpaces = Math.min(spot.totalSpaces, spot.availableSpaces + 1);
      reservation.status = 'expired';
      this.reservations.set(reservation.id, clone(reservation));
      expired += 1;
    }
    return expired;
  }

  async insertWebhookEvent(eventId: string, payload: Record<string, unknown>) {
    const existing = this.webhookEvents.get(eventId);
    if (existing) return { inserted: false, processed: existing.processed };
    this.webhookEvents.set(eventId, { eventId, payload: clone(payload), processed: false, createdAt: new Date() });
    return { inserted: true, processed: false };
  }

  async markWebhookProcessed(eventId: string) {
    const event = this.webhookEvents.get(eventId);
    if (event) event.processed = true;
  }

  async getWebhookEvent(eventId: string) {
    const event = this.webhookEvents.get(eventId);
    return event ? clone(event) : null;
  }

  async close() {}
}
