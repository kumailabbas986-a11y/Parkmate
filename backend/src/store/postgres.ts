import pg from 'pg';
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
  WebhookEventRecord,
} from '../types.js';
import { pgPoolConfig } from './connection.js';
import type { Repository } from './types.js';

const { Pool } = pg;
type Row = Record<string, unknown>;
type Client = pg.PoolClient;

function userFromRow(row: Row): User {
  return {
    id: String(row.id),
    name: String(row.name),
    email: String(row.email),
    passwordHash: String(row.password_hash),
    role: row.role as User['role'],
    university: row.university ? String(row.university) : null,
    createdAt: new Date(String(row.created_at)),
  };
}

function spotFromRow(row: Row): ParkingSpot {
  return {
    id: String(row.id),
    name: String(row.name),
    landmark: String(row.landmark),
    address: String(row.address),
    latitude: Number(row.latitude),
    longitude: Number(row.longitude),
    hourlyRate: Number(row.hourly_rate),
    totalSpaces: Number(row.total_spaces),
    availableSpaces: Number(row.available_spaces),
    vehicleTypes: String(row.vehicle_types ?? 'Car'),
    rating: Number(row.rating),
    isCovered: Boolean(row.is_covered),
    ownerId: row.owner_id ? String(row.owner_id) : null,
    university: row.university ? String(row.university) : null,
    createdAt: new Date(String(row.created_at)),
  };
}

function reservationFromRow(row: Row): Reservation {
  return {
    id: String(row.id),
    userId: String(row.user_id),
    spotId: String(row.spot_id),
    startsAt: new Date(String(row.starts_at)),
    endsAt: new Date(String(row.ends_at)),
    hours: Number(row.hours),
    totalPrice: Number(row.total_price),
    status: row.status as Reservation['status'],
    paymentStatus: row.payment_status as Reservation['paymentStatus'],
    rejectionReason: row.rejection_reason ? String(row.rejection_reason) : null,
    reviewedAt: row.reviewed_at ? new Date(String(row.reviewed_at)) : null,
    expiresAt: new Date(String(row.expires_at)),
    createdAt: new Date(String(row.created_at)),
  };
}

function paymentFromRow(row: Row): Payment {
  return {
    id: String(row.id),
    reservationId: String(row.reservation_id),
    userId: String(row.user_id),
    provider: String(row.provider),
    tracker: row.tracker ? String(row.tracker) : null,
    amount: Number(row.amount),
    currency: String(row.currency),
    status: row.status as Payment['status'],
    checkoutUrl: row.checkout_url ? String(row.checkout_url) : null,
    rawPayload: (row.raw_payload as Record<string, unknown> | null) ?? null,
    createdAt: new Date(String(row.created_at)),
    updatedAt: new Date(String(row.updated_at)),
  };
}

const reservationSelect = `
  SELECT r.*, s.id AS s_id, s.name AS s_name, s.landmark AS s_landmark,
    s.address AS s_address, s.latitude AS s_latitude, s.longitude AS s_longitude,
    s.hourly_rate AS s_hourly_rate, s.total_spaces AS s_total_spaces,
    s.available_spaces AS s_available_spaces, s.vehicle_types AS s_vehicle_types,
    s.rating AS s_rating, s.is_covered AS s_is_covered,
    s.owner_id AS s_owner_id, s.university AS s_university,
    s.created_at AS s_created_at
  FROM reservations r
  JOIN parking_spots s ON s.id = r.spot_id
`;

function reservationWithSpot(row: Row): ReservationWithSpot {
  const spotRow: Row = {};
  for (const [key, value] of Object.entries(row)) {
    if (key.startsWith('s_')) spotRow[key.slice(2)] = value;
  }
  return { ...reservationFromRow(row), spot: spotFromRow(spotRow) };
}

const adminReservationSelect = `
  SELECT r.*, s.id AS s_id, s.name AS s_name, s.landmark AS s_landmark,
    s.address AS s_address, s.latitude AS s_latitude, s.longitude AS s_longitude,
    s.hourly_rate AS s_hourly_rate, s.total_spaces AS s_total_spaces,
    s.available_spaces AS s_available_spaces, s.vehicle_types AS s_vehicle_types,
    s.rating AS s_rating, s.is_covered AS s_is_covered,
    s.owner_id AS s_owner_id, s.university AS s_university,
    s.created_at AS s_created_at,
    u.name AS u_name, u.email AS u_email
  FROM reservations r
  JOIN parking_spots s ON s.id = r.spot_id
  JOIN users u ON u.id = r.user_id
`;

function adminReservationFromRow(row: Row): AdminReservation {
  return {
    ...reservationWithSpot(row),
    userName: String(row.u_name),
    userEmail: String(row.u_email),
  };
}

export class PostgresRepository implements Repository {
  private readonly pool: pg.Pool;

  constructor(connectionString: string) {
    this.pool = new Pool({
      ...pgPoolConfig(connectionString),
      max: 10,
      idleTimeoutMillis: 30_000,
      connectionTimeoutMillis: 10_000,
    });
  }

  private async transaction<T>(work: (client: Client) => Promise<T>): Promise<T> {
    const client = await this.pool.connect();
    try {
      await client.query('BEGIN');
      const result = await work(client);
      await client.query('COMMIT');
      return result;
    } catch (error) {
      await client.query('ROLLBACK');
      throw error;
    } finally {
      client.release();
    }
  }

  async createUser(user: User) {
    const result = await this.pool.query(
      `INSERT INTO users (id, name, email, password_hash, role, university, created_at)
       VALUES ($1, $2, $3, $4, $5, $6, $7) RETURNING *`,
      [
        user.id, user.name, user.email, user.passwordHash, user.role,
        user.university, user.createdAt,
      ],
    );
    return userFromRow(result.rows[0]);
  }

  async findUserByEmail(email: string) {
    const result = await this.pool.query(
      'SELECT * FROM users WHERE lower(email) = lower($1)',
      [email],
    );
    return result.rows[0] ? userFromRow(result.rows[0]) : null;
  }

  async findUserById(id: string) {
    const result = await this.pool.query('SELECT * FROM users WHERE id = $1', [id]);
    return result.rows[0] ? userFromRow(result.rows[0]) : null;
  }

  async listUsers() {
    const result = await this.pool.query('SELECT * FROM users ORDER BY created_at DESC');
    return result.rows.map(userFromRow);
  }

  async deleteUser(id: string) {
    const result = await this.pool.query('DELETE FROM users WHERE id = $1', [id]);
    return (result.rowCount ?? 0) > 0;
  }

  async updateUserPassword(userId: string, passwordHash: string) {
    const result = await this.pool.query(
      'UPDATE users SET password_hash = $2 WHERE id = $1',
      [userId, passwordHash],
    );
    return (result.rowCount ?? 0) > 0;
  }

  async upsertPasswordReset(
    email: string,
    otpHash: string,
    expiresAt: Date,
    sentAt: Date,
  ) {
    await this.pool.query(
      `INSERT INTO password_resets (email, otp_hash, expires_at, attempts, sent_at)
       VALUES ($1, $2, $3, 0, $4)
       ON CONFLICT (email) DO UPDATE SET
         otp_hash = EXCLUDED.otp_hash,
         expires_at = EXCLUDED.expires_at,
         attempts = 0,
         sent_at = EXCLUDED.sent_at`,
      [email.toLowerCase(), otpHash, expiresAt, sentAt],
    );
  }

  async getPasswordReset(email: string) {
    const result = await this.pool.query(
      'SELECT * FROM password_resets WHERE lower(email) = lower($1)',
      [email],
    );
    const row = result.rows[0];
    if (!row) return null;
    const record: PasswordResetRecord = {
      email: String(row.email),
      otpHash: String(row.otp_hash),
      expiresAt: new Date(row.expires_at),
      attempts: Number(row.attempts),
      sentAt: new Date(row.sent_at),
    };
    return record;
  }

  async incrementPasswordResetAttempts(email: string) {
    await this.pool.query(
      'UPDATE password_resets SET attempts = attempts + 1 WHERE lower(email) = lower($1)',
      [email],
    );
  }

  async deletePasswordReset(email: string) {
    const result = await this.pool.query(
      'DELETE FROM password_resets WHERE lower(email) = lower($1)',
      [email],
    );
    return (result.rowCount ?? 0) > 0;
  }

  async getSeenTimestamps(userId: string) {
    const result = await this.pool.query(
      'SELECT reservations_seen_at, requests_seen_at, users_seen_at FROM users WHERE id = $1',
      [userId],
    );
    const row = result.rows[0];
    if (!row) throw new AppError(404, 'User account not found', 'USER_NOT_FOUND');
    return {
      reservations: new Date(String(row.reservations_seen_at)),
      requests: new Date(String(row.requests_seen_at)),
      users: new Date(String(row.users_seen_at)),
    };
  }

  async countReviewedReservationsSince(userId: string, since: Date) {
    const result = await this.pool.query(
      `SELECT count(*)::int AS total FROM reservations
       WHERE user_id = $1 AND reviewed_at IS NOT NULL AND reviewed_at > $2`,
      [userId, since],
    );
    return Number(result.rows[0]?.total ?? 0);
  }

  async countPendingApprovalsSince(university: string, since: Date) {
    const result = await this.pool.query(
      `SELECT count(*)::int AS total FROM reservations r
       JOIN parking_spots s ON s.id = r.spot_id
       WHERE s.university = $1 AND r.status = 'pending_approval' AND r.created_at > $2`,
      [university, since],
    );
    return Number(result.rows[0]?.total ?? 0);
  }

  async countNewUsersSince(since: Date) {
    const result = await this.pool.query(
      `SELECT count(*)::int AS total FROM users
       WHERE role = 'driver' AND created_at > $1`,
      [since],
    );
    return Number(result.rows[0]?.total ?? 0);
  }

  async markSectionSeen(
    userId: string,
    section: 'reservations' | 'requests' | 'users',
  ) {
    const columns = {
      reservations: 'reservations_seen_at',
      requests: 'requests_seen_at',
      users: 'users_seen_at',
    } as const;
    await this.pool.query(
      `UPDATE users SET ${columns[section]} = now() WHERE id = $1`,
      [userId],
    );
  }

  async addDeviceToken(userId: string, token: string, platform: string) {
    await this.pool.query(
      `INSERT INTO device_tokens (token, user_id, platform) VALUES ($1, $2, $3)
       ON CONFLICT (token, user_id)
       DO UPDATE SET updated_at = now(), platform = EXCLUDED.platform`,
      [token, userId, platform],
    );
  }

  async removeDeviceToken(userId: string, token: string) {
    await this.pool.query(
      'DELETE FROM device_tokens WHERE token = $1 AND user_id = $2',
      [token, userId],
    );
  }

  async listDeviceTokens(userIds: string[]) {
    if (userIds.length === 0) return [];
    const result = await this.pool.query(
      'SELECT token FROM device_tokens WHERE user_id = ANY($1::uuid[])',
      [userIds],
    );
    return result.rows.map((row) => String(row.token));
  }

  async removeDeviceTokens(tokens: string[]) {
    if (tokens.length === 0) return;
    await this.pool.query(
      'DELETE FROM device_tokens WHERE token = ANY($1::text[])',
      [tokens],
    );
  }

  async listProviderUserIds(university: string) {
    const result = await this.pool.query(
      "SELECT id FROM users WHERE role = 'provider' AND university = $1",
      [university],
    );
    return result.rows.map((row) => String(row.id));
  }

  async listReservationsExpiringBetween(after: Date, before: Date) {
    const result = await this.pool.query(
      `SELECT * FROM reservations
       WHERE status = 'pending_payment' AND reminder_sent_at IS NULL
         AND expires_at > $1 AND expires_at <= $2`,
      [after, before],
    );
    return result.rows.map(reservationFromRow);
  }

  async markReminderSent(id: string) {
    await this.pool.query(
      'UPDATE reservations SET reminder_sent_at = now() WHERE id = $1',
      [id],
    );
  }

  async listSpots() {
    const result = await this.pool.query('SELECT * FROM parking_spots ORDER BY created_at, id');
    return result.rows.map(spotFromRow);
  }

  async listSpotsByUniversity(university: string) {
    const result = await this.pool.query(
      'SELECT * FROM parking_spots WHERE university = $1 ORDER BY created_at, id',
      [university],
    );
    return result.rows.map(spotFromRow);
  }

  async getSpot(id: string) {
    const result = await this.pool.query('SELECT * FROM parking_spots WHERE id = $1', [id]);
    return result.rows[0] ? spotFromRow(result.rows[0]) : null;
  }

  async createSpot(spot: NewParkingSpot) {
    const result = await this.pool.query(
      `INSERT INTO parking_spots (
        name, landmark, address, latitude, longitude, hourly_rate, total_spaces,
        available_spaces, vehicle_types, rating, is_covered, owner_id, university
      ) VALUES ($1,$2,$3,$4,$5,$6,$7,$7,$8,$9,$10,$11,$12) RETURNING *`,
      [
        spot.name, spot.landmark, spot.address, spot.latitude, spot.longitude,
        spot.hourlyRate, spot.totalSpaces, spot.vehicleTypes,
        spot.rating, spot.isCovered, spot.ownerId, spot.university,
      ],
    );
    return spotFromRow(result.rows[0]);
  }

  async updateSpot(id: string, spot: Partial<NewParkingSpot>) {
    const columns: Record<keyof NewParkingSpot, string> = {
      name: 'name', landmark: 'landmark', address: 'address', latitude: 'latitude',
      longitude: 'longitude', hourlyRate: 'hourly_rate', totalSpaces: 'total_spaces',
      vehicleTypes: 'vehicle_types', rating: 'rating',
      isCovered: 'is_covered', ownerId: 'owner_id', university: 'university',
    };
    const updates = Object.entries(spot).filter(([, value]) => value !== undefined) as Array<[keyof NewParkingSpot, unknown]>;
    if (updates.length === 0) return this.getSpot(id);
    const set = updates.map(([key], index) => `${columns[key]} = $${index + 2}`).join(', ');
    const values = updates.map(([, value]) => value);
    const result = await this.pool.query(
      `UPDATE parking_spots SET ${set}
       WHERE id = $1
         AND ($${updates.length + 2}::integer IS NULL OR available_spaces <= $${updates.length + 2})
       RETURNING *`,
      [id, ...values, spot.totalSpaces ?? null],
    );
    return result.rows[0] ? spotFromRow(result.rows[0]) : null;
  }

  async deleteSpot(id: string) {
    const result = await this.pool.query('DELETE FROM parking_spots WHERE id = $1', [id]);
    return (result.rowCount ?? 0) > 0;
  }

  async createReservation(input: Parameters<Repository['createReservation']>[0]) {
    return this.transaction(async (client) => {
      const spotResult = await client.query('SELECT * FROM parking_spots WHERE id = $1 FOR UPDATE', [input.spotId]);
      if (spotResult.rowCount === 0) throw new AppError(404, 'Parking spot not found', 'SPOT_NOT_FOUND');
      const spot = spotFromRow(spotResult.rows[0]);
      if (spot.availableSpaces <= 0) throw new AppError(409, 'No parking spaces are available', 'SPOT_FULL');
      await client.query('UPDATE parking_spots SET available_spaces = available_spaces - 1 WHERE id = $1', [input.spotId]);
      const status = spot.university ? 'pending_approval' : 'pending_payment';
      const result = await client.query(
        `INSERT INTO reservations (
          user_id, spot_id, starts_at, ends_at, hours, total_price, status, payment_status, expires_at
        ) VALUES ($1,$2,$3,$4,$5,$6,$7,'unpaid',$8) RETURNING *`,
        [input.userId, input.spotId, input.startsAt, input.endsAt, input.hours, input.totalPrice, status, input.expiresAt],
      );
      return reservationFromRow(result.rows[0]);
    });
  }

  async listReservations(userId: string) {
    const result = await this.pool.query(
      `${reservationSelect} WHERE r.user_id = $1 ORDER BY r.created_at DESC`,
      [userId],
    );
    return result.rows.map(reservationWithSpot);
  }

  async listAllReservations() {
    const result = await this.pool.query(
      `${adminReservationSelect} ORDER BY r.created_at DESC`,
    );
    return result.rows.map(adminReservationFromRow);
  }

  async listReservationsByUniversity(university: string) {
    const result = await this.pool.query(
      `${adminReservationSelect} WHERE s.university = $1 ORDER BY r.created_at DESC`,
      [university],
    );
    return result.rows.map(adminReservationFromRow);
  }

  async getReservation(userId: string, id: string) {
    const result = await this.pool.query(`${reservationSelect} WHERE r.user_id = $1 AND r.id = $2`, [userId, id]);
    return result.rows[0] ? reservationWithSpot(result.rows[0]) : null;
  }

  async getAdminReservation(id: string) {
    const result = await this.pool.query(`${adminReservationSelect} WHERE r.id = $1`, [id]);
    return result.rows[0] ? adminReservationFromRow(result.rows[0]) : null;
  }

  async cancelReservation(id: string, nextPaymentStatus: Reservation['paymentStatus']) {
    return this.transaction(async (client) => {
      const result = await client.query('SELECT * FROM reservations WHERE id = $1 FOR UPDATE', [id]);
      if (result.rowCount === 0) return null;
      const reservation = reservationFromRow(result.rows[0]);
      if (
        reservation.status !== 'pending_approval' &&
        reservation.status !== 'pending_payment' &&
        reservation.status !== 'confirmed'
      ) {
        return reservation;
      }
      await client.query(
        `UPDATE parking_spots SET available_spaces = LEAST(total_spaces, available_spaces + 1) WHERE id = $1`,
        [reservation.spotId],
      );
      const updated = await client.query(
        'UPDATE reservations SET status = $2, payment_status = $3 WHERE id = $1 RETURNING *',
        [id, 'cancelled', nextPaymentStatus],
      );
      return reservationFromRow(updated.rows[0]);
    });
  }

  async approveReservation(id: string, expiresAt: Date) {
    const result = await this.pool.query(
      `UPDATE reservations
       SET status = 'pending_payment', expires_at = $2, reviewed_at = now(), rejection_reason = NULL
       WHERE id = $1 AND status = 'pending_approval' RETURNING *`,
      [id, expiresAt],
    );
    return result.rows[0] ? reservationFromRow(result.rows[0]) : null;
  }

  async rejectReservation(id: string, reason: string) {
    return this.transaction(async (client) => {
      const result = await client.query(
        `UPDATE reservations
         SET status = 'rejected', rejection_reason = $2, reviewed_at = now()
         WHERE id = $1 AND status = 'pending_approval' RETURNING *`,
        [id, reason],
      );
      if (result.rowCount === 0) return null;
      const reservation = reservationFromRow(result.rows[0]);
      await client.query(
        'UPDATE parking_spots SET available_spaces = LEAST(total_spaces, available_spaces + 1) WHERE id = $1',
        [reservation.spotId],
      );
      return reservation;
    });
  }

  async updateReservationPaymentStatus(
    id: string,
    paymentStatus: Reservation['paymentStatus'],
  ) {
    const result = await this.pool.query(
      'UPDATE reservations SET payment_status = $2 WHERE id = $1 RETURNING *',
      [id, paymentStatus],
    );
    return result.rows[0] ? reservationFromRow(result.rows[0]) : null;
  }

  async createOrGetPayment(payment: Payment) {
    await this.pool.query(
      `INSERT INTO payments (
        id, reservation_id, user_id, provider, tracker, amount, currency, status, checkout_url, raw_payload
      ) VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10)
      ON CONFLICT (reservation_id) DO NOTHING`,
      [
        payment.id, payment.reservationId, payment.userId, payment.provider, payment.tracker,
        payment.amount, payment.currency, payment.status, payment.checkoutUrl,
        payment.rawPayload ? JSON.stringify(payment.rawPayload) : null,
      ],
    );
    const result = await this.pool.query('SELECT * FROM payments WHERE reservation_id = $1', [payment.reservationId]);
    return paymentFromRow(result.rows[0]);
  }

  async savePayment(payment: Payment) {
    const result = await this.pool.query(
      `UPDATE payments SET tracker = $2, status = $3, checkout_url = $4, raw_payload = $5, updated_at = now()
       WHERE id = $1 RETURNING *`,
      [payment.id, payment.tracker, payment.status, payment.checkoutUrl, payment.rawPayload ? JSON.stringify(payment.rawPayload) : null],
    );
    return paymentFromRow(result.rows[0]);
  }

  async getPayment(id: string) {
    const result = await this.pool.query('SELECT * FROM payments WHERE id = $1', [id]);
    return result.rows[0] ? paymentFromRow(result.rows[0]) : null;
  }

  async getPaymentByReservation(reservationId: string) {
    const result = await this.pool.query('SELECT * FROM payments WHERE reservation_id = $1', [reservationId]);
    return result.rows[0] ? paymentFromRow(result.rows[0]) : null;
  }

  async listAllPayments(): Promise<AdminPayment[]> {
    const result = await this.pool.query(
      `SELECT p.*, u.name AS u_name, u.email AS u_email, r.status AS r_status
       FROM payments p
       JOIN users u ON u.id = p.user_id
       JOIN reservations r ON r.id = p.reservation_id
       ORDER BY p.created_at DESC`,
    );
    return result.rows.map((row) => ({
      ...paymentFromRow(row),
      userName: String(row.u_name),
      userEmail: String(row.u_email),
      reservationStatus: row.r_status as Reservation['status'],
    }));
  }

  async listPaymentsByUniversity(university: string): Promise<AdminPayment[]> {
    const result = await this.pool.query(
      `SELECT p.*, u.name AS u_name, u.email AS u_email, r.status AS r_status
       FROM payments p
       JOIN users u ON u.id = p.user_id
       JOIN reservations r ON r.id = p.reservation_id
       JOIN parking_spots s ON s.id = r.spot_id
       WHERE s.university = $1
       ORDER BY p.created_at DESC`,
      [university],
    );
    return result.rows.map((row) => ({
      ...paymentFromRow(row),
      userName: String(row.u_name),
      userEmail: String(row.u_email),
      reservationStatus: row.r_status as Reservation['status'],
    }));
  }

  async findPaymentByTracker(tracker: string) {
    const result = await this.pool.query(
      `SELECT p.*, r.id AS r_id, r.user_id AS r_user_id, r.spot_id AS r_spot_id,
        r.starts_at AS r_starts_at, r.ends_at AS r_ends_at, r.hours AS r_hours,
        r.total_price AS r_total_price, r.status AS r_status, r.payment_status AS r_payment_status,
        r.expires_at AS r_expires_at, r.created_at AS r_created_at
       FROM payments p JOIN reservations r ON r.id = p.reservation_id WHERE p.tracker = $1`,
      [tracker],
    );
    if (result.rowCount === 0) return null;
    const row = result.rows[0];
    const reservationRow: Row = {};
    for (const [key, value] of Object.entries(row)) {
      if (key.startsWith('r_')) reservationRow[key.slice(2)] = value;
    }
    const paymentRow: Row = {};
    for (const [key, value] of Object.entries(row)) {
      if (!key.startsWith('r_')) paymentRow[key] = value;
    }
    return { payment: paymentFromRow(paymentRow), reservation: reservationFromRow(reservationRow) };
  }

  async settlePayment(tracker: string, amount: number, currency: string, rawPayload: Record<string, unknown>): Promise<SettlementResult> {
    return this.transaction(async (client) => {
      const paymentResult = await client.query('SELECT * FROM payments WHERE tracker = $1 FOR UPDATE', [tracker]);
      if (paymentResult.rowCount === 0) throw new PaymentVerificationError('Payment tracker was not found');
      const payment = paymentFromRow(paymentResult.rows[0]);
      if (payment.status === 'succeeded' || payment.status === 'refunded') {
        const reservationResult = await client.query('SELECT * FROM reservations WHERE id = $1', [payment.reservationId]);
        const reservation = reservationFromRow(reservationResult.rows[0]);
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
      const reservationResult = await client.query('SELECT * FROM reservations WHERE id = $1 FOR UPDATE', [payment.reservationId]);
      const reservation = reservationFromRow(reservationResult.rows[0]);
      let requiresRefund = false;
      if (reservation.status === 'pending_payment') {
        const updated = await client.query(
          "UPDATE reservations SET status = 'confirmed', payment_status = 'paid' WHERE id = $1 RETURNING *",
          [reservation.id],
        );
        reservation.status = 'confirmed';
        reservation.paymentStatus = 'paid';
        Object.assign(reservation, reservationFromRow(updated.rows[0]));
      } else {
        requiresRefund = true;
      }
      const updatedPayment = await client.query(
        "UPDATE payments SET status = 'succeeded', raw_payload = $2, updated_at = now() WHERE id = $1 RETURNING *",
        [payment.id, JSON.stringify(rawPayload)],
      );
      return { payment: paymentFromRow(updatedPayment.rows[0]), reservation, requiresRefund };
    });
  }

  async expirePendingReservations(now: Date) {
    const result = await this.pool.query(
      `WITH expired AS (
        UPDATE reservations SET status = 'expired'
        WHERE status IN ('pending_approval', 'pending_payment') AND expires_at <= $1
        RETURNING id, spot_id
      ), restored AS (
        UPDATE parking_spots s
        SET available_spaces = LEAST(s.total_spaces, s.available_spaces + 1)
        FROM expired e WHERE s.id = e.spot_id
      )
      SELECT count(*)::integer AS count FROM expired`,
      [now],
    );
    return Number(result.rows[0].count);
  }

  async insertWebhookEvent(eventId: string, payload: Record<string, unknown>) {
    const inserted = await this.pool.query(
      'INSERT INTO webhook_events (event_id, provider, payload) VALUES ($1, $2, $3) ON CONFLICT (event_id) DO NOTHING RETURNING event_id',
      [eventId, 'safepay', JSON.stringify(payload)],
    );
    if ((inserted.rowCount ?? 0) > 0) return { inserted: true, processed: false };
    const existing = await this.pool.query('SELECT processed FROM webhook_events WHERE event_id = $1', [eventId]);
    return { inserted: false, processed: Boolean(existing.rows[0].processed) };
  }

  async markWebhookProcessed(eventId: string) {
    await this.pool.query('UPDATE webhook_events SET processed = true WHERE event_id = $1', [eventId]);
  }

  async getWebhookEvent(eventId: string): Promise<WebhookEventRecord | null> {
    const result = await this.pool.query('SELECT * FROM webhook_events WHERE event_id = $1', [eventId]);
    if (result.rowCount === 0) return null;
    const row = result.rows[0];
    return {
      eventId: String(row.event_id),
      payload: row.payload as Record<string, unknown>,
      processed: Boolean(row.processed),
      createdAt: new Date(String(row.created_at)),
    };
  }

  async close() {
    await this.pool.end();
  }
}
