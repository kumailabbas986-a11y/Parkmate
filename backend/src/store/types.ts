import type {
  AdminPayment,
  AdminReservation,
  NewParkingSpot,
  ParkingSpot,
  Payment,
  PaymentWithReservation,
  Reservation,
  ReservationWithSpot,
  SettlementResult,
  User,
  WebhookEventRecord,
} from '../types.js';

export interface Repository {
  createUser(user: User): Promise<User>;
  findUserByEmail(email: string): Promise<User | null>;
  findUserById(id: string): Promise<User | null>;
  listUsers(): Promise<User[]>;
  deleteUser(id: string): Promise<boolean>;

  listSpots(): Promise<ParkingSpot[]>;
  listSpotsByUniversity(university: string): Promise<ParkingSpot[]>;
  getSpot(id: string): Promise<ParkingSpot | null>;
  createSpot(spot: NewParkingSpot): Promise<ParkingSpot>;
  updateSpot(id: string, spot: Partial<NewParkingSpot>): Promise<ParkingSpot | null>;
  deleteSpot(id: string): Promise<boolean>;

  createReservation(input: {
    userId: string;
    spotId: string;
    startsAt: Date;
    endsAt: Date;
    hours: number;
    totalPrice: number;
    expiresAt: Date;
  }): Promise<Reservation>;
  listReservations(userId: string): Promise<ReservationWithSpot[]>;
  listAllReservations(): Promise<AdminReservation[]>;
  listReservationsByUniversity(university: string): Promise<AdminReservation[]>;
  getReservation(userId: string, id: string): Promise<ReservationWithSpot | null>;
  getAdminReservation(id: string): Promise<AdminReservation | null>;
  cancelReservation(
    id: string,
    nextPaymentStatus: Reservation['paymentStatus'],
  ): Promise<Reservation | null>;
  approveReservation(id: string, expiresAt: Date): Promise<Reservation | null>;
  rejectReservation(id: string, reason: string): Promise<Reservation | null>;
  updateReservationPaymentStatus(
    id: string,
    paymentStatus: Reservation['paymentStatus'],
  ): Promise<Reservation | null>;

  createOrGetPayment(payment: Payment): Promise<Payment>;
  savePayment(payment: Payment): Promise<Payment>;
  getPayment(id: string): Promise<Payment | null>;
  getPaymentByReservation(reservationId: string): Promise<Payment | null>;
  listAllPayments(): Promise<AdminPayment[]>;
  listPaymentsByUniversity(university: string): Promise<AdminPayment[]>;
  findPaymentByTracker(tracker: string): Promise<PaymentWithReservation | null>;
  settlePayment(
    tracker: string,
    amount: number,
    currency: string,
    rawPayload: Record<string, unknown>,
  ): Promise<SettlementResult>;

  expirePendingReservations(now: Date): Promise<number>;

  insertWebhookEvent(
    eventId: string,
    payload: Record<string, unknown>,
  ): Promise<{ inserted: boolean; processed: boolean }>;
  markWebhookProcessed(eventId: string): Promise<void>;
  getWebhookEvent(eventId: string): Promise<WebhookEventRecord | null>;

  close(): Promise<void>;
}
